# Development, Testing & Web/Mobile Engineering

> **TL;DR:** BREACH ZERO ships with a headless Godot 4.8 regression test suite, a single-threaded Web/HTML5 export preset paired with a COOP/COEP local dev server, targeted WebGL/VRAM optimizations, and a strict English Godot 4.8 `##` docstring standard.

---

## 1. Automated Headless Regression Suite

The automated test scene ([tests/regressions.tscn](../tests/regressions.tscn) / [tests/regressions.gd](../tests/regressions.gd)) boots `Main`, exercises core gameplay & UI invariants headlessly, and exits with code `0` on pass (`Failures: 0`) or `1` on failure.

> [!IMPORTANT]
> `tests/regressions.gd` enforces that `APPDATA` points to a temporary folder whose basename starts with **`first-shooter-test-`**, preventing automated runs from overwriting your personal `user://save.cfg` or `user://settings.cfg`.

### PowerShell Run Command (Windows)

```powershell
# 1. Refresh asset imports cleanly (recommended after pulling art/audio changes)
godot --headless --path . --import

# 2. Run headless regressions with an isolated temp APPDATA
$savedAppData = $env:APPDATA
$env:APPDATA = Join-Path ([System.IO.Path]::GetTempPath()) ("first-shooter-test-" + [guid]::NewGuid())
try {
    godot --headless --path . res://tests/regressions.tscn
} finally {
    $env:APPDATA = $savedAppData
}
```

### What `tests/regressions.gd` Verifies

| Test Group | Key Assertions |
|---|---|
| **Settings Persistence** | Changing language preserves unrelated sections and `audio/music_muted` in `user://settings.cfg` |
| **Boss Score Gaps** | Verifies release gaps (`85` / `430`) vs `debug_fast_bosses` gaps (`20` / `85`) |
| **Space Dash & Visuals** | Partial stick normalization, squash-stretch on `ShipVisual` (not physics body), scale restore |
| **Weapon Tiers & Overclock** | Tier 2 plasma visual swap, Tier 3 Wingman Drone, Tier 4 EMP, Overclock max 3 stacks & cooldown floor |
| **Godot 4.8 Platform Features** | 2D physics interpolation, `MOTION_MODE_FLOATING`, 4 Audio Buses + Master `AudioEffectHardLimiter`, zero-alloc plasma bullets, Simplex trauma shake stability, UI Theme Sounds + `offset_transform` (incl. focused `button_up` scale), Gamepad InputMap bindings |
| **UI, Pause & Input Hardening** | Gamepad `B` (`dodge`) does not open pause while `Start` pauses and `B` resumes; unpausing `PausePanel` / `UpgradePanel` releases held actions; external pause state cannot be toggled by `PausePanel`; `BossIntroOverlay` routes audio to `SFX` and disconnects Autoload signals on `_exit_tree()`; `TouchControls` ignores paused input and lazy-loads/unloads 4K rotation backdrop |
| **Space Physics, Boss VRAM & Combat Safety** | Space layer 6 (`space_player`) vs layer 7 (`space_enemy`) isolation with `monitorable = false` on all Space `Area2D`s; `Pickup` sprite-only pulse & single-collect guard; `Player.take_hit()` queues deletion before `died`; `Boss` lazy-loads `CanvasTexture`/`normal_map_tex`, isolates local-to-scene `ShaderMaterial`, and enforces `Enemy.MAX_ACTIVE_ENEMIES` on minion spawns |
| **Boarding Transitions & Pause** | Pause blocked during fades/transitions, late space projectiles cleared before boarding, both `won=true` and `won=false` flows, max-tier card flow |
| **Mobile Touch & 5 Decks** | Touch button non-overlap, portrait orientation lock & pause preservation, camera framing & horizontal scroll across all 5 decks, zero legacy platforms/spawn markers, isolated deck `ShaderMaterial`s, Jetpack `&"boarding_projectiles"` tagging/overlap aim/post-victory clear & invincibility, stale touch attack latch drain & post-death sword guard, Elite poise, Trooper stagger/windup/deletion guard, Apex contrast rim |

