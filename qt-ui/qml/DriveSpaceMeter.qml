import QtQuick

// The destination partition as one glass bar: the space already used, the space this
// download will take, and what stays free afterwards.
Item {
    id: meter

    property real capacity: 0
    property real available: 0
    property real incoming: 0
    property color usedColor: "#8a93a8"
    property color incomingColor: "#7c6cff"
    property color warningColor: "#ff6b8b"
    property color trackColor: "#20242f"
    readonly property bool known: capacity > 0 && available >= 0
    readonly property bool fits: incoming <= available
    readonly property real usedShare: known ? Math.max(0, Math.min(1, (capacity - available) / capacity)) : 0
    readonly property real incomingShare: known ? Math.max(0, Math.min(1 - usedShare, incoming / capacity)) : 0
    implicitHeight: 14

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: meter.trackColor
        border.color: MaterialTheme.rgba("#000000", .35)
        border.width: 1
        clip: true

        // Recessed track: a dark upper lip and a faint lower reflection.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: parent.height * .45
            radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0; color: MaterialTheme.rgba("#000000", .35) }
                GradientStop { position: 1; color: MaterialTheme.rgba("#000000", 0) }
            }
        }

        Rectangle {
            id: used
            x: 1
            y: 1
            height: parent.height - 2
            width: Math.max(0, (parent.width - 2) * meter.usedShare)
            radius: height / 2
            visible: width > 0
            gradient: Gradient {
                GradientStop { position: 0; color: MaterialTheme.mix(meter.usedColor, "#ffffff", .30, 1) }
                GradientStop { position: .5; color: meter.usedColor }
                GradientStop { position: 1; color: MaterialTheme.mix(meter.usedColor, "#000000", .35, 1) }
            }
        }

        Rectangle {
            id: arriving
            x: Math.max(1, used.x + used.width - height / 2)
            y: 1
            height: parent.height - 2
            width: meter.incomingShare > 0 ? Math.max(height, (parent.width - 2) * meter.incomingShare + height / 2) : 0
            radius: height / 2
            visible: width > 0
            readonly property color tone: meter.fits ? meter.incomingColor : meter.warningColor
            gradient: Gradient {
                GradientStop { position: 0; color: MaterialTheme.mix(arriving.tone, "#ffffff", .38, 1) }
                GradientStop { position: .5; color: arriving.tone }
                GradientStop { position: 1; color: MaterialTheme.mix(arriving.tone, "#000000", .30, 1) }
            }
            SequentialAnimation on opacity {
                running: !meter.fits && meter.visible && !MaterialTheme.reducedMotion
                loops: Animation.Infinite
                NumberAnimation { to: .55; duration: 650; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 650; easing.type: Easing.InOutSine }
                onRunningChanged: if (!running) arriving.opacity = 1
            }
        }

        // A thin specular line across the whole bar sells the glass.
        Rectangle {
            x: parent.radius * .6
            y: 2
            width: parent.width - parent.radius * 1.2
            height: 1
            radius: .5
            color: MaterialTheme.rgba("#ffffff", .28)
        }
    }
}
