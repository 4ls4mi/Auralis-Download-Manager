#include "DesktopGlass.h"
#include "WindowsBehind.h"
#include "Engine.h"
#include "GlassMenu.h"
#include "InputActivity.h"
#include "Smoke.h"
#include "Typography.h"

#include <QAction>
#include <QActionGroup>
#include <QApplication>
#include <QClipboard>
#include <QColor>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QCursor>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QLocalServer>
#include <QLocalSocket>
#include <QLockFile>
#include <QMenu>
#include <QMessageBox>
#include <QMutex>
#include <QPainter>
#include <QPalette>
#include <QPixmap>
#include <QPointer>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QScopeGuard>
#include <QSet>
#include <QSettings>
#include <QStandardPaths>
#include <QSystemTrayIcon>
#include <QTimer>

#include <algorithm>
#include <cstring>
#include <functional>
#include <memory>
#include <optional>

#ifdef Q_OS_WIN
#include <qt_windows.h>
#include <shellapi.h>
#include <shlobj.h>
#endif

namespace {
constexpr auto InstanceMessageLimit = 64;
constexpr auto InstanceConnectionLimit = 16;
constexpr auto InstanceReadTimeoutMs = 3000;

#ifdef Q_OS_WIN
void refreshTaskbarIcon()
{
    const auto executable = QDir::toNativeSeparators(QCoreApplication::applicationFilePath()).toStdWString();
    const HRESULT initialized = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (SUCCEEDED(initialized)) {
        SHFILEINFOW fileInfo{};
        if (SHGetFileInfoW(executable.c_str(), 0, &fileInfo, sizeof(fileInfo), SHGFI_SYSICONINDEX))
            SHUpdateImageW(executable.c_str(), 0, 0, fileInfo.iIcon);
        CoUninitialize();
    }
    SHChangeNotify(SHCNE_UPDATEITEM, SHCNF_PATHW | SHCNF_FLUSHNOWAIT, executable.c_str(), nullptr);
}
#endif

void writeSmokeLog(QtMsgType, const QMessageLogContext &, const QString &message)
{
    static QMutex mutex;
    QMutexLocker lock(&mutex);
    const auto profile = qEnvironmentVariable("MDM_DATA_DIR");
    if (!profile.isEmpty() && QDir::isAbsolutePath(profile)) {
        QFile log(QDir(profile).filePath(QStringLiteral("qt-smoke-console.log")));
        if (log.open(QIODevice::WriteOnly | QIODevice::Append))
            log.write(message.toUtf8() + '\n');
    }
}

bool forwardToInstance(const QString &serverName, const QByteArray &message)
{
    QLocalSocket socket;
    socket.connectToServer(serverName, QIODevice::WriteOnly);
    if (!socket.waitForConnected(400))
        return false;
    socket.write(message);
    return socket.waitForBytesWritten(800);
}

QVariant qmlValue(const QObject *object, const char *property)
{
    const QVariant value = object ? object->property(property) : QVariant();
    return value.metaType() == QMetaType::fromType<QJSValue>()
        ? value.value<QJSValue>().toVariant() : value;
}

QColor trayColor(const QVariantMap &palette, const char *key, const QColor &fallback)
{
    const QVariant value = palette.value(QString::fromLatin1(key));
    const QColor color = value.value<QColor>();
    return color.isValid() ? color : fallback;
}

QColor mixTrayColor(const QColor &base, const QColor &tint, qreal weight)
{
    return QColor::fromRgbF(base.redF() + (tint.redF() - base.redF()) * weight,
                            base.greenF() + (tint.greenF() - base.greenF()) * weight,
                            base.blueF() + (tint.blueF() - base.blueF()) * weight);
}

void setTrayPopupFrame(QMenu &menu, const QPalette &palette)
{
    menu.setWindowFlag(Qt::FramelessWindowHint);
    menu.setAttribute(Qt::WA_TranslucentBackground);
    menu.setPalette(palette);
    for (auto *action : menu.actions()) {
        if (auto *submenu = action->menu())
            setTrayPopupFrame(*submenu, palette);
    }
}

// The tray's menu and its submenus as panes of HyperGlass, with the levels the windows' glass has.
void setTrayPopupGlass(QMenu &menu, DesktopGlass *glass, const GlassLook &look)
{
    if (auto *pane = qobject_cast<GlassMenu *>(&menu))
        pane->setGlass(glass, look);
    for (auto *action : menu.actions()) {
        if (auto *submenu = action->menu())
            setTrayPopupGlass(*submenu, glass, look);
    }
}

GlassLook trayGlassLook(QObject *materialTheme, const QVariantMap &profile, const QColor &ink, const QColor &muted)
{
    const auto settings = qmlValue(materialTheme, "hyperGlass").toMap();
    const auto level = [&settings](const char *key, int fallback) {
        return std::clamp(settings.value(QString::fromLatin1(key), fallback).toInt(), 0, 100) / 100.;
    };
    GlassLook look;
    look.dark = !profile.value(QStringLiteral("light")).toBool();
    look.frost = level("frost", 30);
    look.refraction = level("refraction", 75);
    look.saturation = level("saturation", 60);
    look.tintAmount = level("tint", 25) * .55;
    look.washAmount = level("wash", 10) * .85;
    look.tint = mixTrayColor(trayColor(profile, "accent", QColor("#7c6cff")), look.dark ? Qt::black : Qt::white, look.dark ? .45 : .35);
    look.wash = trayColor(profile, "background", QColor("#242934"));
    look.ink = ink;
    look.animated = !qmlValue(materialTheme, "reducedMotion").toBool();
    QVariant answer;
    if (QMetaObject::invokeMethod(materialTheme, "glassLightInk", Q_RETURN_ARG(QVariant, answer), Q_ARG(QVariant, QVariant(ink))))
        look.lightInk = answer.toBool();
    if (QMetaObject::invokeMethod(materialTheme, "glassReadableLimit", Q_RETURN_ARG(QVariant, answer),
                                  Q_ARG(QVariant, QVariant(ink)), Q_ARG(QVariant, QVariant(muted))))
        look.readableLimit = answer.toDouble();
    return look;
}

void styleTrayPopup(QMenu &menu, QObject *materialTheme, DesktopGlass *glass)
{
    const auto profile = qmlValue(materialTheme, "palette").toMap();
    const auto colors = qmlValue(materialTheme, "menuColors").toMap();
    const auto hex = [](const QColor &color) { return color.name(QColor::HexArgb); };
    const QColor surface = trayColor(colors, "surface", QColor("#242934"));
    const QColor ink = trayColor(colors, "ink", QColor("#f5f6fa"));
    const QColor muted = trayColor(colors, "muted", QColor("#aab4c5"));
    const QColor border = trayColor(colors, "border", QColor("#555b6a"));
    const QColor highlight = trayColor(colors, "highlight", QColor("#7950d4"));
    const QColor pressed = trayColor(colors, "pressed", QColor("#6542b2"));
    const QColor highlightInk = trayColor(colors, "highlightInk", Qt::white);
    const QColor rail = trayColor(colors, "rail", highlightInk);
    const qreal gloss = std::clamp(profile.value(QStringLiteral("gloss")).toDouble(), 0., 1.);
    const QColor upper = mixTrayColor(surface, trayColor(profile, "upper", ink), .04 + gloss * .13);
    const QColor shade = mixTrayColor(surface, trayColor(profile, "shade", surface), .16 + gloss * .22);
    const int radius = std::clamp(profile.value(QStringLiteral("panelRadius"), 10).toInt() + 2, 6, 13);

    QPalette palette = menu.palette();
    palette.setColor(QPalette::Window, surface);
    palette.setColor(QPalette::WindowText, ink);
    palette.setColor(QPalette::Text, ink);
    palette.setColor(QPalette::ButtonText, ink);
    palette.setColor(QPalette::Highlight, highlight);
    palette.setColor(QPalette::HighlightedText, highlightInk);
    palette.setColor(QPalette::Disabled, QPalette::Text, muted);
    palette.setColor(QPalette::Disabled, QPalette::WindowText, muted);
    setTrayPopupFrame(menu, palette);

    if (glass && glass->available() && qmlValue(materialTheme, "hyperGlassSelected").toBool()) {
        setTrayPopupGlass(menu, glass, trayGlassLook(materialTheme, profile, ink, muted));
        QColor rule = ink;
        rule.setAlphaF(.16f);
        // GlassMenu paints the pane and the selection; the style sheet only the text.
        menu.setStyleSheet(QStringLiteral(
            "QMenu { background: transparent; color: %1; border: 1px solid transparent;"
            " padding: 6px; font-size: 13px; min-width: 214px; menu-scrollable: 1; }"
            "QMenu::item { background: transparent; padding: 6px 27px 6px 24px; border: 1px solid transparent; }"
            "QMenu::item:selected:enabled { background: transparent; color: %1; }"
            "QMenu::item:disabled { color: %2; }"
            "QMenu::separator { height: 1px; background: %3; margin: 4px 8px; }")
            .arg(hex(ink), hex(muted), hex(rule)));
        return;
    }

    const auto panel = QStringLiteral(
        "qlineargradient(x1:0, y1:0, x2:0, y2:1, stop:0 %1, stop:0.21 %2, stop:1 %3)")
        .arg(hex(upper), hex(surface), hex(shade));
    const auto selection = QStringLiteral(
        "qlineargradient(x1:0, y1:0, x2:0, y2:1, stop:0 %1, stop:0.34 %1, stop:1 %2)")
        .arg(hex(highlight), hex(pressed));
    menu.setStyleSheet(QStringLiteral(
        "QMenu { background: %1; color: %2; border: 1px solid %3; border-radius: %4px;"
        " padding: 6px; font-size: 13px; min-width: 214px; menu-scrollable: 1; }"
        "QMenu::item { padding: 6px 27px 6px 24px; border: 1px solid transparent;"
        " border-left: 3px solid transparent; border-radius: 7px; }"
        "QMenu::item:selected:enabled { background: %5; color: %6; border-left-color: %7; }"
        "QMenu::item:disabled { color: %8; }"
        "QMenu::separator { height: 1px; background: %3; margin: 4px 8px; }")
        .arg(panel, hex(ink), hex(border), QString::number(radius),
             selection, hex(highlightInk), hex(rail), hex(muted)));
}

enum class TrayGlyph { Add, Scheduler, Settings, Exit };

QIcon trayActionIcon(TrayGlyph glyph, const QColor &color, const QColor &activeInk)
{
    const auto render = [glyph](const QColor &ink) {
        QPixmap pixmap(36, 36);
        pixmap.setDevicePixelRatio(2);
        pixmap.fill(Qt::transparent);
        QPainter painter(&pixmap);
        painter.setRenderHint(QPainter::Antialiasing);
        painter.setPen(QPen(ink, 1.7, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
        switch (glyph) {
        case TrayGlyph::Add:
            painter.drawLine(9, 3, 9, 15);
            painter.drawLine(3, 9, 15, 9);
            break;
        case TrayGlyph::Scheduler:
            painter.drawEllipse(QRectF(2.3, 2.3, 13.4, 13.4));
            painter.drawPolyline(QPolygonF{QPointF(9, 5), QPointF(9, 9), QPointF(12, 11)});
            break;
        case TrayGlyph::Settings:
            for (int rail = 0; rail < 3; ++rail) {
                const int y = 4 + rail * 5;
                const int x = rail == 1 ? 11 : 6;
                painter.drawLine(2, y, x - 2, y);
                painter.drawLine(x + 2, y, 16, y);
                painter.drawEllipse(QRectF(x - 1.5, y - 1.5, 3, 3));
            }
            break;
        case TrayGlyph::Exit:
            painter.drawPolyline(QPolygonF{QPointF(10, 3), QPointF(3, 3), QPointF(3, 15), QPointF(10, 15)});
            painter.drawLine(8, 9, 15, 9);
            painter.drawPolyline(QPolygonF{QPointF(12, 6), QPointF(15, 9), QPointF(12, 12)});
            break;
        }
        painter.end();
        return pixmap;
    };
    QIcon icon(render(color));
    const QPixmap selected = render(activeInk);
    icon.addPixmap(selected, QIcon::Active);
    icon.addPixmap(selected, QIcon::Selected);
    return icon;
}

class TrayMenus final : public QObject
{
    Q_DECLARE_TR_FUNCTIONS(TrayMenus)

public:
    TrayMenus(Engine &engine, QObject &root, QObject *materialTheme, DesktopGlass &glass, const QIcon &icon,
              std::function<void()> activate, bool registerIcons)
        : m_engine(engine), m_root(root), m_materialTheme(materialTheme), m_glass(glass), m_activate(std::move(activate)), m_mainIcon(icon),
          m_progressIcon(QIcon(QStringLiteral(":/auralis/auralis-progress.png")))
    {
        connect(&m_mainIcon, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason reason) {
            if (reason == QSystemTrayIcon::Context)
                queuePopup(false);
            else if (reason == QSystemTrayIcon::Trigger || reason == QSystemTrayIcon::DoubleClick)
                m_activate();
        });
        connect(&m_progressIcon, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason reason) {
            if (reason == QSystemTrayIcon::Context || reason == QSystemTrayIcon::Trigger
                || reason == QSystemTrayIcon::DoubleClick)
                queuePopup(true);
        });

        if (!registerIcons)
            return;
        connect(&m_engine, &Engine::trayDownloadItemsChanged, this, &TrayMenus::updateProgressIcon);
        connect(&m_engine, &Engine::updateNotificationRequested, this, [this](const QString &version) {
            m_mainIcon.showMessage(tr("Auralis update available"),
                                   tr("Version %1 is ready to review in Auralis.").arg(version),
                                   QSystemTrayIcon::Information);
        });
        connect(&m_mainIcon, &QSystemTrayIcon::messageClicked, this, [this] {
            m_activate();
            QMetaObject::invokeMethod(&m_root, "showUpdates");
        });
        m_mainIcon.setToolTip(QCoreApplication::applicationName());
        m_mainIcon.show();
        updateProgressIcon(downloadSnapshot());
    }

    void exercise(std::function<void(bool)> finish, int attemptsLeft = 3)
    {
        // A relaunched progress window can take focus from the tray popup while
        // the resumed download is still propagating to the QML snapshot.
        // Retry the complete menu checks after those events have settled.
        finish = [this, complete = std::move(finish), attemptsLeft](bool passed) mutable {
            if (passed || attemptsLeft <= 1) {
                complete(passed);
                return;
            }
            QTimer::singleShot(250, this, [this, complete = std::move(complete), attemptsLeft]() mutable {
                exercise(std::move(complete), attemptsLeft - 1);
            });
        };
        const QVariantList downloads = m_engine.dashboard().value(QStringLiteral("downloads")).toList();
        for (const auto &value : downloads) {
            const auto item = value.toMap();
            if (item.value(QStringLiteral("status")).toString() == QStringLiteral("Downloading")) {
                m_smokeDownloadId = item.value(QStringLiteral("id")).toULongLong();
                break;
            }
        }
        if (!m_smokeDownloadId) {
            finish(false);
            return;
        }

        m_mainIcon.activated(QSystemTrayIcon::Context);
        QTimer::singleShot(900, this, [this, finish = std::move(finish)]() mutable {
            const auto visible = m_popup && m_popup->isVisible();
            const bool hasOpen = visible && hasAction(*m_popup, tr("Open Auralis Download Manager"));
            const bool hasDownloads = visible && hasDownload(m_popup->actions(), m_smokeDownloadId);
            const bool hasSettings = visible && hasAction(*m_popup, tr("Settings"));
            if (m_popup)
                m_popup->close();
            if (!hasOpen || !hasDownloads || !hasSettings) {
                qWarning("Smoke: application tray could not show its commands and active download.");
                m_smokeDownloadId = 0;
                finish(false);
                return;
            }
            m_progressIcon.activated(QSystemTrayIcon::Context);
            QTimer::singleShot(900, this, [this, finish = std::move(finish)] {
                const bool passed = m_popup && m_popup->isVisible()
                    && hasDownload(m_popup->actions(), m_smokeDownloadId)
                    && !hasAction(*m_popup, tr("Settings"));
                if (m_popup)
                    m_popup->close();
                if (!passed)
                    qWarning("Smoke: transfer tray could not show the active download.");
                m_smokeDownloadId = 0;
                finish(passed);
            });
        });
    }

private:
    static bool hasAction(const QMenu &menu, const QString &text)
    {
        for (const auto *action : menu.actions()) {
            if (action->text() == text)
                return true;
        }
        return false;
    }

    static bool hasDownload(const QList<QAction *> &actions, qulonglong id)
    {
        for (const auto *action : actions) {
            if (action->data().toULongLong() == id
                || (action->menu() && hasDownload(action->menu()->actions(), id)))
                return true;
        }
        return false;
    }

    QVariantList downloadSnapshot() const
    {
        return qmlValue(&m_root, "trayDownloadItems").toList();
    }

    void updateProgressIcon(const QVariantList &items)
    {
        int hidden = 0;
        QString tip;
        for (const auto &value : items) {
            const auto item = value.toMap();
            if (item.value(QStringLiteral("hidden")).toBool()) {
                ++hidden;
                tip = tr("%1\n%2").arg(item.value(QStringLiteral("name")).toString(),
                                        item.value(QStringLiteral("details")).toString());
            }
        }
        if (hidden == 0) {
            m_progressIcon.hide();
            return;
        }
        tip = hidden == 1 ? tip.left(127) : tr("Auralis — %1 hidden download windows").arg(hidden);
        if (m_progressIcon.toolTip() != tip)
            m_progressIcon.setToolTip(tip);
        m_progressIcon.show();
    }

    void queuePopup(bool progress)
    {
        const auto position = QCursor::pos();
        // Explorer's tray callback can run inside a native menu dispatch. Create
        // and show a private Qt menu after the callback has returned.
        QTimer::singleShot(0, this, [this, progress, position] {
            if (m_popup)
                m_popup->close();
            m_popup = std::make_unique<GlassMenu>();
            const QVariantList items = downloadSnapshot();
            if (progress)
                addDownloads(*m_popup, items, true);
            else
                addMainCommands(*m_popup, items);
            styleTrayPopup(*m_popup, m_materialTheme, &m_glass);
            const auto icon = (progress ? m_progressIcon : m_mainIcon).geometry();
            const bool nearIcon = icon.adjusted(-8, -8, 8, 8).contains(position);
            m_popup->popup(icon.isValid() && !nearIcon ? icon.center() : position);
        });
    }

    static QMenu &addSubmenu(QMenu &menu, const QString &title, const QIcon &icon = {})
    {
        auto *submenu = new GlassMenu(&menu);
        submenu->setTitle(title);
        submenu->setIcon(icon);
        menu.addMenu(submenu);
        return *submenu;
    }

    void addDownloads(QMenu &menu, const QVariantList &items, bool hiddenOnly)
    {
        menu.setToolTipsVisible(true);
        QSet<qulonglong> ids;
        for (const auto &value : items) {
            const auto item = value.toMap();
            const auto id = item.value(QStringLiteral("id")).toULongLong();
            const bool hidden = item.value(QStringLiteral("hidden")).toBool() || id == m_smokeDownloadId;
            if (!id || ids.contains(id) || (hiddenOnly && !hidden))
                continue;
            ids.insert(id);

            const QString name = item.value(QStringLiteral("name")).toString();
            auto label = name.size() > 70 ? name.left(68) + QStringLiteral("…") : name;
            label.replace(QLatin1Char('&'), QStringLiteral("&&"));
            auto *action = menu.addAction(tr("%1 — %2").arg(label, item.value(QStringLiteral("summary")).toString()));
            action->setData(QVariant::fromValue(id));
            action->setToolTip(tr("%1\n%2").arg(name, item.value(QStringLiteral("details")).toString()));
            connect(action, &QAction::triggered, this, [this, id] {
                const QVariantList downloads = m_engine.dashboard().value(QStringLiteral("downloads")).toList();
                for (const auto &value : downloads) {
                    if (value.toMap().value(QStringLiteral("id")).toULongLong() == id) {
                        QMetaObject::invokeMethod(&m_root, "showDownload",
                            Q_ARG(QVariant, QVariant::fromValue(id)), Q_ARG(QVariant, QVariant(false)));
                        break;
                    }
                }
            });
        }
        if (ids.isEmpty())
            menu.addAction(hiddenOnly ? tr("No hidden download windows")
                                     : tr("No active or hidden downloads"))->setEnabled(false);
    }

    void addMainCommands(QMenu &menu, const QVariantList &items)
    {
        connect(menu.addAction(m_mainIcon.icon(), tr("Open Auralis Download Manager")),
                &QAction::triggered, this, m_activate);
        menu.addSeparator();

        const auto profile = qmlValue(m_materialTheme, "palette").toMap();
        const auto colors = qmlValue(m_materialTheme, "menuColors").toMap();
        const QColor activeInk = trayColor(colors, "highlightInk", Qt::white);
        const auto icon = [this, &profile, &activeInk](TrayGlyph glyph, const char *symbol, const QColor &fallback) {
            QVariant tone;
            if (m_materialTheme) {
                QMetaObject::invokeMethod(m_materialTheme, "actionColor", Q_RETURN_ARG(QVariant, tone),
                    Q_ARG(QVariant, QVariant(QString::fromLatin1(symbol))),
                    Q_ARG(QVariant, profile.value(QStringLiteral("light"))));
            }
            const QColor color = tone.value<QColor>();
            return trayActionIcon(glyph, color.isValid() ? color : fallback, activeInk);
        };
        const bool available = m_engine.ready() && !m_root.property("busy").toBool();
        const auto addCommand = [this, &menu](const QString &label, const char *method, const QIcon &glyph, bool enabled = true) {
            auto *action = menu.addAction(glyph, label);
            action->setEnabled(enabled);
            connect(action, &QAction::triggered, this, [this, method] {
                QMetaObject::invokeMethod(&m_root, method);
            });
        };
        addCommand(tr("Add new download…"), "addDownload", icon(TrayGlyph::Add, "add", QColor("#55f38e")), available);
        auto *batch = menu.addAction(tr("Add batch download…"));
        batch->setEnabled(available);
        connect(batch, &QAction::triggered, this, [this] {
            m_activate();
            QMetaObject::invokeMethod(&m_root, "showBatchDownload");
        });
        auto *clipboard = menu.addAction(tr("Add batch download from clipboard"));
        clipboard->setEnabled(available);
        connect(clipboard, &QAction::triggered, this, [this] {
            const QVariant text = QApplication::clipboard()->text();
            m_activate();
            QMetaObject::invokeMethod(&m_root, "showBatchDownloadFromClipboard", Q_ARG(QVariant, text));
        });

        addDownloads(addSubmenu(menu, tr("Downloads in progress"), m_progressIcon.icon()), items, false);
        menu.addSeparator();

        auto *limiter = &addSubmenu(menu, tr("Speed limiter"));
        limiter->setEnabled(available);
        auto *choices = new QActionGroup(limiter);
        const bool known = m_root.property("traySpeedLimiterKnown").toBool();
        const bool limiterOn = m_root.property("traySpeedLimiterOn").toBool();
        for (bool enable : {true, false}) {
            auto *action = limiter->addAction(enable ? tr("Turn on") : tr("Turn off"));
            action->setCheckable(true);
            action->setChecked(known && enable == limiterOn);
            choices->addAction(action);
            connect(action, &QAction::triggered, this, [this, enable] {
                QMetaObject::invokeMethod(&m_root, "setTraySpeedLimiter", Q_ARG(QVariant, QVariant(enable)));
            });
        }

        addCommand(tr("Scheduler"), "showScheduler", icon(TrayGlyph::Scheduler, "clock", QColor("#67e8e9")));
        const auto queue = m_engine.dashboard().value(QStringLiteral("queues")).toList().value(0).toMap();
        const bool running = queue.value(QStringLiteral("running")).toBool();
        auto *mainQueue = menu.addAction(running ? tr("Stop main download queue") : tr("Start main download queue"));
        mainQueue->setEnabled(available && !queue.isEmpty());
        connect(mainQueue, &QAction::triggered, this, [this, running] {
            QMetaObject::invokeMethod(&m_root, "setMainQueueRunningFromTray", Q_ARG(QVariant, QVariant(!running)));
        });
        addCommand(tr("Settings"), "showSettings", icon(TrayGlyph::Settings, "settings", QColor("#c09aff")));
        menu.addSeparator();
        const QIcon exitIcon = trayActionIcon(TrayGlyph::Exit, trayColor(colors, "danger", QColor("#ff7498")), activeInk);
        connect(menu.addAction(exitIcon, tr("Exit Auralis")), &QAction::triggered, this, [this] { m_engine.requestQuit(); });
    }

    Engine &m_engine;
    QObject &m_root;
    QPointer<QObject> m_materialTheme;
    DesktopGlass &m_glass;
    std::function<void()> m_activate;
    QSystemTrayIcon m_mainIcon;
    QSystemTrayIcon m_progressIcon;
    std::unique_ptr<QMenu> m_popup;
    qulonglong m_smokeDownloadId = 0;
};

void addBundledTools()
{
    const auto dir = QCoreApplication::applicationDirPath();
    if (QFileInfo::exists(QDir(dir).filePath(QStringLiteral("deno.exe"))))
        qputenv("PATH", QDir::toNativeSeparators(dir).toUtf8() + QDir::listSeparator().toLatin1() + qgetenv("PATH"));
}

int runDesktop(QApplication &app, int activeInterfaceScale, bool startHidden, bool exitRequest, bool smoke,
               QString &restartError);
}

