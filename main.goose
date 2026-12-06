import ui;
import std;
import vec;
import gfx;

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

struct Bullet {
    pos: float4,
    hit: bool,
}

struct Enemy {
    pos:    float4,
    health: f32 = 100.0,
}

// tower upgrades shown as percentages in the ui
struct Upgrades {
    dmg:            u32,
    rng:            u32,
    rotation_speed: u32,
    missile_speed:  u32,
    fire_rate:      u32,
    aoe:            u32,
    leech:          u32,
}

struct Tower {
    health:         f32 = 100.0,
    dmg:            f32 = 30.0,
    rng:            f32 = 0.6,
    rotation_speed: f32 = 3.25,
    missile_speed:  f32 = 0.5,
    fire_rate:      f32 = 0.5,
    homing:         bool,
    aoe:            f32,
    leech:          f32,
    aim:            float4,
    flash:          f32 = 0.0,
    pod_side:       f64 = 1.0,
    fire_cooldown:  f64,
    upgrades:       Upgrades,
}

struct GameState {
    tokens:    u32,
    game_over: bool,
    paused:    bool,
    level:     u32 = 1,
}

fn main() {
    guard gfx::open("Comicazi Aliens", 800, 600, gfx::WINDOW_RESIZABLE) else {
        print(gfx::error());
        return;
    }
    defer gfx::close();

    let tower_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                               embed_shader("frag", missle_tower_fragment),
                               gfx::PipelineDesc { blend: gfx::BLEND_ALPHA });

    let missile_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                                     embed_shader("frag", missle_fragment),
                                     gfx::PipelineDesc { blend: gfx::BLEND_ALPHA });

    let enemy_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                                     embed_shader("frag", enemy_fragment),
                                     gfx::PipelineDesc { blend: gfx::BLEND_ALPHA });

    let explosion_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                                         embed_shader("frag", explosion_fragment),
                                         gfx::PipelineDesc { blend: gfx::BLEND_ALPHA });

    let blast_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                                   embed_shader("frag", blast_fragment),
                                   gfx::PipelineDesc { blend: gfx::BLEND_ALPHA });

    let range_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                                     embed_shader("frag", range_fragment),
                                     gfx::PipelineDesc { blend: gfx::BLEND_ALPHA });

    // setup
    var game_state = GameState { .. };
    var tower = Tower { .. };

    let bullets:     Bullet[>..] = [];
    let tower_scale: f32         = 0.15;

    let enemies: Enemy[>..] = [];
    var spawn_delay: f64 = 1.5;
    var spawn_timer: f64 = spawn_delay;
    var spawn_slot:  i32 = 0;
    let enemy_speed: f32 = 0.25;

    let explosions: float4[>..] = []; // { x, y, scale, life } where life goes 1.0 -> 0.0
    let blasts:     float4[>..] = []; // { x, y, scale, life } where life goes 1.0 -> 0.0

    var enemies_killed: u32 = 0;
    var spawn_seed:     u32 = 1337;

    // ui
    let ui_scale = 2.0;
    let hud = ui::create(13.0, ui_scale);
    if hud.id == 0 { abort(ui::error()); }
    var style = ui::style(hud);
    style.window.fixed_background = ui::style_item_hide();
    ui::set_style(hud, style);

    while gfx::frame() {
        let dt = gfx::delta_time();
        let size = gfx::screen_size();
        let squash = (1.0) * size.y / size.x;

        // game over
        if tower.health <= 0.0 {
            game_state.paused = true;
            game_state.game_over = true;
        }

        // level up
        let kill_target = game_state.level * 10;
        if enemies_killed >= kill_target {
            game_state.paused = true;
            game_state.level++;
            game_state.tokens++;
            enemies_killed = 0;
            spawn_delay = max(0.25, spawn_delay - 0.125);
            tower.health += 10;
        }

        // pause/restart game
        if gfx::key_pressed("Space") {
            if game_state.game_over {
                // reset game
                game_state = GameState { .. };
                tower = Tower { .. };
                bullets.clear();
                enemies.clear();
                explosions.clear();
                spawn_delay = 1.5;
                spawn_timer = spawn_delay;
                spawn_slot = 0;
                enemies_killed = 0;
            }
            else if game_state.tokens == 0 {
                game_state.paused = !game_state.paused;
            }
        }

        ui::input_from_gfx(hud);
        if ui::begin(hud, "HUD", ui::rect(0, 0, size.x / 2.0, size.y / 2.0),
                     ui::WINDOW_NO_SCROLLBAR) {
            ui::layout_row_dynamic(hud, 15.0, 1);
            ui::label(hud, str("Level: ", game_state.level), ui::TEXT_ALIGN_LEFT);
            ui::layout_row_dynamic(hud, 15.0, 1);
            ui::label(hud, str("Health: ", tower.health), ui::TEXT_ALIGN_LEFT);

            // choose upgrades
            if game_state.paused && game_state.tokens > 0 {
                ui::layout_row_dynamic(hud, 15.0, 1);
                ui::label(hud, str("Choose Upgrade:"), ui::TEXT_ALIGN_LEFT);

                let cols = 4;
                let txt_height = 30.0;

                // range
                if tower.rng < 1.0 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if ui::button_label(hud, "+30% Range") {
                        tower.upgrades.rng += 30;
                        tower.rng += tower.rng * 0.3;
                        game_state.tokens--;
                        game_state.paused = false;
                    }
                }

                // dmg
                if tower.dmg < 100.0 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if ui::button_label(hud, "+20% Damage") {
                        tower.upgrades.dmg += 20;
                        tower.dmg += tower.dmg * 0.2;
                        game_state.tokens--;
                        game_state.paused = false;
                    }
                }

                // fire rate
                if tower.upgrades.fire_rate < 60 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if ui::button_label(hud, "+20% Fire Rate") {
                        tower.upgrades.fire_rate += 20;
                        tower.fire_rate -= 0.1;
                        game_state.tokens--;
                        game_state.paused = false;
                    }
                }

                // barrel rotation speed
                if tower.rotation_speed < 10.0 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if ui::button_label(hud, "+30% Barrel Rotation Speed") {
                        tower.upgrades.rotation_speed += 30;
                        tower.rotation_speed += tower.rotation_speed * 0.3;
                        game_state.tokens--;
                        game_state.paused = false;
                    }
                }

                // missile speed
                ui::layout_row_dynamic(hud, txt_height, cols);
                if ui::button_label(hud, "+20% Missile Speed") {
                    tower.upgrades.missile_speed += 20;
                    tower.missile_speed += tower.missile_speed * 0.2;
                    game_state.tokens--;
                    game_state.paused = false;
                }

                // aoe damage
                if tower.upgrades.aoe < 60 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if ui::button_label(hud, "+20m AOE") {
                        tower.upgrades.aoe += 20;
                        tower.aoe += 0.2;
                        game_state.tokens--;
                        game_state.paused = false;
                    }
                }

                // leech
                if tower.upgrades.leech < 50 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if ui::button_label(hud, "+5% Leech") {
                        tower.upgrades.leech += 5;
                        tower.leech += 0.05;
                        game_state.tokens--;
                        game_state.paused = false;
                    }
                }

                // homing
                if !tower.homing {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if ui::button_label(hud, "Homing Missiles") {
                        tower.homing = true;
                        game_state.tokens--;
                        game_state.paused = false;
                    }
                }
            }

            let stats = str();
            if tower.upgrades.dmg > 0 {
                stats.append(str("Dmg: +", tower.upgrades.dmg, "% | "));
            }
            if tower.upgrades.rng > 0 {
                stats.append(str("Rng: +", tower.upgrades.rng, "% | "));
            }
            if tower.upgrades.fire_rate > 0 {
                stats.append(str("Fire Rate: +", tower.upgrades.fire_rate, "% | "));
            }
            if tower.upgrades.rotation_speed > 0 {
                stats.append(str("Barrel Rotation Speed: +", tower.upgrades.rotation_speed, "% | "));
            }
            if tower.upgrades.missile_speed > 0 {
                stats.append(str("Missile Speed: +", tower.upgrades.missile_speed, "% | "));
            }
            if tower.upgrades.aoe > 0 {
                stats.append(str("AOE: +", tower.upgrades.aoe, "m | "));
            }
            if tower.upgrades.leech > 0 {
                stats.append(str("Leech: +", tower.upgrades.leech, "% | "));
            }
            if tower.homing {
                stats.append("Homing");
            }

            ui::draw_text(hud, ui::rect(10.0, size.y / 2.05, size.x, 12.0), stats,
                          ui::font(hud), ui::Color { 0, 0, 0, 0 },
                          ui::Color { 255, 255, 255, 255 });

            if game_state.paused {
                let txt = if game_state.game_over {
                    "GAME OVER (press space)"
                } else {
                    "PAUSED (press space)"
                };
                ui::draw_text(hud, ui::rect(size.x / 4.25, 12.0, 280, 24), txt,
                              ui::font(hud), ui::Color { 0, 0, 0, 0 },
                              ui::Color { 255, 255, 255, 255 });
            }
        }
        ui::end(hud);

        if !game_state.paused {
            // auto shoot
            if tower.fire_cooldown > 0 {
                tower.fire_cooldown -= dt;
            }

            // find next enemy in range
            var tower_target: Enemy? = null;
            var best_dist = tower.rng;

            for &e in enemies {
                let ex = e.pos.x / squash;
                let ey = e.pos.y;
                let dist = sqrt(ex * ex + ey * ey);
                if dist < best_dist {
                    best_dist = dist;
                    tower_target .= e;
                }
            }

            if tower_target {
                let target_x = tower_target.pos.x / squash;
                let target_y = tower_target.pos.y;
                let desired = atan2(target_y, target_x);

                // wrap angle difference into [-pi, pi] so it takes the shortest turn
                var diff = desired - tower.aim.x;
                while diff > 3.14159265 { diff -= 6.2831853; }
                while diff < -3.14159265 { diff += 6.2831853; }

                let rotation_speed = (tower.rotation_speed * dt) as f32;
                if abs(diff) <= rotation_speed {
                    tower.aim.x = desired;
                } else if diff > 0.0 {
                    tower.aim.x += rotation_speed;
                } else {
                    tower.aim.x -= rotation_speed;
                }

                if tower.fire_cooldown <= 0 && abs(diff) < 0.25 {
                    let angle = tower.aim.x;
                    let co = cos(angle);
                    let si = sin(angle);
                    let pod_x = 0.245 * tower_scale;

                    for side in [-1.0, 1.0] {
                        let pod_y = side * 0.2 * tower_scale;
                        let spawn_x = (co * pod_x - si * pod_y) * squash;
                        let spawn_y = si * pod_x + co * pod_y;
                        bullets.push(Bullet { pos: float4 { spawn_x as f32, spawn_y as f32, 0.1, angle }, .. });
                    }

                    tower.flash = 1.0;
                    tower.fire_cooldown = tower.fire_rate;
                }
            }
            tower.flash = max(0.0, tower.flash - 0.12);

            // movement
            spawn_timer += dt;
            if spawn_timer >= spawn_delay {
                spawn_timer = 0;

                spawn_seed = spawn_seed * 1664525 + 1013904223;
                let r1 = (spawn_seed >> 8) / 16777216.0;

                spawn_seed = spawn_seed * 1664525 + 1013904223;
                let r2 = (spawn_seed >> 8) / 16777216.0;

                let edge_angle = r1 * 6.28318530718;
                let spawn_dist = 1.18 + r2 * 0.22;

                let ex = cos(edge_angle) * spawn_dist * squash;
                let ey = sin(edge_angle) * spawn_dist;

                let to_tower_x = -ex / squash;
                let to_tower_y = -ey;
                let dir = atan2(to_tower_y, to_tower_x);

                enemies.push(Enemy { pos: float4 { ex as f32, ey as f32, 0.12, dir as f32 }, .. });
            }

            let speed = (enemy_speed * dt) as f32;
            for &e in enemies {
                e.pos.x += cos(e.pos.w) * speed * squash;
                e.pos.y += sin(e.pos.w) * speed;
            }

            let speed = (tower.missile_speed * dt) as f32;
            let turn_speed = speed * 2.0;
            for &b in bullets {
                if tower.homing {
                    // find closest enemy
                    var target: Enemy? = null;
                    var closest_dist = 100.0;
                    for &e in enemies {
                        let dx = (e.pos.x - b.pos.x) / squash;
                        let dy = e.pos.y - b.pos.y;
                        let dist = sqrt(dx * dx + dy * dy);
                        if dist < closest_dist {
                            closest_dist = dist;
                            target .= e;
                            continue;
                        }
                    }
                    if target {
                        let dx = (target.pos.x - b.pos.x) / squash;
                        let dy = target.pos.y - b.pos.y;
                        let desired = atan2(dy, dx);

                        // shortest angular difference in [-pi, pi]
                        var diff = desired - b.pos.w;
                        while diff > 3.14159265 { diff -= 6.2831853; }
                        while diff < -3.14159265 { diff += 6.2831853; }

                        if abs(diff) <= turn_speed {
                            b.pos.w = desired;
                        } else if diff > 0.0 {
                            b.pos.w += turn_speed;
                        } else {
                            b.pos.w -= turn_speed;
                        }
                    }
                }
                b.pos.x += cos(b.pos.w) * speed * squash;
                b.pos.y += sin(b.pos.w) * speed;
            }

            // collision & cleanup
            let hit_radius:   f32 = 0.08;
            let tower_radius: f32 = 0.08;

            for bi in 0..bullets.len {
                if bullets[bi].hit { continue; }
                let bx = bullets[bi].pos.x / squash;
                let by = bullets[bi].pos.y;

                for ei in 0..enemies.len {
                    let ex = enemies[ei].pos.x / squash;
                    let ey = enemies[ei].pos.y;

                    if collision(bx, by, ex, ey, hit_radius) {
                        bullets[bi].hit = true;
                        enemies[ei].health -= tower.dmg;
                        explosions.push(float4 { enemies[ei].pos.x, enemies[ei].pos.y, 0.11, 0.65 });

                        if tower.leech > 0.0 {
                            tower.health += tower.dmg * tower.leech;
                        }

                        if tower.aoe > 0.0 {
                            // visual radius = 0.46 * size, so this matches tower.aoe
                            blasts.push(float4 { enemies[ei].pos.x, enemies[ei].pos.y, tower.aoe / 0.46, 0.0 });

                            for ej in 0..enemies.len {
                                if ej == ei { continue; }
                                if collision(ex, ey, enemies[ej].pos.x / squash, enemies[ej].pos.y, tower.aoe) {
                                    enemies[ej].health -= tower.dmg;
                                    explosions.push(float4 { enemies[ej].pos.x, enemies[ej].pos.y, 0.11, 0.65 });
                                    if tower.leech > 0.0 {
                                        tower.health += tower.dmg * tower.leech;
                                    }
                                }
                            }
                        }
                        break;   // one bullet, one hit
                    }
                }
            }

            bullets.retain() {
                abs(it.pos.x) < 1.2 && abs(it.pos.y) < 1.2 && !it.hit
            }

            enemies.retain() {
                var tower_hit = false;
                let ex = it.pos.x / squash;
                let ey = it.pos.y;
                if sqrt(ex * ex + ey * ey) < tower_radius {
                    tower_hit = true;
                    if it.health > 0.0 {
                        tower.health -= it.health;
                    }
                }

                let dead = tower_hit || it.health <= 0.0;

                if dead {
                    explosions.push(float4 { it.pos.x, it.pos.y, 0.22, 1.0 });
                    enemies_killed++;
                }

                !dead
            }

            for &exp in explosions {
                exp.w -= 0.06;
                exp.z += 0.008;
            }
            explosions.retain() { it.w > 0.0 };

            for &blast in blasts {
                blast.z += (dt as f32) * 5.0;
            }
            blasts.retain() { it.z < 1.0 };
        }

        // render
        gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
        gfx::uniforms(gfx::VERTEX, 1, float4 { squash, 0.0, 0.0, 0.0 });

        // Tower
        gfx::bind(tower_pipeline);
        gfx::uniforms(gfx::VERTEX, 0, float4 { 0.0, 0.0, tower_scale, 0.0 });
        gfx::uniforms(gfx::FRAGMENT, 0, float4 { tower.aim.x, tower.flash, 0.0, 0.0 });
        gfx::draw(6);

        // Tower Range
        let range_quad_scale = tower.rng * 2.0;
        gfx::bind(range_pipeline);
        gfx::uniforms(gfx::VERTEX, 0, float4 { 0.0, 0.0, range_quad_scale, 0.0 });
        gfx::uniforms(gfx::FRAGMENT, 0, float4 { 1.0, 0.0, 0.0, 0.0 });
        gfx::draw(6);

        // Missiles
        gfx::bind(missile_pipeline);
        for b in bullets {
            gfx::uniforms(gfx::VERTEX, 0, b.pos);
            gfx::uniforms(gfx::FRAGMENT, 0, float4 { b.pos.w, 0.0, 0.0, 0.0 });
            gfx::draw(6);
        }

        // Enemies
        gfx::bind(enemy_pipeline);
        for e in enemies {
            gfx::uniforms(gfx::VERTEX, 0, e.pos);
            gfx::uniforms(gfx::FRAGMENT, 0, float4 { e.pos.w, 0.0, 0.0, 0.0 });
            gfx::draw(6);
        }

        // blast
        for blast in blasts {
            gfx::bind(blast_pipeline);
            gfx::uniforms(gfx::FRAGMENT, 0, float4 { blast.z, 0.0, 0.0, 0.0 });
            gfx::uniforms(gfx::VERTEX, 0, float4 { blast.x, blast.y, tower.aoe, 0.0 });
            gfx::draw(6);
        }

        // Explosion
        gfx::bind(explosion_pipeline);
        for exp in explosions {
            gfx::uniforms(gfx::VERTEX, 0, float4 { exp.x, exp.y, exp.z, 0.0 });
            gfx::uniforms(gfx::FRAGMENT, 0, float4 { 0.0, exp.w, 0.0, 0.0 });
            gfx::draw(6);
        }

        gfx::end_pass();
        ui::render(hud);
    }
    ui::destroy(hud);
}

fn collision(ax: f64, ay: f64, bx: f64, by: f64, hit_radius: f64) -> bool {
    let dx = ax - bx;
    let dy = ay - by;
    dx * dx + dy * dy < hit_radius * hit_radius
}
