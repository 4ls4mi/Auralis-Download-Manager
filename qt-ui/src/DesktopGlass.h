#pragma once

#include <QAbstractNativeEventFilter>
#include <QImage>
#include <QMutex>
#include <QObject>
#include <QPointF>
#include <QQuickImageProvider>
#include <QPointer>
#include <QRect>
#include <QTimer>

class QWindow;

struct DesktopGlassComposition {
    QImage image;
    QRect virtualRect;
    QString signature;
    // A live wallpaper (Wallpaper Engine and the like) draws into a window behind the icons:
    // whether one was found, and a hash of its frame, to skip frames that did not change.
    bool liveFound = false;
    quint64 liveHash = 0;
};

// The picture HyperGlass bends and frosts. A live wallpaper program (Wallpaper Engine and the
// like) draws into a window behind the desktop icons: while one runs, its frames are read from
// that window. Otherwise it is the desktop picture of every monitor, composed at its place on the
// virtual desktop, the source Windows' own Mica reads. Menus and other pop-ups show this picture
// alone; the windows add the other apps behind them (see WindowsBehind).
class DesktopGlass : public QObject, public QAbstractNativeEventFilter
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    Q_PROPERTY(QRect virtualRect READ virtualRect NOTIFY changed)
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY watchingChanged)
    Q_PROPERTY(bool live READ live NOTIFY changed)

public:
    explicit DesktopGlass(QObject *parent = nullptr);
    ~DesktopGlass() override;

    bool available() const;
    int revision() const;
    QRect virtualRect() const;
    bool watching() const { return m_watching; }
    bool live() const { return m_live; }
    void setWatching(bool watching);
    QImage image() const;

    // The window's client origin on the virtual desktop and its device pixel ratio, both in
    // physical pixels, so the glass samples the wallpaper exactly behind the window.
    Q_INVOKABLE QVariantMap placement(QWindow *window) const;
    Q_INVOKABLE void reload();
    // A window whose glass should follow a live wallpaper. Frames are read only while one does.
    Q_INVOKABLE void follow(QWindow *window, bool following);

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

signals:
    void changed();
    void watchingChanged();

private:
    void finish(const DesktopGlassComposition &composition);
    void finishLive(const DesktopGlassComposition &frame, qint64 cost);
    void poll();
    void captureLive();
    void scheduleLive(int delay);

    mutable QMutex m_mutex;
    QImage m_image;
    QRect m_virtualRect;
    QString m_signature;
    int m_revision = 0;
    bool m_watching = false;
    bool m_loading = false;
    bool m_reloadAgain = false;
    bool m_live = false;
    bool m_capturing = false;
    quint64 m_liveHash = 0;
    int m_stillFrames = 0;
    int m_liveReads = 0;
    int m_liveFresh = 0;
    qint64 m_liveSpent = 0;
    QList<QPointer<QWindow>> m_followers;
    QTimer m_debounce;
    QTimer m_poll;
    QTimer m_liveTimer;
};

class DesktopGlassImageProvider : public QQuickImageProvider
{
public:
    explicit DesktopGlassImageProvider(DesktopGlass *glass);
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    DesktopGlass *m_glass;
};