int main(int argc, char **argv)
{
#ifdef Q_OS_WIN
    // Qt Quick's legacy --device option takes priority over setSceneGraphBackend().
    const auto argumentsEnd = std::remove_if(argv + 1, argv + argc, [](const char *argument) {
        return std::strncmp(argument, "--device=", sizeof("--device=") - 1) == 0;
    });
    argc = static_cast<int>(argumentsEnd - argv);
    argv[argc] = nullptr;
    if (argc == 2 && std::strcmp(argv[1], "--refresh-taskbar-icon") == 0) {
        QCoreApplication app(argc, argv);
        refreshTaskbarIcon();
        return 0;
    }
#endif
    bool smoke = false;
    for (int index = 1; index < argc; ++index) {
        if (std::strcmp(argv[index], "--engine-smoke") == 0) {
            smoke = true;
            qInstallMessageHandler(writeSmokeLog);
            qInfo("Smoke: constructing the Qt application.");
            break;
        }
    }
    QCoreApplication::setApplicationName(QStringLiteral("Auralis Download Manager"));
    QCoreApplication::setOrganizationName(QStringLiteral("Auralis"));
    if (smoke) {
        const QString profile = qEnvironmentVariable("MDM_DATA_DIR");
        if (profile.isEmpty() || !QDir::isAbsolutePath(profile)) {
            qCritical("Set an isolated, absolute MDM_DATA_DIR before running the engine smoke test.");
            return 2;
        }
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope,
                           QDir(profile).filePath(QStringLiteral("qt-settings")));
    }
    // Development runs keep their choices away from the installed app's.
    const QString ownSettings = qEnvironmentVariable("AURALIS_TEST_SETTINGS_DIR");
    if (!smoke && !ownSettings.isEmpty() && QDir::isAbsolutePath(ownSettings)) {
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, ownSettings);
    }
    const QByteArray inheritedScale = qgetenv("QT_SCALE_FACTOR");
    const int activeInterfaceScale = Typography::applyStartupInterfaceScale();
    QApplication app(argc, argv);
    // Qt caches the factor during startup. Restore the environment for child processes.
    if (activeInterfaceScale != 100) {
        if (inheritedScale.isNull())
            qunsetenv("QT_SCALE_FACTOR");
        else
            qputenv("QT_SCALE_FACTOR", inheritedScale);
    }
    app.setApplicationVersion(QStringLiteral(AURALIS_VERSION));
    QIcon appIcon(QStringLiteral(":/auralis/auralis.ico"));
    if (appIcon.availableSizes().isEmpty())
        appIcon = QIcon(QStringLiteral(":/auralis/auralis.png"));
    app.setWindowIcon(appIcon);
    app.setQuitOnLastWindowClosed(false);

    const QStringList arguments = app.arguments();
    if (smoke)
        qInfo("Smoke: Qt platform initialized.");
    const bool exitRequest = arguments.contains(QStringLiteral("--exit")) || arguments.contains(QStringLiteral("/exit"));
    bool startHidden = arguments.contains(QStringLiteral("--auralis-startup-minimized"));
