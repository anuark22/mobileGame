<div align="center">

<img src="./icon.svg" alt="CandyMatch 3D Icon" width="110" />

# CandyMatch 3D

**Puzzle Match-3 3D multiplataforma diseñado con arquitectura desacoplada, pipeline Mobile/Vulkan-Metal y niveles data-driven.**

[![Godot Engine](https://img.shields.io/badge/Godot-4.7.2--stable-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![GDScript](https://img.shields.io/badge/GDScript-Static%20Typed-355570?style=for-the-badge&logo=godotengine&logoColor=white)](https://docs.godotengine.org/)
[![Renderer](https://img.shields.io/badge/Renderer-3D%20Mobile%20(Vulkan%20%2F%20Metal)-E34F26?style=for-the-badge)](https://docs.godotengine.org/)
[![Targets](https://img.shields.io/badge/Targets-Android%20%7C%20iOS%20%7C%20Windows-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://developer.android.com/)
[![Architecture](https://img.shields.io/badge/Architecture-MVC%20%2B%20FSM-8A2BE2?style=for-the-badge)](#arquitectura-del-sistema)
[![Tests](https://img.shields.io/badge/Headless%20Tests-SceneTree%20Suite-2EA44F?style=for-the-badge)](#pruebas-automatizadas-headless)

</div>

---

## Tabla de Contenidos

- [Visión Técnica del Proyecto](#visión-técnica-del-proyecto)
- [Arquitectura del Sistema](#arquitectura-del-sistema)
- [Ingeniería 3D y Optimización Mobile](#ingeniería-3d-y-optimización-mobile)
- [Estructura del Repositorio](#estructura-del-repositorio)
- [Esquema Data-Driven de Niveles y Puntuación](#esquema-data-driven-de-niveles-y-puntuación)
- [Ejecución, Pruebas y Compilación Multiplataforma](#ejecución-pruebas-y-compilación-multiplataforma)
- [Hoja de Ruta de Ingeniería](#hoja-de-ruta-de-ingeniería)

---

## Visión Técnica del Proyecto

**CandyMatch 3D** es un prototipo base de nivel de producción para un juego casual *Match-3* en **3D real**, construido sobre **Godot 4.7.2-stable** con **GDScript de tipado estático**. El proyecto está pensado desde el día 1 para escalar hacia lanzamiento comercial en **Android** e **iOS**, manteniendo builds nativos fluidos en **PC (Windows)**.

### Pilares de diseño
- **Separación estricta Modelo / Vista:** Toda la matemática de matriz, detección de combinaciones (`LINE_3`, `LINE_4`, `L_OR_T`, `LINE_5_PLUS`), gravedad con celdas bloqueadas, detección de *deadlock* y *reshuffle* vive en [`BoardModel`](scripts/core/board_model.gd) (`RefCounted` puro), completamente independiente del grafo de escena 3D y verificable en CI/CLI sin GPU.
- **Máquina de Estados Finitos (FSM):** Bloquea entradas del jugador durante intercambios, cascadas y caídas para garantizar cero *race conditions* en la lógica del tablero.
- **Niveles Data-Driven (JSON):** Cada tablero se parametriza externamente en `data/levels/*.json` sin hardcodear reglas por escena.
- **Monetización desacoplada:** [`MonetizationService`](scripts/services/monetization_service.gd) expone una fachada multiplataforma lista para conectar SDKs nativos (AdMob, Google Play Billing, StoreKit 2) sin afectar las pruebas locales en PC.

---

## Arquitectura del Sistema

### 1. Flujo de dependencias y separación de capas

```mermaid
flowchart TD
    JSON["data/levels/level_001.json"] -->|Carga parámetros| VIEW["BoardView3D (Node3D + Raycast)"]
    INPUT["Input Unificado (Touch / Mouse)"] -->|ScreenTouch & ScreenDrag| VIEW
    VIEW -->|Consulta y muta estado| MODEL["BoardModel (RefCounted puro)"]
    VIEW -->|Instancia y anima Tweens| PIECE["Piece3D (Mesh + PBR Clearcoat)"]
    VIEW -->|Reporta jugadas y combos| STATE["GameState (Autoload Singleton)"]
    STATE -->|Señales reactivas| HUD["MainHUD (CanvasLayer)"]
    HUD -->|restart_requested| MAIN["Main (Cámara Adaptativa 3D)"]
    MAIN -->|Recarga nivel| VIEW
    STATE -.->|Futuros Boosters / Vidas| MON["MonetizationService (Facade)"]
```

### 2. Máquina de Estados Finitos (`BoardView3D.State`)

```mermaid
stateDiagram-v2
    [*] --> IDLE: Tablero inicializado sin matches
    IDLE --> SWAPPING: Swipe (>= 28px) o Tap en adyacente
    SWAPPING --> IDLE: Swap inválido (rollback animado)
    SWAPPING --> RESOLVING: Swap válido (consume 1 movimiento)
    RESOLVING --> FALLING: Limpia celdas y suma combo/puntos
    FALLING --> REFILLING: Gravedad por columna (respeta BLOCKED)
    REFILLING --> RESOLVING: Cascada detectada en nuevo tablero
    REFILLING --> IDLE: Sin cascadas + jugada válida disponible
    REFILLING --> GAME_OVER: Objetivo cumplido o 0 movimientos
    GAME_OVER --> [*]
```

---

## Ingeniería 3D y Optimización Mobile

| Subsistemas | Configuración Aplicada | Justificación Técnica |
| :--- | :--- | :--- |
| **Pipeline Gráfico** | `renderer/rendering_method = "mobile"` | Usa **Vulkan** en Android/Windows y **Metal** en iOS mediante `RenderingDevice`, optimizado para GPUs mobile *tile-based*. |
| **Compresión VRAM** | `import_etc2_astc = true` | Texturas comprimidas por hardware en SoCs modernos (Adreno, Mali, Apple Silicon) reduciendo ancho de banda y temperatura. |
| **Viewport Responsivo** | `1080x1920`, `canvas_items` + `expand` | Se adapta desde `16:9` estándar hasta pantallas alargadas `20:9` (ej. POCO X6 Pro) sin deformar UI ni cortar el tablero. |
| **Cámara 3D Dinámica** | `KEEP_WIDTH` (portrait) / `KEEP_HEIGHT` (landscape) | [`main.gd`](scripts/main/main.gd) ajusta automáticamente la distancia Z y `keep_aspect` al redimensionar ventanas en PC o rotar pantallas. |
| **Piezas 3D PBR** | Primitivas estilizadas + `clearcoat = 0.85` | Materiales glossy de bajo costo poligonal con iluminación de 2 puntos (`KeyLight` + `FillLight`) y *tonemap* fílmico. |
| **Input Unificado** | `emulate_touch_from_mouse = true` | Un único manejador de `InputEventScreenTouch` / `InputEventScreenDrag` funciona igual con el pulgar en Android y mouse en PC. |

---

## Estructura del Repositorio

```text
mobileGame/
├── .gitattributes                       # Normalización LF multiplataforma
├── .gitignore                           # Exclusiones de Godot 4 (.godot/, builds, export_presets.cfg)
├── icon.svg                             # Ícono vectorial estilo gema 3D
├── project.godot                        # Configuración central (Mobile Renderer, 1080x1920, Autoloads)
├── README.md                            # Documentación técnica del repositorio
├── assets/
│   ├── audio/.gitkeep                   # Reservado para SFX dinámicos y BGM
│   ├── materials/.gitkeep               # Reservado para shaders/materiales compartidos (.tres/.gdshader)
│   ├── meshes/.gitkeep                  # Reservado para modelos 3D importados (.glb)
│   └── ui/.gitkeep                      # Reservado para fuentes, iconos y paneles UI
├── data/
│   └── levels/
│       └── level_001.json               # Definición de nivel 1 (8x8, 5 tipos, 25 movimientos)
├── scenes/
│   └── main/
│       └── main.tscn                    # Escena raíz: iluminación, Camera3D, BoardView3D y HUD
├── scripts/
│   ├── autoload/
│   │   └── game_state.gd                # Estado de sesión, puntaje, combos y condición de victoria/derrota
│   ├── board/
│   │   ├── board_view_3d.gd             # Raycasting a plano Z=0, FSM, tweens 3D y cascadas
│   │   └── piece_3d.gd                  # Mallas 3D procedimentales, clearcoat PBR y animaciones
│   ├── core/
│   │   └── board_model.gd               # Lógica pura Match-3 (sin dependencias de escena)
│   ├── main/
│   │   └── main.gd                      # Adaptación de aspecto de Camera3D y arranque de nivel
│   ├── services/
│   │   └── monetization_service.gd      # Fachada desacoplada para AdMob / Play Billing / StoreKit 2
│   └── ui/
│       └── main_hud.gd                  # HUD reactivo conectado por señales a GameState
└── tests/
    └── test_board_model.gd              # Suite automatizada headless (SceneTree)
```

---

## Esquema Data-Driven de Niveles y Puntuación

### Formato JSON de nivel (`data/levels/level_001.json`)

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

> `blocked_cells` acepta coordenadas `[col, row]` que crean huecos estructurales en el tablero; la gravedad detiene las piezas encima de cada celda `BLOCKED`.

### Clasificación de combinaciones y cálculo de puntaje

| Forma Detectada | Criterio Topológico | Bonus Base | Multiplicador de Cascada |
| :--- | :--- | :---: | :---: |
| `LINE_3` | 3 piezas contiguas en fila o columna | `+0` | `1.0 + 0.25 * (combo - 1)` |
| `LINE_4` | 4 piezas contiguas en línea | `+60` | `1.0 + 0.25 * (combo - 1)` |
| `L_OR_T` | Intersección horizontal + vertical | `+100` | `1.0 + 0.25 * (combo - 1)` |
| `LINE_5_PLUS` | 5 o más piezas contiguas en línea | `+180` | `1.0 + 0.25 * (combo - 1)` |

Fórmula aplicada por grupo en [`GameState.add_match_score()`](scripts/autoload/game_state.gd):

$$\text{Puntos} = \text{round}\Big((\text{celdas} \times 30 + \text{bonus}_{\text{forma}}) \times \big(1 + 0.25 \times (\text{combo} - 1)\big)\Big)$$

---

## Ejecución, Pruebas y Compilación Multiplataforma

### 1. Probar y jugar en PC (Simulador Portrait 540×960)

Puedes ejecutar el juego directamente en ventana vertical usando Godot en modo autocontenido sin depender de un teléfono conectado:

```powershell
# Abrir en el editor de Godot (F5 para ejecutar)
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64.exe" --path "E:\Juegos instalados y programas\mobileGame" --editor

# O lanzar el juego directamente desde terminal
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64.exe" --path "E:\Juegos instalados y programas\mobileGame"
```

### 2. Pruebas automatizadas headless

Valida la lógica pura de `BoardModel` (generación sin matches, detección L/T, rollback, gravedad con bloqueos, *deadlock/reshuffle*) y la carga de escena/JSON sin abrir ventana gráfica:

```powershell
& "E:\Juegos instalados y programas\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "E:\Juegos instalados y programas\mobileGame" --script res://tests/test_board_model.gd
```

### 3. Pruebas en Android real (POCO X6 Pro — One-Click Deploy)

1. En **Editor → Editor Settings → Export → Android**, configura **OpenJDK 17** y el **Android SDK**.
2. En **Editor → Manage Export Templates**, descarga las plantillas oficiales de **Godot 4.7.2-stable** (gracias al archivo `_sc_`, se almacenan en `E:\Juegos instalados y programas\Godot\editor_data\`).
3. En el **POCO X6 Pro** activa en *Opciones de desarrollador*: **Depuración USB** e **Instalar vía USB**.
4. Conecta por cable USB y pulsa el icono de **Android (One-Click Deploy)** en la barra superior de Godot para compilar, instalar y perfilar directo en el dispositivo.

### 4. Compilación de ejecutables e instaladores

| Plataforma | Salida | Notas de empaquetado |
| :--- | :--- | :--- |
| **Windows PC** | `.exe` + `.pck` | Exportación directa desde Windows; empaquetable en instalador `Setup.exe` con **Inno Setup**. |
| **Android** | `.apk` / `.aab` | `.apk` para pruebas directas; `.aab` firmado con keystore para **Google Play Console**. |
| **iOS** | Proyecto Xcode | Se exporta el proyecto desde Godot y se compila/firma en **macOS (Xcode)** o mediante runner macOS en **GitHub Actions**. |

---

## Hoja de Ruta de Ingeniería

- [x] **Fase 0 — Fundación 3D & CI Local:** Motor Godot 4.7.2, pipeline Mobile 3D, arquitectura MVC + FSM, pruebas headless y carga JSON.
- [ ] **Fase 1 — Piezas Especiales & Obstáculos:** Bombas rayadas (`LINE_4`), explosivas (`L_OR_T`), bomba arcoíris (`LINE_5_PLUS`), capas de hielo y gelatinas.
- [ ] **Fase 2 — Game Feel (Juice) & Audio:** Shaders de brillo, partículas GPU (`GPUParticles3D`), audio procedural con *pitch* incremental en cascadas y vibración háptica (`Input.vibrate_handheld`).
- [ ] **Fase 3 — Progresión & Herramientas:** Selector de niveles, guardado persistente encriptado (`user://`), sistema de estrellas y editor visual de niveles JSON.
- [ ] **Fase 4 — Producción & Monetización:** Integración de **AdMob** (anuncios recompensados), **Google Play Billing** / **StoreKit 2** detrás de `MonetizationService` y telemetría.
