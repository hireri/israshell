#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 winSize;
    vec4 innerRect;
    vec4 innerR;
    float fillet;
    vec4 frameColor;
    vec4 outlineColor;
    vec4 p0; vec4 q0;
    vec4 p1; vec4 q1;
    vec4 p2; vec4 q2;
    vec4 p3; vec4 q3;
    vec4 p4; vec4 q4;
    vec4 p5; vec4 q5;
    vec4 pillRect; vec4 pillR;
    vec4 pillTop; vec4 pillBottom;
    float pillFillet;
};

const float MELT_EPS = 1.0;
const float FAR = 1e5;

// rect = (x1, y1, x2, y2); radii = (tl, tr, br, bl)
float sdRoundRect(vec2 p, vec4 rect, vec4 radii) {
    vec2 c = (rect.xy + rect.zw) * 0.5;
    vec2 hs = (rect.zw - rect.xy) * 0.5;
    bool right = p.x > c.x;
    bool bottom = p.y > c.y;
    float rad = right ? (bottom ? radii.z : radii.y) : (bottom ? radii.w : radii.x);
    rad = min(rad, min(hs.x, hs.y));
    vec2 q = abs(p - c) - (hs - rad);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;
}

float roundUnion(float a, float b, float r) {
    vec2 u = max(vec2(r - a, r - b), vec2(0.0));
    return max(r, min(a, b)) - length(u);
}

float panelFillet(vec4 rect) {
    return min(fillet, min((rect.z - rect.x) * 0.5, rect.w - rect.y));
}

float touchedWalls(vec2 p, vec4 r) {
    float d = FAR;
    if (r.x - innerRect.x <= MELT_EPS) d = min(d, p.x - innerRect.x);
    if (r.y - innerRect.y <= MELT_EPS) d = min(d, p.y - innerRect.y);
    if (innerRect.z - r.z <= MELT_EPS) d = min(d, innerRect.z - p.x);
    if (innerRect.w - r.w <= MELT_EPS) d = min(d, innerRect.w - p.y);
    if (r.x <= MELT_EPS) d = min(d, p.x);
    if (r.y <= MELT_EPS) d = min(d, p.y);
    if (winSize.x - r.z <= MELT_EPS) d = min(d, winSize.x - p.x);
    if (winSize.y - r.w <= MELT_EPS) d = min(d, winSize.y - p.y);
    return d;
}

float rectGap(vec4 a, vec4 b) {
    vec2 d = max(max(a.xy - b.zw, b.xy - a.zw), vec2(0.0));
    return length(d);
}

vec4 fillRadii(vec4 r, vec4 q) {
    float k = max(panelFillet(r), 1.0);
    q.x *= smoothstep(0.0, k, touchedWalls(r.xy, r));
    q.y *= smoothstep(0.0, k, touchedWalls(vec2(r.z, r.y), r));
    q.z *= smoothstep(0.0, k, touchedWalls(r.zw, r));
    q.w *= smoothstep(0.0, k, touchedWalls(vec2(r.x, r.w), r));
    return q;
}

float meltPanel(float d, float s, vec4 r, float pillSd, vec2 p) {
    if (r.z <= r.x || r.w <= r.y) return d; // unused panel
    float other = touchedWalls(p, r);
    if (rectGap(r, pillRect) <= MELT_EPS) other = min(other, pillSd);
    float k = panelFillet(r);
    float joined = (other < FAR && k > 0.0) ? roundUnion(other, s, k) : s;
    return min(d, joined);
}

void main() {
    vec2 p = qt_TexCoord0 * winSize;
    float frame = -sdRoundRect(p, innerRect, innerR);

    bool pillValid = pillRect.z > pillRect.x && pillRect.w > pillRect.y;
    float pill = pillValid ? sdRoundRect(p, pillRect, pillR) : FAR;

    float s0 = (p0.z > p0.x && p0.w > p0.y) ? sdRoundRect(p, p0, fillRadii(p0, q0)) : FAR;
    float s1 = (p1.z > p1.x && p1.w > p1.y) ? sdRoundRect(p, p1, fillRadii(p1, q1)) : FAR;
    float s2 = (p2.z > p2.x && p2.w > p2.y) ? sdRoundRect(p, p2, fillRadii(p2, q2)) : FAR;
    float s3 = (p3.z > p3.x && p3.w > p3.y) ? sdRoundRect(p, p3, fillRadii(p3, q3)) : FAR;
    float s4 = (p4.z > p4.x && p4.w > p4.y) ? sdRoundRect(p, p4, fillRadii(p4, q4)) : FAR;
    float s5 = (p5.z > p5.x && p5.w > p5.y) ? sdRoundRect(p, p5, fillRadii(p5, q5)) : FAR;

    float pillWalls = pillValid ? touchedWalls(p, pillRect) : FAR;
    float pillJoin = (pillWalls < FAR && pillFillet > 0.0)
                   ? roundUnion(pillWalls, pill, pillFillet) : pill;
    float d = min(frame, pillJoin);
    d = meltPanel(d, s0, p0, pill, p);
    d = meltPanel(d, s1, p1, pill, p);
    d = meltPanel(d, s2, p2, pill, p);
    d = meltPanel(d, s3, p3, pill, p);
    d = meltPanel(d, s4, p4, pill, p);
    d = meltPanel(d, s5, p5, pill, p);

    float rest = min(frame, min(min(s0, s1), min(min(s2, s3), min(s4, s5))));
    float t = clamp((p.y - pillRect.y) / max(pillRect.w - pillRect.y, 1.0), 0.0, 1.0);
    vec4 c = pill <= rest ? mix(pillTop, pillBottom, t) : frameColor;
    vec4 fill = c * clamp(0.5 - d, 0.0, 1.0);
    float edge = clamp(1.0 - abs(d + 0.5), 0.0, 1.0);
    vec4 outline = outlineColor * edge;
    fragColor = (outline + fill * (1.0 - outline.a)) * qt_Opacity;
}