#ifdef AURALIS_STORE_EDITION
    if (arguments.contains(QStringLiteral("--auralis-store-startup")))
        startHidden = QSettings().value(QStringLiteral("StoreStartup/mode"), QStringLiteral("minimized")) != QStringLiteral("window");
#endif

    const auto launchEnvironment = QProcessEnvironment::systemEnvironment();
    addBundledTools();
    QQuickStyle::setStyle(QStringLiteral("Basic"));
    QQuickWindow::setDefaultAlphaBuffer(true);

    QString restartError;
    const int code = runDesktop(app, activeInterfaceScale, startHidden, exitRequest, smoke, restartError);
    if (code != Engine::RestartExitCode)
        return code;

    QProcess relaunch;
    relaunch.setProgram(QCoreApplication::applicationFilePath());
    relaunch.setProcessEnvironment(launchEnvironment);
    if (relaunch.startDetached())
        return 0;

    QMessageBox::critical(nullptr, app.applicationName(), restartError);
    return 1;
}

namespace {
void seedFreshProfile(const QString &profile)
{
    const QDir directory(profile);
    for (const auto &history : {QStringLiteral("auralis-interface-version"), QStringLiteral("downloads.json"),
                                QStringLiteral("downloads.json.bak"), QStringLiteral("downloads.json.1.bak"),
                                QStringLiteral("downloads.json.2.bak")}) {
        const QFileInfo entry(directory.filePath(history));
        if (entry.exists() || entry.isSymLink())
            return;
    }

    QSettings settings;
    if (!settings.allKeys().isEmpty() || settings.status() != QSettings::NoError)
        return;
    QFile appearance(QStringLiteral(":/auralis/default-appearance.json"));
    if (!appearance.open(QIODevice::ReadOnly))
        return;
    settings.setValue(QStringLiteral("WindowAppearance/saved"), QString::fromUtf8(appearance.readAll()));
    settings.setValue(QStringLiteral("FirstLaunchSetup/languagePending"), true);
    settings.setValue(QStringLiteral("MainWindow/fullWidth"), 912);
    settings.setValue(QStringLiteral("MainWindow/fullHeight"), 627);
    settings.setValue(QStringLiteral("MainWindow/compactWidth"), 685);
    settings.setValue(QStringLiteral("MainWindow/compactHeight"), 410);
    settings.setValue(QStringLiteral("SettingsWindowLayout/initialWidth"), 1159);
    settings.setValue(QStringLiteral("SettingsWindowLayout/initialHeight"), 770);
    settings.setValue(QStringLiteral("TransferWindowLayout/compactView"), false);
    settings.setValue(QStringLiteral("TransferWindowLayout/initialCompactWidth"), 556);
    settings.setValue(QStringLiteral("TransferWindowLayout/initialCompactHeight"), 415);
    settings.setValue(QStringLiteral("TransferWindowLayout/initialExpandedWidth"), 807);
    settings.setValue(QStringLiteral("TransferWindowLayout/initialExpandedHeight"), 508);
    settings.setValue(QStringLiteral("DetachedWindowLayout/addDownloadWindow/width"), 758);
    settings.setValue(QStringLiteral("DetachedWindowLayout/addDownloadWindow/height"), 544);
    settings.setValue(QStringLiteral("DetachedWindowLayout/downloadCompleteWindow/width"), 649);
    settings.setValue(QStringLiteral("DetachedWindowLayout/downloadCompleteWindow/height"), 480);
    settings.setValue(QStringLiteral("UpdateNotices/automaticChecks"), true);
    settings.setValue(QStringLiteral("UpdateNotices/automaticInstall"), true);
    settings.setValue(QStringLiteral("UpdateNotices/presentation"), QStringLiteral("toast"));
    settings.setValue(QStringLiteral("Typography/interfaceScalePercent"), 105);
    settings.setValue(QStringLiteral("Typography/fontPreferences"), QVariantMap{
        {QStringLiteral("englishFamily"), QStringLiteral("Arial")},
        {QStringLiteral("arabicFamily"), QStringLiteral("Arial")},
        {QStringLiteral("sizePercent"), 105},
        {QStringLiteral("weight"), 400}
    });
    settings.sync();
}

int runDesktop(QApplication &app, int activeInterfaceScale, bool startHidden, bool exitRequest, bool smoke,
               QString &restartError)
{
    // Keep the lock until the engine and its workers have finished shutting down.
    std::optional<QLockFile> instanceLock;
#ifdef Q_OS_WIN
    QString rendererRecoveryPath;
    bool rendererSessionComplete = false;
    const auto rendererRecoveryCleanup = qScopeGuard([&] {
        if (rendererSessionComplete && !rendererRecoveryPath.isEmpty()
            && QFile::exists(rendererRecoveryPath) && !QFile::remove(rendererRecoveryPath)) {
            qWarning("Could not clear the DirectX 12 recovery marker.");
        }
    });
#endif
    // QML bindings must be destroyed before their native context objects.
    std::optional<Typography> typographyLifetime;
    std::optional<Engine> engineLifetime;
    DesktopGlass desktopGlass;
    WindowsBehind windowsBehind(&desktopGlass);
    // Icon lifts rest six seconds after the last input (MaterialTheme).
    InputActivity inputActivity(std::chrono::seconds(6));
    QQmlApplicationEngine qml;
    qml.addImageProvider(QStringLiteral("auralis-desktop"), new DesktopGlassImageProvider(&desktopGlass));
    qml.addImageProvider(QStringLiteral("auralis-behind"), new WindowsBehindImageProvider(&windowsBehind));
    Engine &engine = engineLifetime.emplace(&qml, startHidden, smoke);
    if (engine.dataDirectory().isEmpty()) {
        qWarning("Could not initialize the bundled downloader profile.");
        if (!smoke && !exitRequest)
            QMessageBox::critical(nullptr, app.applicationName(), QObject::tr("The bundled Rust downloader could not be opened. Reinstall Auralis."));
        return exitRequest ? 0 : 1;
    }

    const auto profileHash = QCryptographicHash::hash(QDir::cleanPath(engine.dataDirectory()).toUtf8(),
                                                       QCryptographicHash::Sha256).toHex().left(24);
    const QString serverName = QStringLiteral("AuralisQt-") + QString::fromLatin1(profileHash);
    const QString lockFile = QDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation))
                                 .filePath(serverName + QStringLiteral(".lock"));
    instanceLock.emplace(lockFile);
    instanceLock->setStaleLockTime(0);
    if (!instanceLock->tryLock(300)) {
        const bool forwarded = forwardToInstance(serverName, exitRequest ? QByteArrayLiteral("exit\n")
                                                                         : QByteArrayLiteral("activate\n"));
        if (!forwarded)
            qWarning() << "Could not acquire the application instance lock or contact its owner:" << instanceLock->error();
        return forwarded ? 0 : 1;
    }
    if (exitRequest)
        return 0;

    int activeInstanceConnections = 0;
    QLocalServer local;
    local.setSocketOptions(QLocalServer::UserAccessOption);
    local.setMaxPendingConnections(InstanceConnectionLimit);
    QLocalServer::removeServer(serverName);
    if (!local.listen(serverName)) {
        qWarning() << "Could not create the local application channel:" << local.errorString();
        return 1;
    }

