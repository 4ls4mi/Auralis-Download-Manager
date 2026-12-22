#version 440

// Every progress bar of Auralis as one glass vessel. The vessel is a clear tube, a row of pills
// or cells, or a hairline; its light is a separate body inside the glass wall with a rounded
// front. Each layout draws its own pattern into that body and has three motions. At rest
// (paused, finished) the pattern stands still and the light calms down.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform GlassProgressUniforms {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 surfaceSize;
    float padding;
    float amount;
    float clock;
    float flow;
    float layoutKind;
    float motion;
    float contour;
    float cornerRadius;
    float optic;
    float lightGlass;
    vec4 lighting;
    vec4 startColor;
    vec4 endColor;
    vec4 glassTint;
    vec4 trackStart;
    vec4 trackEnd;
    vec4 trackUpper;
    vec4 trackLower;
    vec4 trackEdge;
    vec4 streamsLow;
    vec4 streamsHigh;
} bar;

const float Tau = 6.28318530718;

const float Classic = 0.0;
const float Status = 1.0;
const float Pills = 2.0;
const float Hairline = 3.0;
const float Stripes = 4.0;
const float Silk = 5.0;
const float Gel = 6.0;
const float Photon = 7.0;
const float Crystal = 8.0;
const float Capillary = 9.0;
const float Vortex = 10.0;
const float Tube = 11.0;
const float LightLine = 12.0;
const float Cells = 13.0;
const float Streams = 14.0;

bool isKind(float kind) { return abs(bar.layoutKind - kind) < 0.5; }
bool isMotion(float motion) { return abs(bar.motion - motion) < 0.5; }

float bell(float value) { return exp(-value * value); }

float hash(float seed) { return fract(sin(seed * 127.1) * 43758.5453); }

float noise(vec2 point)
{
    vec2 cell = floor(point);
    vec2 part = fract(point);
    part = part * part * (3.0 - 2.0 * part);
    float a = hash(cell.x + cell.y * 57.0);
    float b = hash(cell.x + 1.0 + cell.y * 57.0);
    float c = hash(cell.x + (cell.y + 1.0) * 57.0);
    float d = hash(cell.x + 1.0 + (cell.y + 1.0) * 57.0);
    return mix(mix(a, b, part.x), mix(c, d, part.x), part.y);
}

vec4 over(vec4 below, vec3 light, float alpha)
{
    alpha = clamp(alpha, 0.0, 1.0);
    return vec4(light * alpha, alpha) + below * (1.0 - alpha);
}

vec4 overPaint(vec4 below, vec4 paint) { return paint + below * (1.0 - paint.a); }

