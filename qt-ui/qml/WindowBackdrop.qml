import QtQuick
import QtQuick.Window
import QtMultimedia

Item {
    id: root

    required property AuralisWindow hostWindow
    property string target: "details"
    property bool separatedPanels: hostWindow.acrylicMode
    readonly property var selection: WindowAppearance.background(target)
    readonly property bool customColor: selection.mode === "solid"
    readonly property real backgroundOpacity: MaterialTheme.opacityFor(MaterialTheme.current)
    readonly property bool transparentBackground: !separatedPanels && backgroundOpacity < 1
        && (selection.mode === "desktop" || (customColor && MaterialTheme.translucency >= 0))
    readonly property bool desktopGlass: transparentBackground && selection.mode === "desktop"
        && !MaterialTheme.palette.opaque && !hostWindow.materialGlass
    readonly property bool backdropAvailable: transparentBackground || hostWindow.materialGlass || pictureReady || movieReady
    readonly property string media: !separatedPanels && selection.mode === "wallpaper" ? WindowAppearance.fileUrl(selection.media) : ""
    readonly property bool video: /\.(mp4|webm|mov|m4v)(?:$|[?#])/i.test(media)
    readonly property bool pictureReady: !video && image.status === Image.Ready && Boolean(media)
    readonly property bool movieReady: video && player.hasVideo && player.error === MediaPlayer.NoError

    function refresh() {
        if (!hostWindow.visible) return
        if (!separatedPanels)
            engine.applyBackdrop(hostWindow, desktopGlass, !MaterialTheme.palette.light)
    }

    Component.onCompleted: {
        hostWindow.glassBackdrop = true
        if (target === "main") MaterialTheme.backdropAvailable = backdropAvailable
        Qt.callLater(refresh)
    }
    onSelectionChanged: Qt.callLater(refresh)
    onSeparatedPanelsChanged: {
        if (separatedPanels && hostWindow.visible)
            engine.applyBackdrop(hostWindow, false, !MaterialTheme.palette.light)
        else
            Qt.callLater(refresh)
    }
    onDesktopGlassChanged: Qt.callLater(refresh)
    onBackdropAvailableChanged: {
        if (target === "main") MaterialTheme.backdropAvailable = backdropAvailable
    }

    Binding {
        target: root.hostWindow
        property: "glassDesktop"
        value: root.selection.mode === "desktop"
    }

    Connections {
        target: root.hostWindow
        function onVisibleChanged() { Qt.callLater(root.refresh); root.syncPlayback() }
        function onActiveChanged() { Qt.callLater(root.refresh) }
        function onFrameCornerRadiusChanged() { Qt.callLater(root.refresh) }
    }

    Connections {
        target: MaterialTheme
        function onPaletteChanged() { Qt.callLater(root.refresh) }
    }

    function syncPlayback() {
        if (video && hostWindow.visible && !MaterialTheme.reducedMotion) player.play()
        else player.stop()
    }

    onMediaChanged: Qt.callLater(syncPlayback)

    Image {
        id: image
        anchors.fill: parent
        source: root.video ? "" : root.media
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
    }

    VideoOutput {
        id: output
        anchors.fill: parent
        visible: root.movieReady
        fillMode: VideoOutput.PreserveAspectCrop
    }

    MediaPlayer {
        id: player
        source: root.video ? root.media : ""
        videoOutput: output
        loops: MediaPlayer.Infinite
        audioOutput: AudioOutput { muted: true }
    }

    // HyperGlass as one slab: the whole window is glass and its panels lie on it. Behind
    // fractured shards the same slab is the window's body: a frostier plate or a smoked tray.
    HyperGlass {
        anchors.fill: parent
        visible: root.hostWindow.hyperGlassSlab || root.hostWindow.hyperGlassBacked
        variant: root.hostWindow.hyperGlassSlab ? "pane" : root.hostWindow.hyperGlassBody
        // The window background is outside the scaled content: its points are the window's.
        cornerRadius: root.hostWindow.frameCornerRadius
        surface: MaterialTheme.palette.background
        ink: MaterialTheme.palette.ink
        mutedInk: MaterialTheme.palette.muted
    }

    // An open glass frame along the window's edge. The window stays cut to its shards, so the
    // frame adds its ring to the window's shape as a panel does: PanelBackdrop reads panelVertices.
    Item {
        id: glassFrame

        readonly property bool active: root.hostWindow.hyperGlassBody === "frame" && root.hostWindow.panelCut
        readonly property real band: 9
        readonly property real radius: root.hostWindow.visibility === Window.Windowed
            && WindowAppearance.cornerPlacement !== "square" ? WindowAppearance.cornerRadius : 0
        property AuralisWindow registeredWindow: null
        // The outer edge clockwise, then the inner edge the other way round: the ring's middle
        // winds to zero and stays open.
        readonly property var panelVertices: {
            const loop = (inset, rounding, clockwise) => {
                const left = inset
                const top = inset
                const right = width - inset
                const bottom = height - inset
                const radius = Math.max(0, Math.min(rounding, (right - left) / 2, (bottom - top) / 2))
                const steps = radius > 0 ? 6 : 0
                const points = [Qt.point(width / 2, top)]
                const corners = [[right - radius, top + radius, -90], [right - radius, bottom - radius, 0],
                                 [left + radius, bottom - radius, 90], [left + radius, top + radius, 180]]
                const ordered = clockwise ? corners : corners.slice().reverse()
                for (const [x, y, start] of ordered) {
                    for (let step = 0; step <= steps; ++step) {
                        const turn = steps ? step / steps : 0
                        const angle = (clockwise ? start + 90 * turn : start + 90 - 90 * turn) * Math.PI / 180
                        points.push(Qt.point(x + radius * Math.cos(angle), y + radius * Math.sin(angle)))
                    }
                }
                points.push(Qt.point(width / 2, top))
                return points
            }
            if (!active || width <= band * 2 || height <= band * 2)
                return []
            return loop(0, radius, true).concat(loop(band, radius - band, false))
        }

        function syncRegistration() {
            const target = active ? root.hostWindow : null
            if (registeredWindow === target)
                return
            registeredWindow?.unregisterAcrylicPanel(glassFrame)
            registeredWindow = target
            registeredWindow?.registerAcrylicPanel(glassFrame)
        }

        anchors.fill: parent
        visible: active
        onActiveChanged: syncRegistration()
        Component.onCompleted: syncRegistration()
        Component.onDestruction: registeredWindow?.unregisterAcrylicPanel(glassFrame)

        HyperGlass {
            anchors.fill: parent
            visible: glassFrame.active
            variant: "frame"
            cornerRadius: glassFrame.radius
            surface: MaterialTheme.palette.background
            ink: MaterialTheme.palette.ink
            mutedInk: MaterialTheme.palette.muted
        }
    }

    GlassSurface {
        anchors.fill: parent
        // The theme's own surface stays until the glass has a picture to show.
        visible: !root.separatedPanels && !(root.hostWindow.hyperGlassSlab && root.hostWindow.glassReady)
        role: "window"
        radius: 0
        solidColor: root.customColor && root.selection.color ?
            root.selection.color : MaterialTheme.palette.background
        tintBacking: !root.customColor
        backdropAvailable: root.backdropAvailable
        mediaOverlay: MaterialTheme.translucency < 0 && MaterialTheme.palette.opaque
            && (root.pictureReady || root.movieReady) ? .78 : -1
    }
}