#ifdef Q_OS_WIN
    auto graphicsApi = QSGRendererInterface::Direct3D11;
    if (!smoke)
        rendererRecoveryPath = QDir(engine.dataDirectory()).filePath(QStringLiteral("qt-directx12-session"));

    if (qgetenv("QSG_RHI_BACKEND") == QByteArrayLiteral("d3d12")) {
        QFile session(rendererRecoveryPath);
        if (smoke || (QDir().mkpath(engine.dataDirectory())
                      && session.open(QIODevice::WriteOnly | QIODevice::NewOnly))) {
            graphicsApi = QSGRendererInterface::Direct3D12;
        } else if (session.exists()) {
            qWarning("Starting with DirectX 11 after an unfinished or unresponsive DirectX 12 session.");
        } else {
            qWarning("Starting with DirectX 11 because the DirectX 12 recovery marker could not be written.");
        }
    }
    QQuickWindow::setSceneGraphBackend(QStringLiteral("rhi"));
    QQuickWindow::setGraphicsApi(graphicsApi);

    // Keep the marker if the GUI recovers from a sustained stall. The next launch can
    // switch renderers safely after the current session has saved its downloads.
    bool rendererStalled = false;
    ULONGLONG previousGuiTick = 0;
    QTimer rendererHeartbeat;
    if (!smoke && graphicsApi == QSGRendererInterface::Direct3D12
        && QueryUnbiasedInterruptTime(&previousGuiTick)) {
        QObject::connect(&rendererHeartbeat, &QTimer::timeout, &app, [&] {
            ULONGLONG now = 0;
            if (!QueryUnbiasedInterruptTime(&now))
                return;
            constexpr ULONGLONG stallThreshold = 15ULL * 10'000'000; // Fifteen seconds in 100 ns units.
            rendererStalled = rendererStalled || now - previousGuiTick >= stallThreshold;
            previousGuiTick = now;
        });
        rendererHeartbeat.start(1000);
    }
