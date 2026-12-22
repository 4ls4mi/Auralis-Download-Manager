import QtQuick
import QtQuick.Window

// The pane under a drop-down list or a tip: glass over the wallpaper alone, or the theme's own
// surface where the window wears no glass.
Item {
    id: pane

    property real radius: 9
    readonly property AuralisWindow hostWindow: Window.window as AuralisWindow
    readonly property bool glass: hostWindow?.hyperGlass === true
    readonly property var colors: MaterialTheme.menuColors

    Rectangle {
        anchors.fill: parent
        visible: !pane.glass
        radius: pane.radius
        color: pane.colors.surface
        border.color: pane.colors.border
        border.width: 1
    }
    Loader {
        anchors.fill: parent
        active: pane.glass
        sourceComponent: HyperGlass {
            desktopOnly: true
            cornerRadius: pane.radius
            surface: MaterialTheme.palette.background
            ink: pane.colors.ink
            mutedInk: pane.colors.muted
        }
    }
}
