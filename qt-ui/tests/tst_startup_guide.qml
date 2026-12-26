import QtQuick
import QtTest
import "../qml" as App

TestCase {
    id: test
    name: "StartupGuide"
    when: windowShown
    visible: true
    width: 200
    height: 100

    // Stands in for the app's engine, which the guide finds by its context name.
    QtObject {
        id: engine
        property bool ready: true
        property string interfaceLanguage: "en"
        property bool refuse: false
        property var asked: []
        function request(what, done) {
            asked.push(what)
            if (what.query === "glass-helpers")
                done({tools: [{name: "yt-dlp", path: "x"}, {name: "ffmpeg", path: null}]}, "")
            else if (what.category === "language")
                done({saved: !refuse}, "")
            else
                done(null, "")
        }
    }

    Component {
        id: factory
        App.StartupSetup {
            languages: [{label: "English", value: "en"}, {label: "Deutsch", value: "de"}]
            sizePreferenceKey: ""
            acrylicMode: false
            background: null
        }
    }

    function place(guide, name) {
        const button = findChild(guide, name)
        const at = button.mapToItem(null, 0, 0)
        return [at.x, at.y, button.width, button.height].map(Math.round).join(",")
    }

    function init() {
        engine.asked = []
        engine.refuse = false
        App.MaterialTheme.reducedMotion = true
    }
    function cleanup() { App.MaterialTheme.reducedMotion = false }

    function test_the_buttons_never_move() {
        const guide = createTemporaryObject(factory, test)
        guide.present()
        const names = ["skipStartupSetup", "backStartupSetup", "continueStartupSetup"]
        tryVerify(() => findChild(guide, names[2]).width > 0)
        wait(80)
        const places = names.map(name => place(guide, name))
        const next = findChild(guide, names[2])
        for (let step = 0; step < guide.steps.length; ++step) {
            compare(guide.step, step)
            wait(20)
            compare(names.map(name => place(guide, name)), places, "Page " + guide.page)
            for (const name of names)
                verify(findChild(guide, name).visible, name)
            if (step < guide.steps.length - 1)
                next.clicked()
        }
        verify(guide.lastStep)
        verify(!findChild(guide, names[0]).enabled)
        next.clicked()
        verify(!guide.visible)
        verify(guide.deferred)
        verify(!guide.pending)
    }

    function test_the_language_is_kept_before_moving_on() {
        const guide = createTemporaryObject(factory, test)
        guide.present()
        engine.refuse = true
        guide.goTo(1)
        compare(guide.step, 0)
        verify(guide.languageProblem.length > 0)
        engine.refuse = false
        guide.goTo(3)
        compare(guide.step, 3)
        compare(engine.asked.filter(what => what.category === "language").length, 2)
        guide.goTo(0)
        guide.goTo(1)
        compare(engine.asked.filter(what => what.category === "language").length, 2, "It is saved once")
        guide.finish()
    }

    function test_the_shards_travel_between_arrangements() {
        App.MaterialTheme.reducedMotion = false
        const guide = createTemporaryObject(factory, test)
        guide.present()
        const shard = findChild(guide, "guideWordsShard")
        tryVerify(() => shard.width > 10)
        guide.goTo(1)
        verify(guide.turn < 1)
        compare(guide.wordsStep, 0)
        tryCompare(guide, "turn", 1, 3000)
        compare(guide.wordsStep, 1)
        verify(shard.x < 1)
        // Turning again halfway goes on from where the shards are.
        guide.goTo(2)
        wait(300)
        const halfway = guide.shardNow(1)
        guide.goTo(3)
        fuzzyCompare(guide.shardNow(1)[0], halfway[0], .05)
        tryCompare(guide, "turn", 1, 3000)
        guide.finish()
    }

    function test_the_tour_stays_where_it_is_told() {
        const guide = createTemporaryObject(factory, test)
        guide.present()
        guide.goTo(5)
        compare(guide.page, "tour")
        tryVerify(() => findChild(guide, "guideTourLens") !== null)
        const title = findChild(guide, "guideTitle")
        const first = title.text
        verify(first.length > 0)
        const find = (item, name) => item.objectName === name ? item
            : Array.from(item.children).reduce((found, child) => found ?? find(child, name), null)
        const stop = find(findChild(guide, "guideNoteShard"), "guideTourStop-3")
        verify(stop)
        stop.clicked()
        verify(title.text !== first)
        guide.finish()
    }
}