### Manual Gameplay Smoke Checklist

After major gameplay or visual/shader changes, verify end-to-end in a real GPU-rendered window:
**Press to Start → First Wave → Boss Alarm & Intro Video → Boss Phase 2 → Docking Approach → Ship Boarding → Upgrade Card & Tier Evolution → Game Over → Play Again** (plus `F9` desktop touch preview and Gamepad checks).

---

## 2. Web / HTML5 Export & Local Serving

### Export Configuration ([export_presets.cfg](../export_presets.cfg))

| Setting | Value | Rationale |
|---|---|---|
| **Renderer** | `gl_compatibility` (desktop & mobile) | Broad WebGL2 browser compatibility |
| **Threads / Extensions** | `thread_support = false`, `extensions_support = false` | Maximizes compatibility across mobile Safari, Chrome, and itch.io |
| **VRAM Texture Compression** | Desktop + Mobile enabled (`import_etc2_astc = true`) | Hardware-accelerated GPU texture support where available |
| **Canvas & Touch Head CSS** | `viewport-fit=cover`, `touch-action: none`, `-webkit-touch-callout: none` | Full-bleed landscape mobile play without scroll/zoom/callout interference |
| **Exclude Filters** | `*.mp4,*.py,tests/*,*.md,docs/*,.agents/*,...` | Keeps dev scripts, docs, raw videos, and tests out of `build/web/index.pck` |

### Headless CLI Export

```powershell
# Requires Godot 4.8.stable Web export templates installed
godot --headless --path . --export-release "Web" build/web/index.html
```

### Local Dev Server ([scripts/serve_web.py](../scripts/serve_web.py))

`serve_web.py` serves `build/web/` with `Cache-Control: no-cache`, `Cross-Origin-Opener-Policy: same-origin`, `Cross-Origin-Embedder-Policy: require-corp`, `Cross-Origin-Resource-Policy: same-origin`, `X-Content-Type-Options: nosniff`, and explicit MIME types (`.wasm`, `.js`, `.mjs`, `.pck`, `.ogv`, `.webp`, `.svg`, `.json`).

```powershell
# Default: localhost only (127.0.0.1:8080)
python scripts/serve_web.py

# Custom port or directory
python scripts/serve_web.py --port 8000 --dir build/web

# LAN mobile preview over HTTPS (TLS 1.2+ enforced; positional args also supported)
python scripts/serve_web.py 8080 cert.pem key.pem --host 0.0.0.0
```

> [!TIP]
> Self-signed certificates (`*.pem`, `*.key`, `*.crt`) are ignored by `.gitignore` so local mobile HTTPS test keys are never accidentally committed.

---

## 3. WebGL & Mobile Production Optimizations

```mermaid
flowchart LR
    subgraph Boot["Startup & Memory"]
        Warmup["Title-Screen WebGL Shader Warmup (3 frames)"]
        LazyBoss["Lazy Boss Texture Loading (~110 MB VRAM saved)"]
        LazyRot["Lazy Touch Rotation Backdrop (~42 MB VRAM saved)"]
    end

    subgraph Runtime["Per-Frame GPU / CPU Hygiene"]
        EarlyDiscard["Early Alpha / Frame-Mask Discard in Shaders"]
        LightCull["Boarding PointLight2D Distance Fade + Explosion Flash Cap (<=3)"]
        ZeroAlloc["Zero-Alloc Prebuilt Plasma Bullets & Cached ShaderMaterials"]
        GroupCount["get_node_count_in_group() + StringName Literals"]
    end

    Boot --> Runtime
```

### Portrait Orientation Lock Flow ([scripts/touch_controls.gd](../scripts/touch_controls.gd))

On touch devices (or `F9` desktop touch preview), rotating into portrait mode pauses gameplay safely and restores the exact prior pause state when rotated back to landscape:

