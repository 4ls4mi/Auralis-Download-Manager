import QtQuick

// One shard of the first-launch guide. It drifts and changes size as the pages turn.
Item {
    id: pane

    property color face: MaterialTheme.palette.roleFaces?.content || MaterialTheme.palette.background
    property real strength: MaterialTheme.palette.light ? .72 : .60
    property real seed: 0

    Rectangle {
        anchors.fill: parent
        visible: GraphicsInfo.api === GraphicsInfo.Software
        radius: 12
        color: MaterialTheme.rgba(pane.face, .9)
        border.color: Qt.alpha(MaterialTheme.palette.ink, .3)
    }

    ShaderEffect {
        visible: GraphicsInfo.api !== GraphicsInfo.Software
        x: -margin
        y: -margin
        width: pane.width + 2 * margin
        height: pane.height + 2 * margin
        property real margin: 20
        property vector2d surfaceSize: Qt.vector2d(pane.width, pane.height)
        property color face: MaterialTheme.rgba(pane.face, pane.strength)
        property color bright: MaterialTheme.palette.accent
        property real seed: pane.seed
        property real lightGlass: MaterialTheme.palette.light ? 1 : 0
        property real corner: 12
        property real cut: 7
        fragmentShader: "qrc:/auralis/shaders/guide-shard.frag.qsb"
    }
}
