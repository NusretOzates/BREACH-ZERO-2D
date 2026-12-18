# Gameplay Systems & Combat Design

> **TL;DR:** Space combat builds escalating firepower across 6 Ship Tiers and 6 Permanent Upgrade Cards against 5 multi-phase bosses and 4 unlocked mini-boss variants. Defeating each boss launches a handcrafted 2304px side-scrolling boarding raid with katana combos, CRIT windows, Enemy Poise, and Jetpack shooters.

---

## 1. Space Combat Progression

### Ship Evolution Tiers (`SHIP_TIERS` in [scripts/player.gd](../scripts/player.gd))

Each of your first 5 completed boarding raids evolves your fighter by +1 tier (capping at Tier 5 / `Tier6` visual for endless loops):

| Tier | Visual | Primary Weapon | Barrel / Angles | Dmg | Speed Bonus | Shot CD Mult | Dash CD Mult | Autonomous Systems |
|---:|---|---|---|---:|---:|---:|---:|---|
| **0** | `Tier1` | Single cyan laser | Center (`0°`) | `1` | `+0` | `1.00x` | `1.00x` | — |
| **1** | `Tier2` | Twin parallel lasers | `±7.0 px` | `2 × 1` | `+15` | `0.96x` | `0.95x` | — |
| **2** | `Tier3` | Twin Overcharged Plasma (amber) | `±7.5 px` | `2 × 2` | `+30` | `0.94x` | `0.88x` | — |
| **3** | `Tier4` | Twin Overcharged Plasma | `±7.5 px` | `2 × 2` | `+48` | `0.90x` | `0.78x` | **Wingman Drone** (aimed bolt every `0.90s`) |
| **4** | `Tier5` | Twin Magenta Plasma | `±8.0 px` | `2 × 2` | `+65` | `0.86x` | `0.70x` | **Wingman Drone** (`0.80s`) + **EMP Pulse** (`3.2s`, `r=235 px`, `1` AoE dmg) |
| **5** | `Tier6` | **Apex Overdrive** Triple Spread | `-10° / 0° / +10°` | `3 × 2` | `+85` | `0.82x` | `0.62x` | **Wingman Drone** (`0.65s`) + **EMP Pulse** (`2.8s`, `r=270 px`, `2` AoE dmg) |

- **Base Space Player Stats:** `speed = 500.0` (instance override in `main.tscn`), `max_hp = 3`, `dash_speed = 1000.0`, `dash_duration = 0.155s`, base `ShootTimer = 0.15s`.
- **Cooldown Floors:** Normal shooting floors at `MIN_SHOOT_COOLDOWN = 0.085s`; during Rapid Fire it floors at `MIN_RAPID_FIRE_COOLDOWN = 0.055s`.

---

### Permanent Upgrade Cards (`scripts/upgrade_panel.gd` & `scripts/player.gd`)

After clearing a boss deck (and after the Loop Complete modal on every 5th boss), draft 1 of up to 3 randomly rolled eligible cards:

| Card ID | Title | Stack Limit | Effect |
|---|---|---|---|
| `piercing` | **Piercing Shots** | Unlimited | Standard bullets pass through `+1` additional enemy per stack |
| `ricochet` | **Ricochet** | Unlimited | Standard bullets bounce toward `+1` nearest unhit enemy per stack (checked before pierce) |
| `dash_nova` | **Dash Nova** | 1 (excluded once owned) | Starting a Space Dash emits an explosion ring dealing `2` damage within `125 px` |
| `rocket_core` | **Rocket Core** | 4 (cap `80%`) | `+20%` chance per salvo to replace all bullets in that salvo with AoE Rockets (`3` dmg, `95 px` blast) |
| `overclock` | **Overclock** | **Max 3** (`MAX_OVERCLOCK_STACKS`) | Each stack adds `+12%` fire rate (`1 / (1 + stacks * 0.12)`) and `+10%` projectile speed (capped at `1.45x`) |
| `nano_repair` | **Nano Repair** | 1 (excluded once owned) | Immediately grants `+2 HP`, then restores `+1 HP` every `20` space enemy kills |

### Temporary In-Space Pickups ([scenes/pickup.tscn](../scenes/pickup.tscn))

Spawn every `5.0s` inside the viewport (despawn after `10.0s`):

| Pickup (`Pickup.Type`) | Duration | Effect |
|---|---|---|
| `HEALTH` | Instant | Restores `+1 HP` |
| `RAPID_FIRE` | `3.0s` | Multiplies shoot cooldown by `0.68x` (floor `0.055s`) and boosts projectile speed by `1.35x` |
| `WIDE_BULLET` (Rockets) | `3.0s` | Converts every fired salvo into AoE Rockets (`3` direct + `3` blast damage within `95 px`) |

---

## 2. Space Wave Enemies & Mini-Boss Pool

