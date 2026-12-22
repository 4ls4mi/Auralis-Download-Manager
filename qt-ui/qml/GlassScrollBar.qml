import QtQuick
import QtQuick.Controls.Basic as Basic

// A thin line of glass that widens and lights up under the pointer.
Basic.ScrollBar {
    id: grip

    readonly property var colors: MaterialTheme.palette
    readonly property bool lively: hovered || pressed
    implicitWidth: 11
    implicitHeight: 11
    padding: 2
    minimumSize: .08
    policy: Basic.ScrollBar.AsNeeded
    hoverEnabled: true

    contentItem: Item {
        implicitWidth: 7
        implicitHeight: 7
        opacity: grip.size < 1 ? 1 : 0
        Rectangle {
            property real breadth: grip.lively ? 7 : 4
            anchors.centerIn: parent
            width: grip.horizontal ? parent.width : breadth
            height: grip.horizontal ? breadth : parent.height
            radius: breadth / 2
            color: MaterialTheme.rgba(grip.lively ? grip.colors.accent : grip.colors.muted, grip.pressed ? .95 : grip.lively ? .80 : .50)
            border.width: 1
            border.color: MaterialTheme.rgba("#ffffff", grip.lively ? .45 : .22)
            Behavior on breadth { NumberAnimation { duration: MaterialTheme.reducedMotion ? 0 : 170; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: MaterialTheme.reducedMotion ? 0 : 190 } }
        }
    }
    background: null
}
