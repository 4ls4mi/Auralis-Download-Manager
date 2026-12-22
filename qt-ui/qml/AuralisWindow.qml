pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Window

ApplicationWindow {
    id: window

    default property alias windowContent: scaledContent.data
    property alias scaledContentItem: scaledContent

    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    readonly property var fontSettings: typeof typography === "undefined" ? null : typography
    readonly property real interfaceScale: (fontSettings?.interfaceScalePercent ?? 100) / 100
    readonly property var interfaceColors: MaterialTheme.palette
    palette.windowText: interfaceColors.text
    palette.text: interfaceColors.text
    palette.buttonText: interfaceColors.text
    palette.highlight: interfaceColors.accent
    property bool frameShapingEnabled: true
    property bool acrylicMode: false
    property bool fracturedDialogFooter: false
    readonly property string acrylicFinish: Qt.styleHints.accessibility.contrastPreference === Qt.HighContrast
        ? "solid" : MaterialTheme.fracturedFinish
    property bool nativePanelShapeApplied: false
    property var acrylicPanels: []
    // HyperGlass needs the desktop picture; until it is read the panels keep the frosted finish.
    readonly property bool hyperGlass: materialGlass || (acrylicMode && acrylicFinish === "hyperglass"
        && typeof desktopPicture !== "undefined" && desktopPicture.available)
    // A window with its own backdrop can be one slab of glass; the rest are always cut to panels.
    property bool glassBackdrop: false
    // Set by the backdrop: the window's background is the see-through desktop, not a chosen
    // color, picture or video.
    property bool glassDesktop: false
    // Every other theme, classic materials aside, wears HyperGlass as one slab under its panels.
    readonly property bool materialGlass: !acrylicMode && glassBackdrop && glassDesktop
        && MaterialTheme.windowFinishAvailable && MaterialTheme.hyperGlassSelected
        && Qt.styleHints.accessibility.contrastPreference !== Qt.HighContrast
        && typeof desktopPicture !== "undefined" && desktopPicture.available
    readonly property bool hyperGlassSlab: materialGlass
        || (hyperGlass && glassBackdrop && MaterialTheme.hyperGlass.structure === "window")
    // Behind fractured shards: "none", "plate", "frame" or "tray". A plate or a tray fills the
    // window, so the window keeps its whole shape; a frame is cut out with the shards.
    readonly property string hyperGlassBody: hyperGlass && glassBackdrop && !hyperGlassSlab
        ? MaterialTheme.hyperGlass.body : "none"
    readonly property bool hyperGlassBacked: hyperGlassBody === "plate" || hyperGlassBody === "tray"
    readonly property bool panelCut: acrylicMode && !hyperGlassSlab && !hyperGlassBacked
    readonly property bool glassFrozen: MaterialTheme.hyperGlass.freezeInBackground && !active
    // A live wallpaper is read only while some window shows glass that follows it.
    readonly property bool glassFollowing: hyperGlass && !glassFrozen && visible && visibility !== Window.Minimized
    // Frozen glass keeps the picture it showed last.
    property int glassRevision: 0
    readonly property Image glassPicture: hyperGlass ? glassPictureSource : null
    readonly property bool glassReady: hyperGlass && glassPictureSource.status === Image.Ready
    // The other apps behind this window, drawn over the desktop picture. Menus and other pop-ups
    // keep to the desktop picture alone.
    readonly property bool readsBehind: hyperGlass && MaterialTheme.hyperGlass.otherApps
        && typeof windowsBehind !== "undefined" && windowsBehind.supported
    readonly property bool followsBehind: readsBehind && glassFollowing
    property int behindRevision: 0
    property rect behindRect: Qt.rect(0, 0, 0, 0)
    readonly property Image behindPicture: behindPictureSource.status === Image.Ready ? behindPictureSource : null
    // The client area's origin on the virtual desktop, in physical pixels, and its pixel ratio.
    property real glassX: 0
    property real glassY: 0
    property real glassScale: 1
    readonly property bool acrylicRequested: panelCut && visible && visibility !== Window.Minimized
        && !(Overlay.overlay?.visible ?? false)
    readonly property int frameCornerMask: {
        const shaped = frameShapingEnabled || (acrylicMode && (hyperGlassSlab || hyperGlassBacked))
        if (panelCut || !shaped || visibility !== Window.Windowed)
            return 0
        return ({square: 0, top: 3, bottom: 12, all: 15})[WindowAppearance.cornerPlacement]
    }
    readonly property int frameCornerRadius: frameCornerMask ? WindowAppearance.cornerRadius : 0
    readonly property int frameResizeInset: Math.ceil(frameCornerRadius * (1 - Math.pow(0.5, 1 / 3.05)))
    readonly property int frameSafeInset: {
        if (!frameCornerRadius || !(frameCornerMask & 3))
            return 0
        // Reserve room at both sides of a caption that starts at least 8 logical pixels from the edge.
        const rise = frameCornerRadius * 113 / 114
        const vertical = Math.max(0, 1 - 8 / rise)
        return 1 + Math.ceil(frameCornerRadius * (1 - Math.pow(1 - Math.pow(vertical, 3.05), 1 / 3.05)))
    }

    function refreshFrameShape() {
        if (visible && typeof engine !== "undefined")
            engine.setWindowCornerRadius?.(window, frameCornerRadius)
    }

    function registerAcrylicPanel(panel) {
        if (!acrylicPanels.includes(panel))
            acrylicPanels.push(panel)
    }

    function unregisterAcrylicPanel(panel) {
        const index = acrylicPanels.indexOf(panel)
        if (index >= 0)
            acrylicPanels.splice(index, 1)
    }

    function refreshAcrylic() {
        if (typeof engine === "undefined" || !engine.applyPanelBackdrop)
            return
        const applied = engine.applyPanelBackdrop(window, acrylicPanels, acrylicRequested)
        if (applied !== nativePanelShapeApplied)
            nativePanelShapeApplied = applied
    }

    onAcrylicRequestedChanged: if (!acrylicRequested) refreshAcrylic()
    onAcrylicModeChanged: {
        refreshFrameShape()
        scheduleFrameShapeRefresh()
    }
    onPanelCutChanged: {
        refreshFrameShape()
        scheduleFrameShapeRefresh()
    }

    function refreshGlassPlacement() {
        if (!hyperGlass || glassFrozen || !visible || visibility === Window.Minimized)
            return
        const placement = desktopPicture.placement(window)
        if (placement.x !== glassX)
            glassX = placement.x
        if (placement.y !== glassY)
            glassY = placement.y
        if (placement.scale !== glassScale)
            glassScale = placement.scale
    }

    onHyperGlassChanged: refreshGlassPlacement()
    onGlassFrozenChanged: refreshGlassPlacement()
    onGlassFollowingChanged: if (typeof desktopPicture !== "undefined") desktopPicture.follow(window, glassFollowing)
    onFollowsBehindChanged: if (typeof windowsBehind !== "undefined") windowsBehind.follow(window, followsBehind)
    onReadsBehindChanged: if (!readsBehind) behindRect = Qt.rect(0, 0, 0, 0)
    Component.onDestruction: {
        if (typeof desktopPicture !== "undefined")
            desktopPicture.follow(window, false)
        if (typeof windowsBehind !== "undefined")
            windowsBehind.follow(window, false)
    }

    Connections {
        target: typeof windowsBehind !== "undefined" ? windowsBehind : null
        enabled: window.followsBehind
        function onPictureChanged(target, revision, rect) {
            if (target !== window)
                return
            window.behindRevision = revision
            window.behindRect = rect
        }
    }

    Binding {
        target: window
        property: "glassRevision"
        value: window.hyperGlass ? desktopPicture.revision : window.glassRevision
        when: window.hyperGlass && !window.glassFrozen
        restoreMode: Binding.RestoreNone
    }
    onAfterAnimating: if (acrylicRequested) refreshAcrylic()

    function scheduleFrameShapeRefresh() {
        frameShapeRefresh.restart()
    }

    Component.onCompleted: {
        scheduleFrameShapeRefresh()
        if (glassFollowing && typeof desktopPicture !== "undefined")
            desktopPicture.follow(window, true)
        if (followsBehind)
            windowsBehind.follow(window, true)
    }
    onFrameCornerMaskChanged: scheduleFrameShapeRefresh()
    onFrameCornerRadiusChanged: scheduleFrameShapeRefresh()

    Timer {
        id: frameShapeRefresh
        interval: 16
        repeat: false
        onTriggered: window.refreshFrameShape()
    }

    Connections {
        target: window
        function onWidthChanged() { window.scheduleFrameShapeRefresh(); window.refreshGlassPlacement() }
        function onHeightChanged() { window.scheduleFrameShapeRefresh(); window.refreshGlassPlacement() }
        function onVisibleChanged() { window.scheduleFrameShapeRefresh(); window.refreshGlassPlacement() }
        function onScreenChanged() { window.scheduleFrameShapeRefresh(); window.refreshGlassPlacement() }
        // Windows built on this one keep their own handlers for these signals.
        function onXChanged() { window.refreshGlassPlacement() }
        function onYChanged() { window.refreshGlassPlacement() }
        function onVisibilityChanged() { window.refreshGlassPlacement() }
        function onActiveChanged() { window.refreshGlassPlacement() }
    }

    // One copy of the desktop picture per window, shared by every pane of glass in it.
    Image {
        id: glassPictureSource
        parent: window.contentItem
        visible: false
        cache: false
        mipmap: true
        smooth: true
        source: window.hyperGlass ? "image://auralis-desktop/" + window.glassRevision : ""
    }
    Image {
        id: behindPictureSource
        parent: window.contentItem
        visible: false
        cache: false
        mipmap: true
        smooth: true
        source: window.readsBehind && window.behindRect.width > 0
            ? "image://auralis-behind/" + windowsBehind.key(window) + "/" + window.behindRevision : ""
    }

    Binding on font {
        when: window.fontSettings !== null
        value: window.fontSettings?.interfaceFont
    }

    Item {
        id: scaledContent
        parent: window.contentItem
        x: 0
        y: 0
        width: parent ? parent.width / window.interfaceScale : 0
        height: parent ? parent.height / window.interfaceScale : 0
        scale: window.interfaceScale
        transformOrigin: Item.TopLeft
    }

    // Three thin concentric edges give the frame a raised lip without a thick bezel. HyperGlass
    // lights its own rim.
    Item {
        parent: window.contentItem.parent
        width: window.width
        height: window.height
        z: 100000
        visible: !window.acrylicMode && !window.materialGlass && window.frameShapingEnabled
            && window.visibility === Window.Windowed
        Rectangle {
            anchors.fill: parent
            radius: window.frameCornerRadius
            color: "transparent"
            border.width: 1
            border.color: "#95000000"
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(0, window.frameCornerRadius - 1)
            color: "transparent"
            border.width: 1
            border.color: window.interfaceColors.light ? "#b0ffffff" : "#80ffffff"
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: Math.max(0, window.frameCornerRadius - 2)
            color: "transparent"
            border.width: 1
            border.color: "#90000000"
        }
    }

    function fontFamilyForText(text) {
        if (!fontSettings || (!fontSettings.englishFamily && !fontSettings.arabicFamily))
            return font.family
        return fontSettings.fontForText(text).family || font.family
    }

    function numeralInputFamily() {
        return fontSettings?.numeralInputFamily?.(font.family) || font.family
    }
}