// The vessel's outline: round, lobed, chamfered, square or ice-cut.
float vesselEdge(vec2 point, vec2 halfSize)
{
    float radius = min(halfSize.x, halfSize.y);
    if (bar.contour > 1.5 && bar.contour < 2.5 || bar.contour > 3.5) {
        float cut = radius * (bar.contour > 3.5 && point.x > 0.0 ? 1.05 : 0.72);
        vec2 q = abs(point) - halfSize;
        return max(max(q.x, q.y), (q.x + q.y + cut) * 0.70710678);
    }
    if (bar.contour > 2.5)
        radius = min(radius, bar.cornerRadius);
    else if (bar.contour > 0.5)
        halfSize.y -= halfSize.y * 0.09 * (1.0 - cos(point.x / max(halfSize.y, 1.0) * 1.15));
    vec2 q = abs(point) - halfSize + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

float streamAmount(int index)
{
    return index < 4 ? bar.streamsLow[index] : bar.streamsHigh[index - 4];
}

// The pattern of a layout: x is light added (or, below zero, taken), y how white that light is.
// p is in units of the vessel's height from its left end, v runs from -1 at the top to 1.
vec2 pattern(vec2 p, float v, float front, float t)
{
    float depth = sqrt(max(0.0, 1.0 - v * v));
    if (isKind(Classic)) {
        if (isMotion(1.0)) {
            float turbulence = noise(vec2(p.x * 1.5 - t * 3.6, v * 1.9));
            float stream = bell((v + 0.22 + 0.34 * (turbulence - 0.5)) * 3.8);
            float foam = smoothstep(0.62, 0.95, noise(vec2(p.x * 3.4 - t * 6.4, v * 3.4 + 4.0)));
            return vec2(0.55 * stream * (0.5 + turbulence) + 0.45 * foam * depth - 0.10, 0.45 * foam + 0.25 * stream);
        }
        if (isMotion(2.0)) {
            float fold = sin(p.x * 1.25 - t * 2.0 + 0.6 * sin(t * 1.3));
            return vec2(0.42 * bell((v + 0.38 + 0.30 * fold) * 3.2) + 0.16 * fold * depth, 0.35 * bell((v + 0.42 + 0.30 * fold) * 5.0));
        }
        float sweep = mix(-2.0, front + 2.0, fract(t * 0.36));
        float glide = bell((p.x - sweep + v * 0.35) * 0.85);
        return vec2(0.60 * glide, 0.62 * glide);
    }
    if (isKind(Status)) {
        if (isMotion(1.0)) {
            float back = front - p.x;
            float pulse = bell((back - fract(t * 0.7) * 5.0) * 1.4) * (1.0 - fract(t * 0.7));
            return vec2(0.75 * pulse, 0.55 * pulse);
        }
        if (isMotion(2.0)) {
            float swing = 0.5 - 0.5 * cos(t * 1.7);
            float scan = bell((p.x - swing * front) * 1.8);
            return vec2(0.70 * scan, 0.60 * scan);
        }
        float breath = 0.5 + 0.5 * sin(t * 2.1);
        return vec2(0.34 * breath * (0.45 + 0.55 * depth), 0.22 * breath);
    }
    if (isKind(Pills)) {
        // p.x is measured inside the row, so the pills light one after another.
        if (isMotion(1.0)) {
            float wave = 0.5 + 0.5 * sin(p.x * 0.55 - t * 3.0);
            return vec2(0.46 * wave * wave, 0.30 * wave * wave);
        }
        if (isMotion(2.0)) {
            float squeeze = 0.5 + 0.5 * sin(t * 2.6 + p.x * 0.18);
            return vec2(0.40 * bell(v * mix(1.1, 3.4, squeeze)), 0.35 * squeeze * bell(v * 3.2));
        }
        float run = mix(-1.5, front + 1.5, fract(t * 0.45));
        float cascade = bell((p.x - run) * 0.62);
        return vec2(0.62 * cascade, 0.45 * cascade);
    }
    if (isKind(Hairline) || isKind(LightLine)) {
        if (isMotion(1.0)) {
            float packet = fract(p.x * 0.16 - t * 0.9);
            float lit = smoothstep(0.0, 0.12, packet) * (1.0 - smoothstep(0.30, 0.55, packet));
            return vec2(0.62 * lit - 0.08, 0.50 * lit);
        }
        if (isMotion(2.0)) {
            float breath = 0.5 + 0.5 * sin(t * 2.0);
            return vec2(0.50 * breath, 0.34 * breath);
        }
        float reach = mix(0.0, front, isKind(LightLine) ? 1.0 : fract(t * 0.42));
        float trail = exp(-abs(reach - p.x) * (isKind(LightLine) ? 0.10 : p.x < reach ? 0.20 : 1.3));
        return vec2(0.80 * trail - (isKind(LightLine) ? 0.30 : 0.10), 0.62 * trail * trail);
    }
    if (isKind(Stripes)) {
        float direction = isMotion(1.0) ? 1.0 : -1.0;
        float travel = isMotion(2.0) ? 0.0 : t * 0.85;
        float slant = fract((p.x + v * 0.42) * 0.72 + direction * travel);
        float stripe = smoothstep(0.02, 0.14, slant) * (1.0 - smoothstep(0.48, 0.60, slant));
        float strength = isMotion(2.0) ? 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 2.6)) : 1.0;
        return vec2((stripe * 0.44 - 0.12) * strength, 0.26 * stripe * strength);
    }
    if (isKind(Silk)) {
        float drift = isMotion(1.0) ? t * 2.0 : isMotion(2.0) ? -t * 0.65 : t * 1.05;
        float swell = isMotion(1.0) ? 0.44 : isMotion(2.0) ? 0.36 : 0.24;
        float light = 0.0;
        for (int fold = 0; fold < 4; ++fold) {
            float order = float(fold);
            float lane = -0.66 + order * 0.44;
            float wave = swell * sin(p.x * (0.62 + 0.15 * order) - drift * (1.0 + 0.22 * order) + order * 1.7);
            light += bell((v - lane - wave) * 5.2) * (0.78 - 0.11 * order);
        }
        return vec2(0.62 * light - 0.14, 0.46 * light * light);
    }
    if (isKind(Gel)) {
        float bulge = isMotion(1.0) ? sin(p.x * 1.5 + 1.2 * sin(t * 2.4)) * cos(t * 1.7)
            : isMotion(2.0) ? sin(p.x * 1.1 - t * 3.2) * (0.65 + 0.35 * sin(p.x * 0.31 - t))
            : sin(p.x * 0.95 - t * 1.9);
        float crown = bell((v + 0.46 - 0.24 * bulge) * 3.4);
        float belly = bell((v - 0.58 - 0.18 * bulge) * 2.8);
        return vec2(0.58 * crown + 0.28 * belly + 0.14 * bulge * depth - 0.08, 0.55 * crown);
    }
    if (isKind(Photon)) {
        float light = 0.0;
        for (int lane = 0; lane < 4; ++lane) {
            float order = float(lane);
            float direction = isMotion(1.0) && mod(order, 2.0) > 0.5 ? -1.0 : 1.0;
            float speed = (isMotion(2.0) ? 0.95 : 0.62) * (0.75 + 0.5 * hash(order + 3.0));
            float run = fract(p.x * 0.115 * direction - t * speed + hash(order + 9.0));
            float streak = direction > 0.0 ? run : run;
            float body = pow(streak, isMotion(2.0) ? 9.0 : 4.5) * (1.0 - smoothstep(0.965, 1.0, streak));
            float gate = isMotion(2.0) ? smoothstep(0.35, 0.65, 0.5 + 0.5 * sin(t * 4.2 + order * 1.6)) : 1.0;
            light += body * gate * bell((v + 0.63 - order * 0.42) * 8.0);
        }
        return vec2(1.05 * light - 0.10, 0.85 * light);
    }
    if (isKind(Crystal)) {
        float cell = p.x * 0.62;
        float index = floor(cell);
        float inside = fract(cell);
        float ridge = mod(index, 2.0) < 0.5 ? v : -v;
        float plane = inside - (0.5 + 0.40 * ridge);
        float facet = plane > 0.0 ? 1.0 : -1.0;
        float seam = bell(plane * 17.0) + 0.6 * bell(min(inside, 1.0 - inside) * 20.0);
        float shine;
        if (isMotion(1.0))
            shine = pow(max(0.0, sin(t * 2.2 + hash(index * 2.0 + facet) * Tau)), 9.0);
        else if (isMotion(2.0))
            shine = bell((p.x - mix(-1.0, front + 1.0, fract(t * 0.30)) + 0.55 * facet) * 0.75);
        else
            shine = bell((p.x + v * 0.5 - mix(-1.5, front + 1.5, fract(t * 0.42))) * 0.95);
        return vec2(0.13 * facet + 0.30 * seam + 0.52 * shine, 0.35 * seam + 0.60 * shine);
    }
    if (isKind(Capillary)) {
        float light = 0.0;
        for (int vein = 0; vein < 3; ++vein) {
            float order = float(vein);
            float bend = 0.34 * sin(p.x * (0.55 + 0.19 * order) + order * 2.1) + 0.14 * sin(p.x * 1.7 + order);
            float line = bell((v - (order - 1.0) * 0.52 * abs(sin(p.x * 0.21 + 0.6)) - bend) * 9.5);
            float charge = isMotion(2.0) ? 0.5 + 0.5 * sin(t * 3.4)
                : isMotion(1.0) ? 0.5 + 0.5 * sin(p.x * 0.8 - t * 3.6 + order * 0.9)
                : pow(fract(p.x * 0.13 - t * 0.55 + order * 0.33), 3.0);
            light += line * (0.34 + 0.92 * charge);
        }
        return vec2(0.78 * light - 0.14, 0.60 * light * light);
    }
    if (isKind(Vortex)) {
        float spacing = 2.3;
        float index = floor(p.x / spacing);
        vec2 local = vec2((fract(p.x / spacing) - 0.5) * spacing, v * 0.5);
        float turn = isMotion(1.0) && mod(index, 2.0) > 0.5 ? -1.0 : 1.0;
        float distance = length(local * vec2(0.80, 1.55));
        float angle = atan(local.y * 1.55, local.x * 0.80) * turn;
        float swirl = 0.5 + 0.5 * sin(angle * 2.0 + distance * 9.0 - t * 3.0);
        float fade = 1.0 - smoothstep(0.35, 1.05, distance);
        float light = swirl * swirl * fade;
        if (isMotion(2.0)) {
            float orbit = t * 2.6 + index * 1.3;
            vec2 spark = vec2(cos(orbit) * 0.62, sin(orbit) * 0.30);
            light = light * 0.45 + 1.15 * bell(length(local - spark) * 7.5) + 0.8 * bell(length(local + spark) * 7.5);
        }
        return vec2(0.72 * light - 0.10, 0.48 * light * light);
    }
    if (isKind(Cells)) {
        if (isMotion(1.0)) {
            float back = front - p.x;
            float ripple = bell((back - fract(t * 0.55) * 9.0) * 0.55) * (1.0 - fract(t * 0.55));
            return vec2(0.62 * ripple, 0.45 * ripple);
        }
        if (isMotion(2.0)) {
            float twinkle = pow(max(0.0, sin(t * 1.9 + hash(floor(p.x / 0.62)) * Tau)), 6.0);
            return vec2(0.55 * twinkle, 0.42 * twinkle);
        }
        float wave = 0.5 + 0.5 * sin(p.x * 0.60 - t * 3.6);
        return vec2(0.42 * wave - 0.14, 0.22 * wave * wave);
    }
    if (isKind(Streams)) {
        float rate = isMotion(2.0) ? 0.0 : 1.0;
        float run = fract(p.x * 0.17 - t * 0.75 * rate + (isMotion(1.0) ? hash(floor(p.x / 9.0)) : 0.0));
        float light = isMotion(2.0) ? 0.5 + 0.5 * sin(t * 2.4 + p.x * 0.10) : pow(run, 4.0) * (1.0 - smoothstep(0.95, 1.0, run));
        return vec2(0.58 * light, 0.45 * light);
    }
    // Glass tube.
    if (isMotion(1.0)) {
        float bubbles = 0.0;
        for (int index = 0; index < 6; ++index) {
            float seed = float(index);
            float along = fract(hash(seed + 1.0) + t * (0.10 + 0.10 * hash(seed + 5.0))) * (front + 1.0);
            float lift = 0.55 * sin(t * (1.2 + hash(seed)) + seed * 2.0);
            float ring = length(vec2(p.x - along, (v - lift) * 0.5)) - 0.13 - 0.07 * hash(seed + 2.0);
            bubbles += bell(ring * 17.0);
        }
        return vec2(0.55 * bubbles, 0.60 * bubbles);
    }
    if (isMotion(2.0)) {
        float tide = 0.5 + 0.5 * sin(p.x * 0.42 - t * 1.5);
        return vec2(0.40 * tide * depth, 0.26 * tide * tide);
    }
    float glide = bell((p.x - mix(-2.5, front + 2.5, fract(t * 0.33)) + v * 0.22) * 0.72);
    return vec2(0.52 * glide, 0.70 * glide);
}

