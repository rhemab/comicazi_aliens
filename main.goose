import ui;
import std;
import vec;
import gfx;

import tex_vertex;
import range_fragment;
import blast_fragment;
import explotion_fragment;
import enemy_fragment;
import missile_fragment;
import missile_tower_fragment;
import sniper_tower_fragment;
import sniper_bullet;

struct Bullet {
    pos: float4,
    hit: bool,
    spd: f32,
    dmg: f32,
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
    speed:          u32,
    fire_rate:      u32,
    aoe:            u32,
    leech:          u32,
}

enum TowerKind {
    Missile,
    Sniper,
}

struct Tower {
    kind:           TowerKind,
    pos:            float2,
    health:         f32 = 100.0,
    dmg:            f32 = 30.0,
    rng:            f32 = 0.6,
    rotation_speed: f32 = 3.25,
    speed:          f32 = 0.5,
    fire_rate:      f32 = 0.5,
    homing:         bool,
    aoe:            f32,
    leech:          f32,
    aim:            float4,
    flash:          f32 = 0.0,
    pod_side:       f64 = 1.0,
    fire_cooldown:  f64,
    upgrades:       Upgrades,
    tower_scale:    f32 = 0.15,
}

root struct GameState {
    tokens:         u32,
    game_over:      bool,
    paused:         bool,
    level:          u32,
    spawn_delay:    f64 = 1.5,
    spawn_timer:    f64,
    spawn_slot:     i32,
    enemy_speed:    f32         = 0.25,
    explosions:     float4[>..] = [],
    blasts:         float4[>..] = [],
    enemies:        Enemy[>..],
    enemies_killed: u32 = 0,
    spawn_seed:     u32 = 1337,
    towers:         Tower[>..],
    missiles:       Bullet[>..] = [],
    bullets:        Bullet[>..] = [],
}

