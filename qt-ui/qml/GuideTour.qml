pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

// The guided tour: a small copy of the main window, drawn here and never the window itself. The
// view travels from part to part and a lens rests on the one being explained.
Item {
    id: tour

    property real time: 0
    // Where someone chose to stay, or -1 while the tour walks by itself.
    property int held: -1
    readonly property real pace: 4
    readonly property int stop: held >= 0 ? held : Math.floor(time / pace) % stops.length
    readonly property var colors: MaterialTheme.palette
    readonly property bool light: Boolean(colors.light)
    readonly property bool mirrored: Qt.application.layoutDirection === Qt.RightToLeft

    // Each lens is in the small window's own 720 by 340.
    readonly property var stops: [
        {title: qsTr("Add a download"), text: qsTr("Paste a link here, or just copy one: Auralis notices it."), lens: [236, 50, 42, 34], zoom: 1.7},
        {title: qsTr("Start, pause, remove"), text: qsTr("The top buttons work on the downloads you select."), lens: [280, 50, 208, 34], zoom: 1.45},
        {title: qsTr("Find it again"), text: qsTr("Sort the list by state here, or by kind of file below."), lens: [58, 50, 160, 236], zoom: 1.12},
        {title: qsTr("Every file, live"), text: qsTr("Watch each file fill up. Double-click one to see its parts."), lens: [236, 124, 474, 44], zoom: 1.2},
        {title: qsTr("Everything in one place"), text: qsTr("Speed, themes and browsers are in Settings."), lens: [492, 50, 42, 34], zoom: 1.7},
        {title: qsTr("Your speed"), text: qsTr("The whole speed of all downloads shows down here."), lens: [8, 296, 704, 38], zoom: 1.02}
    ]

    property int before: 0
    property int shown: 0
    property real way: 1
    readonly property real eased: way * way * way * (way * (way * 6 - 15) + 10)
    function along(key) {
        const from = stops[before].lens[key]
        return from + (stops[shown].lens[key] - from) * eased
    }
    readonly property real zoom: stops[before].zoom + (stops[shown].zoom - stops[before].zoom) * eased
        - .10 * Math.sin(Math.PI * way)
    function mx(left, wide) { return mirrored ? 720 - left - wide : left }

    onStopChanged: {
        if (stop === shown)
            return
        before = shown
        shown = stop
        if (MaterialTheme.reducedMotion) {
            way = 1
        } else {
            way = 0
            travel.restart()
        }
    }
    NumberAnimation { id: travel; target: tour; property: "way"; from: 0; to: 1; duration: 820 }

    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true
    Accessible.ignored: true
    clip: true

    component Pane: Rectangle {
        radius: 9
        border.width: 1
        border.color: tour.light ? "#90ffffff" : "#50ffffff"
        gradient: Gradient {
            GradientStop { position: 0; color: tour.light ? "#a8ffffff" : "#30ffffff" }
            GradientStop { position: .3; color: tour.light ? "#70ffffff" : "#14ffffff" }
            GradientStop { position: 1; color: tour.light ? "#90ffffff" : "#1cffffff" }
        }
    }
    component Words: Text {
        color: tour.colors.ink
        font.pixelSize: 12
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
        horizontalAlignment: tour.mirrored ? Text.AlignRight : Text.AlignLeft
        elide: Text.ElideRight
    }

    Item {
        id: camera
        readonly property real fit: Math.min(tour.width / 720, tour.height / 340)
        readonly property real size: fit * Math.max(1, tour.zoom)
        readonly property real lensX: tour.along(0) + tour.along(2) / 2
        readonly property real lensY: tour.along(1) + tour.along(3) / 2
        function place(center, extent, room) {
            const whole = extent * size
            return whole <= room ? (room - whole) / 2 : Math.max(room - whole, Math.min(0, room / 2 - center * size))
        }
        width: 720
        height: 340
        transformOrigin: Item.TopLeft
        scale: size
        x: place(tour.mirrored ? 720 - lensX : lensX, 720, tour.width)
        y: place(lensY, 340, tour.height)

        Pane { x: 8; y: 6; width: 704; height: 34 }
        Pane { x: tour.mx(8, 42); y: 46; width: 42; height: 244 }
        Pane { x: tour.mx(56, 164); y: 46; width: 164; height: 244 }
        Pane { x: tour.mx(226, 486); y: 46; width: 486; height: 244 }
        Pane { x: 8; y: 296; width: 704; height: 38 }

        Image { x: 16; y: 12; width: 22; height: 22; source: "qrc:/auralis/auralis.png"; mipmap: true }
        Words { x: 44; y: 6; height: 34; verticalAlignment: Text.AlignVCenter; text: "Auralis"; font.pixelSize: 14; font.weight: Font.Bold }
        Repeater {
            model: ["minimize", "maximize", "close"]
            DashboardIcon {
                required property int index
                required property string modelData
                x: 630 + index * 26; y: 14; width: 17; height: 17
                symbol: modelData
                ink: tour.colors.muted
            }
        }
        Repeater {
            model: [["add", "#4ee08a"], ["file", "#ffb95c"], ["torrent", "#ff7d92"], ["details", "#7fb4ff"], ["keys", "#cf93ff"]]
            DashboardIcon {
                required property int index
                required property var modelData
                x: tour.mx(19, 20); y: 58 + index * 38; width: 20; height: 20
                symbol: modelData[0]
                ink: MaterialTheme.safeAccent(modelData[1], tour.light)
                bold: true
            }
        }
        Pane { x: tour.mx(61, 154); y: 52; width: 154; height: 27; radius: 8 }
        Repeater {
            model: [[qsTr("All Downloads"), "downloads", "#ff8fa6"], [qsTr("Downloading"), "activity", "#5fe0bd"], [qsTr("Stopped"), "pause", "#ffc25c"],
                [qsTr("Finished"), "complete", "#9be36d"], [qsTr("Compressed"), "folder", "#c5b0ff"], [qsTr("Documents"), "folder", "#ffb95c"],
                [qsTr("Music"), "folder", "#5cc8ff"], [qsTr("Video"), "folder", "#f08cff"]]
            Item {
                id: entry
                required property int index
                required property var modelData
                y: 52 + index * 29
                width: 720
                height: 27
                DashboardIcon { x: tour.mx(68, 17); y: 5; width: 17; height: 17; symbol: entry.modelData[1]; ink: MaterialTheme.safeAccent(entry.modelData[2], tour.light); bold: true }
                Words { x: tour.mx(92, 118); width: 118; height: 27; verticalAlignment: Text.AlignVCenter; text: entry.modelData[0] }
            }
        }
        Repeater {
            model: [["add", "#4ee08a"], ["start", "#58c8ff"], ["pause", "#ffc25c"], ["stop", "#ff9a76"], ["remove", "#ff7d92"], ["queue", "#ff8fd0"], ["settings", "#c79bff"], ["clock", "#5fe0e6"]]
            DashboardIcon {
                required property int index
                required property var modelData
                x: tour.mx(246 + index * 42.6, 22); y: 56; width: 22; height: 22
                symbol: modelData[0]
                ink: MaterialTheme.safeAccent(modelData[1], tour.light)
                bold: true
            }
        }
        Words { x: tour.mx(240, 300); y: 92; width: 300; text: qsTr("All Downloads"); font.pixelSize: 18; font.weight: Font.Bold }
        Repeater {
            model: [["film.mp4", "#ff8fc4", "#8f9bff", 1], ["photos.zip", "#6fe3c2", "#7fd0ff", 1.4], ["music.flac", "#ffc46b", "#ff9d86", .8], ["guide.pdf", "#c79bff", "#8fa8ff", 1.8]]
            Item {
                id: row
                required property int index
                required property var modelData
                readonly property real progress: MaterialTheme.reducedMotion ? .3 + index * .17
                    : Math.min(1, (tour.time * .055 * modelData[3] + index * .21) % 1.12)
                y: 126 + index * 41
                width: 720
                height: 40
                Rectangle { x: 240; y: 40; width: 460; height: 1; color: Qt.alpha(tour.colors.ink, .13) }
                Words { x: tour.mx(248, 130); width: 130; height: 40; verticalAlignment: Text.AlignVCenter; text: row.modelData[0] }
                Rectangle {
                    id: track
                    x: tour.mx(390, 236); y: 14; width: 236; height: 12; radius: 6
                    color: Qt.alpha(tour.colors.ink, .10)
                    border.color: Qt.alpha(tour.colors.ink, .26)
                    Rectangle {
                        x: tour.mirrored ? parent.width - width - 1.5 : 1.5
                        y: 1.5; height: 9; radius: 4.5
                        width: Math.max(9, 233 * row.progress)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: row.modelData[1] }
                            GradientStop { position: 1; color: row.modelData[2] }
                        }
                        Rectangle { width: parent.width; height: 4; radius: 2; color: "#58ffffff" }
                    }
                }
                Words { x: tour.mx(642, 52); width: 52; height: 40; verticalAlignment: Text.AlignVCenter; text: Math.round(row.progress * 100) + "%" }
            }
        }
        Words {
            x: tour.mx(20, 150); y: 296; width: 150; height: 38; verticalAlignment: Text.AlignVCenter
            text: (48 + 6 * Math.sin(tour.time * 1.3)).toFixed(1) + " MB/s"
            font.pixelSize: 14
        }
        Repeater {
            model: 72
            Rectangle {
                required property int index
                x: tour.mx(170 + index * 7.3, 4)
                width: 4
                height: 9 + 7 * Math.sin(index * .42 - tour.time * 1.9) + 5 * Math.sin(index * .93 + tour.time * 1.1)
                y: 326 - height
                radius: 2
                color: Qt.tint("#6fe3c2", Qt.rgba(.78, .61, 1, index / 72))
            }
        }

        // Everything but the lens steps back.
        Rectangle {
            readonly property real wide: 800
            x: lens.x - wide
            y: lens.y - wide
            width: lens.width + 2 * wide
            height: lens.height + 2 * wide
            radius: wide + lens.radius
            color: "transparent"
            border.width: wide
            border.color: tour.light ? "#6e2a3354" : "#8c080a18"
        }
        Rectangle {
            id: lens
            objectName: "guideTourLens"
            readonly property real wide: tour.along(2)
            x: tour.mirrored ? 720 - tour.along(0) - wide : tour.along(0)
            y: tour.along(1)
            width: wide
            height: tour.along(3)
            radius: 9
            color: "#12ffffff"
            border.width: 1.6
            border.color: "#f0ffffff"
            Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 7; color: "transparent"; border.color: "#50ffffff"; border.width: 2 }
        }
    }
}
