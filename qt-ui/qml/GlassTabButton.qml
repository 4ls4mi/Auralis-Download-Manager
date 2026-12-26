pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls

TabButton {
    id: tab

    property string material: MaterialTheme.current
    property color accent: profile.accent
    property var glide: null
    readonly property var profile: MaterialTheme.profile(material)
    readonly property var finish: MaterialTheme.buttonFinishes[profile.finish]
    readonly property bool emphasized: enabled && (checked || hovered || visualFocus || down)
    readonly property string customTint: MaterialTheme.buttonColorOverride(material, accent)
    readonly property color vividAccent: customTint || MaterialTheme.vividControlAccent(
        MaterialTheme.safeAccent(MaterialTheme.forcedAccent || accent, profile.light), profile.light)
    readonly property color pigment: customTint || MaterialTheme.controlPigment(vividAccent, profile.secondary, finish.tint)
    readonly property color paneFace: MaterialTheme.paneFace(profile.light, down, hovered || visualFocus, checked, true)
    readonly property color face: customTint && emphasized ? MaterialTheme.mix(profile.buttonFace || profile.background, pigment,
        down ? finish.press : hovered ? finish.hover : finish.selected, 1) : MaterialTheme.paneOn(profile.background, paneFace)

    readonly property color ink: MaterialTheme.controlTextInk(profile.textOverride || profile.ink, face)

    hoverEnabled: true
    // The style writes the open tab in windowText and the others in brightText.
    palette.buttonText: ink
    palette.windowText: ink
    palette.brightText: ink

    background: GlassFace {
        owner: tab
        face: tab.customTint && tab.emphasized ? tab.face : tab.paneFace
        presence: 0
        glide: tab.glide
        tone: tab.customTint || "#ffffff"
        light: tab.profile.light
        focusColor: tab.ink
        radius: Math.min(8, tab.profile.radius)
    }
}
