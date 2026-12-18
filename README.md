# BREACH ZERO

![BREACH ZERO Cover](docs/images/breach_zero_cover.png)

A 2D arcade space shooter fused with side-scrolling enemy warship boarding combat, built with **Godot 4.8** (GDScript, GL Compatibility renderer).

- **Play online:** [nusretozates.itch.io/breach-zero](https://nusretozates.itch.io/breach-zero)
- **3D companion edition:** [BREACH-ZERO-3D](https://github.com/NusretOzates/BREACH-ZERO-3D)
- **Documentation Hub:** [Architecture](docs/ARCHITECTURE.md) · [Gameplay Systems](docs/GAMEPLAY-SYSTEMS.md) · [Development & Testing](docs/DEVELOPMENT.md) · [Asset Sources](docs/ASSET-SOURCES.md) · [Türkçe Rehber](docs/README.md)

---

## Core Loop at a Glance

```mermaid
flowchart LR
    Title["Title Screen"] --> Space["Space Combat Waves"]
    Space -->|"Score Threshold"| Alarm["Boss Alarm + Intro Video"]
    Alarm --> Boss["Dreadnought Boss Fight"]
    Boss -->|"Hull Disabled"| Dock["Docking Approach"]
    Dock --> Boarding["Side-Scrolling Boarding Raid"]
    Boarding -->|"Deck Cleared"| Reward["Wreck Explosion + Upgrade Card"]
    Reward -->|"Tier Up + Next Sector"| Space
    Boarding -->|"HP = 0"| Over["Game Over"]
    Space -->|"HP = 0"| Over
    Over -->|"Play Again"| Space
```

## Highlights

- **Dual-Phase Arcade Loop:** Battle escalating space waves (drones, tanks, and mini-boss variants), defeat 5 distinct dreadnought bosses with Phase 2 rage modes and animated `.ogv` intros, then **board the disabled warship** for close-quarters katana combat.
- **6 Ship Evolution Tiers:** Progress from a single cyan laser up through twin cannons, overcharged plasma, an autonomous wingman drone, periodic EMP pulse waves, and triple-spread **Apex Overdrive**.
- **6 Permanent Upgrade Cards & Pickups:** Draft from **Piercing Shots**, **Ricochet**, **Dash Nova**, **Rocket Core**, **Overclock** (up to 3 stacks), and **Nano Repair** after each cleared deck, alongside temporary Health, Rapid Fire, and Rocket pickups.
- **Handcrafted 2-Bay Warship Decks:** 5 themed 2304px side-scrolling boarding arenas featuring 2.5D depth/normal shaders, 3-hit katana combos, dodge-cancel, Backstab/Dodge-Counter CRITs, Enemy Poise/Hyper-Armor, and Jetpack Hover Troopers.
- **Cross-Platform Ready:** Keyboard + Mouse, full Gamepad support, landscape Mobile Touch Controls (toggle desktop preview with `F9`), **English / Turkish** localization, and Web/HTML5 export with WebGL optimizations.

---

## Controls

| Action | Space Combat | Ship Boarding |
|---|---|---|
| **Move** | `WASD` / Arrows / Left Stick / D-Pad / Left Touch Stick | `A` / `D` / Left / Right / Left Stick / D-Pad / Left Touch Stick |
| **Aim & Attack** | Mouse + Hold `LMB`, or Right Stick (auto-fires) / `RT` / `RB`, or Mobile Auto-Aim + Right Touch Stick | `LMB` / `J` / Gamepad `X` / `RB` / Touch `SLASH` (3-hit katana combo) |
| **Dash / Dodge** | `Space` / `LT` / `LB` / `A` / Touch `DASH` | `Ctrl` / `B` / `LB` / Touch `DODGE` (cancels combo + CRIT window) |
| **Jump** | — | `Space` / `W` / `Up` / `A` / Touch `JUMP` (hold for height) |
| **Drop Through Platform** | — | Hold `S` / `Down` / Stick Down + Jump |
| **Pause / Resume** | `Esc` / Gamepad `Start` / Touch `II` (`B` resumes) | `Esc` / Gamepad `Start` / Touch `II` (`B` resumes) |
| **Skip Boss Intro** | `Space` / `Enter` / `Esc` / `LMB` / Tap / `A` / `B` / `Start` (after 0.45s) | — |
| **Fullscreen / Touch Preview** | `F11` (`Alt+Enter`) / `F9` | `F11` (`Alt+Enter`) / `F9` |

---

## Quickstart

### Run from Source

1. Install **Godot 4.8** (Standard GDScript build).
2. Clone this repository and open [project.godot](project.godot) in Godot.
3. Wait for initial asset import to finish, then press **F5** to launch [scenes/main.tscn](scenes/main.tscn).

### Automated Headless Regression Suite

Run the regression suite from the repository root using an isolated temporary `APPDATA` directory prefixed with `first-shooter-test-` (enforced by [tests/regressions.gd](tests/regressions.gd) so local saves stay untouched):

```powershell
$savedAppData = $env:APPDATA
$env:APPDATA = Join-Path ([System.IO.Path]::GetTempPath()) ("first-shooter-test-" + [guid]::NewGuid())
try {
    godot --headless --path . res://tests/regressions.tscn
} finally {
    $env:APPDATA = $savedAppData
}
```

### Local Web/HTML5 Preview

After exporting the `"Web"` preset to `build/web/index.html`, serve it locally with required `COOP`/`COEP`/`CORP` headers via [scripts/serve_web.py](scripts/serve_web.py):

```powershell
# Localhost (default 127.0.0.1:8080)
python scripts/serve_web.py

# LAN mobile preview with HTTPS (self-signed cert + key)
python scripts/serve_web.py 8080 cert.pem key.pem --host 0.0.0.0
```

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for full Web export, headless CLI flags, and mobile QA details.

---

## Documentation Hub

| Document | Audience & Focus |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | System architecture, Autoloads, scene/node trees, phase sequence diagram, input/camera/audio bus pipelines, physics layers, script index, and `user://` persistence |
| [docs/GAMEPLAY-SYSTEMS.md](docs/GAMEPLAY-SYSTEMS.md) | Ship Evolution Tiers 0–5, Upgrade Cards, Wave/Mini-Boss spawning, Boss Phase 2 AI & state machines, Boarding katana/CRIT mechanics, Enemy Poise/Jetpack AI, and all 5 Warship Decks |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | Regression test suite coverage, Web export & `serve_web.py`, WebGL/Mobile performance engineering, orientation lock flow, Localization (`Locale`), and GDScript 4.8 `##` docstring standard |
| [docs/ASSET-SOURCES.md](docs/ASSET-SOURCES.md) | Complete inventory and attribution for all 7 CC0 music tracks, 16 SFX, 85 PNG sprites/PBR-style maps, 3 custom shaders, 5 `.ogv` videos, and Audio Bus layout |
| [docs/README.md](docs/README.md) | Concise **Turkish** player & developer overview (*Türkçe Rehber*) |

---

## Project Layout

- `scenes/` — Godot scene files: main space arena, player, space enemies (`enemy`, `tank_enemy`, `mini_boss_enemy`), shared 5-boss scene (`boss.tscn`), 5 boarding deck arenas, boarding player/enemies, VFX, and [scenes/camera_2d.gd](scenes/camera_2d.gd)
- `scripts/` — Statically typed GDScript gameplay, boss/boarding AI, UI overlays, Autoloads (`locale_manager.gd`, `touch_controls.gd`), and [scripts/serve_web.py](scripts/serve_web.py)
- `assets/` — Space & boarding PNG sprites, normal/emission/depth/specular surface maps, 3 `.gdshader` files, 5 `.ogv` boss intro videos, 7 CC0 music tracks, and 16 SFX
- `tests/` — Automated headless regression runner ([tests/regressions.tscn](tests/regressions.tscn), [tests/regressions.gd](tests/regressions.gd))
- `docs/` — Architecture, gameplay systems, development/testing guides, asset attribution, and Turkish documentation

---

## Credits & License

- **Code:** Licensed under the [MIT License](LICENSE).
- **Audio, Visuals & Shaders:** CC0 OpenGameArt tracks/SFX plus custom sprites, surface maps, shaders, DSP-synthesized SFX, and boss intro videos — full attribution in [docs/ASSET-SOURCES.md](docs/ASSET-SOURCES.md).
