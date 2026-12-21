pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Window

Basic.Menu {
    id: menu

    readonly property var colors: MaterialTheme.menuColors
    // In a HyperGlass window the menu is a pane of the same glass, and one selection glides from
    // item to item instead of each item lighting up on its own.
    readonly property bool glass: menuSurface.hostWindow?.hyperGlass === true

    popupType: Popup.Item
    focus: true
    margins: 7
    padding: 5
    overlap: 4
    palette.window: colors.surface
    palette.windowText: colors.ink
    palette.text: colors.ink
    palette.dark: colors.border
    palette.highlight: colors.highlight
    palette.highlightedText: colors.highlightInk

    delegate: AppMenuItem { symbol: subMenu ? "queue" : "" }

    contentItem: ListView {
        id: menuList

        implicitHeight: contentHeight
        model: menu.contentModel
        interactive: Window.window ? contentHeight + menu.topPadding + menu.bottomPadding > menu.height : false
        clip: true
        currentIndex: menu.currentIndex
        highlightFollowsCurrentItem: false
        ScrollIndicator.vertical: ScrollIndicator {}

        highlight: Item {
            id: glidingSelection

            readonly property AppMenuItem target: menuList.currentItem as AppMenuItem
            readonly property bool shown: menu.glass && target !== null && target.visible && target.height > 0
                && target.enabled && (target.highlighted || target.hovered || target.activeFocus)
            readonly property bool gliding: !MaterialTheme.reducedMotion && opacity > .5
            // The edge in front leads and the one behind follows, so the selection stretches a
            // little on its way, then settles on the item.
            property bool downward: true
            property real upperEdge: 0
            property real lowerEdge: 0

            function follow() {
                if (!target)
                    return
                downward = target.y > upperEdge
                upperEdge = target.y + 1
                lowerEdge = target.y + target.height - 1
            }

            onTargetChanged: follow()
            Component.onCompleted: follow()

            Connections {
                target: glidingSelection.target
                function onYChanged() { glidingSelection.follow() }
                function onHeightChanged() { glidingSelection.follow() }
            }
            Behavior on upperEdge {
                enabled: glidingSelection.gliding
                NumberAnimation { duration: glidingSelection.downward ? 210 : 140; easing.type: Easing.OutCubic }
            }
            Behavior on lowerEdge {
                enabled: glidingSelection.gliding
                NumberAnimation { duration: glidingSelection.downward ? 140 : 210; easing.type: Easing.OutCubic }
            }

            visible: menu.glass
            x: 0
            y: upperEdge
            width: menuList.width
            height: Math.max(0, lowerEdge - upperEdge)
            opacity: shown ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: MaterialTheme.reducedMotion ? 0 : 120; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.fill: parent
                radius: Math.min(height / 2, 10)
                color: MaterialTheme.rgba(menu.colors.ink, MaterialTheme.palette.light ? .09 : .13)
                border.width: 1
                border.color: MaterialTheme.rgba(menu.colors.ink, MaterialTheme.palette.light ? .10 : .09)
            }
        }
    }

    enter: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: MaterialTheme.reducedMotion ? 0 : 135
            easing.type: Easing.OutCubic
        }
    }

    exit: Transition {
        NumberAnimation {
            property: "opacity"
            from: 1
            to: 0
            duration: MaterialTheme.reducedMotion ? 0 : 90
        }
    }

    background: Item {
        id: menuSurface

        readonly property AuralisWindow hostWindow: Window.window as AuralisWindow

        implicitWidth: 230

        Rectangle {
            anchors.fill: parent
            visible: !menu.glass
            radius: menu.colors.studio ? 12 : 10
            color: menu.colors.surface
            border.color: menu.colors.border
            border.width: 1
        }

        Loader {
            anchors.fill: parent
            active: menu.glass
            sourceComponent: HyperGlass {
                cornerRadius: 12
                surface: MaterialTheme.palette.background
                ink: menu.colors.ink
                mutedInk: menu.colors.muted
            }
        }
    }
}
