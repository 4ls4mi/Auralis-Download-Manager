pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import QtCore

// The first-launch guide. A rail of steps stays on the left and the buttons stay in the footer, in
// the same places on every page; between them three shards of glass rearrange around each page's
// moving example, which swings away in depth as the next comes forward.
DetachedDialogWindow {
    id: root

    property bool automatic: false
    required property var languages
    property bool started: false
    property bool deferred: false
    property string languageProblem: ""
    property bool languageSaved: false
    property bool helpersChecked: false
    property bool checkingHelpers: false
    property var helperStatus: null
    property string helperProblem: ""
    property var failures: ({})
    property var queuedHelpers: []
    property string activeHelper: ""
    property bool requestingHelper: false
    readonly property bool canCheck: automatic && engine.ready && Boolean(hostWindow?.visible)
        && hostWindow.visibility !== Window.Minimized
    readonly property bool pending: preferences.languagePending || !preferences.browserDone || !preferences.helpersDone
    readonly property bool blockingAnnouncements: automatic && !deferred && (preferences.languagePending || started)
    readonly property var tools: Array.from(helperStatus?.tools ?? [])
    readonly property var missingHelpers: helperProblem ? [] : tools.filter(tool => tool?.name
        && (tool.path === null || tool.path === "")).map(tool => tool.name)
    readonly property bool installerBusy: helperStatus?.job?.state === "installing"
    readonly property bool batchRunning: requestingHelper || Boolean(activeHelper) || queuedHelpers.length > 0
    readonly property bool onScreen: visible && visibility !== Window.Minimized

    // Every page: its words, and where its example, words and note stand (parts of the stage).
    readonly property var steps: [
        {id: "language", name: qsTr("Language"), symbol: "web", tone: "#8fa8ff",
            title: qsTr("Welcome to Auralis"), text: qsTr("Choose the language you use every day. Every window follows it at once."),
            note: qsTr("You can change the interface language later in Settings."),
            shards: [[0, 0, .57, 1], [.57, 0, .43, .70], [.57, .70, .43, .30]]},
        {id: "browser", name: qsTr("Browser"), symbol: "app", tone: "#ff8fc4",
            title: qsTr("Download from any page"), text: "",
            note: qsTr("Videos and files on a page get a small glass button of their own."),
            shards: [[.49, 0, .51, .74], [0, 0, .49, 1], [.49, .74, .51, .26]]},
        {id: "helpers", name: qsTr("Helpers"), symbol: "video", tone: "#ffc46b",
            title: qsTr("Get videos and galleries"), text: qsTr("Install optional helpers to download videos, join media, and save galleries."),
            note: qsTr("Helper installs can finish in the background."),
            shards: [[0, .27, .55, .73], [.55, 0, .45, 1], [0, 0, .55, .27]]},
        {id: "downloads", name: qsTr("Downloads"), symbol: "activity", tone: "#6fe3c2",
            title: qsTr("Faster, in parts"), text: qsTr("Each file arrives over several connections at once. Watch every part fill up."),
            note: qsTr("Double-click a download to open its window."),
            shards: [[.36, 0, .64, 1], [0, .30, .36, .70], [0, 0, .36, .30]]},
        {id: "looks", name: qsTr("Looks"), symbol: "gem", tone: "#c39bff",
            title: qsTr("Make the glass yours"), text: qsTr("Pick a theme. Every window changes right away."),
            note: qsTr("Colors, shapes and motion are in Settings, under Appearance."),
            shards: [[0, 0, .56, .74], [.56, 0, .44, 1], [0, .74, .56, .26]]},
        {id: "tour", name: qsTr("Tour"), symbol: "search", tone: "#7fd0ff",
            title: "", text: "", note: "",
            shards: [[0, 0, 1, .70], [0, .70, .66, .30], [.66, .70, .34, .30]]},
        {id: "ready", name: qsTr("Ready"), symbol: "complete", tone: "#ff9d86",
            title: qsTr("You are ready"), text: qsTr("Copy a link anywhere and Auralis offers to download it."),
            note: qsTr("Open this guide again with the Set up Auralis button in Settings."),
            shards: [[.12, 0, .76, .68], [0, .68, .60, .32], [.60, .68, .40, .32]]}
    ]
    property int step: 0
    readonly property string page: steps[step].id
    readonly property bool lastStep: step === steps.length - 1

    // One turn of the page, from 0 to 1. The words change halfway, while they are out of sight.
    property real turn: 1
    property int direction: 1
    property int wordsStep: 0
    property var departed: steps[0].shards
    readonly property real settled: turn * turn * turn * (turn * (turn * 6 - 15) + 10)
    readonly property real burst: Math.sin(Math.PI * turn)
    readonly property real wordsLight: MaterialTheme.reducedMotion ? 1
        : turn < .40 ? 1 - turn / .40 : turn < .46 ? 0 : (turn - .46) / .54

    title: qsTr("Welcome")
    objectName: "startupSetupWindow"
    sizePreferenceKey: "welcomeGuideWindow"
    width: 980
    minimumWidth: 820
    minimumHeight: 560
    customFrame: true
    fillBody: true

    Settings {
        id: preferences
        category: "FirstLaunchSetup"
        property int wizardVersion: 0
        property bool languagePending: false
        property bool helpersDone: false
        property bool browserDone: false
    }

    function shardNow(index) {
        const from = departed[index]
        const to = steps[step].shards[index]
        return from.map((value, side) => value + (to[side] - value) * settled)
    }

    function showStep(next) {
        if (next < 0 || next >= steps.length || next === step)
            return
        departed = [0, 1, 2].map(shardNow)
        direction = next > step ? 1 : -1
        turning.stop()
        turn = 0
        step = next
        stage.present(steps[next].id)
        if (MaterialTheme.reducedMotion || !onScreen) {
            turn = 1
            wordsStep = next
        } else {
            turning.start()
        }
    }
    onTurnChanged: if (turn >= .42 && wordsStep !== step) wordsStep = step

    NumberAnimation { id: turning; target: root; property: "turn"; from: 0; to: 1; duration: 900 }

    function begin(first) {
        const selected = languages.findIndex(language => language.value === engine.interfaceLanguage)
        languageSelector.currentIndex = Math.max(0, selected)
        languageSaved = false
        turning.stop()
        turn = 1
        step = first
        wordsStep = first
        departed = steps[first].shards
        open()
        stage.reset(steps[first].id)
        Qt.callLater(() => nextButton.forceActiveFocus())
    }

    function present() {
        if (visible) {
            open()
            return
        }
        deferred = false
        started = true
        checkHelpers()
        begin(0)
    }

    function checkAtStartup() {
        if (!canCheck || deferred || started)
            return
        started = true
        if (!pending)
            return
        checkHelpers()
        begin(preferences.languagePending ? 0 : steps.findIndex(entry => entry.id === (preferences.browserDone ? "helpers" : "browser")))
    }

    function markSeen(id) {
        if (id === "language")
            preferences.languagePending = false
        else if (id === "browser")
            preferences.browserDone = true
        else if (id === "helpers")
            preferences.helpersDone = true
    }

    // Leaving the first page keeps its language first; the page stays if that fails.
    function goTo(next) {
        if (busy || next === step)
            return
        if (page === "language" && !languageSaved) {
            saveLanguage(() => goTo(next))
            return
        }
        for (let index = step; index < next; ++index)
            markSeen(steps[index].id)
        preferences.sync()
        browserSetup.cancelConfirmation()
        showStep(next)
    }

    function saveLanguage(then) {
        if (busy || !engine.ready || languageSelector.currentIndex < 0)
            return
        busy = true
        languageProblem = ""
        engine.request({action: "glass-setting", category: "language", queue: languageSelector.currentValue},
            function(result, error) {
                busy = false
                if (error || result?.saved !== true) {
                    languageProblem = qsTranslate("SettingsWindow", "Could not change the interface language.")
                    return
                }
                languageSaved = true
                if (then)
                    then()
            })
    }

    function finish() {
        if (busy)
            return
        for (const entry of steps)
            markSeen(entry.id)
        preferences.sync()
        deferred = true
        browserSetup.cancelConfirmation()
        hide()
    }

    function checkHelpers() {
        if (checkingHelpers || requestingHelper)
            return
        checkingHelpers = true
        engine.request({query: "glass-helpers"}, function(result, error) {
            checkingHelpers = false
            if (error || typeof result?.tools?.length !== "number") {
                helperProblem = error || qsTr("Could not check the installed helpers.")
                helpersChecked = true
                return
            }
            helperStatus = result
            helperProblem = ""
            if (Object.keys(failures).length > 0) {
                const updated = Object.assign({}, failures)
                for (const tool of tools) {
                    if (tool?.path)
                        delete updated[tool.name]
                }
                failures = updated
            }
            helpersChecked = true
            if (activeHelper && !requestingHelper && !installerBusy) {
                if (missingHelpers.includes(activeHelper)) {
                    const message = result.job?.name === activeHelper && result.job.state !== "ready"
                        ? result.job.state : qsTr("Could not verify the installation.")
                    rememberFailure(activeHelper, message)
                }
                activeHelper = ""
            }
            installNext()
        })
    }

    function rememberFailure(name, message) {
        const updated = Object.assign({}, failures)
        updated[name] = message
        failures = updated
    }

    function installMissing() {
        if (batchRunning || missingHelpers.length === 0)
            return
        failures = ({})
        queuedHelpers = missingHelpers.slice()
        installNext()
    }

    function installNext() {
        if (!engine.ready || checkingHelpers || requestingHelper || activeHelper || installerBusy || queuedHelpers.length === 0)
            return
        const absent = queuedHelpers.filter(name => missingHelpers.includes(name))
        queuedHelpers = absent.slice(1)
        if (absent.length === 0)
            return
        const name = absent[0]
        activeHelper = name
        requestingHelper = true
        engine.request({action: "glass-helpers", queue: JSON.stringify({name: name})}, function(result, error) {
            requestingHelper = false
            if (error || !result?.ok) {
                rememberFailure(name, error || qsTr("Could not start the installation."))
                activeHelper = ""
            }
            checkHelpers()
        })
    }

    onCanCheckChanged: if (canCheck) Qt.callLater(checkAtStartup)
    Component.onCompleted: {
        if (automatic && preferences.wizardVersion < 2) {
            preferences.languagePending = true
            preferences.helpersDone = false
            preferences.browserDone = false
            preferences.wizardVersion = 2
            preferences.sync()
        }
        if (canCheck)
            Qt.callLater(checkAtStartup)
    }
    onDismissRequested: finish()

    Timer {
        interval: 1100
        repeat: true
        running: engine.ready && (root.batchRunning || (root.page === "helpers" && root.onScreen))
        onTriggered: root.checkHelpers()
    }

    // One clock for everything that moves here, stopped with the window.
    FrameAnimation {
        running: root.onScreen && !MaterialTheme.reducedMotion
        onTriggered: stage.advance(Math.min(frameTime, .1))
    }

    component Heading: Label {
        Layout.fillWidth: true
        color: root.colors.ink
        font.pixelSize: TypographyScale.pixels(23)
        font.weight: Font.Bold
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
    }
    component Body: Label {
        Layout.fillWidth: true
        color: root.colors.ink
        font.pixelSize: TypographyScale.pixels(14)
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
    }

    // An example on its way in, on show, or swinging out.
    component Slot: Item {
        id: slot
        property string name: ""
        property real time: 0
        property bool leaving: false
        readonly property real moved: root.settled
        anchors.fill: parent
        anchors.margins: name === "tour" ? 13 : 16
        visible: name.length > 0 && opacity > 0
        opacity: leaving ? Math.max(0, 1 - 1.25 * moved) : Math.min(1, moved * 1.6 - .35)
        z: leaving ? 1 : 0
        transform: [
            Scale {
                origin.x: slot.width / 2
                origin.y: slot.height / 2
                xScale: slot.leaving ? 1 + .10 * slot.moved : .78 + .22 * slot.moved
                yScale: xScale
            },
            Rotation {
                origin.x: slot.width / 2
                origin.y: slot.height / 2
                axis { x: 0; y: 1; z: 0 }
                distanceToPlane: 1100
                angle: root.direction * (slot.leaving ? -56 * slot.moved : 24 * (1 - slot.moved))
            },
            Translate { x: root.direction * (slot.leaving ? -.62 * slot.width * slot.moved : .10 * slot.width * (1 - slot.moved)) }
        ]
        Loader {
            anchors.fill: parent
            active: root.visible && slot.name.length > 0 && slot.name !== "tour"
            sourceComponent: GuideScene { name: slot.name; time: MaterialTheme.reducedMotion ? 3.3 : slot.time }
        }
        Loader {
            id: tourLoader
            anchors.fill: parent
            active: root.visible && slot.name === "tour"
            sourceComponent: GuideTour { time: slot.time; held: stage.tourHeld }
        }
        readonly property var tour: tourLoader.item
    }

    bodyContent: [
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: 510
            spacing: 12

            Item {
                id: rail
                Layout.preferredWidth: TypographyScale.pixels(176)
                Layout.fillHeight: true
                GuidePane { anchors.fill: parent; seed: 4 }
                GlassGlide { id: railGlide; objectName: "guideRailGlide"; anchors.fill: parent }
                Column {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 4
                    Repeater {
                        model: root.steps
                        delegate: GlassButton {
                            id: entry
                            required property int index
                            required property var modelData
                            readonly property bool complete: modelData.id === "browser" ? browserSetup.installed
                                : modelData.id === "helpers" ? root.helpersChecked && !root.helperProblem
                                    && root.tools.length > 0 && root.missingHelpers.length === 0
                                : false
                            objectName: "guideStep-" + modelData.id
                            width: parent.width
                            height: Math.min(TypographyScale.pixels(46), (rail.height - 28 - 24) / root.steps.length)
                            bare: true
                            glide: railGlide
                            checked: root.step === index
                            enabled: !root.busy
                            text: modelData.name
                            Accessible.name: qsTr("Step %1 of %2: %3").arg(index + 1).arg(root.steps.length).arg(modelData.name)
                            onClicked: root.goTo(index)
                            contentItem: RowLayout {
                                spacing: 10
                                DashboardIcon {
                                    Layout.preferredWidth: 21
                                    Layout.preferredHeight: 21
                                    symbol: entry.modelData.symbol
                                    bold: true
                                    ink: MaterialTheme.safeAccent(entry.modelData.tone, Boolean(root.colors.light))
                                    surface: entry.faceColor
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: entry.modelData.name
                                    color: entry.buttonInk
                                    elide: Text.ElideRight
                                    font.pixelSize: TypographyScale.pixels(14)
                                    font.weight: entry.checked ? Font.Bold : Font.Medium
                                }
                                DashboardIcon {
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    visible: entry.complete
                                    symbol: "tick"
                                    bold: true
                                    ink: MaterialTheme.safeAccent(root.colors.positive, Boolean(root.colors.light))
                                    surface: entry.faceColor
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: stage
                objectName: "guideStage"
                Layout.fillWidth: true
                Layout.fillHeight: true
                property bool swapped: false
                property int tourHeld: -1
                readonly property Item front: swapped ? second : first
                readonly property Item back: swapped ? first : second
                readonly property real gap: 9
                // The tour keeps its words while it leaves.
                readonly property var tour: first.tour ?? second.tour

                function present(name) {
                    swapped = !swapped
                    tourHeld = -1
                    front.time = 0
                    front.name = name
                }
                function reset(name) {
                    back.name = ""
                    tourHeld = -1
                    front.time = 0
                    front.name = name
                }
                function advance(seconds) {
                    front.time += seconds
                    if (root.turn >= 1)
                        back.name = ""
                    else
                        back.time += seconds
                }

                // Shards let go, drift a little apart and lock together around the next page.
                component Shard: Item {
                    id: shard
                    required property int number
                    readonly property var place: root.shardNow(number)
                    readonly property real drift: MaterialTheme.reducedMotion ? 0 : root.burst
                    readonly property real across: LayoutMirroring.enabled ? 1 - place[0] - place[2] : place[0]
                    default property alias content: inside.data
                    x: (stage.width + stage.gap) * across + drift * 15 * Math.cos(number * 2.1 + root.step)
                    y: (stage.height + stage.gap) * place[1] + drift * 13 * Math.sin(number * 1.7 + root.step)
                    width: Math.max(1, (stage.width + stage.gap) * place[2] - stage.gap)
                    height: Math.max(1, (stage.height + stage.gap) * place[3] - stage.gap)
                    rotation: drift * (number % 2 ? 2.4 : -1.9) * root.direction
                    scale: 1 - .035 * drift
                    GuidePane { anchors.fill: parent; seed: shard.number + 1 }
                    Item { id: inside; anchors.fill: parent }
                }

                Shard {
                    objectName: "guideNoteShard"
                    number: 2
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 11
                        visible: root.steps[root.wordsStep].id !== "tour"
                        opacity: root.wordsLight
                        DashboardIcon {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            symbol: "details"
                            bold: true
                            ink: MaterialTheme.safeAccent(root.steps[root.wordsStep].tone, Boolean(root.colors.light))
                            surface: root.colors.background
                        }
                        Body {
                            Layout.fillHeight: true
                            verticalAlignment: Text.AlignVCenter
                            text: root.steps[root.wordsStep].note
                            font.pixelSize: TypographyScale.pixels(13)
                            elide: Text.ElideRight
                        }
                    }
                    GlassGlide { id: stopGlide; anchors.fill: parent; visible: stops.visible; opacity: root.wordsLight }
                    Grid {
                        id: stops
                        anchors.centerIn: parent
                        visible: root.steps[root.wordsStep].id === "tour"
                        opacity: root.wordsLight
                        columns: 3
                        spacing: 6
                        Repeater {
                            model: [["add", "#4ee08a"], ["start", "#58c8ff"], ["folder", "#ffb95c"], ["file", "#ff8fc4"], ["settings", "#c79bff"], ["activity", "#5fe0bd"]]
                            delegate: GlassButton {
                                id: place
                                required property int index
                                required property var modelData
                                readonly property var about: stage.tour?.stops[index]
                                objectName: "guideTourStop-" + index
                                width: 46
                                height: 38
                                bare: true
                                glide: stopGlide
                                checked: stage.tour?.stop === index
                                text: about?.title ?? ""
                                ToolTip.visible: hovered && text.length > 0
                                ToolTip.text: text
                                onClicked: stage.tourHeld = index
                                contentItem: Item {
                                    DashboardIcon {
                                        anchors.centerIn: parent
                                        width: 21
                                        height: 21
                                        symbol: place.modelData[0]
                                        bold: true
                                        ink: MaterialTheme.safeAccent(place.modelData[1], Boolean(root.colors.light))
                                        surface: place.faceColor
                                    }
                                }
                            }
                        }
                    }
                }

                Shard {
                    objectName: "guideWordsShard"
                    number: 1
                    Flickable {
                        id: wordsView
                        anchors.fill: parent
                        anchors.margins: 18
                        anchors.rightMargin: 14
                        contentWidth: width
                        contentHeight: Math.max(height, words.implicitHeight)
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentHeight > height
                        clip: true
                        opacity: root.wordsLight
                        ScrollBar.vertical: GlassScrollBar {}

                        ColumnLayout {
                            id: words
                            readonly property var about: root.steps[root.wordsStep]
                            readonly property var part: about.id === "tour" ? stage.tour?.stops[stage.tour.stop] : null
                            width: parent.width - 16
                            y: Math.max(0, (wordsView.height - implicitHeight) / 2)
                            spacing: 9

                            Heading { objectName: "guideTitle"; text: words.part?.title ?? words.about.title }
                            Body { visible: text.length > 0; text: words.part?.text ?? words.about.text }

                            GlassComboBox {
                                id: languageSelector
                                objectName: "startupLanguageSelector"
                                Layout.fillWidth: true
                                Layout.topMargin: 5
                                visible: words.about.id === "language"
                                model: root.languages
                                textRole: "label"
                                valueRole: "value"
                                font.family: root.fontFamilyForText(displayText)
                                enabled: !root.busy
                                Accessible.name: qsTranslate("SettingsWindow", "Interface language")
                                onActivated: {
                                    root.languageSaved = false
                                    root.saveLanguage(null)
                                }
                            }
                            Body {
                                visible: words.about.id === "language" && text.length > 0
                                text: root.languageProblem
                                color: root.colors.destructive
                            }

                            BrowserSetupOptions {
                                id: browserSetup
                                objectName: "startupBrowserSetupOptions"
                                Layout.fillWidth: true
                                visible: words.about.id === "browser"
                                monitoring: visible && root.onScreen
                            }

                            Repeater {
                                model: words.about.id === "helpers" ? root.tools : []
                                delegate: RowLayout {
                                    id: row
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Body {
                                        text: row.modelData.name === "yt-dlp" ? qsTr("yt-dlp · Video downloads")
                                            : row.modelData.name === "ffmpeg" ? qsTr("FFmpeg · Join and convert media")
                                            : qsTr("gallery-dl · Image galleries")
                                    }
                                    Label {
                                        readonly property string error: root.failures[row.modelData.name] || ""
                                        Layout.maximumWidth: 150
                                        color: error ? root.colors.destructive : row.modelData.path ? root.colors.positive : root.colors.muted
                                        text: error || (root.activeHelper === row.modelData.name ? qsTr("Installing…")
                                            : row.modelData.path ? qsTr("Installed") : qsTr("Missing"))
                                        font.pixelSize: TypographyScale.pixels(13)
                                        wrapMode: Text.WordWrap
                                        textFormat: Text.PlainText
                                    }
                                }
                            }
                            Body {
                                visible: words.about.id === "helpers" && (Boolean(root.helperProblem) || !root.helpersChecked)
                                text: root.helperProblem || qsTr("Checking installed helpers…")
                                color: root.helperProblem ? root.colors.destructive : root.colors.muted
                            }
                            GlassButton {
                                objectName: "installMissingComponents"
                                Layout.topMargin: 4
                                text: root.batchRunning ? qsTr("Installing helpers…") : qsTr("Install missing helpers")
                                accent: root.colors.positive
                                visible: words.about.id === "helpers" && root.missingHelpers.length > 0
                                enabled: engine.ready && !root.batchRunning && !root.installerBusy
                                onClicked: root.installMissing()
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                visible: words.about.id === "looks"
                                implicitHeight: themeList.implicitHeight
                                GlassGlide { id: themeGlide; anchors.fill: parent }
                                Column {
                                    id: themeList
                                    width: parent.width
                                    spacing: 3
                                    Repeater {
                                        model: ["violet-rail-wide-sweep", "coral-slate", "porcelain", "black-ceramic", "fractured-pearl"]
                                        delegate: GlassButton {
                                            id: look
                                            required property string modelData
                                            readonly property var sample: MaterialTheme.profile(modelData)
                                            objectName: "guideTheme-" + modelData
                                            width: parent.width
                                            height: TypographyScale.pixels(36)
                                            bare: true
                                            glide: themeGlide
                                            checked: MaterialTheme.current === modelData
                                            text: sample.name
                                            onClicked: MaterialTheme.current = modelData
                                            contentItem: RowLayout {
                                                spacing: 10
                                                Rectangle {
                                                    Layout.preferredWidth: 20
                                                    Layout.preferredHeight: 20
                                                    radius: 10
                                                    border.color: "#a0ffffff"
                                                    gradient: Gradient {
                                                        GradientStop { position: .35; color: look.sample.background }
                                                        GradientStop { position: .65; color: look.sample.accent }
                                                    }
                                                }
                                                Label {
                                                    Layout.fillWidth: true
                                                    text: look.text
                                                    color: look.buttonInk
                                                    elide: Text.ElideRight
                                                    font.pixelSize: TypographyScale.pixels(14)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            GlassCheckBox {
                                objectName: "guideShardsChoice"
                                visible: words.about.id === "looks" && MaterialTheme.glassStructureKey === "themeStructure"
                                text: qsTr("Cut the windows into shards")
                                checked: MaterialTheme.glassStructure === "fractured"
                                onToggled: MaterialTheme.setHyperGlass("themeStructure", checked ? "fractured" : "window")
                            }
                        }
                    }
                }

                Shard {
                    objectName: "guideExampleShard"
                    number: 0
                    Slot { id: first; leaving: stage.swapped; name: "" }
                    Slot { id: second; leaving: !stage.swapped; name: "" }
                }
            }
        }
    ]

    // The same three buttons on every page. One that has nothing to do goes dim and stays put.
    footer: Item {
        implicitHeight: actions.implicitHeight + 24
        GlassSurface { anchors.fill: parent; material: root.material; role: "footer" }
        RowLayout {
            id: actions
            readonly property int slot: TypographyScale.pixels(128)
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 10
            GlassButton {
                id: skipButton
                objectName: "skipStartupSetup"
                Layout.preferredWidth: actions.slot
                Layout.preferredHeight: TypographyScale.pixels(38)
                text: qsTr("Skip")
                enabled: !root.busy && !root.lastStep
                onClicked: root.finish()
            }
            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.batchRunning ? qsTr("Helper installs can finish in the background.")
                    : qsTr("%1 of %2").arg(root.step + 1).arg(root.steps.length)
                color: root.colors.muted
                elide: Text.ElideRight
            }
            GlassButton {
                id: backButton
                objectName: "backStartupSetup"
                Layout.preferredWidth: actions.slot
                Layout.preferredHeight: TypographyScale.pixels(38)
                text: qsTr("Back")
                enabled: !root.busy && root.step > 0
                onClicked: root.goTo(root.step - 1)
            }
            GlassButton {
                id: nextButton
                objectName: "continueStartupSetup"
                Layout.preferredWidth: actions.slot
                Layout.preferredHeight: TypographyScale.pixels(38)
                text: root.lastStep ? qsTr("Finish") : qsTr("Next")
                accent: root.colors.accent
                filled: true
                enabled: !root.busy && (root.page !== "language" || engine.ready)
                onClicked: root.lastStep ? root.finish() : root.goTo(root.step + 1)
            }
        }
    }
}
