import QtQuick

// One progress bar drawn by the glass-progress shader. GlassProgress chooses its layout, motion,
// colors and lighting; this item only keeps time and eases between moving and resting.
ShaderEffect {
    id: vessel

    property string layoutStyle: "glass-tube"
    // The index of the layout's motion, below zero for none.
    property int motionIndex: 0
    property bool moving: false
    property real margin: 6
    // Eight fills for the eight streams; without them every stream shows the whole amount.
    property var streams: []
    readonly property var order: ["classic", "status-track", "pill-segments", "thin-line", "striped-fill",
        "liquid-silk", "elastic-gel", "photon-streams", "crystal-shimmer", "capillary-current", "vortex-glass",
        "glass-tube", "light-line", "glass-cells", "eight-streams"]

    function streamsFrom(first) {
        const fill = index => {
            const value = Number(streams?.[index])
            return Number.isFinite(value) && streams.length === 8 ? Math.max(0, Math.min(1, value)) : amount
        }
        return Qt.vector4d(fill(first), fill(first + 1), fill(first + 2), fill(first + 3))
    }

    property vector2d surfaceSize: Qt.vector2d(width - 2 * margin, height - 2 * margin)
    property real padding: margin
    property real amount: 0
    property real clock: 0
    property real flow: moving ? 1 : 0
    property real layoutKind: Math.max(0, order.indexOf(layoutStyle))
    property real motion: motionIndex
    property real contour: 0
    property real cornerRadius: 3
    property real optic: 0
    property real lightGlass: 0
    property vector4d lighting: Qt.vector4d(.8, 1, .42, 0)
    property color startColor: "#8b7bff"
    property color endColor: "#38d6ff"
    property color glassTint: "#20242f"
    property color trackStart: "transparent"
    property color trackEnd: "transparent"
    property color trackUpper: "transparent"
    property color trackLower: "transparent"
    property color trackEdge: "transparent"
    property vector4d streamsLow: streamsFrom(0)
    property vector4d streamsHigh: streamsFrom(4)
    fragmentShader: "qrc:/auralis/shaders/glass-progress.frag.qsb"

    // Pausing lets the light settle instead of stopping it mid-air.
    Behavior on flow {
        NumberAnimation { duration: 420; easing.type: Easing.InOutQuad }
    }

    FrameAnimation {
        running: vessel.visible && vessel.flow > .001
        // An hour of motion wraps around, long before the clock loses precision on the GPU.
        onTriggered: vessel.clock = (vessel.clock + Math.min(.1, frameTime)) % 3600
    }
}
