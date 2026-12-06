let blast_fragment = """
    layout(set = 3, binding = 0) uniform Blast { vec4 fx; };   // fx.x = progress 0..1
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 result;
    
    float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
    
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
    }
    
    void main() {
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y);
        float t = clamp(fx.x, 0.0, 1.0);
        float d = length(p);
        vec2 dir = p / max(d, 0.0001);
    
        float maxR = 0.46;                                  // the damage radius
        float grow = 1.0 - pow(1.0 - min(t * 1.6, 1.0), 3.0);   // fast start, slows down
        float fade = 1.0 - smoothstep(0.5, 1.0, t);
        float rag = 1.0 + 0.07 * (noise(dir * 3.0 + t * 2.0) - 0.5) * 2.0;   // uneven edge
        float R = maxR * grow * rag;
    
        vec3 col = vec3(0.0);
        float a = 0.0;
    
        // scorched, glowing ground: hot in the middle, red at the edge
        float inside = 1.0 - smoothstep(R - 0.015, R, d);
        float heat = noise(p * 14.0 + t * 3.0) * 0.5 + 0.5;
        vec3 fill = mix(vec3(1.0, 0.75, 0.25), vec3(0.85, 0.1, 0.05), clamp(d / maxR, 0.0, 1.0));
        fill *= 0.75 + 0.5 * heat;
        col = fill;
        a = inside * (0.25 + 0.5 * (1.0 - d / maxR)) * fade;
    
        // spokes of debris just behind the wave front
        float spokes = pow(abs(cos(atan(p.y, p.x) * 9.0 + noise(dir * 4.0) * 3.0)), 20.0);
        float band = smoothstep(R - 0.16, R - 0.01, d) * (1.0 - smoothstep(R - 0.01, R, d));
        col = mix(col, vec3(1.0, 0.85, 0.5), spokes * band);
        a = max(a, spokes * band * 0.8 * fade);
    
        // bright shockwave ring
        float ring = exp(-pow((d - R) / 0.013, 2.0)) * (1.0 - t * 0.7);
        col = mix(col, vec3(1.0, 0.95, 0.8), ring);
        a = max(a, ring);
    
        // white flash at the moment of impact
        float flash = exp(-d * 12.0) * (1.0 - smoothstep(0.0, 0.3, t));
        col = mix(col, vec3(1.0), flash);
        a = max(a, flash);
    
        // dashed outline marking the full damage radius
        float dash = step(0.5, fract(atan(p.y, p.x) * 14.0 / 6.2832));
        float outline = (1.0 - smoothstep(0.0, 0.006, abs(d - maxR))) * dash * (1.0 - fade * 0.0) * (1.0 - smoothstep(0.75, 1.0, t));
        col = mix(col, vec3(1.0, 0.3, 0.2), outline);
        a = max(a, outline * 0.7);
    
        result = vec4(col, a);
    }
    """;
