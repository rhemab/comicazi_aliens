let sniper_bullet_fragment = """
layout(set = 3, binding = 0) uniform Turret { vec4 aim; };
layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 result;

// distance to shapes: negative inside
float rbox(vec2 p, vec2 h, float r) {
    vec2 d = abs(p) - h + r;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

float octagon(vec2 p, float r) {
    p = abs(p);
    return max(max(p.x, p.y), (p.x + p.y) * 0.7071) - r;
}

float fill(float d) {
    return 1.0 - smoothstep(-0.002, 0.002, d);
}

// paint a shape with a dark outline and light from the top left
vec4 paint(vec4 under, float d, vec3 color, vec2 p) {
    vec3 shaded = color * (1.0 + (p.y - p.x) * 0.9);
    shaded = mix(shaded, shaded * 1.5, fill(abs(d + 0.016) - 0.004));
    under = mix(under, vec4(0.02, 0.03, 0.06, 1.0), fill(d - 0.012));
    return mix(under, vec4(shaded, 1.0), fill(d));
}

vec4 light(vec4 under, float d, vec3 neon) {
    float glow = exp(-max(d, 0.0) * 55.0) * 0.55;
    under = mix(under, vec4(neon, 1.0), glow);
    return mix(under, vec4(mix(neon, vec3(1.0), 0.35), 1.0), fill(d));
}

// triangle with its base at x = 0 (half width w) and its tip at x = h
float tri(vec2 p, float h, float w) {
    return max(-p.x, (abs(p.y) * h + p.x * w - w * h) / length(vec2(h, w)));
}

// box with cut corners
float cbox(vec2 p, vec2 h, float ch) {
    vec2 a = abs(p);
    return max(max(a.x - h.x, a.y - h.y), (a.x + a.y - (h.x + h.y - ch)) * 0.7071);
}

float sbox(vec2 p, vec2 h) {
    vec2 a = abs(p) - h;
    return max(a.x, a.y);
}

// flat bar from point a to point b
float bar(vec2 p, vec2 a, vec2 b, float w) {
    vec2 d = b - a;
    float l = length(d);
    vec2 u = d / l;
    vec2 q = p - a;
    vec2 pr = vec2(dot(q, u), dot(q, vec2(-u.y, u.x)));
    return sbox(pr - vec2(l * 0.5, 0.0), vec2(l * 0.5, w));
}

// small, soft accent light
vec4 accent(vec4 under, float d, vec3 col) {
    under = mix(under, vec4(col, 1.0), exp(-max(d, 0.0) * 90.0) * 0.3);
    return mix(under, vec4(mix(col, vec3(1.0), 0.25), 1.0), fill(d));
}

// thin dark panel line
vec4 seam(vec4 under, float d) {
    return mix(under, vec4(0.03, 0.04, 0.07, 1.0), fill(abs(d) - 0.003) * 0.8);
}

void main() {
    vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y);
    float co = cos(aim.x);
    float si = sin(aim.x);
    vec2 r = vec2(co * p.x + si * p.y, -si * p.x + co * p.y);   // r.x points along the flight
    vec2 gm = vec2(r.x, abs(r.y));
    vec4 c = vec4(0.0);
    float t = aim.y;                                            // time, for the streaking trail
    float tip = 0.4;

    // trail: a long hot streak that cools to red and thins out
    float back = 0.08 - r.x;
    float life = clamp(back / 0.58, 0.0, 1.0);
    float width = 0.05 * (1.0 - life) + 0.003;
    float streak = smoothstep(width, width * 0.4, abs(r.y)) * step(0.0, back) * (1.0 - life);
    streak *= 0.75 + 0.25 * sin(back * 70.0 - t * 90.0);
    float halo = exp(-abs(r.y) * 28.0) * step(0.0, back) * (1.0 - life) * 0.75;
    vec3 trail = mix(vec3(1.0, 0.85, 0.55), vec3(0.9, 0.12, 0.1), life);
    c = mix(c, vec4(vec3(1.0, 0.4, 0.1), 1.0), halo);
    c = mix(c, vec4(trail, 1.0), streak);
    float core = smoothstep(width * 0.4, width * 0.1, abs(r.y)) * step(0.0, back) * (1.0 - life);
    c = mix(c, vec4(1.0, 0.97, 0.9, 1.0), core);

    // shock lines sweeping back from the tip
    float line = abs(gm.y - (tip - gm.x) * 0.45) * 0.9;
    float reach = smoothstep(tip - 0.38, tip - 0.06, gm.x) * (1.0 - smoothstep(tip - 0.03, tip, gm.x));
    c = mix(c, vec4(1.0, 0.92, 0.8, 1.0), (1.0 - smoothstep(0.0, 0.009, line)) * reach * 1.0);

    // heat glow around the tip
    c = mix(c, vec4(1.0, 0.5, 0.12, 1.0), exp(-length(r - vec2(tip - 0.03, 0.0)) * 22.0) * 0.8);

    // the round: steel jacket, copper band, pointed white-hot tip
    c = paint(c, sbox(r - vec2(0.17, 0.0), vec2(0.13, 0.032)), vec3(0.52, 0.56, 0.65), p);
    c = paint(c, sbox(r - vec2(0.06, 0.0), vec2(0.014, 0.034)), vec3(0.72, 0.42, 0.18), p);
    c = paint(c, tri(r - vec2(0.3, 0.0), 0.12, 0.032), vec3(1.0, 0.82, 0.55), p);
    c = accent(c, sbox(r - vec2(0.17, 0.0), vec2(0.06, 0.005)), vec3(0.9, 0.12, 0.14));

    result = c;
}
""";
