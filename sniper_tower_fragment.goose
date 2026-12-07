let sniper_tower_fragment = """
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
    p *= 1.35;   // shrinks the tower inside its quad to leave room for the flash
    vec3 red = vec3(0.9, 0.12, 0.14);
    vec4 c = vec4(0.0);
    float co = cos(aim.x);
    float si = sin(aim.x);
    vec2 r = vec2(co * p.x + si * p.y, -si * p.x + co * p.y);   // r.x points where it aims
    vec2 m = vec2(r.x, abs(r.y));
    vec2 a = abs(p);

    // platform: near-black plates
    c = paint(c, cbox(p, vec2(0.43), 0.2), vec3(0.075, 0.08, 0.105), p);
    c = paint(c, cbox(p, vec2(0.35), 0.17), vec3(0.10, 0.105, 0.135), p);
    c = accent(c, sbox(a - vec2(0.39, 0.0), vec2(0.005, 0.04)), red * 0.7);
    c = accent(c, sbox(a - vec2(0.0, 0.39), vec2(0.04, 0.005)), red * 0.7);

    // fixed mount the turret swivels on, centered on the tower
    c = paint(c, octagon(p, 0.125), vec3(0.14, 0.15, 0.19), p);
    c = seam(c, octagon(p, 0.085));

    // turret: base on the center, very long stepped muzzle that kicks back when firing
    float f = clamp(aim.y, 0.0, 1.0);          // muzzle flash: 1 when firing, fades to 0
    vec2 rs = r + vec2(0.03 * f, 0.0);         // recoil
    vec4 seamc = vec4(0.03, 0.035, 0.05, 1.0);
    c = paint(c, sbox(rs - vec2(0.17, 0.0), vec2(0.17, 0.05)), vec3(0.16, 0.17, 0.22), p);
    c = paint(c, sbox(rs - vec2(0.39, 0.0), vec2(0.09, 0.034)), vec3(0.13, 0.14, 0.18), p);
    c = mix(c, seamc, fill(sbox(rs - vec2(0.2, 0.0), vec2(0.004, 0.05))));
    c = mix(c, seamc, fill(sbox(rs - vec2(0.3, 0.0), vec2(0.004, 0.05))));
    c = mix(c, seamc, fill(sbox(rs - vec2(0.42, 0.0), vec2(0.004, 0.034))));
    c = paint(c, cbox(r, vec2(0.1, 0.065), 0.05), vec3(0.17, 0.18, 0.23), p);
    c = accent(c, sbox(r - vec2(-0.02, 0.0), vec2(0.016, 0.006)), red);
    c = accent(c, sbox(rs - vec2(0.478, 0.0), vec2(0.003, 0.02)), red * 0.8);

    // muzzle flash: a hot glow, a long forward blast and two angled side spikes
    if (f > 0.01) {
        vec2 fr = rs - vec2(0.48, 0.0);
        float glow = exp(-length(fr * vec2(0.6, 1.3)) * 13.0) * f * 0.7;
        c = mix(c, vec4(1.0, 0.55, 0.15, 1.0), glow);

        float blast = tri(fr, 0.2 * f, 0.05 * f);
        c = mix(c, vec4(1.0, 0.45, 0.1, 1.0), fill(blast - 0.012));
        c = mix(c, vec4(1.0, 0.93, 0.7, 1.0), fill(blast));

        vec2 gm = vec2(fr.x, abs(fr.y));
        vec2 dir = vec2(0.82, 0.57);
        vec2 perp = vec2(-0.57, 0.82);
        float spike = tri(vec2(dot(gm, dir), dot(gm, perp)), 0.13 * f, 0.03 * f);
        c = mix(c, vec4(1.0, 0.45, 0.1, 1.0), fill(spike - 0.01));
        c = mix(c, vec4(1.0, 0.9, 0.6, 1.0), fill(spike));
    }

    result = c;
}
""";
