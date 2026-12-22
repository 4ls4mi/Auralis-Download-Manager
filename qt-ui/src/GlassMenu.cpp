#include "GlassMenu.h"

#include <QEasingCurve>
#include <QPainter>
#include <QPaintEvent>
#include <QWindow>

#include <algorithm>
#include <cmath>
#include <vector>

namespace {

struct Rgb {
    float r = 0;
    float g = 0;
    float b = 0;
};

Rgb mix(const Rgb &a, const Rgb &b, float weight)
{
    return {a.r + (b.r - a.r) * weight, a.g + (b.g - a.g) * weight, a.b + (b.b - a.b) * weight};
}

float luminance(const Rgb &color)
{
    return .2126f * color.r + .7152f * color.g + .0722f * color.b;
}

Rgb toRgb(const QColor &color)
{
    return {float(color.redF()), float(color.greenF()), float(color.blueF())};
}

// A float picture whose samples are held at its edges.
struct Plane {
    int width = 0;
    int height = 0;
    std::vector<Rgb> pixels;

    const Rgb &at(int x, int y) const
    {
        return pixels[size_t(std::clamp(y, 0, height - 1)) * size_t(width) + size_t(std::clamp(x, 0, width - 1))];
    }
    Rgb sample(float x, float y) const
    {
        const float left = std::floor(x - .5f);
        const float top = std::floor(y - .5f);
        const float across = x - .5f - left;
        const float down = y - .5f - top;
        const int column = int(left);
        const int row = int(top);
        return mix(mix(at(column, row), at(column + 1, row), across),
                   mix(at(column, row + 1), at(column + 1, row + 1), across), down);
    }
};

// Two running box averages in each direction come close to a soft round blur.
Plane blurred(const Plane &source, int radius)
{
    if (radius < 1)
        return source;
    Plane result = source;
    Plane scratch = source;
    const float share = 1.f / float(2 * radius + 1);
    const auto pass = [radius, share](const Plane &from, Plane &to, bool across) {
        const int lines = across ? from.height : from.width;
        const int length = across ? from.width : from.height;
        for (int line = 0; line < lines; ++line) {
            const auto read = [&](int index) -> const Rgb & { return across ? from.at(index, line) : from.at(line, index); };
            Rgb sum;
            for (int offset = -radius; offset <= radius; ++offset) {
                const Rgb &pixel = read(offset);
                sum = {sum.r + pixel.r, sum.g + pixel.g, sum.b + pixel.b};
            }
            for (int index = 0; index < length; ++index) {
                to.pixels[across ? size_t(line) * size_t(from.width) + size_t(index)
                                 : size_t(index) * size_t(from.width) + size_t(line)]
                    = {sum.r * share, sum.g * share, sum.b * share};
                const Rgb &gone = read(index - radius);
                const Rgb &next = read(index + radius + 1);
                sum = {sum.r + next.r - gone.r, sum.g + next.g - gone.g, sum.b + next.b - gone.b};
            }
        }
    };
    for (int round = 0; round < 2; ++round) {
        pass(result, scratch, true);
        pass(scratch, result, false);
    }
    return result;
}

float roundedBox(float x, float y, float halfWidth, float halfHeight, float radius)
{
    const float qx = std::abs(x) - halfWidth + radius;
    const float qy = std::abs(y) - halfHeight + radius;
    return std::hypot(std::max(qx, 0.f), std::max(qy, 0.f)) + std::min(std::max(qx, qy), 0.f) - radius;
}

// As in the shader: only what would hide the text is dimmed (light text) or lifted (dark text).
Rgb readable(const Rgb &color, const GlassLook &look)
{
    const auto linear = [](float value) { return std::pow(std::max(value, 0.f), 2.2f); };
    const auto encoded = [](float value) { return std::pow(std::max(value, 0.f), 1.f / 2.2f); };
    Rgb light{linear(color.r), linear(color.g), linear(color.b)};
    const float luma = luminance(light);
    const float limit = float(look.readableLimit);
    if (look.lightInk) {
        const float knee = limit * .55f;
        if (luma <= knee)
            return color;
        const float room = limit - knee;
        const float factor = (knee + room * (1.f - std::exp(-(luma - knee) / room))) / std::max(luma, 1e-5f);
        light = {light.r * factor, light.g * factor, light.b * factor};
    } else {
        const float knee = std::min(1.f, limit + (1.f - limit) * .45f);
        if (luma >= knee)
            return color;
        const float room = knee - limit;
        const float eased = knee - room * (1.f - std::exp(-(knee - luma) / std::max(room, 1e-5f)));
        light = mix(light, {1, 1, 1}, std::clamp((eased - luma) / std::max(1.f - luma, 1e-5f), 0.f, 1.f));
    }
    return {encoded(light.r), encoded(light.g), encoded(light.b)};
}

} // namespace

