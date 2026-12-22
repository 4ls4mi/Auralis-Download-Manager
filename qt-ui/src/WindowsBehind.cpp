#include "WindowsBehind.h"
#include "DesktopGlass.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QEvent>
#include <QGuiApplication>
#include <QLoggingCategory>
#include <QMutexLocker>
#include <QPainter>
#include <QPlatformSurfaceEvent>
#include <QTimer>
#include <QWindow>

#include <algorithm>
#include <atomic>
#include <map>
#include <memory>
#include <vector>

#if defined(Q_OS_WIN) && defined(_MSC_VER)
#define AURALIS_READS_WINDOWS
#include <windows.h>
#include <d3d11_4.h>
#include <dwmapi.h>
#include <dxgi1_2.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Metadata.h>
#include <winrt/Windows.Graphics.Capture.h>
#include <winrt/Windows.Graphics.DirectX.h>
#include <winrt/Windows.Graphics.DirectX.Direct3D11.h>
#include <windows.graphics.capture.interop.h>
#include <windows.graphics.directx.direct3d11.interop.h>
#endif

// QT_LOGGING_RULES="auralis.behind.debug=true" shows how many windows are read and what it costs.
Q_LOGGING_CATEGORY(behindLog, "auralis.behind", QtInfoMsg)

#ifdef AURALIS_READS_WINDOWS
namespace Capture = winrt::Windows::Graphics::Capture;
namespace Surfaces = winrt::Windows::Graphics::DirectX;
using winrt::check_hresult;
using winrt::com_ptr;

namespace {

// Beyond the window's own edge, for the mirroring rim and for a window on the move.
constexpr int Margin = 96;
// The glass frosts what it shows; larger pictures are halved until they fit.
constexpr int LongestSide = 1000;
constexpr size_t MostWindows = 8;
constexpr int MovingInterval = 16;
constexpr int Interval = 40;
constexpr int BackgroundInterval = 100;
constexpr int StillInterval = 120;
constexpr int StillReads = 12;
// A window that has not drawn yet holds the picture back for this long at most.
constexpr int FirstFrameWait = 400;
constexpr int MostFailures = 3;

bool borderlessCapture()
{
    try {
        // Before Windows 11 every window being read gets a yellow border: there the glass keeps
        // to the desktop picture.
        return Capture::GraphicsCaptureSession::IsSupported()
            && winrt::Windows::Foundation::Metadata::ApiInformation::IsPropertyPresent(
                L"Windows.Graphics.Capture.GraphicsCaptureSession", L"IsBorderRequired");
    } catch (const winrt::hresult_error &) {
        return false;
    }
}

struct Source {
    Capture::GraphicsCaptureItem item{nullptr};
    Capture::Direct3D11CaptureFramePool pool{nullptr};
    Capture::GraphicsCaptureSession session{nullptr};
    winrt::Windows::Graphics::SizeInt32 size{};
    com_ptr<ID3D11Texture2D> picture;
    QSize pictureSize;
    quint64 serial = 0;
    bool refused = false;
    bool wanted = false;
    QElapsedTimer age;

