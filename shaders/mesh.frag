#version 440

// The album backdrop — amlbg's pipeline, as close as one fragment pass gets.
//
// amlbg: reverse-engineered Apple Music animated backdrops, by nurislamaibekuly
//        https://github.com/nurislamaibekuly/amlbg — AGPL-3.0-only.
//        This file is a derivative of its shaders and is licensed the same way.
//
// amlbg draws the sleeve three times into a quarter-resolution target: three
// quads at different scales and offsets, spinning at their own periods, each a
// step darker than the last. It then blurs that target with a wide gaussian and
// warps the whole blurred frame through a slowly breathing mesh. A Qt Quick
// ShaderEffect gets one fragment pass and no vertex arrays, so:
//
//   - the three quads are composed back to front here, with amlbg's matrices;
//   - the gaussian is stood in for by an 8×8 reduction of the sleeve, which is
//     about the detail amlbg leaves after its blur at this panel's size, plus
//     the soft edge on each inner quad;
//   - the mesh warp is stood in for by two fixed noise fields blended on the
//     same slow clock as amlbg's two mesh targets, applied to the screen point
//     before the quads are sampled, so the quad edges breathe with the surface.
//
// From amlbg:  f0 = [ 1.4 @120s / T(-.25,.15)·S(.7) @70s /
//                    T(.7,.7)·S(.7) as a child of f0[0] @90s ]
//              u0 = 0.0075 (scrim per instance), whiteScrim = 0.1,
//              dither = 1/255, colourGrade on, contrast 1.
// From NowPlaying:   blackScrim = 0.28 + chroma·0.36, saturation = 2.4·1.9,
//              brightness = 1.02, speed 1.35.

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
    float uShift;
    float uWarp;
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

// amlbg has two mesh targets and a warpMix that breathes between them. Two
// fixed noise fields on the same 22 s clock stand in for those two targets.
vec2 noiseField(vec2 p, vec2 seed) {
    return vec2(vnoise(p * 3.1 + seed),
                vnoise(p * 3.1 + vec2(5.2, 1.3) + seed));
}

vec2 flow(vec2 p, float t) {
    float m = 0.5 + 0.5 * sin(t * TAU / 22.0);
    return (mix(noiseField(p, vec2(0.0, 0.0)),
                noiseField(p, vec2(17.0, -9.0)), m) - 0.5) * 0.24 * uWarp;
}

// One quad: a square of `scale` at `angle`, whose centre sits at `offset`
// rotated by `offsetAngle` (amlbg's R·T·S order, so the centre orbits rather
// than sitting at a fixed screen offset). `base` is the widest layer: it is
// always painted, because the warped screen may reach past its edge and the
// outer layer is the surface, not a cut-out.
vec4 layer(vec2 ndc, float scale, float angle, float offsetAngle,
           vec2 offset, float scrim, bool base) {
    vec2 off = rot(offsetAngle) * offset;
    vec2 p = rot(-angle) * (ndc - off) / scale;
    float edge = max(abs(p.x), abs(p.y));
    if (!base && edge > 1.0) return vec4(0.0, 0.0, 0.0, 0.0);

    // The 8×8 source is the blur; sampling at the edge is clamped so the
    // reduced sleeve never wraps.
    vec2 uv = clamp(p * 0.5 + 0.5, 0.0, 1.0);
    vec3 c = mix(texture(uArtworkPrev, uv).rgb,
                 texture(uArtwork, uv).rgb,
                 uMix);

    // amlbg's rotate pass, unchanged: scrim, contrast, saturation about luma.
    c = mix(c, vec3(0.0), scrim);
    c = (c - 0.5) * uContrast + 0.5;
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c = mix(vec3(l), c, uSaturation);

    return vec4(c, base ? 1.0 : 1.0 - smoothstep(0.55, 1.0, edge));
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
    vec2 ndc = vec2((qt_TexCoord0.x - 0.5) * 2.0 * uAspect,
                    (qt_TexCoord0.y - 0.5) * 2.0);

    // The mesh pass is after the blur in amlbg: warp the screen point, then
    // sample the quads through it. Doing this before the layer matrices means
    // the quad edges move with the surface, the way amlbg's mesh moves them.
    vec2 warped = ndc + flow(ndc * 0.5 + 0.5, uTime) * 2.0;

    // amlbg's S0: the layer matrices live in a square whose unit is half the
    // larger viewport dimension. Divide the warped screen point by that
    // dimension so a 0.7 square stays a square and the 1.4 outer layer still
    // covers a landscape card.
    vec2 q = warped / max(uAspect, 1.0);

    float a0Angle = TAU * uTime / 120.0;
    float a1Angle = TAU * uTime / 70.0;
    float a2Angle = TAU * uTime / 90.0;

    // amlbg's f0, in draw order: the widest layer first, each later one
    // smaller, turned, and 0.0075 darker, so the middle of the panel is the
    // smallest turn of the sleeve. The translations orbit with the layer
    // (R·T·S); layer 2 inherits its parent's 120 s rotation but not its
    // translation.
    vec4 a0 = layer(q, 1.40, a0Angle, a0Angle,
                    vec2(0.0), uScrim, true);
    vec4 a1 = layer(q, 0.70, a1Angle, a1Angle,
                    vec2(-0.25, 0.15) * uShift, uScrim + 0.0075, false);
    vec4 a2 = layer(q, 0.70, a2Angle + a0Angle, a2Angle,
                    vec2(0.70, 0.70) * uShift, uScrim + 0.015, false);

    vec3 c = a0.rgb;
    c = mix(c, a1.rgb, a1.a);
    c = mix(c, a2.rgb, a2.a);

    c = mix(c, vec3(1.0), uWhiteScrim);
    if (uGrade > 0.5) c = grade(c);
    c *= uBrightness;
    c += dither(gl_FragCoord.xy, uDither);
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
