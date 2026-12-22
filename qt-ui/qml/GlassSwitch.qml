pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Switch {
    id: control

    property string material: MaterialTheme.current
    readonly property var profile: MaterialTheme.profile(material)
    readonly property color fieldColor: profile.roleFaces?.field || profile.background
    readonly property color trackFace: MaterialTheme.paneFace(profile.light, down, hovered, checked, false)
    readonly property color trackColor: MaterialTheme.paneOn(fieldColor, trackFace)
    // The knob carries the color: the theme's own while on, a quiet gray while off.
    readonly property color thumbColor: checked ? MaterialTheme.controlIconInk(
        MaterialTheme.safeAccent(palette.highlight, profile.light), trackColor)
        : MaterialTheme.mix(trackColor, profile.text, .55, 1)

    hoverEnabled: true
    palette.highlight: profile.accent
    palette.windowText: profile.text

    indicator: Item {
        implicitWidth: 56
        implicitHeight: 28
        x: control.text.length > 0
            ? (control.mirrored ? control.width - width - control.rightPadding : control.leftPadding)
            : control.leftPadding + (control.availableWidth - width) / 2
        y: control.topPadding + (control.availableHeight - height) / 2
        opacity: control.enabled ? 1 : .55

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: height / 2
            color: "transparent"
            visible: control.visualFocus
            border.width: 1.5
            border.color: MaterialTheme.controlIconInk(control.palette.highlight, control.fieldColor)
        }

        GlassFace {
            id: track
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            owner: control
            focused: false
            opacity: 1
            face: control.trackFace
            light: control.profile.light
            radius: height / 2
        }

        Rectangle {
            x: thumb.x
            y: thumb.y + 1.2
            width: thumb.width
            height: thumb.height
            radius: width / 2
            color: Qt.alpha(control.profile.shade, .64)
        }

        Rectangle {
            id: thumb
            readonly property int inset: 3
            width: track.height - 2 * inset
            height: width
            radius: width / 2
            x: track.x + inset + control.visualPosition * (track.width - 2 * inset - width)
            y: track.y + inset
            gradient: Gradient {
                GradientStop { position: 0; color: MaterialTheme.mix(control.thumbColor, control.profile.upper, control.down ? .03 : .11, 1) }
                GradientStop { position: .58; color: control.thumbColor }
                GradientStop { position: 1; color: MaterialTheme.mix(control.thumbColor, control.profile.shade, .14, 1) }
            }

            Behavior on x {
                enabled: !control.down && !MaterialTheme.reducedMotion
                NumberAnimation { duration: 230; easing.type: Easing.OutCubic }
            }
        }

        Text {
            anchors.fill: thumb
            visible: control.checked
            text: "✓"
            color: MaterialTheme.contrastInk(control.thumbColor)
            font.pixelSize: 10
            font.weight: Font.Bold
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
