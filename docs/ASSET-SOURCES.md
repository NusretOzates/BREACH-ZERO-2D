# Asset Sources & Inventory

> **TL;DR:** Complete attribution and file inventory for all **116 project assets** — 7 CC0 music tracks, 16 sound effects (6 CC0 + 10 synthesized), 85 2D sprites & PBR-style surface maps, 3 custom GLSL shaders, and 5 `.ogv` boss intro videos.

---

## 1. Music (7 CC0 Tracks)

All seven tracks were sourced from OpenGameArt under **CC0 (Public Domain)** and configured with `loop=true` in Godot's import settings.

| In-Game Usage | Track & Author | Project File | Source |
|---|---|---|---|
| Title Screen & Game Over | Space Adventure — MintoDog | [space_adventure_bpm140.ogg](../assets/music/space_adventure_bpm140.ogg) | [OpenGameArt (CC0)](https://opengameart.org/content/space-adventure) |
| Sectors 1–2 space waves | Brute Force — vitalezzz | [brute_force_loop.mp3](../assets/music/brute_force_loop.mp3) | [OpenGameArt (CC0)](https://opengameart.org/content/brute-force) |
| Bosses 1–4 space fights | Empacotatron — Fupi | [empacotatron_loop.ogg](../assets/music/empacotatron_loop.ogg) | [OpenGameArt (CC0)](https://opengameart.org/content/empacotatron) |
| Sectors 3–4 space waves | Fast fight / battle music — Ville Nousiainen (loop edit: XCVG) | [fight_looped.ogg](../assets/music/fight_looped.ogg) | [Looped](https://opengameart.org/content/fast-fight-battle-music-looped) · [Original](https://opengameart.org/content/fast-fight-battle-music) |
| Bosses 1–4 boarding decks | NES Shooter Music (5 Tracks, 3 Jingles) | [boarding_action.ogg](../assets/music/boarding_action.ogg) | [OpenGameArt (CC0)](https://opengameart.org/content/nes-shooter-music-5-tracks-3-jingles) |
| Sector 5 waves, Apex Overlord fight & Throne Bridge boarding | Battle Theme A — cynicmusic | [final_boss_battle.mp3](../assets/music/final_boss_battle.mp3) | [OpenGameArt (CC0)](https://opengameart.org/content/battle-theme-a) |
| Loop 2+ normal space waves (Sectors 1–4) | Boss Battle Theme — newwby | [loop_space_theme.ogg](../assets/music/loop_space_theme.ogg) | [OpenGameArt (CC0)](https://opengameart.org/content/boss-battle-theme) |

---

## 2. Sound Effects (16 Mono WAV Files)

All 16 SFX are stored as mono WAV files compressed with QOA (`compress/mode=2` in `.import`).

### Third-Party CC0 Sound Effects (6 Files)

Adapted from OpenGameArt **CC0** sci-fi packs (44.1 kHz, 16-bit, mono WAV):

| File | Usage | Source & License |
|---|---|---|
| [boss_alarm.wav](../assets/sfx/boss_alarm.wav) | Bosses 1–4 warning siren (3.4s) | **Sirens and Alarm Noise (`siren.mp3`)** — aquinn ([OpenGameArt, CC0](https://opengameart.org/content/sirens-and-alarm-noise)) |
| [final_boss_alarm.wav](../assets/sfx/final_boss_alarm.wav) | Apex Overlord final boss siren (3.5s) | **Sirens and Alarm Noise (`siren.mp3`, 22s segment)** — aquinn ([OpenGameArt, CC0](https://opengameart.org/content/sirens-and-alarm-noise)) |
| [shoot.wav](../assets/sfx/shoot.wav) | Player laser / plasma fire | **512 Sound Effects (`sfx_wpn_laser10.wav`)** — Juhani Junkala ([OpenGameArt, CC0](https://opengameart.org/content/512-sound-effects-8-bit-style)) |
| [rocket_shot.wav](../assets/sfx/rocket_shot.wav) | Player rocket launch | **512 Sound Effects (`sfx_wpn_missilelaunch.wav`)** — Juhani Junkala ([OpenGameArt, CC0](https://opengameart.org/content/512-sound-effects-8-bit-style)) |
| [enemy_shoot.wav](../assets/sfx/enemy_shoot.wav) | Boss & mini-boss projectile / laser fire | **512 Sound Effects (`sfx_wpn_laser1.wav`)** — Juhani Junkala ([OpenGameArt, CC0](https://opengameart.org/content/512-sound-effects-8-bit-style)) |
| [ship_upgrade.wav](../assets/sfx/ship_upgrade.wav) | Ship tier evolution chime | **512 Sound Effects (`sfx_sounds_powerup16.wav`)** — Juhani Junkala ([OpenGameArt, CC0](https://opengameart.org/content/512-sound-effects-8-bit-style)) |

### Custom DSP-Synthesized Sound Effects (10 Files)

Synthesized specifically for this project (covered by the repository [MIT License](../LICENSE)):

| File | Usage |
|---|---|
| [explosion.wav](../assets/sfx/explosion.wav) | Enemy, rocket, boss wreck, and boarding hostiles explosions |
| [hit.wav](../assets/sfx/hit.wav) | Player damage feedback (space & boarding) |
| [pickup.wav](../assets/sfx/pickup.wav) | In-space pickup collection & upgrade card confirmation |
| [sword_slash.wav](../assets/sfx/sword_slash.wav) | Boarding katana 3-hit combo swing (pitch-shifted per combo step) |
| [sword_hit.wav](../assets/sfx/sword_hit.wav) | Boarding katana impact & CRIT strike |
| [jump.wav](../assets/sfx/jump.wav) | Boarding hero jump |
| [land.wav](../assets/sfx/land.wav) | Boarding hero floor landing |
| [dodge.wav](../assets/sfx/dodge.wav) | Boarding hero phase-dodge dash |
| [ui_hover.wav](../assets/sfx/ui_hover.wav) | Godot 4.8 Theme Sound (`hover_sound` / `focus_sound`) on `UI` bus |
| [ui_click.wav](../assets/sfx/ui_click.wav) | Godot 4.8 Theme Sound (`pressed_sound`) on `UI` bus |

---

## 3. Audio Bus Routing ([default_bus_layout.tres](../default_bus_layout.tres))

| Bus | Send | Gain / Effect | Routed Nodes |
|---|---|---|---|
| `Master` | — | `AudioEffectHardLimiter` (`ceiling_db = -0.3`, `release = 0.08`) | Final mix safety ceiling |
| `Music` | `Master` | `0.0 dB` | `Main/MusicPlayer` (`-3.0 dB`, `PROCESS_MODE_ALWAYS`) |
| `SFX` | `Master` | `0.0 dB` | All gameplay SFX (`BossAlarm`, `FinalBossAlarm`, weapons, explosions, boarding) + `BossIntroOverlay/VideoPlayer` |
| `UI` | `Master` | `-2.0 dB` (`gui_theme_bus`) | Button hover/focus/click Theme Sounds (muted together with `SFX`) |

---

## 4. 2D Sprites, Surface Maps, Shaders & Videos

All sprites use Lossy WebP import (`compress/mode=1`) with mipmaps enabled (`mipmaps/generate=true`) and `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC` (`texture_filter = 6`). Procedural `Polygon2D` + `CPUParticles2D` nodes are used for bullets, rockets, wingman drone, jetpack bolts, and explosions.

### Sprite & Map Inventory (85 PNGs)

| Directory | Files | Contents |
|---|---:|---|
| `assets/sprites/space/` | **21** | `player_tier1..6.png` (6), `boss1..5.png` (5), `enemy_drone.png` & `enemy_tank.png` (2), `pickup_health/rapid_fire/rockets.png` (3), `space_bg*.png` sector backdrops (5) |
| `assets/sprites/maps/space/` | **10** | Per-boss `*_normal.png` (5) and `*_emission.png` (5) maps driving `boss_surface.gdshader` |
| `assets/sprites/boarding/` | **40** | Hero animations (`hero_idle1..4`, `hero_run1..4`, `hero_jump`, `hero_dodge`, `hero_attack1..2`, `hero_combo2..3`), Trooper animations (`trooper_idle`, `trooper_run1..8`, `trooper_attack`), Jetpack animations (`jetpack_hover`, `jetpack_fire`), Elite animations (`elite_idle`, `elite_run1..6`, `elite_windup`, `elite_attack`), and 5 warship deck backdrops (`warship/charger/hive/prism/overlord_deck_bg.png`) |
| `assets/sprites/maps/boarding/` | **14** | Per-deck `*_depth.png` (5), `*_normal.png` (5), and `*_specular.png` (4 — Decks 1–4) driving `boarding_deck_25d.gdshader` |

### Custom Shaders (3 `.gdshader` Files)

| Shader | Attached To | Visual Role |
|---|---|---|
| [boss_surface.gdshader](../assets/shaders/boss_surface.gdshader) | `BossVisual/Boss1..5/Sprite2D` | Normal-mapped 2D lighting, pulsing emission mask shifting to Phase 2 `rage_color`, and animated Fresnel `hit_shield` flash on damage |
| [boarding_deck_25d.gdshader](../assets/shaders/boarding_deck_25d.gdshader) | `DeckBackground` / `DeckForeground` | Depth-map parallax UV shift, interior atmospheric depth fog (preserving black space windows), normal mapping, and Deck 1 foreground pillar occlusion mask |
| [boarding_enemy_theme.gdshader](../assets/shaders/boarding_enemy_theme.gdshader) | `BoardingEnemy` / `BoardingEliteEnemy` | HSV-masked armor/plasma blade palette recoloring per warship theme (Decks 1–4) plus screen-space silhouette contrast rim (`rim_strength = 0.78`) on Deck 5 |

### Boss Intro Videos (5 `.ogv` Files)

Theora + Vorbis (`.ogv`) 16:9 cinematics played once per boss per run inside `BossIntroOverlay` (`assets/videos/`):

- [sentinel_intro.ogv](../assets/videos/sentinel_intro.ogv) — The Sentinel
- [crimson_charger_intro.ogv](../assets/videos/crimson_charger_intro.ogv) — Crimson Charger
- [hive_carrier_intro.ogv](../assets/videos/hive_carrier_intro.ogv) — Hive Carrier
- [prism_core_intro.ogv](../assets/videos/prism_core_intro.ogv) — Prism Core
- [apex_overlord_intro.ogv](../assets/videos/apex_overlord_intro.ogv) — Apex Overlord
