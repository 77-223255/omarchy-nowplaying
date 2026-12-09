#version 440

// The album backdrop — amlbg's own pipeline, numbers and all.
//
// amlbg: reverse-engineered Apple Music animated backdrops, by nurislamaibekuly
//        https://github.com/nurislamaibekuly/amlbg — AGPL-3.0-only.
//        This file is a derivative of its shaders and is licensed the same way.
//
// amlbg (the engine behind hush's NetEase skin, and behind Apple Music's
// animated backdrops) draws the sleeve three times into one target: three
// quads at different scales, spinning at their own periods, each a step
// darker than the last, then blurs the lot and grades it. A Qt Quick
// ShaderEffect gets one fragment pass and no vertex arrays, so the same three
// layers are drawn back to front here, in NDC, with the same matrices and the
// same periods. Only the mesh displacement is stood in for by a noise field,
// because the warp is a vertex-shader job there.
//
// From amlbg:  f0 = [ 1.4 / -0.25·0.7 @70s / 0.7·0.7 @90s over f0[0] @120s ]
//              u0 = 0.0075 (scrim per instance), whiteScrim = 0.1,
//              dither = 1/255, colourGrade on, contrast 1.
// From hush:   blackScrim = 0.28 + chroma·0.36, saturation = 2.4·1.9,
//              brightness = 1.02.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uTime;
    float uScrim;
    float uWhiteScrim;
    float uSaturation;
    float uBrightness;
    float uContrast;
    float uAspect;
    float uMix;
    float uGrade;
    float uDither;
};

layout(binding = 1) uniform sampler2D uArtwork;
layout(binding = 2) uniform sampler2D uArtworkPrev;

const float TAU = 6.283185307179586;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

mat2 rot(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, -s, s, c);
}

// The stand-in for amlbg's mesh vertices travelling to their next target:
// the sample point drifts on two noise fields, so the stretch between them
// moves the way a warped grid does.
vec2 flow(vec2 p, float t) {
    vec2 q;
    q.x = vnoise(p * 3.1 + vec2(t * 0.55, -t * 0.31));
    q.y = vnoise(p * 3.1 + vec2(5.2, 1.3) + vec2(-t * 0.43, t * 0.62));
    return (q - 0.5) * 0.30;
}

// One instance: a quad of `scale` at `angle`, painted where it covers.
vec4 layer(vec2 ndc, float scale, float angle, float scrim, float t) {
    vec2 p = rot(-angle) * ndc / scale;
    float edge = max(abs(p.x), abs(p.y));
    if (edge > 1.0) return vec4(0.0, 0.0, 0.0, 0.0);

    vec2 uv = p * 0.5 + 0.5;
    uv += flow(uv, t);
    // A track change dissolves on the surface, not just on the artwork.
    vec3 c = mix(texture(uArtworkPrev, clamp(uv, 0.0, 1.0)).rgb,
                 texture(uArtwork, clamp(uv, 0.0, 1.0)).rgb,
                 uMix);

    // amlbg's rotate pass, unchanged: scrim, contrast, saturation about luma.
    c = mix(c, vec3(0.0), scrim);
    c = (c - 0.5) * uContrast + 0.5;
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c = mix(vec3(l), c, uSaturation);

    // The blur that would have softened this seam.
    return vec4(c, smoothstep(1.0, 0.55, edge));
}

// amlbg's grade(), unchanged: take some chroma out of the reds and the blues
// so text can sit over warm or blue art.
float gradeWindow(float h, float centre, float halfWidth) {
    float d = abs(h - centre);
    d = mod(d, 360.0);
    d = min(d, 360.0 - d);
    return d < halfWidth ? 0.5 * (1.0 + cos(3.141592653589793 * d / halfWidth)) : 0.0;
}

vec3 grade(vec3 c) {
    float mx = max(c.r, max(c.g, c.b));
    float mn = min(c.r, min(c.g, c.b));
    float chroma = mx - mn;
    if (chroma < 1e-4 || mx < 1e-4) return c;
    float s = chroma / mx;
    float h;
    if (mx == c.r) h = mod((c.g - c.b) / chroma + 6.0, 6.0);
    else if (mx == c.g) h = (c.b - c.r) / chroma + 2.0;
    else h = (c.r - c.g) / chroma + 4.0;
    h *= 60.0;
    float wr = gradeWindow(h, 0.0, 56.0);
    float wb = gradeWindow(h, 241.0, 57.0);
    float value = mx * (1.0 - s * (0.336 * wr + 0.312 * wb));
    float sat = s * (1.0 - (1.0 - 0.828 * s) * (0.473 * wr + 0.397 * wb));
    vec3 t = (c - mn) / chroma;
    return value * (1.0 - sat * (1.0 - t));
}

float dither(vec2 position, float step) {
    vec2 p = floor(position);
    float a = fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
    float b = fract(sin(dot(p + vec2(37.0, 11.0), vec2(12.9898, 78.233))) * 43758.5453);
    return (a + b - 1.0) * step;
}

void main() {
    vec2 ndc = vec2((qt_TexCoord0.x - 0.5) * 2.0 * uAspect, (qt_TexCoord0.y - 0.5) * 2.0);

    // amlbg's f0, in draw order: the widest layer first, each later one
    // smaller, turned, and 0.0075 darker, so the middle of the panel is the
    // smallest turn of the sleeve.
    vec4 a0 = layer(ndc, 1.40, TAU * uTime / 120.0, uScrim, uTime);
    vec4 a1 = layer(ndc, 0.70, -0.25 + TAU * uTime / 70.0, uScrim + 0.0075, uTime);
    vec4 a2 = layer(ndc, 0.70, 0.70 + TAU * uTime / 120.0 + TAU * uTime / 90.0, uScrim + 0.015, uTime);

    vec3 c = a0.rgb;
    c = mix(c, a1.rgb, a1.a);
    c = mix(c, a2.rgb, a2.a);

    c = mix(c, vec3(1.0), uWhiteScrim);
    if (uGrade > 0.5) c = grade(c);
    c *= uBrightness;
    c += dither(gl_FragCoord.xy, uDither);
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
