pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic

Basic.Button {
    id: button

    property bool menuOpen: false
    property var glide: null
    property string railIcon: ""
    property color idleInk: colors.ink
    property color accent: colors.highlight
    readonly property var colors: MaterialTheme.menuColors
    readonly property var profile: MaterialTheme.palette
    readonly property var classic: profile.mdm
    readonly property color menuBarFace: profile.menuOverride || classic?.menubar || profile.roleFaces?.toolbar
        || profile.background
    readonly property color paneFace: customTint && emphasized ? face
        : MaterialTheme.paneFace(profile.light, down, hovered || visualFocus, menuOpen, true)
    readonly property color solidFace: MaterialTheme.paneOn(classic ? menuBarFace : colors.surface, paneFace)
    readonly property color classicInk: MaterialTheme.controlTextInk(profile.textOverride || classic?.text || idleInk, solidFace)
    readonly property var finish: MaterialTheme.buttonFinishes[profile.finish]
    readonly property bool emphasized: enabled && (hovered || visualFocus || down || menuOpen)
    readonly property string customTint: MaterialTheme.buttonColorOverride(MaterialTheme.current, accent)
    readonly property bool customized: Boolean(customTint || profile.menuOverride || profile.textOverride || profile.contentOverride)
    readonly property color actionAccent: customTint || MaterialTheme.vividControlAccent(MaterialTheme.forcedAccent || accent,
        profile.light)
    readonly property color pigment: customTint || MaterialTheme.controlPigment(actionAccent, profile.secondary, finish.tint)
    readonly property color face: MaterialTheme.controlHighlight(pigment, down, hovered || visualFocus)
    readonly property color activeInk: MaterialTheme.controlTextInk(profile.textOverride || idleInk, solidFace)

    hoverEnabled: true
    leftPadding: classic ? 8 : 11
    rightPadding: classic ? 8 : 11
    topPadding: classic ? 3 : 4
    bottomPadding: classic ? 3 : 5
    font.pixelSize: TypographyScale.pixels(classic ? 13 : 14)
    font.weight: classic ? Font.Normal : Font.Medium
    palette.buttonText: railIcon.length ? "transparent" : classic ? classicInk : activeInk
    palette.highlightedText: classic ? classicInk : activeInk
    Accessible.name: text.replace("&", "")
    ToolTip.visible: railIcon.length > 0 && hovered && !menuOpen
    ToolTip.text: Accessible.name
    ToolTip.delay: 400

    DashboardIcon {
        anchors.centerIn: parent
        width: 19
        height: 19
        visible: button.railIcon.length > 0
        symbol: button.railIcon
        relief: button.enabled
        surface: button.solidFace
        ink: !button.enabled && !button.customized ? button.colors.muted
            : MaterialTheme.controlIconInk(button.enabled ? button.actionAccent : button.colors.muted, surface)
    }

    background: Item {
        implicitHeight: button.classic ? 23 : 29

        GlassFace {
            anchors.fill: parent
            anchors.margins: 1
            owner: button
            chosen: button.menuOpen
            face: button.paneFace
            tone: button.customTint || "#ffffff"
            light: button.profile.light
            focusColor: button.classic ? button.classicInk : button.activeInk
            presence: 0
            glide: button.glide
            raised: !button.classic
            radius: button.classic ? Math.max(3, Math.min(6, button.profile.buttonRadius || 0)) : Math.min(8, button.profile.radius)
        }
    }
}
