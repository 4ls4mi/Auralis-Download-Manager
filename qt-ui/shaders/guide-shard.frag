#version 440

// A loose shard of glass in the first-launch guide: uneven edges, a thick lit bevel, a soft
// shadow. It may move and change size on every frame, so its outline is worked out here.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform GuideShardUniforms {
    mat4 qt_Matrix;
    float qt_Opacity;
    float margin;
    vec2 surfaceSize;
    vec4 face;
    vec4 bright;
    float seed;
    float lightGlass;
    float corner;
    float cut;
};

float hash(float n)
{
    return fract(sin(n * 127.1 + seed * 31.7) * 43758.5453);
}

// Chips along one edge: straight runs between softened corners.
float chips(float along, float side)
{
    float place = along / 74.0 + side * 17.0;
    float cell = floor(place);
    float between = smoothstep(0.08, 0.92, fract(place));
    float fine = sin(along * 0.11 + side * 5.0 + seed * 3.0) * 0.10;
    return clamp(mix(hash(cell), hash(cell + 1.0), between) + fine, 0.0, 1.0) * cut;
}

float shape(vec2 point, vec2 halfSize)
{
    vec2 q = abs(point) - halfSize;
    q.x += chips(point.y + halfSize.y, point.x < 0.0 ? 1.0 : 2.0);
    q.y += chips(point.x + halfSize.x, point.y < 0.0 ? 3.0 : 4.0);
    q += vec2(corner);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
}

vec4 over(vec4 below, vec3 color, float amount)
{
    return vec4(color * amount, amount) + below * (1.0 - amount);
}

void main()
{
    vec2 halfSize = surfaceSize * 0.5;
    vec2 point = qt_TexCoord0 * (surfaceSize + vec2(2.0 * margin)) - vec2(margin) - halfSize;
    float edge = shape(point, halfSize);
    float inside = clamp(0.5 - edge, 0.0, 1.0);
    float depth = max(-edge, 0.0);
    vec2 slope = vec2(shape(point + vec2(1.0, 0.0), halfSize) - shape(point - vec2(1.0, 0.0), halfSize),
                      shape(point + vec2(0.0, 1.0), halfSize) - shape(point - vec2(0.0, 1.0), halfSize));
    vec2 normal = length(slope) > 1e-4 ? normalize(slope) : vec2(0.0);
    float facing = dot(normal, normalize(vec2(-0.5, -0.87)));
    float lit = max(facing, 0.0);
    float away = max(-facing, 0.0);
    vec2 place = point / max(surfaceSize, vec2(1.0)) + 0.5;

    vec4 color = vec4(0.0);
    float under = shape(point - vec2(1.0, 5.0), halfSize);
    color = over(color, vec3(0.0, 0.0, 0.03),
                 (1.0 - smoothstep(-6.0, margin * 0.9, under)) * (1.0 - inside) * mix(0.42, 0.20, lightGlass));

    vec3 body = face.a > 0.0 ? face.rgb / face.a : vec3(0.0);
    float sheen = 1.0 - smoothstep(0.0, 0.75, place.y + place.x * 0.35);
    body = mix(body, vec3(1.0), sheen * mix(0.09, 0.30, lightGlass));
    body = mix(body, vec3(0.02, 0.03, 0.07), smoothstep(0.55, 1.1, place.y) * mix(0.14, 0.04, lightGlass));
    color = over(color, body, face.a * inside);

    // The thickness of the pane, then its polished rim.
    float bevel = (1.0 - smoothstep(0.0, 8.0, depth)) * inside;
    color = over(color, vec3(1.0), bevel * (0.05 + 0.22 * lit + 0.09 * away));
    color = over(color, vec3(0.0, 0.0, 0.05), smoothstep(5.0, 8.0, depth) * (1.0 - smoothstep(8.0, 11.0, depth))
        * mix(0.14, 0.05, lightGlass) * inside);
    float rim = exp(-pow((depth - 0.9) / 1.05, 2.0)) * inside;
    color = over(color, mix(bright.rgb, vec3(1.0), 0.35 + 0.65 * lit), rim * (0.30 + 0.60 * lit + 0.28 * away));
    color = over(color, vec3(0.25, 0.30, 0.45), clamp(1.0 - abs(edge + 0.2), 0.0, 1.0) * 0.30 * lightGlass);

    fragColor = color * qt_Opacity;
}