`Main` caps concurrent space enemies at `MAX_SPACE_ENEMIES = 36` and tightens spawn intervals per sector (`[0.78, 0.62, 0.52, 0.45, 0.40]s`, `0.36s` on Loop 2+, floor `0.34s`).

| Enemy Type | Scene / Script | Base HP | Score | Unlock & Spawn Rule | Behavior |
|---|---|---:|---:|---|---|
| **Drone** | `enemy.tscn` / `enemy.gd` | `1` | `1` | Always active | Direct chaser; speed scales with sector & score (`+min(boss*14 + score*0.08, 110)`) |
| **Tank** | `tank_enemy.tscn` / `enemy.gd` | `2 + loop` | `2` | `15%` chance once `score >= 10` or `next_boss_index > 0` | Heavy chaser (`speed 95` + sector bonus) |
| **Mini Sentinel** | `mini_boss_enemy.tscn` | `3 + 2*loop` | `3` | Unlocked after Boss 1 | Chases + fires aimed shot every `2.6s` when on-screen |
| **Mini Charger** | `mini_boss_enemy.tscn` | `4 + 2*loop` | `4` | Unlocked after Boss 2 | Chase → `0.48s` red aim line → `470 px/s` dash → `0.85s` stun |
| **Mini Carrier** | `mini_boss_enemy.tscn` | `5 + 2*loop` | `5` | Unlocked after Boss 3 | Chases; splits into **2 fast drones** on death |
| **Mini Prism** | `mini_boss_enemy.tscn` | `6 + 2*loop` | `6` | Unlocked after Boss 4 | Rotating hull firing alternating 4-way cross bursts every `2.1s` |

> [!TIP]
> Mini-Boss spawn chance scales across `[0%, 15%, 22%, 28%, 35%]` as you defeat Bosses 1–4. **Apex Overlord (Boss 5) never enters the mini-boss wave pool** to preserve its final-boss identity.

---

## 3. Dreadnought Bosses & Phase 2 AI

### Boss Roster & Score Thresholds

First boss threshold counts from `0`; each subsequent threshold is `current_score + gap` after clearing the boarding deck. Every completed 5-boss loop adds **`+50%` base HP** (`hp_multiplier = 1.0 + loop_count * 0.5`).

| # | Boss Name | Release Gap | Debug Fast Gap | Base HP (Loop 1) | Reward Score | Phase 1 Behavior | Phase 2 Rage (`HP <= 50%`) |
|---:|---|---:|---:|---:|---:|---|---|
| **1** | **THE SENTINEL** | `85` | `20` | `70` | `25` | 3-shot fan (`1.45s`) + telegraphed sweeping laser (`4.0s` CD) | Faster chase, alternating 4/5-shot lead fans (`1.20s`), faster laser (`3.2s` CD) |
| **2** | **CRIMSON CHARGER** | `145` | `35` | `140` | `40` | Chase → lead-aim red line → **2-dash combo** dropping orthogonal wake bolts → stun | **3-dash combo**, faster chase (`1.15x`) & dash (`780 px/s`), shorter recovery |
| **3** | **HIVE CARRIER** | `200` | `50` | `220` | `55` | Strafes at mid-range, spawns 2 flanking drones (`2.5s`), fires **offset double 10-shot rings** | Faster spawns (`2.1s`) & rings (`2.3s`) + adds aimed 3-shot lead burst (`2.1s`) |
| **4** | **PRISM CORE** | `290` | `65` | `300` | `70` | 2-arm rotating spiral (reverses every `3.2s`) + **Phase-Blink teleport** (`4.8s`) with 8-shot ring burst | **4-arm spiral**, faster bullets (`300 px/s`), faster blinks (`3.7s` CD) |
| **5** | **APEX OVERLORD** | `380` | `80` | `440` | `85` | Dash combo + 5-shot lead fans during chase | Dynamic **3-Mode Phase 2 Cycle** (see state diagram below) |
| **Loop 2+** | *Cycle repeats* | `430` | `85` | `Base × (1 + 0.5*loop)` | *Same* | *Same + higher HP* | *Same + higher HP* |

*(Debug fast gaps apply only when `debug_fast_bosses = true` in debug/editor builds; default in [scenes/main.tscn](../scenes/main.tscn) is `false`.)*

### Apex Overlord Phase 2 State Machine (`scripts/boss.gd`)

```mermaid
stateDiagram-v2
    [*] --> Phase1: HP > 50%
    Phase1 --> P2: HP <= 50% (Rage Shader + Phase 2 Init)

    state "Phase 2 Dynamic 3-Mode Cycle" as P2 {
        [*] --> Mode0
        Mode0: Mode 0 - Phase-Blink + Twin Sweeping Lasers
        Mode1: Mode 1 - 3-Arm Vortex Spiral + Flanking Drones (4.2s)
        Mode2: Mode 2 - Triple Dash Combo + 8-Shot Radial Nova (4.4s)

        Mode0 --> Mode1: Laser sweep finishes
        Mode1 --> Mode2: Mode timer expires
        Mode2 --> Mode0: Timer expires (not mid-dash)
    }

    P2 --> [*]: HP = 0 (Boarding Breach)
```

