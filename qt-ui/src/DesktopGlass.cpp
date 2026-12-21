#include "DesktopGlass.h"

#include <QColor>
#include <QCoreApplication>
#include <QDebug>
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHash>
#include <QImageReader>
#include <QLoggingCategory>
#include <QMutexLocker>
#include <QPainter>
#include <QPointer>
#include <QVariantMap>
#include <QWindow>
#include <QtConcurrent/QtConcurrentRun>

#ifdef Q_OS_WIN
#include <windows.h>
#include <shobjidl.h>
#endif

// QT_LOGGING_RULES="auralis.glass.debug=true" shows what HyperGlass reads and when.
Q_LOGGING_CATEGORY(glassLog, "auralis.glass", QtInfoMsg)

namespace {

// The glass blurs what it shows, so a composite this size keeps every monitor sharp enough
// while one copy per window stays small on the GPU.
constexpr int MaximumSide = 1920;
// A live wallpaper is read about six times a second while it moves and Auralis is in front,
// half as often behind other programs, and once a second while it stands still (Wallpaper
// Engine pauses itself behind maximized windows). Reading never takes more than a fifth of
// the time between two reads.
constexpr int LiveInterval = 166;
constexpr int BackgroundInterval = 333;
constexpr int StillInterval = 1000;
constexpr int StillFramesBeforeSlowing = 8;
constexpr int CostShare = 5;
// Without a live wallpaper the desktop is looked at again this often, for one that starts later.
constexpr int ProbeInterval = 5000;

enum class Placement { Center, Tile, Stretch, Fit, Fill, Span };

struct MonitorPicture {
    QRect rect;
    QString path;
};

struct Layout {
    QRect virtualRect;
    QList<MonitorPicture> monitors;
    Placement placement = Placement::Fill;
    QColor background = QColor(0, 0, 0);
};

QString fileStamp(const QString &path)
{
    if (path.isEmpty())
        return QStringLiteral("-");
    const QFileInfo info(path);
    return path + QLatin1Char('@') + QString::number(info.size()) + QLatin1Char(':')
        + QString::number(info.lastModified().toMSecsSinceEpoch());
}

#ifdef Q_OS_WIN
QString transcodedWallpaper()
{
    const QString roaming = qEnvironmentVariable("APPDATA");
    return roaming.isEmpty() ? QString()
        : QDir(roaming).filePath(QStringLiteral("Microsoft/Windows/Themes/TranscodedWallpaper"));
}

Placement placementFor(DESKTOP_WALLPAPER_POSITION position)
{
    switch (position) {
    case DWPOS_CENTER: return Placement::Center;
    case DWPOS_TILE: return Placement::Tile;
    case DWPOS_STRETCH: return Placement::Stretch;
    case DWPOS_FIT: return Placement::Fit;
    case DWPOS_SPAN: return Placement::Span;
    default: return Placement::Fill;
    }
}

Layout readLayout()
{
    Layout layout;
    layout.virtualRect = QRect(GetSystemMetrics(SM_XVIRTUALSCREEN), GetSystemMetrics(SM_YVIRTUALSCREEN),
                               GetSystemMetrics(SM_CXVIRTUALSCREEN), GetSystemMetrics(SM_CYVIRTUALSCREEN));
    const COLORREF system = GetSysColor(COLOR_DESKTOP);
    layout.background = QColor(GetRValue(system), GetGValue(system), GetBValue(system));

    const HRESULT apartment = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    IDesktopWallpaper *wallpaper = nullptr;
    if (SUCCEEDED(CoCreateInstance(__uuidof(DesktopWallpaper), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&wallpaper)))) {
        UINT count = 0;
        if (SUCCEEDED(wallpaper->GetMonitorDevicePathCount(&count))) {
            for (UINT index = 0; index < count; ++index) {
                LPWSTR monitor = nullptr;
                if (FAILED(wallpaper->GetMonitorDevicePathAt(index, &monitor)) || !monitor)
                    continue;
                RECT bounds{};
                // A monitor that is listed but not attached has no rectangle.
                if (wallpaper->GetMonitorRECT(monitor, &bounds) == S_OK
                    && bounds.right > bounds.left && bounds.bottom > bounds.top) {
                    MonitorPicture picture{QRect(bounds.left, bounds.top, bounds.right - bounds.left,
                                                 bounds.bottom - bounds.top), {}};
                    LPWSTR path = nullptr;
                    if (SUCCEEDED(wallpaper->GetWallpaper(monitor, &path)) && path) {
                        picture.path = QDir::fromNativeSeparators(QString::fromWCharArray(path));
                        CoTaskMemFree(path);
                    }
                    layout.monitors.append(picture);
                }
                CoTaskMemFree(monitor);
            }
        }
        DESKTOP_WALLPAPER_POSITION position = DWPOS_FILL;
        if (SUCCEEDED(wallpaper->GetPosition(&position)))
            layout.placement = placementFor(position);
        COLORREF color = 0;
        if (SUCCEEDED(wallpaper->GetBackgroundColor(&color)))
            layout.background = QColor(GetRValue(color), GetGValue(color), GetBValue(color));
        wallpaper->Release();
    }
    if (SUCCEEDED(apartment))
        CoUninitialize();

