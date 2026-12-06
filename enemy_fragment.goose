let enemy_fragment = """
    layout(set = 3, binding = 0) uniform Enemy { vec4 aim; };
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 result;

    float rbox(vec2 p, vec2 h, float r) {
        vec2 d = abs(p) - h + r;
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
    }

    float fill(float d) {
        return 1.0 - smoothstep(-0.002, 0.002, d);
    }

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

    void main() {
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y);
        vec3 red_neon = vec3(1.0, 0.2, 0.15);
        vec4 c = vec4(0.0);

        float co = cos(aim.x);
        float si = sin(aim.x);
        vec2 r = vec2(co * p.x + si * p.y, -si * p.x + co * p.y);
        vec2 m = vec2(r.x, abs(r.y));

        c = paint(c, rbox(r, vec2(0.14, 0.09), 0.025), vec3(0.35, 0.15, 0.18), r);
        c = paint(c, rbox(m - vec2(-0.04, 0.11), vec2(0.08, 0.03), 0.01), vec3(0.55, 0.20, 0.18), r);
        c = light(c, rbox(r - vec2(0.06, 0.0), vec2(0.025, 0.045), 0.01), red_neon);

        result = c;
    }
    """;
