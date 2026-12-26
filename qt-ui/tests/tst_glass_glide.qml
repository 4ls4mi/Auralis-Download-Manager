import QtQuick
import QtQuick.Layouts
import QtTest
import "../qml" as App

TestCase {
    id: test
    name: "GlassGlide"
    when: windowShown
    visible: true
    width: 400
    height: 300

    Component {
        id: rail
        Item {
            property int chosen: 0
            width: 200
            height: 200
            App.GlassGlide { id: strip; objectName: "glide"; anchors.fill: parent }
            ColumnLayout {
                y: 10
                width: parent.width
                Repeater {
                    model: 4
                    App.GlassButton {
                        required property int index
                        objectName: "entry" + index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        bare: true
                        glide: strip
                        text: "Entry " + index
                        checked: chosen === index
                    }
                }
            }
        }
    }

    function restsOn(frame, item) {
        const place = item.mapToItem(frame.parent, 0, 0)
        return Math.abs(frame.y - place.y) < .5 && Math.abs(frame.height - item.height) < .5
    }

    function init() {
        App.MaterialTheme.current = "black-ceramic"
        App.MaterialTheme.reducedMotion = false
        mouseMove(test, 399, 299)
    }

    function cleanup() { App.MaterialTheme.reducedMotion = false }

    function test_the_selection_travels_and_settles() {
        const strip = createTemporaryObject(rail, test)
        const frame = findChild(strip, "glideChosen")
        const last = findChild(strip, "entry3")
        tryVerify(() => frame.opacity === 1 && restsOn(frame, findChild(strip, "entry0")))
        const from = frame.y
        strip.chosen = 3
        verify(Math.abs(frame.y - from) < 1, "It leaves from where it was")
        let between = false
        let stretched = false
        for (let step = 0; step < 60 && !restsOn(frame, last); ++step) {
            wait(8)
            between = between || (frame.y > from + 2 && frame.y < last.y)
            stretched = stretched || frame.height > last.height + 4
        }
        verify(between, "It passes the entries on the way")
        verify(stretched, "The edge in front leads")
        tryVerify(() => restsOn(frame, last))
        compare(frame.opacity, 1)
        strip.height = 260
        last.Layout.preferredHeight = 44
        tryVerify(() => restsOn(frame, last), 1000, "It keeps to an entry that changes")
    }

    function test_reduced_motion_moves_at_once() {
        const strip = createTemporaryObject(rail, test)
        const frame = findChild(strip, "glideChosen")
        tryVerify(() => frame.opacity === 1)
        App.MaterialTheme.reducedMotion = true
        strip.chosen = 2
        verify(restsOn(frame, findChild(strip, "entry2")))
        findChild(strip, "glide").tour()
        verify(!findChild(strip, "glide").pointing)
    }

    function test_the_pointer_light_follows_and_leaves() {
        const strip = createTemporaryObject(rail, test)
        const frame = findChild(strip, "glidePointer")
        const second = findChild(strip, "entry1")
        const third = findChild(strip, "entry2")
        mouseMove(second, 30, 10)
        tryVerify(() => frame.opacity === 1 && restsOn(frame, second))
        mouseMove(third, 30, 10)
        tryVerify(() => restsOn(frame, third))
        mouseMove(findChild(strip, "entry0"), 30, 10)
        tryCompare(frame, "opacity", 0, 1000, "The chosen entry already has its pane")
    }

    function test_a_tour_visits_the_entries_and_ends() {
        const strip = createTemporaryObject(rail, test)
        const glide = findChild(strip, "glide")
        compare(glide.faces.length, 4)
        glide.tour()
        tryVerify(() => glide.pointing)
        tryVerify(() => !glide.pointing, 3000)
        compare(glide.step, 4)
    }
}