    // Windows' own copy of the current picture covers a slideshow or a format Qt cannot read.
    const QString fallback = transcodedWallpaper();
    if (layout.monitors.isEmpty() && layout.virtualRect.isValid())
        layout.monitors.append({layout.virtualRect, fallback});
    for (auto &monitor : layout.monitors) {
        if (monitor.path.isEmpty() || !QFileInfo::exists(monitor.path))
            monitor.path = fallback;
    }
    return layout;
}
#else
// No portable interface reads the desktop picture outside Windows (GNOME keeps it in gsettings,
// KDE in its own scripts, macOS behind NSWorkspace), so HyperGlass falls back to the frosted
// panel finish there: available stays false.
Layout readLayout()
{
    return {};
}
#endif

QString signatureOf(const Layout &layout)
{
    QStringList parts{QStringLiteral("%1,%2,%3,%4").arg(layout.virtualRect.x()).arg(layout.virtualRect.y())
                          .arg(layout.virtualRect.width()).arg(layout.virtualRect.height()),
                      QString::number(int(layout.placement)), layout.background.name()};
    for (const auto &monitor : layout.monitors) {
        parts.append(QStringLiteral("%1,%2,%3,%4=").arg(monitor.rect.x()).arg(monitor.rect.y())
                         .arg(monitor.rect.width()).arg(monitor.rect.height()) + fileStamp(monitor.path));
    }
    return parts.join(QLatin1Char('|'));
}

// Where a picture of this size lands on a monitor, in physical desktop pixels.
QRectF pictureRect(Placement placement, const QRectF &area, const QSizeF &picture)
{
    if (picture.isEmpty())
        return {};
    QSizeF size = picture;
    switch (placement) {
    case Placement::Stretch:
        return area;
    case Placement::Fit:
        size = picture.scaled(area.size(), Qt::KeepAspectRatio);
        break;
    case Placement::Fill:
    case Placement::Span:
        size = picture.scaled(area.size(), Qt::KeepAspectRatioByExpanding);
        break;
    case Placement::Center:
    case Placement::Tile:
        break;
    }
    return QRectF(area.center() - QPointF(size.width() / 2, size.height() / 2), size);
}

QImage readPicture(const QString &path, const QSizeF &drawn, qreal scale)
{
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize native = reader.size();
    if (native.isValid() && !drawn.isEmpty()) {
        // Decode no larger than the composite needs: JPEG scales while it decodes.
        const QSize wanted = (drawn * scale * 1.25).toSize();
        if (wanted.width() < native.width() && wanted.height() < native.height())
            reader.setScaledSize(native.scaled(wanted, Qt::KeepAspectRatioByExpanding));
    }
    QImage picture = reader.read();
    if (picture.isNull() && !path.isEmpty())
        qWarning() << "HyperGlass could not read the desktop picture" << QFileInfo(path).fileName()
                   << reader.errorString();
    return picture;
}

