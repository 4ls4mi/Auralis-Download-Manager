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
    readonly property string driveLetter: String(destinationSpace?.root || "").replace(/[\\\/]+$/, "")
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

    bodyContent: [
        // The fields, and beside them one slim tile: what the file is, how big it is and what
        // it leaves free on its drive. A narrow window has the tile as a short row on top.
        GridLayout {
            id: fileInfo
            visible: root.confirming
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            // Measured on the window, not on itself: its own fields would hold it wide.
            readonly property bool wide: (parent?.width ?? 0) >= 420
            columns: wide ? 2 : 1
            layoutDirection: wide ? Qt.RightToLeft : Qt.LeftToRight
            columnSpacing: 14
            rowSpacing: 10

            Pane {
                id: summaryTile
                objectName: "downloadSummaryTile"
                Layout.fillWidth: !fileInfo.wide
                Layout.fillHeight: fileInfo.wide
                Layout.preferredWidth: fileInfo.wide ? 134 : -1
                Layout.minimumWidth: 0
                padding: 10
                background: GlassSurface { material: root.material; role: "card"; roundedPanel: true }
                readonly property string details: {
                    if (!root.confirming)
                        return ""
                    const space = root.destinationSpace || {}
                    const lines = [fileBadge.kindLabel]
                    if (root.sourceHost)
                        lines.push(qsTr("From %1").arg(root.sourceHost))
                    if (root.spaceKnown)
                        lines.push([root.driveLetter, space.name, space.fileSystem].filter(part => !!part).join("  "),
                            qsTr("%1 of %2 free").arg(Transfer.bytes(space.available)).arg(Transfer.bytes(space.capacity)))
                    return lines.join("\n")
                }
                Accessible.role: Accessible.Grouping
                Accessible.name: details
                ToolTip.visible: tileHover.hovered && details !== ""
                ToolTip.delay: 400
                ToolTip.text: details
                HoverHandler { id: tileHover }

                contentItem: Item {
                    implicitWidth: tileContent.implicitWidth
                    implicitHeight: tileContent.implicitHeight
                    GridLayout {
                        id: tileContent
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        columns: fileInfo.wide ? 1 : 2
                        columnSpacing: 12
                        rowSpacing: fileInfo.wide ? 8 : 4
                        readonly property int align: fileInfo.wide ? Text.AlignHCenter : Text.AlignLeft

                        FileTypeBadge {
                            id: fileBadge
                            objectName: "downloadFileBadge"
                            Layout.preferredWidth: fileInfo.wide ? 48 : 40
                            Layout.preferredHeight: fileInfo.wide ? 58 : 48
                            Layout.alignment: Qt.AlignCenter
                            Layout.rowSpan: fileInfo.wide ? 1 : 3
                            fileName: root.fileNameText
                            light: root.colors.light
                        }
                        NumeralLabel {
                            objectName: "downloadFileSize"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            horizontalAlignment: tileContent.align
                            wrapMode: Text.WordWrap
                            valueText: !root.confirming ? "" : root.requestInfo.info.probing && root.incomingBytes <= 0
                                ? qsTr("Checking size…") : root.incomingBytes > 0 ? Transfer.bytes(root.incomingBytes) : qsTr("Size unknown")
                            color: root.incomingBytes > 0 ? root.colors.text : root.colors.muted
                            font.pixelSize: TypographyScale.pixels(root.incomingBytes > 0 ? 17 : 13)
                            font.bold: true
                        }
                        DriveSpaceMeter {
                            objectName: "downloadDriveMeter"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 16
                            visible: root.spaceKnown
                            capacity: root.spaceKnown ? root.destinationSpace.capacity : 0
                            available: root.spaceKnown ? root.destinationSpace.available : 0
                            incoming: root.incomingBytes
                            usedColor: root.colors.accent
                            usedEndColor: root.colors.secondary
                            incomingColor: root.colors.positive
                            warningColor: root.colors.destructive
                            trackColor: MaterialTheme.mix(root.colors.background, root.colors.text, .16, 1)
                        }
                        Flow {
                            id: spaceLines
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: fileInfo.wide ? 2 : 12
                            NumeralLabel {
                                objectName: "downloadDriveSpace"
                                width: fileInfo.wide ? spaceLines.width : Math.min(implicitWidth, spaceLines.width)
                                horizontalAlignment: tileContent.align
                                wrapMode: Text.WordWrap
                                color: root.colors.text
                                font.pixelSize: TypographyScale.pixels(12)
                                valueText: root.spaceKnown
                                    ? qsTr("%1 %2 free").arg(root.driveLetter).arg(Transfer.bytes(root.destinationSpace.available)).trim()
                                    : root.spaceDestination && root.destinationSpace === null ? qsTr("Checking drive space…")
                                    : qsTr("Drive space unavailable")
                            }
                            NumeralLabel {
                                objectName: "downloadSpaceAfter"
                                visible: root.spaceKnown && root.incomingBytes > 0 && !root.spaceShort
                                width: fileInfo.wide ? spaceLines.width : Math.min(implicitWidth, spaceLines.width)
                                horizontalAlignment: tileContent.align
                                wrapMode: Text.WordWrap
                                color: root.colors.muted
                                font.pixelSize: TypographyScale.pixels(12)
                                valueText: visible ? qsTr("%1 after").arg(Transfer.bytes(root.destinationSpace.available - root.incomingBytes)) : ""
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignTop
                spacing: 9
                Label {
                    text: qsTr("Save as")
                    color: root.colors.muted
                }
                RowLayout {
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
                }
                Label { text: qsTr("Category"); color: root.colors.muted }
                GlassComboBox {
                    id: category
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
                }
                Label { text: qsTr("Description"); color: root.colors.muted }
                TextField {
                    id: description
                    objectName: "downloadDescription"
                    Layout.fillWidth: true
                    placeholderText: qsTr("Description")
                    onTextEdited: root.descriptionEdited = true
                    color: root.colors.text
                    font.family: root.fontFamilyForText(text)
                    background: GlassSurface { material: root.material; role: "field" }
                    Accessible.name: qsTr("Description")
                }
            }
        },
        NumeralLabel {
            objectName: "downloadDestinationSpace"
            Layout.fillWidth: true
            visible: root.confirming && root.spaceShort
            wrapMode: Text.WordWrap
            color: root.colors.destructive
            font.bold: true
            valueText: root.spaceShort ? qsTr("Not enough free space: %1 more is needed on this drive.")
                .arg(Transfer.bytes(root.incomingBytes - root.destinationSpace.available)) : ""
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
        GlassCheckBox {
            id: remember
            visible: root.confirming
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: qsTr("Remember the folder for this category")
        },
        RowLayout {
            visible: root.confirming
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Label { text: qsTr("Connections"); color: root.colors.muted }
            GlassSpinBox {
                id: connectionCount
                objectName: "downloadConnectionCount"
                font.family: root.numeralInputFamily()
                from: 0
                to: 128
                editable: true
                Accessible.name: qsTr("Connections")
            }
            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: qsTr("0 uses the default")
                color: root.colors.muted
                wrapMode: Text.WordWrap
            }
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
