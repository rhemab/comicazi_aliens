let missle_tower_fragment = """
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
    
    void main() {
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y);
        vec3 neon = vec3(1.0, 0.6, 0.1);
        vec4 c = vec4(0.0);
        float co = cos(aim.x);
        float si = sin(aim.x);
        vec2 r = vec2(co * p.x + si * p.y, -si * p.x + co * p.y);
        vec2 m = vec2(r.x, abs(r.y));
    
        // square platform
        c = paint(c, rbox(p, vec2(0.41), 0.09), vec3(0.17, 0.20, 0.17), p);
        c = light(c, rbox(abs(p) - vec2(0.33), vec2(0.025), 0.025), neon);
    
        // launcher with two pods of missiles
        c = paint(c, length(p) - 0.27, vec3(0.25, 0.29, 0.24), p);
        c = paint(c, rbox(r, vec2(0.07, 0.2), 0.02), vec3(0.36, 0.40, 0.32), p);
        c = paint(c, rbox(m - vec2(0.02, 0.2), vec2(0.22, 0.11), 0.03), vec3(0.48, 0.53, 0.40), p);
        vec2 t = vec2(m.x - 0.245, abs(m.y - 0.2) - 0.05);
        c = paint(c, length(t) - 0.034, vec3(0.85, 0.30, 0.15), p);
        c = light(c, rbox(m - vec2(-0.11, 0.2), vec2(0.012, 0.07), 0.01), neon);
        c = light(c, length(r) - 0.035, neon);

        if (aim.y > 0.001) {
        float r_flash = 0.04 + 0.05 * aim.y;
        float flash_top = length(r - vec2(0.28, 0.2)) - r_flash;
        float flash_bot = length(r - vec2(0.28, -0.2)) - r_flash;
        float flash_d = min(flash_top, flash_bot);
        c = light(c, flash_d, neon) + vec4(neon * aim.y * 0.35, 0.0);
    }
    
        result = c;
    }
    """;
