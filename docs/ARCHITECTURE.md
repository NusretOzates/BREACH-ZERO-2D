# Architecture & Codebase Map

> **TL;DR:** BREACH ZERO runs on a single persistent root scene ([scenes/main.tscn](../scenes/main.tscn)) paired with two Autoload singletons (`Locale`, `TouchControls`). Space combat stays mounted on `Main` and toggles inactive while a dynamically instantiated `BoardingArena` takes over the camera, input mode, and music.

---

## 1. System Architecture & Autoload Map

```mermaid
flowchart TD
    subgraph Autoloads["Autoload Singletons (Always Loaded)"]
        Locale["Locale (locale_manager.gd)"]
        Touch["TouchControls (touch_controls.gd, Layer 25)"]
    end

    subgraph Persistence["Local Persistence (user://)"]
        SaveCfg["user://save.cfg (best_score)"]
        SettingsCfg["user://settings.cfg (language, music_muted, sfx_muted)"]
    end

    subgraph RootScene["Main Scene (scenes/main.tscn + scripts/main.gd)"]
        BG["BackgroundLayer (5 Sector Backdrops)"]
        Space["Space Entities (Player, Enemies, Boss, Pickups, FX)"]
        HUD["HUD CanvasLayer (Score, HP, Boss Bar, Warning)"]
        Overlay["OverlayHUD Layer 10 (Start, Pause, Upgrade, Loop, Intro, Fade)"]
        Audio["AudioStreamPlayers + Camera2D"]
    end

    subgraph DynamicBoarding["Dynamic Child Mounted Per Boss"]
        Arena["BoardingArena (1 of 5 Deck Scenes, 2304px Wide)"]
        BPlayer["BoardingPlayer (Katana + Dodge)"]
        BEnemies["BoardingEnemy (Trooper / Elite / Jetpack)"]
    end

    Locale <--> SettingsCfg
    RootScene <--> SaveCfg
    RootScene <--> SettingsCfg
    Locale -->|"language_changed"| RootScene
    Locale -->|"language_changed"| DynamicBoarding
    Locale -->|"language_changed"| Touch
    Touch -->|"move_vector / aim_vector / queues"| Space
    Touch -->|"Input actions + queues"| BPlayer
    Touch -->|"orientation_block_changed"| Overlay
    RootScene -->|"Mounts & awaits boarding_finished"| Arena
    Arena --> BPlayer
    Arena --> BEnemies
```

---

## 2. Scene & Node Trees

### Main Scene Tree (`scenes/main.tscn`)

```mermaid
flowchart LR
    Main["Main (Node2D · main.gd)"]
    Main --> BGL["BackgroundLayer (CanvasLayer -1)"]
    BGL --> BGColor["Background (ColorRect)"]
    BGL --> SBD["SpaceBackdrop (TextureRect)"]
    BGL --> SBDF["SpaceBackdropFade (TextureRect)"]

    Main --> Player["Player (CharacterBody2D · player.gd)"]
    Player --> ShipVis["ShipVisual (EngineLight, ThrusterParticles, Tier1..Tier6)"]
    Player --> PTimers["Timers (Shoot, Dash, DashCD, Invincibility, RapidFire, WideBullet)"]
    Player --> PHit["Hitbox (Area2D) + Muzzle (Marker2D)"]

    Main --> Timers["SpawnTimer + PickupSpawnTimer"]
    Main --> Cam["Camera2D (camera_2d.gd · Simplex Trauma Shake)"]
    Main --> WorldEnv["WorldEnvironment (Additive Glow/Bloom)"]

    Main --> HUD["HUD (CanvasLayer)"]
    HUD --> HUDItems["ScoreLabel, BestScoreLabel, HealthLabel, BossBarContainer, WarningLabel"]

    Main --> OHUD["OverlayHUD (CanvasLayer 10 · PROCESS_MODE_ALWAYS)"]
    OHUD --> Panels["StartPanel, PausePanel, UpgradePanel, LoopCompletePanel, GameOverPanel"]
    OHUD --> Intro["BossIntroOverlay (VideoStreamPlayer + SkipLabel)"]
    OHUD --> Fade["TransitionFade (ColorRect)"]

    Main --> AudioNodes["MusicPlayer, ExplosionSFX, HitSFX, BossAlarm, FinalBossAlarm, EnemyShootSFX"]
    Main -.->|"Spawned at runtime"| Dynamic["Enemy / Tank / MiniBoss / Boss / BoardingArena"]
```