    ~Source() { close(); }
    void close()
    {
        try {
            if (session)
                session.Close();
            if (pool)
                pool.Close();
        } catch (const winrt::hresult_error &) {
            // The window behind closed first.
        }
        session = nullptr;
        pool = nullptr;
        item = nullptr;
    }
};

struct Layer {
    HWND window;
    QRect rect;
    quint64 serial;
    bool inFront = false;
    bool operator==(const Layer &) const = default;
};

struct Follower {
    HWND window;
    QRect area;
    std::vector<Layer> layers;
    qint64 desktop = 0;
    bool fresh = true;
    com_ptr<ID3D11Texture2D> canvas;
    com_ptr<ID3D11RenderTargetView> target;
    com_ptr<ID3D11ShaderResourceView> view;
    com_ptr<ID3D11Texture2D> readback;
    QSize canvasSize;
    int level = 0;
};

QRect clientArea(HWND window)
{
    RECT client{};
    POINT origin{0, 0};
    if (!IsWindowVisible(window) || IsIconic(window) || !GetClientRect(window, &client)
        || !ClientToScreen(window, &origin))
        return {};
    return QRect(origin.x, origin.y, client.right, client.bottom);
}

bool showsSomething(HWND window)
{
    if (!IsWindowVisible(window) || IsIconic(window))
        return false;
    // Shadows, overlays and helper windows; the taskbar is one of them.
    if (GetWindowLongPtrW(window, GWL_EXSTYLE) & (WS_EX_TOOLWINDOW | WS_EX_TRANSPARENT))
        return false;
    DWORD cloaked = 0;
    if (SUCCEEDED(DwmGetWindowAttribute(window, DWMWA_CLOAKED, &cloaked, sizeof cloaked)) && cloaked)
        return false;
    DWORD affinity = 0;
    if (GetWindowDisplayAffinity(window, &affinity) && affinity != WDA_NONE)
        return false;
    wchar_t name[64]{};
    GetClassNameW(window, name, 64);
    return wcscmp(name, L"Progman") != 0 && wcscmp(name, L"WorkerW") != 0;
}

// The windows under this one that reach into the area, front to back, down to one that covers it.
std::vector<Layer> windowsUnder(HWND window, const QRect &area)
{
    std::vector<Layer> layers;
    for (HWND next = GetWindow(window, GW_HWNDNEXT); next && layers.size() < MostWindows;
         next = GetWindow(next, GW_HWNDNEXT)) {
        if (!showsSomething(next))
            continue;
        RECT frame{};
        if (FAILED(DwmGetWindowAttribute(next, DWMWA_EXTENDED_FRAME_BOUNDS, &frame, sizeof frame)))
            continue;
        const QRect rect(frame.left, frame.top, frame.right - frame.left, frame.bottom - frame.top);
        if (!rect.intersects(area))
            continue;
        layers.push_back({next, rect, 0, false});
        if (rect.contains(area))
            break;
    }
    return layers;
}

// The other programs' windows in front of this one that reach past its edge, front to back. What
// they cover inside the window stays out of the glass; past the edge they are what its rim faces.
// Auralis's own windows are left out: two that mirrored each other would never come to rest.
std::vector<Layer> windowsBeside(HWND window, const QRect &area, const QRect &client)
{
    std::vector<Layer> layers;
    for (HWND next = GetWindow(window, GW_HWNDPREV); next && layers.size() < MostWindows;
         next = GetWindow(next, GW_HWNDPREV)) {
        DWORD process = 0;
        GetWindowThreadProcessId(next, &process);
        if (process == GetCurrentProcessId() || !showsSomething(next))
            continue;
        RECT frame{};
        if (FAILED(DwmGetWindowAttribute(next, DWMWA_EXTENDED_FRAME_BOUNDS, &frame, sizeof frame)))
            continue;
        const QRect rect(frame.left, frame.top, frame.right - frame.left, frame.bottom - frame.top);
        const QRect reach = rect.intersected(area);
        if (!reach.isEmpty() && !client.contains(reach))
            layers.push_back({next, rect, 0, true});
    }
    std::reverse(layers.begin(), layers.end());
    return layers;
}

} // namespace

class WindowsBehindReader : public QObject
{
    Q_OBJECT

public:
    explicit WindowsBehindReader(DesktopGlass *desktop)
        : m_desktop(desktop)
        , m_timer(new QTimer(this))
    {
        m_timer->setSingleShot(true);
        connect(m_timer, &QTimer::timeout, this, &WindowsBehindReader::read);
    }

    std::atomic_bool inFront = true;

public slots:
    void start(quint64 key, quint64 window)
    {
        const HWND handle = reinterpret_cast<HWND>(window);
        const auto known = m_followers.find(key);
        if (known != m_followers.end() && known->second.window == handle)
            return;
        m_followers[key] = Follower{handle};
        m_failures = 0;
        m_still = 0;
        m_timer->start(0);
    }

    void stop(quint64 key)
    {
        m_followers.erase(key);
        if (m_followers.empty())
            release();
    }

