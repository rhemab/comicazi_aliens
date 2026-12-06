let missle_fragment = """
    layout(set = 3, binding = 0) uniform Projectile { vec4 aim; };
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
        vec3 neon = vec3(1.0, 0.6, 0.1);
        vec4 c = vec4(0.0);

        float co = cos(aim.x);
        float si = sin(aim.x);
        vec2 r = vec2(co * p.x + si * p.y, -si * p.x + co * p.y);
        vec2 m = vec2(r.x, abs(r.y));

        // thruster plume
        float flame = rbox(r - vec2(-0.16, 0.0), vec2(0.08, 0.024), 0.015);
        c = light(c, flame, neon);

        // rear fins
        c = paint(c, rbox(m - vec2(-0.085, 0.045), vec2(0.035, 0.03), 0.01), vec3(0.36, 0.40, 0.32), r);

        // missile body
        c = paint(c, rbox(r, vec2(0.11, 0.032), 0.015), vec3(0.48, 0.53, 0.40), r);

        // orange warhead
        c = paint(c, rbox(r - vec2(0.105, 0.0), vec2(0.04, 0.03), 0.025), vec3(0.85, 0.30, 0.15), r);

        // glowing stripe
        c = light(c, rbox(r - vec2(0.03, 0.0), vec2(0.012, 0.028), 0.005), neon);

        result = c;
    }
    """;
