pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Basic

// A number field in the theme's own colors: the value in the middle of a field, and a small
// raised key for each direction. The keys' signs keep their contrast in light and dark themes.
Basic.SpinBox {
    id: control

    property string material: MaterialTheme.current
    readonly property var colors: MaterialTheme.profile(material)
    readonly property color accent: MaterialTheme.vividControlAccent(
        MaterialTheme.safeAccent(MaterialTheme.forcedAccent || colors.accent, colors.light), colors.light)

    hoverEnabled: true
    font.pixelSize: TypographyScale.pixels(13)
    implicitWidth: Math.max(116, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(36, font.pixelSize + 18)
    leftPadding: (mirrored ? up.indicator.width : down.indicator.width) + 8
    rightPadding: (mirrored ? down.indicator.width : up.indicator.width) + 8

    component Key: Rectangle {
        id: key
        required property bool increases
        required property bool pressed
        required property bool hovered
        readonly property bool usable: control.enabled
            && (control.wrap || (increases ? control.value < control.to : control.value > control.from))
        readonly property color face: MaterialTheme.mix(control.colors.buttonFace || control.colors.background, control.accent,
            !usable ? .06 : pressed ? .58 : hovered ? .42 : .24, 1)
        readonly property color ink: MaterialTheme.controlTextInk(control.colors.textOverride || control.colors.ink, face)
        width: Math.max(26, height)
        height: control.height - 8
        y: 4
        radius: control.colors.mdm ? Math.min(3, control.colors.radius) : Math.min(8, Math.max(3, control.colors.radius))
        opacity: usable ? 1 : .5
        border.width: 1
        border.color: MaterialTheme.mix(face, usable ? control.accent : control.colors.muted, .5, 1)
        gradient: Gradient {
            GradientStop { position: 0; color: MaterialTheme.mix(key.face, "#ffffff", control.colors.mdm ? 0 : .14, 1) }
            GradientStop { position: .5; color: key.face }
            GradientStop { position: 1; color: MaterialTheme.mix(key.face, "#000000", control.colors.mdm ? 0 : .10, 1) }
        }
        Rectangle {
            anchors.centerIn: parent
            width: Math.round(key.height * .22) * 2 + 1
            height: 2
            radius: 1
            color: key.ink
        }
        Rectangle {
            visible: key.increases
            anchors.centerIn: parent
            width: 2
            height: Math.round(key.height * .22) * 2 + 1
            radius: 1
            color: key.ink
        }
    }

    up.indicator: Key {
        objectName: "spinIncrease"
        x: control.mirrored ? 4 : control.width - width - 4
        increases: true
        pressed: control.up.pressed
        hovered: control.up.hovered
    }
    down.indicator: Key {
        objectName: "spinDecrease"
        x: control.mirrored ? control.width - width - 4 : 4
        increases: false
        pressed: control.down.pressed
        hovered: control.down.hovered
    }

    contentItem: TextInput {
        text: control.displayText
        font: control.font
        color: control.enabled ? control.colors.text : control.colors.muted
        selectionColor: control.accent
        selectedTextColor: MaterialTheme.contrastInk(control.accent)
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        readOnly: !control.editable
        validator: control.validator
        inputMethodHints: control.inputMethodHints
        selectByMouse: control.editable
        clip: true
    }

    background: GlassSurface {
        implicitWidth: 116
        material: control.material
        role: "field"
        Rectangle {
            anchors.fill: parent
            visible: control.activeFocus
            color: "transparent"
            radius: Math.min(height / 2, parent.radius)
            border.width: 2
            border.color: control.accent
        }
    }
}
