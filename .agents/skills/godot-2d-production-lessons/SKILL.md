---
name: godot-2d-production-lessons
description: >-
  Hard-won Godot 4.x 2D game development guardrails, engine gotchas, 2D shader/lighting rules,
  mobile WebGL/touch patterns, and headless regression testing workflows learned while building
  and debugging FirstShooterGame. Use whenever writing, reviewing, refactoring, or exporting
  Godot 4 2D GDScript, shaders, scenes, audio, mobile touch controls, or Web HTML5 builds.
---

# Godot 4 2D Production Lessons & Guardrails

Apply these verified rules during any Godot 4 2D feature implementation, code review, shader pass, or Web/Mobile export.

---

## 1. Godot 4 Lifecycle, Signals & Memory Guardrails

1. **`is_node_ready()` is `false` inside `_ready()`:**
   Godot only flips `is_node_ready()` to `true` *after* `_ready()` returns. Never guard a helper called from `_ready()` with `if not is_node_ready(): return` — check `@onready` node references (`if anim_sprite == null: return`) instead.
2. **Never mutate physics state inside collision callbacks:**
   Inside `body_entered` / `area_entered`, toggling `monitoring`, `monitorable`, `disabled`, or calling `add_child()` causes physics-flush errors. Always use `set_deferred(...)` and `add_child.call_deferred(...)`.
3. **Freeing and freezing sub-modes cleanly:**
   - `set_physics_process(false)` is **non-cascading** — child `Timer` nodes keep ticking! Explicitly pause child `Timer`s (`timer.paused = true`), cancel active dashes/tweens, and defer hitbox toggles in a single `set_mode_active(active: bool)` method.
   - When re-enabling collisions after dash or invincibility, explicitly re-check `hitbox.get_overlapping_bodies()` so enemies already overlapping the player still register hits.
   - Always call `queue_free()` **before** emitting `defeated` if listeners query `is_queued_for_deletion()`, and guard every `take_damage()` with `if is_queued_for_deletion(): return`.
4. **Orphan `Node`s and Autoload signals:**
   - `Node` inherits `Object` (manual memory, NOT `RefCounted`). Any duplicated/detached node held outside the tree (e.g., a boss `wreck` waiting across a sub-phase) **must** be freed in `_exit_tree()` if `not node.is_inside_tree()`.
   - Always `.disconnect()` signals connected to Autoloads (`Locale`, `TouchControls`) inside `_exit_tree()`.
   - After **every** `await`, guard with `if not is_inside_tree(): return` before touching nodes or timers.
5. **Input propagation vs polling on unpause:**
   `_input()` → `_gui_input()` → `_shortcut_input()` → `_unhandled_input()`. Consuming `Space` in an overlay's `_input()` does **not** stop `Input.is_action_just_pressed("dash")` polling on the first unpaused frame. Wait 1 `await get_tree().process_frame` and call `Input.action_release("dash")` before `get_tree().paused = false`.

---

## 2. State, Persistence, Pacing & Math Rules

1. **Always `load()` before `save()` on shared `ConfigFile`s:**
   If multiple systems share `user://settings.cfg` (e.g., `[general] language` and `[audio] music_muted`), creating a fresh `ConfigFile.new()` and saving without calling `cfg.load(path)` first wipes out all other sections.
2. **Gate debug shortcuts with `OS.is_debug_build()`:**
   Never trust an `@export var debug_fast_bosses` alone — gate with `OS.is_debug_build() and debug_fast_bosses` so an accidental Inspector toggle can never ship broken pacing in release/Web builds.
3. **Always normalize directional vectors from analog/virtual joysticks:**
   `Input.get_vector(...)` or touch joysticks can return partial-magnitude vectors (`length() < 1.0`). Normalize before multiplying by fixed speeds (`dash_direction = input_dir.normalized()`), or partial stick tilt cuts dash speed in half.
4. **Clamp progression indices before comparing against caps:**
   Before triggering an evolution/upgrade wait (e.g. `if next_boss_index > player.current_tier`), clamp first: `var target := mini(next_boss_index, max_tier); if target > player.current_tier:`. Otherwise Loop 2+ stalls on max tier.
5. **Anchor wave pacing to post-boss score deltas, not raw cumulative totals:**
   Compute `next_boss_score = score + gap` *after* awarding the boss's defeat points, and step spawn intervals by wave index instead of a steep linear score subtraction that hits the floor right after Boss 1.
