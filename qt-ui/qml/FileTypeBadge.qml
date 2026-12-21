pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

// A large file-type badge: a glossy document with a folded corner, the type's glyph and
// the file's extension. The kind comes from the extension only; nothing is read from disk.
Item {
    id: badge

    property string fileName: ""
    property bool light: MaterialTheme.palette.light
    implicitWidth: 64
    implicitHeight: 78

    readonly property string extension: {
        const name = String(fileName || "").replace(/[\\/]+$/, "")
        const base = name.slice(Math.max(name.lastIndexOf("/"), name.lastIndexOf("\\")) + 1)
        const dot = base.lastIndexOf(".")
        return dot > 0 && dot < base.length - 1 ? base.slice(dot + 1).toLowerCase() : ""
    }
    readonly property string kind: kindOf(extension)
    readonly property var tones: ({
        video: ["#ff7a95", "#d02a62"], audio: ["#c79bff", "#7044f0"], archive: ["#ffd479", "#e0852c"],
        image: ["#63e8d2", "#1f9c9c"], document: ["#7db6ff", "#3260e2"], program: ["#8ff08a", "#2a9d5b"],
        disc: ["#b2c1ff", "#5d5fdc"], torrent: ["#6fe6ff", "#1f8bd0"], file: ["#b8c3d8", "#5d6a85"]
    })
    readonly property color startColor: tones[kind][0]
    readonly property color endColor: tones[kind][1]
    readonly property string kindLabel: ({
        video: qsTr("Video"), audio: qsTr("Audio"), archive: qsTr("Archive"), image: qsTr("Image"),
        document: qsTr("Document"), program: qsTr("Program"), disc: qsTr("Disc image"),
        torrent: qsTr("Torrent"), file: qsTr("File")
    })[kind]

    function kindOf(ext) {
        const groups = {
            video: ["mp4", "mkv", "avi", "mov", "webm", "wmv", "flv", "m4v", "ts", "mpg", "mpeg", "3gp", "m2ts"],
            audio: ["mp3", "flac", "wav", "aac", "ogg", "oga", "m4a", "opus", "wma", "alac", "aiff"],
            archive: ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "zst", "cab", "lz", "lzma"],
            image: ["jpg", "jpeg", "png", "gif", "webp", "bmp", "svg", "tif", "tiff", "heic", "avif", "ico", "psd"],
            document: ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "rtf", "odt", "ods", "epub", "csv", "md"],
            program: ["exe", "msi", "msix", "appx", "apk", "dmg", "pkg", "deb", "rpm", "appimage", "bat", "cmd"],
            disc: ["iso", "img", "vhd", "vhdx", "bin", "cue", "nrg"],
            torrent: ["torrent"]
        }
        for (const group in groups) {
            if (groups[group].includes(ext))
                return group
        }
        return "file"
    }

    readonly property var glyphs: ({
        video: "M9.5 7.5 L17 12 L9.5 16.5 Z",
        audio: "M10 16.5 A2.3 2.3 0 1 1 7.7 14.2 A2.3 2.3 0 0 1 10 16.5 Z M10 16.5 V7 L17 5.4 V14.6 M17 14.6 A2.3 2.3 0 1 1 14.7 12.3 A2.3 2.3 0 0 1 17 14.6 Z",
        archive: "M12 4 V5.6 M12 7.4 V9 M12 10.8 V12.4 M10 14 H14 V19 H10 Z M10 16.4 H14",
        image: "M5 17.5 L9.5 11.5 L12.8 15 L15 12.6 L19 17.5 Z M15.6 7.6 A1.6 1.6 0 1 1 14 9.2 A1.6 1.6 0 0 1 15.6 7.6 Z",
        document: "M7 8.5 H17 M7 12 H17 M7 15.5 H13.5",
        program: "M5 6.5 H19 V17.5 H5 Z M5 9.3 H19 M8.4 12.2 L10.4 14 L8.4 15.8 M12 15.8 H15.6",
        disc: "M12 4.5 A7.5 7.5 0 1 1 4.5 12 A7.5 7.5 0 0 1 12 4.5 Z M12 10 A2 2 0 1 1 10 12 A2 2 0 0 1 12 10 Z",
        torrent: "M12 4.5 V15.5 M7.8 11.6 L12 15.8 L16.2 11.6 M6.5 19 H17.5",
        file: ""
    })

    Canvas {
        id: sheet
        anchors.fill: parent
        renderTarget: Canvas.Image
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: badge
            function onStartColorChanged() { sheet.requestPaint() }
            function onEndColorChanged() { sheet.requestPaint() }
            function onLightChanged() { sheet.requestPaint() }
        }

        function outline(ctx, left, top, right, bottom, fold, radius) {
            ctx.beginPath()
            ctx.moveTo(left + radius, top)
            ctx.lineTo(right - fold, top)
            ctx.lineTo(right, top + fold)
            ctx.lineTo(right, bottom - radius)
            ctx.quadraticCurveTo(right, bottom, right - radius, bottom)
            ctx.lineTo(left + radius, bottom)
            ctx.quadraticCurveTo(left, bottom, left, bottom - radius)
            ctx.lineTo(left, top + radius)
            ctx.quadraticCurveTo(left, top, left + radius, top)
            ctx.closePath()
        }

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const w = width
            const h = height
            if (w < 8 || h < 8)
                return
            const left = w * .09
            const top = h * .04
            const right = w * .91
            const bottom = h * .90
            const fold = w * .26
            const radius = Math.min(w, h) * .09
            const mix = MaterialTheme.mix

            // Soft contact shadow under the sheet gives it lift from the card.
            ctx.save()
            const shadow = ctx.createRadialGradient(w * .5, bottom + h * .03, 1, w * .5, bottom + h * .03, w * .5)
            shadow.addColorStop(0, MaterialTheme.rgba("#000000", badge.light ? .22 : .45))
            shadow.addColorStop(1, MaterialTheme.rgba("#000000", 0))
            ctx.fillStyle = shadow
            ctx.scale(1, .28)
            ctx.fillRect(0, (bottom - h * .06) / .28, w, h * .3 / .28)
            ctx.restore()

            outline(ctx, left, top, right, bottom, fold, radius)
            const body = ctx.createLinearGradient(left, top, right, bottom)
            body.addColorStop(0, mix(badge.startColor, "#ffffff", .22, 1))
            body.addColorStop(.48, badge.startColor)
            body.addColorStop(1, badge.endColor)
            ctx.fillStyle = body
            ctx.fill()

            // Glass: a broad sheen on the upper half and a dark lower rim.
            ctx.save()
            ctx.clip()
            const sheen = ctx.createLinearGradient(0, top, 0, bottom)
            sheen.addColorStop(0, MaterialTheme.rgba("#ffffff", .42))
            sheen.addColorStop(.46, MaterialTheme.rgba("#ffffff", .08))
            sheen.addColorStop(.47, MaterialTheme.rgba("#ffffff", 0))
            sheen.addColorStop(1, MaterialTheme.rgba("#000000", .22))
            ctx.fillStyle = sheen
            ctx.fillRect(0, 0, w, h)
            const band = ctx.createLinearGradient(left, bottom - h * .26, left, bottom)
            band.addColorStop(0, MaterialTheme.rgba(badge.endColor, .0))
            band.addColorStop(.25, mix(badge.endColor, "#06070d", .35, .92))
            band.addColorStop(1, mix(badge.endColor, "#06070d", .55, .96))
            ctx.fillStyle = band
            ctx.fillRect(left, bottom - h * .26, right - left, h * .26)
            ctx.restore()

            outline(ctx, left + .5, top + .5, right - .5, bottom - .5, fold, radius)
            ctx.lineWidth = 1
            ctx.strokeStyle = MaterialTheme.rgba("#ffffff", .38)
            ctx.stroke()

            // The folded corner.
            ctx.beginPath()
            ctx.moveTo(right - fold, top)
            ctx.lineTo(right - fold, top + fold - radius * .6)
            ctx.quadraticCurveTo(right - fold, top + fold, right - fold + radius * .6, top + fold)
            ctx.lineTo(right, top + fold)
            ctx.closePath()
            const flap = ctx.createLinearGradient(right - fold, top, right, top + fold)
            flap.addColorStop(0, mix(badge.startColor, "#ffffff", .62, 1))
            flap.addColorStop(1, mix(badge.startColor, "#ffffff", .30, 1))
            ctx.fillStyle = flap
            ctx.fill()
            ctx.strokeStyle = MaterialTheme.rgba(badge.endColor, .45)
            ctx.stroke()
        }
    }

    // The type glyph, engraved into the sheet's upper part.
    Item {
        visible: badge.glyphs[badge.kind] !== ""
        x: badge.width * .17
        y: badge.height * .17
        width: badge.width * .66
        height: width
        Shape {
            anchors.centerIn: parent
            width: 24
            height: 24
            scale: parent.width / 24
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: MaterialTheme.rgba("#000000", .28)
                strokeWidth: 2.4
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: 0; startY: 0
                PathSvg { path: badge.glyphs[badge.kind] }
            }
            ShapePath {
                strokeColor: "#ffffff"
                strokeWidth: 1.7
                fillColor: badge.kind === "video" ? "#ffffff" : "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: badge.glyphs[badge.kind] }
            }
        }
    }

    Text {
        x: badge.width * .09
        width: badge.width * .82
        y: badge.height * (.90 - .25)
        height: badge.height * .25
        text: badge.extension ? badge.extension.toUpperCase().slice(0, 5) : badge.kindLabel.toUpperCase()
        color: "#ffffff"
        font.bold: true
        font.letterSpacing: .6
        font.pixelSize: Math.max(8, Math.round(badge.height * (text.length > 4 ? .135 : .165)))
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        style: Text.Raised
        styleColor: MaterialTheme.rgba("#000000", .35)
    }

    Accessible.role: Accessible.Graphic
    Accessible.name: kindLabel
}