---

## 4. Ship Boarding Combat

Defeating a boss triggers a ~1.9s docking approach and mounts one of 5 handcrafted **2-bay (2304px wide)** side-scrolling warship decks.

### Boarding Player Mechanics ([scripts/boarding_player.gd](../scripts/boarding_player.gd))

| Mechanic | Tuning | Details |
|---|---|---|
| **Health & Hurt Invuln** | `5 HP`, `0.60s` i-frames | Separate boarding health pool; dying during boarding ends the run |
| **Platforming Feel** | `move_speed 310`, `jump -720`, `gravity 1400` | `0.10s` Coyote Time, `0.10s` Jump Buffer, variable jump height (releasing jump cuts upward velocity by `50%`), drop through one-way platforms (`Down + Jump` while `y < 520`) |
| **3-Hit Katana Combo** | Hit 1: `2 dmg`, Hit 2: `2 dmg`, Hit 3 Finisher: `4 dmg` | `0.36s` combo link window; Hit 3 scales sword hitbox (`1.36x × 1.24x`), lunges forward (`260 px/s`), and triggers `0.060s` hit-stop + rumble |
| **Dodge & Dodge-Cancel** | `680 px/s` for `0.20s`, `0.52s` CD | Full i-frames with cyan afterimages; **cancels attack & finisher recovery** immediately |
| **CRIT System** | **`+2` bonus damage** + golden `CRIT!` popup + hit-stop | Triggered by **Backstab** (striking enemy from behind: matching `facing_dir`) OR **Dodge Counter** (first strike within `0.72s` after a dodge ends) |

### Boarding Enemy AI State Machine ([scripts/boarding_enemy.gd](../scripts/boarding_enemy.gd))

```mermaid
stateDiagram-v2
    [*] --> PATROL
    PATROL --> CHASE: Player enters aggro radius or enemy damaged

    CHASE --> WINDUP: In attack range, facing player, CD ready
    WINDUP --> ATTACK: Windup timer ends (glint telegraph + Hyper-Armor)
    ATTACK --> CHASE: Active slash window ends

    CHASE --> HURT: Hit by player (if not Poise-immune)
    HURT --> CHASE: Stagger timer ends

    note right of CHASE
        Ground AI: Flank-Slot Leap-Over,
        Platform Jump/Drop, Separation.
        Jetpack AI: Hovers at y=405..468,
        maintains 210..330px range, fires
        2-bolt aimed plasma bursts.
    end note

    note right of HURT
        Poise / Hyper-Armor:
        - Elites never stagger on basic hits
        - Normal troopers gain Hyper-Armor
          during WINDUP/ATTACK or after
          3 rapid staggers (anti-stunlock)
    end note
```

### The 5 Handcrafted Warship Decks (`DECK_LAYOUTS` in [scripts/boarding_arena.gd](../scripts/boarding_arena.gd))

Every deck is mirrored into 2 full bays (`2304px` wide) with unique non-overlapping platform layouts, enemy shader palettes (`boarding_enemy_theme.gdshader`), and escalating enemy HP (`+next_boss_index * 2` for ground troops; `max(4, 5 + bonus / 2)` for Jetpack troopers):

| Deck | Scene | Boss / Subtitle | Theme Palette | Composition | Special Visual / Combat Notes |
|---:|---|---|---|---|---|
| **1** | `boarding_arena.tscn` | The Sentinel — *Armored Hangar* | Cyan Steel / Olive-Gold Troopers | 5 Troopers | Only deck with active 2.5D foreground pillar occlusion (`z_index = 10`) |
| **2** | `boarding_charger.tscn` | Crimson Charger — *Thruster Engine Bay* | Molten Orange / Amber-Sun Troopers | 5 Troopers + 1 Elite (**6**) | Introduces **Heavy Elite** (12 base HP, 2 dmg, heavy poise) |
| **3** | `boarding_hive.tscn` | Hive Carrier — *Bio-Mechanical Drone Bay* | Violet Bio / Acid-Green Troopers | 4 Troopers + 2 Elites + 2 Jetpack (**8**) | Introduces **Jetpack Hover Troopers** (ranged laser telegraph + 2-bolt bursts) |
| **4** | `boarding_prism.tscn` | Prism Core — *Crystalline Reactor* | Pearl & Gold / Crystal Troopers | 4 Troopers + 2 Elites + 2 Jetpack (**8**) | Twin-tower vertical Bay 2 arena |
| **5** | `boarding_overlord.tscn` | Apex Overlord — *Obsidian Throne Bridge* | Crimson Obsidian / Rim-Lit Crimson | 4 Troopers + 3 Elites + 2 Jetpack (**9**) | High-contrast shader rim (`rim_strength = 0.78`) + Final Boss music |
