import QtQuick
import QtTest
import "../qml" as App

// The start-download window: one slim tile beside the fields, a row on top when it is narrow.
TestCase {
    name: "StartDownloadTile"
    property var space: ({root: "D:\\", name: "Data", fileSystem: "NTFS", capacity: 1000, available: 400})

    QtObject {
        id: fakeEngine
        function request(command, done) { if (command.local === "downloadDestinationSpace") done(space, "") }
        function cancelDownloadDestinationPick() {}
    }

    Component {
        id: factory
        App.AddDownloadDialog {
            property var engine: fakeEngine
            sizePreferenceKey: ""
        }
    }

    function open(size, width) {
        const dialog = createTemporaryObject(factory, null)
        verify(dialog)
        dialog.openForRequest({id: 1, categories: [{key: "a", name: "Compressed"}],
            info: {url: "https://user@example.com/a.zip", save_as: "D:\\Downloads\\a.zip", size, probing: false, category: "a"}})
        dialog.width = width
        tryVerify(() => dialog.spaceKnown, 2000)
        return dialog
    }

    function test_tileStandsRightOfTheFields() {
        const dialog = open(100, 595)
        const tile = findChild(dialog, "downloadSummaryTile")
        const field = findChild(dialog, "downloadDestination")
        tryVerify(() => tile.width > 0 && tile.mapToItem(null, 0, 0).x > field.mapToItem(null, field.width, 0).x)
        verify(tile.width < 160)
        compare(findChild(dialog, "downloadFileSize").valueText, "100 B")
        compare(findChild(dialog, "downloadDriveSpace").valueText, "D: 400 B free")
        compare(findChild(dialog, "downloadSpaceAfter").valueText, "300 B after")
        verify(tile.details.includes("example.com") && !tile.details.includes("user@"))
        verify(!findChild(dialog, "downloadDestinationSpace").visible)
        dialog.hide()
    }

    function test_narrowWindowKeepsEverythingInside() {
        const dialog = open(100, 365)
        const tile = findChild(dialog, "downloadSummaryTile")
        const field = findChild(dialog, "downloadDestination")
        const browse = findChild(dialog, "browseDownloadDestination")
        tryVerify(() => tile.mapToItem(null, 0, tile.height).y <= field.mapToItem(null, 0, 0).y)
        tryVerify(() => browse.mapToItem(null, browse.width, 0).x <= dialog.width)
        verify(tile.mapToItem(null, tile.width, 0).x <= dialog.width)
        dialog.hide()
    }

    function test_fullDriveIsSaidInWords() {
        const dialog = open(500, 595)
        const warning = findChild(dialog, "downloadDestinationSpace")
        tryVerify(() => warning.visible)
        verify(warning.valueText.includes("100 B"))
        verify(!findChild(dialog, "downloadSpaceAfter").visible)
        dialog.hide()
    }
}
