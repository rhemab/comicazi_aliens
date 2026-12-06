let tex_vertex = """
    layout(set = 1, binding = 0) uniform Place { vec4 offset; };
    layout(set = 1, binding = 1) uniform Screen { vec4 screen; };
    layout(location = 0) out vec2 uv;

    void main() {
        vec2 corners[6] = vec2[6](
            vec2(-0.5, -0.5), vec2(0.5, -0.5), vec2( 0.5, 0.5),
            vec2(-0.5, -0.5), vec2(0.5,  0.5), vec2(-0.5, 0.5));
        vec2 c = corners[gl_VertexIndex];
        uv = vec2(c.x + 0.5, 0.5 - c.y);
        vec2 shape = c * offset.z;
        shape.x *= screen.x;               // undo the stretching
        gl_Position = vec4(shape + offset.xy, 0.0, 1.0);
    }
    """;