// The lighting choices, on the light body: (light, white, dark).
vec3 opticalFinish(float u, float v, float along)
{
    float upper = bell((v + 0.62) * 4.4);
    float lower = bell((v - 0.74) * 4.6);
    if (bar.optic < 0.5) return vec3(0.10 * lower, 0.46 * upper, 0.10 * bell((v - 0.18) * 2.4));
    if (bar.optic < 1.5) return vec3(0.10, 0.34 + 0.22 * bell(v * 1.4), 0.0);
    if (bar.optic < 2.5) return vec3(0.0, 0.80 * bell((v + 0.58) * 11.0) + 0.52 * bell((v - 0.66) * 12.0), 0.42 * bell((v - 0.02) * 2.4));
    if (bar.optic < 3.5) return vec3(0.55 * bell((v - 0.72) * 3.0), 0.36 * bell((v - 0.86) * 9.0), 0.44 * (1.0 - smoothstep(-0.3, 0.7, v)));
    if (bar.optic < 4.5) return vec3(0.18 * lower, 0.16 * upper, 0.55);
    if (bar.optic < 5.5) return vec3(0.0, 0.50 * bell((u - 0.49 + 0.20 * v) * 3.2), 0.05);
    if (bar.optic < 6.5) {
        float cell = along * 0.55;
        float plane = fract(cell) - (0.5 + 0.40 * (mod(floor(cell), 2.0) < 0.5 ? v : -v));
        return vec3(0.0, (plane > 0.0 ? 0.24 : 0.0) + 0.42 * bell(plane * 20.0), plane > 0.0 ? 0.0 : 0.26);
    }
    if (bar.optic < 7.5) return vec3(0.0, 0.50 * bell((u - 0.18 - 0.2 * v) * 4.6) + 0.44 * bell((u - 0.84 + 0.2 * v) * 4.6), 0.30 * bell((u - 0.5) * 2.2));
    if (bar.optic < 8.5) return vec3(0.0, 0.95 * bell((along - 0.75) * 3.6) * bell((v + 0.55) * 4.2), 0.24 * bell(v * 1.3));
    if (bar.optic < 9.5) {
        float rib = fract(along * 1.15 + 0.12 * v * v);
        return vec3(0.0, 0.50 * bell((rib - 0.32) * 7.0), 0.34 * bell((rib - 0.74) * 4.0));
    }
    if (bar.optic < 10.5) return vec3(0.10, 0.20 * upper, 0.0);
    if (bar.optic < 11.5) return vec3(0.30 * bell(v * 2.0), 0.40 * bell(v * 2.6), 0.40 * smoothstep(0.2, 1.0, abs(v)));
    return vec3(0.0, 0.62 * bell((abs(v) - 0.80) * 8.0), 0.58 * (1.0 - smoothstep(0.45, 0.85, abs(v))));
}

