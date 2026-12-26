import QtQuick
import QtTest
import "../qml" as App

TestCase {
    id: test
    name: "FracturedPanelFinish"
    width: 850
    height: 650
    visible: true
    when: windowShown

    property var startingAppearance

    Component {
        id: appearancePage
        App.SettingsAppearance {
            width: 750
            backdrop: ({backdropAvailable: false})
        }
    }

    function init() {
        startingAppearance = App.WindowAppearance.snapshot()
    }

    function cleanup() {
        App.WindowAppearance.applyBackup(startingAppearance, true)
    }

    function test_picker_appears_only_for_fractured_acrylic() {
        App.MaterialTheme.current = "black-ceramic"
        const page = createTemporaryObject(appearancePage, test)
        const picker = findChild(page, "fracturedPanelFinish")
        verify(picker)
        verify(!picker.visible)
        App.MaterialTheme.current = "fractured-pearl"
        tryVerify(() => picker.visible)
        compare(picker.model.map(choice => choice.value).join(","),
                "acrylic,mica,tinted,blurred,translucent,frosted,hyperglass")
        picker.chosen("mica")
        compare(App.MaterialTheme.current, "fractured-pearl")
        compare(App.MaterialTheme.fracturedFinish, "mica")
    }

    function test_old_settings_default_without_changing_other_preferences() {
        App.WindowAppearance.applyBackup({
            "mh-glass-material": "fractured-pearl",
            "mh-glass-glass-translucency": "56",
            "mh-glass-qt-appearance": JSON.stringify({cornerRadius: 22})
        }, true)
        compare(App.MaterialTheme.current, "fractured-pearl")
        compare(App.MaterialTheme.fracturedFinish, "frosted")
        compare(App.MaterialTheme.translucency, .56)
        compare(App.WindowAppearance.cornerRadius, 22)
    }

    function test_saved_preferences_and_appearance_backup() {
        App.MaterialTheme.current = "fractured-pearl"
        App.MaterialTheme.tintColor = "#864288"
        App.MaterialTheme.translucency = .53
        App.MaterialTheme.fracturedFinish = "tinted"
        App.MaterialTheme.current = "black-ceramic"
        compare(App.MaterialTheme.fracturedFinish, "tinted")
        const snapshot = App.WindowAppearance.snapshot()
        compare(JSON.parse(snapshot["mh-glass-qt-appearance"]).fracturedFinish, "tinted")
        const stored = JSON.parse(App.WindowAppearance.persistence.saved)
        compare(JSON.parse(stored["mh-glass-qt-appearance"]).fracturedFinish, "tinted")
        App.MaterialTheme.fracturedFinish = "blurred"
        App.WindowAppearance.applyBackup(snapshot, true)
        compare(App.MaterialTheme.current, "black-ceramic")
        compare(App.MaterialTheme.fracturedFinish, "tinted")
        compare(App.MaterialTheme.translucency, .53)
        compare(App.MaterialTheme.tintColor.toString(), "#864288")
    }

    function test_theme_import_and_legacy_theme() {
        App.MaterialTheme.current = "fractured-pearl"
        App.MaterialTheme.fracturedFinish = "translucent"
        const theme = App.WindowAppearance.exportTheme()
        compare(theme.qt.fracturedFinish, "translucent")
        App.MaterialTheme.fracturedFinish = "blurred"
        verify(App.WindowAppearance.importTheme(theme))
        compare(App.MaterialTheme.current, "fractured-pearl")
        compare(App.MaterialTheme.fracturedFinish, "translucent")

        delete theme.qt.fracturedFinish
        App.MaterialTheme.fracturedFinish = "mica"
        verify(App.WindowAppearance.importTheme(theme))
        compare(App.MaterialTheme.fracturedFinish, "mica")
        theme.qt.fracturedFinish = "invalid"
        verify(App.WindowAppearance.importTheme(theme))
        compare(App.MaterialTheme.fracturedFinish, "mica")

        App.MaterialTheme.current = "black-ceramic"
        const other = App.WindowAppearance.exportTheme()
        compare(other.qt.fracturedFinish, undefined)
        other.qt.fracturedFinish = "acrylic"
        verify(App.WindowAppearance.importTheme(other))
        compare(App.MaterialTheme.fracturedFinish, "mica")
    }

    function test_every_theme_but_the_classic_ones_offers_hyperglass() {
        const page = createTemporaryObject(appearancePage, test)
        const picker = findChild(page, "windowFinish")
        const levels = findChild(page, "hyperGlassSettings")
        const structure = findChild(page, "hyperGlassStructure")
        verify(picker && levels && structure)
        App.MaterialTheme.windowFinish = App.MaterialTheme.defaultWindowFinish
        App.MaterialTheme.fracturedFinish = "frosted"
        for (const id of Object.keys(App.MaterialTheme.builtins)) {
            App.MaterialTheme.current = id
            const classic = App.MaterialTheme.isMdmPreset(id)
            const fractured = id === "fractured-pearl"
            compare(App.MaterialTheme.hyperGlassSelected, !classic && !fractured, id)
            tryCompare(picker, "visible", !classic && !fractured, 1000, id)
            tryCompare(levels, "visible", !classic && !fractured, 1000, id)
        }
        App.MaterialTheme.current = "mdm-classic"
        verify(!App.MaterialTheme.hyperGlassSelected)
        tryVerify(() => !picker.visible && !levels.visible)

        App.MaterialTheme.current = "black-ceramic"
        tryVerify(() => picker.visible)
        verify(structure.visible, "Every theme with glass can be cut to shards")
        const body = findChild(page, "hyperGlassBody")
        verify(!body.visible, "A whole window has no body behind shards")
        structure.chosen("fractured")
        compare(App.MaterialTheme.hyperGlass.themeStructure, "fractured")
        compare(App.MaterialTheme.hyperGlass.structure, App.MaterialTheme.defaultHyperGlass.structure,
                "Fractured Acrylic keeps its own structure")
        verify(App.MaterialTheme.wearsShards("black-ceramic") && !App.MaterialTheme.wearsShards("mdm-classic"))
        tryVerify(() => body.visible)
        structure.chosen("window")
        verify(!App.MaterialTheme.wearsShards("black-ceramic"))
        picker.chosen("material")
        compare(App.MaterialTheme.windowFinish, "material")
        verify(!App.MaterialTheme.hyperGlassSelected)
        tryVerify(() => !levels.visible)
        App.MaterialTheme.current = "fractured-pearl"
        App.MaterialTheme.fracturedFinish = "hyperglass"
        verify(App.MaterialTheme.hyperGlassSelected, "The panel finish decides for Fractured Acrylic")
        tryVerify(() => structure.visible)
    }

    function test_window_finish_is_saved_and_travels_with_a_theme() {
        App.MaterialTheme.current = "porcelain"
        App.MaterialTheme.windowFinish = "material"
        const snapshot = App.WindowAppearance.snapshot()
        App.MaterialTheme.windowFinish = "hyperglass"
        App.WindowAppearance.applyBackup(snapshot, true)
        compare(App.MaterialTheme.windowFinish, "material")
        App.WindowAppearance.applyBackup({"mh-glass-material": "porcelain"}, true)
        compare(App.MaterialTheme.windowFinish, "hyperglass", "Settings from older versions get the glass")

        App.MaterialTheme.setHyperGlass("frost", 44)
        const theme = App.WindowAppearance.exportTheme()
        compare(theme.qt.windowFinish, "hyperglass")
        compare(theme.qt.hyperGlass.frost, 44)
        App.MaterialTheme.setHyperGlass("frost", 12)
        App.MaterialTheme.windowFinish = "material"
        verify(App.WindowAppearance.importTheme(theme))
        compare(App.MaterialTheme.windowFinish, "hyperglass")
        compare(App.MaterialTheme.hyperGlass.frost, 44)
        theme.qt.windowFinish = "invalid"
        App.MaterialTheme.windowFinish = "material"
        verify(App.WindowAppearance.importTheme(theme))
        compare(App.MaterialTheme.windowFinish, "material")

        App.MaterialTheme.current = "mdm-classic"
        const classic = App.WindowAppearance.exportTheme()
        compare(classic.qt.windowFinish, undefined)
        compare(classic.qt.hyperGlass, undefined)
    }

    function test_panels_on_glass_keep_their_text_readable() {
        const theme = App.MaterialTheme
        for (const id of Object.keys(theme.builtins)) {
            theme.current = id
            const palette = theme.palette
            const limit = theme.glassReadableLimit(palette.ink, palette.muted)
            const light = theme.glassLightInk(palette.ink)
            const level = value => value <= .0031308 ? value * 12.92 : 1.055 * Math.pow(value, 1 / 2.4) - .055
            const wallpapers = (light ? [0, limit] : [limit, 1]).map(value => Qt.rgba(level(value), level(value), level(value), 1))
            const faces = [
                [palette.roleFaces?.sidebar || palette.background, palette.sidebarInk || palette.ink],
                [palette.roleFaces?.content || palette.background, palette.ink],
                [palette.roleFaces?.footer || palette.background, palette.footerInk || palette.ink]]
            for (const [face, ink] of faces) {
                const cover = theme.glassFaceOpacity(face, [ink], .16)
                verify(cover >= .16 && cover <= 1, id)
                const wanted = Math.min(4.5, theme.contrastRatio(ink, face))
                for (const behind of wallpapers)
                    verify(theme.contrastRatio(ink, theme.mix(behind, face, cover, 1)) >= wanted - .05, id + " " + ink + " on " + face)
            }
        }
    }
}