### Boarding Arena Tree (`scenes/boarding_*.tscn`)

```mermaid
flowchart LR
    Arena["BoardingArena (Node2D · boarding_arena.gd)"]
    Arena --> BCam["Camera2D (camera_2d.gd · Clamped Follow + Touch Zoom)"]
    Arena --> BBack["Backdrop (z=-10 · OuterHull, DeckBackground + Mirror Bay 2)"]
    Arena --> BLights["CanvasModulate + PointLight2D (Bay 1 + Mirror Bay 2)"]
    Arena --> BEnv["Environment (Floor, Ceiling, Walls, Procedural Themed One-Way Platforms)"]
    Arena --> BFG["Foreground (z=10 · 2.5D Pillar Mask on Deck 1 Only)"]
    Arena --> BHUD["HUD (DeckLabel, HPLabel, HostilesLabel, StatusBanner, ControlsHint)"]
    Arena -.->|"Spawned in _ready()"| Actors["BoardingPlayer + BoardingEnemy / Elite / Jetpack"]
```

> [!NOTE]
> `Main` uses Godot's **Call Down, Signal Up** pattern: child entities (`Player`, `Boss`, `BoardingArena`, `UpgradePanel`, `BossIntroOverlay`) never mutate `Main` directly; they emit typed signals (`defeated`, `health_changed`, `boarding_finished`, `upgrade_chosen`, `intro_finished`) that `main.gd` orchestrates.

---

## 3. End-to-End Game Loop & Phase Transitions

```mermaid
sequenceDiagram
    participant Main as Main (main.gd)
    participant Space as Space Entities
    participant Intro as BossIntroOverlay
    participant Boss as Boss (boss.gd)
    participant Board as BoardingArena
    participant UI as Upgrade / Loop Modals

    Main->>Main: Start Screen (tree.paused = true, WebGL shader warmup)
    Main->>Space: Start Pressed -> unpause, TouchControls(SPACE), start timers

    loop Wave Phase
        Main->>Space: Spawn Drone / Tank / Mini-Boss (cap 36)
        Space-->>Main: enemy.defeated(pos, pts) -> update score & Nano Repair
    end

    Note over Main: score >= next_boss_score
    Main->>Main: Stop spawns, show WarningLabel, play BossAlarm / FinalBossAlarm
    alt First time facing this boss in run
        Main->>Intro: Pause tree, play_intro(.ogv)
        Intro-->>Main: intro_finished -> wait orientation + 1 frame, release dash
    end
    Main->>Boss: Instantiate & setup(index, player, 1.0 + loop * 0.5)
    Boss-->>Main: hp_changed -> update BossHPBar

    Boss-->>Main: defeated(pos, pts) -> duplicate active BossVisual as wreck
    Main->>Space: _play_boarding_approach() (docking tween + fade to black)
    Main->>Space: _set_space_mode_active(false) & clear hazards
    Main->>Board: Mount BoardingArena, camera.make_current(), TouchControls(BOARDING)
    Board-->>Main: boarding_finished(won)

    alt won == false
        Main->>Main: Fade out, free arena -> Game Over panel
    else won == true
        Main->>Space: Free arena, restore Space mode, award boss score
        Main->>Main: BossDefeatEffects.play(wreck) (4-stage explosion)
        opt Every 5th Boss (Loop Complete)
            Main->>UI: Show LoopCompletePanel & await Continue
        end
        Main->>UI: UpgradePanel.show_choices(excluded)
        UI-->>Main: upgrade_chosen(id) -> apply card, fade sector BG, evolve Ship Tier
        Main->>Space: Resume SpawnTimer for next sector
    end
```

---

## 4. Input, Camera & Audio Pipelines

