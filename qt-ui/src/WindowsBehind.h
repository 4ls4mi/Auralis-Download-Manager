#pragma once

#include <QHash>
#include <QImage>
#include <QMutex>
#include <QObject>
#include <QPointer>
#include <QQuickImageProvider>
#include <QRect>
#include <QThread>

class DesktopGlass;
class QWindow;
class WindowsBehindReader;

// What really lies behind an Auralis window: the other windows on the screen, over the desktop
// picture. HyperGlass bends and frosts it, so other apps show through the windows and are
// mirrored along their edges, where a window in front that reaches past the edge joins them. Each
// window is read from its own
// surface, so Auralis never sees itself and stays visible to screenshots. The pictures stay in
// memory, one per window, and a window that forbids capture is left out.
class WindowsBehind : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool supported READ supported CONSTANT)

public:
    explicit WindowsBehind(DesktopGlass *desktop, QObject *parent = nullptr);
    ~WindowsBehind() override;

    bool supported() const { return m_supported; }
    // Reads what is behind this window for as long as it follows. A window that stops keeps the
    // picture it had, until the window is gone.
    Q_INVOKABLE void follow(QWindow *window, bool following);
    // The name of this window's pictures at the "auralis-behind" image provider.
    Q_INVOKABLE QString key(QWindow *window) const;
    QImage image(const QString &key) const;

    bool eventFilter(QObject *watched, QEvent *event) override;

signals:
    // A new picture, and the part of the virtual desktop it shows in physical pixels. An empty
    // rectangle: no other window is behind, the desktop picture is all there is to see.
    void pictureChanged(QWindow *window, int revision, QRect rect);

private:
    void receive(quint64 key, const QImage &image, const QRect &rect);
    void attach(QWindow *window);

    mutable QMutex m_mutex;
    QHash<quint64, QImage> m_images;
    QHash<quint64, QPointer<QWindow>> m_windows;
    bool m_supported = false;
    int m_revision = 0;
    QThread m_thread;
    WindowsBehindReader *m_reader = nullptr;
};

class WindowsBehindImageProvider : public QQuickImageProvider
{
public:
    explicit WindowsBehindImageProvider(WindowsBehind *behind);
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    WindowsBehind *m_behind;
};
