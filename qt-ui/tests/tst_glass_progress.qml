import QtQuick
import QtTest
import "../qml" as App
import "../qml/ProgressStyles.js" as Styles
import "../qml/TransferData.js" as TransferData

TestCase {
    id: test
    name: "GlassProgress"
    width: 400
    height: 60
    visible: true
    when: windowShown
    Component { id: vesselComponent; App.GlassVessel { width: 300; height: 30 } }
    Component { id: barComponent; App.GlassProgress { width: 300; height: 26; value: .4 } }

    function test_every_layout_has_its_own_vessel() {
        const vessel = createTemporaryObject(vesselComponent, test)
        const seen = []
        for (const layout of Styles.layouts()) {
            vessel.layoutStyle = layout.value
            verify(vessel.order.includes(layout.value), layout.value + " must be drawn by the shader")
            verify(!seen.includes(vessel.layoutKind))
            seen.push(vessel.layoutKind)
            compare(Styles.choices(layout.value).length, 4)
        }
        compare(seen.length, 15)
    }
    function test_streams() {
        compare(TransferData.streams([], 800), [])
        compare(TransferData.streams([{start: 0, cursor: 150, end: 400}, {start: 400, cursor: 450, end: 800}], 800),
            [1, .5, 0, 0, .5, 0, 0, 0])
        compare(TransferData.streams([{start: 0, cursor: 900, end: 900}], 800), [1, 1, 1, 1, 1, 1, 1, 1])
        const vessel = createTemporaryObject(vesselComponent, test, {amount: .25})
        compare(vessel.streamsLow.x, .25)
        vessel.streams = [1, .5, 0, 0, .5, 0, 0, 0]
        compare(vessel.streamsLow.y, .5)
        compare(vessel.streamsHigh.x, .5)
    }
    function test_layouts_without_a_graphics_card() {
        const bar = createTemporaryObject(barComponent, test)
        for (const layout of Styles.layouts()) {
            bar.layoutStyle = layout.value
            compare(bar.chosenLayout, layout.value)
            compare(bar.renderWithShader, false)
            verify(["glass-tube", "light-line", "glass-cells", "eight-streams"].indexOf(bar.layoutKind) < 0)
        }
    }
    function test_status_and_waiting() {
        const bar = createTemporaryObject(barComponent, test)
        compare(bar.statusTone.a, 0)
        bar.transferState = "Paused"
        compare(bar.statusTone, bar.profile.caution)
        bar.value = 1
        compare(bar.statusTone.a, 0)
        bar.transferState = "Failed"
        compare(bar.statusTone, bar.profile.destructive)
        bar.transferState = ""
        bar.animated = true
        compare(bar.liquidMoving, false)
        bar.waiting = true
        compare(bar.liquidMoving, true)
    }
}
