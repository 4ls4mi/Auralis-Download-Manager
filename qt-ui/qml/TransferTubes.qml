import QtQuick
import QtQuick.Window
import "IndicatorLighting.js" as Lighting

Canvas {
    id: tubes

    property Item sourceItem
    property Item progressItem
    property Item connectionCard
    property Item gridItem
    property Repeater workers
    property bool mainTrunk: false
    property bool flowing: false
    property bool feedingConnections: false
    property string progressAnimation: "classic"
    property string connectionAnimation: "classic"
    property string progressLighting: "polished"
    property string connectionLighting: "polished"
    property real phase: 0
    property real slowPhase: phase
    property real progressPhase: phase
    property bool paintingPaused: false
    property color progressStart: MaterialTheme.palette.accent
    property color progressEnd: MaterialTheme.palette.secondary
    property color connectionStart: progressStart
    property color connectionEnd: progressEnd
    property color channelColor: MaterialTheme.palette.background
    property color channelEdge: MaterialTheme.palette.divider
    readonly property var progressStartTone: MaterialTheme.neonTone(progressStart)
    readonly property var progressEndTone: MaterialTheme.neonTone(progressEnd)
    readonly property var connectionStartTone: MaterialTheme.neonTone(connectionStart)
    readonly property var connectionEndTone: MaterialTheme.neonTone(connectionEnd)
    readonly property var progressFinish: Lighting.style(progressLighting)
    readonly property var connectionFinish: Lighting.style(connectionLighting)
    readonly property bool animateFlow: visible && flowing && !paintingPaused && !MaterialTheme.reducedMotion
    // The content cards reserve this lane for the vertical portion.
    property real sizeScale: 1
    property real gutter: 13 * sizeScale
    readonly property real mainDiameter: 8.5 * sizeScale
    readonly property real branchDiameter: 6.5 * sizeScale
    readonly property real hoseDiameter: 5.5 * sizeScale
    readonly property real nozzleOffset: 3 * sizeScale
    readonly property real manifoldOffset: 15 * sizeScale
    // The tubes float a little above the card and cast a soft shadow onto it.
    readonly property real shadowAlpha: MaterialTheme.palette.light ? .17 : .32
    // A window cut to its panels (Fractured Acrylic) shows nothing between them. The trunk crosses
    // those seams, so it adds its own lane to the window's shape: PanelBackdrop reads panelVertices.
    property bool joinsPanelShape: false
    property var panelVertices: []
    readonly property AuralisWindow tubeWindow: Window.window as AuralisWindow
    property AuralisWindow registeredWindow: null

    Accessible.ignored: true

    function syncPanelRegistration() {
        const target = joinsPanelShape ? tubeWindow : null
        if (registeredWindow === target)
            return
        registeredWindow?.unregisterAcrylicPanel(tubes)
        registeredWindow = target
        registeredWindow?.registerAcrylicPanel(tubes)
    }

    // The lane hugs the trunk's groove and shadow, so no unpainted pixel shows in a seam.
    function publishLane(top, bottom) {
        const left = Math.floor(gutter - mainDiameter * .62)
        const right = Math.ceil(gutter + mainDiameter * .95)
        const upper = Math.floor(top)
        const lower = Math.ceil(bottom)
        const current = panelVertices
        if (current.length === 4 && current[0].x === left && current[0].y === upper
                && current[2].x === right && current[2].y === lower)
            return
        panelVertices = [Qt.point(left, upper), Qt.point(right, upper), Qt.point(right, lower), Qt.point(left, lower)]
    }

    onJoinsPanelShapeChanged: syncPanelRegistration()
    onTubeWindowChanged: syncPanelRegistration()
    Component.onCompleted: syncPanelRegistration()
    Component.onDestruction: registeredWindow?.unregisterAcrylicPanel(tubes)

    onAvailableChanged: requestPaint()
    onSizeScaleChanged: requestPaint()
    onPaintingPausedChanged: if (!paintingPaused) requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onVisibleChanged: requestPaint()
    onSourceItemChanged: requestPaint()
    onProgressItemChanged: requestPaint()
    onConnectionCardChanged: requestPaint()
    onGridItemChanged: requestPaint()
    onWorkersChanged: requestPaint()
    onFlowingChanged: requestPaint()
    onFeedingConnectionsChanged: requestPaint()
    onPhaseChanged: if (animateFlow && ((progressItem && progressAnimation === "classic")
                       || (workers && (connectionAnimation === "classic" || connectionAnimation === "water")))) requestPaint()
    onSlowPhaseChanged: if (animateFlow && ((progressItem && progressAnimation === "jelly")
                         || (workers && connectionAnimation === "jelly"))) requestPaint()
    onProgressPhaseChanged: if (animateFlow && progressItem && progressAnimation === "water") requestPaint()
    onProgressAnimationChanged: requestPaint()
    onConnectionAnimationChanged: requestPaint()
    onProgressFinishChanged: requestPaint()
    onConnectionFinishChanged: requestPaint()
    onProgressStartChanged: requestPaint()
    onProgressEndChanged: requestPaint()
    onConnectionStartChanged: requestPaint()
    onConnectionEndChanged: requestPaint()
    onChannelColorChanged: requestPaint()
    onChannelEdgeChanged: requestPaint()

    Connections {
        target: tubes.sourceItem
        function onYChanged() { tubes.requestPaint() }
        function onHeightChanged() { tubes.requestPaint() }
    }

    Connections {
        target: tubes.progressItem
        function onXChanged() { tubes.requestPaint() }
        function onYChanged() { tubes.requestPaint() }
        function onWidthChanged() { tubes.requestPaint() }
        function onHeightChanged() { tubes.requestPaint() }
    }

    Connections {
        target: tubes.connectionCard
        function onYChanged() { tubes.requestPaint() }
    }

    Connections {
        target: tubes.workers
        function onCountChanged() { tubes.requestPaint() }
        function onItemAdded() { tubes.requestPaint() }
        function onItemRemoved() { tubes.requestPaint() }
    }

    Connections {
        target: tubes.gridItem
        function onXChanged() { tubes.requestPaint() }
        function onYChanged() { tubes.requestPaint() }
        function onWidthChanged() { tubes.requestPaint() }
        function onHeightChanged() { tubes.requestPaint() }
    }

    Connections {
        target: MaterialTheme
        function onReducedMotionChanged() { tubes.requestPaint() }
    }

    Connections {
        target: WindowAppearance
        function onConnectionBlockSizeChanged() { tubes.requestPaint() }
    }

    function trace(ctx, points, newPath = true) {
        if (newPath)
            ctx.beginPath()
        ctx.moveTo(points[0].x, points[0].y)
        for (let index = 1; index < points.length; ++index)
            ctx.lineTo(points[index].x, points[index].y)
    }

    // Elbows bend like real tubing rather than meeting at a mitre.
    function bendRadius(diameter) {
        return diameter * 1.45
    }

    // Replaces each corner with a sampled arc, so every layer below follows the same rounded centre line.
    function rounded(points, radius) {
        if (points.length < 3 || radius <= 0)
            return points
        const path = [points[0]]
        for (let index = 1; index < points.length - 1; ++index) {
            const before = points[index - 1]
            const corner = points[index]
            const after = points[index + 1]
            const inLength = Math.hypot(corner.x - before.x, corner.y - before.y)
            const outLength = Math.hypot(after.x - corner.x, after.y - corner.y)
            if (inLength < .01 || outLength < .01) {
                path.push(corner)
                continue
            }
            const inX = (corner.x - before.x) / inLength
            const inY = (corner.y - before.y) / inLength
            const outX = (after.x - corner.x) / outLength
            const outY = (after.y - corner.y) / outLength
            const cross = inX * outY - inY * outX
            const turn = Math.acos(Math.max(-1, Math.min(1, inX * outX + inY * outY)))
            if (Math.abs(cross) < .001 || turn < .01) {
                path.push(corner)
                continue
            }
            const half = Math.tan(turn / 2)
            const reach = Math.min(radius * half, inLength * .5, outLength * .5)
            const bend = reach / half
            const side = cross > 0 ? 1 : -1
            const startX = corner.x - inX * reach
            const startY = corner.y - inY * reach
            const centerX = startX - inY * side * bend
            const centerY = startY + inX * side * bend
            const start = Math.atan2(startY - centerY, startX - centerX)
            const steps = Math.max(2, Math.ceil(turn / (Math.PI / 14)))
            for (let step = 0; step <= steps; ++step) {
                const angle = start + side * turn * step / steps
                path.push(Qt.point(centerX + bend * Math.cos(angle), centerY + bend * Math.sin(angle)))
            }
        }
        path.push(points[points.length - 1])
        return path
    }

    function pathLength(points) {
        return points.slice(1).reduce((length, point, index) =>
            length + Math.hypot(point.x - points[index].x, point.y - points[index].y), 0)
    }

    function channel(ctx, runs, diameter) {
        const paths = runs.map(run => rounded(run, bendRadius(diameter)))
        const groove = (offset, lineWidth, style) => {
            ctx.beginPath()
            for (const path of paths)
                trace(ctx, offset ? railPoints(path, offset, true) : path, false)
            ctx.lineWidth = lineWidth
            ctx.strokeStyle = style
            ctx.stroke()
        }
        ctx.save()
        ctx.lineJoin = "round"
        ctx.lineCap = "round"
        // A carved groove: its lower lip catches the light, its upper wall falls into shadow.
        groove(diameter * .10, diameter * 1.44, MaterialTheme.rgba(channelEdge, .72))
        groove(0, diameter * 1.25, MaterialTheme.mix(channelColor, "#050812", .63, .92))
        groove(-diameter * .24, diameter * .60, MaterialTheme.rgba("#000000", .30))
        ctx.restore()
    }

    function dropShadow(ctx, center, radius) {
        ctx.beginPath()
        ctx.arc(center.x + radius * .24, center.y + radius * .38, radius * 1.04, 0, Math.PI * 2)
        ctx.fillStyle = MaterialTheme.rgba("#000000", shadowAlpha)
        ctx.fill()
    }

    // A domed fitting lit from the upper left.
    function dome(ctx, center, radius, tone, active) {
        dropShadow(ctx, center, radius)
        const lit = ctx.createRadialGradient(center.x - radius * .38, center.y - radius * .42, radius * .06,
            center.x, center.y, radius)
        lit.addColorStop(0, MaterialTheme.mix(tone.edge, "#ffffff", .55, 1))
        lit.addColorStop(.32, MaterialTheme.mix(tone.glow, tone.body, .25, 1))
        lit.addColorStop(.80, MaterialTheme.mix(tone.body, "#05060c", .42, 1))
        lit.addColorStop(1, MaterialTheme.mix(tone.core, "#020308", .72, 1))
        ctx.beginPath()
        ctx.arc(center.x, center.y, radius, 0, Math.PI * 2)
        ctx.fillStyle = lit
        ctx.fill()
        ctx.lineWidth = Math.max(.6, radius * .13)
        ctx.strokeStyle = MaterialTheme.rgba(tone.edge, active ? .58 : .30)
        ctx.stroke()
    }

    function intake(ctx, point, diameter, tone, active) {
        const radius = diameter * .64
        dome(ctx, point, radius, tone, active)
        // The bore: a dark well whose liquid glows while data flows.
        const bore = ctx.createRadialGradient(point.x, point.y, 0, point.x, point.y, radius * .46)
        bore.addColorStop(0, MaterialTheme.mix(tone.glow, tone.edge, active ? .5 : 0, active ? 1 : .55))
        bore.addColorStop(.62, MaterialTheme.mix(tone.core, tone.glow, active ? .4 : .1, 1))
        bore.addColorStop(1, MaterialTheme.mix(tone.core, "#020308", .7, 1))
        ctx.beginPath()
        ctx.arc(point.x + radius * .04, point.y + radius * .06, radius * .46, 0, Math.PI * 2)
        ctx.fillStyle = bore
        ctx.fill()
        ctx.beginPath()
        ctx.arc(point.x - radius * .40, point.y - radius * .44, Math.max(.5, radius * .14), 0, Math.PI * 2)
        ctx.fillStyle = MaterialTheme.rgba("#ffffff", active ? .85 : .55)
        ctx.fill()
    }

    // Points offset from a centre line. Screen-aligned rails keep their light on the upper left
    // wherever the tube travels, so a negative offset always faces the light.
    function railPoints(points, offset, screenAligned = false) {
        const rail = []
        let previous = 1
        for (let index = 0; index < points.length; ++index) {
            const point = points[index]
            let normalX = 0
            let normalY = 0
            for (const [from, to] of [[points[index - 1], point], [point, points[index + 1]]]) {
                if (!from || !to)
                    continue
                const length = Math.hypot(to.x - from.x, to.y - from.y)
                if (length < .001)
                    continue
                normalX += -(to.y - from.y) / length
                normalY += (to.x - from.x) / length
            }
            const length = Math.hypot(normalX, normalY)
            if (length < .001) {
                rail.push(point)
                continue
            }
            normalX /= length
            normalY /= length
            // Keep a constant distance through bends: lengthen the offset by the corner's mitre.
            const from = points[index - 1] || point
            const to = points[index - 1] ? point : points[index + 1]
            const span = Math.hypot(to.x - from.x, to.y - from.y)
            const facing = span > .001 ? Math.abs(normalX * -(to.y - from.y) + normalY * (to.x - from.x)) / span : 1
            const mitre = Math.min(1.6, 1 / Math.max(.62, facing))
            let sign = 1
            if (screenAligned) {
                const toward = normalX + normalY
                sign = Math.abs(toward) < .02 ? previous : toward < 0 ? -1 : 1
                previous = sign
            }
            rail.push(Qt.point(point.x + normalX * offset * sign * mitre, point.y + normalY * offset * sign * mitre))
        }
        return rail
    }

    function rail(ctx, points, offset, screenAligned = false) {
        trace(ctx, offset ? railPoints(points, offset, screenAligned) : points)
    }

    function pipeGradient(ctx, first, last, fromColor, toColor, alpha) {
        if (Math.abs(last.x - first.x) + Math.abs(last.y - first.y) < 8 || Qt.colorEqual(fromColor, toColor))
            return MaterialTheme.rgba(toColor, alpha)
        const fill = ctx.createLinearGradient(first.x, first.y, last.x, last.y)
        fill.addColorStop(0, MaterialTheme.rgba(fromColor, alpha))
        fill.addColorStop(1, MaterialTheme.rgba(toColor, alpha))
        return fill
    }

    function pipeRail(ctx, points, offset, width, firstColor, lastColor, alpha, screenAligned = false) {
        rail(ctx, points, offset, screenAligned)
        ctx.lineWidth = width
        ctx.strokeStyle = pipeGradient(ctx, points[0], points[points.length - 1], firstColor, lastColor, alpha)
        ctx.stroke()
    }

    function sweptReflection(ctx, points, firstTone, lastTone, diameter, active, crossed) {
        const first = points[0]
        const last = points[points.length - 1]
        const slant = diameter * 1.35
        const gradient = ctx.createLinearGradient(first.x - slant, first.y + slant,
            last.x + slant, last.y - slant)
        const strength = active ? .68 : .44
        const stops = crossed ? [0, .27, .50, .74, 1] : [0, .24, .45, .67, 1]
        const fades = crossed ? [.18, 1, .53, .20, .06] : [.12, .45, 1, .51, .14]
        for (let index = 0; index < stops.length; ++index)
            gradient.addColorStop(stops[index], MaterialTheme.mix(firstTone.edge, lastTone.edge,
                stops[index], strength * fades[index]))
        rail(ctx, points, -diameter * (crossed ? .23 : .10), true)
        ctx.lineWidth = diameter * (crossed ? .18 : .63)
        ctx.strokeStyle = gradient
        ctx.stroke()
        if (crossed) {
            const reflected = ctx.createLinearGradient(last.x - slant, last.y - slant,
                first.x + slant, first.y + slant)
            for (let index = 0; index < stops.length; ++index)
                reflected.addColorStop(stops[index], MaterialTheme.mix(lastTone.glow, firstTone.glow,
                    stops[index], strength * fades[index]))
            rail(ctx, points, diameter * .24, true)
            ctx.lineWidth = diameter * .16
            ctx.strokeStyle = reflected
            ctx.stroke()
        }
    }

    function patternedReflection(ctx, points, firstTone, lastTone, diameter, active, optic) {
        const facets = optic === 6
        const specks = optic === 8
        const spacing = diameter * (facets ? 1.65 : specks ? 3.20 : .92)
        const first = points[0]
        const last = points[points.length - 1]
        ctx.beginPath()
        for (let edge = 1; edge < points.length; ++edge) {
            const start = points[edge - 1]
            const end = points[edge]
            const dx = end.x - start.x
            const dy = end.y - start.y
            const length = Math.hypot(dx, dy)
            if (length < diameter * .45)
                continue
            const ux = dx / length
            const uy = dy / length
            const nx = Math.abs(uy) * diameter
            const ny = Math.abs(ux) * diameter
            const count = Math.max(1, Math.min(28, Math.round(length / spacing)))
            const step = length / count
            for (let index = 0; index < count; ++index) {
                const x = start.x + ux * step * (index + .5)
                const y = start.y + uy * step * (index + .5)
                if (facets) {
                    const side = (index + edge) % 2 ? -1 : 1
                    const inner = side * .12
                    const outer = side * .43
                    const bevel = step * .39
                    ctx.moveTo(x - ux * bevel + nx * outer, y - uy * bevel + ny * outer)
                    ctx.lineTo(x + ux * bevel + nx * outer, y + uy * bevel + ny * outer)
                    ctx.lineTo(x + ux * bevel * .38 + nx * inner, y + uy * bevel * .38 + ny * inner)
                    ctx.lineTo(x - ux * bevel * .45 + nx * inner, y - uy * bevel * .45 + ny * inner)
                    ctx.closePath()
                } else if (specks) {
                    const side = (index + edge) % 3 === 1 ? .24 : -.29
                    const radius = diameter * (index % 3 === 0 ? .113 : .073)
                    const pointX = x + nx * side
                    const pointY = y + ny * side
                    ctx.moveTo(pointX + radius, pointY)
                    ctx.arc(pointX, pointY, radius, 0, Math.PI * 2)
                } else {
                    ctx.moveTo(x - nx * .40, y - ny * .40)
                    ctx.quadraticCurveTo(x + ux * diameter * .34, y + uy * diameter * .34,
                        x + nx * .40, y + ny * .40)
                }
            }
        }
        if (facets || specks) {
            const brightness = specks ? (active ? .90 : .58) : (active ? .58 : .34)
            ctx.fillStyle = pipeGradient(ctx, first, last, firstTone.edge, lastTone.edge, brightness)
            ctx.fill()
        } else {
            ctx.lineWidth = diameter * .15
            ctx.strokeStyle = pipeGradient(ctx, first, last, firstTone.core, lastTone.core, .64)
            ctx.stroke()
            ctx.lineWidth = Math.max(.65, diameter * .068)
            ctx.strokeStyle = pipeGradient(ctx, first, last, firstTone.edge, lastTone.edge, active ? .66 : .39)
            ctx.stroke()
        }
    }

    function spectralReflection(ctx, points, firstTone, lastTone, diameter, active) {
        const first = points[0]
        const last = points[points.length - 1]
        const alpha = active ? .84 : .58
        const spectrum = ctx.createLinearGradient(first.x, first.y, last.x, last.y)
        spectrum.addColorStop(0, MaterialTheme.mix(firstTone.edge, "#65ffe6", .34, alpha))
        spectrum.addColorStop(.34, MaterialTheme.mix(firstTone.edge, "#ac89ff", .44, alpha))
        spectrum.addColorStop(.68, MaterialTheme.mix(lastTone.edge, "#ffad82", .40, alpha))
        spectrum.addColorStop(1, MaterialTheme.mix(lastTone.edge, "#89d8ff", .34, alpha))
        rail(ctx, points, -diameter * .34, true)
        ctx.lineWidth = Math.max(.9, diameter * .12)
        ctx.strokeStyle = spectrum
        ctx.stroke()
        pipeRail(ctx, points, diameter * .32, Math.max(.7, diameter * .08),
            lastTone.edge, firstTone.edge, active ? .45 : .27, true)
    }

    function currentGradient(ctx, first, last, firstTone, lastTone, length, active, offset) {
        if (!active || MaterialTheme.reducedMotion || length < 8)
            return pipeGradient(ctx, first, last, firstTone.glow, lastTone.glow, active ? .72 : .23)

        // A broad reflection travels along the continuous seam and fades at either end.
        const cycle = (phase / (Math.PI * 2) + 1 - offset / 100) % 1
        const middle = .12 + cycle * .76
        const reflectivity = .15 * Math.sin(Math.PI * cycle)
        const fluid = ctx.createLinearGradient(first.x, first.y, last.x, last.y)
        fluid.addColorStop(0, MaterialTheme.rgba(firstTone.glow, .72))
        fluid.addColorStop(Math.max(.01, middle - .29), MaterialTheme.mix(firstTone.glow, lastTone.glow,
            Math.max(0, middle - .29), .72))
        fluid.addColorStop(middle, MaterialTheme.mix(firstTone.glow, lastTone.glow, middle, .72 + reflectivity))
        fluid.addColorStop(Math.min(.99, middle + .29), MaterialTheme.mix(firstTone.glow, lastTone.glow,
            Math.min(1, middle + .29), .72))
        fluid.addColorStop(1, MaterialTheme.rgba(lastTone.glow, .72))
        return fluid
    }

    function flowingPulse(ctx, points, total, firstTone, lastTone, style, offset, diameter, primary) {
        const water = style === "water"
        const jelly = style === "jelly"
        const cycle = (jelly ? slowPhase : water && primary ? progressPhase : phase) / (Math.PI * 2)
        const pulseCount = water && total >= 60 ? (primary ? 4 : 2) : 1
        const span = Math.min(total, water ? (primary ? 32 : 22) : jelly ? 44 + 6 * Math.sin(slowPhase) : 30)
        for (let index = 0; index < pulseCount; ++index) {
            const position = ((cycle * (water ? 2 : 1) + index / pulseCount + 1 - offset / 100) % 1)
                * (total + span)
            let distance = 0
            for (let edge = 1; edge < points.length; ++edge) {
                const first = points[edge - 1]
                const last = points[edge]
                const dx = last.x - first.x
                const dy = last.y - first.y
                const spanLength = Math.hypot(dx, dy)
                const start = Math.max(0, position - span - distance)
                const end = Math.min(spanLength, position - distance)
                distance += spanLength
                if (end - start < .2)
                    continue
                const startX = first.x + dx * start / spanLength
                const startY = first.y + dy * start / spanLength
                const endX = first.x + dx * end / spanLength
                const endY = first.y + dy * end / spanLength
                ctx.beginPath()
                ctx.moveTo(startX, startY)
                ctx.lineTo(endX, endY)
                ctx.lineCap = "round"
                ctx.lineWidth = diameter * (water && primary ? .56 : jelly ? .44 : .32)
                const gradient = ctx.createLinearGradient(startX, startY, endX, endY)
                gradient.addColorStop(0, MaterialTheme.rgba(firstTone.glow, 0))
                gradient.addColorStop(jelly ? .43 : .72, MaterialTheme.rgba(lastTone.glow, primary && water ? .99 : .72))
                gradient.addColorStop(1, MaterialTheme.rgba(lastTone.glow, .08))
                ctx.strokeStyle = gradient
                ctx.stroke()
                ctx.lineWidth = diameter * (primary && water ? .21 : .13)
                gradient.addColorStop(jelly ? .59 : .84, MaterialTheme.rgba(lastTone.edge, .98))
                ctx.stroke()
            }
        }
    }

    // The tube's body: bands across its diameter, darkest at the wall and brightest toward the light,
    // shade a glass cylinder. A specular streak and the reflected rim light on the far side finish it.
    function cylinder(ctx, points, firstTone, lastTone, active, finish, diameter, optic) {
        const first = points[0]
        const last = points[points.length - 1]
        const mix = MaterialTheme.mix
        const frost = optic === 1
        const dark = optic === 4 || optic >= 11
        const lift = (active ? 1 : .64) * (dark ? .62 : 1)
        const bands = [
            [1.00, 0, mix(firstTone.core, "#04050b", .55, 1), mix(lastTone.core, "#04050b", .55, 1), frost ? .78 : 1],
            [.86, -.03, firstTone.core, lastTone.core, frost ? .62 : dark ? .97 : .93],
            [.66, -.07, mix(firstTone.core, firstTone.glow, .45, 1), mix(lastTone.core, lastTone.glow, .45, 1), (frost ? .55 : .86) * lift],
            [.45, -.12, firstTone.glow, lastTone.glow, (frost ? .48 : .80) * lift * finish.reflection],
            [.24, -.18, frost ? mix(firstTone.edge, "#f2fbff", .5, 1) : firstTone.edge,
                frost ? mix(lastTone.edge, "#f2fbff", .5, 1) : lastTone.edge, .72 * lift * finish.reflection]
        ]
        for (const [width, offset, from, to, alpha] of bands) {
            rail(ctx, points, offset * diameter, true)
            ctx.lineWidth = diameter * width
            ctx.strokeStyle = pipeGradient(ctx, first, last, from, to, alpha)
            ctx.stroke()
        }
        rail(ctx, points, -diameter * .27, true)
        ctx.lineWidth = Math.max(.6, diameter * .09)
        ctx.strokeStyle = MaterialTheme.rgba("#ffffff", (active ? .80 : .46) * finish.reflection * (dark ? .55 : 1))
        ctx.stroke()
        rail(ctx, points, diameter * .36, true)
        ctx.lineWidth = Math.max(.5, diameter * .07)
        ctx.strokeStyle = pipeGradient(ctx, first, last, firstTone.glow, lastTone.glow, active ? .46 : .22)
        ctx.stroke()
    }

    function castShadow(ctx, points, diameter) {
        ctx.save()
        ctx.translate(diameter * .26, diameter * .44)
        trace(ctx, points)
        ctx.lineWidth = diameter * 1.5
        ctx.strokeStyle = MaterialTheme.rgba("#000000", shadowAlpha * .42)
        ctx.stroke()
        ctx.lineWidth = diameter * 1.02
        ctx.strokeStyle = MaterialTheme.rgba("#000000", shadowAlpha)
        ctx.stroke()
        ctx.restore()
    }

    function pipe(ctx, corners, firstTone, lastTone, active, offset, animation, finish, diameter, primary = false) {
        const points = rounded(corners, bendRadius(diameter))
        const first = points[0]
        const last = points[points.length - 1]
        const total = pathLength(points)
        if (total < 2)
            return

        const optic = finish.optic || 0
        const frost = optic === 1
        const chrome = optic === 2
        const underlit = optic === 3
        const smoke = optic === 4

        ctx.lineJoin = "round"
        ctx.lineCap = "butt"
        castShadow(ctx, points, diameter)
        trace(ctx, points)
        ctx.lineWidth = diameter + finish.haloWidth * diameter * .45
        ctx.strokeStyle = pipeGradient(ctx, first, last, firstTone.glow, lastTone.glow, (active ? .22 : .08) * finish.halo)
        ctx.stroke()
        cylinder(ctx, points, firstTone, lastTone, active, finish, diameter, optic)
        trace(ctx, points)
        ctx.lineWidth = diameter * .12
        ctx.strokeStyle = animation === "classic" && optic !== 12
            ? currentGradient(ctx, first, last, firstTone, lastTone, total, active, offset)
            : pipeGradient(ctx, first, last, firstTone.glow, lastTone.glow, optic === 12 ? .14 : (active ? .70 : .23))
        ctx.stroke()

        if (frost) {
            pipeRail(ctx, points, -diameter * .19, diameter * .32,
                firstTone.edge, lastTone.edge, active ? .37 : .23, true)
            pipeRail(ctx, points, diameter * .24, diameter * .26,
                firstTone.glow, lastTone.glow, active ? .28 : .16, true)
        } else if (chrome) {
            const firstMirror = MaterialTheme.mix(firstTone.edge, "#f3faff", .63, 1)
            const lastMirror = MaterialTheme.mix(lastTone.edge, "#f3faff", .63, 1)
            pipeRail(ctx, points, -diameter * .37, Math.max(.8, diameter * .10),
                firstMirror, lastMirror, active ? .97 : .76, true)
            pipeRail(ctx, points, -diameter * .18, Math.max(.65, diameter * .07),
                firstTone.edge, lastTone.edge, active ? .84 : .57, true)
            pipeRail(ctx, points, diameter * .36, Math.max(.65, diameter * .08),
                firstMirror, lastMirror, active ? .57 : .38, true)
        } else if (underlit) {
            pipeRail(ctx, points, -diameter * .33, Math.max(.65, diameter * .08),
                firstTone.edge, lastTone.edge, active ? .32 : .22, true)
            pipeRail(ctx, points, diameter * .24, diameter * .33,
                firstTone.glow, lastTone.glow, active ? .69 : .41, true)
            pipeRail(ctx, points, diameter * .38, Math.max(.8, diameter * .09),
                firstTone.edge, lastTone.edge, active ? .96 : .65, true)
        } else if (smoke) {
            pipeRail(ctx, points, -diameter * .35, Math.max(.8, diameter * .09),
                firstTone.edge, lastTone.edge, active ? .75 : .60, true)
            pipeRail(ctx, points, diameter * .36, Math.max(.75, diameter * .09),
                firstTone.glow, lastTone.glow, active ? .58 : .43, true)
        } else if (optic === 5 || optic === 7) {
            sweptReflection(ctx, points, firstTone, lastTone, diameter, active, optic === 7)
        } else if (optic === 6 || optic === 8 || optic === 9) {
            patternedReflection(ctx, points, firstTone, lastTone, diameter, active, optic)
        } else if (optic === 10) {
            spectralReflection(ctx, points, firstTone, lastTone, diameter, active)
        } else if (optic === 11) {
            pipeRail(ctx, points, 0, diameter * .54,
                firstTone.glow, lastTone.glow, active ? .80 : .44)
            pipeRail(ctx, points, 0, diameter * .22,
                firstTone.edge, lastTone.edge, active ? .63 : .35)
        } else if (optic === 12) {
            pipeRail(ctx, points, -diameter * .42, Math.max(.83, diameter * .09),
                firstTone.edge, lastTone.edge, active ? .95 : .69, true)
            pipeRail(ctx, points, diameter * .42, Math.max(.83, diameter * .09),
                firstTone.glow, lastTone.glow, active ? .87 : .62, true)
        } else if (finish.caustic > 0) {
            // The cylinder carries the plain finish's highlight; caustics add a refracted seam.
            pipeRail(ctx, points, diameter * .19, Math.max(.55, diameter * .06),
                firstTone.edge, lastTone.edge, active ? .77 : .30, true)
        }
        // The hose bore stays lit. Its own droplet carries the visible motion.
        if (total >= 16 && active && animateFlow && animation !== "none")
            flowingPulse(ctx, points, total, firstTone, lastTone, animation, offset, diameter, primary)
    }

    function nozzle(ctx, outlet, active) {
        const bore = hoseDiameter * .58
        const boreHeight = hoseDiameter * .285
        const collar = hoseDiameter * .62
        const collarHeight = hoseDiameter * .56
        const collarTop = outlet.y - collarHeight * .8
        const first = connectionStartTone
        const last = connectionEndTone
        const optic = connectionFinish.optic || 0
        const darkCollar = optic === 4 || optic >= 11
        ctx.beginPath()
        ctx.ellipse(outlet.x - collar + collar * .22, collarTop + collarHeight * .30, collar * 2, collarHeight)
        ctx.fillStyle = MaterialTheme.rgba("#000000", shadowAlpha)
        ctx.fill()
        ctx.beginPath()
        ctx.ellipse(outlet.x - collar, collarTop, collar * 2, collarHeight)
        if (optic === 3) {
            const lowerLight = ctx.createLinearGradient(outlet.x, collarTop, outlet.x, collarTop + collarHeight)
            lowerLight.addColorStop(0, MaterialTheme.rgba(first.core, .92))
            lowerLight.addColorStop(.62, MaterialTheme.rgba(first.body, .82))
            lowerLight.addColorStop(1, MaterialTheme.rgba(last.glow, active ? .98 : .65))
            ctx.fillStyle = lowerLight
        } else {
            ctx.fillStyle = pipeGradient(ctx, Qt.point(outlet.x - collar, outlet.y), Qt.point(outlet.x + collar, outlet.y),
                darkCollar ? first.body : first.glow, darkCollar ? last.body : last.glow, active ? .92 : .48)
        }
        ctx.fill()
        // Round the collar: lit on the left, shaded on the right like the hose above it.
        const round = ctx.createLinearGradient(outlet.x - collar, 0, outlet.x + collar, 0)
        round.addColorStop(0, MaterialTheme.rgba("#000000", .18))
        round.addColorStop(.26, MaterialTheme.rgba("#ffffff", active ? .42 : .24))
        round.addColorStop(.46, MaterialTheme.rgba("#ffffff", 0))
        round.addColorStop(1, MaterialTheme.rgba("#000000", .40))
        ctx.fillStyle = round
        ctx.fill()
        ctx.lineWidth = .8 * sizeScale
        const rimAlpha = optic === 12 ? (active ? .96 : .68) : (active ? .84 : .48) * connectionFinish.reflection
        ctx.strokeStyle = optic === 2 ? MaterialTheme.mix(last.edge, "#f3faff", .63, active ? .97 : .76)
            : MaterialTheme.rgba(last.edge, rimAlpha)
        ctx.stroke()
        ctx.beginPath()
        ctx.ellipse(outlet.x - bore * .5, outlet.y - boreHeight * .57, bore, boreHeight)
        ctx.fillStyle = optic === 11 ? MaterialTheme.mix(first.glow, last.glow, .5, active ? .92 : .60)
            : MaterialTheme.mix(first.core, last.core, .5, .94)
        ctx.fill()
    }

    function droplet(ctx, outlet, surfaceY, cellWidth, index) {
        const jelly = connectionAnimation === "jelly"
        const cycle = Lighting.dropCycle(phase, slowPhase, index, connectionAnimation)
        const fall = surfaceY - outlet.y
        const radius = Math.min(hoseDiameter * .32, cellWidth * .09, fall * .38)
        if (fall < 2.5 * sizeScale || radius < .85 * sizeScale || cycle >= Lighting.dropContact)
            return

        const first = connectionStartTone
        const last = connectionEndTone
        const ink = MaterialTheme.rgba
        ctx.save()
        ctx.beginPath()
        ctx.rect(outlet.x - radius - 1, outlet.y + .45, (radius + 1) * 2, fall - .45)
        ctx.clip()
        // End at the animated meniscus. The vessel paints the impact inside its clip.
        const flight = cycle / Lighting.dropContact
        const y = outlet.y + (fall - radius * 1.26) * flight * flight
        const x = outlet.x
        const length = radius * (jelly ? 2.2 + flight : 1.40 + flight * .75)
        const liquid = ctx.createLinearGradient(x - radius, y - radius, x + radius, y + radius)
        liquid.addColorStop(0, first.glow)
        liquid.addColorStop(.31, first.body)
        liquid.addColorStop(.65, last.core)
        liquid.addColorStop(1, last.glow)
        ctx.globalAlpha = Math.min(1, cycle * 22)
        ctx.beginPath()
        ctx.moveTo(x, y - length)
        ctx.bezierCurveTo(x - radius * .36, y - radius, x - radius, y - radius * .15, x - radius, y + radius * .30)
        ctx.bezierCurveTo(x - radius, y + radius * 1.58, x + radius, y + radius * 1.58, x + radius, y + radius * .30)
        ctx.bezierCurveTo(x + radius, y - radius * .18, x + radius * .36, y - radius, x, y - length)
        ctx.closePath()
        ctx.lineWidth = radius * .62
        ctx.strokeStyle = ink(last.glow, .22 * connectionFinish.halo)
        ctx.stroke()
        ctx.fillStyle = liquid
        ctx.fill()
        ctx.lineWidth = Math.max(.38, radius * .19)
        ctx.strokeStyle = ink(last.edge, .73 * connectionFinish.reflection)
        ctx.stroke()
        ctx.beginPath()
        ctx.moveTo(x - radius * .40, y - radius * .14)
        ctx.quadraticCurveTo(x - radius * .63, y + radius * .16, x - radius * .42, y + radius * .44)
        ctx.lineCap = "round"
        ctx.lineWidth = Math.max(.34, radius * .17)
        ctx.strokeStyle = ink(first.edge, .73)
        ctx.stroke()
        ctx.restore()
    }

    function connectionRows() {
        if (!gridItem || !workers || workers.count === 0 || gridItem.width <= 0)
            return []
        // Each row has its own header and each receiving cell its own outlet.
        const rows = []
        for (let index = 0; index < workers.count; ++index) {
            const worker = workers.itemAt(index)
            if (!worker || worker.width <= 0 || !worker.visible)
                continue
            const x = Number.isFinite(worker.liquidX) ? worker.liquidX : worker.width * Lighting.outletPosition
            const port = worker.mapToItem(tubes, x, -nozzleOffset)
            const headerY = port.y - (manifoldOffset - nozzleOffset)
            const surfaceY = Number.isFinite(worker.liquidSurface) ? worker.liquidSurface : worker.height * .76
            const surface = worker.mapToItem(tubes, 0, surfaceY).y
            let row = rows.find(entry => Math.abs(entry.y - headerY) < 1)
            if (!row) {
                row = {y: headerY, ports: [], receiving: false}
                rows.push(row)
            }
            row.ports.push({point: port, surface: surface, width: worker.width, index: index, receiving: worker.receiving})
            row.receiving = row.receiving || worker.receiving
        }
        return rows.sort((left, right) => left.y - right.y)
    }

    function progressOutlet() {
        return progressItem ? progressItem.mapToItem(tubes, Math.min(8 * sizeScale, progressItem.width * .12), progressItem.height * .5)
            : Qt.point(0, 0)
    }

    function paintProgress(ctx) {
        if (progressItem.width <= 0)
            return

        const outlet = progressOutlet()
        if (outlet.x <= gutter)
            return

        const junction = Qt.point(gutter, outlet.y)
        const branch = Qt.point(gutter + mainDiameter * .5, outlet.y)
        const mouth = progressItem.mapToItem(tubes, -3 * sizeScale, progressItem.height * .5)
        channel(ctx, [[junction, mouth]], mainDiameter)
        pipe(ctx, [branch, outlet], progressEndTone, progressEndTone,
            flowing, 0, progressAnimation, progressFinish, mainDiameter, true)
    }

    function paintTrunk(ctx) {
        if (!sourceItem || sourceItem.width <= 0 || !progressItem || progressItem.width <= 0)
            return

        const inlet = sourceItem.mapToItem(tubes, -10 * sizeScale, sourceItem.height * .5)
        const outlet = progressOutlet()
        if (outlet.y <= inlet.y)
            return

        const upper = Qt.point(gutter, inlet.y)
        const junction = Qt.point(gutter, outlet.y)
        const last = workers && workers.count > 0 ? workers.itemAt(workers.count - 1) : null
        const endY = last ? last.mapToItem(tubes, 0, -manifoldOffset).y + mainDiameter * .34 : outlet.y
        const lower = Qt.point(gutter, Math.max(junction.y, endY))
        if (joinsPanelShape)
            publishLane(inlet.y, lower.y)
        const run = [inlet, upper, junction]
        channel(ctx, [[inlet, upper, lower]], mainDiameter)
        pipe(ctx, run, progressStartTone, progressEndTone,
            flowing, 0, progressAnimation, progressFinish, mainDiameter, true)
        if (lower.y > junction.y)
            pipe(ctx, [junction, lower], progressEndTone, connectionStartTone,
                flowing && feedingConnections, 13, connectionAnimation, connectionFinish, mainDiameter)
        // A tee where each manifold leaves the trunk.
        for (const row of connectionRows()) {
            if (row.y > junction.y + mainDiameter && row.y <= lower.y + 1)
                dome(ctx, Qt.point(gutter, row.y), mainDiameter * .60, connectionStartTone, flowing && row.receiving)
        }
        intake(ctx, inlet, mainDiameter, progressStartTone, flowing)
        intake(ctx, junction, mainDiameter, progressEndTone, flowing)
    }

    function paintConnections(ctx) {
        const rows = connectionRows()
        if (!rows.length)
            return

        const slots = []
        for (const row of rows) {
            const end = Math.max(...row.ports.map(port => port.point.x)) + hoseDiameter * .36
            row.headerEnd = Qt.point(end, row.y)
            slots.push([Qt.point(gutter, row.y), row.headerEnd])
            for (const port of row.ports)
                slots.push([Qt.point(port.point.x, row.y), Qt.point(port.point.x, port.point.y - 3 * sizeScale)])
        }
        // The junctions share one recessed channel. Their individual lit faces stop at the seams.
        channel(ctx, slots, branchDiameter)

        for (const row of rows) {
            const headerStart = Qt.point(gutter + mainDiameter * .50, row.y)
            pipe(ctx, [headerStart, row.headerEnd], connectionStartTone, connectionEndTone,
                flowing && row.receiving, 20, connectionAnimation, connectionFinish, branchDiameter)
            for (let index = 0; index < row.ports.length; ++index) {
                const port = row.ports[index]
                const start = Qt.point(port.point.x, row.y + branchDiameter * .50)
                const receiving = flowing && port.receiving
                pipe(ctx, [start, port.point], connectionStartTone, connectionEndTone,
                    receiving, 29 + index * 3, connectionAnimation, connectionFinish, hoseDiameter)
                if (receiving && animateFlow && connectionAnimation !== "none")
                    droplet(ctx, port.point, port.surface, port.width, port.index)
                nozzle(ctx, port.point, receiving)
            }
            // The manifold ends in a sealed, domed cap.
            dome(ctx, row.headerEnd, branchDiameter * .58, connectionEndTone, flowing && row.receiving)
        }
    }

    onPaint: {
        if (paintingPaused || !visible)
            return
        const ctx = getContext("2d")
        if (!ctx)
            return
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        if (mainTrunk) {
            paintTrunk(ctx)
        } else if (progressItem) {
            paintProgress(ctx)
        } else if (workers) {
            paintConnections(ctx)
        }
    }
}