void main()
{
    vec2 size = max(bar.surfaceSize, vec2(1.0));
    vec2 pixel = qt_TexCoord0 * (size + 2.0 * bar.padding) - bar.padding;
    float amount = clamp(bar.amount, 0.0, 1.0);
    bool thin = isKind(Hairline) || isKind(LightLine);
    float fullHeight = size.y - 2.0;
    float height = thin ? max(2.5, min(fullHeight, fullHeight * (isKind(LightLine) ? 0.24 : 0.30)))
        : isKind(Pills) ? fullHeight * 0.80 : isKind(Streams) ? min(fullHeight * 0.72, max(4.0, size.x * 0.045)) : fullHeight;
    float left = 1.0;
    float width = max(1.0, size.x - 2.0);
    float middle = size.y * 0.5;

    // Which piece of the vessel this point belongs to, and how much of it is filled.
    float pieces = isKind(Pills) ? 5.0 : isKind(Streams) ? 8.0
        : isKind(Cells) ? max(6.0, floor(width / max(5.0, height * 0.62))) : 1.0;
    float gap = pieces < 1.5 ? 0.0 : isKind(Cells) ? max(1.5, height * 0.13) : min(5.0, width * 0.012 + 1.5);
    float pitch = (width + gap) / pieces;
    float piece = clamp(floor((pixel.x - left + gap * 0.5) / pitch), 0.0, pieces - 1.0);
    float pieceWidth = pitch - gap;
    float pieceLeft = left + piece * pitch;
    float share = pieces < 1.5 ? amount
        : isKind(Streams) ? streamAmount(int(piece)) : clamp(amount * pieces - piece, 0.0, 1.0);
    vec2 halfSize = vec2(pieceWidth, height) * 0.5;
    vec2 centered = vec2(pixel.x - pieceLeft - halfSize.x, pixel.y - middle);
    float edge = isKind(Cells) && bar.contour < 0.5
        ? length(max(abs(centered) - halfSize + min(2.6, halfSize.x), 0.0)) - min(2.6, halfSize.x)
        : vesselEdge(centered, halfSize);
    float inside = clamp(0.5 - edge, 0.0, 1.0);
    float v = clamp(centered.y / halfSize.y, -1.0, 1.0);
    float curve = sqrt(max(0.0, 1.0 - v * v));
    float along = (pixel.x - left) / max(height, 1.0);
    float x = clamp((pixel.x - left) / width, 0.0, 1.0);

    vec3 tone = mix(bar.startColor.rgb, bar.endColor.rgb, clamp(x / max(amount, 0.30), 0.0, 1.0));
    float reflection = bar.lighting.y;
    vec3 lamp = bar.lightGlass > 0.5 ? vec3(1.0) : mix(tone, vec3(0.94, 0.97, 1.0), 0.72);

    // The empty glass: a clear vessel, a little darker at the top, lit along its lower wall.
    float dark = bar.lightGlass > 0.5 ? 0.0 : 1.0;
    vec4 glass = over(vec4(0.0), mix(vec3(0.30, 0.34, 0.52), vec3(0.72, 0.77, 0.90), dark), mix(0.09, 0.12, dark));
    glass = over(glass, bar.glassTint.rgb, mix(0.34, 0.10, dark));
    glass = over(glass, mix(vec3(0.20, 0.23, 0.42), vec3(0.0, 0.01, 0.04), dark), mix(0.20, 0.30, dark) * (1.0 - smoothstep(-1.0, mix(-0.30, 0.15, dark), v)));
    glass = over(glass, vec3(1.0), mix(0.62, 0.15, dark) * bell((v - 0.78) * 4.5) * reflection);
    if (bar.trackStart.a > 0.0) {
        glass = overPaint(glass, mix(bar.trackStart, bar.trackEnd, x));
        glass = overPaint(glass, bar.trackUpper * max(-v, 0.0));
        glass = overPaint(glass, bar.trackLower * max(v, 0.0));
    }

    // The light body sits inside the glass wall and ends in a rounded front.
    float wall = thin ? 0.0 : clamp(height * 0.085, 0.8, 2.0);
    float bodyHalf = halfSize.y - wall;
    float full = pieceWidth - 2.0 * wall;
    float reach = share >= 0.9995 ? full : full * share;
    float front = pieceLeft + wall + reach;
    float bulge = min(bodyHalf, reach * 0.5);
    float sway = bar.flow * (isKind(Classic) || isKind(Silk) || isKind(Gel) || isKind(Tube) || isKind(Vortex) ? 1.0 : 0.0)
        * height * 0.045 * sin(bar.clock * 3.0 + v * 2.4);
    float frontEdge = pixel.x - front + sway;
    if (bar.contour < 1.5 && share < 0.9995 && !isKind(Cells))
        frontEdge += bulge * (1.0 - sqrt(max(0.0, 1.0 - min(1.0, v * v))));
    float bodyEdge = max(edge + wall, frontEdge);
    float filled = share > 0.0005 ? clamp(0.5 - bodyEdge, 0.0, 1.0) : 0.0;
    float rowFront = (isKind(Streams) ? front - left : amount * width) / max(height, 1.0);

    vec2 light = bar.motion < -0.5 && !isKind(Crystal) && !isKind(Stripes) ? vec2(0.0)
        : pattern(vec2(along, 0.0), v, rowFront, bar.clock);
    // At rest the pattern keeps a third of its strength, so a finished list stays calm.
    light *= mix(0.34, 1.0, bar.flow);
    vec3 finish = opticalFinish(clamp((pixel.x - left) / max(front - left, 1.0), 0.0, 1.0), v, along);
    float shading = bar.lighting.z;

    vec3 deep = mix(tone * 0.46, tone * vec3(0.34, 0.36, 0.50), 0.5);
    vec3 body = mix(deep, tone, 0.60 + 0.26 * curve - 0.16 * shading);
    body = mix(body, tone * 1.16 + 0.05, clamp(0.34 * smoothstep(0.1, 1.0, v) + finish.x, 0.0, 1.0));
    if (bar.optic > 9.5 && bar.optic < 10.5) {
        vec3 film = 0.55 + 0.45 * cos(Tau * (along * 0.10 + 0.22 * v + vec3(0.05, 0.38, 0.70)));
        body = mix(body, film, 0.40);
    }
    body = mix(body, body * 0.24, clamp(finish.z, 0.0, 1.0));
    body = light.x >= 0.0 ? mix(body, tone * 1.30 + 0.10, clamp(light.x, 0.0, 1.0)) : body * (1.0 + light.x);
    float white = clamp(light.y + finish.y * reflection * 0.86, 0.0, 0.92);
    body = mix(body, mix(tone, vec3(1.0), 0.80), white);
    if (bar.lighting.w > 0.05) {
        float drift = bar.clock * bar.flow;
        float web = bell((v + 0.10 + 0.5 * sin(along * 1.3 - drift)) * 9.0) + 0.7 * bell((v - 0.18 + 0.45 * cos(along * 1.05 + drift)) * 8.0);
        body = mix(body, mix(tone, vec3(1.0), 0.72), clamp(web * curve * 0.42 * bar.lighting.w, 0.0, 1.0));
    }
    // The front gathers light like the edge of a drop.
    float meniscus = exp(-abs(min(frontEdge, 0.0)) / max(1.1, height * 0.12)) * (share < 0.9995 ? 1.0 : 0.0);
    body = mix(body, mix(tone, vec3(1.0), 0.78), meniscus * mix(0.34, 0.74, bar.flow) * (0.35 + 0.65 * curve));

    vec4 color = over(glass, clamp(body, 0.0, 1.0), filled * mix(0.86, 0.95, bar.flow));

    // The wall over both: a lit upper-left rim, a fainter lower one, and a long glint.
    float rimLine = bell((edge + 0.75) * 1.15);
    float towardLight = clamp(0.5 - 0.42 * v - 0.18 * centered.x / max(halfSize.x, 1.0), 0.0, 1.0);
    if (!thin) {
        color = over(color, lamp, rimLine * (0.20 + 0.46 * towardLight) * mix(0.75, 1.0, reflection));
        // On light surfaces a fine dark line outside the lit rim keeps the glass's outline.
        color = over(color, vec3(0.22, 0.25, 0.44), (1.0 - dark) * 0.30 * bell((edge + 0.15) * 1.7));
        if (bar.trackStart.a > 0.0)
            color = overPaint(color, bar.trackEdge * rimLine * 0.6);
        if (height >= 9.0)
            color = over(color, vec3(1.0), 0.30 * reflection * bell((v + 0.66) * 8.5)
                * smoothstep(0.0, height * 0.55, -edge + height * 0.12) * (1.0 - 0.45 * x));
    }
    color *= inside;

    // Light leaving the vessel: around the filled part, strongest at a moving front.
    float strength = bar.lighting.x * mix(0.30, 1.0, bar.flow);
    float spread = max(1.0, bar.padding * 0.52);
    float away = max(bodyEdge, 0.0);
    float glow = share > 0.0005 ? 0.26 * strength * bell(away / spread) * (1.0 - filled) : 0.0;
    if (isKind(LightLine) || isKind(Hairline)) {
        float pulse = 1.0 + 0.16 * sin(bar.clock * 4.0);
        float tip = length(vec2(pixel.x - front, (pixel.y - middle)));
        float radius = min(size.y * 0.5 + bar.padding, 11.0) * pulse;
        float star = share > 0.0005 && share < 0.9995 ? bar.flow * bell(tip / (radius * 0.46)) : 0.0;
        color = over(color, mix(tone, vec3(1.0), clamp(star * 1.25, 0.0, 1.0)), star * 0.95);
    }
    float limit = 1.0 - smoothstep(bar.padding * 0.55, bar.padding, max(max(-pixel.x, pixel.x - size.x), max(-pixel.y, pixel.y - size.y)));
    color += vec4(tone * glow, glow * 0.85) * (1.0 - color.a) * limit;
    fragColor = color * bar.qt_Opacity;
}
