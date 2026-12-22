#version 440

// The face of a button: a small pane of glass, lit along its rim from the upper left. A soft
// light inside it follows the pointer, a chosen face glows from below, a pressed one sinks.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform GlassFaceUniforms {
    mat4 qt_Matrix;
    float qt_Opacity;
    float margin;
    vec2 surfaceSize;
    vec4 corners; // upper left, upper right, lower right, lower left
    vec4 face;
    vec4 bright;
    vec4 outline;
    vec4 focusColor;
    vec2 spot;
    float hover;
    float press;
    float chosenLight;
    float glass;
    float focusLight;
    float lightGlass;
    float raised;
    float cut;
    float wave;
};

float shape(vec2 point, vec2 halfSize)
{
    float swell = cos(clamp(point.x / max(halfSize.x, 1.0), -1.0, 1.0) * 3.14159265);
    halfSize.y -= wave * (0.5 - 0.5 * swell);
    float corner = point.y < 0.0 ? (point.x < 0.0 ? corners.x : corners.y) : (point.x < 0.0 ? corners.w : corners.z);
    corner = min(corner, min(halfSize.x, halfSize.y));
    vec2 q = abs(point) - halfSize;
    if (cut > 0.5) {
        float box = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
        return max(box, (q.x + q.y + corner) * 0.70710678);
    }
    q += vec2(corner);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
}

// Premultiplied source over what is there.
vec4 over(vec4 below, vec3 color, float amount)
{
    return vec4(color * amount, amount) + below * (1.0 - amount);
}

void main()
{
    vec2 whole = surfaceSize + vec2(2.0 * margin);
    vec2 point = qt_TexCoord0 * whole - vec2(margin);
    vec2 halfSize = surfaceSize * 0.5;
    vec2 centered = point - halfSize;
    float edge = shape(centered, halfSize);
    float inside = clamp(0.5 - edge, 0.0, 1.0);
    float depth = max(-edge, 0.0);
    vec2 slope = vec2(shape(centered + vec2(0.7, 0.0), halfSize) - shape(centered - vec2(0.7, 0.0), halfSize),
                      shape(centered + vec2(0.0, 0.7), halfSize) - shape(centered - vec2(0.0, 0.7), halfSize));
    vec2 normal = length(slope) > 1e-4 ? normalize(slope) : vec2(0.0);
    float facing = dot(normal, normalize(vec2(-0.55, -0.85)));
    float fall = clamp(point.y / max(surfaceSize.y, 1.0), 0.0, 1.0);

    vec4 color = vec4(0.0);
    // The shade under the pane, closer while it is pressed and faint under a see-through one.
    float under = shape(centered - vec2(0.0, 1.6 - press), halfSize);
    float shade = (1.0 - smoothstep(-1.0, 2.2, under)) * (1.0 - inside) * raised * glass;
    color = over(color, vec3(0.0, 0.0, 0.03), shade * mix(0.42, 0.22, lightGlass) * face.a * face.a);

    vec3 body = face.a > 0.0 ? face.rgb / face.a : vec3(0.0);
    body = mix(body, vec3(1.0), (1.0 - smoothstep(0.0, 0.5, fall)) * mix(0.13, 0.30, lightGlass) * (1.0 - press) * glass);
    body = mix(body, vec3(0.024, 0.035, 0.078), smoothstep(0.45, 1.0, fall) * mix(0.17, 0.07, lightGlass) * glass);
    color = over(color, body, face.a * inside);

    color = over(color, bright.rgb, smoothstep(0.2, 1.0, fall) * mix(0.16, 0.40, lightGlass) * chosenLight * inside);
    float reach = max(26.0, min(surfaceSize.x * 0.75, 96.0));
    float near = 1.0 - clamp(distance(point, spot) / reach, 0.0, 1.0);
    color = over(color, bright.rgb, (0.03 + mix(0.20, 0.48, lightGlass) * near * near * (3.0 - 2.0 * near))
        * hover * (1.0 - 0.45 * press) * inside);

    // The rim: bright toward the light, fainter on the far side, with a hairline round light glass.
    float rim = exp(-pow(depth / 1.15, 2.0)) * inside;
    float lit = max(facing, 0.0);
    float away = max(-facing, 0.0);
    color = over(color, mix(bright.rgb, vec3(1.0), lit), rim * glass
        * (mix(0.16, 0.30, lightGlass) + lit * mix(0.46, 0.60, lightGlass) + away * 0.14
           + 0.22 * hover + 0.18 * chosenLight) * (1.0 - 0.35 * press));
    float line = clamp(1.0 - abs(edge + 0.35) / 0.85, 0.0, 1.0);
    color = over(color, outline.rgb, line * (0.30 + 0.22 * chosenLight) * lightGlass * glass);
    float ring = clamp(1.6 - abs(depth - 2.0), 0.0, 1.0) * inside;
    color = over(color, focusColor.rgb, ring * focusLight);

    fragColor = color * qt_Opacity;
}
