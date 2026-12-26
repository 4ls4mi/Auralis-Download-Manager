import QtQuick
import "MaterialGeometry.js" as Geometry

// The face of everything that can be clicked: a small pane of the windows' glass. It is lit from
// the upper left along its rim, a soft light inside it follows the pointer, a chosen face glows
// from below, and every change between resting, hovered, pressed and chosen is eased.
Item {
    id: pane

    // The control the face belongs to; its states can also be given one by one.
    property Item owner: null
    property bool hovered: owner?.hovered ?? false
    property bool pressed: owner?.down ?? false
    property bool chosen: owner?.checked ?? false
    property bool focused: owner?.visualFocus ?? false
    property bool usable: owner?.enabled ?? true

    property color face: MaterialTheme.palette.background
    // The light in the glass; white unless the pane shows a color of its own.
    property color tone: "#ffffff"
    property color focusColor: MaterialTheme.palette.ink
    property bool light: MaterialTheme.palette.light
    property real radius: 8
    property string outline: "round"
    // How strongly a resting face shows its glass: 0 leaves only the color.
    property real presence: 1
    property bool raised: true
    // Another face whose pointer lights this one: a traveling pane lies under the buttons, where
    // the pointer never reaches it.
    property var lamp: null
    readonly property real lightX: glow.aimX
    readonly property real lightY: glow.aimY

    // The group whose traveling panes show this face's hover and choice (see GlassGlide); the face
    // itself then only keeps its resting glass and its focus ring.
    property var glide: null
    property color restFace: Qt.alpha(face, 0)
    readonly property bool lit: usable && (hovered || focused)
    readonly property bool held: usable && chosen
    onLitChanged: glide?.point(pane, lit)
    onHeldChanged: glide?.pick(pane, held)
    onGlideChanged: report()
    Component.onCompleted: report()
    Component.onDestruction: glide?.dismiss(pane)

    function report() {
        if (!glide)
            return
        glide.enroll(pane)
        if (held)
            glide.pick(pane, true)
        if (lit)
            glide.point(pane, true)
    }

    readonly property int pace: MaterialTheme.reducedMotion ? 0 : 1
    property color shownFace: glide ? restFace : face
    property real hover: !glide && lit ? 1 : 0
    property real press: !glide && usable && pressed ? 1 : 0
    property real chosenLight: !glide && held ? 1 : 0
    readonly property real glass: Math.max(presence, hover, chosenLight, press)
    readonly property color bright: MaterialTheme.mix(tone, "#ffffff", light ? .30 : .42, 1)
    readonly property var corners: {
        const size = Math.max(0, Math.min(radius, width / 2, height / 2))
        if (outline === "square")
            return Qt.vector4d(0, 0, 0, 0)
        if (cut) {
            const cuts = Geometry.cutCorners(width, height, size, outline)
            return Qt.vector4d(cuts.topLeft, cuts.topRight, cuts.bottomRight, cuts.bottomLeft)
        }
        const small = outline === "smoke" || outline === "frost" ? size * .36 : size
        return Qt.vector4d(size, small, size, small)
    }
    readonly property bool cut: ["chamfer", "ice", "prism"].includes(outline)
    readonly property bool shaded: GraphicsInfo.api !== GraphicsInfo.Software && GraphicsInfo.api !== GraphicsInfo.Unknown

    opacity: usable ? 1 : .54

    Behavior on shownFace { ColorAnimation { duration: 190 * pane.pace; easing.type: Easing.OutCubic } }
    Behavior on hover { NumberAnimation { duration: (pane.hover < .5 ? 170 : 260) * pane.pace; easing.type: Easing.OutCubic } }
    Behavior on press { NumberAnimation { duration: (pane.pressed ? 80 : 240) * pane.pace; easing.type: Easing.OutCubic } }
    Behavior on chosenLight { NumberAnimation { duration: 260 * pane.pace; easing.type: Easing.OutCubic } }

    HoverHandler {
        id: pointer
        enabled: pane.usable
        blocking: false
    }

    Item {
        id: glow
        readonly property real aimX: pane.lamp ? pane.lamp.lightX
            : pointer.hovered ? pointer.point.position.x : pane.width / 2
        readonly property real aimY: pane.lamp ? pane.lamp.lightY
            : pointer.hovered ? pointer.point.position.y : pane.height * .3
        x: aimX
        y: aimY
        Behavior on x { SmoothedAnimation { duration: 180 * pane.pace; velocity: -1 } }
        Behavior on y { SmoothedAnimation { duration: 180 * pane.pace; velocity: -1 } }
    }

    ShaderEffect {
        visible: pane.shaded && width > 0 && height > 0
        anchors.fill: parent
        anchors.margins: -margin
        transform: Translate { y: pane.press * .7 }

        property real margin: 4
        property vector2d surfaceSize: Qt.vector2d(pane.width, pane.height)
        property vector4d corners: pane.corners
        property color face: pane.shownFace
        property color bright: pane.bright
        property color outline: MaterialTheme.mix(pane.tone, "#10182c", .62, 1)
        property color focusColor: pane.focusColor
        property vector2d spot: Qt.vector2d(glow.x, glow.y)
        property real hover: pane.hover
        property real press: pane.press
        property real chosenLight: pane.chosenLight
        property real glass: pane.glass
        property real focusLight: pane.focused && pane.usable ? 1 : 0
        property real lightGlass: pane.light ? 1 : 0
        property real raised: pane.raised ? 1 : 0
        property real cut: pane.cut ? 1 : 0
        property real wave: pane.outline === "bubble" ? Math.min(3, pane.height * .09) : 0
        fragmentShader: "qrc:/auralis/shaders/glass-face.frag.qsb"
    }

    // Without a graphics card the pane is a plain eased face.
    Rectangle {
        anchors.fill: parent
        visible: !pane.shaded
        radius: pane.radius
        color: MaterialTheme.mix(pane.shownFace, pane.bright, .22 * pane.hover + .18 * pane.chosenLight, Math.max(pane.shownFace.a, .16 * pane.hover))
        border.width: pane.focused && pane.usable ? 2 : pane.glass > 0 ? 1 : 0
        border.color: pane.focused && pane.usable ? pane.focusColor : MaterialTheme.rgba(pane.bright, .5 * pane.glass)
    }
}
