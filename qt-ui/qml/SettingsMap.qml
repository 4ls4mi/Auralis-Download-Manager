pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// What a settings page holds, in one line above it: every titled section as a button that scrolls
// to it, with the section on screen marked. When a page opens, a light runs through the buttons
// once, so nobody takes the page for shorter than it is.
Item {
    id: map

    required property Item page
    required property Flickable viewport
    property string opening: ""
    property string pageKey: ""
    readonly property var colors: MaterialTheme.palette

    property var sections: []
    property int current: 0
    readonly property bool useful: sections.length > 1
    // The section after the last one in sight, for the "more below" button.
    readonly property bool moreBelow: viewport.contentHeight - viewport.contentY - viewport.height > 36
    property string nextBelow: ""

    visible: useful
    implicitHeight: useful ? strip.implicitHeight : 0

    function collect(item, found) {
        for (const child of item.children) {
            if (!child.visible)
                continue
            if (child.sectionHeading === true && child.text.length)
                found.push({title: child.text, top: child.mapToItem(page, 0, 0).y})
            else
                collect(child, found)
        }
    }

    function refresh() {
        const found = []
        collect(page, found)
        if (found.length && found[0].top > 130 && opening.length)
            found.unshift({title: opening, top: 0})
        const known = sections.map(section => section.title).join("\n")
        if (found.map(section => section.title).join("\n") !== known)
            sections = found
        else
            for (let index = 0; index < found.length; ++index)
                sections[index].top = found[index].top
        locate()
    }

    function locate() {
        const atEnd = viewport.contentHeight - viewport.contentY - viewport.height < 4
        let reached = 0
        nextBelow = ""
        for (let index = 0; index < sections.length; ++index) {
            if (sections[index].top <= viewport.contentY + 46)
                reached = index
            if (!nextBelow && sections[index].top > viewport.contentY + viewport.height - 30)
                nextBelow = sections[index].title
        }
        current = atEnd && viewport.contentY > 0 ? Math.max(0, sections.length - 1) : reached
    }

    function scrollTo(top) {
        const target = Math.max(0, Math.min(top, viewport.contentHeight - viewport.height))
        travel.stop()
        if (MaterialTheme.reducedMotion) {
            viewport.contentY = target
            return
        }
        travel.to = target
        travel.start()
    }

    function advance() {
        const next = sections.find(section => section.top > viewport.contentY + viewport.height - 30)
        scrollTo(next ? next.top - 8 : viewport.contentY + viewport.height * .8)
    }

    onPageKeyChanged: {
        sections = []
        attention.restart()
        settle.restart()
    }
    Component.onCompleted: settle.restart()

    NumberAnimation {
        id: travel
        target: map.viewport
        property: "contentY"
        duration: 420
        easing.type: Easing.InOutCubic
    }
    // Pages fill in over a few frames; look once they have come to rest.
    Timer { id: settle; interval: 70; onTriggered: map.refresh() }
    Timer { id: attention; interval: 420; onTriggered: if (map.useful) stripGlide.tour() }
    Connections {
        target: map.viewport
        function onContentYChanged() { map.locate() }
        function onContentHeightChanged() { settle.restart() }
        function onHeightChanged() { settle.restart() }
        function onMovementStarted() { travel.stop() }
    }

    RowLayout {
        id: strip
        width: parent.width
        spacing: 8

        Label {
            text: qsTr("On this page")
            color: map.colors.muted
            font.pixelSize: TypographyScale.pixels(11)
            Layout.maximumWidth: TypographyScale.pixels(110)
            elide: Text.ElideRight
        }
        Rectangle {
            Layout.preferredWidth: count.implicitWidth + 12
            Layout.preferredHeight: count.implicitHeight + 4
            radius: height / 2
            color: Qt.alpha(map.colors.accent, .22)
            Label {
                id: count
                anchors.centerIn: parent
                text: map.sections.length.toLocaleString(Qt.locale(), "f", 0)
                color: map.colors.text
                font.pixelSize: TypographyScale.pixels(11)
                font.weight: Font.DemiBold
            }
        }
        Flickable {
            id: lane
            objectName: "settingsSectionStrip"
            Layout.fillWidth: true
            Layout.preferredHeight: row.implicitHeight
            contentWidth: row.implicitWidth
            contentHeight: height
            clip: true
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            Accessible.role: Accessible.List
            Accessible.name: qsTr("Sections on this page")

            function reveal(item) {
                if (!item)
                    return
                const target = Math.max(0, Math.min(contentWidth - width, item.x + item.width / 2 - width / 2))
                if (MaterialTheme.reducedMotion) {
                    contentX = target
                } else {
                    sideways.to = target
                    sideways.restart()
                }
            }
            NumberAnimation { id: sideways; target: lane; property: "contentX"; duration: 280; easing.type: Easing.OutCubic }
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const step = event.angleDelta.y || event.angleDelta.x
                    lane.contentX = Math.max(0, Math.min(lane.contentWidth - lane.width, lane.contentX - step * .5))
                }
            }

            GlassGlide { id: stripGlide; objectName: "settingsSectionGlide"; width: lane.contentWidth; height: lane.height }
            Row {
                id: row
                spacing: 3
                Repeater {
                    id: chips
                    model: map.sections
                    delegate: GlassButton {
                        id: chip
                        required property var modelData
                        required property int index
                        bare: true
                        glide: stripGlide
                        checked: map.current === index
                        text: modelData.title.replace(/&/g, "&&")
                        font.pixelSize: TypographyScale.pixels(12)
                        horizontalPadding: 10
                        verticalPadding: 4
                        implicitHeight: Math.max(26, implicitContentHeight + 8)
                        Accessible.name: modelData.title
                        onCheckedChanged: if (checked) lane.reveal(chip)
                        onClicked: map.scrollTo(map.sections[index].top - 8)
                    }
                }
            }
        }
    }
}