    void release()
    {
        m_timer->stop();
        m_sources.clear();
        for (auto &[key, follower] : m_followers)
            follower = Follower{follower.window};
        m_context = nullptr;
        m_device = nullptr;
        m_runtimeDevice = nullptr;
    }

signals:
    void pictureRead(quint64 key, const QImage &image, const QRect &rect);

private:
    void prepare()
    {
        if (m_device)
            return;
        if (!m_apartment) {
            winrt::init_apartment(winrt::apartment_type::multi_threaded);
            m_apartment = true;
        }
        check_hresult(D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT,
                                        nullptr, 0, D3D11_SDK_VERSION, m_device.put(), nullptr, m_context.put()));
        // The frame pools copy into their textures from their own threads.
        m_context.as<ID3D11Multithread>()->SetMultithreadProtected(TRUE);
        com_ptr<::IInspectable> inspectable;
        check_hresult(CreateDirect3D11DeviceFromDXGIDevice(m_device.as<IDXGIDevice>().get(), inspectable.put()));
        m_runtimeDevice = inspectable.as<Surfaces::Direct3D11::IDirect3DDevice>();
    }

    Source &source(HWND window)
    {
        auto &entry = m_sources[window];
        if (entry)
            return *entry;
        entry = std::make_unique<Source>();
        entry->age.start();
        try {
            const auto interop = winrt::get_activation_factory<Capture::GraphicsCaptureItem, IGraphicsCaptureItemInterop>();
            check_hresult(interop->CreateForWindow(window, winrt::guid_of<Capture::GraphicsCaptureItem>(),
                                                   winrt::put_abi(entry->item)));
            entry->size = entry->item.Size();
            entry->pool = Capture::Direct3D11CaptureFramePool::CreateFreeThreaded(
                m_runtimeDevice, Surfaces::DirectXPixelFormat::B8G8R8A8UIntNormalized, 2, entry->size);
            entry->session = entry->pool.CreateCaptureSession(entry->item);
            entry->session.IsCursorCaptureEnabled(false);
            entry->session.IsBorderRequired(false);
            entry->session.StartCapture();
        } catch (const winrt::hresult_error &) {
            // Some system windows cannot be read: the glass shows what is under them.
            entry->close();
            entry->refused = true;
        }
        return *entry;
    }

    void update(Source &source)
    {
        if (!source.pool)
            return;
        Capture::Direct3D11CaptureFrame frame{nullptr};
        while (auto next = source.pool.TryGetNextFrame()) {
            if (frame)
                frame.Close();
            frame = next;
        }
        if (!frame)
            return;
        const auto access = frame.Surface().as<::Windows::Graphics::DirectX::Direct3D11::IDirect3DDxgiInterfaceAccess>();
        com_ptr<ID3D11Texture2D> texture;
        check_hresult(access->GetInterface(winrt::guid_of<ID3D11Texture2D>(), texture.put_void()));
        D3D11_TEXTURE2D_DESC shape{};
        texture->GetDesc(&shape);
        const auto content = frame.ContentSize();
        if (source.picture) {
            D3D11_TEXTURE2D_DESC kept{};
            source.picture->GetDesc(&kept);
            if (kept.Width != shape.Width || kept.Height != shape.Height)
                source.picture = nullptr;
        }
        if (!source.picture) {
            shape.MipLevels = 1;
            shape.ArraySize = 1;
            shape.Usage = D3D11_USAGE_DEFAULT;
            shape.BindFlags = D3D11_BIND_SHADER_RESOURCE;
            shape.CPUAccessFlags = 0;
            shape.MiscFlags = 0;
            check_hresult(m_device->CreateTexture2D(&shape, nullptr, source.picture.put()));
        }
        m_context->CopyResource(source.picture.get(), texture.get());
        source.pictureSize = QSize(qMin<int>(content.Width, shape.Width), qMin<int>(content.Height, shape.Height));
        ++source.serial;
        frame.Close();
        if (content.Width != source.size.Width || content.Height != source.size.Height) {
            source.size = content;
            if (content.Width > 0 && content.Height > 0)
                source.pool.Recreate(m_runtimeDevice, Surfaces::DirectXPixelFormat::B8G8R8A8UIntNormalized, 2, content);
        }
    }

    void makeCanvas(Follower &follower)
    {
        const QSize size = follower.area.size();
        if (follower.canvas && follower.canvasSize == size)
            return;
        follower.canvas = nullptr;
        follower.target = nullptr;
        follower.view = nullptr;
        follower.readback = nullptr;
        follower.canvasSize = size;
        follower.level = 0;
        while ((qMax(size.width(), size.height()) >> follower.level) > LongestSide)
            ++follower.level;
        D3D11_TEXTURE2D_DESC shape{};
        shape.Width = UINT(size.width());
        shape.Height = UINT(size.height());
        shape.MipLevels = UINT(follower.level + 1);
        shape.ArraySize = 1;
        shape.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
        shape.SampleDesc.Count = 1;
        shape.Usage = D3D11_USAGE_DEFAULT;
        shape.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
        shape.MiscFlags = D3D11_RESOURCE_MISC_GENERATE_MIPS;
        check_hresult(m_device->CreateTexture2D(&shape, nullptr, follower.canvas.put()));
        check_hresult(m_device->CreateRenderTargetView(follower.canvas.get(), nullptr, follower.target.put()));
        check_hresult(m_device->CreateShaderResourceView(follower.canvas.get(), nullptr, follower.view.put()));
        shape.Width = qMax(1u, shape.Width >> follower.level);
        shape.Height = qMax(1u, shape.Height >> follower.level);
        shape.MipLevels = 1;
        shape.Usage = D3D11_USAGE_STAGING;
        shape.BindFlags = 0;
        shape.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
        shape.MiscFlags = 0;
        check_hresult(m_device->CreateTexture2D(&shape, nullptr, follower.readback.put()));
    }

    QImage compose(Follower &follower)
    {
        makeCanvas(follower);
        const float clear[4]{0, 0, 0, 0};
        m_context->ClearRenderTargetView(follower.target.get(), clear);
        const QRect all = follower.area;
        const QRect client = all.adjusted(Margin, Margin, -Margin, -Margin);
        const auto draw = [&](const Layer &layer, const QRect &clip) {
            const Source &from = *m_sources.at(layer.window);
            if (!from.picture)
                return;
            const QRect part = layer.rect.intersected(clip).intersected(QRect(layer.rect.topLeft(), from.pictureSize));
            if (part.isEmpty())
                return;
            const QPoint inWindow = part.topLeft() - layer.rect.topLeft();
            const QPoint inArea = part.topLeft() - all.topLeft();
            const D3D11_BOX box{UINT(inWindow.x()), UINT(inWindow.y()), 0,
                                UINT(inWindow.x() + part.width()), UINT(inWindow.y() + part.height()), 1};
            m_context->CopySubresourceRegion(follower.canvas.get(), 0, UINT(inArea.x()), UINT(inArea.y()), 0,
                                             from.picture.get(), 0, &box);
        };
        for (auto layer = follower.layers.rbegin(); layer != follower.layers.rend(); ++layer) {
            if (!layer->inFront) {
                draw(*layer, all);
                continue;
            }
            draw(*layer, QRect(all.left(), all.top(), all.width(), Margin));
            draw(*layer, QRect(all.left(), client.bottom() + 1, all.width(), Margin));
            draw(*layer, QRect(all.left(), client.top(), Margin, client.height()));
            draw(*layer, QRect(client.right() + 1, client.top(), Margin, client.height()));
        }
        if (follower.level > 0)
            m_context->GenerateMips(follower.view.get());
        m_context->CopySubresourceRegion(follower.readback.get(), 0, 0, 0, 0, follower.canvas.get(),
                                         UINT(follower.level), nullptr);
        D3D11_TEXTURE2D_DESC shape{};
        follower.readback->GetDesc(&shape);
        D3D11_MAPPED_SUBRESOURCE mapped{};
        check_hresult(m_context->Map(follower.readback.get(), 0, D3D11_MAP_READ, 0, &mapped));
        const QImage windows(static_cast<const uchar *>(mapped.pData), int(shape.Width), int(shape.Height),
                             qsizetype(mapped.RowPitch), QImage::Format_ARGB32_Premultiplied);

        // The desktop shows where no window is, at rounded corners and through see-through windows.
        QImage picture(windows.size(), QImage::Format_RGB32);
        picture.fill(Qt::black);
        const QImage desktop = m_desktop->image();
        const QRect whole = m_desktop->virtualRect();
        QPainter painter(&picture);
        if (!desktop.isNull() && whole.isValid()) {
            const qreal across = qreal(desktop.width()) / whole.width();
            const qreal down = qreal(desktop.height()) / whole.height();
            const QRectF from((follower.area.x() - whole.x()) * across, (follower.area.y() - whole.y()) * down,
                              follower.area.width() * across, follower.area.height() * down);
            painter.setRenderHint(QPainter::SmoothPixmapTransform);
            painter.drawImage(QRectF(picture.rect()), desktop, from);
        }
        painter.drawImage(0, 0, windows);
        painter.end();
        m_context->Unmap(follower.readback.get(), 0);
        return picture;
    }

    // True when the picture behind this window changed.
    bool readFor(quint64 key, Follower &follower, bool &moving)
    {
        const QRect client = clientArea(follower.window);
        if (client.width() < 8 || client.height() < 8)
            return false;
        const QRect area = client.adjusted(-Margin, -Margin, Margin, Margin);
        // Front to back, as the windows lie on the screen.
        std::vector<Layer> layers = windowsBeside(follower.window, area, client);
        const std::vector<Layer> under = windowsUnder(follower.window, area);
        layers.insert(layers.end(), under.begin(), under.end());
        bool waiting = false;
        std::erase_if(layers, [this, &waiting](Layer &layer) {
            Source &from = source(layer.window);
            from.wanted = true;
            layer.serial = from.serial;
            const bool empty = !from.picture;
            waiting = waiting || (empty && !from.refused && from.age.elapsed() < FirstFrameWait);
            return empty;
        });
        if (waiting) {
            moving = true;
            return false;
        }
        const qint64 desktop = layers.empty() ? 0 : m_desktop->image().cacheKey();
        const bool moved = area != follower.area;
        const bool changed = follower.fresh || layers != follower.layers || desktop != follower.desktop
            || (moved && !layers.empty());
        moving = moving || (moved && !follower.fresh);
        if (!changed) {
            follower.area = area;
            return false;
        }
        const bool wasEmpty = !follower.fresh && follower.layers.empty();
        follower.fresh = false;
        follower.area = area;
        follower.desktop = desktop;
        follower.layers = std::move(layers);
        if (!follower.layers.empty())
            emit pictureRead(key, compose(follower), area);
        else if (!wasEmpty)
            emit pictureRead(key, {}, {});
        return true;
    }

    void read()
    {
        if (m_followers.empty())
            return;
        QElapsedTimer clock;
        clock.start();
        bool changed = false;
        bool moving = false;
        try {
            prepare();
            for (auto &[window, source] : m_sources) {
                source->wanted = false;
                update(*source);
            }
            for (auto &[key, follower] : m_followers)
                changed = readFor(key, follower, moving) || changed;
            std::erase_if(m_sources, [](const auto &entry) { return !entry.second->wanted; });
            m_failures = 0;
        } catch (const winrt::hresult_error &error) {
            // A graphics driver that restarts takes the device with it: begin again, a few times.
            qCWarning(behindLog) << "could not read the windows behind Auralis" << Qt::hex << quint32(error.code());
            release();
            if (++m_failures >= MostFailures) {
                for (auto &[key, follower] : m_followers)
                    emit pictureRead(key, {}, {});
                return;
            }
        }
        const qint64 cost = clock.nsecsElapsed();
        m_still = changed || moving ? 0 : m_still + 1;
        ++m_reads;
        m_changes += changed;
        m_spent += cost;
        if (m_reads == 100) {
            qCDebug(behindLog) << "100 reads," << m_changes << "new pictures," << m_spent / 100000000.0 << "ms each,"
                               << m_sources.size() << "windows behind," << m_followers.size() << "of Auralis";
            m_reads = 0;
            m_changes = 0;
            m_spent = 0;
        }
        const int pace = moving ? MovingInterval : m_still >= StillReads ? StillInterval
            : inFront ? Interval : BackgroundInterval;
        // Reading never takes more than a quarter of the time.
        m_timer->start(int(qMax<qint64>(pace, cost * 4 / 1000000)));
    }

    DesktopGlass *m_desktop;
    QTimer *m_timer;
    std::map<quint64, Follower> m_followers;
    std::map<HWND, std::unique_ptr<Source>> m_sources;
    com_ptr<ID3D11Device> m_device;
    com_ptr<ID3D11DeviceContext> m_context;
    Surfaces::Direct3D11::IDirect3DDevice m_runtimeDevice{nullptr};
    bool m_apartment = false;
    int m_failures = 0;
    int m_still = 0;
    int m_reads = 0;
    int m_changes = 0;
    qint64 m_spent = 0;
};
#else
// Reading another program's window needs a permission prompt on macOS and Wayland, and X11 has no
// picture of covered windows without a compositor's help: there the glass keeps the desktop picture.
class WindowsBehindReader : public QObject
{
    Q_OBJECT

public:
    explicit WindowsBehindReader(DesktopGlass *) {}
    std::atomic_bool inFront = true;

public slots:
    void start(quint64, quint64) {}
    void stop(quint64) {}
    void release() {}

signals:
    void pictureRead(quint64 key, const QImage &image, const QRect &rect);
};