#ifdef Q_OS_WIN
// Windows 11 24H2 keeps the wallpaper's WorkerW inside Progman, earlier versions keep it as a
// top-level window. A live wallpaper program puts its own window inside that WorkerW.
HWND liveWallpaperHost()
{
    const auto hostsPicture = [](HWND worker) {
        if (!IsWindowVisible(worker))
            return false;
        for (HWND child = GetWindow(worker, GW_CHILD); child; child = GetWindow(child, GW_HWNDNEXT)) {
            wchar_t name[64]{};
            GetClassNameW(child, name, 64);
            if (IsWindowVisible(child) && wcscmp(name, L"SHELLDLL_DefView") != 0)
                return true;
        }
        return false;
    };
    if (HWND progman = FindWindowW(L"Progman", nullptr)) {
        for (HWND worker = FindWindowExW(progman, nullptr, L"WorkerW", nullptr); worker;
             worker = FindWindowExW(progman, worker, L"WorkerW", nullptr)) {
            if (hostsPicture(worker))
                return worker;
        }
    }
    for (HWND worker = FindWindowExW(nullptr, nullptr, L"WorkerW", nullptr); worker;
         worker = FindWindowExW(nullptr, worker, L"WorkerW", nullptr)) {
        if (hostsPicture(worker))
            return worker;
    }
    return nullptr;
}

// Reads the live wallpaper's current frame. The window is drawn by the compositor itself
// (PW_RENDERFULLCONTENT), so windows in front of the desktop, Auralis included, are not in it.
DesktopGlassComposition captureLiveFrame(quint64 previousHash)
{
    DesktopGlassComposition result;
    result.signature = QStringLiteral("live");
    HWND host = liveWallpaperHost();
    RECT bounds{};
    if (!host || !GetWindowRect(host, &bounds) || bounds.right <= bounds.left || bounds.bottom <= bounds.top)
        return result;
    const QRect desktop(bounds.left, bounds.top, bounds.right - bounds.left, bounds.bottom - bounds.top);
    const qreal scale = qMin<qreal>(1, MaximumSide / qreal(qMax(desktop.width(), desktop.height())));
    const QSize target(qMax(1, qRound(desktop.width() * scale)), qMax(1, qRound(desktop.height() * scale)));

    HDC screen = GetDC(nullptr);
    HDC fullDc = CreateCompatibleDC(screen);
    HDC reducedDc = CreateCompatibleDC(screen);
    const auto section = [screen](const QSize &size, void **bits) {
        BITMAPINFO info{};
        info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
        info.bmiHeader.biWidth = size.width();
        info.bmiHeader.biHeight = -size.height();
        info.bmiHeader.biPlanes = 1;
        info.bmiHeader.biBitCount = 32;
        info.bmiHeader.biCompression = BI_RGB;
        return CreateDIBSection(screen, &info, DIB_RGB_COLORS, bits, nullptr, 0);
    };
    void *fullBits = nullptr;
    void *reducedBits = nullptr;
    HBITMAP full = section(desktop.size(), &fullBits);
    HBITMAP reduced = section(target, &reducedBits);
    QImage picture;
    if (full && reduced && fullDc && reducedDc) {
        HGDIOBJ oldFull = SelectObject(fullDc, full);
        HGDIOBJ oldReduced = SelectObject(reducedDc, reduced);
        if (PrintWindow(host, fullDc, PW_RENDERFULLCONTENT)) {
            SetStretchBltMode(reducedDc, HALFTONE);
            SetBrushOrgEx(reducedDc, 0, 0, nullptr);
            StretchBlt(reducedDc, 0, 0, target.width(), target.height(), fullDc, 0, 0,
                       desktop.width(), desktop.height(), SRCCOPY);
            GdiFlush();
            picture = QImage(static_cast<const uchar *>(reducedBits), target.width(), target.height(),
                             target.width() * 4, QImage::Format_RGB32).copy();
        }
        SelectObject(fullDc, oldFull);
        SelectObject(reducedDc, oldReduced);
    }
    if (full)
        DeleteObject(full);
    if (reduced)
        DeleteObject(reduced);
    if (fullDc)
        DeleteDC(fullDc);
    if (reducedDc)
        DeleteDC(reducedDc);
    ReleaseDC(nullptr, screen);
    if (picture.isNull())
        return result;

    // GDI leaves the alpha byte empty; a frame of nothing but black was not drawn at all.
    quint64 hash = 1469598103934665603ULL;
    bool drawn = false;
    for (int y = 0; y < picture.height(); ++y) {
        auto *line = reinterpret_cast<QRgb *>(picture.scanLine(y));
        for (int x = 0; x < picture.width(); ++x) {
            line[x] |= 0xff000000;
            if ((x + y * 7) % 61 == 0) {
                hash = (hash ^ line[x]) * 1099511628211ULL;
                drawn = drawn || (line[x] & 0x00ffffff) != 0;
            }
        }
    }
    if (!drawn)
        return result;
    result.liveFound = true;
    result.liveHash = hash;
    if (hash == previousHash)
        return result;
    result.virtualRect = desktop;
    result.image = std::move(picture);
    return result;
}
#endif