QImage renderGlassPane(const QImage &picture, const QRect &desktop, const QRect &area, qreal scale, const GlassLook &look)
{
    if (picture.isNull() || desktop.isEmpty() || area.isEmpty() || scale <= 0)
        return {};
    const QImage source = picture.convertToFormat(QImage::Format_RGB32);

    // The wallpaper around the pane at half a point per pixel: the frost hides anything finer.
    constexpr float Margin = 48;
    constexpr float Density = .5f;
    const float width = float(area.width() / scale);
    const float height = float(area.height() / scale);
    Plane around;
    around.width = int(std::ceil((width + 2 * Margin) * Density));
    around.height = int(std::ceil((height + 2 * Margin) * Density));
    around.pixels.resize(size_t(around.width) * size_t(around.height));
    const float acrossDesktop = float(source.width()) / float(desktop.width());
    const float downDesktop = float(source.height()) / float(desktop.height());
    for (int y = 0; y < around.height; ++y) {
        const float physicalY = float(area.y() - desktop.y()) + ((float(y) + .5f) / Density - Margin) * float(scale);
        const int row = std::clamp(int(physicalY * downDesktop), 0, source.height() - 1);
        const auto *line = reinterpret_cast<const QRgb *>(source.constScanLine(row));
        for (int x = 0; x < around.width; ++x) {
            const float physicalX = float(area.x() - desktop.x()) + ((float(x) + .5f) / Density - Margin) * float(scale);
            const QRgb pixel = line[std::clamp(int(physicalX * acrossDesktop), 0, source.width() - 1)];
            around.pixels[size_t(y) * size_t(around.width) + size_t(x)]
                = {float(qRed(pixel)) / 255.f, float(qGreen(pixel)) / 255.f, float(qBlue(pixel)) / 255.f};
        }
    }
    const float frost = .5f + float(look.frost) * 24.f;
    const Plane frosted = blurred(around, std::max(1, int(std::lround(frost * Density * .6f))));
    const Plane sharper = blurred(around, std::max(1, int(std::lround(frost * .3f * Density * .6f))));
    const auto pick = [](const Plane &plane, float x, float y) {
        return plane.sample((x + Margin) * Density, (y + Margin) * Density);
    };

    const float refraction = float(look.refraction);
    const float bandWidth = 4.f + 14.f * refraction;
    const float split = .6f + 1.4f * refraction;
    const float radius = std::min({float(look.cornerRadius), width / 2, height / 2});
    const float saturation = .35f + (1.9f - .35f) * float(look.saturation);
    const Rgb tint = toRgb(look.tint);
    const Rgb wash = toRgb(look.wash);
    const float darkGlass = look.dark ? 1.f : 0.f;

    QImage pane(area.size(), QImage::Format_ARGB32_Premultiplied);
    for (int row = 0; row < pane.height(); ++row) {
        auto *line = reinterpret_cast<QRgb *>(pane.scanLine(row));
        const float y = (float(row) + .5f) / float(scale);
        for (int column = 0; column < pane.width(); ++column) {
            const float x = (float(column) + .5f) / float(scale);
            const float fromX = x - width / 2;
            const float fromY = y - height / 2;
            const auto edgeAt = [&](float dx, float dy) {
                return roundedBox(fromX + dx, fromY + dy, width / 2, height / 2, radius);
            };
            const float edge = edgeAt(0, 0);
            const float alpha = std::clamp(.5f - edge * float(scale), 0.f, 1.f);
            if (alpha <= 0) {
                line[column] = 0;
                continue;
            }
            const float depth = std::max(-edge, 0.f);
            Rgb color = pick(frosted, x, y);
            float normalX = 0;
            float normalY = 0;
            float band = 0;
            // Farther in, neither the mirrored rim nor its light reaches.
            if (depth < bandWidth + 12.f) {
                normalX = edgeAt(.75f, 0) - edgeAt(-.75f, 0);
                normalY = edgeAt(0, .75f) - edgeAt(0, -.75f);
                const float length = std::hypot(normalX, normalY);
                normalX = length > 1e-5f ? normalX / length : 0;
                normalY = length > 1e-5f ? normalY / length : 0;
                band = std::clamp(1.f - depth / bandWidth, 0.f, 1.f);
                const float ramp = std::clamp(band / .3f, 0.f, 1.f);
                const float mirror = ramp * ramp * (3.f - 2.f * ramp) * std::clamp(refraction * 3.f, 0.f, 1.f);
                if (mirror > .001f) {
                    const float beyondX = x + normalX * depth * 2.2f;
                    const float beyondY = y + normalY * depth * 2.2f;
                    Rgb reflected = pick(sharper, beyondX, beyondY);
                    reflected.r += (pick(sharper, beyondX + normalX * split, beyondY + normalY * split).r - reflected.r) * .6f;
                    reflected.b += (pick(sharper, beyondX - normalX * split, beyondY - normalY * split).b - reflected.b) * .6f;
                    color = mix(color, reflected, mirror);
                }
            }

            const float luma = luminance(color);
            color = mix({luma, luma, luma}, color, saturation);
            color = {std::clamp(color.r, 0.f, 1.f), std::clamp(color.g, 0.f, 1.f), std::clamp(color.b, 0.f, 1.f)};
            color = mix(color, tint, float(look.tintAmount));
            color = mix(color, wash, float(look.washAmount));
            color = readable(color, look);

            const float facing = -.6f * normalX - .8f * normalY;
            const float lit = std::max(facing, 0.f);
            const float away = std::max(-facing, 0.f);
            const float rim = std::exp(-depth / 1.15f) * (.16f + .62f * lit + .22f * away);
            const float inner = (depth - 2.6f) / .9f;
            const float glint = std::exp(-inner * inner) * .18f * lit;
            const float sheen = band * band * .07f * refraction * (.5f + .5f * facing);
            const float shade = std::exp(-depth / 3.f) * away * (.10f + .10f * darkGlass);
            const float shine = (rim + glint + sheen) * (.75f + .25f * darkGlass);
            const auto channel = [&](float value) {
                return int(std::lround(std::clamp(value * (1.f - shade) + shine, 0.f, 1.f) * alpha * 255.f));
            };
            line[column] = qRgba(channel(color.r), channel(color.g), channel(color.b), int(std::lround(alpha * 255.f)));
        }
    }
    return pane;
}

