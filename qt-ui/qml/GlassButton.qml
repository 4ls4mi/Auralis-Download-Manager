pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Button {
    id: control

    property string material: MaterialTheme.current
    property bool danger: false
    property bool filled: false
    // Bare: no pane until the pointer comes, for toolbars, title bars and lists.
    property bool bare: false
    // The traveling panes of the group this button belongs to (see GlassGlide).
    property var glide: null
    // A color the user gave this kind of button, or a sample that shows a theme's own, stays.
    property bool colored: customTint.length > 0
    readonly property color paneFace: MaterialTheme.paneFace(materialPalette.light, enabled && down,
        enabled && (hovered || visualFocus), selectedFace, bare)
    property color accent: danger ? materialPalette.destructive : materialPalette.accent
    readonly property var materialPalette: MaterialTheme.profile(material)
    readonly property var mdmColors: materialPalette.mdm
    readonly property var finish: MaterialTheme.buttonFinishes[materialPalette.finish]
    readonly property string customTint: MaterialTheme.buttonColorOverride(material, accent, danger ? "destructive" : "")
    readonly property color activeAccent: customTint || MaterialTheme.safeAccent(MaterialTheme.forcedAccent || accent, materialPalette.light)
    readonly property color vividAccent: customTint || MaterialTheme.vividControlAccent(activeAccent, materialPalette.light)
    readonly property color neutralFace: materialPalette.buttonFace || materialPalette.background
    readonly property color facePigment: customTint || MaterialTheme.controlPigment(vividAccent, materialPalette.secondary, finish.tint)
    readonly property real backingOpacity: finish.opacity + (1 - finish.opacity) * MaterialTheme.opacityFor(material)
    readonly property color restingFace: MaterialTheme.mix(neutralFace, facePigment,
        MaterialTheme.controlIdleStrength(materialPalette, finish), backingOpacity)
    readonly property bool selectedFace: filled || checked || highlighted
    readonly property real accentStrength: down ? finish.press : hovered ? finish.hover
        : visualFocus ? (finish.hover + finish.selected) / 2 : finish.selected
    readonly property color engagedFace: customTint && selectedFace && !down && !hovered ? customTint
        : MaterialTheme.mix(neutralFace, facePigment, accentStrength, Math.max(.93, backingOpacity))
    readonly property bool accentFill: enabled && (selectedFace || hovered || down || visualFocus)
    readonly property bool adjustedText: Boolean(customTint || materialPalette.textOverride || materialPalette.contentOverride)
    readonly property color nativeFace: mdmColors
        ? !enabled ? mdmColors.buttonDisabled : selectedFace ? mdmColors.buttonAccent
            : down ? mdmColors.buttonPressed : hovered ? mdmColors.buttonHot : mdmColors.button
        : neutralFace
    readonly property color mdmButtonFace: mdmColors && customTint && enabled
        ? selectedFace ? customTint : MaterialTheme.mix(nativeFace, customTint, down ? .42 : hovered ? .64 : .36, 1)
        : nativeFace
    readonly property color faceColor: !colored ? MaterialTheme.paneOn(neutralSurface, paneFace)
        : mdmColors && adjustedText ? mdmButtonFace : accentFill ? engagedFace : restingFace
    readonly property color neutralSurface: materialPalette.roleFaces?.content || materialPalette.background
    readonly property color contrastFace: !enabled && !mdmColors && adjustedText
        ? MaterialTheme.mix(materialPalette.roleFaces?.content || materialPalette.background, faceColor, faceColor.a * .54, 1)
        : faceColor
    readonly property color buttonInk: !colored ? enabled
            ? MaterialTheme.controlTextInk(materialPalette.textOverride || materialPalette.text, faceColor)
            : mdmColors?.textDisabled || materialPalette.muted
        : mdmColors && !adjustedText
        ? !enabled ? mdmColors.textDisabled : selectedFace ? mdmColors.buttonAccentText : mdmColors.buttonText
        : MaterialTheme.controlTextInk(materialPalette.textOverride || (enabled || !adjustedText
            ? materialPalette.text : materialPalette.muted), contrastFace)
    readonly property color iconInk: colored && mdmColors ? buttonInk : !enabled
        ? adjustedText ? MaterialTheme.controlIconInk(materialPalette.muted, contrastFace)
            : MaterialTheme.mix(materialPalette.muted, neutralFace, .36, 1)
        : MaterialTheme.controlIconInk(vividAccent, faceColor)
    property real faceOffset: enabled ? down ? 1 : hovered ? -.45 : 0 : 0

    hoverEnabled: true
    font.pixelSize: TypographyScale.pixels(13)
    font.weight: Font.Medium
    verticalPadding: 7
    horizontalPadding: 13
    implicitWidth: Math.max(35, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(32, implicitContentHeight + topPadding + bottomPadding)
    palette.buttonText: buttonInk
    palette.brightText: buttonInk
    palette.highlightedText: buttonInk
    icon.color: iconInk

    Behavior on faceOffset {
        enabled: !MaterialTheme.reducedMotion
        NumberAnimation {
            duration: control.down ? 72 : 135
            easing.type: Easing.OutCubic
        }
    }

    background: GlassFace {
        owner: control
        chosen: control.selectedFace
        face: control.colored ? control.faceColor : control.paneFace
        presence: control.bare ? 0 : 1
        glide: control.colored ? null : control.glide
        restFace: MaterialTheme.paneFace(control.materialPalette.light, false, false, false, control.bare)
        tone: control.colored ? control.vividAccent : "#ffffff"
        light: control.materialPalette.light
        focusColor: control.mdmColors?.focusRing || MaterialTheme.mix(control.iconInk, control.buttonInk, .30, 1)
        radius: control.mdmColors ? control.materialPalette.buttonRadius ?? 0 : Math.min(10, control.materialPalette.radius)
        outline: control.materialPalette.shape === "plain" ? "square" : control.materialPalette.shape
        transform: Translate { y: control.faceOffset }
    }
}