6. **Guard Pause & late hazards across screen transitions:**
   - Track `_transition_active` for the *entire* fade-out → swap → fade-in lifecycle and block Pause (`ui_cancel`) during it.
   - Re-clear space hazards *after* the fade-out finishes (before instantiating the next phase) to catch late-spawned projectiles.
   - Use `Tween.TWEEN_PAUSE_STOP` on gameplay transition fades when a system blocker (like portrait orientation pause) can pause the tree mid-fade, so the fade freezes cleanly behind the prompt and resumes afterward.
7. **Key-first localization layout for indie/small teams:**
   Store translations as `key -> { "en": ..., "tr": ... }` instead of `lang -> { key: ... }` so all languages sit side-by-side per key and new keys are never missed in one language.

---

## 3. Audio Guardrails

1. **Check `stream == track and playing` BEFORE assigning `.stream`:**
   In Godot 4, reassigning `AudioStreamPlayer.stream = track` stops playback and resets to `0:00` *even when assigning the exact same stream*. Always early-return before touching `.stream`.
2. **Enable `loop=true` explicitly in `.ogg.import` / `.mp3.import`:**
   New music files default to `loop=false`. After `--import`, set `loop=true` in the `.import` file and re-import.
3. **Throttle rapid/volley enemy SFX centrally:**
   Never attach an `AudioStreamPlayer` to individual bullets in rings/spirals. Route enemy firing through one `AudioStreamPlayer` (`max_polyphony = 5–6`) with a ~`75 ms` timestamp throttle (`Time.get_ticks_msec()`).
4. **Persist mute preferences cleanly:**
   When muted, store `music_player.stream = track` without playing so unmuting immediately starts the contextually correct track without fighting `stream_paused` used by cutscenes.

---

## 4. 2D Shaders, Lighting & 4K WebGL Visual Pipeline

1. **Preserve `modulate` in `canvas_item` shaders via `vertex()`:**
   In Godot 4 `fragment()`, `COLOR` already equals `texture(TEXTURE, UV) * modulate`. Multiplying `new_rgb * COLOR.rgb` squares and darkens the sprite. Capture `varying vec4 v_modulate; void vertex() { v_modulate = COLOR; }` and output `vec4(new_rgb * v_modulate.rgb, tex.a * v_modulate.a)` so white hit-flashes work cleanly.
2. **Dark-on-dark readability (Rim Light + Combat Floor Fill):**
   - Use a subtle screen-space alpha-edge rim (`max(TEXTURE_PIXEL_SIZE, fwidth(UV))`) when dark enemies fight on dark themed decks.
   - Ceiling `PointLight2D` nodes rarely reach the combat floor (`y ≈ 500–584`). Pair balanced `CanvasModulate` (`0.76–0.82`) with dedicated low walkway fill lights so character armor colors stay crisp without losing 2.5D normal-map mood.
3. **2.5D foreground depth masks must stay outside the playable corridor:**
   Set `fg_side_margin` to `inner_wall_x / viewport_width` and `fg_floor_y_min` strictly below the player's standing feet `floor_y / viewport_height`, or characters walk behind foreground pillars.
4. **4K assets on `canvas_items` & Mobile WebGL limits:**
   - Enable `mipmaps/generate=true` and `texture_filter = 6` (`LINEAR_WITH_MIPMAPS_ANISOTROPIC`) on downscaled 4K sprites to eliminate aliasing/blurriness.
   - Keep textures `<= 4096px` (`3840x2160` native 4K UHD) for Mobile WebGL `MAX_TEXTURE_SIZE`, use Lossy WebP (`0.88`), and lazy-`load()` per-level scenes/videos instead of `preload()` to prevent mobile browser OOM reloads.
   - Use `ColorRect` (0 KB VRAM) instead of solid-color PNGs (which expand to `W * H * 4` bytes in GPU memory).
5. **Prevent UI layer collisions:**
   Keep global overlays (`Start`, `Pause`, `Game Over`, `Upgrade`, `Transitions`) on a dedicated high `CanvasLayer` (e.g. `OverlayHUD`, `layer = 10`) above per-level HUDs (`layer = 1`) and below `TouchControls` (`layer = 100`, `MOUSE_FILTER_IGNORE`).
   Remove duplicate `WorldEnvironment` nodes from embedded child scenes (create dynamically only when `get_tree().current_scene == self`).

---

## 5. Mobile Touch, Orientation & Web Export

1. **Touch detection without breaking touchscreen laptops:**
   Default touch UI to `OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")`, auto-enable on touch input, and auto-disable on real physical keyboard input (`event.device >= 0`).
2. **Never use `action_press` + `call_deferred(action_release)` for taps:**
   Low-FPS frames can miss the press before `_physics_process` runs. Use a boolean latch consumed by physics (`consume_space_dash()`, `consume_boarding_dodge()`, `consume_boarding_attack()`), and disable LMB attack when touch is active to prevent `emulate_mouse_from_touch` ghost swings.
