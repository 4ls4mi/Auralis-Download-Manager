#pragma once

#include <QColor>
#include <QImage>
#include <QMenu>
#include <QPixmap>
#include <QPointer>
#include <QRectF>
#include <QVariantAnimation>

#include "DesktopGlass.h"

// What a HyperGlass pane looks like, as HyperGlass.qml passes it to its shader.
struct GlassLook {
    qreal frost = .3;
    qreal refraction = .75;
    qreal saturation = .6;
    qreal tintAmount = .14;
    qreal washAmount = .08;
    QColor tint;
    QColor wash;
    QColor ink;
    bool dark = true;
    bool lightInk = true;
    qreal readableLimit = .2;
    qreal cornerRadius = 12;
    bool animated = true;
};

// The pane shaders/hyperglass.frag draws, for a widget: `area` is its place on the virtual
// desktop in physical pixels and `scale` the pixels per point.
QImage renderGlassPane(const QImage &picture, const QRect &desktop, const QRect &area, qreal scale, const GlassLook &look);

// A native menu that is a pane of HyperGlass, with one selection that glides between its items.
// Without a look it is an ordinary QMenu, painted by its style sheet.
class GlassMenu final : public QMenu
{
    Q_OBJECT

public:
    explicit GlassMenu(QWidget *parent = nullptr);

    void setGlass(DesktopGlass *glass, const GlassLook &look);
    bool hasGlass() const { return m_glass != nullptr; }

protected:
    void paintEvent(QPaintEvent *event) override;
    void showEvent(QShowEvent *event) override;
    void hideEvent(QHideEvent *event) override;

private:
    void refreshPane();
    void aimSelection();
    QRectF selection() const;

    QPointer<DesktopGlass> m_glass;
    GlassLook m_look;
    QPixmap m_pane;
    QRect m_paneArea;
    int m_paneRevision = -1;
    QRectF m_from;
    QRectF m_to;
    QVariantAnimation m_glide;
};