GlassMenu::GlassMenu(QWidget *parent)
    : QMenu(parent)
{
    m_glide.setStartValue(0.);
    m_glide.setEndValue(1.);
    m_glide.setDuration(210);
    connect(&m_glide, &QVariantAnimation::valueChanged, this, [this] { update(); });
}

void GlassMenu::setGlass(DesktopGlass *glass, const GlassLook &look)
{
    m_glass = glass;
    m_look = look;
    m_paneRevision = -1;
    // Windows' own menu shadow is a square one, which shows behind the rounded corners.
    setWindowFlag(Qt::NoDropShadowWindowHint, glass != nullptr);
    if (glass)
        connect(glass, &DesktopGlass::changed, this, qOverload<>(&QWidget::update));
}

void GlassMenu::showEvent(QShowEvent *event)
{
    QMenu::showEvent(event);
    m_from = m_to = {};
    // A live wallpaper keeps moving in the menu too, read only while the menu is open.
    if (m_glass)
        m_glass->follow(windowHandle(), true);
}

void GlassMenu::hideEvent(QHideEvent *event)
{
    if (m_glass)
        m_glass->follow(windowHandle(), false);
    m_glide.stop();
    QMenu::hideEvent(event);
}

void GlassMenu::refreshPane()
{
    const QVariantMap place = m_glass->placement(windowHandle());
    const qreal scale = devicePixelRatioF();
    const QRect area(qRound(place.value(QStringLiteral("x")).toDouble()), qRound(place.value(QStringLiteral("y")).toDouble()),
                     qRound(width() * scale), qRound(height() * scale));
    if (area == m_paneArea && m_paneRevision == m_glass->revision() && !m_pane.isNull())
        return;
    m_paneArea = area;
    m_paneRevision = m_glass->revision();
    m_pane = QPixmap::fromImage(renderGlassPane(m_glass->image(), m_glass->virtualRect(), area, scale, m_look));
    m_pane.setDevicePixelRatio(scale);
}

QRectF GlassMenu::selection() const
{
    if (m_from.isEmpty() || m_glide.state() != QAbstractAnimation::Running)
        return m_to;
    // The edge in front leads and the one behind follows, as in the menus inside the windows.
    const QEasingCurve ease(QEasingCurve::OutCubic);
    const qreal elapsed = m_glide.currentTime();
    const qreal lead = ease.valueForProgress(std::min(1., elapsed / 140.));
    const qreal follow = ease.valueForProgress(std::min(1., elapsed / 210.));
    const bool downward = m_to.top() > m_from.top();
    const qreal top = m_from.top() + (m_to.top() - m_from.top()) * (downward ? follow : lead);
    const qreal bottom = m_from.bottom() + (m_to.bottom() - m_from.bottom()) * (downward ? lead : follow);
    return {m_to.left(), top, m_to.width(), bottom - top};
}

void GlassMenu::aimSelection()
{
    auto *action = activeAction();
    const QRectF target = action && action->isEnabled() && !action->isSeparator() ? QRectF(actionGeometry(action)) : QRectF();
    if (target == m_to)
        return;
    m_from = target.isEmpty() ? QRectF() : selection();
    m_to = target;
    m_glide.stop();
    if (m_look.animated && !m_from.isEmpty())
        m_glide.start();
}

void GlassMenu::paintEvent(QPaintEvent *event)
{
    if (m_glass) {
        refreshPane();
        aimSelection();
        QPainter painter(this);
        painter.setRenderHint(QPainter::Antialiasing);
        painter.drawPixmap(0, 0, m_pane);
        const QRectF chosen = selection();
        if (!chosen.isEmpty()) {
            QColor face = m_look.ink;
            QColor line = m_look.ink;
            face.setAlphaF(m_look.dark ? .13f : .09f);
            line.setAlphaF(m_look.dark ? .09f : .10f);
            painter.setPen(QPen(line, 1));
            painter.setBrush(face);
            painter.drawRoundedRect(chosen.adjusted(.5, .5, -.5, -.5), 8, 8);
        }
    }
    QMenu::paintEvent(event);
}
