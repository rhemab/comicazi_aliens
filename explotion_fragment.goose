let explosion_fragment = """
    layout(set = 3, binding = 0) uniform Explosion { vec4 info; };
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 result;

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

    float fbm(vec2 p) {
        float v = 0.0;
        float amp = 0.55;
        for (int i = 0; i < 4; i++) {
            v += amp * vnoise(p);
            p = p * 2.15 + vec2(1.7, -2.3);
            amp *= 0.5;
        }
        return v;
    }

    void main() {
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y) * 2.0;
        float t = clamp(info.y, 0.0, 1.0);
        float fiery = step(0.5, info.z);

        // rise and churn upward as the explosion burns out
        vec2 flow = p * mix(2.6, 3.4, fiery) - vec2(0.0, (1.0 - t) * mix(1.4, 2.5, fiery));
        float n1 = fbm(flow + vec2(t * 2.0, -t * 3.5));
        float n2 = fbm(flow * 1.8 - vec2(t * 2.5, t * 2.0));

        // stretch upward slightly so flames lick rather than form a flat circle
        vec2 flame_p = vec2(p.x, p.y - (1.0 - t) * 0.25 * fiery);
        float r = length(flame_p) + (n1 - 0.5) * mix(0.32, 0.52, fiery) + (n2 - 0.5) * 0.18;

        float radius = mix(0.55, 0.75, fiery) * (0.45 + 0.65 * (1.0 - t));
        float fire = clamp((1.0 - r / radius) * (0.7 + n1 * 0.9), 0.0, 1.0);
        fire = pow(fire, mix(1.4, 1.15, fiery));

        vec3 deep_red = vec3(0.75, 0.08, 0.02);
        vec3 orange = vec3(1.0, 0.36, 0.04);
        vec3 yellow = vec3(1.0, 0.82, 0.18);
        vec3 white = vec3(1.0, 0.98, 0.88);

        vec3 col = mix(deep_red, orange, smoothstep(0.08, 0.45, fire));
        col = mix(col, yellow, smoothstep(0.42, 0.78, fire));
        col = mix(col, white, smoothstep(0.75, 1.0, fire) * fiery);

        float alpha = clamp(fire * smoothstep(0.0, 0.25, t) * 1.4, 0.0, 1.0);
        result = vec4(col * (1.0 + fire * mix(0.6, 1.3, fiery)), alpha);
    }
    """;
