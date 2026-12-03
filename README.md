<div align="center">

<img src="./icon.svg" alt="CandyMatch 3D Icon" width="110" />

# CandyMatch 3D

**Cross-platform 3D Match-3 puzzle engine engineered with decoupled architecture, Mobile/Vulkan-Metal rendering, and data-driven levels.**

[![Godot Engine](https://img.shields.io/badge/Godot-4.7.2--stable-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![GDScript](https://img.shields.io/badge/GDScript-Static%20Typed-355570?style=for-the-badge&logo=godotengine&logoColor=white)](https://docs.godotengine.org/)
[![Renderer](https://img.shields.io/badge/Renderer-3D%20Mobile%20(Vulkan%20%2F%20Metal)-E34F26?style=for-the-badge)](https://docs.godotengine.org/)
[![Targets](https://img.shields.io/badge/Targets-Android%20%7C%20iOS%20%7C%20Windows-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://developer.android.com/)
[![Architecture](https://img.shields.io/badge/Architecture-MVC%20%2B%20FSM-8A2BE2?style=for-the-badge)](#system-architecture)
[![Tests](https://img.shields.io/badge/Headless%20Tests-SceneTree%20Suite-2EA44F?style=for-the-badge)](#2-automated-headless-tests)

</div>

---

## Table of Contents

- [Technical Overview](#technical-overview)
- [System Architecture](#system-architecture)
- [3D Engineering & Mobile Optimization](#3d-engineering--mobile-optimization)
- [Repository Structure](#repository-structure)
- [Data-Driven Level Schema & Scoring](#data-driven-level-schema--scoring)
- [Running, Testing & Cross-Platform Builds](#running-testing--cross-platform-builds)
- [Engineering Roadmap](#engineering-roadmap)

---

## Technical Overview

**CandyMatch 3D** is a production-oriented foundation for a real-time **3D Match-3** casual mobile puzzle game built with **Godot 4.7.2-stable** and **statically typed GDScript**. Designed from day one for commercial deployment on **Android** and **iOS**, while maintaining fast native iteration and desktop portability on **Windows PC**.

### Design Pillars
- **Strict Model / View Separation:** All grid math, match-shape detection (`LINE_3`, `LINE_4`, `L_OR_T`, `LINE_5_PLUS`), blocked-cell-aware gravity, deadlock detection, and reshuffling live inside [`BoardModel`](scripts/core/board_model.gd) (pure `RefCounted`), completely decoupled from the 3D scene tree and verifiable headlessly in CLI/CI with zero GPU requirement.
- **Finite State Machine (FSM):** Locks player input during swaps, cascades, and refills to guarantee zero race conditions across async animations.
- **Data-Driven Levels (JSON):** Every board layout, move limit, and objective is parameterized externally under `data/levels/*.json` instead of hardcoded per scene.
- **Decoupled Monetization Layer:** [`MonetizationService`](scripts/services/monetization_service.gd) provides a platform-agnostic facade ready for native SDK bindings (AdMob, Google Play Billing, StoreKit 2) without blocking local PC testing.

---

## System Architecture

### 1. Dependency Flow & Layer Isolation

```mermaid
flowchart TD
    JSON["data/levels/level_001.json"] -->|Loads level config| VIEW["BoardView3D (Node3D + Raycast)"]
    INPUT["Unified Input (Touch / Mouse)"] -->|ScreenTouch & ScreenDrag| VIEW
    VIEW -->|Queries & mutates grid| MODEL["BoardModel (Pure RefCounted)"]
    VIEW -->|Spawns & animates Tweens| PIECE["Piece3D (Mesh + PBR Clearcoat)"]
    VIEW -->|Reports moves & combos| STATE["GameState (Autoload Singleton)"]
    STATE -->|Reactive signals| HUD["MainHUD (CanvasLayer)"]
    HUD -->|restart_requested| MAIN["Main (Adaptive 3D Camera)"]
    MAIN -->|Reloads level| VIEW
    STATE -.->|Future Boosters / Lives| MON["MonetizationService (Facade)"]
```

### 2. Finite State Machine (`BoardView3D.State`)

```mermaid
stateDiagram-v2
    [*] --> IDLE: Board initialized with zero matches
    IDLE --> SWAPPING: Swipe (>= 28px) or adjacent Tap
    SWAPPING --> IDLE: Invalid swap (animated rollback)
    SWAPPING --> RESOLVING: Valid swap (consumes 1 move)
    RESOLVING --> FALLING: Clears cells & awards combo score
    FALLING --> REFILLING: Column gravity (respects BLOCKED cells)
    REFILLING --> RESOLVING: Cascade match detected
    REFILLING --> IDLE: No cascades + valid move available
    REFILLING --> GAME_OVER: Target reached or 0 moves left
    GAME_OVER --> [*]
```

---

## 3D Engineering & Mobile Optimization

| Subsystem | Applied Configuration | Engineering Rationale |
| :--- | :--- | :--- |
| **Rendering Pipeline** | `renderer/rendering_method = "mobile"` | Targets **Vulkan** on Android/Windows and **Metal** on iOS via `RenderingDevice`, tailored for tile-based mobile GPUs. |
| **VRAM Compression** | `import_etc2_astc = true` | Enables hardware texture compression on modern SoCs (Adreno, Mali, Apple Silicon) to reduce memory bandwidth and thermals. |
| **Responsive Viewport** | `1080x1920`, `canvas_items` + `expand` | Scales cleanly from standard `16:9` displays to tall `20:9` phones (e.g. POCO X6 Pro) without clipping the board or stretching UI. |
| **Adaptive 3D Camera** | `KEEP_WIDTH` (portrait) / `KEEP_HEIGHT` (landscape) | [`main.gd`](scripts/main/main.gd) dynamically adjusts Z distance and `keep_aspect` whenever the window resizes or rotates. |
| **PBR 3D Pieces** | Stylized primitives + `clearcoat = 0.85` | Low-poly glossy candy/gem materials lit by a two-point directional rig (`KeyLight` + `FillLight`) with filmic tonemapping. |
| **Unified Input** | `emulate_touch_from_mouse = true` | A single `InputEventScreenTouch` / `InputEventScreenDrag` handler drives both mobile touchscreens and desktop mouse testing identically. |

---

## Repository Structure

```text
mobileGame/
├── .gitattributes                       # Cross-platform LF line ending normalization
├── .gitignore                           # Godot 4 ignores (.godot/, builds, export_presets.cfg)
├── icon.svg                             # Vector 3D gem application icon
├── project.godot                        # Engine config (Mobile Renderer, 1080x1920, Autoloads)
├── README.md                            # Technical documentation
├── assets/
│   ├── audio/.gitkeep                   # Reserved for dynamic SFX and BGM
│   ├── materials/.gitkeep               # Reserved for shared shaders/materials (.tres/.gdshader)
│   ├── meshes/.gitkeep                  # Reserved for imported 3D assets (.glb)
│   └── ui/.gitkeep                      # Reserved for fonts, icons, and UI themes
├── data/
│   └── levels/
│       └── level_001.json               # Level 1 definition (8x8, 5 piece types, 25 moves)
├── scenes/
│   └── main/
│       └── main.tscn                    # Root scene: lighting, Camera3D, BoardView3D, and HUD
├── scripts/
│   ├── autoload/
│   │   └── game_state.gd                # Session state, scoring, combo multiplier, and win/loss signals
│   ├── board/
│   │   ├── board_view_3d.gd             # Z=0 plane raycasting, FSM, 3D tweens, and cascades
│   │   └── piece_3d.gd                  # Procedural 3D meshes, clearcoat PBR materials, and tweens
│   ├── core/
│   │   └── board_model.gd               # Pure Match-3 logic (scene-independent)
│   ├── main/
│   │   └── main.gd                      # Adaptive Camera3D framing and level bootstrap
│   ├── services/
│   │   └── monetization_service.gd      # Decoupled stub/facade for AdMob / Play Billing / StoreKit 2
│   └── ui/
│       └── main_hud.gd                  # Signal-driven HUD overlay
└── tests/
    └── test_board_model.gd              # Automated headless SceneTree test suite
```

---

## Data-Driven Level Schema & Scoring

### Level JSON Schema (`data/levels/level_001.json`)

```json
{
  "id": 1,
  "name": "Sweet Start",
  "rows": 8,
  "cols": 8,
  "piece_types": 5,
  "max_moves": 25,
  "target_score": 1500,
  "blocked_cells": [],
  "objectives": [
    { "type": "score", "target": 1500 }
  ]
}
```

> `blocked_cells` accepts `[col, row]` coordinates to carve structural cutouts into the grid; column gravity halts falling pieces cleanly above every `BLOCKED` cell.

### Match Classification & Scoring

| Detected Shape | Topological Criterion | Base Bonus | Cascade Multiplier |
| :--- | :--- | :---: | :---: |
| `LINE_3` | 3 contiguous pieces in a row or column | `+0` | `1.0 + 0.25 * (combo - 1)` |
| `LINE_4` | 4 contiguous pieces in a line | `+60` | `1.0 + 0.25 * (combo - 1)` |
| `L_OR_T` | Intersecting horizontal + vertical runs | `+100` | `1.0 + 0.25 * (combo - 1)` |
| `LINE_5_PLUS` | 5 or more contiguous pieces in a line | `+180` | `1.0 + 0.25 * (combo - 1)` |

Per-group scoring formula implemented in [`GameState.add_match_score()`](scripts/autoload/game_state.gd):

$$\text{Score} = \text{round}\Big((\text{cells} \times 30 + \text{shape\_bonus}) \times \big(1 + 0.25 \times (\text{combo} - 1)\big)\Big)$$

---

## Running, Testing & Cross-Platform Builds

### 1. Playtest on PC (540×960 Portrait Simulator)

Run the game locally in a portrait desktop window using the self-contained Godot installation with no phone required:

```powershell
# Open in the Godot Editor (press F5 to play)
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64.exe" --path "E:\Juegos instalados y programas\mobileGame" --editor

# Or launch the playable scene directly from PowerShell
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64.exe" --path "E:\Juegos instalados y programas\mobileGame"
```

### 2. Automated Headless Tests

Verifies pure `BoardModel` logic (match-free generation, L/T detection, invalid swap rollback, blocked-cell gravity, deadlock/reshuffle recovery) as well as JSON and scene instantiation without spawning a GUI window:

```powershell
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "E:\Juegos instalados y programas\mobileGame" --script res://tests/test_board_model.gd
```

### 3. On-Device Android Testing (POCO X6 Pro — One-Click Deploy)

1. Under **Editor → Editor Settings → Export → Android**, configure **OpenJDK 17** and the **Android SDK**.
2. Open **Editor → Manage Export Templates** and download the official **Godot 4.7.2-stable** templates (stored inside `E:\Juegos instalados y programas\Godot\editor_data\` thanks to `_sc_`).
3. On your **POCO X6 Pro**, enable **USB Debugging** and **Install via USB** under Developer Options.
4. Connect via USB and click the **Android (One-Click Deploy)** icon in Godot's top toolbar to build, push, and profile directly on hardware.

### 4. Packaging Builds & Installers

| Target | Output | Packaging Notes |
| :--- | :--- | :--- |
| **Windows PC** | `.exe` + `.pck` | Direct export from Windows; optionally wrapped into a `Setup.exe` installer via **Inno Setup**. |
| **Android** | `.apk` / `.aab` | `.apk` for sideloaded QA builds; signed `.aab` bundle for **Google Play Console**. |
| **iOS** | Xcode Project | Exported from Godot and compiled/code-signed via **macOS (Xcode)** or a macOS **GitHub Actions** runner. |

---

## Engineering Roadmap

- [x] **Phase 0 — 3D Foundation & Local CI:** Godot 4.7.2 setup, Mobile 3D pipeline, MVC + FSM architecture, headless tests, and JSON level loading.
- [ ] **Phase 1 — Special Pieces & Blockers:** Striped candies (`LINE_4`), wrapped bombs (`L_OR_T`), color bombs (`LINE_5_PLUS`), ice layers, and jelly blockers.
- [ ] **Phase 2 — Game Feel (Juice) & Audio:** Glow shaders, `GPUParticles3D` bursts, pitch-escalating combo SFX, and mobile haptics (`Input.vibrate_handheld`).
- [ ] **Phase 3 — Progression & Tooling:** Level map selector, encrypted local persistence (`user://`), star ratings, and a visual JSON level editor.
- [ ] **Phase 4 — Release & Monetization:** **AdMob** rewarded ads, **Google Play Billing** / **StoreKit 2** wired behind `MonetizationService`, and analytics.