```mermaid
flowchart LR
    subgraph Inputs["Input Sources"]
        KBM["Keyboard + Mouse"]
        Pad["Gamepad (Twin-Stick + D-Pad)"]
        TouchIn["Multi-Touch Screen / F9 Preview"]
    end

    subgraph InputRouting["Input Layer"]
        IMap["Godot InputMap (project.godot)"]
        TC["TouchControls Autoload (Floating Stick + Queues)"]
    end

    subgraph Consumers["Gameplay Consumers"]
        SpaceP["Player (Space)"]
        BoardP["BoardingPlayer"]
        Pause["PauseMenu (PROCESS_MODE_ALWAYS)"]
    end

    KBM --> IMap
    Pad --> IMap
    Pad -->|"Auto-hides touch UI"| TC
    TouchIn --> TC
    IMap --> SpaceP
    IMap --> BoardP
    IMap --> Pause
    TC -->|"move_vector, aim_vector, consume_space_dash()"| SpaceP
    TC -->|"Input.action_press + consume_boarding_*()"| BoardP
    TC -->|"ui_cancel action"| Pause
```

### Audio Bus Layout ([default_bus_layout.tres](../default_bus_layout.tres))

```mermaid
flowchart LR
    MusicNode["MusicPlayer (-3 dB, PROCESS_MODE_ALWAYS)"] --> MusicBus["Music Bus (0 dB)"]
    SFXNodes["Gameplay SFX + BossIntro VideoPlayer"] --> SFXBus["SFX Bus (0 dB)"]
    UINodes["Godot 4.8 Theme Sounds (Hover / Focus / Click)"] --> UIBus["UI Bus (-2 dB · gui_theme_bus)"]
    MusicBus --> Master["Master Bus + AudioEffectHardLimiter (-0.3 dB ceiling)"]
    SFXBus --> Master
    UIBus --> Master
```

- **Mute Controls:** `main.gd` persists `music_muted` and `sfx_muted` to `user://settings.cfg` and toggles `AudioServer.set_bus_mute()` on `Music` independently and on `SFX` + `UI` together.
- **Camera Shake ([scenes/camera_2d.gd](../scenes/camera_2d.gd)):** Frame-rate independent Simplex-noise trauma shake (`offset = max_offset * trauma^2 * noise`). `physics_interpolation_mode` is `OFF` so per-render-frame camera follow/shake stays crisp, and `_process()` automatically sleeps when `_trauma == 0.0`.

---

## 5. Physics Collision Layers & Interpolation

Configured in [project.godot](../project.godot): `physics/common/physics_interpolation = true`, with `MOTION_MODE_FLOATING` on all Space `CharacterBody2D` nodes and `monitorable = false` on Space `Area2D` triggers to eliminate redundant Area-Area broadphase pairs.

| Layer | Bit Value | Name (`project.godot`) | Owners / Colliders | Masks / Interacts With |
|---:|---:|---|---|---|
| **1** | `1` | `world` | Boarding floor, ceiling, walls, one-way platforms | Collided by `boarding_player`, `boarding_enemy`, jetpack bolts |
| **2** | `2` | `boarding_player` | `BoardingPlayer` body | Mask `1` (`world`); detected by `enemy_hitbox` |
| **3** | `4` | `boarding_enemy` | `BoardingEnemy` (Trooper, Elite, Jetpack) | Mask `1` (`world`); detected by `player_hitbox` |
| **4** | `8` | `player_hitbox` | `BoardingPlayer/SwordHitbox` (`Area2D`) | Mask `4` (`boarding_enemy`) |
| **5** | `16` | `enemy_hitbox` | `BoardingEnemy/AttackHitbox` & Jetpack plasma bolts | Mask `2` (`boarding_player`), bolts also mask `1` (`world`) |
| **6** | `32` | `space_player` | `Player` body (`player.tscn`) | Mask `64` (`space_enemy`); detected by `EnemyBullet` & `Pickup` |
| **7** | `64` | `space_enemy` | `Enemy`, `TankEnemy`, `MiniBossEnemy`, `Boss` | Mask `32 | 64`; detected by `Bullet`, `Rocket`, `BlastArea`, `Player/Hitbox` |

---

## 6. Persistence Contract (`user://`)

| File | Section / Keys | Owner | Write Policy |
|---|---|---|---|
| `user://save.cfg` | `[progress] best_score` | `scripts/main.gd` | Throttled every 10s during waves; force-flushed on boss clear, death, pause/focus-out, language change, and `_exit_tree()`. Load-before-save preserves unknown sections. |
| `user://settings.cfg` | `[general] language` (`"en"` / `"tr"`) | `scripts/locale_manager.gd` | Load-before-save immediately on `set_language()` so `[audio]` keys are never clobbered. |
| `user://settings.cfg` | `[audio] music_muted`, `sfx_muted` | `scripts/main.gd` | Load-before-save immediately on mute toggle so `[general]` keys are never clobbered. |

