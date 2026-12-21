import QtQuick
import QtQuick.Window
import "IndicatorLighting.js" as Lighting

Canvas {
    id: root

    property var samples: []
    property bool paintingPaused: false
    property bool flowActive: false
    property bool compactStyle: false
    property string animationStyle: "classic"
    property string lightingStyle: WindowAppearance.graphLighting || "polished"
    property color lineColor: MaterialTheme.graphColors[0]
    property color endpointColor: MaterialTheme.graphColors[1]
    property color gridColor: MaterialTheme.palette.divider
    property bool light: MaterialTheme.palette.light
    property string graphMaterial: WindowAppearance.graphMaterial
    property string graphShape: WindowAppearance.graphShape
    readonly property var lineTone: MaterialTheme.neonTone(lineColor)
    readonly property var endpointTone: MaterialTheme.neonTone(endpointColor)
    readonly property var lighting: Lighting.style(lightingStyle)
    readonly property int optic: lighting.optic || 0
    readonly property color frostStart: MaterialTheme.mix(lineTone.edge, "#f1fbff", .46, 1)
    readonly property color frostEnd: MaterialTheme.mix(endpointTone.edge, "#f1fbff", .46, 1)
    readonly property color smokeStart: MaterialTheme.mix(lineTone.glow, "#070912", .88, 1)
    readonly property color smokeEnd: MaterialTheme.mix(endpointTone.glow, "#070912", .88, 1)
    readonly property bool compact: compactStyle || height < 38
    readonly property bool jellyFlow: animationStyle === "jelly"
    readonly property var mdmColors: MaterialTheme.palette.mdm
    readonly property bool classicTrace: !!mdmColors && graphMaterial === "default"
    readonly property bool columnShape: graphShape === "bars" || graphShape === "beads"
    // The newest sample wears a lit marker; the curve stops short of the edge to show all of it.
    readonly property real headRoom: classicTrace || columnShape ? 0 : compact ? 2.5 : 5.5
    readonly property bool flowEnabled: (!mdmColors || graphMaterial !== "default") && flowActive && visible && available && !paintingPaused
        && !MaterialTheme.reducedMotion && samples.length > 1 && width >= 2 && height >= 3
        && animationStyle !== "none"
        && (!Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized))
    property real flowPhase: 0

    renderTarget: Canvas.Image
    onSamplesChanged: requestPaint()
    onCompactChanged: requestPaint()
    onPaintingPausedChanged: if (!paintingPaused) requestPaint()
    onLineColorChanged: requestPaint()
    onMdmColorsChanged: requestPaint()
    onEndpointColorChanged: requestPaint()
    onGridColorChanged: requestPaint()
    onLightChanged: requestPaint()
    onGraphShapeChanged: requestPaint()
    onGraphMaterialChanged: requestPaint()
    onLightingStyleChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    onAvailableChanged: if (available) requestPaint()
    onAnimationStyleChanged: {
        flowPhase = 0
        requestPaint()
    }
    onFlowEnabledChanged: {
        if (!flowEnabled)
            flowPhase = 0
        requestPaint()
    }
    onFlowPhaseChanged: if (flowEnabled) requestPaint()

    FrameAnimation {
        running: root.flowEnabled
        property real lastPaint: -1
        onRunningChanged: lastPaint = -1
        onTriggered: {
            // Dense dashboard graphs need fewer repaints than the full-size history.
            if (root.compact && lastPaint >= 0 && elapsedTime - lastPaint < .030)
                return
            lastPaint = elapsedTime
            const duration = root.jellyFlow ? 2.9 : root.animationStyle === "water" ? 1.2 : 3.6
            root.flowPhase = (elapsedTime / duration) % 1
        }
    }

    function gradient(ctx, from, to) {
        const band = ctx.createLinearGradient(0, 0, width, 0)
        band.addColorStop(0, from)
        band.addColorStop(1, to)
        return band
    }

    // A vertical band; mirrored bands (the wave) run edge, middle, edge.
    function band(ctx, top, bottom, stops, mirrored) {
        const fill = ctx.createLinearGradient(0, top, 0, Math.max(top + 1, bottom))
        for (const stop of stops) {
            if (mirrored) {
                fill.addColorStop(stop[0] * .5, stop[1])
                fill.addColorStop(1 - stop[0] * .5, stop[1])
            } else {
                fill.addColorStop(stop[0], stop[1])
            }
        }
        return fill
    }

    // The reflection moves across the measured path without moving any sample.
    function flowGradient(ctx, first, last) {
        const rebound = jellyFlow ? Math.sin(flowPhase * Math.PI * 7) * (1 - flowPhase) : 0
        const spread = Math.max(3, width * (jellyFlow ? .28 + rebound * .06 : .16))
        const travel = jellyFlow
            ? flowPhase - Math.sin(flowPhase * Math.PI * 2) * .09 + rebound * .045
            : flowPhase
        const center = (width + spread * 2) * travel - spread
        const fraction = Math.max(0, Math.min(1, center / width))
        const glow = MaterialTheme.mix(first.glow, last.glow, fraction, 1)
        const edge = MaterialTheme.mix(first.edge, last.edge, fraction, 1)
        const shadow = MaterialTheme.mix(first.body, last.body, fraction, 1)
        const band = ctx.createLinearGradient(center - spread, 0, center + spread, 0)
        band.addColorStop(0, MaterialTheme.rgba(glow, 0))
        if (jellyFlow) {
            band.addColorStop(.20, MaterialTheme.rgba(shadow, .27))
            band.addColorStop(.39, MaterialTheme.rgba(glow, .54))
            band.addColorStop(.56 + rebound * .07, MaterialTheme.rgba(edge, .87))
            band.addColorStop(.82, MaterialTheme.rgba(glow, .26))
        } else {
            band.addColorStop(.23, MaterialTheme.rgba(glow, .28))
            band.addColorStop(.43, MaterialTheme.rgba(edge, .84))
            band.addColorStop(.55, MaterialTheme.rgba(shadow, .58))
            band.addColorStop(.68, MaterialTheme.rgba(edge, .68))
            band.addColorStop(.83, MaterialTheme.rgba(glow, .28))
        }
        band.addColorStop(1, MaterialTheme.rgba(glow, 0))
        return band
    }

    // Fritsch-Carlson tangents: the curve is monotone between samples, so it passes through
    // every measured value and never swings above a peak or below zero.
    function tangents(ys, spacing) {
        const count = ys.length
        const slopes = []
        for (let i = 0; i < count - 1; ++i)
            slopes.push((ys[i + 1] - ys[i]) / spacing)
        const m = [slopes[0]]
        for (let i = 1; i < count - 1; ++i)
            m.push(slopes[i - 1] * slopes[i] <= 0 ? 0 : (slopes[i - 1] + slopes[i]) / 2)
        m.push(slopes[count - 2])
        for (let i = 0; i < count - 1; ++i) {
            if (slopes[i] === 0) {
                m[i] = 0
                m[i + 1] = 0
                continue
            }
            const a = m[i] / slopes[i]
            const b = m[i + 1] / slopes[i]
            const length = a * a + b * b
            if (length > 9) {
                const t = 3 / Math.sqrt(length)
                m[i] = t * a * slopes[i]
                m[i + 1] = t * b * slopes[i]
            }
        }
        return m
    }

    // Draws through (index * spacing, ys[index]); `reverse` walks back from the newest sample.
    function curve(ctx, ys, spacing, reverse = false, start = true) {
        const count = ys.length
        const straight = count < 3 || graphMaterial === "crystal" || classicTrace
        const m = straight ? null : tangents(ys, spacing)
        const third = spacing / 3
        const first = reverse ? count - 1 : 0
        if (start)
            ctx.moveTo(first * spacing, ys[first])
        else
            ctx.lineTo(first * spacing, ys[first])
        for (let step = 1; step < count; ++step) {
            const i = reverse ? count - 1 - step : step
            const j = reverse ? i + 1 : i - 1
            const x = i * spacing
            if (straight)
                ctx.lineTo(x, ys[i])
            else
                ctx.bezierCurveTo(j * spacing + (x - j * spacing) / 3, ys[j] + m[j] * (reverse ? -third : third),
                    x - (x - j * spacing) / 3, ys[i] - m[i] * (reverse ? -third : third), x, ys[i])
        }
    }

    function heights(peak, floor, range) {
        return samples.map(value => floor - value / peak * range)
    }

    function trace(ctx, peak, floor, range) {
        ctx.beginPath()
        curve(ctx, heights(peak, floor, range), (width - 1 - headRoom) / (samples.length - 1))
    }

    function spectrum(tone, shift, alpha) {
        const hue = (Math.max(0, tone.hsvHue) + shift + 1) % 1
        return MaterialTheme.mix(tone, Qt.hsva(hue, .73, 1), .42, alpha)
    }

    function opticalShade(ctx, top, bottom, strength, x = 0, span = width) {
        const diagonal = optic >= 5 && optic <= 7
        const drift = optic === 5 || optic === 7 ? Math.sin(flowPhase * Math.PI * 2) * span * .10 : 0
        const shade = diagonal ? ctx.createLinearGradient(x + drift - span * .18, bottom, x + drift + span, top)
            : optic === 9 ? ctx.createLinearGradient(x, bottom, x + span, top)
            : ctx.createLinearGradient(0, top, 0, bottom)
        const color = MaterialTheme.rgba
        const first = lineTone
        const last = endpointTone
        switch (optic) {
        case 1:
            shade.addColorStop(0, color(frostStart, .92 * strength))
            shade.addColorStop(.35, color(frostStart, .68 * strength))
            shade.addColorStop(.79, color(frostEnd, .46 * strength))
            shade.addColorStop(1, color(last.glow, .28 * strength))
            break
        case 2:
            shade.addColorStop(0, color(first.body, .73 * strength))
            shade.addColorStop(.20, color(frostStart, .90 * strength))
            shade.addColorStop(.26, color(first.edge, .96 * strength))
            shade.addColorStop(.31, color(first.core, .92 * strength))
            shade.addColorStop(.70, color(last.body, .84 * strength))
            shade.addColorStop(.78, color(last.edge, .82 * strength))
            shade.addColorStop(.84, color(last.core, .65 * strength))
            shade.addColorStop(1, color(last.body, .30 * strength))
            break
        case 3:
            shade.addColorStop(0, color(first.core, .96 * strength))
            shade.addColorStop(.42, color(first.core, .88 * strength))
            shade.addColorStop(.62, color(last.body, .64 * strength))
            shade.addColorStop(.83, color(last.glow, .66 * strength))
            shade.addColorStop(.96, color(frostEnd, .98 * strength))
            shade.addColorStop(1, color(last.glow, .88 * strength))
            break
        case 4:
            shade.addColorStop(0, color(smokeStart, .73 * strength))
            shade.addColorStop(.31, color(smokeStart, .99 * strength))
            shade.addColorStop(.82, color(smokeEnd, .97 * strength))
            shade.addColorStop(1, color(last.body, .55 * strength))
            break
        case 5:
            shade.addColorStop(0, color(first.glow, .11 * strength))
            shade.addColorStop(.28, color(first.edge, .40 * strength))
            shade.addColorStop(.53, color(frostStart, .92 * strength))
            shade.addColorStop(.80, color(frostEnd, .39 * strength))
            shade.addColorStop(1, color(last.glow, .17 * strength))
            break
        case 6:
            shade.addColorStop(0, color(first.glow, .56 * strength))
            shade.addColorStop(.25, color(frostStart, .94 * strength))
            shade.addColorStop(.26, color(first.core, .91 * strength))
            shade.addColorStop(.55, color(last.body, .90 * strength))
            shade.addColorStop(.56, color(last.edge, .92 * strength))
            shade.addColorStop(.83, color(last.glow, .46 * strength))
            shade.addColorStop(.84, color(last.core, .85 * strength))
            shade.addColorStop(1, color(last.body, .54 * strength))
            break
        case 7:
            shade.addColorStop(0, color(first.body, .67 * strength))
            shade.addColorStop(.30, color(first.edge, .06))
            shade.addColorStop(.48, color(first.edge, .91 * strength))
            shade.addColorStop(.70, color(last.edge, .06))
            shade.addColorStop(1, color(last.body, .67 * strength))
            break
        case 8:
            shade.addColorStop(0, color(first.core, .67 * strength))
            shade.addColorStop(.44, color(smokeStart, .92 * strength))
            shade.addColorStop(1, color(smokeEnd, .86 * strength))
            break
        case 9:
            for (let band = 0; band < 4; ++band) {
                const position = band * .25
                const step = MaterialTheme.mix(first.glow, last.glow, band / 3, strength)
                shade.addColorStop(position, color(step, .16 * strength))
                shade.addColorStop(position + .115, color(step, .79 * strength))
                shade.addColorStop(position + .151, color(step, .94 * strength))
                shade.addColorStop(position + .172, color(last.core, .78 * strength))
            }
            shade.addColorStop(1, color(last.body, .63 * strength))
            break
        case 10:
            shade.addColorStop(0, spectrum(first.edge, -.09, .61 * strength))
            shade.addColorStop(.17, color(first.glow, .23 * strength))
            shade.addColorStop(.73, color(last.glow, .28 * strength))
            shade.addColorStop(1, spectrum(last.edge, .14, .79 * strength))
            break
        case 11:
            shade.addColorStop(0, color(first.core, .92 * strength))
            shade.addColorStop(.43, color(first.edge, .84 * strength))
            shade.addColorStop(.60, color(last.glow, .92 * strength))
            shade.addColorStop(1, color(last.core, .92 * strength))
            break
        case 12:
            shade.addColorStop(0, color(first.glow, .79 * strength))
            shade.addColorStop(.09, color(first.core, .76 * strength))
            shade.addColorStop(.88, color(last.core, .77 * strength))
            shade.addColorStop(.97, color(last.edge, .98 * strength))
            shade.addColorStop(1, color(last.glow, .73 * strength))
            break
        }
        return shade
    }

    function crossingBeam(ctx, x, top, span, bottom, strength) {
        const brush = ctx.createLinearGradient(x + span * .13, top, x + span * .91, bottom)
        const tint = frostEnd
        brush.addColorStop(0, MaterialTheme.rgba(tint, 0))
        brush.addColorStop(.44, MaterialTheme.rgba(tint, 0))
        brush.addColorStop(.66, MaterialTheme.rgba(tint, strength))
        brush.addColorStop(.81, MaterialTheme.rgba(tint, 0))
        brush.addColorStop(1, MaterialTheme.rgba(tint, 0))
        return brush
    }

    function traceHighlight(ctx, edge) {
        if (optic !== 6 && optic !== 7 && optic !== 9 && optic !== 10)
            return optic === 1 || optic === 5 ? gradient(ctx, frostStart, frostEnd) : edge

        const stroke = ctx.createLinearGradient(0, 0, width, 0)
        const first = lineTone.edge
        const last = endpointTone.edge
        const color = MaterialTheme.rgba
        switch (optic) {
        case 6:
            stroke.addColorStop(0, first)
            stroke.addColorStop(.21, frostStart)
            stroke.addColorStop(.23, color(first, .45))
            stroke.addColorStop(.39, color(first, .56))
            stroke.addColorStop(.41, frostStart)
            stroke.addColorStop(.62, last)
            stroke.addColorStop(.64, color(last, .46))
            stroke.addColorStop(.85, frostEnd)
            stroke.addColorStop(1, last)
            break
        case 7:
            stroke.addColorStop(0, color(first, .55))
            stroke.addColorStop(.30, frostStart)
            stroke.addColorStop(.52, color(last, .53))
            stroke.addColorStop(.76, frostEnd)
            stroke.addColorStop(1, color(last, .64))
            break
        case 9:
            for (let index = 0; index < 5; ++index) {
                const value = index / 5
                const tint = MaterialTheme.mix(first, last, index / 4, 1)
                stroke.addColorStop(value, color(tint, .54))
                stroke.addColorStop(value + .11, tint)
                stroke.addColorStop(value + .16, color(tint, .76))
            }
            stroke.addColorStop(1, last)
            break
        case 10:
            stroke.addColorStop(0, first)
            stroke.addColorStop(.24, spectrum(first, -.11, 1))
            stroke.addColorStop(.46, spectrum(first, .07, 1))
            stroke.addColorStop(.75, spectrum(last, .13, 1))
            stroke.addColorStop(1, last)
            break
        }
        return stroke
    }

    function pinpointReflection(ctx, x, y, color, size) {
        const light = ctx.createRadialGradient(x, y, 0, x, y, size)
        light.addColorStop(0, color)
        light.addColorStop(.35, MaterialTheme.rgba(color, .74))
        light.addColorStop(1, MaterialTheme.rgba(color, 0))
        ctx.fillStyle = light
        ctx.globalAlpha = 1
        ctx.fillRect(x - size, y - size, 2 * size, 2 * size)
    }

    // A bar with a fully rounded top, so columns read as soft capsules.
    function roundedBar(ctx, x, top, barWidth, barHeight) {
        const radius = Math.min(barWidth / 2, barHeight)
        ctx.beginPath()
        ctx.moveTo(x, top + barHeight)
        ctx.lineTo(x, top + radius)
        ctx.quadraticCurveTo(x, top, x + radius, top)
        ctx.lineTo(x + barWidth - radius, top)
        ctx.quadraticCurveTo(x + barWidth, top, x + barWidth, top + radius)
        ctx.lineTo(x + barWidth, top + barHeight)
        ctx.closePath()
    }

    function drawBars(ctx, peak, floor, range, glow, core, edge, flow) {
        const stride = width / samples.length
        const gap = Math.min(3, stride * .27)
        const barWidth = Math.max(1, stride - gap)
        const haloSize = Math.min(2.6, stride * .24) * lighting.haloWidth
        const color = MaterialTheme.rgba
        const tintedShade = gradient(ctx, lineTone.body, endpointTone.body)
        const shimmer = lighting.caustic ? flowGradient(ctx, lineTone, endpointTone) : null
        const sharedShade = optic && barWidth < 3.5 ? opticalShade(ctx, 0, floor, .84) : null
        for (let i = 0; i < samples.length; ++i) {
            const barHeight = Math.max(0, samples[i] / peak * range)
            if (barHeight < 1)
                continue

            const top = floor - barHeight
            const x = i * stride + gap * .5
            roundedBar(ctx, x - haloSize, top - haloSize, barWidth + haloSize * 2, barHeight + haloSize)
            ctx.fillStyle = glow
            ctx.globalAlpha = (light ? .16 : .27) * lighting.halo
            ctx.fill()
            ctx.save()
            roundedBar(ctx, x, top, barWidth, barHeight)
            ctx.clip()
            ctx.fillStyle = core
            ctx.globalAlpha = .95
            ctx.fillRect(x, top, barWidth, barHeight)
            if (optic) {
                ctx.fillStyle = sharedShade || opticalShade(ctx, top, floor, .86, x, barWidth)
                ctx.globalAlpha = 1
                ctx.fillRect(x, top, barWidth, barHeight)
                if (optic === 7) {
                    ctx.fillStyle = crossingBeam(ctx, x, top, barWidth, floor, .49)
                    ctx.fillRect(x, top, barWidth, barHeight)
                }
            } else if (barHeight >= 6 && barWidth >= 3.5) {
                const shade = ctx.createLinearGradient(0, top, 0, floor)
                shade.addColorStop(0, color(lineTone.edge, .20 * lighting.reflection))
                shade.addColorStop(.26, color(lineTone.body, 0))
                shade.addColorStop(.83, color(endpointTone.body, .92 * lighting.depth))
                shade.addColorStop(1, color(endpointTone.core, .37 * lighting.depth))
                ctx.fillStyle = shade
                ctx.globalAlpha = 1
                ctx.fillRect(x, top, barWidth, barHeight)
                ctx.fillStyle = tintedShade
                ctx.globalAlpha = .58 * lighting.depth
                ctx.fillRect(x + barWidth * .81, top, barWidth * .19, barHeight)
            } else if (barHeight >= 4) {
                ctx.fillStyle = tintedShade
                ctx.globalAlpha = .77 * lighting.depth
                ctx.fillRect(x, floor - barHeight * .24, barWidth, barHeight * .24)
            }
            // A cylinder's lit left flank and shaded right flank give each capsule its volume.
            if (barWidth >= 4) {
                const flank = ctx.createLinearGradient(x, 0, x + barWidth, 0)
                flank.addColorStop(0, color("#ffffff", .05))
                flank.addColorStop(.28, color("#ffffff", .30 * lighting.reflection))
                flank.addColorStop(.42, color("#ffffff", .04))
                flank.addColorStop(.80, color("#000000", 0))
                flank.addColorStop(1, color("#000000", .30))
                ctx.fillStyle = flank
                ctx.globalAlpha = 1
                ctx.fillRect(x, top, barWidth, barHeight)
            }
            ctx.fillStyle = glow
            const upperLight = optic === 3 ? .43 : optic === 4 || optic === 8 || optic === 11 ? .61 : 1
            ctx.globalAlpha = (.57 + .11 * lighting.halo) * upperLight
            ctx.fillRect(x, top, barWidth, Math.min(barHeight, compact ? 2.15 : 3.4))
            ctx.fillStyle = edge
            ctx.globalAlpha = (.64 + .34 * lighting.reflection) * upperLight
            ctx.fillRect(x, top, barWidth, Math.min(barHeight, compact ? 1 : 1.35))
            if (optic === 8 && i % 3 === 1 && barWidth >= 3 && barHeight >= 4) {
                const radius = Math.max(1, Math.min(2.3, barWidth * .29, barHeight * .27))
                pinpointReflection(ctx, x + barWidth * .42, top + radius + .4, frostStart, radius)
            }
            if (shimmer && barHeight >= 6) {
                ctx.fillStyle = edge
                ctx.globalAlpha = .43 * lighting.caustic
                const refraction = (Math.cos(i * .67 - flowPhase * Math.PI * 2) + 1) * .19
                ctx.fillRect(x, top + barHeight * (.24 + refraction), barWidth, compact ? .75 : 1.1)
                ctx.fillStyle = shimmer
                ctx.globalAlpha = .36 * lighting.caustic
                ctx.fillRect(x, top, barWidth, barHeight)
            }
            if (flow) {
                ctx.fillStyle = flow
                ctx.globalAlpha = (light ? .66 : .84) * (optic === 3 || optic === 4 ? .62 : 1)
                ctx.fillRect(x, top, barWidth, barHeight)
            }
            if (graphMaterial !== "default") {
                ctx.globalAlpha = graphMaterial === "carbon" ? .88 : graphMaterial === "aurora-mesh" ? .24 : graphMaterial === "satin" ? .28
                    : graphMaterial === "frosted" ? .38 : graphMaterial === "neon" ? .20 : graphMaterial === "candy" ? .30 : .55
                const skin = ctx.createLinearGradient(x, top, x + barWidth, floor)
                const pale = graphMaterial === "pearl" || graphMaterial === "frosted"
                skin.addColorStop(0, MaterialTheme.mix(lineColor, "#ffffff", pale ? .75 : .35, 1))
                skin.addColorStop(.3, graphMaterial === "mercury" ? "#f4f7ff" : graphMaterial === "pearl" ? MaterialTheme.mix(endpointColor,"#ffdbf4",.65,1) : MaterialTheme.rgba(endpointColor,.25))
                skin.addColorStop(.55, graphMaterial === "mercury" || graphMaterial === "carbon" ? "#171f30" : MaterialTheme.rgba(lineColor,.7))
                skin.addColorStop(1, endpointColor)
                ctx.fillStyle = skin; ctx.fillRect(x,top,barWidth,barHeight)
                ctx.globalAlpha = .3 * lighting.reflection
                ctx.strokeStyle = edge; ctx.lineWidth = .7
                if (["aurora-mesh", "carbon", "crystal"].includes(graphMaterial)) {
                    const spacing = graphMaterial === "carbon" ? 4 : 9
                    for (let y=top; y<floor; y+=spacing) {
                        ctx.beginPath(); ctx.moveTo(x,y); ctx.lineTo(x+barWidth,y+spacing); ctx.stroke()
                        if (graphMaterial === "aurora-mesh") { ctx.beginPath();ctx.moveTo(x,y+spacing);ctx.lineTo(x+barWidth,y);ctx.stroke() }
                    }
                } else if (graphMaterial === "candy") {
                    ctx.fillStyle = "#ffffff"
                    for (let y = top - barWidth; y < floor; y += barWidth * 1.4) {
                        ctx.beginPath(); ctx.moveTo(x, y + barWidth); ctx.lineTo(x + barWidth, y)
                        ctx.lineTo(x + barWidth, y + barWidth * .6); ctx.lineTo(x, y + barWidth * 1.6); ctx.closePath(); ctx.fill()
                    }
                } else {
                    ctx.fillStyle = "#ffffff"
                    ctx.fillRect(x+barWidth*.18,top,Math.max(.6,barWidth*(graphMaterial === "frosted" || graphMaterial === "satin" ? .45 : .12)),barHeight)
                }
            }
            ctx.restore()
        }
    }

    // Rising bubbles inside a gel: they start where they are and drift up while data flows.
    function bubbles(ctx, top, bottom, rising) {
        const count = compact ? 0 : Math.max(5, Math.min(22, Math.round(width / 26)))
        for (let k = 0; k < count; ++k) {
            const seed = (k * .618034) % 1
            const offset = (k * .290131 + .13) % 1
            const radius = 1.1 + ((k * .7130) % 1) * (height > 90 ? 3.1 : 2.1)
            const turns = 1 + k % 2
            const t = rising ? (offset + flowPhase * turns) % 1 : offset
            const x = seed * width + Math.sin((t + seed) * Math.PI * 2) * 2.2
            const y = bottom - t * (bottom - top) - radius
            const alpha = Math.sin(Math.PI * Math.min(1, Math.max(0, t)))
            ctx.beginPath()
            ctx.arc(x, y, radius, 0, Math.PI * 2)
            ctx.globalAlpha = .55 * alpha
            ctx.fillStyle = MaterialTheme.rgba("#ffffff", .16)
            ctx.fill()
            ctx.lineWidth = .8
            ctx.strokeStyle = MaterialTheme.rgba("#ffffff", .70)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(x - radius * .35, y - radius * .35, Math.max(.45, radius * .32), 0, Math.PI * 2)
            ctx.globalAlpha = .85 * alpha
            ctx.fillStyle = "#ffffff"
            ctx.fill()
        }
        ctx.globalAlpha = 1
    }

    // Sine currents under the surface; they travel with the data and rest when it stops.
    function currents(ctx, top, bottom, strength) {
        const depth = bottom - top
        if (depth < 10 || width < 20)
            return
        const drift = flowEnabled ? flowPhase * Math.PI * 2 : 0
        ctx.lineCap = "round"
        for (let line = 0; line < (compact ? 1 : 3); ++line) {
            const y = top + depth * (.38 + line * .2)
            const amplitude = Math.min(4.5, depth * .05) * (1 + line * .25)
            const wavelength = Math.max(28, width / (3.4 + line))
            ctx.beginPath()
            for (let x = 0; x <= width; x += 4) {
                const wave = y + Math.sin(x / wavelength * Math.PI * 2 - drift * (1 + line * .5) + line) * amplitude
                if (x === 0)
                    ctx.moveTo(x, wave)
                else
                    ctx.lineTo(x, wave)
            }
            ctx.globalAlpha = strength * (.7 - line * .18)
            ctx.strokeStyle = gradient(ctx, MaterialTheme.rgba(lineTone.edge, .9), MaterialTheme.rgba(endpointTone.edge, .9))
            ctx.lineWidth = compact ? .7 : 1.1
            ctx.stroke()
        }
        ctx.globalAlpha = 1
    }

    // The body of a material, inside the measured region.
    function skinBody(ctx, top, bottom, mirrored) {
        const mix = MaterialTheme.mix
        const color = MaterialTheme.rgba
        switch (graphMaterial) {
        case "jelly":
            return band(ctx, top, bottom, [[0, mix(lineColor, "#ffffff", .30, .80)], [.32, color(lineColor, .60)],
                [.78, color(endpointColor, .66)], [1, mix(endpointColor, "#05060c", .30, .86)]], mirrored)
        case "frosted":
            return band(ctx, top, bottom, [[0, mix(lineColor, "#ffffff", .74, .58)], [.55, mix(endpointColor, "#ffffff", .62, .30)],
                [1, mix(endpointColor, "#ffffff", .55, .14)]], mirrored)
        case "crystal":
            return gradient(ctx, color(lineColor, .50), color(endpointColor, .50))
        case "satin":
            return band(ctx, top, bottom, [[0, color(lineColor, .34)], [1, color(endpointColor, .05)]], mirrored)
        case "pearl": {
            const sheen = ctx.createLinearGradient(0, 0, width, 0)
            sheen.addColorStop(0, mix(lineColor, "#ffe3f6", .62, .78))
            sheen.addColorStop(.36, mix(endpointColor, "#e2fbff", .62, .74))
            sheen.addColorStop(.68, mix(lineColor, "#efe5ff", .58, .78))
            sheen.addColorStop(1, mix(endpointColor, "#fff1df", .56, .80))
            return sheen
        }
        case "aurora-mesh":
            return band(ctx, top, bottom, [[0, color(lineColor, .36)], [1, color(endpointColor, .05)]], mirrored)
        case "carbon":
            return mix(lineColor, "#0d1118", .86, 1)
        case "mercury": {
            const metal = ctx.createLinearGradient(0, top, 0, bottom)
            metal.addColorStop(0, mix(lineColor, "#ffffff", .82, 1))
            metal.addColorStop(.22, "#f2efff")
            metal.addColorStop(.40, mix(endpointColor, "#20242c", .65, 1))
            metal.addColorStop(.65, "#b6bed1")
            metal.addColorStop(1, mix(lineColor, "#0b0d17", .60, 1))
            return metal
        }
        case "neon":
            return band(ctx, top, bottom, [[0, color(lineColor, .34)], [.45, color(lineColor, .10)], [1, color(endpointColor, 0)]], mirrored)
        case "northern-lights":
            return band(ctx, top, bottom, [[0, spectrum(lineTone.glow, -.06, .55)], [.5, spectrum(endpointTone.glow, .08, .22)],
                [1, color(endpointColor, 0)]], mirrored)
        case "liquid":
            return band(ctx, top, bottom, [[0, mix(lineColor, "#ffffff", .22, .62)], [.18, color(lineColor, .58)],
                [1, mix(endpointColor, "#030712", .38, .90)]], mirrored)
        case "candy":
            return gradient(ctx, mix(lineColor, "#ffffff", .08, .92), mix(endpointColor, "#ffffff", .08, .92))
        default:
            return band(ctx, top, bottom, [[0, color(lineColor, .52)], [.6, color(endpointColor, .18)], [1, color(endpointColor, .03)]], mirrored)
        }
    }

    // Texture and light inside the region; the caller has clipped to it.
    function skinInterior(ctx, edges, peak, top, bottom, mirrored, flow) {
        const color = MaterialTheme.rgba
        const mix = MaterialTheme.mix
        const depth = bottom - top
        ctx.globalAlpha = 1
        switch (graphMaterial) {
        case "jelly":
        case "liquid": {
            ctx.fillStyle = gradient(ctx, color(lineColor, .22), color(endpointColor, .22))
            ctx.fillRect(0, top, width, depth)
            // The gel's lip: a bright inner rim just under the surface, then a soft inner glow.
            for (const edge of edges) {
                for (const lip of [[compact ? 1.6 : 3.2, compact ? 1.6 : 3.4, .34], [compact ? 4 : 9, compact ? 5 : 11, .07]]) {
                    ctx.save()
                    ctx.translate(0, edge.inward * lip[0])
                    edge.draw()
                    ctx.lineWidth = lip[1]
                    ctx.strokeStyle = color("#ffffff", lip[2])
                    ctx.stroke()
                    ctx.restore()
                }
            }
            if (graphMaterial === "jelly") {
                ctx.fillStyle = band(ctx, top, bottom, [[0, color("#ffffff", .26)], [.42, color("#ffffff", 0)], [1, color("#000000", .20)]], mirrored)
                ctx.fillRect(0, top, width, depth)
                bubbles(ctx, top, bottom, flowEnabled)
            } else {
                currents(ctx, top, bottom, .55)
                ctx.fillStyle = band(ctx, top, bottom, [[0, color("#ffffff", .10)], [.3, color("#ffffff", 0)], [1, color("#000000", .25)]], mirrored)
                ctx.fillRect(0, top, width, depth)
            }
            break
        }
        case "frosted": {
            ctx.strokeStyle = color("#ffffff", .07)
            ctx.lineWidth = 1
            for (let x = -depth; x < width; x += 4) {
                ctx.beginPath()
                ctx.moveTo(x, bottom)
                ctx.lineTo(x + depth, top)
                ctx.stroke()
            }
            const sheen = ctx.createLinearGradient(0, top, width, bottom)
            sheen.addColorStop(0, color("#ffffff", .30))
            sheen.addColorStop(.4, color("#ffffff", .04))
            sheen.addColorStop(.6, color("#ffffff", .14))
            sheen.addColorStop(1, color("#ffffff", 0))
            ctx.fillStyle = sheen
            ctx.fillRect(0, top, width, depth)
            break
        }
        case "crystal": {
            const step = (width - 1 - headRoom) / (samples.length - 1)
            for (let i = 1; i < samples.length; i++) {
                const x = (i - 1) * step
                const from = bottom - samples[i - 1] / peak * depth
                const to = bottom - samples[i] / peak * depth
                ctx.beginPath()
                ctx.moveTo(x, from)
                ctx.lineTo(x + step, to)
                ctx.lineTo(x + step * .42, bottom)
                ctx.closePath()
                const facet = ctx.createLinearGradient(x, Math.min(from, to), x + step, bottom)
                facet.addColorStop(0, color("#ffffff", i % 2 ? .42 : .10))
                facet.addColorStop(1, color(i % 2 ? endpointColor : lineColor, i % 2 ? .05 : .30))
                ctx.fillStyle = facet
                ctx.fill()
                ctx.strokeStyle = color("#ffffff", .22)
                ctx.lineWidth = .6
                ctx.stroke()
            }
            break
        }
        case "satin":
        case "pearl": {
            for (const edge of edges) {
                ctx.save()
                ctx.translate(0, edge.inward * (compact ? 3 : 7))
                edge.draw()
                ctx.lineWidth = compact ? 5 : 12
                ctx.strokeStyle = color("#ffffff", graphMaterial === "pearl" ? .22 : .10)
                ctx.stroke()
                ctx.restore()
            }
            if (graphMaterial === "pearl" && !compact) {
                const step = (width - 1 - headRoom) / (samples.length - 1)
                for (let i = 2; i < samples.length - 1; i += Math.max(3, Math.round(samples.length / 6))) {
                    const x = i * step
                    const y = bottom - samples[i] / peak * depth * .5 - depth * .15
                    const radius = Math.max(6, depth * .22)
                    const glint = ctx.createRadialGradient(x - radius * .3, y - radius * .3, 0, x, y, radius)
                    glint.addColorStop(0, color("#ffffff", .55))
                    glint.addColorStop(.5, mix(lineColor, "#ffe7fb", .7, .18))
                    glint.addColorStop(1, color("#ffffff", 0))
                    ctx.fillStyle = glint
                    ctx.fillRect(x - radius, y - radius, radius * 2, radius * 2)
                }
            }
            break
        }
        case "aurora-mesh": {
            ctx.strokeStyle = gradient(ctx, lineColor, endpointColor)
            ctx.lineWidth = .7
            ctx.globalAlpha = .45
            const step = compact ? 10 : 16
            for (let x = -depth; x < width + depth; x += step) {
                ctx.beginPath()
                ctx.moveTo(x, top)
                ctx.lineTo(x + depth, bottom)
                ctx.moveTo(x, bottom)
                ctx.lineTo(x + depth, top)
                ctx.stroke()
            }
            ctx.globalAlpha = 1
            break
        }
        case "carbon": {
            ctx.strokeStyle = color(lineColor, .35)
            ctx.lineWidth = .6
            for (let line = 1; line <= 8; line++) {
                for (const edge of edges) {
                    ctx.save()
                    ctx.translate(0, edge.inward * line * (compact ? 3 : 5))
                    edge.draw()
                    ctx.stroke()
                    ctx.restore()
                }
            }
            break
        }
        case "mercury": {
            for (const edge of edges) {
                ctx.save()
                ctx.translate(0, edge.inward * (compact ? 2 : 5))
                edge.draw()
                ctx.lineWidth = compact ? 1 : 2
                ctx.strokeStyle = color("#ffffff", .55)
                ctx.stroke()
                ctx.restore()
            }
            break
        }
        case "neon": {
            ctx.fillStyle = color("#000000", .18)
            for (let y = top; y < bottom; y += 3)
                ctx.fillRect(0, y, width, 1)
            break
        }
        case "northern-lights": {
            // Curtains of light hang from the curve; their brightness ripples sideways.
            const curtain = band(ctx, top, bottom, [[0, color("#ffffff", .55)], [.55, color("#ffffff", .08)], [1, color("#ffffff", 0)]], mirrored)
            ctx.fillStyle = curtain
            const drift = flowEnabled ? flowPhase * Math.PI * 2 : 0
            for (let x = 0; x < width; x += 3) {
                ctx.globalAlpha = .12 + .22 * Math.pow(Math.sin(x * .045 + drift) * .5 + .5, 3)
                    + .10 * Math.pow(Math.sin(x * .11 - drift * 1.7) * .5 + .5, 4)
                ctx.fillRect(x, top, 2, depth)
            }
            ctx.globalAlpha = 1
            ctx.fillStyle = gradient(ctx, spectrum(lineTone.edge, -.12, .26), spectrum(endpointTone.edge, .14, .26))
            ctx.fillRect(0, top, width, depth)
            break
        }
        case "candy": {
            const stripe = compact ? 5 : 11
            const shift = flowEnabled ? flowPhase * stripe * 2 : 0
            ctx.fillStyle = color("#ffffff", .17)
            for (let x = -depth - stripe * 2 + shift; x < width + stripe; x += stripe * 2) {
                ctx.beginPath()
                ctx.moveTo(x, bottom)
                ctx.lineTo(x + stripe, bottom)
                ctx.lineTo(x + stripe + depth, top)
                ctx.lineTo(x + depth, top)
                ctx.closePath()
                ctx.fill()
            }
            ctx.fillStyle = band(ctx, top, bottom, [[0, color("#ffffff", .42)], [.40, color("#ffffff", .10)], [.41, color("#ffffff", 0)],
                [1, color("#000000", .22)]], mirrored)
            ctx.fillRect(0, top, width, depth)
            break
        }
        default:
            if (animationStyle === "water" && flowEnabled)
                currents(ctx, top, bottom, .45)
            break
        }
        // The chosen lighting finish touches every material.
        if (optic) {
            ctx.globalAlpha = graphMaterial === "default" ? .45 : .25
            ctx.fillStyle = opticalShade(ctx, top, bottom, .7)
            ctx.fillRect(0, top, width, depth)
        }
        if (flow) {
            ctx.globalAlpha = .35
            ctx.fillStyle = flow
            ctx.fillRect(0, top, width, depth)
        }
        ctx.globalAlpha = 1
    }

    // The lit outline. Every stroke here follows the measured edge exactly.
    function skinEdge(ctx, edge) {
        const color = MaterialTheme.rgba
        const mix = MaterialTheme.mix
        const scale = compact ? .62 : 1
        const strokeEdge = (lineWidth, style, alpha = 1, lift = 0) => {
            ctx.save()
            if (lift)
                ctx.translate(0, lift)
            edge.draw()
            ctx.lineWidth = lineWidth * scale
            ctx.strokeStyle = style
            ctx.globalAlpha = alpha
            ctx.stroke()
            ctx.restore()
        }
        ctx.lineJoin = graphMaterial === "crystal" ? "bevel" : "round"
        ctx.lineCap = "round"
        // A soft contact shadow lifts the line off the fill.
        strokeEdge(5, color("#000000", light ? .18 : .34), 1, compact ? 1.2 : 2.4)
        const edgeGradient = gradient(ctx, lineTone.edge, endpointTone.edge)
        switch (graphMaterial) {
        case "neon":
            strokeEdge(18, gradient(ctx, color(lineTone.glow, .07), color(endpointTone.glow, .07)))
            strokeEdge(10, gradient(ctx, color(lineTone.glow, .14), color(endpointTone.glow, .14)))
            strokeEdge(5.5, gradient(ctx, color(lineTone.glow, .55), color(endpointTone.glow, .55)))
            strokeEdge(2.6, gradient(ctx, mix(lineTone.glow, "#ffffff", .55, 1), mix(endpointTone.glow, "#ffffff", .55, 1)))
            strokeEdge(1, color("#ffffff", .92))
            break
        case "satin":
            strokeEdge(10, gradient(ctx, mix(lineColor, "#05060c", .45, 1), mix(endpointColor, "#05060c", .45, 1)))
            strokeEdge(7, gradient(ctx, lineColor, endpointColor), 1, -.8)
            strokeEdge(2.6, gradient(ctx, mix(lineColor, "#ffffff", .7, 1), mix(endpointColor, "#ffffff", .7, 1)), .75, -2.2)
            strokeEdge(.9, color("#ffffff", .9), .8, -2.6)
            break
        case "mercury":
            strokeEdge(4.5, "#262b38")
            strokeEdge(2.8, gradient(ctx, "#f6f8ff", "#9aa4ba"))
            strokeEdge(1, color("#ffffff", .95), 1, -.6)
            break
        case "frosted":
            strokeEdge(9, color("#ffffff", .16))
            strokeEdge(2.4, gradient(ctx, frostStart, frostEnd))
            strokeEdge(1, color("#ffffff", .95))
            break
        case "northern-lights":
            strokeEdge(11, gradient(ctx, spectrum(lineTone.glow, -.08, .20), spectrum(endpointTone.glow, .10, .20)))
            strokeEdge(2.8, gradient(ctx, spectrum(lineTone.edge, -.08, 1), spectrum(endpointTone.edge, .12, 1)))
            strokeEdge(1, color("#ffffff", .75))
            break
        case "carbon":
            strokeEdge(2.2, color(lineColor, .95))
            strokeEdge(.8, color("#ffffff", .55))
            break
        case "crystal":
            strokeEdge(6, color(lineTone.glow, .30))
            strokeEdge(2.4, edgeGradient)
            strokeEdge(.9, color("#ffffff", .85))
            break
        case "candy":
            strokeEdge(5, gradient(ctx, mix(lineColor, "#ffffff", .45, 1), mix(endpointColor, "#ffffff", .45, 1)))
            strokeEdge(1.3, color("#ffffff", .95), 1, -.8)
            break
        default:
            strokeEdge(7.5, color(lineColor, .36))
            strokeEdge(3.2, edgeGradient)
            strokeEdge(.9, color("#ffffff", graphMaterial === "pearl" ? .95 : .78), 1, -.7)
            break
        }
        if (flowEnabled)
            strokeEdge(1.6, flowGradient(ctx, lineTone, endpointTone), .7)
    }

    // The live marker: a glowing orb on the newest sample, with a ring that pulses while data flows.
    function head(ctx, x, y, tone) {
        const size = compact ? 2.2 : 3.5
        const color = MaterialTheme.rgba
        const halo = ctx.createRadialGradient(x, y, 0, x, y, size * 4.4)
        halo.addColorStop(0, color(tone.glow, .55))
        halo.addColorStop(.4, color(tone.glow, .16))
        halo.addColorStop(1, color(tone.glow, 0))
        ctx.globalAlpha = 1
        ctx.fillStyle = halo
        ctx.fillRect(x - size * 4.4, y - size * 4.4, size * 8.8, size * 8.8)
        if (flowEnabled && !compact) {
            const radius = size * (1.6 + flowPhase * 3.2)
            const ring = ctx.createRadialGradient(x, y, radius * .72, x, y, radius)
            ring.addColorStop(0, color(tone.edge, 0))
            ring.addColorStop(.7, color(tone.edge, .55 * (1 - flowPhase)))
            ring.addColorStop(1, color(tone.edge, 0))
            ctx.fillStyle = ring
            ctx.fillRect(x - radius, y - radius, radius * 2, radius * 2)
        }
        ctx.beginPath()
        ctx.arc(x, y, size, 0, Math.PI * 2)
        const orb = ctx.createRadialGradient(x - size * .35, y - size * .35, 0, x, y, size)
        orb.addColorStop(0, "#ffffff")
        orb.addColorStop(.45, MaterialTheme.mix(tone.edge, "#ffffff", .35, 1))
        orb.addColorStop(1, tone.glow)
        ctx.fillStyle = orb
        ctx.fill()
    }

    // Area and line graphs of every material share one painter; only the skin differs.
    function paintJelly(ctx, peak, floor, range, flow) {
        const spacing = (width - 1 - headRoom) / (samples.length - 1)
        const last = (samples.length - 1) * spacing
        const top = floor - range
        const edge = {inward: 1, draw: () => trace(ctx, peak, floor, range)}
        ctx.save()
        trace(ctx, peak, floor, range)
        ctx.lineTo(last, floor)
        ctx.lineTo(0, floor)
        ctx.closePath()
        if (graphShape === "line") {
            // A faint wash keeps a line graph readable without hiding the grid.
            ctx.fillStyle = band(ctx, top, floor, [[0, MaterialTheme.rgba(lineColor, .16)], [1, MaterialTheme.rgba(endpointColor, 0)]], false)
            ctx.fill()
        } else {
            ctx.fillStyle = skinBody(ctx, top, floor, false)
            ctx.globalAlpha = 1
            ctx.fill()
            ctx.clip()
            skinInterior(ctx, [edge], peak, top, floor, false, flow)
        }
        ctx.restore()
        skinEdge(ctx, edge)
        head(ctx, last, floor - samples[samples.length - 1] / peak * range, endpointTone)
    }

    function paintSatin(ctx, peak, floor, range) {
        paintJelly(ctx, peak, floor, range, null)
    }

    // A mirrored waveform: speed grows outwards from the centre line, like sound.
    function paintWave(ctx, peak, flow) {
        const center = height / 2
        const half = Math.max(1, center - (compact ? 2 : 5))
        const spacing = (width - 1 - headRoom) / (samples.length - 1)
        const last = (samples.length - 1) * spacing
        const upper = samples.map(value => center - value / peak * half)
        const lower = samples.map(value => center + value / peak * half)
        const edges = [
            {inward: 1, draw: () => { ctx.beginPath(); curve(ctx, upper, spacing) }},
            {inward: -1, draw: () => { ctx.beginPath(); curve(ctx, lower, spacing) }}
        ]
        ctx.save()
        ctx.beginPath()
        curve(ctx, upper, spacing)
        curve(ctx, lower, spacing, true, false)
        ctx.closePath()
        ctx.fillStyle = skinBody(ctx, center - half, center + half, true)
        ctx.fill()
        ctx.clip()
        skinInterior(ctx, edges, peak, center - half, center + half, true, flow)
        ctx.restore()
        ctx.beginPath()
        ctx.moveTo(0, center)
        ctx.lineTo(width, center)
        ctx.strokeStyle = MaterialTheme.rgba(lineTone.edge, .35)
        ctx.lineWidth = 1
        ctx.stroke()
        for (const edge of edges)
            skinEdge(ctx, edge)
        const value = samples[samples.length - 1] / peak * half
        ctx.fillStyle = gradient(ctx, MaterialTheme.rgba(endpointTone.glow, 0), MaterialTheme.rgba(endpointTone.edge, .7))
        ctx.fillRect(last - .75, center - value, 1.5, value * 2)
        head(ctx, last, center - value, endpointTone)
        head(ctx, last, center + value, endpointTone)
    }

    // Columns of glossy beads; the top bead shrinks to the exact remainder of each sample.
    function paintBeads(ctx, peak, floor, range) {
        const stride = width / samples.length
        const diameter = Math.max(2, Math.min(stride * .82, compact ? 4.5 : 10))
        const gap = Math.max(.8, diameter * .16)
        const neon = graphMaterial === "neon"
        for (let i = 0; i < samples.length; ++i) {
            const columnHeight = samples[i] / peak * range
            if (columnHeight < .5)
                continue
            const x = i * stride + stride / 2
            const tone = MaterialTheme.mix(lineTone.glow, endpointTone.glow, i / Math.max(1, samples.length - 1), 1)
            const edge = MaterialTheme.mix(lineTone.edge, endpointTone.edge, i / Math.max(1, samples.length - 1), 1)
            const pitch = diameter + gap
            const whole = Math.floor(columnHeight / pitch)
            const remainder = (columnHeight - whole * pitch) / pitch
            for (let bead = 0; bead <= whole; ++bead) {
                const scale = bead === whole ? remainder : 1
                if (scale < .12)
                    break
                const radius = diameter / 2 * Math.sqrt(scale)
                const y = floor - bead * pitch - diameter / 2
                const topBead = bead === whole || (bead === whole - 1 && remainder < .12)
                if (topBead || neon) {
                    ctx.beginPath()
                    ctx.arc(x, y, radius * (neon ? 1.9 : 1.7), 0, Math.PI * 2)
                    ctx.fillStyle = MaterialTheme.rgba(tone, neon ? .16 : .22)
                    ctx.fill()
                }
                ctx.beginPath()
                ctx.arc(x, y, radius, 0, Math.PI * 2)
                ctx.fillStyle = MaterialTheme.mix(tone, "#060812", .30 - .26 * (bead / Math.max(1, whole)), 1)
                ctx.fill()
                ctx.beginPath()
                ctx.arc(x - radius * .12, y - radius * .14, radius * .74, 0, Math.PI * 2)
                ctx.fillStyle = MaterialTheme.rgba(topBead ? edge : tone, topBead ? .95 : .75)
                ctx.fill()
                ctx.beginPath()
                ctx.arc(x - radius * .34, y - radius * .36, Math.max(.5, radius * .28), 0, Math.PI * 2)
                ctx.fillStyle = MaterialTheme.rgba("#ffffff", .85)
                ctx.fill()
            }
        }
    }

    function paintArea(ctx, peak, floor, range, first, last, flow) {
        const spacing = (width - 1 - headRoom) / (samples.length - 1)
        trace(ctx, peak, floor, range)
        ctx.lineTo((samples.length - 1) * spacing, floor)
        ctx.lineTo(0, floor)
        ctx.closePath()
        const color = MaterialTheme.rgba
        ctx.fillStyle = band(ctx, floor - range, floor, [[0, color(first.glow, light ? .30 : .42)], [.55, color(last.glow, .12)],
            [1, color(last.glow, 0)]], false)
        ctx.globalAlpha = (light ? .55 : .75) + lighting.depth * .25
        ctx.fill()

        const shading = optic
            ? opticalShade(ctx, Math.max(0, floor - range / 1.15), floor, light ? .49 : .60)
            : ctx.createLinearGradient(0, 0, 0, height)
        if (!optic) {
            shading.addColorStop(0, color(first.glow, .27 * lighting.reflection))
            shading.addColorStop(.48, color(first.core, .04))
            shading.addColorStop(.88, color(last.body, (light ? .26 : .50) * lighting.depth))
            shading.addColorStop(1, color(last.glow, (light ? .08 : .19) * lighting.halo))
        }
        ctx.fillStyle = shading
        ctx.globalAlpha = 1
        ctx.fill()
        if (optic === 7) {
            ctx.fillStyle = crossingBeam(ctx, 0, 0, width, height, light ? .28 : .41)
            ctx.fill()
        }
        if (flow) {
            ctx.fillStyle = flow
            ctx.globalAlpha = (light ? .37 : .54) * (animationStyle === "classic" ? .55 : 1)
                * (optic === 3 || optic === 4 ? .68 : 1)
            ctx.fill()
        }

        ctx.save()
        ctx.clip()
        ctx.globalAlpha = 1
        // A glassy inner rim just under the surface gives the fill its thickness.
        ctx.translate(0, compact ? 1.5 : 3)
        trace(ctx, peak, floor, range)
        ctx.lineWidth = compact ? 1.4 : 3
        ctx.strokeStyle = color(first.edge, light ? .18 : .26)
        ctx.lineJoin = "round"
        ctx.stroke()
        ctx.translate(0, compact ? -1.5 : -3)
        if (animationStyle === "jelly" && flowEnabled)
            bubbles(ctx, floor - range, floor, true)
        else if (animationStyle === "water" && flowEnabled)
            currents(ctx, floor - range, floor, .5)
        if (optic === 9 && width >= 30) {
            const spacing = width / (compact ? 4 : 6)
            const curve = Math.sin(flowPhase * Math.PI * 2) * spacing * .14
            ctx.strokeStyle = color(last.edge, .51)
            ctx.lineWidth = compact ? .88 : 1.55
            for (let x = spacing * .35; x < width; x += spacing) {
                ctx.beginPath()
                ctx.moveTo(x, floor)
                ctx.quadraticCurveTo(x - spacing * .6 + curve, height * .44, x + spacing * .39, 0)
                ctx.stroke()
            }
        } else if (lighting.caustic && width >= 22) {
            // Refracted light is clipped to the real speed history.
            const shift = Math.sin(flowPhase * Math.PI * 2)
            const reflection = ctx.createLinearGradient(0, 0, width, 0)
            reflection.addColorStop(0, color(first.glow, 0))
            reflection.addColorStop(.16 + shift * .06, color(first.edge, .51 * lighting.caustic))
            reflection.addColorStop(.41, color(first.glow, .08 * lighting.caustic))
            reflection.addColorStop(.69 + shift * .06, color(last.edge, .58 * lighting.caustic))
            reflection.addColorStop(1, color(last.glow, 0))
            ctx.strokeStyle = reflection
            ctx.lineWidth = compact ? .76 : 1.25
            for (let band = 0; band < (compact ? 1 : 2); ++band) {
                const y = height * (.55 + band * .21)
                const spread = height * (.18 - band * .04)
                ctx.beginPath()
                ctx.moveTo(0, y)
                ctx.bezierCurveTo(width * .13, y - spread * (1 + shift * .28), width * .30, y - spread,
                    width * .49, y + spread * .24 * shift)
                ctx.bezierCurveTo(width * .64, y + spread, width * .82, y - spread * (.32 + shift * .38), width, y + spread)
                ctx.stroke()
            }
        }
        ctx.restore()
    }

    onPaint: {
        if (paintingPaused || !visible)
            return
        const ctx = getContext("2d")
        if (!ctx)
            return
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        if (width < 2 || height < 3)
            return

        const floor = height - 1
        ctx.lineWidth = 1
        const fade = ctx.createLinearGradient(0, 0, width, 0)
        fade.addColorStop(0, MaterialTheme.rgba(gridColor, 0))
        fade.addColorStop(.12, MaterialTheme.rgba(gridColor, 1))
        fade.addColorStop(.88, MaterialTheme.rgba(gridColor, 1))
        fade.addColorStop(1, MaterialTheme.rgba(gridColor, 0))
        ctx.strokeStyle = classicTrace ? gridColor : fade
        ctx.globalAlpha = classicTrace ? .42 : .34
        for (let i = 1; i <= 3; ++i) {
            const y = Math.round(i * height / 4) + .5
            ctx.beginPath()
            ctx.moveTo(0, y)
            ctx.lineTo(width, y)
            ctx.stroke()
        }
        ctx.globalAlpha = 1
        if (samples.length < 2)
            return

        const peak = Math.max(1, ...samples) * 1.15
        const range = Math.max(1, height - Math.min(8, height * .32))
        if (classicTrace) {
            trace(ctx, peak, floor, range)
            ctx.globalAlpha = 1
            ctx.strokeStyle = mdmColors.accent
            ctx.lineWidth = 1
            ctx.stroke()
            return
        }
        const first = lineTone
        const last = endpointTone
        const glow = gradient(ctx, first.glow, last.glow)
        const core = gradient(ctx, first.core, last.core)
        const edge = gradient(ctx, first.edge, last.edge)
        const flow = flowEnabled ? flowGradient(ctx, first, last) : null
        if (graphShape === "wave") {
            paintWave(ctx, Math.max(1, ...samples) * 1.08, flow)
            ctx.globalAlpha = 1
            return
        }
        if (graphShape === "beads") {
            paintBeads(ctx, peak, floor, range)
            ctx.globalAlpha = 1
            return
        }
        if (graphShape === "bars") {
            drawBars(ctx, peak, floor, range, glow, core, edge, flow)
            ctx.globalAlpha = 1
            return
        }
        if (graphMaterial !== "default") {
            paintJelly(ctx, peak, floor, range, flow)
            ctx.globalAlpha = 1
            return
        }

        if (graphShape !== "line")
            paintArea(ctx, peak, floor, range, first, last, flow)

        ctx.lineJoin = "round"
        ctx.lineCap = "round"
        const frost = optic === 1
        const chrome = optic === 2
        const lowerLight = optic === 3
        const smoke = optic === 4
        const satin = optic === 5
        const pinpoint = optic === 8
        const backlit = optic === 11
        const perimeter = optic === 12
        const traceAccent = traceHighlight(ctx, edge)
        const separation = compact ? 2.0 : 3.6
        ctx.save()
        ctx.translate(0, (chrome || lowerLight) ? separation : (compact ? 2.1 : 3.7) * lighting.depth)
        trace(ctx, peak, floor, range)
        ctx.strokeStyle = lowerLight ? glow : chrome ? edge : gradient(ctx, first.body, last.body)
        ctx.lineWidth = lowerLight ? (compact ? 2.2 : 3.7)
            : chrome ? (compact ? .82 : 1.22) : (compact ? 2.9 : 4.2) * lighting.depth
        ctx.globalAlpha = lowerLight ? .76 : chrome ? .73 : .67 * lighting.depth
        ctx.stroke()
        if (lighting.caustic && graphShape === "line") {
            const seam = ctx.createLinearGradient(0, 0, width, 0)
            seam.addColorStop(0, MaterialTheme.rgba(first.edge, 0))
            seam.addColorStop(.29, MaterialTheme.rgba(first.edge, .6))
            seam.addColorStop(.46, MaterialTheme.rgba(first.edge, 0))
            seam.addColorStop(.71, MaterialTheme.rgba(last.edge, .56))
            seam.addColorStop(1, MaterialTheme.rgba(last.edge, 0))
            ctx.strokeStyle = seam
            ctx.globalAlpha = .81 * lighting.caustic
            ctx.lineWidth = compact ? .72 : .92
            ctx.stroke()
        }
        ctx.restore()
        trace(ctx, peak, floor, range)
        ctx.strokeStyle = frost || satin ? traceAccent : glow
        const haloScale = lowerLight ? .44 : chrome ? .71 : smoke || pinpoint ? .52 : 1
        ctx.lineWidth = (compact ? 5.4 : 8) * lighting.haloWidth * (frost || satin || backlit ? 1.37 : 1)
        ctx.globalAlpha = (light ? .13 : .20) * lighting.halo * haloScale
        ctx.stroke()
        ctx.lineWidth = (compact ? 3.1 : 4.8) * lighting.haloWidth
        ctx.globalAlpha = (light ? .28 : .43) * lighting.halo * haloScale
        ctx.stroke()
        if (perimeter) {
            ctx.strokeStyle = traceAccent
            ctx.lineWidth = compact ? 3.65 : 5.35
            ctx.globalAlpha = .93
            ctx.stroke()
        }
        ctx.strokeStyle = smoke || pinpoint || perimeter ? gradient(ctx, smokeStart, smokeEnd) : core
        ctx.lineWidth = (compact ? 1.9 : 3) * (chrome ? 1.30 : smoke ? 1.80 : 1)
        ctx.globalAlpha = perimeter ? .94 : light ? .91 : .72
        ctx.stroke()
        ctx.strokeStyle = traceAccent
        ctx.lineWidth = (compact ? .95 : 1.55) * (chrome || smoke || perimeter ? .78 : frost || satin ? 1.24 : 1)
        ctx.globalAlpha = (.63 + .37 * lighting.reflection)
            * (lowerLight || pinpoint || perimeter ? .49 : smoke || backlit ? .76 : 1)
        ctx.stroke()
        if (flow) {
            ctx.strokeStyle = flow
            ctx.lineWidth = compact ? 1.3 : 2.1
            ctx.globalAlpha = (light ? .78 : .93) * (animationStyle === "classic" ? .56 : 1)
                * (lowerLight || smoke ? .58 : 1)
            ctx.stroke()
        }
        const spacing = (width - 1 - headRoom) / (samples.length - 1)
        if (pinpoint) {
            const interval = Math.max(1, Math.floor(samples.length / 5))
            for (let i = interval; i < samples.length - 1; i += interval)
                pinpointReflection(ctx, i * spacing, floor - samples[i] / peak * range - .42,
                    frostStart, compact ? 1.7 : 2.75)
        }
        head(ctx, (samples.length - 1) * spacing, floor - samples[samples.length - 1] / peak * range, last)
        ctx.globalAlpha = 1
    }
}
