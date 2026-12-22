pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Window

// A pane of HyperGlass: what lies behind the window, bent outward along the pane's edge,
// frosted, tinted and washed with the pane's surface, its rim lit from the upper left.
// A shard passes its outline; without one the pane is a rounded slab the size of the item.
// Behind shards the window's body is a slab too: a frostier plate, an open frame along the
// window's edge, or a smoked tray whose rim falls into shadow toward the light.
Item {
    id: glass

    property string outlinePath: ""
    property real cornerRadius: 0
    property color surface: MaterialTheme.palette.background
    property color ink: MaterialTheme.palette.ink
    property color mutedInk: ink
    property string variant: "pane"
    // Menus, drop-downs, tips and other pop-ups show the desktop picture alone; a window's own
    // glass shows the other apps behind it too.
    property bool desktopOnly: false

    readonly property AuralisWindow hostWindow: Window.window as AuralisWindow
    // The wallpaper reader; absent where Auralis's engine is not running (QML tests).
    readonly property var picture: typeof desktopPicture !== "undefined" ? desktopPicture : null
    readonly property var settings: MaterialTheme.hyperGlass
    readonly property bool shard: outlinePath.length > 0
    readonly property bool maximized: hostWindow !== null && (hostWindow.visibility === Window.Maximized
        || hostWindow.visibility === Window.FullScreen)
    readonly property var look: ({
        pane: {frost: 0, tint: 0, wash: 0, refraction: 1, darken: 1},
        // The window's body is the same glass as its shards, edge refraction and lit rim
        // included; it is only frostier and, on dark glass, deeper, so the shards stand out.
        plate: {frost: .1, tint: .05, wash: 0, refraction: 1, darken: .8},
        frame: {frost: .1, tint: .05, wash: 0, refraction: 1, darken: 1},
        tray: {frost: .15, tint: .1, wash: .05, refraction: 1, darken: .55}
    })[variant] ?? ({frost: 0, tint: 0, wash: 0, refraction: 1, darken: 1})
    readonly property real frameWidth: variant === "frame" ? 9 : 0
    readonly property real frostAmount: Math.min(1, settings.frost / 100 + look.frost)
    readonly property real refraction: (settings.flatWhenMaximized && maximized ? 0 : settings.refraction / 100)
        * look.refraction
    // The mirroring band along the edge, in points.
    readonly property real bandWidth: 4 + 14 * refraction
    readonly property real bandSigma: Math.max(1.5, bandWidth / 2.2)
    readonly property real rimSigma: 1.4
    readonly property bool dark: !MaterialTheme.palette.light
    readonly property color tone: MaterialTheme.mix(MaterialTheme.palette.accent, dark ? "#000000" : "#ffffff",
        dark ? .45 : .35, 1)
    readonly property real tintAmount: Math.min(1, settings.tint / 100 + look.tint) * .55
    readonly property real washAmount: Math.min(1, settings.wash / 100 + look.wash) * .85
    // Text on the glass keeps a contrast of 4.5:1 wherever it lies: behind light text the glass
    // dims only the parts of the wallpaper brighter than this, behind dark text it lifts only the
    // parts darker than this, so the rest keeps its colours.
    readonly property bool lightInk: MaterialTheme.glassLightInk(ink)
    readonly property real readableLimit: MaterialTheme.glassReadableLimit(ink, mutedInk)
    // Darkening keeps light text readable, so only dark glass is darkened.
    readonly property real darken: dark ? look.darken : 1

    // Where the pane sits in the window's scene, and how many scene points one of its points spans.
    property point sceneOrigin: Qt.point(0, 0)
    property real sceneScale: 1
    readonly property Image scene: (desktopOnly ? null : hostWindow?.behindPicture) ?? hostWindow?.glassPicture ?? null
    readonly property rect desktop: scene !== null && scene === (hostWindow?.behindPicture ?? null)
        ? hostWindow.behindRect : picture ? picture.virtualRect : Qt.rect(0, 0, 0, 0)
    readonly property real windowScale: hostWindow?.glassScale ?? 1
    readonly property real physicalScale: sceneScale * windowScale
    readonly property vector4d desktopMap: desktop.width > 0 && desktop.height > 0 ? Qt.vector4d(
            ((hostWindow?.glassX ?? 0) + sceneOrigin.x * windowScale - desktop.x) / desktop.width,
            ((hostWindow?.glassY ?? 0) + sceneOrigin.y * windowScale - desktop.y) / desktop.height,
            physicalScale / desktop.width, physicalScale / desktop.height)
        : Qt.vector4d(0, 0, 0, 0)

    function track() {
        if (!hostWindow || !visible || width <= 0 || height <= 0)
            return
        const origin = mapToItem(null, 0, 0)
        const corner = mapToItem(null, width, 0)
        const scale = (corner.x - origin.x) / width
        if (origin.x !== sceneOrigin.x || origin.y !== sceneOrigin.y)
            sceneOrigin = origin
        if (Math.abs(scale - sceneScale) > 1e-6)
            sceneScale = scale
    }

    onWidthChanged: track()
    onHeightChanged: track()
    onVisibleChanged: track()
    Component.onCompleted: track()

    // Layouts move panes without moving the items inside them: follow the scene every frame,
    // except while a window in the background keeps its glass still.
    Connections {
        target: glass.hostWindow
        enabled: glass.visible && !(glass.hostWindow?.glassFrozen ?? true)
        function onAfterAnimating() { glass.track() }
    }

    Loader {
        id: edgeField
        anchors.fill: parent
        active: glass.shard
        sourceComponent: Item {
            readonly property Item coverage: coverageShape
            readonly property Item field: downField

            Shape {
                id: coverageShape
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: "white"
                    PathSvg { path: glass.outlinePath }
                }
            }

            // The edge field only changes with the outline, so each pass renders once into a layer.
            ShaderEffect {
                id: acrossField
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true
                layer.format: ShaderEffectSource.RGBA16F
                layer.textureSize: Qt.size(Math.max(1, Math.ceil(width)), Math.max(1, Math.ceil(height)))
                property Item source: coverageShape
                property vector2d texelStep: Qt.vector2d(1 / Math.max(1, width), 0)
                property real bandSigma: glass.bandSigma
                property real rimSigma: glass.rimSigma
                property real firstPass: 1
                fragmentShader: "qrc:/auralis/shaders/hyperglass-field.frag.qsb"
            }

            ShaderEffect {
                id: downField
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true
                layer.format: ShaderEffectSource.RGBA16F
                layer.textureSize: Qt.size(Math.max(1, Math.ceil(width)), Math.max(1, Math.ceil(height)))
                property Item source: acrossField
                property vector2d texelStep: Qt.vector2d(0, 1 / Math.max(1, height))
                property real bandSigma: glass.bandSigma
                property real rimSigma: glass.rimSigma
                property real firstPass: 0
                fragmentShader: "qrc:/auralis/shaders/hyperglass-field.frag.qsb"
            }
        }
    }

    ShaderEffect {
        anchors.fill: parent
        visible: glass.hostWindow?.glassReady === true && glass.desktopMap.z > 0
        // The glass only changes when the window moves or a setting changes: keep it in a layer
        // so an animating window does not run the shader again each frame.
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * glass.physicalScale)),
                                   Math.max(1, Math.ceil(height * glass.physicalScale)))

        property Item picture: glass.scene
        property Item field: edgeField.item?.field ?? picture
        property Item coverage: edgeField.item?.coverage ?? picture
        property size surfaceSize: Qt.size(width, height)
        property vector4d desktopMap: glass.desktopMap
        property size pictureTexels: Qt.size(Math.max(1, glass.scene?.implicitWidth ?? 1),
                                             Math.max(1, glass.scene?.implicitHeight ?? 1))
        property real frost: glass.frostAmount
        property real refraction: glass.refraction
        property real saturation: glass.settings.saturation / 100
        property real tintAmount: glass.tintAmount
        property real washAmount: glass.washAmount
        property color tintColor: glass.tone
        property color washColor: glass.surface
        property real darkGlass: glass.dark ? 1 : 0
        property real shardField: glass.shard && edgeField.item ? 1 : 0
        property real cornerRadius: glass.cornerRadius
        property real bandWidth: glass.bandWidth
        property real bandSigma: glass.bandSigma
        property real rimSigma: glass.rimSigma
        property real frameWidth: glass.frameWidth
        property real darken: glass.darken
        property real recessed: glass.variant === "tray" ? 1 : 0
        property real lightInk: glass.lightInk ? 1 : 0
        property real readableLimit: glass.readableLimit
        fragmentShader: "qrc:/auralis/shaders/hyperglass.frag.qsb"
    }
}