---

## 7. Complete Script & Scene Reference

| Subsystem | Script(s) | Scene(s) | Primary Responsibility |
|---|---|---|---|
| **Core Orchestrator** | [main.gd](../scripts/main.gd), [camera_2d.gd](../scenes/camera_2d.gd) | [main.tscn](../scenes/main.tscn) | Run lifecycle, wave spawning, score/best persistence, boss/boarding transitions, HUD, safe-area insets, audio buses, hit-stop/rumble, WebGL shader warmup |
| **Space Player & Weapons** | [player.gd](../scripts/player.gd), [bullet.gd](../scripts/bullet.gd), [rocket.gd](../scripts/rocket.gd), [pickup.gd](../scripts/pickup.gd) | [player.tscn](../scenes/player.tscn), [bullet.tscn](../scenes/bullet.tscn), [rocket.tscn](../scenes/rocket.tscn), [pickup.tscn](../scenes/pickup.tscn) | Movement/aiming/dash, 6 Ship Tiers, Wingman Drone, EMP Pulse, Piercing/Ricochet bullets, AoE rockets, temporary pickups, Upgrade Card effects |
| **Space Enemies & Bosses** | [enemy.gd](../scripts/enemy.gd), [mini_boss_enemy.gd](../scripts/mini_boss_enemy.gd), [boss.gd](../scripts/boss.gd), [enemy_bullet.gd](../scripts/enemy_bullet.gd) | [enemy.tscn](../scenes/enemy.tscn), [tank_enemy.tscn](../scenes/tank_enemy.tscn), [mini_boss_enemy.tscn](../scenes/mini_boss_enemy.tscn), [boss.tscn](../scenes/boss.tscn), [enemy_bullet.tscn](../scenes/enemy_bullet.tscn) | Chaser drones & tanks, 4 unlocked Mini-Boss variants, 5 dreadnought Boss AIs + Phase 2 rage + lazy texture loading + sweeping lasers/blink |
| **VFX** | [explosion.gd](../scripts/explosion.gd), [boss_defeat_effects.gd](../scripts/boss_defeat_effects.gd) | [explosion.tscn](../scenes/explosion.tscn), [boss_defeat_effects.tscn](../scenes/boss_defeat_effects.tscn) | Self-freeing `CPUParticles2D` with WebGL `PointLight2D` cap (`<=3`), 4-stage choreographed boss wreck explosion |
| **Boarding Combat** | [boarding_arena.gd](../scripts/boarding_arena.gd), [boarding_player.gd](../scripts/boarding_player.gd), [boarding_enemy.gd](../scripts/boarding_enemy.gd) | [boarding_arena.tscn](../scenes/boarding_arena.tscn), [boarding_charger.tscn](../scenes/boarding_charger.tscn), [boarding_hive.tscn](../scenes/boarding_hive.tscn), [boarding_prism.tscn](../scenes/boarding_prism.tscn), [boarding_overlord.tscn](../scenes/boarding_overlord.tscn), [boarding_player.tscn](../scenes/boarding_player.tscn), [boarding_enemy.tscn](../scenes/boarding_enemy.tscn), [boarding_elite_enemy.tscn](../scenes/boarding_elite_enemy.tscn) | 2-bay 2304px themed decks, 2.5D parallax & light culling, katana 3-hit combo & CRITs, Trooper/Elite/Jetpack AI with Poise & Flank Leap |
| **UI & Autoloads** | [pause_menu.gd](../scripts/pause_menu.gd), [upgrade_panel.gd](../scripts/upgrade_panel.gd), [boss_intro_overlay.gd](../scripts/boss_intro_overlay.gd), [locale_manager.gd](../scripts/locale_manager.gd), [touch_controls.gd](../scripts/touch_controls.gd) | Mounted inside [main.tscn](../scenes/main.tscn) / Autoloads | Pause/audio/language menu, 3-card upgrade draft, 16:9 `.ogv` intro player, EN/TR localization, dual-mode virtual touch controls + portrait lock |
| **Tooling & QA** | [serve_web.py](../scripts/serve_web.py), [regressions.gd](../tests/regressions.gd) | [regressions.tscn](../tests/regressions.tscn) | Local HTTP/HTTPS COOP+COEP web server and headless automated regression suite |
