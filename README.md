# BREACH ZERO

![BREACH ZERO Cover](docs/images/breach_zero_cover.png)

A 2D arcade space shooter paired with side-scrolling enemy warship boarding combat, built with **Godot 4.8** (GDScript, GL Compatibility).

- **Play online:** [nusretozates.itch.io/breach-zero](https://nusretozates.itch.io/breach-zero)
- **3D companion edition:** [BREACH-ZERO-3D](https://github.com/NusretOzates/BREACH-ZERO-3D)
- **Türkçe dokümantasyon:** [docs/README.md](docs/README.md)

---

## Highlights

- **Dual-Phase Core Loop:** Survive escalating deep-space waves, defeat 5 distinct dreadnought bosses (each with an animated intro cutscene), then **board the disabled warship** for close-quarters side-scrolling katana combat.
- **6 Ship Evolution Tiers:** Each completed boarding raid upgrades your fighter—from a single laser up through twin cannons, overcharged plasma, an autonomous wingman drone, periodic EMP pulse waves, and triple-spread Apex Overdrive.
- **6 Permanent Upgrade Cards:** Choose from **Piercing Shots**, **Ricochet**, **Dash Nova**, **Rocket Core**, **Overclock**, and **Nano Repair** after clearing each boss deck, plus temporary in-space pickups (Health, Rapid Fire, Rockets).
- **Endless Loop Scaling:** After all 5 bosses (**The Sentinel**, **Crimson Charger**, **Hive Carrier**, **Prism Core**, **Apex Overlord**), the cycle loops with scaling boss HP and higher intensity.
- **Full Input & Localization Support:** Keyboard + Mouse, Gamepad, and landscape Mobile Touch Controls (toggle preview on desktop with `F9`), plus **English / Turkish** localization.

---

## Controls

| Action | Space Combat | Ship Boarding |
|---|---|---|
| **Move** | `WASD` / Arrow Keys / Left Stick | `A` / `D` or Left / Right / Left Stick |
| **Attack** | Aim with Mouse + Hold `LMB` (or Right Stick + `RT`) | `LMB` / `J` / Gamepad `X` (Katana Combo) |
| **Dash / Dodge** | `Space` / `LT` / `A` | `Ctrl` / `B` / `LB` |
| **Jump** | — | `Space` / `W` / Up / `A` |
| **Drop Through Platform** | — | Hold Down + Jump |
| **Pause / Fullscreen** | `Esc` / `F11` (`Alt+Enter`) | `Esc` / `F11` (`Alt+Enter`) |

---

## Running from Source

1. Install **Godot 4.8** (Standard GDScript build).
2. Clone this repository and open `project.godot` in Godot.
3. Wait for initial asset import to finish, then press **F5** to launch `scenes/main.tscn`.

### Automated Regression Suite

Run the headless regression suite from the project root (uses a temporary `APPDATA` directory so local saves stay untouched):

```powershell
$savedAppData = $env:APPDATA
$env:APPDATA = Join-Path ([System.IO.Path]::GetTempPath()) ("breach-zero-test-" + [guid]::NewGuid())
try {
    godot --headless --path . res://tests/regressions.tscn
} finally {
    $env:APPDATA = $savedAppData
}
```

---

## Project Layout

- `scenes/` — Godot scene files (space arena, player, enemies, 5 bosses, 5 boarding decks, VFX, UI)
- `scripts/` — GDScript gameplay, AI, boarding combat, audio/locale managers, touch & gamepad controls
- `assets/` — Sprites, shaders, `.ogv` boss intro videos, CC0 music and sound effects
- `tests/` — Automated headless regression tests
- `docs/` — Detailed Turkish documentation ([docs/README.md](docs/README.md)) and asset attribution ([docs/ASSET-SOURCES.md](docs/ASSET-SOURCES.md))

---

## Credits & License

- **Code:** Licensed under the [MIT License](LICENSE).
- **Audio & Music:** Third-party CC0 tracks and sound effects from OpenGameArt, plus custom synthesized SFX — full attribution in [docs/ASSET-SOURCES.md](docs/ASSET-SOURCES.md).