fn main() {
    guard gfx::open("Comicazi Aliens", 1200, 1200, gfx::WINDOW_RESIZABLE) else {
        print(gfx::error());
        return;
    }
    defer gfx::close();

    let missile_tower_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                               embed_shader("frag", missle_tower_fragment),
                               gfx::PipelineDesc { blend: gfx::BLEND_ALPHA });

    let sniper_tower_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                               embed_shader("frag", sniper_tower_fragment),
                               gfx::PipelineDesc { blend: gfx::BLEND_ALPHA });

    let sniper_bullet_pipeline = gfx::pipeline(embed_shader("vert", tex_vertex),
                                     embed_shader("frag", sniper_bullet_fragment),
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
    let game = GameState {
        towers: [Tower { .. }],
        ..
    };

    // ui
    let ui_scale = 2.0;
    let hud = ui::create(13.0, ui_scale);
    if hud.id == 0 { abort(ui::error()); }
    var style = ui::style(hud);
    style.window.fixed_background = ui::style_item_hide();
    ui::set_style(hud, style);

    // fps
    var fps = 0;
    var fps_timer = 1.0;
    var frame_count = 0;

    while gfx::frame() {
        frame_count++;
        let dt = gfx::delta_time();
        fps_timer -= dt;
        if fps_timer <= 0 {
            fps = frame_count;
            frame_count = 0;
            fps_timer = 1.0;
        }
        let size = gfx::screen_size();
        let squash = (1.0) * size.y / size.x;

        // game over
        if game.towers[0].health <= 0.0 {
            game.paused = true;
            game.game_over = true;
        }

        // level up
        let kill_target = max(10, game.level * 10);
        if game.enemies_killed >= kill_target {
            game.paused = true;
            game.level++;
            game.tokens++;
            game.enemies_killed = 0;
            game.spawn_delay = max(0.0, game.spawn_delay - 0.125);
            game.towers[0].health += 10;

            // if game.level == 10 {
            //     towers.push(new_sniper());
            // }
        }

        // pause/new game
        if gfx::key_pressed("Space") {
            if game.game_over {
                game.restart();
            }
            else if game.tokens == 0 {
                game.paused = !game.paused;
            }
        }

        if gfx::key_pressed("R") {
            if game.paused {
                game.restart();
            }
        }

        ui::input_from_gfx(hud);
        if ui::begin(hud, "HUD", ui::rect(0, 0, size.x / 2.0, size.y / 2.0),
                     ui::WINDOW_NO_SCROLLBAR) {
            ui::layout_row_dynamic(hud, 15.0, 1);
            ui::label(hud, str("FPS: ", fps), ui::TEXT_ALIGN_LEFT);
            ui::layout_row_dynamic(hud, 15.0, 1);
            ui::label(hud, str("Level: ", game.level), ui::TEXT_ALIGN_LEFT);
            ui::layout_row_dynamic(hud, 15.0, 1);
            ui::label(hud, str("Health: ", game.towers[0].health), ui::TEXT_ALIGN_LEFT);

            // choose upgrades
            if game.paused && game.tokens > 0 {
                ui::layout_row_dynamic(hud, 15.0, 1);
                ui::label(hud, str("Choose Upgrade:"), ui::TEXT_ALIGN_LEFT);

                let cols = 4;
                let txt_height = 30.0;

                // range
                if game.towers[0].rng < 1.0 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if hud.button_label("+30% Range") {
                        game.towers[0].upgrades.rng += 30;
                        game.towers[0].rng += game.towers[0].rng * 0.3;
                        game.tokens--;
                        game.paused = false;
                    }
                }

                // dmg
                if game.towers[0].dmg < 100.0 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if hud.button_label("+20% Damage") {
                        game.towers[0].upgrades.dmg += 20;
                        game.towers[0].dmg += game.towers[0].dmg * 0.2;
                        game.tokens--;
                        game.paused = false;
                    }
                }

                // fire rate
                if game.towers[0].upgrades.fire_rate < 60 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if hud.button_label("+20% Fire Rate") {
                        game.towers[0].upgrades.fire_rate += 20;
                        game.towers[0].fire_rate -= 0.1;
                        game.tokens--;
                        game.paused = false;
                    }
                }

                // barrel rotation speed
                if game.towers[0].rotation_speed < 10.0 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if hud.button_label("+30% Barrel Rotation Speed") {
                        game.towers[0].upgrades.rotation_speed += 30;
                        game.towers[0].rotation_speed += game.towers[0].rotation_speed * 0.3;
                        game.tokens--;
                        game.paused = false;
                    }
                }

                // missile speed
                if game.towers[0].upgrades.speed < 200 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if hud.button_label("+20% Missile Speed") {
                        game.towers[0].upgrades.speed += 20;
                        game.towers[0].speed += game.towers[0].speed * 0.2;
                        game.tokens--;
                        game.paused = false;
                    }
                }

                // aoe damage
                if game.towers[0].upgrades.aoe < 20 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if hud.button_label("+20m AOE") {
                        game.towers[0].upgrades.aoe += 20;
                        game.towers[0].aoe += 0.2;
                        game.tokens--;
                        game.paused = false;
                    }
                }

                // leech
                if game.towers[0].upgrades.leech < 10 {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if hud.button_label("+2% Leech") {
                        game.towers[0].upgrades.leech += 2;
                        game.towers[0].leech += 0.02;
                        game.tokens--;
                        game.paused = false;
                    }
                }

                // homing
                if !game.towers[0].homing {
                    ui::layout_row_dynamic(hud, txt_height, cols);
                    if hud.button_label("Homing Missiles") {
                        game.towers[0].homing = true;
                        game.tokens--;
                        game.paused = false;
                    }
                }
            }

            let stats = str();
            if game.towers[0].upgrades.dmg > 0 {
                stats.append(str("Dmg: +", game.towers[0].upgrades.dmg, "% | "));
            }
            if game.towers[0].upgrades.rng > 0 {
                stats.append(str("Rng: +", game.towers[0].upgrades.rng, "% | "));
            }
            if game.towers[0].upgrades.fire_rate > 0 {
                stats.append(str("Fire Rate: +", game.towers[0].upgrades.fire_rate, "% | "));
            }
            if game.towers[0].upgrades.rotation_speed > 0 {
                stats.append(str("Barrel Rotation Speed: +", game.towers[0].upgrades.rotation_speed, "% | "));
            }
            if game.towers[0].upgrades.speed > 0 {
                stats.append(str("Missile Speed: +", game.towers[0].upgrades.speed, "% | "));
            }
            if game.towers[0].upgrades.aoe > 0 {
                stats.append(str("AOE: +", game.towers[0].upgrades.aoe, "m | "));
            }
            if game.towers[0].upgrades.leech > 0 {
                stats.append(str("Leech: +", game.towers[0].upgrades.leech, "% | "));
            }
            if game.towers[0].homing {
                stats.append("Homing");
            }

            ui::draw_text(hud, ui::rect(10.0, size.y / 2.05, size.x, 12.0), stats,
                          ui::font(hud), ui::Color { 0, 0, 0, 0 },
                          ui::Color { 200, 200, 200, 200 });

            if game.paused {
                let txt = if game.game_over {
                    "GAME OVER | <r> restart"
                } else {
                    "PAUSED | <space> play | <r> restart"
                };
                ui::draw_text(hud, ui::rect(size.x / 4.25, 12.0, 280, 24), txt,
                              ui::font(hud), ui::Color { 0, 0, 0, 0 },
                              ui::Color { 255, 255, 255, 255 });
            }
        }
        ui::end(hud);

        if !game.paused {
            // find next enemy in range
            for &tower in game.towers {
                tower.fire_cooldown -= dt;

                let tower_x = tower.pos.x / squash;
                let tower_y = tower.pos.y;

                var target: Enemy? = null;
                var best_dist = tower.rng;

                for &e in game.enemies {
                    let dx = e.pos.x / squash - tower_x;
                    let dy = e.pos.y - tower_y;
                    let dist = sqrt(dx * dx + dy * dy);
                    if dist < best_dist {
                        best_dist = dist;
                        target .= e;
                    }
                }

                if target {
                    let target_x = target.pos.x / squash;
                    let target_y = target.pos.y;
                    let desired = atan2(target_y - tower_y, target_x - tower_x);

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

                    if tower.fire_cooldown <= 0 {
                        let angle = tower.aim.x;
                        var fired = false;

                        match tower.kind {
                            Missile => {
                                if angle == desired {
                                    let co = cos(angle);
                                    let si = sin(angle);
                                    let pod_x = 0.245 * tower.tower_scale;

                                    for side in [-1.0, 1.0] {
                                        let pod_y = side * 0.2 * tower.tower_scale;
                                        let spawn_x = tower.pos.x + (co * pod_x - si * pod_y) * squash;
                                        let spawn_y = tower.pos.y + si * pod_x + co * pod_y;
                                        game.missiles.push(Bullet { pos: float4 { spawn_x as f32, spawn_y as f32, 0.1, angle }, spd: tower.speed, dmg: tower.dmg, .. });
                                    }
                                    fired = true;
                                }
                            },
                            Sniper => {
                                if angle == desired {
                                    let bullet_scale = 0.2;
                                    game.bullets.push(Bullet { pos: float4 { tower.pos.x, tower.pos.y, bullet_scale, angle }, spd: tower.speed, dmg: tower.dmg, .. });
                                    fired = true;
                                }
                            },
                        }

                        if fired {
                            tower.flash = 1.0;
                            tower.fire_cooldown = tower.fire_rate;
                        }
                    }
                }
                tower.flash = max(0.0, tower.flash - 0.12);
            }

            // movement
            game.spawn_timer += dt;
            if game.spawn_timer >= game.spawn_delay {
                game.spawn_timer = 0;

                game.spawn_seed = game.spawn_seed * 1664525 + 1013904223;
                let r1 = (game.spawn_seed >> 8) / 16777216.0;

                game.spawn_seed = game.spawn_seed * 1664525 + 1013904223;
                let r2 = (game.spawn_seed >> 8) / 16777216.0;

                let edge_angle = r1 * 6.28318530718;
                let spawn_dist = 1.18 + r2 * 0.22;

                let ex = cos(edge_angle) * spawn_dist * squash;
                let ey = sin(edge_angle) * spawn_dist;

                let to_tower_x = -ex / squash;
                let to_tower_y = -ey;
                let dir = atan2(to_tower_y, to_tower_x);

                game.enemies.push(Enemy { pos: float4 { ex as f32, ey as f32, 0.12, dir as f32 }, .. });
            }

            let enemy_spd = (game.enemy_speed * dt) as f32;
            for &e in game.enemies {
                e.pos.x += cos(e.pos.w) * enemy_spd * squash;
                e.pos.y += sin(e.pos.w) * enemy_spd;
            }

            let speed = (game.towers[0].speed * dt) as f32;
            let turn_speed = speed * 2.0;
            for &b in game.missiles {
                if game.towers[0].homing {
                    // find closest enemy
                    var target: Enemy? = null;
                    var closest_dist = 100.0;
                    for &e in game.enemies {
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

            for &b in game.bullets {
                let spd = (b.spd * dt) as f32;
                b.pos.x += cos(b.pos.w) * spd * squash;
                b.pos.y += sin(b.pos.w) * spd;
            }

            // collision & cleanup
            let hit_radius:   f32 = 0.08;
            let tower_radius: f32 = 0.08;

            for bi in 0..game.missiles.len {
                if game.missiles[bi].hit { continue; }
                let bx = game.missiles[bi].pos.x / squash;
                let by = game.missiles[bi].pos.y;

                for ei in 0..game.enemies.len {
                    let ex = game.enemies[ei].pos.x / squash;
                    let ey = game.enemies[ei].pos.y;

                    if collision(bx, by, ex, ey, hit_radius) {
                        let dmg = if game.towers[0].dmg >= game.enemies[ei].health {
                            game.enemies[ei].health
                        } else {
                            game.towers[0].dmg
                        };
                        if game.towers[0].leech > 0.0 {
                            game.towers[0].health += dmg * game.towers[0].leech;
                        }

                        game.missiles[bi].hit = true;
                        game.enemies[ei].health -= game.towers[0].dmg;
                        game.explosions.push(float4 { game.enemies[ei].pos.x, game.enemies[ei].pos.y, 0.11, 0.65 });

                        if game.towers[0].aoe > 0.0 {
                            // visual radius = 0.46 * size, so this matches game.towers[0].aoe
                            game.blasts.push(float4 { game.enemies[ei].pos.x, game.enemies[ei].pos.y, game.towers[0].aoe / 0.46, 0.0 });

                            for ej in 0..game.enemies.len {
                                if ej == ei { continue; }
                                if collision(ex, ey, game.enemies[ej].pos.x / squash, game.enemies[ej].pos.y, game.towers[0].aoe) {
                                    game.enemies[ej].health -= game.towers[0].dmg;
                                    game.explosions.push(float4 { game.enemies[ej].pos.x, game.enemies[ej].pos.y, 0.11, 0.65 });
                                    if game.towers[0].leech > 0.0 {
                                        game.towers[0].health += game.towers[0].dmg * game.towers[0].leech;
                                    }
                                }
                            }
                        }
                        break;   // one bullet, one hit
                    }
                }
            }

            for bi in 0..game.bullets.len {
                if game.bullets[bi].hit { continue; }
                let bx = game.bullets[bi].pos.x / squash;
                let by = game.bullets[bi].pos.y;

                for ei in 0..game.enemies.len {
                    let ex = game.enemies[ei].pos.x / squash;
                    let ey = game.enemies[ei].pos.y;

                    if collision(bx, by, ex, ey, hit_radius) {
                        game.bullets[bi].hit = true;
                        game.enemies[ei].health -= game.bullets[bi].dmg;
                        game.explosions.push(float4 { game.enemies[ei].pos.x, game.enemies[ei].pos.y, 0.11, 0.65 });

                        break;
                    }
                }
            }

            game.missiles.retain() {
                abs(it.pos.x) < 1.2 && abs(it.pos.y) < 1.2 && !it.hit
            }

            game.bullets.retain() {
                abs(it.pos.x) < 1.2 && abs(it.pos.y) < 1.2 && !it.hit
            }

            game.enemies.retain() {
                var tower_hit = false;
                let ex = it.pos.x / squash;
                let ey = it.pos.y;
                if sqrt(ex * ex + ey * ey) < tower_radius {
                    tower_hit = true;
                    if it.health > 0.0 {
                        game.towers[0].health -= it.health;
                    }
                }

                let dead = tower_hit || it.health <= 0.0;

                if dead {
                    game.explosions.push(float4 { it.pos.x, it.pos.y, 0.22, 1.0 });
                    game.enemies_killed++;
                }

                !dead
            }

            for &exp in game.explosions {
                exp.w -= 0.06;
                exp.z += 0.008;
            }
            game.explosions.retain() { it.w > 0.0 };

            for &blast in game.blasts {
                blast.z += (dt as f32) * 5.0;
            }
            game.blasts.retain() { it.z < 1.0 };
        }

        // render
        gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
        gfx::uniforms(gfx::VERTEX, 1, float4 { squash, 0.0, 0.0, 0.0 });

        for tower in game.towers {
            match tower.kind {
                Missile => {
                    gfx::bind(missile_tower_pipeline);
                    gfx::uniforms(gfx::VERTEX, 0, float4 { tower.pos.x, tower.pos.y, tower.tower_scale, 0.0 });
                    gfx::uniforms(gfx::FRAGMENT, 0, float4 { tower.aim.x, tower.flash, 0.0, 0.0 });
                    gfx::draw(6);
                },
                Sniper => {
                    gfx::bind(sniper_tower_pipeline);
                    gfx::uniforms(gfx::VERTEX, 0, float4 { tower.pos.x, tower.pos.y, 0.2, 0.0 });
                    gfx::uniforms(gfx::FRAGMENT, 0, float4 { tower.aim.x, tower.flash, 0.0, 0.0 });
                    gfx::draw(6);
                },
            }
        }

        // Sniper Bullets
        gfx::bind(sniper_bullet_pipeline);
        for b in game.bullets {
            gfx::uniforms(gfx::VERTEX, 0, b.pos);
            gfx::uniforms(gfx::FRAGMENT, 0, float4 { b.pos.w, 0.0, 0.0, 0.0 });
            gfx::draw(6);
        }

        // Missiles
        gfx::bind(missile_pipeline);
        for b in game.missiles {
            gfx::uniforms(gfx::VERTEX, 0, b.pos);
            gfx::uniforms(gfx::FRAGMENT, 0, float4 { b.pos.w, 0.0, 0.0, 0.0 });
            gfx::draw(6);
        }

        // Enemies
        gfx::bind(enemy_pipeline);
        for e in game.enemies {
            gfx::uniforms(gfx::VERTEX, 0, e.pos);
            gfx::uniforms(gfx::FRAGMENT, 0, float4 { e.pos.w, 0.0, 0.0, 0.0 });
            gfx::draw(6);
        }

        // blast
        for blast in game.blasts {
            gfx::bind(blast_pipeline);
            gfx::uniforms(gfx::FRAGMENT, 0, float4 { blast.z, 0.0, 0.0, 0.0 });
            gfx::uniforms(gfx::VERTEX, 0, float4 { blast.x, blast.y, game.towers[0].aoe, 0.0 });
            gfx::draw(6);
        }

        // Explosion
        gfx::bind(explosion_pipeline);
        for exp in game.explosions {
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

fn new_sniper() -> Tower {
    Tower {
        kind:      TowerKind.Sniper,
        pos:       float2 { 0.5, 0.0 },
        dmg:       100.0,
        rng:       1.0,
        speed:     3.0,
        fire_rate: 1.0,
        ..
    }
}

fn restart(game: GameState&) {
    game.towers.clear();
    game.enemies.clear();
    game.missiles.clear();
    game.bullets.clear();
    game.explosions.clear();
    game.blasts.clear();

    game.towers.push(Tower { .. });
    game.spawn_delay = 1.5;
    game.spawn_timer = game.spawn_delay;
    game.spawn_slot = 0;
    game.enemy_speed = 0.25;
    game.enemies_killed = 0;
    game.paused = false;
    game.game_over = false;
    game.tokens = 0;
    game.level = 0;
}