DesktopGlassComposition compose(const Layout &layout, const QString &signature)
{
    DesktopGlassComposition result;
    result.signature = signature;
    const QRect desktop = layout.virtualRect;
    for (const auto &monitor : layout.monitors)
        qCDebug(glassLog) << "monitor" << monitor.rect << "picture" << monitor.path;
    if (!desktop.isValid() || layout.monitors.isEmpty())
        return result;

    const qreal scale = qMin<qreal>(1, MaximumSide / qreal(qMax(desktop.width(), desktop.height())));
    QImage canvas(QSize(qMax(1, qRound(desktop.width() * scale)), qMax(1, qRound(desktop.height() * scale))),
                  QImage::Format_RGB32);
    canvas.fill(layout.background);
    QPainter painter(&canvas);
    painter.setRenderHint(QPainter::SmoothPixmapTransform);
    painter.scale(scale, scale);
    painter.translate(-desktop.topLeft());

    if (layout.placement == Placement::Span) {
        // One picture covers the box around every monitor.
        QRect bounds;
        for (const auto &monitor : layout.monitors)
            bounds |= monitor.rect;
        const QString path = layout.monitors.constFirst().path;
        const QSize native = QImageReader(path).size();
        const QRectF target = pictureRect(Placement::Span, bounds, native);
        const QImage picture = readPicture(path, target.size(), scale);
        if (!picture.isNull())
            painter.drawImage(target, picture);
    } else {
        QHash<QString, QImage> pictures;
        for (const auto &monitor : layout.monitors) {
            QImageReader probe(monitor.path);
            probe.setAutoTransform(true);
            QSize native = probe.size();
            if (native.isValid() && probe.transformation().testFlag(QImageIOHandler::TransformationRotate90))
                native.transpose();
            const QRectF target = pictureRect(layout.placement, monitor.rect, native);
            const QString key = monitor.path + QLatin1Char('#') + QString::number(target.width());
            if (!pictures.contains(key))
                pictures.insert(key, readPicture(monitor.path, target.size(), scale));
            const QImage &picture = pictures[key];
            if (picture.isNull())
                continue;
            painter.save();
            painter.setClipRect(monitor.rect);
            if (layout.placement == Placement::Tile) {
                const QSizeF tile = native.isValid() ? QSizeF(native) : QSizeF(picture.size());
                for (qreal y = monitor.rect.top(); y < monitor.rect.bottom(); y += tile.height())
                    for (qreal x = monitor.rect.left(); x < monitor.rect.right(); x += tile.width())
                        painter.drawImage(QRectF(QPointF(x, y), tile), picture);
            } else {
                painter.drawImage(target, picture);
            }
            painter.restore();
        }
    }
    painter.end();

    result.image = std::move(canvas);
    result.virtualRect = desktop;
    return result;
}

} // namespace

DesktopGlass::DesktopGlass(QObject *parent)
    : QObject(parent)
{
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(450);
    connect(&m_debounce, &QTimer::timeout, this, &DesktopGlass::reload);
    // A slideshow can change the picture without telling the open windows.
    m_poll.setInterval(30000);
    connect(&m_poll, &QTimer::timeout, this, &DesktopGlass::poll);
    m_liveTimer.setSingleShot(true);
    connect(&m_liveTimer, &QTimer::timeout, this, &DesktopGlass::captureLive);
    QCoreApplication::instance()->installNativeEventFilter(this);
}

