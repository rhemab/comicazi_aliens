let range_fragment = """
    layout(set = 3, binding = 0) uniform Range { vec4 info; };
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 result;

    void main() {
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y) * 2.0;
        float r = length(p);
        float target_r = info.x;
        float ring = exp(-abs(r - target_r) * 120.0);
        float fill = smoothstep(target_r, target_r - 0.05, r) * 0.025;
        float opacity = 0.5;
        float alpha = clamp((ring * 0.22 + fill) * opacity, 0.0, 1.0);
        vec3 col = mix(vec3(0.25, 0.72, 0.95), vec3(0.55, 0.88, 1.0), ring);
        result = vec4(col * (0.55 + ring * 0.45), alpha);
    }
    """;
