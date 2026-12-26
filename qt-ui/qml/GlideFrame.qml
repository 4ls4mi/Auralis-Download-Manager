import QtQuick

// A frame that glides to whatever item it is aimed at, so one selection travels through a list, a
// rail or a toolbar instead of each entry lighting up on its own. The edge in front leads and the
// one behind follows: the frame stretches a little on its way, then settles. Once settled it keeps
// to the item as it moves or resizes.
Item {
    id: frame

    // The item to rest on, anywhere in the same window.
    property Item aim: null
    property bool shown: true
    property real margin: 0

    property Item followed: null
    property rect start: Qt.rect(0, 0, 0, 0)
    property real travel: 1
    readonly property bool present: shown && followed !== null && followed.visible
        && goal.width > 0 && goal.height > 0
    readonly property rect goal: {
        if (!followed || !parent)
            return Qt.rect(0, 0, 0, 0)
        const place = placeOf(followed)
        const origin = placeOf(parent)
        return Qt.rect(place.x - origin.x + margin, place.y - origin.y + margin,
                       Math.max(0, followed.width - 2 * margin), Math.max(0, followed.height - 2 * margin))
    }
    readonly property real leading: eased(travel * 1.55)
    readonly property real trailing: eased(travel)

    // Reads every position on the way up, so the goal follows layouts and scrolling by itself.
    function placeOf(item) {
        let x = 0
        let y = 0
        for (let step = item; step; step = step.parent) {
            x += step.x
            y += step.y
        }
        return Qt.point(x, y)
    }

    function eased(progress) {
        const left = Math.max(0, 1 - progress)
        return 1 - left * left * left
    }

    function between(from, to, forward) {
        return from + (to - from) * ((to > from) === forward ? leading : trailing)
    }

    function glide() {
        if (followed === aim)
            return
        // One button lets go before the next takes over, so go by what is still in sight.
        const travels = !MaterialTheme.reducedMotion && aim !== null && opacity > .35 && width > 0 && height > 0
        journey.stop()
        start = Qt.rect(x, y, width, height)
        travel = travels ? 0 : 1
        followed = aim
        if (travels)
            journey.start()
    }

    onAimChanged: glide()
    Component.onCompleted: glide()

    NumberAnimation {
        id: journey
        target: frame
        property: "travel"
        from: 0
        to: 1
        duration: 260
    }

    readonly property real farX: between(start.x + start.width, goal.x + goal.width, true)
    readonly property real farY: between(start.y + start.height, goal.y + goal.height, true)
    x: between(start.x, goal.x, false)
    y: between(start.y, goal.y, false)
    width: Math.max(0, farX - x)
    height: Math.max(0, farY - y)

    opacity: present ? 1 : 0
    visible: opacity > 0
    Behavior on opacity {
        NumberAnimation {
            duration: MaterialTheme.reducedMotion ? 0 : frame.present ? 120 : 170
            easing.type: Easing.OutCubic
        }
    }
}
