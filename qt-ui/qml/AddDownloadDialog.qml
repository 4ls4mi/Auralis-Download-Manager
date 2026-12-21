import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Window
import "TransferData.js" as Transfer

DetachedDialogWindow {
    id: root
    objectName: "addDownloadWindow"
    property bool torrentMode: false
    property var requestInfo: null
    readonly property bool confirming: requestInfo !== null
    readonly property bool waitingForMetadata: confirming && !destinationEdited && requestInfo.info.probing
    readonly property bool browserWarning: confirming && requestInfo.info.browser_warning === true
    readonly property bool browserCredentialsUnavailable: confirming && requestInfo.info.browser_credentials_unavailable === true
    property string errorMessage: ""
    property bool destinationEdited: false
    property bool pickingDestination: false
    property int destinationPickRevision: 0
    property bool descriptionEdited: false
    property var categoryOptions: []
    property int clipboardRead: 0
    readonly property string spaceDestination: visible && confirming && visibility !== Window.Minimized
        ? destination.text.trim() : ""
    property var destinationSpace: null
    property int destinationSpaceRevision: 0
    property bool checkingDestinationSpace: false
    readonly property string fileNameText: {
        const path = destination.text.trim() || (confirming ? String(requestInfo.info.save_as || "") : "")
        return path.slice(Math.max(path.lastIndexOf("/"), path.lastIndexOf("\\")) + 1)
    }
    readonly property real incomingBytes: confirming && Number(requestInfo.info.size) > 0 ? Number(requestInfo.info.size) : 0
    readonly property string sourceHost: {
        const match = confirming ? /^[a-z][a-z0-9+.-]*:\/\/(?:[^@\/?#]*@)?([^\/?#:]+)/i.exec(String(requestInfo.info.url || "")) : null
        return match ? match[1] : ""
    }
    readonly property bool spaceKnown: !!destinationSpace && destinationSpace.capacity > 0 && destinationSpace.available >= 0
    readonly property bool spaceShort: spaceKnown && incomingBytes > destinationSpace.available
    signal downloadAdded(var id, bool later)

    width: 595
    customFrame: true
    customFrameWindowType: Qt.Window
    transientParent: null
    modality: Qt.NonModal
    title: confirming ? (requestInfo.info.video ? qsTr("Confirm video download") : qsTr("Download File Info"))
                      : torrentMode ? qsTr("Add torrent") : qsTr("Add URL")

    onSpaceDestinationChanged: {
        ++destinationSpaceRevision
        destinationSpace = null
        if (spaceDestination)
            spaceTimer.restart()
        else
            spaceTimer.stop()
    }

    Timer {
        id: spaceTimer
        interval: 250
        onTriggered: root.checkDestinationSpace()
    }

    function checkDestinationSpace() {
        if (!spaceDestination || checkingDestinationSpace)
            return
        const revision = destinationSpaceRevision
        checkingDestinationSpace = true
        engine.request({local: "downloadDestinationSpace", file: spaceDestination}, function (reply, error) {
            checkingDestinationSpace = false
            if (revision === destinationSpaceRevision) {
                destinationSpace = error ? {} : reply || {}
            } else if (!spaceTimer.running) {
                checkDestinationSpace()
            }
        })
    }

    function openAddress(torrent) {
        const switchedWhileOpen = visible && !confirming && !busy && torrentMode !== torrent
        if (!confirming && !busy) {
            if (torrentMode !== torrent)
                ++clipboardRead
            torrentMode = torrent
        }
        if (visibility === Window.Minimized)
            showNormal()
        open()
        if (switchedWhileOpen)
            prefillAddress()
    }

    function isDownloadAddress(link) {
        return link.length <= 8192 && /^(https?|ftps?|ftpes):\/\//i.test(link)
    }

    function prefillAddress() {
        if (confirming || torrentMode || busy || address.text)
            return
        const read = ++clipboardRead
        engine.request({shellAction: "clipboard-prefill"}, function (reply, error) {
            if (read !== clipboardRead || !visible || visibility === Window.Minimized
                    || confirming || torrentMode || busy || address.text || error)
                return
            if (reply && typeof reply.url === "string" && isDownloadAddress(reply.url))
                address.text = reply.url
        })
    }

    function openForRequest(reply) {
        if (!reply || !reply.info)
            return
        const changed = !requestInfo || requestInfo.id !== reply.id
        requestInfo = reply
        categoryOptions = reply.categories || []
        if (changed) {
            invalidateDestinationPicker()
            destinationEdited = false
            descriptionEdited = false
            errorMessage = ""
            remember.checked = reply.info.remember || false
            connectionCount.value = 0
        }
        if (!destinationEdited)
            destination.text = reply.info.save_as || ""
        const suggestion = reply.info.description || ""
        if (!descriptionEdited && description.text !== suggestion)
            description.text = suggestion
        if (changed || !visible) {
            const index = categoryOptions.findIndex(item => item.key === reply.info.category)
            category.currentIndex = Math.max(0, index)
        }
        if (!visible || visibility === Window.Minimized)
            open()
    }

    function send(command, later) {
        busy = true
        errorMessage = ""
        engine.request(command, function (reply, error) {
            busy = false
            errorMessage = Transfer.problem(reply, error)
            if (errorMessage)
                return
            if (reply && reply.id !== undefined && reply.id !== null)
                downloadAdded(reply.id, later)
            hide()
            engine.refresh()
        })
    }

    function invalidateDestinationPicker() {
        ++destinationPickRevision
        if (pickingDestination) {
            pickingDestination = false
            engine.cancelDownloadDestinationPick()
        }
        if (savePicker.visible)
            savePicker.close()
    }

    function applyDownloadDestination(path) {
        if (!path)
            return
        destination.text = path
        destinationEdited = true
    }

    function browseDestination() {
        if (!confirming || busy || waitingForMetadata || pickingDestination)
            return
        const revision = ++destinationPickRevision
        pickingDestination = true
        engine.pickDownloadDestination(destination.text.trim(), function (path) {
            if (!visible || !confirming || revision !== destinationPickRevision)
                return
            pickingDestination = false
            if (path === null) {
                savePicker.destinationRevision = revision
                savePicker.selectedFile = engine.localFileUrl(destination.text.trim())
                savePicker.open()
            } else {
                applyDownloadDestination(path)
            }
        })
    }

    function submit(later) {
        if (busy || pickingDestination)
            return
        if (confirming) {
            const path = destination.text.trim()
            if (!path) {
                errorMessage = qsTr("Enter a destination file name.")
                return
            }
            send({action: "glass-file-info", category: "commit", ids: [requestInfo.id],
                queue: JSON.stringify({save_as: path, description: descriptionEdited ? description.text : null,
                    remember: remember.checked, chunks: connectionCount.value || null, later})}, later)
            return
        }
        const link = address.text.trim()
        if (torrentMode ? link.length > 8192 || !(/^magnet:\?/i.test(link)) : !isDownloadAddress(link)) {
            errorMessage = torrentMode ? qsTr("Enter a magnet link, or open a .torrent file.")
                : qsTr("Enter a valid HTTP, HTTPS, FTP, FTPS or FTPES address.")
            return
        }
        // The backend handles duplicate decisions and supplies the live file-info
        // confirmation for regular links. Magnet links use its silent torrent add.
        send({url: link, silent: torrentMode}, false)
    }

    function cancel() {
        if (busy)
            return
        invalidateDestinationPicker()
        if (confirming)
            send({action: "glass-file-info", category: "cancel", ids: [requestInfo.id]}, true)
        else
            hide()
    }

    onOpened: {
        if (!confirming) {
            address.forceActiveFocus()
            prefillAddress()
        }
    }
    onDismissRequested: cancel()
    onDismissed: {
        ++clipboardRead
        invalidateDestinationPicker()
        requestInfo = null
        address.clear()
        destination.clear()
        description.clear()
        connectionCount.value = 0
        errorMessage = ""
        destinationEdited = false
        descriptionEdited = false
    }

    component LegendEntry: RowLayout {
        id: legendEntry
        required property color tone
        required property string valueText
        spacing: 5
        Rectangle {
            Layout.preferredWidth: 9
            Layout.preferredHeight: 9
            radius: 4.5
            color: legendEntry.tone
            border.color: MaterialTheme.rgba("#ffffff", .35)
        }
        NumeralLabel {
            valueText: legendEntry.valueText
            color: root.colors.muted
            font.pixelSize: TypographyScale.pixels(12)
        }
    }

    bodyContent: [
        // The file first: what it is, how big it is, and the partition it lands on.
        Pane {
            id: summaryCard
            objectName: "downloadSummaryCard"
            visible: root.confirming
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            padding: 14
            background: GlassSurface { material: root.material; role: "card" }
            contentItem: ColumnLayout {
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16
                    FileTypeBadge {
                        id: fileBadge
                        objectName: "downloadFileBadge"
                        Layout.preferredWidth: 80
                        Layout.preferredHeight: 98
                        Layout.alignment: Qt.AlignTop
                        fileName: root.fileNameText
                        light: root.colors.light
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        Label {
                            objectName: "downloadFileName"
                            Layout.fillWidth: true
                            text: root.fileNameText || qsTr("Unnamed file")
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                            color: root.colors.text
                            font.family: root.fontFamilyForText(text)
                            font.pixelSize: TypographyScale.pixels(18)
                            font.bold: true
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            NumeralLabel {
                                objectName: "downloadFileSize"
                                valueText: !root.confirming ? "" : root.requestInfo.info.probing && root.incomingBytes <= 0
                                    ? qsTr("Checking size…") : root.incomingBytes > 0 ? Transfer.bytes(root.incomingBytes) : qsTr("Size unknown")
                                color: root.incomingBytes > 0 ? root.colors.text : root.colors.muted
                                font.pixelSize: TypographyScale.pixels(root.incomingBytes > 0 ? 27 : 17)
                                font.bold: true
                            }
                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: kindLabel.implicitWidth + 16
                                implicitHeight: kindLabel.implicitHeight + 6
                                radius: height / 2
                                color: MaterialTheme.rgba(fileBadge.startColor, .16)
                                border.color: MaterialTheme.rgba(fileBadge.startColor, .55)
                                Label {
                                    id: kindLabel
                                    anchors.centerIn: parent
                                    text: fileBadge.kindLabel
                                    color: MaterialTheme.mix(fileBadge.startColor, root.colors.text, root.colors.light ? .65 : .25, 1)
                                    font.pixelSize: TypographyScale.pixels(11)
                                    font.bold: true
                                }
                            }
                            Item { Layout.fillWidth: true }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: root.confirming ? (root.sourceHost ? qsTr("From %1").arg(root.sourceHost) : root.requestInfo.info.url) : ""
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                            color: root.colors.muted
                            ToolTip.visible: sourceHover.hovered && root.confirming
                            ToolTip.text: root.confirming ? String(root.requestInfo.info.url || "") : ""
                            HoverHandler { id: sourceHover }
                        }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: root.colors.divider
                    opacity: .7
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 7
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Canvas {
                            id: driveGlyph
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 20
                            readonly property color tone: root.colors.accent
                            onToneChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.reset()
                                const w = width, h = height
                                const body = ctx.createLinearGradient(0, 2, 0, h - 2)
                                body.addColorStop(0, MaterialTheme.mix(tone, "#ffffff", .45, 1))
                                body.addColorStop(.5, MaterialTheme.mix(tone, "#9aa3b8", .45, 1))
                                body.addColorStop(1, MaterialTheme.mix(tone, "#1a1d26", .55, 1))
                                ctx.beginPath()
                                ctx.roundedRect(1, 4, w - 2, h - 8, 3.5, 3.5)
                                ctx.fillStyle = body
                                ctx.fill()
                                ctx.strokeStyle = MaterialTheme.rgba("#000000", .45)
                                ctx.lineWidth = 1
                                ctx.stroke()
                                ctx.fillStyle = MaterialTheme.rgba("#ffffff", .55)
                                ctx.fillRect(4, 6, w - 8, 1)
                                ctx.beginPath()
                                ctx.arc(w - 6, h / 2 + 1.5, 1.7, 0, Math.PI * 2)
                                ctx.fillStyle = root.spaceShort ? root.colors.destructive : root.colors.positive
                                ctx.fill()
                            }
                            Connections {
                                target: root
                                function onSpaceShortChanged() { driveGlyph.requestPaint() }
                            }
                        }
                        Label {
                            objectName: "downloadDriveName"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: {
                                const space = root.destinationSpace || {}
                                const letter = String(space.root || "").replace(/[\\\/]+$/, "")
                                if (!letter)
                                    return qsTr("Destination drive")
                                return space.name ? qsTr("%1  %2").arg(letter).arg(space.name) : letter
                            }
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: root.colors.text
                            font.bold: true
                            font.pixelSize: TypographyScale.pixels(14)
                        }
                        Label {
                            visible: !!root.destinationSpace?.fileSystem
                            text: String(root.destinationSpace?.fileSystem || "")
                            color: root.colors.muted
                            font.pixelSize: TypographyScale.pixels(11)
                        }
                        NumeralLabel {
                            visible: root.spaceKnown
                            valueText: root.spaceKnown ? qsTr("%1 of %2 free").arg(Transfer.bytes(root.destinationSpace.available))
                                .arg(Transfer.bytes(root.destinationSpace.capacity)) : ""
                            color: root.colors.text
                            font.bold: true
                        }
                    }
                    DriveSpaceMeter {
                        objectName: "downloadDriveMeter"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 14
                        visible: root.spaceKnown
                        capacity: root.spaceKnown ? root.destinationSpace.capacity : 0
                        available: root.spaceKnown ? root.destinationSpace.available : 0
                        incoming: root.incomingBytes
                        usedColor: MaterialTheme.mix(root.colors.muted, root.colors.background, .38, 1)
                        incomingColor: root.colors.accent
                        warningColor: root.colors.destructive
                        trackColor: MaterialTheme.mix(root.colors.background, "#000000", .35, 1)
                    }
                    Flow {
                        Layout.fillWidth: true
                        visible: root.spaceKnown
                        spacing: 14
                        LegendEntry {
                            tone: MaterialTheme.mix(root.colors.muted, root.colors.background, .38, 1)
                            valueText: root.spaceKnown ? qsTr("Used %1").arg(Transfer.bytes(root.destinationSpace.capacity - root.destinationSpace.available)) : ""
                        }
                        LegendEntry {
                            visible: root.incomingBytes > 0
                            tone: root.spaceShort ? root.colors.destructive : root.colors.accent
                            valueText: qsTr("This download %1").arg(Transfer.bytes(root.incomingBytes))
                        }
                        LegendEntry {
                            visible: root.incomingBytes > 0 && !root.spaceShort
                            tone: MaterialTheme.mix(root.colors.background, "#000000", .1, 1)
                            valueText: root.spaceKnown ? qsTr("Free after %1").arg(Transfer.bytes(root.destinationSpace.available - root.incomingBytes)) : ""
                        }
                    }
                    NumeralLabel {
                        objectName: "downloadDestinationSpace"
                        Layout.fillWidth: true
                        visible: valueText !== ""
                        wrapMode: Text.WordWrap
                        color: root.spaceShort ? root.colors.destructive : root.colors.muted
                        font.bold: root.spaceShort
                        valueText: {
                            const space = root.destinationSpace
                            if (root.spaceDestination && space === null)
                                return qsTr("Checking drive space…")
                            if (root.spaceShort)
                                return qsTr("Not enough free space: %1 more is needed on this drive.")
                                    .arg(Transfer.bytes(root.incomingBytes - space.available))
                            if (!root.spaceKnown)
                                return qsTr("Drive space unavailable")
                            return ""
                        }
                    }
                }
            }
        },
        Label {
            visible: !root.confirming
            Layout.fillWidth: true
            text: root.torrentMode ? qsTr("Magnet link") : qsTr("Download address")
            color: root.colors.muted
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
        },
        TextField {
            id: address
            objectName: "downloadAddress"
            Layout.fillWidth: true
            visible: !root.confirming
            placeholderText: root.torrentMode ? "magnet:?xt=urn:btih:…" : "https://example.com/file.zip"
            color: root.colors.text
            background: GlassSurface { material: root.material; role: "field" }
            selectByMouse: true
            onTextEdited: ++root.clipboardRead
            onAccepted: root.submit(false)
            Accessible.name: qsTr("Download address")
        },
        Label {
            visible: !root.confirming && root.torrentMode
            color: root.colors.muted
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            text: qsTr("Starting a torrent contacts BitTorrent peers.")
        },
        Label {
            visible: root.confirming && !!root.requestInfo.info.error
            Layout.fillWidth: true
            text: root.confirming ? String(root.requestInfo.info.error || "") : ""
            textFormat: Text.PlainText
            color: root.colors.caution
            wrapMode: Text.WordWrap
        },
        Label {
            visible: root.browserWarning
            Layout.fillWidth: true
            text: qsTr("Your browser marked this download as potentially unsafe. Continue only if you trust its source.")
            textFormat: Text.PlainText
            color: root.colors.destructive
            font.bold: true
            wrapMode: Text.WordWrap
        },
        Label {
            visible: root.browserCredentialsUnavailable
            Layout.fillWidth: true
            text: qsTr("Auralis could not safely reuse this browser's sign-in. It will try without browser credentials, so downloads that require an account may fail.")
            textFormat: Text.PlainText
            color: root.colors.caution
            wrapMode: Text.WordWrap
        },
        Label { visible: root.confirming; text: qsTr("Category"); color: root.colors.muted },
        GlassComboBox {
            id: category
            visible: root.confirming
            Layout.fillWidth: true
            textRole: "name"
            model: root.categoryOptions
            Accessible.name: qsTr("Category")
            onActivated: function (index) {
                if (!root.confirming || !root.categoryOptions[index])
                    return
                const id = root.requestInfo.id
                engine.request({action: "glass-file-info", category: "category", ids: [id],
                    queue: JSON.stringify({category: root.categoryOptions[index].key})}, function (reply, error) {
                    if (root.confirming && root.requestInfo.id === id)
                        root.errorMessage = Transfer.problem(reply, error)
                })
            }
        },
        Label {
            visible: root.confirming
            text: qsTr("Save as")
            color: root.colors.muted
        },
        RowLayout {
            visible: root.confirming
            Layout.fillWidth: true
            TextField {
                id: destination
                objectName: "downloadDestination"
                Layout.fillWidth: true
                placeholderText: qsTr("Destination file name")
                readOnly: root.pickingDestination
                onTextEdited: root.destinationEdited = true
                color: root.colors.text
                font.family: root.fontFamilyForText(text)
                selectByMouse: true
                background: GlassSurface { material: root.material; role: "field" }
                Accessible.name: qsTr("Save as")
            }
            GlassButton {
                objectName: "browseDownloadDestination"
                material: root.material
                text: qsTr("Browse…")
                enabled: !root.busy && !root.waitingForMetadata && !root.pickingDestination
                onClicked: root.browseDestination()
            }
        },
        Label { visible: root.confirming; text: qsTr("Description"); color: root.colors.muted },
        TextField {
            id: description
            objectName: "downloadDescription"
            visible: root.confirming
            Layout.fillWidth: true
            placeholderText: qsTr("Description")
            onTextEdited: root.descriptionEdited = true
            color: root.colors.text
            font.family: root.fontFamilyForText(text)
            background: GlassSurface { material: root.material; role: "field" }
            Accessible.name: qsTr("Description")
        },
        CheckBox { id: remember; visible: root.confirming; text: qsTr("Remember the folder for this category") },
        RowLayout {
            visible: root.confirming
            Label { text: qsTr("Connections"); color: root.colors.muted }
            SpinBox {
                id: connectionCount
                objectName: "downloadConnectionCount"
                font.family: root.numeralInputFamily()
                from: 0
                to: 128
                editable: true
                Accessible.name: qsTr("Connections")
            }
            Label { text: qsTr("0 uses the default"); color: root.colors.muted }
        },
        Label {
            visible: root.errorMessage !== ""
            Layout.fillWidth: true
            text: root.errorMessage
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            color: root.colors.destructive
            Accessible.name: text
        }
    ]

    footer: Item {
        implicitHeight: actions.implicitHeight + 26
        GlassSurface {
            anchors.fill: parent
            anchors.leftMargin: root.frameChromeInset
            anchors.rightMargin: root.frameChromeInset
            anchors.topMargin: 2
            anchors.bottomMargin: 8
            material: root.material
            role: "footer"
            roundedPanel: true
        }
        RowLayout {
            id: actions
            anchors.fill: parent
            anchors.margins: 14
            anchors.leftMargin: root.frameChromeInset + 8
            anchors.rightMargin: root.frameChromeInset + 8
            spacing: 9
            GlassButton { material: root.material; text: qsTr("Cancel"); enabled: !root.busy; onClicked: root.cancel() }
            Item { Layout.fillWidth: true }
            GlassButton {
                material: root.material
                text: qsTr("Open .torrent…")
                visible: root.torrentMode && !root.confirming
                enabled: !root.busy
                onClicked: torrentPicker.open()
            }
            GlassButton {
                material: root.material
                text: qsTr("Download later")
                visible: root.confirming
                enabled: !root.busy && !root.waitingForMetadata && !root.pickingDestination
                onClicked: root.submit(true)
            }
            GlassButton {
                material: root.material
                accent: root.colors.positive
                objectName: "confirmStartDownload"
                text: root.busy ? qsTr("Working…") : root.browserWarning ? qsTr("Download anyway") : root.confirming || root.torrentMode ? qsTr("Start download") : qsTr("Continue")
                enabled: !root.busy && !root.waitingForMetadata && !root.pickingDestination
                onClicked: root.submit(false)
            }
        }
    }

    FileDialog {
        id: savePicker
        property int destinationRevision: 0
        title: qsTr("Save download as")
        fileMode: FileDialog.SaveFile
        onAccepted: {
            if (root.visible && root.confirming && destinationRevision === root.destinationPickRevision)
                root.applyDownloadDestination(engine.localPath(selectedFile))
        }
    }
    FileDialog {
        id: torrentPicker
        title: qsTr("Choose a torrent file to add")
        nameFilters: [qsTr("Torrent files (*.torrent)")]
        onAccepted: root.send({action: "glass-torrent-file", dir: engine.localPath(selectedFile)}, false)
    }
}