DesktopGlass::~DesktopGlass()
{
    if (auto *application = QCoreApplication::instance())
        application->removeNativeEventFilter(this);
}

bool DesktopGlass::available() const
{
    QMutexLocker lock(&m_mutex);
    return !m_image.isNull();
}

int DesktopGlass::revision() const
{
    return m_revision;
}

QRect DesktopGlass::virtualRect() const
{
    QMutexLocker lock(&m_mutex);
    return m_virtualRect;
}

QImage DesktopGlass::image() const
{
    QMutexLocker lock(&m_mutex);
    return m_image;
}

void DesktopGlass::setWatching(bool watching)
{
    if (m_watching == watching)
        return;
    m_watching = watching;
    qCDebug(glassLog) << "watching the desktop picture:" << watching;
    if (watching) {
        m_poll.start();
        reload();
        scheduleLive(0);
    } else {
        m_poll.stop();
        m_debounce.stop();
        m_liveTimer.stop();
        m_live = false;
        m_liveHash = 0;
        m_stillFrames = 0;
    }
    emit watchingChanged();
}

void DesktopGlass::follow(QWindow *window, bool following)
{
    if (!window)
        return;
    m_followers.removeIf([](const QPointer<QWindow> &follower) { return follower.isNull(); });
    const bool listed = m_followers.contains(window);
    if (following == listed)
        return;
    if (following)
        m_followers.append(window);
    else
        m_followers.removeAll(window);
    qCDebug(glassLog) << "windows following the live wallpaper:" << m_followers.size();
    scheduleLive(0);
}

void DesktopGlass::scheduleLive(int delay)
{
#ifdef Q_OS_WIN
    m_followers.removeIf([](const QPointer<QWindow> &follower) { return follower.isNull(); });
    if (!m_watching || m_followers.isEmpty()) {
        m_liveTimer.stop();
        return;
    }
    // A read in progress schedules the next one when it ends.
    if (m_capturing)
        return;
    if (!m_liveTimer.isActive() || m_liveTimer.remainingTime() > delay)
        m_liveTimer.start(delay);
#else
    // Live wallpaper programs draw into a desktop window only on Windows; elsewhere the glass
    // has no picture to show (see readLayout).
    Q_UNUSED(delay);
#endif
}

void DesktopGlass::captureLive()
{
#ifdef Q_OS_WIN
    if (m_capturing)
        return;
    m_capturing = true;
    QPointer<DesktopGlass> self(this);
    const quint64 previous = m_liveHash;
    (void)QtConcurrent::run([self, previous] {
        QElapsedTimer clock;
        clock.start();
        const DesktopGlassComposition frame = captureLiveFrame(previous);
        const qint64 cost = clock.elapsed();
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, frame, cost] {
            if (self)
                self->finishLive(frame, cost);
        }, Qt::QueuedConnection);
    });
#endif
}

void DesktopGlass::finishLive(const DesktopGlassComposition &frame, qint64 cost)
{
    m_capturing = false;
    ++m_liveReads;
    m_liveSpent += cost;
    if (!frame.image.isNull())
        ++m_liveFresh;
    if (m_liveReads == 40) {
        qCDebug(glassLog) << "live wallpaper: 40 reads," << m_liveFresh << "new pictures," << m_liveSpent / 40 << "ms each";
        m_liveReads = 0;
        m_liveFresh = 0;
        m_liveSpent = 0;
    }
    if (!frame.liveFound) {
        if (m_live) {
            qCDebug(glassLog) << "the live wallpaper is gone; back to the desktop picture";
            m_live = false;
            m_liveHash = 0;
            m_stillFrames = 0;
            // The desktop picture is read again even when Windows still names the same file.
            m_signature.clear();
            reload();
        }
        scheduleLive(ProbeInterval);
        return;
    }
    m_liveHash = frame.liveHash;
    if (!frame.image.isNull()) {
        if (!m_live)
            qCDebug(glassLog) << "reading the live wallpaper" << frame.virtualRect << "in" << cost << "ms";
        {
            QMutexLocker lock(&m_mutex);
            m_image = frame.image;
            m_virtualRect = frame.virtualRect;
        }
        m_live = true;
        m_stillFrames = 0;
        ++m_revision;
        emit changed();
    } else {
        ++m_stillFrames;
    }
    const bool inFront = QGuiApplication::applicationState() == Qt::ApplicationActive;
    const int pace = m_stillFrames >= StillFramesBeforeSlowing ? StillInterval
                                                               : (inFront ? LiveInterval : BackgroundInterval);
    scheduleLive(qMax<int>(pace, int(cost * CostShare)));
}

