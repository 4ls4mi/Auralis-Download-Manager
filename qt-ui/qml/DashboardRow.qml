import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "TransferData.js" as TransferData

Item {
    id: row
    required property string fileName
    required property string sizeLabel
    required property string statusLabel
    required property string speedLabel
    required property string timeLabel
    required property string recoveryLabel
    required property color statusInk
    required property real progress
    required property bool torrent
    required property bool mixed
    required property bool chosen
    required property var colors
    required property var telemetry
    required property var speedSamples
    required property real indicatorWidth
    required property real timeWidth
    property bool cursorFocused: false
    property string transferState: ""
    property bool transferring: false
    property bool animationsAllowed: true
    property bool compactView: false
    property bool classicMode: false
    property int classicHeight: 19
    property var classicColumns: []
    property var classicValues: ({})
    property string classicFileIcon: ""
    property real waterPhase: 0
    readonly property real blockScale: (WindowAppearance.connectionBlockSize ?? 100) / 100
    readonly property int baseRowHeight: compactView ? (recoveryLabel.length ? 52 : 40)
        : recoveryLabel.length ? 78 : colors.layout === "violetRail" ? 59 : 64
    readonly property bool studioChrome: colors.cleanStudio === true
    readonly property string fileSymbol: mixed ? "mixed" : torrent ? "peers"
        : studioChrome && (telemetry.is_video || /\.(mp4|mkv|mov|webm|avi|m4v)$/i.test(fileName)) ? "video" : "file"
    readonly property var counts: TransferData.connectionCounts(telemetry)
    readonly property int connectionCount: torrent ? Number(telemetry.torrent?.peers || 0)
        : transferState && !transferring ? 0 : counts.active
    readonly property int slotCount: Math.max(counts.active, counts.configured)
    readonly property bool usesSlotGrid: !torrent && slotCount > 4
    readonly property string connectionLabel: torrent
        ? (connectionCount === 1 ? qsTr("1 peer") : qsTr("%1 peers").arg(connectionCount))
        : counts.configured > 0 ? qsTr("%1 active, %2 configured").arg(connectionCount).arg(counts.configured)
        : (connectionCount === 1 ? qsTr("1 connection") : qsTr("%1 connections").arg(connectionCount))
    readonly property string connectionReadout: torrent ? connectionLabel
        : counts.configured > 0 ? qsTr("%1/%2").arg(connectionCount).arg(counts.configured) : String(connectionCount)
    readonly property var workers: torrent || usesSlotGrid || colors.mdm || !transferring
        ? [] : TransferData.runningConnections(telemetry)
    NumberAnimation on waterPhase {
        from: 0
        to: Math.PI * 2
        duration: 1350
        loops: Animation.Infinite
        running: row.visible && row.animationsAllowed && row.transferring && row.workers.some(worker => worker.state === "Receiving")
            && !MaterialTheme.reducedMotion && WindowAppearance.connectionAnimation !== "none"
    }

    signal selected(int modifiers)
    signal opened()
    signal optionsRequested()

    implicitHeight: classicMode ? classicHeight : Math.max(baseRowHeight, Math.ceil(
        (compactView ? 13 : 19) * blockScale + TypographyScale.pixels(12) + 8))
    Accessible.role: Accessible.ListItem
    Accessible.name: [fileName, sizeLabel, statusLabel, speedLabel, connectionLabel].filter(Boolean).join(", ")
    Accessible.selected: chosen
    Accessible.onPressAction: row.opened()

    Rectangle {
        anchors.fill: parent
        radius: row.classicMode ? 0 : row.colors.panelRadius || (row.studioChrome ? 5 : 8)
        color: row.chosen
            ? (row.studioChrome && row.colors.navigationFill
                ? row.colors.rowSelectionFill || row.colors.navigationFill
                : Qt.alpha(row.colors.accent, row.colors.light ? .22 : .20))
            : pointer.containsMouse ? Qt.alpha(row.studioChrome ? row.colors.ink : row.colors.accent,
                                               row.studioChrome ? .055 : .11) : "transparent"
        Behavior on color { ColorAnimation { duration: MaterialTheme.reducedMotion ? 0 : 170; easing.type: Easing.OutCubic } }
        border.width: row.cursorFocused || (row.chosen && !row.studioChrome) ? 1 : 0
        border.color: row.studioChrome ? row.colors.menuRail || row.colors.accent
            : Qt.alpha(row.colors.accent, row.cursorFocused ? .9 : .66)

        Rectangle {
            visible: !row.classicMode && row.studioChrome && row.chosen
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.margins: 2
            width: 3
            radius: 1.5
            color: row.colors.menuRail || row.colors.accent
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                row.optionsRequested()
            else
                row.selected(mouse.modifiers)
        }
        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                row.opened()
        }
    }

    Loader {
        anchors.fill: parent
        active: row.classicMode
        sourceComponent: ClassicTableCells {
            columns: row.classicColumns
            colors: row.colors
            values: row.classicValues
            fileIcon: row.classicFileIcon
            selected: row.chosen
            torrentSource: row.torrent
        }
    }

    RowLayout {
        visible: !row.classicMode
        anchors.fill: parent
        anchors.leftMargin: 11
        anchors.rightMargin: 11
        spacing: 9

        GlassCheckBox {
            objectName: "downloadRowCheckBox"
            Layout.preferredWidth: 24
            Layout.preferredHeight: 27
            padding: 2
            checked: row.chosen
            Accessible.name: qsTr("Select %1").arg(row.fileName)
            onClicked: row.selected(Qt.ControlModifier)
            MouseArea {
                anchors.fill: parent
                onClicked: mouse => row.selected(Qt.ControlModifier | mouse.modifiers)
            }
        }
        DashboardIcon {
            symbol: row.fileSymbol
            ink: row.mixed ? row.colors.secondary
                : row.studioChrome && row.colors.light ? row.colors.ink : row.colors.accent
            Layout.preferredWidth: 21
            Layout.preferredHeight: 21
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 85
            spacing: row.compactView ? 0 : 2
            Label {
                id: fileNameLabel
                Layout.fillWidth: true
                text: row.fileName
                textFormat: Text.PlainText
                font.family: row.Window.window?.fontFamilyForText?.(text) || ""
                elide: Text.ElideMiddle
                color: row.chosen ? row.colors.rowSelectionInk || row.colors.ink : row.colors.ink
                font.weight: Font.DemiBold
            }
            NumeralLabel {
                visible: !row.compactView
                Layout.fillWidth: true
                valueText: row.sizeLabel + (row.mixed ? "  ·  " + qsTr("Direct → Torrent") : row.torrent ? "  ·  " + qsTr("Torrent") : "")
                elide: Text.ElideRight
                color: row.colors.muted
                font.pixelSize: TypographyScale.pixels(11)
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                Rectangle {
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    radius: 3
                    color: row.statusInk
                }
                Label {
                    Layout.minimumWidth: 0
                    text: row.statusLabel
                    color: row.statusInk
                    elide: Text.ElideRight
                    font.pixelSize: TypographyScale.pixels(11)
                }
                NumeralLabel {
                    visible: row.speedLabel.length > 0
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    valueText: "·  " + row.speedLabel
                    color: row.colors.ink
                    elide: Text.ElideRight
                    font.pixelSize: TypographyScale.pixels(11)
                }
                Item { visible: !row.speedLabel.length; Layout.fillWidth: true }
            }
            Label {
                visible: row.recoveryLabel.length > 0
                Layout.fillWidth: true
                text: row.recoveryLabel
                elide: Text.ElideRight
                color: row.colors.caution
                font.pixelSize: TypographyScale.pixels(11)
            }
        }
        RowLayout {
            Layout.fillWidth: false
            Layout.minimumWidth: row.indicatorWidth
            Layout.maximumWidth: row.indicatorWidth
            spacing: 7

            RowLayout {
                Layout.fillWidth: false
                Layout.preferredWidth: Math.floor(row.indicatorWidth * .49)
                Layout.minimumWidth: 71
                spacing: 4
                GlassProgress {
                    Layout.fillWidth: true
                    baseHeight: row.compactView ? 14 : 22
                    value: row.progress
                    transferState: row.transferState
                    streams: row.torrent ? [] : TransferData.streams(row.telemetry?.segments, row.telemetry?.total)
                    animated: row.transferring && row.animationsAllowed
                    animationStyle: WindowAppearance.progressAnimation
                    shape: WindowAppearance.progressShape === "material"
                        ? (["bubble", "prism", "ice"].includes(profile.shape) ? profile.shape : "round") : WindowAppearance.progressShape
                    startColor: MaterialTheme.progressColors[0]
                    endColor: MaterialTheme.progressColors[1]
                }
                NumeralLabel {
                    Layout.preferredWidth: 30
                    valueText: Math.floor(row.progress * 100) + "%"
                    horizontalAlignment: Text.AlignRight
                    color: row.studioChrome && !row.colors.rowSelectionInk
                        ? row.colors.navigationInk || row.colors.accent : row.colors.ink
                    font.pixelSize: TypographyScale.pixels(row.studioChrome ? 12 : 11)
                    font.weight: row.studioChrome ? Font.Bold : Font.Normal
                }
            }

            ColumnLayout {
                Layout.fillWidth: false
                Layout.preferredWidth: Math.floor(row.indicatorWidth * .24)
                Layout.minimumWidth: row.compactView ? 41 : 46
                spacing: 1
                RowLayout {
                    visible: !row.colors.mdm && row.workers.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round((row.compactView ? 13 : 19) * row.blockScale)
                    spacing: 1
                    Repeater {
                        model: row.workers.length
                        delegate: ConnectionWater {
                            required property int index
                            readonly property var worker: row.workers[index] || ({})
                            Layout.fillWidth: true
                            baseHeight: row.compactView ? 12 : 18
                            Layout.maximumWidth: implicitWidth
                            value: TransferData.assigned(worker.id, row.telemetry.segments)
                            receiving: row.transferring && worker.state === "Receiving"
                            phase: row.waterPhase
                            shape: WindowAppearance.connectionShape === "material"
                                ? (["bubble", "prism", "ice"].includes(profile.shape) ? profile.shape : "round") : WindowAppearance.connectionShape
                            animationStyle: WindowAppearance.connectionAnimation
                            startColor: MaterialTheme.connectionColors[0]
                            endColor: MaterialTheme.connectionColors[1]
                        }
                    }
                }
                Loader {
                    active: !row.colors.mdm && row.usesSlotGrid && row.transferring
                    visible: active
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round((row.compactView ? 13 : 19) * row.blockScale)
                    sourceComponent: ConnectionSlotGrid {
                        activeCount: row.connectionCount
                        configuredCount: row.counts.configured
                    }
                }
                MdmSegmentMap {
                    visible: Boolean(row.colors.mdm) && !row.torrent && totalBytes > 0
                    Layout.fillWidth: true
                    baseHeight: row.compactView ? 10 : 15
                    segments: row.telemetry.segments || []
                    totalBytes: Number(row.telemetry.total || 0)
                }
                NumeralLabel {
                    Layout.fillWidth: true
                    color: row.colors.muted
                    valueText: row.connectionReadout
                    elide: Text.ElideRight
                    font.pixelSize: TypographyScale.pixels(10)
                }
            }

            Loader {
                Layout.fillWidth: true
                Layout.preferredWidth: Math.max(25, row.indicatorWidth * .23)
                Layout.preferredHeight: row.compactView ? 20 : 31
                active: row.speedSamples.length > 1 && row.speedSamples.some(sample => sample > 0)
                sourceComponent: TransferGraph {
                    samples: row.speedSamples
                    animationStyle: WindowAppearance.graphAnimation
                    flowActive: row.transferring && row.animationsAllowed
                    lineColor: MaterialTheme.graphColors[0]
                    endpointColor: MaterialTheme.graphColors[1]
                    gridColor: row.colors.divider
                    Accessible.name: qsTr("Recent transfer speed")
                }
            }
        }
        NumeralLabel {
            Layout.preferredWidth: row.timeWidth
            Layout.minimumWidth: 0
            valueText: row.timeLabel
            elide: Text.ElideLeft
            color: row.colors.muted
            horizontalAlignment: Text.AlignRight
            font.pixelSize: TypographyScale.pixels(12)
        }
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: row.classicMode ? 0 : 10
        anchors.rightMargin: anchors.leftMargin
        anchors.bottom: parent.bottom
        height: 1
        color: row.classicMode ? Qt.alpha(row.colors.divider, .56)
            : (row.studioChrome && row.colors.surfaceLine) || row.colors.divider
    }

    PlainTextToolTip {
        visible: pointer.containsMouse && (fileNameLabel.truncated || row.torrent || row.counts.configured > 0 || row.recoveryLabel.length > 0)
        delay: 650
        text: row.fileName + (row.mixed ? "\n" + qsTr("Started directly and continued via BitTorrent")
            : row.torrent ? "\n" + qsTr("BitTorrent download") : "")
            + (row.torrent || row.counts.configured > 0 ? "\n" + row.connectionLabel : "")
            + (row.recoveryLabel.length ? "\n" + row.recoveryLabel : "")
    }
}
