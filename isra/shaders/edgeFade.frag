#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float w;
    float fadeL;
    float fadeR;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    float x = qt_TexCoord0.x * w;
    float l = fadeL > 0.0 ? smoothstep(0.0, fadeL, x) : 1.0;
    float r = fadeR > 0.0 ? smoothstep(0.0, fadeR, w - x) : 1.0;
    fragColor = texture(source, qt_TexCoord0) * (l * r * qt_Opacity);
}