namespace {
bool borderlessCapture()
{
    return false;
}
}
#endif

WindowsBehind::WindowsBehind(DesktopGlass *desktop, QObject *parent)
    : QObject(parent)
    , m_supported(borderlessCapture())
    , m_reader(new WindowsBehindReader(desktop))
{
    m_reader->moveToThread(&m_thread);
    connect(&m_thread, &QThread::finished, m_reader, &QObject::deleteLater);
    connect(m_reader, &WindowsBehindReader::pictureRead, this, &WindowsBehind::receive);
    if (auto *application = qobject_cast<QGuiApplication *>(QCoreApplication::instance())) {
        connect(application, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState state) {
            m_reader->inFront = state == Qt::ApplicationActive;
        });
    }
    m_thread.setObjectName(QStringLiteral("Windows behind"));
}

WindowsBehind::~WindowsBehind()
{
    if (m_thread.isRunning()) {
        QMetaObject::invokeMethod(m_reader, &WindowsBehindReader::release, Qt::BlockingQueuedConnection);
        m_thread.quit();
        m_thread.wait();
    } else {
        delete m_reader;
    }
}

void WindowsBehind::attach(QWindow *window)
{
    const quint64 id = quint64(reinterpret_cast<quintptr>(window));
    const quint64 handle = quint64(window->winId());
    QMetaObject::invokeMethod(m_reader, [reader = m_reader, id, handle] { reader->start(id, handle); });
}

