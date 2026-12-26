import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtTest
import "../qml" as App

TestCase {
    id: test
    name: "SettingsMap"
    when: windowShown
    visible: true
    width: 600
    height: 400

    component Heading: Label { property bool sectionHeading: true; height: 30 }

    Component {
        id: settingsPage
        Item {
            width: 500
            height: 300
            property alias count: more.model
            App.SettingsMap {
                id: map
                objectName: "map"
                width: parent.width
                page: content
                viewport: view
                pageKey: "one"
            }
            Flickable {
                id: view
                objectName: "view"
                y: 50
                width: parent.width
                height: 200
                contentHeight: content.implicitHeight
                Column {
                    id: content
                    width: view.width
                    Heading { text: "First" }
                    Item { width: 10; height: 270 }
                    Column {
                        Heading { text: "Second & more" }
                        Item { width: 10; height: 270 }
                    }
                    Heading { text: "Hidden"; visible: false }
                    Repeater {
                        id: more
                        model: 1
                        Column {
                            required property int index
                            Heading { text: "Later " + index }
                            Item { width: 10; height: 270 }
                        }
                    }
                }
            }
        }
    }

    function init() { App.MaterialTheme.reducedMotion = true }
    function cleanup() { App.MaterialTheme.reducedMotion = false }

    function test_lists_the_visible_sections_and_leads_to_them() {
        const page = createTemporaryObject(settingsPage, test)
        const map = findChild(page, "map")
        const view = findChild(page, "view")
        tryVerify(() => map.sections.length === 3)
        verify(map.visible)
        compare(map.sections.map(section => section.title), ["First", "Second & more", "Later 0"])
        compare(map.current, 0)
        verify(map.moreBelow)
        compare(map.nextBelow, "Second & more")
        map.advance()
        compare(map.current, 1)
        compare(map.nextBelow, "Later 0")
        map.advance()
        compare(map.current, 2)
        map.scrollTo(10000)
        compare(view.contentY, view.contentHeight - view.height)
        verify(!map.moreBelow)
        compare(map.nextBelow, "")
        page.count = 2
        tryVerify(() => map.sections.length === 4)
    }

    function test_a_page_of_one_section_needs_no_map() {
        const page = createTemporaryObject(settingsPage, test)
        const map = findChild(page, "map")
        tryVerify(() => map.sections.length === 3)
        map.sections = [{title: "First", top: 0}]
        verify(!map.visible)
        compare(map.implicitHeight, 0)
    }
}
