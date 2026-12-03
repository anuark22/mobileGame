<div align="center">

<img src="./icon.svg" alt="CandyMatch 3D Icon" width="110" />

# CandyMatch 3D

**Cross-platform 3D Match-3 mobile puzzle game engineered with Godot 4.7.2, custom 3D procedural candies & shaders, themed fantasy HUD frames, and a verified headless + Vulkan test suite.**

[![Godot Engine](https://img.shields.io/badge/Godot-4.7.2--stable-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![GDScript](https://img.shields.io/badge/GDScript-Static%20Typed-355570?style=for-the-badge&logo=godotengine&logoColor=white)](https://docs.godotengine.org/)
[![Renderer](https://img.shields.io/badge/Renderer-3D%20Mobile%20(Vulkan%20%2F%20Metal)-E34F26?style=for-the-badge)](https://docs.godotengine.org/)
[![Content](https://img.shields.io/badge/Worlds-3%20Themes%20%7C%2030%20Levels-FF6B8B?style=for-the-badge)](#worlds-themes--progression)
[![Tests](https://img.shields.io/badge/Tests-21%20Automated%20(Headless%20%2B%20Vulkan)-2EA44F?style=for-the-badge)](#2-automated-tests-headless--vulkan-mobile)

</div>

---

## Table of Contents

- [Technical Overview](#technical-overview)
- [Worlds, Themes & Progression](#worlds-themes--progression)
- [System Architecture](#system-architecture)
- [3D Engineering & Responsive Mobile UI](#3d-engineering--responsive-mobile-ui)
- [Repository Structure](#repository-structure)
- [Data-Driven Schema, Blockers & Scoring](#data-driven-schema-blockers--scoring)
- [Running, Testing & Cross-Platform Builds](#running-testing--cross-platform-builds)
- [Engineering Roadmap](#engineering-roadmap)

---

## Technical Overview

**CandyMatch 3D** is a real-time **3D Match-3** casual mobile puzzle game built with **Godot 4.7.2-stable** and **statically typed GDScript**, targeting **Android** (Vulkan), **iOS** (Metal), and **Windows PC**.

### Key Systems Implemented
- **Strict Model / View Separation:** All grid state, match-shape detection (`LINE_3`, `LINE_4`, `L_OR_T`, `LINE_5_PLUS`), blocked-cell and blocker-aware gravity, deadlock reshuffling, and smart hints live inside [`BoardModel`](scripts/core/board_model.gd) (pure `RefCounted`), verified headlessly in CLI and on Vulkan GPU.
- **3 Themed Worlds / 30 Progressive Levels:** Defined declaratively in [`WorldCatalog`](scripts/core/world_catalog.gd) and `data/worlds/world_{1,2,3}_*.json`, combining square and rectangular boards (`7x7`, `6x9`, `8x6`, `7x9`, `8x8`, `9x7`), organic structural cutouts, and tightening finite move budgets.
- **Destructible Thematic Blockers:** Locked tiles (Ice via [`blocker_ice.gdshader`](assets/shaders/blocker_ice.gdshader), Melted Cocoa via [`blocker_choco.gdshader`](assets/shaders/blocker_choco.gdshader), and Sugar Cocoons via [`cloud_soft.gdshader`](assets/shaders/cloud_soft.gdshader)) prevent swaps, matches, and gravity flow until cracked by adjacent matches or targeted boosters.
- **Idle Smart Hints:** After player inactivity, [`BoardModel`](scripts/core/board_model.gd) searches valid swaps—prioritizing moves adjacent to remaining blockers—without mutating live state.
- **Economy, Booster Shop & Persistence:** [`EconomyManager`](scripts/autoload/economy_manager.gd) rewards Candy Coins on first clears and repeatable level farming to purchase 4 gameplay boosters (**Sweet Hammer**, **Magic Shuffle**, **+5 Moves**, **Color Blast**) via [`ShopModal`](scripts/ui/shop_modal.gd), with [`MonetizationService`](scripts/services/monetization_service.gd) isolating future store/IAP bindings.
- **3D Fantasy UI, Typography & Interactive Onboarding:** Custom 9-slice 3D diorama HUD bars and modal frames per world ([`ThemeStyler`](scripts/ui/theme_styler.gd)), resolution-adaptive metrics ([`ResponsiveLayout`](scripts/ui/responsive_layout.gd)), bundled **Fredoka Bold** global theme ([`candy_theme.tres`](assets/ui/candy_theme.tres)), [`WorldMapPanel`](scripts/ui/world_map_panel.gd), [`SettingsModal`](scripts/ui/settings_modal.gd), procedural audio via [`AudioManager`](scripts/autoload/audio_manager.gd), a 7-step interactive [`TutorialOverlay`](scripts/ui/tutorial_overlay.gd) with a deterministic 5×5 practice board, a Level 30 playtest finale screen, and a debug-only [`AdminConsole`](scripts/ui/admin_console.gd).

---

## Worlds, Themes & Progression

| World | Theme ID | Visual & Candy Set | Thematic Obstacles & Blockers | Backgrounds | Levels |
| :--- | :--- | :--- | :--- | :---: | :---: |
| **1. Frutalandia** | `fruits` | Orchard wood rails, berry clusters, shiny 3D fruits & fruit slimes | Chocolate wood trees & crystalline **Ice** (`blocker_ice.gdshader`) | [`world1_bg1..3.png`](assets/backgrounds/world1_bg1.png) | `1 – 10` |
| **2. ChocoFizz** | `choco_soda` | Candy-city towers, awnings, gold rims, chocolate bars, cupcakes & soda bottles/cans | Choco-berry/waffle clusters & **Melted Cocoa** (`blocker_choco.gdshader`) | [`world2_bg1..3.png`](assets/backgrounds/world2_bg1.png) | `11 – 20` |
| **3. Nube Dulce** | `cotton_clouds` | Pastel lavender/blush clouds, gold stars, cotton cones, marshmallows & swirl pops | Fluffy pastel clusters & **Sugar Cocoons** (`cloud_soft.gdshader`) | [`world3_bg1..3.png`](assets/backgrounds/world3_bg1.png) | `21 – 30` |

> [`CandyMeshFactory`](scripts/board/candy_mesh_factory.gd) constructs 18 themed 3D piece visuals (6 per world), curved branch/cluster obstacle geometry using organic shaders ([`bark_organic.gdshader`](assets/shaders/bark_organic.gdshader)), and 12 ambient floating 3D props managed by [`Main`](scripts/main/main.gd).

---

## System Architecture

### 1. Module Graph & Reactive Flow

```mermaid
flowchart TD
    CAT["WorldCatalog (data/worlds/*.json)"] -->|World palette & 30 levels| MAIN["Main (3D Camera, Sky & Bg Quad)"]
    MAIN -->|Loads board & blockers| VIEW["BoardView3D (Raycast & FSM)"]
    FACTORY["CandyMeshFactory (18 Candies, Trees, Blockers)"] -->|Builds meshes & shaders| VIEW
    VIEW -->|Queries & mutates grid| MODEL["BoardModel (Pure Match-3 Logic)"]
    VIEW -->|Updates moves, score, blockers| STATE["GameState (Autoload)"]
    ECON["EconomyManager + ProgressManager"] -->|Coins, boosters, stars| HUD["MainHUD (CanvasLayer)"]
    SET["SettingsManager + AudioManager"] -->|Volume, FPS, SFX/Music buses| HUD
    HUD -->|"Responsive 9-slice UI"| MODALS["WorldMapPanel / ShopModal / SettingsModal / TutorialOverlay / AdminConsole"]
    STATE -.->|Future Store Packs / Ads| MON["MonetizationService"]
```

### 2. Board Input & Cascade FSM (`BoardView3D`)

```mermaid
stateDiagram-v2
    [*] --> IDLE: Match-free board generated
    IDLE --> IDLE: Booster Armed (Hammer / Color Blast)
    IDLE --> SWAPPING: Touch Drag/Tap on unlocked cells
    SWAPPING --> IDLE: No match (animated rollback)
    SWAPPING --> RESOLVING: Valid swap (-1 move)
    RESOLVING --> FALLING: Clear matches + damage adjacent blockers
    FALLING --> REFILLING: Column gravity respects BLOCKED & LOCKED tiles
    REFILLING --> RESOLVING: Cascade match detected
    REFILLING --> IDLE: Stable board + valid moves
    REFILLING --> GAME_OVER: Target & blockers cleared OR 0 moves left
    GAME_OVER --> [*]
```

---

## 3D Engineering & Responsive Mobile UI

| Subsystem | Applied Implementation | Engineering Rationale |
| :--- | :--- | :--- |
| **Rendering Pipeline** | `renderer/rendering_method = "mobile"` | Uses **Vulkan** (Android/Windows) and **Metal** (iOS) with `import_etc2_astc = true`, filmic tonemapping, and dual directional lights (`KeyLight` + `FillLight`). |
| **Responsive Layout** | [`ResponsiveLayout.compute()`](scripts/ui/responsive_layout.gd) | Adapts top bar widths, 5-button bottom dock sizing, modal bounds, tutorial cards, and `WorldMapPanel` columns (`2` on phones, `3` at `width >= 1320px`). |
| **Safe 3D Camera Framing** | [`Main._on_viewport_size_changed()`](scripts/main/main.gd) | Reads [`MainHud.get_safe_board_margins()`](scripts/ui/main_hud.gd) so square and rectangular boards (`6x9`, `9x7`, `8x8`) frame cleanly between top and bottom 3D HUD bars on `16:9`, `20:9`, tablets, and ultrawide screens. |
| **9-Slice 3D Diorama HUDs** | [`ThemeStyler.make_fantasy_bar_box()`](scripts/ui/theme_styler.gd) & [`make_fantasy_modal_box()`](scripts/ui/theme_styler.gd) | Calibrated `texture_margin`, `expand_margin`, and `content_margin` per world so overhanging leaves, cocoa towers, and pastel clouds sit cleanly outside the dark recessed tray. |
| **Global Bold Typography** | [`candy_theme.tres`](assets/ui/candy_theme.tres) + [`Fredoka-Bold.ttf`](assets/fonts/Fredoka-Bold.ttf) | Playful bold candy font with outlines/drop-shadows and `ThemeStyler.ensure_font_fallbacks()` for Unicode stars/symbols (`★`, `☆`, `✓`, `✕`, `→`). |
| **Custom UI Shaders** | [`ui_candy_bevel.gdshader`](assets/shaders/ui_candy_bevel.gdshader) & [`ui_candy_stripe.gdshader`](assets/shaders/ui_candy_stripe.gdshader) | Subtle luminous button gloss/rim highlight on hover/press plus animated diagonal stripe progress bar inside `TopBar`. |
| **Buses & Audio** | [`AudioManager`](scripts/autoload/audio_manager.gd) + [`default_bus_layout.tres`](default_bus_layout.tres) | Real-time procedural synth tones and chords on dedicated `Master`, `Music`, and `SFX` audio buses. |

---

## Repository Structure

```text
mobileGame/
├── .gitattributes                       # LF line ending normalization
├── .gitignore                           # Ignores .godot/, builds/, *.apk/*.aab, export_presets.cfg
├── default_bus_layout.tres              # Audio buses (Master, Music, SFX)
├── icon.svg                             # Vector 3D gem application icon
├── project.godot                        # Engine config (Mobile Renderer, 1080x1920, Autoloads, custom theme)
├── README.md                            # Technical documentation
├── assets/
│   ├── backgrounds/world{1,2,3}_bg{1,2,3}.png   # 9 fantasy 3D world wallpapers (3 per world)
│   ├── fonts/Fredoka-Bold.ttf                   # Bundled playful bold candy UI font
│   ├── shaders/
│   │   ├── bark_organic.gdshader                # Procedural bark & foliage shader for world obstacles
│   │   ├── blocker_ice.gdshader                 # Frosted reflective ice blocker shader
│   │   ├── blocker_choco.gdshader               # Glossy melted cocoa blocker shader
│   │   ├── cloud_soft.gdshader                  # Translucent pastel sugar cocoon shader
│   │   ├── ui_candy_bevel.gdshader              # Glossy button bevel & subtle rim illumination
│   │   └── ui_candy_stripe.gdshader             # Animated diagonal progress stripe shader
│   └── ui/
│       ├── candy_theme.tres                     # Global Theme resource using Fredoka-Bold + fallbacks
│       ├── hud_bar_{fruits,choco,clouds}.png    # 9-slice 3D diorama textures for TopBar & BottomDock
│       ├── hud_modal_{fruits,choco,clouds}.png  # 9-slice 3D diorama frames for modals & tutorial cards
│       └── icon_*.svg, slider_lollipop.svg, toggle_*.svg, mascot_candy.svg, hand_pointer.svg
├── data/
│   ├── levels/level_001.json                    # Standalone starter level JSON fallback
│   └── worlds/
│       ├── world_1_fruits.json                  # World 1 (Frutalandia, Levels 1–10)
│       ├── world_2_choco_soda.json              # World 2 (ChocoFizz, Levels 11–20)
│       └── world_3_cotton_clouds.json           # World 3 (Nube Dulce, Levels 21–30)
├── scenes/main/main.tscn                        # Root 3D scene + HUD layout skeleton
├── scripts/
│   ├── autoload/
│   │   ├── audio_manager.gd                     # Procedural BGM loop & pitch-scaled SFX synthesis
│   │   ├── economy_manager.gd                   # Candy Coins wallet, booster catalog & farm rewards
│   │   ├── game_state.gd                        # Session state, combo scoring, blockers & win/loss signals
│   │   ├── progress_manager.gd                  # Stars, best scores, unlocks & tutorial flag persistence
│   │   └── settings_manager.gd                  # Volume, mutes, FPS target/overlay & test unlock settings
│   ├── board/
│   │   ├── board_view_3d.gd                     # Touch/mouse input, 3D tween choreography, boosters & FSM
│   │   ├── candy_mesh_factory.gd                # 18 themed 3D candies, obstacle clusters & 3D blocker FX
│   │   └── piece_3d.gd                          # Individual 3D piece wrapper & tweens
│   ├── core/
│   │   ├── board_model.gd                       # Pure grid logic: matches, gravity, blockers & hints
│   │   └── world_catalog.gd                     # Multi-world JSON loader & index
│   ├── main/main.gd                             # Responsive Camera3D framing, theme application & tutorial hook
│   ├── services/monetization_service.gd         # Facade for future native ads & billing
│   └── ui/
│       ├── admin_console.gd                     # Debug-only quick buttons & CLI console (DEV)
│       ├── main_hud.gd                          # TopBar, BottomDock, EndOverlay & Playtest Finale
│       ├── responsive_layout.gd                 # Cross-resolution UI dimensions calculator
│       ├── settings_modal.gd                    # Lollipop sliders, toggles, FPS cap, tutorial replay & exit
│       ├── shop_modal.gd                        # Coin Booster Shop & future real-money pack previews
│       ├── theme_styler.gd                      # StyleBoxTexture 9-slice builders, shaders & bounce tweens
│       ├── tutorial_overlay.gd                  # 7-step interactive spotlight + 5x5 live onboarding guide
│       └── world_map_panel.gd                   # 3-world tabbed selector with thumbnails & reward previews
└── tests/
    └── test_board_model.gd                      # 21 automated headless + Vulkan SceneTree unit tests
```

---

## Data-Driven Schema, Blockers & Scoring

### Economy & Boosters (`EconomyManager`)
- **Starter Balance:** `120` Candy Coins.
- **Booster Catalog:** `Martillo Dulce` (`60` coins — destroys 1 candy or blocker layer without spending a turn), `Mezcla Mágica` (`50` coins — reshuffles board), `+5 Movimientos` (`90` coins — adds 5 moves), `Bomba de Color` (`120` coins — clears all candies of the selected type).
- **Coins Progression:** Completing levels awards difficulty-scaled first-clear bonuses and repeatable farming rewards on replays.

### Match Classification & Scoring (`GameState.add_match_score()`)

| Detected Shape | Topological Criterion | Base Bonus | Cascade Multiplier |
| :--- | :--- | :---: | :---: |
| `LINE_3` | 3 contiguous pieces in a row or column | `+0` | `1.0 + 0.25 * (combo - 1)` |
| `LINE_4` | 4 contiguous pieces in a line | `+60` | `1.0 + 0.25 * (combo - 1)` |
| `L_OR_T` | Intersecting horizontal + vertical runs | `+100` | `1.0 + 0.25 * (combo - 1)` |
| `LINE_5_PLUS` | 5 or more contiguous pieces in a line | `+180` | `1.0 + 0.25 * (combo - 1)` |

$$\text{Score} = \text{round}\Big((\text{cells} \times 30 + \text{shape\_bonus}) \times \big(1 + 0.25 \times (\text{combo} - 1)\big)\Big)$$

---

## Running, Testing & Cross-Platform Builds

### 1. Playtest on PC (Portrait Simulator)

```powershell
# Open in the Godot Editor
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64.exe" --path "E:\Juegos instalados y programas\mobileGame" --editor

# Launch the playable game directly
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64.exe" --path "E:\Juegos instalados y programas\mobileGame"
```

### 2. Automated Tests (Headless & Vulkan Mobile)

Covers all 21 automated unit & smoke tests: match detection (`LINE_3`, `L_OR_T`), rollback swaps, obstacle gravity, deadlock recovery, all 30 rectangular/square levels, destructible blocker mechanics, smart blocker hints, deterministic tutorial 5×5 play, economy/shop math, `AdminConsole`, `ResponsiveLayout`, RGBA HUD PNG loading, bold font glyphs, calibrated 9-slice margins, and 64-frame padded `AudioStreamWAV` playback:

```powershell
# Headless CI verification
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "E:\Juegos instalados y programas\mobileGame" --script res://tests/test_board_model.gd

# Vulkan Forward Mobile verification
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64_console.exe" --path "E:\Juegos instalados y programas\mobileGame" --script res://tests/test_board_model.gd
```

### 3. Android APK Export & On-Device Deployment

> Local environment paths and signing presets (`export_presets.cfg` and `builds/*.apk`) are excluded from version control via `.gitignore`.

1. Configure **OpenJDK 17** (`JAVA_HOME`) and the **Android SDK** (`ANDROID_HOME`, targeting API 35 build tools) under **Editor → Editor Settings → Export → Android**.
2. Install the official **Godot 4.7.2-stable** Android export templates via **Editor → Manage Export Templates**.
3. Create a local `"Android"` export preset and run `--headless --export-debug "Android" builds/CandyMatch3D-debug.apk` or use **Android (One-Click Deploy)** over USB debugging.

---

## Engineering Roadmap

- [x] **Phase 0 — 3D Foundation & Local CI:** Godot 4.7.2 setup, Mobile 3D Vulkan pipeline, MVC + FSM architecture, JSON level loading, and headless/GPU SceneTree tests.
- [x] **Phase 1 — 3 Worlds, 30 Levels & Destructible Blockers:** `Frutalandia`, `ChocoFizz`, and `Nube Dulce` themes with 18 3D candies/slimes, custom obstacle clusters, thematic destructible blockers (`blocker_ice`, `blocker_choco`, `cloud_soft`), rectangular grids, finite move budgets, and smart blocker hints.
- [x] **Phase 2 — 3D Fantasy HUD, Procedural Audio & Onboarding:** 9-slice 3D diorama HUDs & modals, `Fredoka-Bold` theme, responsive multi-resolution UI + camera framing, `AudioManager` procedural synth SFX/BGM, 7-step interactive `TutorialOverlay`, and Level 30 playtest finale.
- [x] **Phase 3 — Economy, World Map & Dev Tooling:** Candy Coins economy, `ShopModal` with 4 working boosters, `WorldMapPanel` across 30 levels, persistent saves, and debug `AdminConsole`.
- [ ] **Phase 4 — Special Match-Created Pieces:** Spawnable striped candies (`LINE_4`), wrapped candy bombs (`L_OR_T`), and rainbow color bombs (`LINE_5_PLUS`) created directly by matches on the board.
- [ ] **Phase 5 — Store Release & Native Monetization:** Wire **AdMob** rewarded ads and **Google Play Billing** / **StoreKit 2** behind `MonetizationService` alongside iOS/Android store compliance.
