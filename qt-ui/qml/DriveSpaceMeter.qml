pragma ComponentBehavior: Bound

import QtQuick

// The destination drive as a row of small lit cells: the space already used runs through the
// theme's two colors, the space this download takes is lit on top of it, and free cells stay
// dark. The cells fill once when the drive is known, then rest.
Item {
    id: meter

    property real capacity: 0
    property real available: 0
    property real incoming: 0
    property color usedColor: "#7c6cff"
    property color usedEndColor: "#e06cff"
    property color incomingColor: "#62f0b4"
    property color warningColor: "#ff6b8b"
    property color trackColor: "#20242f"
    readonly property bool known: capacity > 0 && available >= 0
    readonly property bool fits: incoming <= available
    readonly property real usedShare: known ? Math.max(0, Math.min(1, (capacity - available) / capacity)) : 0
    readonly property real incomingShare: known ? Math.max(0, Math.min(1 - usedShare, incoming / capacity)) : 0

    readonly property int gap: 2
    readonly property int cells: Math.max(8, Math.min(32, Math.floor((width + gap) / 7)))
    readonly property real cellWidth: Math.max(1, (width - gap * (cells - 1)) / cells)
    // A small download on a large drive still shows, as at least a third of one cell.
    readonly property real arrivingCells: incoming > 0 && known ? Math.max(.34, incomingShare * cells) : 0
    readonly property real usedCells: Math.min(usedShare * cells, cells - arrivingCells)
    readonly property bool moves: visible && !MaterialTheme.reducedMotion
    property real reveal: 1
    implicitHeight: 16

    function fill() {
        entrance.stop()
        reveal = 1
        if (known && moves)
            entrance.start()
    }
    onKnownChanged: fill()
    onVisibleChanged: fill()
    Component.onCompleted: fill()

    NumberAnimation {
        id: entrance
        target: meter
        property: "reveal"
        from: 0
        to: 1
        duration: 750
        easing.type: Easing.OutCubic
    }

    Row {
        anchors.fill: parent
        spacing: meter.gap
        Repeater {
            model: meter.cells
            Rectangle {
                id: cell
                required property int index
                readonly property real lit: meter.reveal * meter.cells
                readonly property real used: Math.max(0, Math.min(1, Math.min(meter.usedCells, lit) - index))
                readonly property real reached: Math.max(0, Math.min(1, Math.min(meter.usedCells + meter.arrivingCells, lit) - index))
                readonly property color tone: MaterialTheme.mix(meter.usedColor, meter.usedEndColor, index / Math.max(1, meter.cells - 1), 1)
                readonly property color arrivingTone: meter.fits ? meter.incomingColor : meter.warningColor
                width: meter.cellWidth
                height: meter.height
                radius: Math.min(2.5, width / 2)
                color: meter.trackColor

                // The light the arriving cell throws on its neighbours.
                Rectangle {
                    visible: arriving.visible
                    anchors.fill: arriving
                    anchors.margins: -2
                    radius: cell.radius + 2
                    color: MaterialTheme.rgba(cell.arrivingTone, .32)
                }
                Rectangle {
                    id: arriving
                    visible: cell.reached > cell.used
                    width: parent.width
                    height: parent.height * cell.reached
                    y: parent.height - height
                    radius: cell.radius
                    gradient: Gradient {
                        GradientStop { position: 0; color: MaterialTheme.mix(cell.arrivingTone, "#ffffff", .45, 1) }
                        GradientStop { position: 1; color: cell.arrivingTone }
                    }
                }
                Rectangle {
                    visible: cell.used > 0
                    width: parent.width
                    height: parent.height * cell.used
                    y: parent.height - height
                    radius: cell.radius
                    gradient: Gradient {
                        GradientStop { position: 0; color: MaterialTheme.mix(cell.tone, "#ffffff", .34, 1) }
                        GradientStop { position: .45; color: cell.tone }
                        GradientStop { position: 1; color: MaterialTheme.mix(cell.tone, "#000000", .28, 1) }
                    }
                }
            }
        }
    }
}