3. **Dedicated control band + camera reframing on mobile:**
   Keep platformer touch controls in a reserved bottom band, shift/zoom the boarding camera so the playable floor sits cleanly above the controls, and track high jumps so the player is never clipped.
4. **Portrait orientation blocker must preserve existing pause state:**
   In portrait mode, show a "Turn your device" prompt, release all held touch inputs, pause active gameplay and `VideoStreamPlayer`, and remember whether the game was *already* paused so rotating back to landscape never unpauses a user-opened menu.
5. **Web HTTPS & export hygiene:**
   - Mobile browsers require a Secure Context (`https://` or `localhost`) for WebGL/WebAudio/WASM APIs — serve local LAN tests over HTTPS (`scripts/serve_web.py`).
   - Stop any local server holding `build/web/index.pck` before running `--export-release "Web"`.
   - Exclude non-runtime files in `export_presets.cfg` (`exclude_filter="*.mp4,*.py,tests/*"`). Commit `*.import` and `*.uid` in Git; ignore `.godot/` and `build/`.

---

## 6. Verification Checklist (Run Before Every Merge)

1. **Refresh class cache & re-import new assets:**
   ```powershell
   & "<GODOT_CONSOLE_EXE>" --headless --path . --import
   ```
2. **Run automated regression tests with an isolated temporary `APPDATA`** (protects real player saves):
   ```powershell
   $prevAppData = $env:APPDATA
   $env:APPDATA = Join-Path ([System.IO.Path]::GetTempPath()) ("first-shooter-test-" + [guid]::NewGuid())
   try {
       & "<GODOT_CONSOLE_EXE>" --headless --path . res://tests/regressions.tscn
   } finally {
       $env:APPDATA = $prevAppData
   }
   ```
   Verify exit code `0` and `Failures: 0`.
3. **MANDATORY Visual Screenshot QA & Fast-Forward Automated Playtesting (Never Ship Visual/Combat Changes Blind!):**
   Whenever changing level layouts, platforms, backgrounds, shaders, lighting, HUD framing, boss VFX, combat feel, or sprite scaling, **always** run real GPU-rendered Godot (without `--headless`) and inspect captured PNGs via `read_file` **before** replying to the user:
   - **Fast-Forward Real-Time Simulation:** Launch Godot with `--fixed-fps 60 --disable-vsync` so deterministic 60 FPS gameplay runs as fast as the GPU allows (e.g. 40s of live combat simulated in ~6–7s!).
   - **Frame-Exact Screenshot Capture:** Always wait for `await RenderingServer.frame_post_draw` (never just `process_frame`) before calling `root.get_texture().get_image().save_png(out_path)` so the captured frame is guaranteed freshly drawn.
   - **Programmatic Input & Playtest Bots:** Drive the real input pipeline via `Input.parse_input_event(...)` (`InputEventKey`, `InputEventMouseButton`, `InputEventScreenTouch` with distinct finger `index` IDs for multi-touch) to actually playtest boss fights, boarding combat, dodge/crit windows, and upgrades end-to-end — capturing screenshots of live combat moments (e.g., laser telegraphs, enemy windups, platform traversal, failure states) and inspecting every PNG with `read_file`.
   - **Standalone `--script` Gotcha:** Put temporary capture/playtest `extends SceneTree` scripts in scratch (never commit them), and avoid `as CustomClassName` casts inside external `--script` files (use untyped `ResourceLoader.load(path).instantiate()`).
   - **Visual QA Checklist:** Zero overlapping/stacked platforms, crisp native pixel density (no accidental background zoom-in), clean foreground occlusion seams, unmistakable VFX/telegraphs, readable HUD contrast, and **every single new animation frame (including all `idle` frames!)** inspected over an actual dark in-game background to catch enclosed white background pockets or edge halos.
   - **Transparent Sprite Generation (`image-generator` / Nano Banana 3):** The built-in `image-generator` subagent uses **Nano Banana 3**, which natively supports **transparent backgrounds (PNG)**, exact hex codes, and font faces. Always prompt `image-generator` for a **transparent background PNG** directly instead of a solid white `#FFFFFF` background (which causes `.jpg` output and enclosed white holes between limbs/weapons); still zero out RGB on `alpha == 0` pixels and visually verify every generated frame on a dark background.
4. **Check Web export cleanly (zero `ERROR` / `SCRIPT ERROR`):**
   ```powershell
   & "<GODOT_CONSOLE_EXE>" --headless --path . --export-release "Web" "build/web/index.html"
   ```
