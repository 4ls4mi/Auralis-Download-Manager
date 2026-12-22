import QtQuick
import QtTest
import "../qml" as App

TestCase {
    id: test
    name: "GlassControls"
    width: 400
    height: 200
    visible: true
    when: windowShown

    Component { id: buttonComponent; App.GlassButton { x: 20; y: 20; width: 120; height: 34; text: "Start" } }
    Component { id: boxComponent; App.GlassCheckBox { x: 20; y: 20; text: "Remember" } }
    Component { id: comboComponent; App.GlassComboBox { x: 20; y: 20; width: 160; model: ["One", "Two", "Three"] } }

    function test_button_eases_between_states() {
        const button = createTemporaryObject(buttonComponent, test)
        const face = button.background
        compare(face.hover, 0)
        mouseMove(button, 30, 15)
        tryCompare(button, "hovered", true)
        verify(face.hover < 1, "hovering must fade in")
        tryCompare(face, "hover", 1)
        mousePress(button, 30, 15)
        tryCompare(face, "press", 1)
        mouseRelease(button, 30, 15)
        tryCompare(face, "press", 0)
        button.highlighted = true
        tryCompare(face, "chosenLight", 1)
        button.enabled = false
        tryCompare(face, "hover", 0)
        compare(face.chosenLight < 1 || face.opacity < 1, true)
    }
    function test_padding_reaches_the_content() {
        const button = createTemporaryObject(buttonComponent, test, {padding: 3, verticalPadding: 1})
        compare(button.topPadding, 1)
    }
    function test_check_box() {
        const box = createTemporaryObject(boxComponent, test)
        mouseClick(box)
        verify(box.checked)
        tryCompare(box.indicator, "chosenLight", 1)
        box.tristate = true
        box.checkState = Qt.PartiallyChecked
        verify(box.marked)
    }
    function test_drop_down() {
        const combo = createTemporaryObject(comboComponent, test)
        mouseClick(combo)
        tryCompare(combo.popup, "opened", true)
        keyClick(Qt.Key_Down)
        compare(combo.highlightedIndex, 1)
        keyClick(Qt.Key_Return)
        compare(combo.currentIndex, 1)
        tryCompare(combo.popup, "visible", false)
    }
}
