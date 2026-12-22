import QtQuick
import QtQuick.Controls.Basic as Basic

// A check box whose box is a small pane of glass; the mark grows in as the box lights up.
Basic.CheckBox {
    id: control

    property string material: MaterialTheme.current
    readonly property var profile: MaterialTheme.profile(material)
    readonly property bool marked: checkState !== Qt.Unchecked
    readonly property color accent: MaterialTheme.vividControlAccent(
        MaterialTheme.safeAccent(MaterialTheme.forcedAccent || profile.accent, profile.light), profile.light)
    readonly property color field: profile.roleFaces?.field || profile.background
    readonly property color boxFace: MaterialTheme.paneFace(profile.light, down, hovered, marked, false)
    readonly property color markInk: MaterialTheme.controlIconInk(accent, MaterialTheme.paneOn(field, boxFace))

    hoverEnabled: true
    spacing: 8
    palette.windowText: profile.text

    indicator: GlassFace {
        implicitWidth: 19
        implicitHeight: 19
        x: control.text.length > 0
            ? (control.mirrored ? control.width - width - control.rightPadding : control.leftPadding)
            : control.leftPadding + (control.availableWidth - width) / 2
        y: control.topPadding + (control.availableHeight - height) / 2
        owner: control
        chosen: control.marked
        face: control.boxFace
        light: control.profile.light
        focusColor: control.profile.ink
        radius: Math.min(6, Math.max(3, control.profile.radius))

        Item {
            id: mark
            anchors.fill: parent
            property real shown: control.marked ? 1 : 0
            opacity: shown
            scale: .55 + .45 * shown
            Behavior on shown {
                NumberAnimation { duration: MaterialTheme.reducedMotion ? 0 : 190; easing.type: Easing.OutBack }
            }
            Rectangle {
                visible: control.checkState === Qt.PartiallyChecked
                anchors.centerIn: parent
                width: parent.width * .5
                height: 2.4
                radius: 1.2
                color: control.markInk
            }
            Item {
                visible: control.checkState !== Qt.PartiallyChecked
                anchors.centerIn: parent
                width: parent.width * .60
                height: parent.width * .44
                rotation: -45
                Rectangle { width: 2.2; height: parent.height * .82; radius: 1.1; color: control.markInk; x: parent.width * .10; y: 0 }
                Rectangle { width: parent.width * .92; height: 2.2; radius: 1.1; color: control.markInk; x: parent.width * .10; y: parent.height * .82 - 2.2 }
            }
        }
    }

    contentItem: Text {
        leftPadding: !control.mirrored && control.text.length > 0 ? control.indicator.width + control.spacing : 0
        rightPadding: control.mirrored && control.text.length > 0 ? control.indicator.width + control.spacing : 0
        text: control.text
        font: control.font
        color: control.palette.windowText
        opacity: control.enabled ? 1 : .55
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
    }
}