#endif

    seedFreshProfile(engine.dataDirectory());
    Typography &typography = typographyLifetime.emplace(activeInterfaceScale);
    if (smoke && qEnvironmentVariableIntValue("AURALIS_QT_RELEASE_FONTS") == 1) {
        for (const auto &options : {typography.englishFontOptions(), typography.arabicFontOptions()}) {
            for (const auto &entry : options) {
                const auto option = entry.toMap();
                if (option.value(QStringLiteral("bundled")).toBool()
                    && !option.value(QStringLiteral("available")).toBool()) {
                    qCritical() << "Could not load packaged interface font:" << option.value(QStringLiteral("label")).toString();
                    return 1;
                }
            }
        }
        qInfo("Smoke: all packaged interface fonts are available.");
    }
    engine.initializeInterfaceLanguage();
    qml.rootContext()->setContextProperty(QStringLiteral("engine"), &engine);
    qml.rootContext()->setContextProperty(QStringLiteral("typography"), &typography);
    qml.rootContext()->setContextProperty(QStringLiteral("desktopPicture"), &desktopGlass);
    qml.rootContext()->setContextProperty(QStringLiteral("windowsBehind"), &windowsBehind);
    qml.rootContext()->setContextProperty(QStringLiteral("inputActivity"), &inputActivity);
    if (smoke) qInfo("Smoke: loading the Qt interface.");
    qml.loadFromModule(QStringLiteral("Auralis"), QStringLiteral("Main"));
    if (qml.rootObjects().isEmpty())
        return 1;
    if (smoke) qInfo("Smoke: Qt interface loaded.");
    auto *root = qml.rootObjects().first();
    auto *window = qobject_cast<QWindow *>(root);
    if (!window)
        return 1;
    window->setIcon(app.windowIcon());

    const auto activate = [window] {
        if (!window->isVisible() || window->visibility() == QWindow::Minimized)
            window->showNormal();
        window->raise();
        window->requestActivate();
    };
    QObject::connect(&local, &QLocalServer::newConnection, &app, [&local, &engine, &activeInstanceConnections, activate] {
        while (auto *socket = local.nextPendingConnection()) {
            if (activeInstanceConnections >= InstanceConnectionLimit) {
                socket->abort();
                socket->deleteLater();
                continue;
            }
            ++activeInstanceConnections;
            socket->setReadBufferSize(InstanceMessageLimit);
            QObject::connect(socket, &QObject::destroyed, &local, [&activeInstanceConnections] {
                --activeInstanceConnections;
            });
            QObject::connect(socket, &QLocalSocket::disconnected, socket, &QLocalSocket::deleteLater);
            QTimer::singleShot(InstanceReadTimeoutMs, socket, [socket] {
                socket->abort();
                socket->deleteLater();
            });
            const auto handle = [socket, &engine, activate] {
                if (!socket->canReadLine()) {
                    if (socket->bytesAvailable() >= InstanceMessageLimit)
                        socket->disconnectFromServer();
                    return;
                }
                const auto command = socket->readLine(InstanceMessageLimit + 1).trimmed();
                if (command == "exit")
                    engine.requestQuit();
                else if (command == "activate")
                    activate();
                socket->disconnectFromServer();
            };
            QObject::connect(socket, &QLocalSocket::readyRead, socket, handle);
            handle();
        }
    });

    QObject::connect(&engine, &Engine::browserWindowRequested, root, [root, activate](const QString &target) {
        if (target == QStringLiteral("main")) {
            activate();
        } else if (target.startsWith(QStringLiteral("options:"))) {
            if (!QMetaObject::invokeMethod(root, "showBrowserSettings"))
                QMetaObject::invokeMethod(root, "showSettings");
        }
    });

    std::optional<TrayMenus> trayMenus;
    const bool registerTrayIcons = !smoke && engine.trayAvailable();
    if (registerTrayIcons || smoke)
        trayMenus.emplace(engine, *root,
            qml.singletonInstance<QObject *>(QStringLiteral("Auralis"), QStringLiteral("MaterialTheme")),
            desktopGlass, app.windowIcon(), activate, registerTrayIcons);

    std::unique_ptr<EngineSmoke> test;
    if (smoke) {
        qputenv("MDM_DOWNLOADS", QFile::encodeName(engine.dataDirectory()));
        test = std::make_unique<EngineSmoke>(engine, [&trayMenus](std::function<void(bool)> finish) {
            trayMenus->exercise(std::move(finish));
        });
    }
    QTimer::singleShot(0, &engine, &Engine::start);
    if (smoke) qInfo("Smoke: starting the Qt event loop and Rust service.");
    const int code = app.exec();
#ifdef Q_OS_WIN
    rendererSessionComplete = !rendererStalled && (code == 0 || code == Engine::RestartExitCode);
#endif
    if (smoke) qInfo("Smoke: event loop finished with exit code %d.", code);
    if (code == Engine::RestartExitCode)
        restartError = QCoreApplication::translate("AppRestart",
            "Could not restart Auralis. Open it again to apply the saved interface size.");
    return code;
}
}
