#version 440

// HyperGlass: the wallpaper seen through a slab of glass. Inside a band along the edge the glass
// mirrors what lies just past the edge, upside down, and splits its colours a little, as the
// rounded edge of a real slab does; everywhere it frosts, tints and washes the picture with the
// panel's surface, and its rim catches light from the upper left. A frame is
// a slab open in the middle; a recessed slab (a tray) takes its light on the far rim instead.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform GlassUniforms {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 surfaceSize;
    // Desktop picture coordinates of a point p in this item: desktopMap.xy + p * desktopMap.zw.
    vec4 desktopMap;
    vec2 pictureTexels;
    float frost;
    float refraction;
    float saturation;
    float tintAmount;
    float washAmount;
    vec4 tintColor;
    vec4 washColor;
    float darkGlass;
    float shardField;
    float cornerRadius;
    float bandWidth;
    float bandSigma;
    float rimSigma;
    float frameWidth;
    float darken;
    float recessed;
    float lightInk;
    float readableLimit;
} glass;
layout(binding = 1) uniform sampler2D picture;
layout(binding = 2) uniform sampler2D field;
layout(binding = 3) uniform sampler2D coverage;

const float GoldenAngle = 2.39996323;
const int FrostTaps = 16;

float roundedBox(vec2 point, vec2 halfSize, float radius)
{
    vec2 q = abs(point) - halfSize + vec2(radius);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

// A blurred straight edge rises like the normal distribution; its inverse gives the depth.
float depthOf(float covered, float sigma)
{
    float value = clamp(covered, 0.5, 0.9995);
    return sigma * log(value / (1.0 - value)) / 1.702;
}

vec3 toLinear(vec3 color)
{
    return pow(max(color, vec3(0.0)), vec3(2.2));
}

vec3 toEncoded(vec3 color)
{
    return pow(max(color, vec3(0.0)), vec3(1.0 / 2.2));
}

// Keeps text readable without washing the picture out. Behind light text only the parts brighter
// than a knee below the limit are dimmed, easing toward the limit; behind dark text only the parts
// darker than a knee above it are lifted toward white. Hue and saturation stay.
vec3 readable(vec3 color)
{
    vec3 linear = toLinear(color);
    float luma = dot(linear, vec3(0.2126, 0.7152, 0.0722));
    float limit = glass.readableLimit;
    if (glass.lightInk > 0.5) {
        float knee = limit * 0.55;
        if (luma > knee) {
            float room = limit - knee;
            float eased = knee + room * (1.0 - exp(-(luma - knee) / room));
            linear *= eased / max(luma, 1e-5);
        }
    } else {
        float knee = min(1.0, limit + (1.0 - limit) * 0.45);
        if (luma < knee) {
            float room = knee - limit;
            float eased = knee - room * (1.0 - exp(-(knee - luma) / max(room, 1e-5)));
            linear = mix(linear, vec3(1.0), clamp((eased - luma) / max(1.0 - luma, 1e-5), 0.0, 1.0));
        }
    }
    return toEncoded(linear);
}

vec2 pictureAt(vec2 point)
{
    return glass.desktopMap.xy + point * glass.desktopMap.zw;
}

float levelFor(float radius)
{
    float texelsPerPoint = glass.desktopMap.z * glass.pictureTexels.x;
    return max(0.0, log2(max(radius * texelsPerPoint / 3.0, 1.0)));
}

// Frost: a golden-angle disc over the picture's mipmaps.
vec3 frosted(vec2 point, float radius)
{
    float level = levelFor(radius);
    vec3 color = vec3(0.0);
    for (int tap = 0; tap < FrostTaps; ++tap) {
        float order = float(tap);
        float reach = sqrt((order + 0.5) / float(FrostTaps)) * radius;
        float angle = order * GoldenAngle;
        color += textureLod(picture, pictureAt(point + vec2(cos(angle), sin(angle)) * reach), level).rgb;
    }
    return color / float(FrostTaps);
}

void main()
{
    vec2 point = qt_TexCoord0 * glass.surfaceSize;
    float alpha;
    float depth;
    float rimDepth;
    vec2 normal;
    float innerEdge = 0.0;
    if (glass.shardField > 0.5) {
        alpha = texture(coverage, qt_TexCoord0).a;
        vec2 here = texture(field, qt_TexCoord0).rg;
        vec2 across = vec2(1.5 / glass.surfaceSize.x, 0.0);
        vec2 down = vec2(0.0, 1.5 / glass.surfaceSize.y);
        vec2 slope = vec2(texture(field, qt_TexCoord0 + across).g - texture(field, qt_TexCoord0 - across).g,
                          texture(field, qt_TexCoord0 + down).g - texture(field, qt_TexCoord0 - down).g);
        normal = length(slope) > 1e-5 ? -normalize(slope) : vec2(0.0);
        depth = depthOf(here.g, glass.bandSigma);
        rimDepth = depthOf(here.r, glass.rimSigma);
    } else {
        vec2 halfSize = glass.surfaceSize * 0.5;
        vec2 centered = point - halfSize;
        float radius = min(glass.cornerRadius, min(halfSize.x, halfSize.y));
        float edge = roundedBox(centered, halfSize, radius);
        vec2 slope = vec2(roundedBox(centered + vec2(0.75, 0.0), halfSize, radius) - roundedBox(centered - vec2(0.75, 0.0), halfSize, radius),
                          roundedBox(centered + vec2(0.0, 0.75), halfSize, radius) - roundedBox(centered - vec2(0.0, 0.75), halfSize, radius));
        normal = length(slope) > 1e-5 ? normalize(slope) : vec2(0.0);
        alpha = clamp(0.5 - edge, 0.0, 1.0);
        depth = max(-edge, 0.0);
        rimDepth = depth;
        if (glass.frameWidth > 0.0) {
            float inside = glass.frameWidth - depth;
            alpha *= clamp(0.5 + inside, 0.0, 1.0);
            innerEdge = exp(-max(inside, 0.0) / 1.15);
        }
    }
    if (alpha <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }

    float radius = 0.5 + glass.frost * 24.0;
    vec3 color = frosted(point, radius);

    // The edge band: a point at depth d shows the picture 1.2 d past the edge, so what lies just
    // outside the glass appears mirrored in its rim, sharper than the frost and fading out toward
    // the band's inner end. Red and blue part a little along the edge's normal.
    float band = clamp(1.0 - depth / glass.bandWidth, 0.0, 1.0);
    float mirror = smoothstep(0.0, 0.3, band) * clamp(glass.refraction * 3.0, 0.0, 1.0);
    if (mirror > 0.001) {
        vec2 beyond = point + normal * depth * 2.2;
        float sharp = 0.5 + radius * 0.3;
        vec3 reflected = frosted(beyond, sharp);
        float split = 0.6 + 1.4 * glass.refraction;
        float level = levelFor(sharp) + 0.5;
        reflected.r = mix(reflected.r, textureLod(picture, pictureAt(beyond + normal * split), level).r, 0.6);
        reflected.b = mix(reflected.b, textureLod(picture, pictureAt(beyond - normal * split), level).b, 0.6);
        color = mix(color, reflected, mirror);
    }

    float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
    color = clamp(mix(vec3(luma), color, mix(0.35, 1.9, glass.saturation)), 0.0, 1.0);
    color = mix(color, glass.tintColor.rgb, glass.tintAmount);
    color = mix(color, glass.washColor.rgb, glass.washAmount);
    color = readable(color * glass.darken);

    // Reflections: the rim facing the light shines, the far rim keeps a fainter edge and a
    // shadow, a glint sits just inside the rim and the mirroring band carries a soft sheen.
    vec2 light = normalize(vec2(-0.6, -0.8));
    float facing = dot(normal, light);
    float lit = max(facing, 0.0);
    float away = max(-facing, 0.0);
    if (glass.recessed > 0.5) {
        float swap = lit;
        lit = away;
        away = swap;
    }
    float rim = exp(-rimDepth / 1.15) * (0.16 + 0.62 * lit + 0.22 * away);
    float glint = exp(-pow((rimDepth - 2.6) / 0.9, 2.0)) * 0.18 * lit;
    float sheen = band * band * 0.07 * glass.refraction * (0.5 + 0.5 * facing);
    float shade = exp(-rimDepth / 3.0) * away * mix(0.10, 0.20, glass.darkGlass) * (1.0 + 2.5 * glass.recessed);
    // The frame's inner lip: lit where it faces away from the light, as the far side of a hole is.
    rim += innerEdge * (0.10 + 0.50 * max(-facing, 0.0));
    color = color * (1.0 - shade) + vec3(rim + glint + sheen) * mix(0.75, 1.0, glass.darkGlass);

    fragColor = vec4(clamp(color, 0.0, 1.0) * alpha, alpha) * glass.qt_Opacity;
}
