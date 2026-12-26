pragma ComponentBehavior: Bound

import QtQuick

// The two panes that travel through a group of buttons: one lies under the chosen button, one
// follows the pointer or the keyboard. Place it behind the buttons and give it to their faces as
// `glide`; each face reports its own state and leaves the glass to these panes.
Item {
    id: group

    property Item picked: null
    property bool picking: false
    property Item pointed: null
    property bool pointing: false

    // Every face in the group; a tour lets the pointer's light run through them once, to show that
    // there is more than the chosen one. The pointer itself ends it.
    property var faces: []
    property int step: -1

    function enroll(face) {
        if (!faces.includes(face))
            faces.push(face)
    }

    function dismiss(face) {
        const index = faces.indexOf(face)
        if (index >= 0)
            faces.splice(index, 1)
    }

    function tour() {
        if (MaterialTheme.reducedMotion || pointing || !visible)
            return
        faces = faces.filter(face => face && face.visible)
        faces.sort((first, second) => {
            const a = first.mapToItem(group, 0, 0)
            const b = second.mapToItem(group, 0, 0)
            return Math.abs(a.y - b.y) > 4 ? a.y - b.y : a.x - b.x
        })
        if (faces.length < 2)
            return
        step = 0
        walk.start()
    }

    Timer {
        id: walk
        interval: Math.max(90, Math.min(190, 1100 / Math.max(1, group.faces.length)))
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (group.step < group.faces.length && group.step < 10) {
                group.pointed = group.faces[group.step]
                group.pointing = true
                ++group.step
            } else {
                stop()
                group.pointing = false
            }
        }
    }

    function pick(face, on) {
        if (on) {
            picking = true
            picked = face
        } else if (picked === face) {
            picking = false
        }
    }

    function point(face, on) {
        walk.stop()
        if (on) {
            pointing = true
            pointed = face
        } else if (pointed === face) {
            pointing = false
        }
    }

    component Pane: GlideFrame {
        id: pane

        property bool chosen: false
        readonly property var model: followed

        GlassFace {
            anchors.fill: parent
            chosen: pane.chosen
            hovered: group.pointing && group.pointed === pane.followed
            pressed: pane.model?.pressed ?? false
            focused: false
            usable: true
            light: pane.model?.light ?? MaterialTheme.palette.light
            face: pane.model?.face ?? "transparent"
            tone: pane.model?.tone ?? "#ffffff"
            radius: pane.model?.radius ?? 8
            outline: pane.model?.outline ?? "round"
            raised: pane.model?.raised ?? true
            presence: 0
            lamp: pane.followed
        }
    }

    Pane {
        objectName: "glideChosen"
        aim: group.picked
        shown: group.picking
        chosen: true
    }
    Pane {
        objectName: "glidePointer"
        aim: group.pointed
        shown: group.pointing && !(group.picking && group.picked === group.pointed)
    }
}
