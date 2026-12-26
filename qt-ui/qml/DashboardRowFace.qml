import QtQuick

// The face of a row in the downloads list: under the pointer, chosen, or with the keyboard on it.
Rectangle {
    id: face

    required property var colors
    property bool classicMode: false
    property bool chosen: false
    property bool hovered: false
    property bool focused: false
    readonly property bool studioChrome: colors.cleanStudio === true

    radius: classicMode ? 0 : colors.panelRadius || (studioChrome ? 5 : 8)
    color: chosen
        ? (studioChrome && colors.navigationFill
            ? colors.rowSelectionFill || colors.navigationFill
            : Qt.alpha(colors.accent, colors.light ? .22 : .20))
        : hovered ? Qt.alpha(studioChrome ? colors.ink : colors.accent, studioChrome ? .055 : .11) : "transparent"
    Behavior on color { ColorAnimation { duration: MaterialTheme.reducedMotion ? 0 : 170; easing.type: Easing.OutCubic } }
    border.width: focused || (chosen && !studioChrome) ? 1 : 0
    border.color: studioChrome ? colors.menuRail || colors.accent : Qt.alpha(colors.accent, focused ? .9 : .66)

    Rectangle {
        visible: !face.classicMode && face.studioChrome && face.chosen
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: 2
        width: 3
        radius: 1.5
        color: face.colors.menuRail || face.colors.accent
    }
}
