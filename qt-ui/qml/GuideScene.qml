pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

// The moving examples of the first-launch guide, drawn live from one clock. Each is laid out on a
// stage of 460 by 280 and scaled to the room it gets.
Item {
    id: scene

    property string name: ""
    property real time: 0
    readonly property var colors: MaterialTheme.palette
    readonly property bool light: Boolean(colors.light)
    readonly property color ink: colors.ink

    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true
    Accessible.ignored: true

    function clamp(value) { return Math.max(0, Math.min(1, value)) }
    function part(from, to, at) { return clamp((at - from) / (to - from)) }
    function ease(value) { const x = clamp(value); return x * x * x * (x * (x * 6 - 15) + 10) }
    function settle(value) { return 1 - Math.pow(1 - clamp(value), 3) }
    function mix(from, to, amount) { return from + (to - from) * amount }

    component Plate: Rectangle {
        property real strength: 1
        radius: 14
        border.width: 1.2
        border.color: scene.light ? "#70ffffff" : "#66ffffff"
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, (scene.light ? .62 : .24) * strength) }
            GradientStop { position: .5; color: Qt.rgba(1, 1, 1, (scene.light ? .40 : .12) * strength) }
            GradientStop { position: 1; color: Qt.rgba(1, 1, 1, (scene.light ? .52 : .17) * strength) }
        }
    }

    component Words: Text {
        color: scene.ink
        font.pixelSize: 14
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
    }

    component Glyph: DashboardIcon {
        width: 24
        height: 24
        bold: true
        relief: false
        surface: scene.colors.background
    }

    component Ring: Rectangle {
        property real progress: 0
        property point center
        property color tone: scene.ink
        readonly property real reach: 6 + progress * 26
        x: center.x - reach
        y: center.y - reach
        width: 2 * reach
        height: 2 * reach
        radius: reach
        color: "transparent"
        border.width: 2.4
        border.color: tone
        opacity: 1 - progress
        visible: progress > 0 && progress < 1
    }

    component Pointer: Shape {
        property real press: 0
        width: 18
        height: 25
        scale: 1 - press * .16
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "white"
            strokeColor: "#1b1d30"
            strokeWidth: 1.2
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: "M0 0 L0 21 L5.5 16 L9.5 24 L13 22.4 L9.3 14.6 L16 14.4 Z" }
        }
    }

    component Fill: Plate {
        id: tube
        property real progress: 0
        property color from: scene.colors.accent
        property color to: scene.colors.secondary || scene.colors.accent
        radius: height / 2
        strength: .55
        Item {
            x: 2
            y: 2
            width: Math.max(0, (tube.width - 4) * tube.progress)
            height: tube.height - 4
            clip: true
            Rectangle {
                width: Math.max(height, parent.width)
                height: parent.height
                radius: height / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: tube.from }
                    GradientStop { position: 1; color: tube.to }
                }
                Rectangle { width: parent.width; height: parent.height * .42; radius: height / 2; color: "#50ffffff" }
            }
            Rectangle {
                x: ((scene.time * .45) % 1.4 - .25) * tube.width
                width: 70
                height: parent.height
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#00ffffff" }
                    GradientStop { position: .5; color: "#80ffffff" }
                    GradientStop { position: 1; color: "#00ffffff" }
                }
            }
        }
    }

    // A pane that travels between places, the edge in front leading.
    component Traveler: Plate {
        required property real from
        required property real to
        required property real at
        required property real span
        property bool upright: true
        readonly property real lead: scene.ease(scene.part(.55, .92, at))
        readonly property real lag: scene.ease(scene.part(.66, 1, at))
        readonly property real near: scene.mix(from, to, to > from ? lag : lead)
        readonly property real far: scene.mix(from, to, to > from ? lead : lag) + span
        strength: 1.5
        radius: 11
    }

    Item {
        width: 460
        height: 280
        anchors.centerIn: parent
        scale: Math.min(scene.width / width, scene.height / height)

        Loader {
            anchors.fill: parent
            sourceComponent: ({language: languageScene, browser: browserScene, helpers: helpersScene,
                downloads: downloadsScene, looks: looksScene, ready: readyScene})[scene.name] ?? null
        }
    }

    Component {
        id: languageScene
        Item {
            readonly property var languages: ["English", "العربية", "Español", "中文"]
            readonly property var greetings: ["Welcome", "أهلًا بك", "Bienvenido", "欢迎"]
            readonly property real beat: scene.time / 1.25
            readonly property int at: Math.floor(beat) % 4
            readonly property int next: (at + 1) % 4
            readonly property real change: scene.ease(scene.part(.62, 1, beat % 1))
            Plate { x: 24; y: 36; width: 170; height: 206; strength: .5 }
            Traveler {
                from: 48 + parent.at * 46
                to: 48 + parent.next * 46
                at: parent.beat % 1
                span: 44
                x: 32
                y: near
                width: 154
                height: far - near
            }
            Repeater {
                model: parent.languages
                Words {
                    required property int index
                    required property string modelData
                    x: 50
                    y: 48 + index * 46
                    height: 44
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    font.pixelSize: 17
                }
            }
            Plate { x: 214; y: 36; width: 222; height: 206; strength: .5 }
            Words {
                x: 220; y: 84 - parent.change * 22; width: 210
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 30
                text: parent.greetings[parent.at]
                opacity: 1 - parent.change
            }
            Words {
                x: 220; y: 106 - parent.change * 22; width: 210
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 30
                text: parent.greetings[parent.next]
                opacity: parent.change
            }
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    readonly property real full: 128 - index * 24 + 10 * Math.sin(scene.time * 2 + index * .8)
                    readonly property real side: parent.at === 1 ? 1 - parent.change : parent.next === 1 ? parent.change : 0
                    x: scene.mix(240, 410 - full, side)
                    y: 170 + index * 19
                    width: full
                    height: 8
                    radius: 4
                    color: Qt.alpha(scene.ink, .3)
                }
            }
        }
    }

    Component {
        id: browserScene
        Item {
            id: web
            readonly property real t: scene.time % 5.4
            readonly property real move: scene.ease(scene.part(.3, 1.4, t))
            readonly property real press: scene.part(1.5, 1.62, t) - scene.part(1.72, 1.9, t)
            readonly property real flight: scene.part(1.9, 2.8, t)
            Plate { x: 24; y: 24; width: 300; height: 232; strength: .55 }
            Repeater {
                model: ["#ff6b6b", "#ffc46b", "#6fe3a0"]
                Rectangle {
                    required property int index
                    required property string modelData
                    x: 38 + index * 15; y: 36; width: 9; height: 9; radius: 5; color: modelData
                }
            }
            Plate { x: 98; y: 31; width: 210; height: 18; radius: 9; strength: .7 }
            Rectangle {
                x: 40; y: 62; width: 268; height: 150; radius: 10; clip: true
                gradient: Gradient {
                    GradientStop { position: 0; color: "#5a7df0" }
                    GradientStop { position: 1; color: "#f0a68a" }
                }
                Rectangle { x: 118; y: 46; width: 44; height: 44; radius: 22; color: "#ffe9b8" }
                Repeater {
                    model: ["#5b4d92", "#40386f", "#292650"]
                    Shape {
                        id: hill
                        required property int index
                        required property string modelData
                        x: -60 + 40 * Math.sin(scene.time * (.25 + index * .12) + index * 2)
                        y: 88 + index * 17
                        width: 420
                        height: 80
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: -1
                            fillColor: hill.modelData
                            PathSvg { path: "M0 14 C40 -8 70 -8 110 14 S180 36 220 14 S290 -8 330 14 S390 36 420 14 L420 80 L0 80 Z" }
                        }
                    }
                }
            }
            Rectangle { x: 40; y: 222; width: 150; height: 9; radius: 4; color: Qt.alpha(scene.ink, .4) }
            Rectangle { x: 40; y: 238; width: 96; height: 7; radius: 4; color: Qt.alpha(scene.ink, .22) }
            Rectangle {
                x: 190; y: 72; width: 108; height: 34; radius: 11
                scale: 1 + web.press * .05
                opacity: scene.ease(scene.part(.7, 1.1, web.t))
                color: Qt.rgba(.1, .12, .24, .55 - .2 * web.press)
                border.color: "#a0ffffff"
                border.width: 1.2
                Glyph { x: 8; y: 6; width: 22; height: 22; symbol: "downloads"; ink: "#ffb0d8"; surface: "#30345a" }
                Words { x: 34; width: 70; height: 34; verticalAlignment: Text.AlignVCenter; color: "white"; font.pixelSize: 12; elide: Text.ElideRight; text: qsTr("Download") }
            }
            Ring { progress: scene.part(1.6, 2.2, web.t); center: Qt.point(262, 92); tone: "white" }
            Plate { x: 350; y: 76; width: 88; height: 112; radius: 20; strength: .8 }
            Image { x: 370; y: 92; width: 48; height: 48; source: "qrc:/auralis/auralis.png"; mipmap: true }
            Words { x: 350; y: 152; width: 88; horizontalAlignment: Text.AlignHCenter; text: "Auralis"; font.pixelSize: 13 }
            Plate {
                readonly property real at: scene.ease(web.flight)
                visible: web.flight > 0 && web.flight < 1
                x: scene.mix(229, 379, at)
                y: scene.mix(72, 98, at) - Math.sin(at * Math.PI) * 58
                width: 30; height: 36; radius: 7; strength: 2.4
                Glyph { anchors.centerIn: parent; width: 20; height: 20; symbol: "video"; ink: scene.light ? "#b03a78" : "#ff8fc4" }
            }
            Ring { progress: scene.part(2.75, 3.4, web.t); center: Qt.point(394, 116); tone: "#ff8fc4" }
            Fill {
                x: 350; y: 204; width: 88; height: 14
                opacity: scene.ease(scene.part(2.8, 3.1, web.t))
                progress: scene.settle(scene.part(2.9, 4.9, web.t))
                from: "#ff8fc4"
                to: "#8f9bff"
            }
            Pointer { x: scene.mix(90, 262, web.move); y: scene.mix(232, 92, web.move); press: web.press }
        }
    }

    Component {
        id: helpersScene
        Item {
            id: helpers
            readonly property real t: scene.time % 6
            Repeater {
                model: [
                    {title: "yt-dlp", detail: qsTr("Video downloads"), symbol: "video", tone: "#ff9db0", dark: "#b8325a"},
                    {title: "FFmpeg", detail: qsTr("Join and convert"), symbol: "settings", tone: "#9fd6ff", dark: "#1f6ea8"},
                    {title: "gallery-dl", detail: qsTr("Image galleries"), symbol: "folder", tone: "#b9f0a8", dark: "#3c7d29"}
                ]
                Item {
                    id: helper
                    required property int index
                    required property var modelData
                    readonly property real arrive: scene.settle(scene.part(index * .12, .6 + index * .12, helpers.t))
                    readonly property real done: scene.part(2.1 + index * .8, 2.5 + index * .8, helpers.t)
                    x: 36 + (1 - arrive) * 46
                    y: 28 + index * 78
                    width: 388
                    height: 66
                    opacity: arrive
                    Plate { anchors.fill: parent; strength: .65 + .4 * helper.done }
                    Plate { x: 13; y: 13; width: 40; height: 40; radius: 11 }
                    Glyph {
                        x: 21; y: 21
                        symbol: helper.modelData.symbol
                        ink: scene.light ? helper.modelData.dark : helper.modelData.tone
                        rotation: helper.index === 1 ? scene.time * 80 * (1 - helper.done) : 0
                    }
                    Words { x: 68; y: 13; text: helper.modelData.title; font.pixelSize: 16 }
                    Words { x: 68; y: 36; width: 145; elide: Text.ElideRight; text: helper.modelData.detail; font.pixelSize: 13; font.weight: Font.Normal; color: scene.colors.muted }
                    Fill {
                        x: 222; y: 26; width: 146; height: 14
                        opacity: 1 - helper.done
                        progress: scene.ease(scene.part(.7 + helper.index * .8, 2.1 + helper.index * .8, helpers.t))
                        from: helper.modelData.tone
                        to: scene.light ? helper.modelData.dark : "#ffffff"
                    }
                    Words {
                        x: 200; width: 132; height: 66
                        horizontalAlignment: Text.AlignRight
                        verticalAlignment: Text.AlignVCenter
                        opacity: helper.done
                        color: scene.colors.positive
                        text: qsTr("Installed")
                        elide: Text.ElideRight
                    }
                    Glyph { x: 342; y: 21; symbol: "tick"; ink: scene.colors.positive; scale: scene.settle(helper.done); opacity: helper.done }
                }
            }
        }
    }

    Component {
        id: downloadsScene
        Item {
            id: load
            readonly property real t: scene.time % 6.4
            readonly property var tones: ["#6fe3c2", "#7fd0ff", "#9fa8ff", "#c79bff", "#ff9bd0", "#ffad8a", "#ffd77a", "#b6ec86"]
            function filled(index) { return scene.part(.2 + index * .07, 3.9 + (index * 37 % 11) * .13, t) }
            readonly property real total: {
                let sum = 0
                for (let index = 0; index < 8; ++index)
                    sum += filled(index)
                return sum / 8
            }
            Plate { x: 20; y: 14; width: 420; height: 252; strength: .45 }
            Repeater {
                model: 8
                Shape {
                    id: pipe
                    required property int index
                    readonly property real done: load.filled(index)
                    readonly property string route: "M36 " + (32 + index * 16) + " C130 " + (32 + index * 16) + " 150 95 214 95"
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: 9; strokeColor: Qt.alpha(scene.ink, .13); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                        PathSvg { path: pipe.route }
                    }
                    ShapePath {
                        strokeWidth: 8; strokeColor: Qt.alpha(load.tones[pipe.index], pipe.done > 0 ? .75 : 0); fillColor: "transparent"
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [Math.max(.01, 25.6 * pipe.done), 60]
                        PathSvg { path: pipe.route }
                    }
                    ShapePath {
                        strokeWidth: 3; strokeColor: pipe.done > 0 && pipe.done < 1 ? "#c8ffffff" : "transparent"; fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [4, 8]
                        dashOffset: -scene.time * (22 + pipe.index * 2)
                        PathSvg { path: pipe.route }
                    }
                }
            }
            Plate {
                x: 214; y: 62; width: 56; height: 66; radius: 13; strength: 1.8
                scale: 1 + (load.total < 1 ? .03 * Math.sin(scene.time * 6) : 0)
                Glyph { anchors.centerIn: parent; width: 32; height: 32; symbol: load.total < 1 ? "downloads" : "tick"; ink: load.total < 1 ? scene.ink : scene.colors.positive }
            }
            Words { x: 288; y: 50; text: Math.round(load.total * 100) + "%"; font.pixelSize: 36; font.weight: Font.Bold }
            Words { x: 290; y: 98; width: 140; elide: Text.ElideRight; text: qsTr("%1 of %2 MB").arg(Math.round(load.total * 400)).arg(400); font.weight: Font.Normal; color: scene.colors.muted }
            Words { x: 290; y: 120; width: 140; elide: Text.ElideRight; text: qsTr("%1 connections").arg(8); color: scene.colors.positive }
            Fill { x: 36; y: 168; width: 388; height: 18; progress: load.total; from: "#6fe3c2"; to: "#c79bff" }
            Repeater {
                model: 48
                Rectangle {
                    required property int index
                    readonly property real place: index / 48
                    readonly property real rise: scene.ease(scene.part(place, place + .05, load.total))
                    x: 36 + index * 388 / 48
                    width: 5
                    height: rise * (22 + 10 * Math.sin(index * .55 + 1) + 7 * Math.sin(index * 1.31))
                            * (load.total < 1 ? 1 + .10 * Math.sin(scene.time * 5 + index) : 1)
                    y: 254 - height
                    radius: 2.5
                    color: Qt.tint("#6fe3c2", Qt.rgba(.78, .61, 1, place))
                }
            }
        }
    }

    Component {
        id: looksScene
        Item {
            id: looks
            readonly property var themes: [
                {name: "Violet Rail", first: "#8b6cf0", second: "#2d2350"},
                {name: "Coral Slate", first: "#ff8a70", second: "#443038"},
                {name: "Porcelain", first: "#e9eefc", second: "#9fb0d6"},
                {name: "Black Ceramic", first: "#8a93a8", second: "#15171d"}
            ]
            readonly property real beat: scene.time / 1.6
            readonly property int at: Math.floor(beat) % 4
            readonly property int next: (at + 1) % 4
            readonly property real change: scene.ease(scene.part(.6, 1, beat % 1))
            // Whole panes and shards take turns.
            readonly property real shards: scene.mix(at % 2, next % 2, change)
            function blend(key, alpha) {
                return MaterialTheme.mix(themes[at][key], themes[next][key], change, alpha)
            }
            Plate { x: 90; y: 14; width: 280; height: 182; strength: .4 + .4 * looks.shards }
            Repeater {
                model: [[0, 0, 256, 26, -1, -1], [0, 30, 24, 136, -1, .3], [28, 30, 66, 136, 0, 1], [98, 30, 158, 106, 1, 0], [98, 140, 158, 26, 1, 1]]
                Rectangle {
                    required property int index
                    required property var modelData
                    x: 102 + modelData[0] + modelData[4] * 4 * looks.shards
                    y: 22 + modelData[1] + modelData[5] * 3 * looks.shards
                    width: modelData[2]
                    height: modelData[3]
                    radius: scene.mix(3, 9, looks.shards)
                    rotation: looks.shards * [.7, -1.6, 1.2, -.8, 1][index]
                    antialiasing: true
                    border.width: 1.2
                    border.color: "#a0ffffff"
                    gradient: Gradient {
                        GradientStop { position: 0; color: looks.blend("first", .78) }
                        GradientStop { position: 1; color: looks.blend("second", .84) }
                    }
                }
            }
            Repeater {
                model: 4
                Item {
                    required property int index
                    Rectangle { x: 212; y: 62 + parent.index * 22; width: 92 - parent.index * 12; height: 6; radius: 3; color: "#a0ffffff" }
                    Rectangle { x: 320; y: 62 + parent.index * 22; width: 28; height: 6; radius: 3; color: "#60ffffff" }
                }
            }
            Traveler {
                from: 26 + parent.at * 103
                to: 26 + parent.next * 103
                at: parent.beat % 1
                span: 99
                x: near
                y: 212
                width: far - near
                height: 54
            }
            Repeater {
                model: looks.themes
                Item {
                    id: choice
                    required property int index
                    required property var modelData
                    x: 26 + index * 103
                    y: 212
                    width: 99
                    height: 54
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 9; width: 17; height: 17; radius: 9
                        border.color: "#b0ffffff"
                        gradient: Gradient {
                            GradientStop { position: 0; color: choice.modelData.first }
                            GradientStop { position: 1; color: choice.modelData.second }
                        }
                    }
                    Words { y: 31; width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; text: choice.modelData.name }
                }
            }
        }
    }

    Component {
        id: readyScene
        Item {
            id: ready
            readonly property real t: scene.time % 5.4
            readonly property string address: "https://example.com/film.zip"
            readonly property real aim: scene.ease(scene.part(2.8, 3.5, t))
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    readonly property real wave: (scene.time * .35 + index / 3) % 1
                    readonly property real reach: 44 + wave * 74
                    x: 230 - reach; y: 92 - reach; width: 2 * reach; height: 2 * reach; radius: reach
                    color: "transparent"
                    border.width: 2
                    border.color: scene.ink
                    opacity: .36 * (1 - wave)
                }
            }
            Plate {
                x: 184; y: 46; width: 92; height: 92; radius: 24; strength: 1.4
                scale: .6 + .4 * scene.settle(scene.part(.1, .9, ready.t))
                Image { anchors.centerIn: parent; width: 60; height: 60; source: "qrc:/auralis/auralis.png"; mipmap: true }
            }
            Plate {
                readonly property real open: scene.ease(scene.part(1, 1.7, ready.t))
                visible: open > .1
                x: 230 - width / 2; y: 184; width: open * 330; height: 56; strength: 1.1
                clip: true
                Words {
                    x: 18; height: 56; verticalAlignment: Text.AlignVCenter; font.weight: Font.Normal
                    text: ready.address.slice(0, Math.floor(scene.part(1.7, 2.6, ready.t) * ready.address.length))
                }
                Plate {
                    x: parent.width - 94; y: 10; width: 82; height: 36; radius: 11; strength: 1.7
                    opacity: scene.ease(scene.part(2.6, 2.9, ready.t))
                    Words { anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; text: qsTr("Start") }
                }
            }
            Ring { progress: scene.part(3.6, 4.2, ready.t); center: Qt.point(342, 212) }
            Pointer {
                visible: ready.t > 2.8
                x: scene.mix(430, 344, ready.aim)
                y: scene.mix(262, 212, ready.aim)
                press: scene.part(3.5, 3.6, ready.t) - scene.part(3.7, 3.9, ready.t)
            }
        }
    }
}
