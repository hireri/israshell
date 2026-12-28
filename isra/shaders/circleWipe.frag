#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float invert;
    float pxSize;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    float d = length((qt_TexCoord0 - vec2(0.5)) * pxSize);
    float r = progress * pxSize * 0.56;
    float inside = 1.0 - smoothstep(r - 0.75, r + 0.75, d);
    float mask = mix(inside, 1.0 - inside, invert);
    fragColor = texture(source, qt_TexCoord0) * (mask * qt_Opacity);
}