QVariantMap DesktopGlass::placement(QWindow *window) const
{
    QVariantMap result{{QStringLiteral("x"), 0.0}, {QStringLiteral("y"), 0.0},
                       {QStringLiteral("scale"), window ? window->devicePixelRatio() : 1.0}};
    if (!window || !window->handle())
        return result;
#ifdef Q_OS_WIN
    POINT origin{0, 0};
    if (ClientToScreen(reinterpret_cast<HWND>(window->winId()), &origin)) {
        result.insert(QStringLiteral("x"), double(origin.x));
        result.insert(QStringLiteral("y"), double(origin.y));
    }
#else
    const QPoint origin = window->mapToGlobal(QPoint(0, 0));
    result.insert(QStringLiteral("x"), origin.x() * window->devicePixelRatio());
    result.insert(QStringLiteral("y"), origin.y() * window->devicePixelRatio());
#endif
    return result;
}

void DesktopGlass::reload()
{
    if (m_loading) {
        m_reloadAgain = true;
        return;
    }
    m_loading = true;
    QPointer<DesktopGlass> self(this);
    const QString previous = m_signature;
    const bool force = m_image.isNull();
    (void)QtConcurrent::run([self, previous, force] {
        const Layout layout = readLayout();
        const QString signature = signatureOf(layout);
        // An unchanged desktop keeps its picture: only the signature comes back.
        const DesktopGlassComposition composition = force || signature != previous
            ? compose(layout, signature) : DesktopGlassComposition{{}, {}, signature};
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, composition] {
            if (self)
                self->finish(composition);
        }, Qt::QueuedConnection);
    });
}

void DesktopGlass::poll()
{
    if (m_watching)
        reload();
}

void DesktopGlass::finish(const DesktopGlassComposition &composition)
{
    m_loading = false;
    qCDebug(glassLog) << "desktop picture" << (composition.image.isNull() ? "unchanged or unreadable" : "composed")
                      << composition.image.size() << "virtual desktop" << composition.virtualRect;
    m_signature = composition.signature;
    // While a live wallpaper shows, the picture Windows keeps behind it stays out of the glass.
    if (!composition.image.isNull() && !m_live) {
        {
            QMutexLocker lock(&m_mutex);
            m_image = composition.image;
            m_virtualRect = composition.virtualRect;
        }
        ++m_revision;
        emit changed();
    }
    if (m_reloadAgain) {
        m_reloadAgain = false;
        reload();
    }
}

bool DesktopGlass::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result)
{
    Q_UNUSED(result);
#ifdef Q_OS_WIN
    if (!m_watching || eventType != "windows_generic_MSG" || !message)
        return false;
    const auto *msg = static_cast<const MSG *>(message);
    // The broadcast reaches every top-level window, so one change starts one reload.
    if ((msg->message == WM_SETTINGCHANGE && msg->wParam == SPI_SETDESKWALLPAPER)
        || msg->message == WM_DISPLAYCHANGE)
        m_debounce.start();
#else
    Q_UNUSED(eventType);
    Q_UNUSED(message);
#endif
    return false;
}

DesktopGlassImageProvider::DesktopGlassImageProvider(DesktopGlass *glass)
    : QQuickImageProvider(QQuickImageProvider::Image)
    , m_glass(glass)
{
}

QImage DesktopGlassImageProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    Q_UNUSED(id);
    Q_UNUSED(requestedSize);
    const QImage picture = m_glass ? m_glass->image() : QImage();
    if (size)
        *size = picture.size();
    return picture;
}