```mermaid
stateDiagram-v2
    [*] --> LandscapeActive: width >= height
    LandscapeActive --> PortraitBlocked: Touch active & height > width
    PortraitBlocked --> LandscapeActive: Rotated back to width >= height

    note right of PortraitBlocked
        1. Releases all held touch/input actions
        2. Saves _paused_before_rotation
        3. Forces get_tree().paused = true
        4. Lazy-loads space_bg.png onto RotationPanel
        5. Emits orientation_block_changed(true)
           (pauses BossIntroOverlay VideoPlayer)
    end note

    note left of LandscapeActive
        Restores _paused_before_rotation,
        unloads RotationPanel backdrop texture,
        emits orientation_block_changed(false).
    end note
```

- **Safe-Area Insets:** Both `main.gd` (`get_safe_area_insets()`) and `touch_controls.gd` (`_get_safe_insets()`) scale `DisplayServer.get_display_safe_area()` into viewport coordinates so HUD labels and virtual controls clear notches and home bars.
- **Smart Input Switching:** Physical keyboard or gamepad input automatically hides virtual touch controls (unless `F9` desktop preview is toggled on).

---

## 4. Localization Workflow ([scripts/locale_manager.gd](../scripts/locale_manager.gd))

`Locale` is an Autoload using a **key-first** dictionary (`TRANSLATIONS`) where every key stores `"en"` and `"tr"` side-by-side:

```gdscript
"warning_boss": {
	"en": "WARNING: BOSS INCOMING!",
	"tr": "UYARI: BOSS GELİYOR!",
},
```

**Adding a new UI string:**
1. Add the key with both `"en"` and `"tr"` entries (and matching `%d` / `%s` format placeholders) to `TRANSLATIONS` in [scripts/locale_manager.gd](../scripts/locale_manager.gd).
2. Read it via `Locale.t("your_key")` inside your scene's `_apply_localization()` method.
3. Connect `Locale.language_changed` in `_ready()` and **always disconnect it in `_exit_tree()`** so freed nodes never leak connections to the Autoload.

---

## 5. Godot 4.8 GDScript `##` Docstring Standard

All runtime `.gd` scripts in `scripts/` and `scenes/camera_2d.gd` follow this uniform Godot 4.8 convention (compatible with Editor Help and `--gdscript-docs`):

1. **Language & Tone:** Concise **English**, present tense, 1–2 sentences max per member. Document *purpose, invariants, units/ranges, and side effects* — never restate obvious names.
2. **Script Header Order (Official 4.8):**
   ```gdscript
   class_name ExampleNode # omit if unnamed
   extends CharacterBody2D
   ## One-line summary of the script's role.
   ## Optional 1–2 line architectural note (collaborators, lifecycle, or invariants).
   ```
3. **Signals (`signal`):** Required 1-line `##` above every signal stating when it fires and what each parameter means.
4. **Exported Properties (`@export`):** Required 1-line `##` above each `@export` specifying effect and units (`px/s`, seconds, HP, ratio).
5. **Public Enums & Key Config Constants:** 1-line `##` on public `enum`s and core tuning tables (`SHIP_TIERS`, `DECK_LAYOUTS`, `BOSS_BASE_HP`, `TRANSLATIONS`).
6. **Methods:**
   - **All public methods** (no `_` prefix): Required 1–2 line `##` describing behavior, return value, and coroutine (`await`) semantics if applicable.
   - **Core private orchestrators/state machines** (e.g. `_finish_boss_defeat`, `_ai_*`, `_process_jetpack`, `_rebuild_layout`): 1-line `##` summarizing flow or invariants; skip trivial getters and 2-line signal forwarders.
7. **No Triple-Quoted Comments:** Always use `#` or `##` — never `"""..."""` (Godot 4.8 flags triple-quoted string literals with a `standalone_expression` warning).
8. **Python Tooling (`scripts/serve_web.py`):** Module docstring (CLI usage + security/header rationale) plus concise class/method docstrings and type annotations.