void WindowsBehind::follow(QWindow *window, bool following)
{
    if (!m_supported || !window)
        return;
    const quint64 id = quint64(reinterpret_cast<quintptr>(window));
    if (following) {
        if (!m_thread.isRunning())
            m_thread.start(QThread::LowPriority);
        if (m_windows.value(id) != window) {
            m_windows.insert(id, window);
            window->installEventFilter(this);
            connect(window, &QObject::destroyed, this, [this, id] {
                m_windows.remove(id);
                {
                    QMutexLocker lock(&m_mutex);
                    m_images.remove(id);
                }
                QMetaObject::invokeMethod(m_reader, [reader = m_reader, id] { reader->stop(id); });
            });
        }
        if (window->handle())
            attach(window);
    } else if (m_windows.contains(id)) {
        window->removeEventFilter(this);
        disconnect(window, &QObject::destroyed, this, nullptr);
        m_windows.remove(id);
        {
            QMutexLocker lock(&m_mutex);
            m_images.remove(id);
        }
        QMetaObject::invokeMethod(m_reader, [reader = m_reader, id] { reader->stop(id); });
    }
}

// Changing a window's flags gives it a new native window.
bool WindowsBehind::eventFilter(QObject *watched, QEvent *event)
{
    if (event->type() == QEvent::PlatformSurface
        && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType() == QPlatformSurfaceEvent::SurfaceCreated) {
        if (auto *window = qobject_cast<QWindow *>(watched)) {
            QMetaObject::invokeMethod(this, [this, window = QPointer<QWindow>(window)] {
                if (window && window->handle() && m_windows.contains(quint64(reinterpret_cast<quintptr>(window.data()))))
                    attach(window);
            }, Qt::QueuedConnection);
        }
    }
    return QObject::eventFilter(watched, event);
}

QString WindowsBehind::key(QWindow *window) const
{
    return QString::number(reinterpret_cast<quintptr>(window), 16);
}

QImage WindowsBehind::image(const QString &key) const
{
    QMutexLocker lock(&m_mutex);
    return m_images.value(key.toULongLong(nullptr, 16));
}

void WindowsBehind::receive(quint64 key, const QImage &image, const QRect &rect)
{
    const QPointer<QWindow> window = m_windows.value(key);
    if (!window)
        return;
    {
        QMutexLocker lock(&m_mutex);
        if (image.isNull())
            m_images.remove(key);
        else
            m_images.insert(key, image);
    }
    emit pictureChanged(window, ++m_revision, rect);
}

WindowsBehindImageProvider::WindowsBehindImageProvider(WindowsBehind *behind)
    : QQuickImageProvider(QQuickImageProvider::Image)
    , m_behind(behind)
{
}

QImage WindowsBehindImageProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    Q_UNUSED(requestedSize);
    const QImage picture = m_behind ? m_behind->image(id.section(QLatin1Char('/'), 0, 0)) : QImage();
    if (size)
        *size = picture.size();
    return picture;
}

#include "WindowsBehind.moc"
