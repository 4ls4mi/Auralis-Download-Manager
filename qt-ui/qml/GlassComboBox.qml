pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import QtQuick.Window

Basic.ComboBox {
    id: control

    readonly property var colors: MaterialTheme.palette
    property var fontOptionPreview: null
    property var colorOptionPreview: null
    property var optionAvailable: null

    hoverEnabled: true
    font.pixelSize: TypographyScale.pixels(13)
    implicitHeight: Math.max(36, font.pixelSize + 16)

    palette.text: colors.text
    palette.buttonText: colors.text
    palette.base: colors.background
    palette.button: colors.background
    palette.window: colors.background
    palette.windowText: colors.text
    palette.highlight: colors.accent
    palette.highlightedText: colors.background
    palette.dark: colors.muted
    palette.mid: colors.divider

    contentItem: TextInput {
        // Clear of the arrow, which the style's own padding only partly makes room for. The
        // text starts at the reading side even when its letters run the other way.
        leftPadding: 10
        rightPadding: 10
        horizontalAlignment: TextInput.AlignLeft
        text: control.editable ? control.editText : control.displayText
        color: control.enabled ? control.colors.text : control.colors.muted
        verticalAlignment: TextInput.AlignVCenter
        readOnly: !control.editable
        enabled: control.editable
        clip: true
        validator: control.validator
        inputMethodHints: control.inputMethodHints
        selectByMouse: control.selectTextByMouse
        font: control.font
    }

    indicator: DashboardIcon {
        x: control.mirrored ? 8 : control.width - width - 8
        y: (control.height - height) / 2
        width: 16
        height: 16
        symbol: "chevron"
        ink: control.colors.accent
        bold: true
    }

    delegate: Basic.ItemDelegate {
        id: option
        required property int index
        readonly property var swatch: control.colorOptionPreview
            ? control.colorOptionPreview(control.valueAt(index)) : null
        width: ListView.view.width
        implicitHeight: Math.max(32, font.pixelSize + 12)
        text: control.textAt(index)
        highlighted: control.highlightedIndex === index
        enabled: control.optionAvailable === null || control.optionAvailable(control.valueAt(index))
        hoverEnabled: true
        font: control.font
        contentItem: RowLayout {
            spacing: 7
            layoutDirection: control.mirrored ? Qt.RightToLeft : Qt.LeftToRight

            Rectangle {
                visible: Boolean(option.swatch)
                Layout.preferredWidth: 32
                Layout.preferredHeight: 12
                radius: 3
                border.color: control.colors.divider
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: option.swatch?.[0] ?? "transparent" }
                    GradientStop { position: 1; color: option.swatch?.[1] ?? "transparent" }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: option.text
                font: option.font
                verticalAlignment: Text.AlignVCenter
                color: option.enabled ? MaterialTheme.menuColors.ink : MaterialTheme.menuColors.muted
                elide: Text.ElideRight
            }
        }
        // One selection glides between the options (see the list below).
        background: null

        Loader {
            active: option.enabled && control.fontOptionPreview !== null && control.popup.visible && option.hovered
            sourceComponent: Basic.ToolTip {
                id: preview
                readonly property var sample: control.fontOptionPreview(control.valueAt(option.index))
                readonly property point windowPosition: option.mapToItem(option.Window.contentItem, 0, 0)
                readonly property bool fitsRight: windowPosition.x + option.width + width + 14
                    <= (option.Window.window?.width ?? 0)
                readonly property bool fitsLeft: windowPosition.x >= width + 14

                parent: option
                width: Math.min(242, Math.max(120, (option.Window.window?.width ?? 256) - 16))
                x: fitsRight ? option.width + 6 : fitsLeft ? -width - 6 : 0
                y: fitsRight || fitsLeft ? (option.height - height) / 2 : -height - 6
                visible: true
                delay: 180
                timeout: -1
                focus: false
                enabled: false
                z: 20
                padding: 10
                text: sample.text
                font: sample.font
                closePolicy: Basic.Popup.NoAutoClose

                contentItem: Text {
                    text: preview.text
                    font: preview.font
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    color: MaterialTheme.menuColors.ink
                }
                background: PopupPane { radius: 8 }
            }
        }
    }

    popup: Basic.Popup {
        y: control.height + 4
        width: control.width
        height: Math.min(contentItem.implicitHeight + topPadding + bottomPadding,
                         (control.Window.window?.height ?? 400) - topMargin - bottomMargin)
        topMargin: 6
        bottomMargin: 6
        padding: 5
        background: PopupPane { radius: 11 }
        contentItem: ListView {
            id: options
            clip: true
            implicitHeight: contentHeight
            model: control.delegateModel
            currentIndex: control.highlightedIndex
            highlightFollowsCurrentItem: false
            highlight: Rectangle {
                readonly property Item target: options.currentItem
                readonly property bool gliding: !MaterialTheme.reducedMotion && opacity > .5
                visible: opacity > 0
                opacity: target?.enabled ? 1 : 0
                y: target?.y ?? 0
                width: options.width
                height: target?.height ?? 0
                radius: 8
                color: MaterialTheme.rgba(MaterialTheme.menuColors.ink, MaterialTheme.palette.light ? .09 : .13)
                border.width: 1
                border.color: MaterialTheme.rgba(MaterialTheme.menuColors.ink, .10)
                Behavior on y {
                    enabled: gliding
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    NumberAnimation { duration: MaterialTheme.reducedMotion ? 0 : 120 }
                }
            }
            Basic.ScrollIndicator.vertical: Basic.ScrollIndicator {}
        }
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: MaterialTheme.reducedMotion ? 0 : 135; easing.type: Easing.OutCubic }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: MaterialTheme.reducedMotion ? 0 : 90 }
        }
    }

    background: Item {
        implicitWidth: 140
        implicitHeight: 36
        GlassSurface { anchors.fill: parent; role: "field" }
        GlassFace {
            anchors.fill: parent
            owner: control
            pressed: control.pressed
            chosen: control.popup.visible
            face: MaterialTheme.paneFace(control.colors.light, control.pressed, control.hovered, control.popup.visible, false)
            light: control.colors.light
            focusColor: control.colors.accent
            radius: 6
        }
    }
}
