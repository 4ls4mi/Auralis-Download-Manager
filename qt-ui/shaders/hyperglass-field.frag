#version 440

// One pass of the separable blur that gives a HyperGlass shard its edge field. The first pass
// reads the shard's coverage from the mask; the second blurs the first pass across.
// Red: a narrow blur, for the rim a pixel or two inside the edge.
// Green: a wide blur, for the refracting band whose width follows the Edge refraction setting.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform FieldUniforms {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 texelStep;
    float bandSigma;
    float rimSigma;
    float firstPass;
} state;
layout(binding = 1) uniform sampler2D source;

vec2 fieldAt(vec2 uv)
{
    vec4 sampled = texture(source, uv);
    return state.firstPass > 0.5 ? vec2(sampled.a) : sampled.rg;
}

void main()
{
    vec2 center = fieldAt(qt_TexCoord0);
    vec2 total = center;
    vec2 weights = vec2(1.0);
    int reach = int(ceil(state.bandSigma * 3.0));
    float band = -0.5 / (state.bandSigma * state.bandSigma);
    float rim = -0.5 / (state.rimSigma * state.rimSigma);
    for (int index = 1; index <= 96; ++index) {
        if (index > reach)
            break;
        float offset = float(index);
        vec2 ahead = fieldAt(qt_TexCoord0 + state.texelStep * offset);
        vec2 behind = fieldAt(qt_TexCoord0 - state.texelStep * offset);
        vec2 weight = exp(vec2(rim, band) * offset * offset);
        total += (ahead + behind) * weight;
        weights += weight * 2.0;
    }
    fragColor = vec4(total / weights, 0.0, 1.0);
}
