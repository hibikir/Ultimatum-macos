# Ultimatum U4 — Native macOS App

Native macOS build of the Ultimatum *Ultima IV* engine combining the SDL2/Metal
game viewport with an AppKit/SwiftUI **Britannia Journal**, **Party & Quest**
status panel, **contextual bottom command bar**, and direct mouse support on the
game canvas.

---

## Prerequisites

- **macOS 14+** (Apple Silicon; Xcode Command Line Tools with `clang`, `clang++`, `swiftc`, `xcrun`)
- **SDL2** via Homebrew:
  ```sh
  brew install sdl2
  ```
- **Python 3** (only needed for the optional VGA Upgrade packaging and FM Towns intro extractor scripts)

---

## Expected Local Data Files

Original commercial game data and extracted artwork are **never committed to
git** (all paths below are already in `vendor/ultima4-ios/.gitignore`). Run all
commands from `vendor/ultima4-ios/`.

### 1. Required: Original *Ultima IV* DOS Data

Place your legally obtained DOS *Ultima IV* files in:

```
vendor/ultima4-ios/ultima4/
```

Expected contents include `AVATAR.EXE`, `TITLE.EXE`, `WORLD.MAP`, `*.TLK`,
`*.ULT`, `*.DNG`, `*.CON`, `*.EGA`, `SHAPES.EGA`, `CHARSET.EGA`, etc.
(Alternatively, an unpacked directory or `ultima4.zip` is supported by the engine;
`Makefile.macos` bundles `ultima4/` into `UltimatumU4.app/Contents/Resources/ultima4/`.)

Example:
```sh
mkdir -p ultima4
cp -R /path/to/your/ultima_4/. ultima4/
```

### 2. Optional (Recommended): 256-Color VGA Upgrade

Place the graphics-only VGA upgrade archive at:

```
vendor/ultima4-ios/u4upgrad.zip
```

You can download, SHA-256 verify, and repack only the graphics (stripping legacy
DOS drivers/executables) using Ultimatum's included script:

```sh
ios/prepare-vga-upgrade.sh macos/build/vga-cache
cp macos/build/vga-cache/u4upgrad-graphics.zip u4upgrad.zip
```

`Makefile.macos` bundles `u4upgrad.zip` into
`UltimatumU4.app/Contents/Resources/u4upgrad.zip`. If omitted, the engine
automatically falls back to the original 16-color EGA graphics.

### 3. Optional: FM Towns 15-Bit Intro Artwork

The DOS VGA Upgrade does not replace the intro story scenes, abacus, or Gypsy
Tarot cards. If you own the Fujitsu FM Towns *Ultima IV* CD image (`.cue`/`.bin`,
Mode 1/2352 Track 1), you can extract the 15-bit intro artwork into:

```
vendor/ultima4-ios/graphics/fmtowns/
```

Run the included extractor directly against Track 1 (no disk mounting needed):

```sh
python3 macos/extract-fmtowns-intro.py \
  "/path/to/Ultima IV - Quest of the Avatar (Japan) (Track 1).bin" \
  graphics/fmtowns
```

This generates 11 local PNG overrides (`320×200`):

| File | Replaces | Source in FM Towns Track 1 |
|---|---|---|
| `tree.png` | Opening meadow / stone circle (+ moongate & items sprites) | `/U4OPEN/U4_6.TIF` |
| `portal.png` | Moongate portal scene | `/U4OPEN/U4_7.TIF` |
| `outside.png` | Renaissance fair exterior | `/U4OPEN/U4_8.TIF` |
| `inside.png` | Fairground interior | `/U4OPEN/U4_9.TIF` |
| `wagon.png` | Gypsy wagon | `/U4OPEN/U4_10.TIF` |
| `gypsy.png` | Gypsy fortune teller | `/U4OPEN/U4_11.TIF` |
| `abacus.png` | Gold abacus + white/black beads | `/U4OPEN/U4_TAMA.TIF`, `TAMA_W.TIF`, `TAMA_B.TIF` |
| `honcom.png` | Honesty & Compassion Tarot cards | `/U4OPEN/U4_16.TIF`, `U4_18.TIF` |
| `valjus.png` | Valor & Justice Tarot cards | `/U4OPEN/U4_12.TIF`, `U4_14.TIF` |
| `sachonor.png` | Sacrifice & Honor Tarot cards | `/U4OPEN/U4_13.TIF`, `U4_19.TIF` |
| `spirhum.png` | Spirituality & Humility Tarot cards | `/U4OPEN/U4_17.TIF`, `U4_15.TIF` |

When VGA mode is active and `graphics/fmtowns/<name>.png` exists, `ImageMgr`
loads it automatically; otherwise it falls back cleanly to the original intro
assets.

### Bundled Repository Assets (Automatic)

These directories are already in `vendor/ultima4-ios/` and are copied into
`UltimatumU4.app/Contents/Resources/` automatically during the build:

- `conf/` — XML game, tile, and graphics definitions
- `graphics/ega/`, `graphics/vga/` — dungeon & UI PNG overlays
- `sound/` — sound effects
- `music/hurin/` — Ogg Vorbis soundtrack

---

## Building & Running

From `vendor/ultima4-ios/`:

```sh
make -f macos/Makefile.macos -j8
open macos/build/UltimatumU4.app
```

Or build and launch in one step:

```sh
make -f macos/Makefile.macos run
```

Clean build artifacts (keeps your `ultima4/`, `u4upgrad.zip`, and `graphics/fmtowns/`):

```sh
make -f macos/Makefile.macos clean
```

---

## Runtime Save & Journal Files

At runtime, user data is stored in `~/.xu4/`:

- `~/.xu4/xu4rc` — saved video, audio, and gameplay settings
- `~/.xu4/party.sav`, `monsters.sav`, `outmonst.sav`, `dngmap.sav` — game save files
- `~/.xu4/topics.txt` — auto-recorded Britannia Journal passages and discovered keywords
- `~/.xu4/journal-notebook.dat` — your bookmarks and personal notes

---

## macOS Shortcuts

- `⌘J` — Toggle Britannia Journal sidebar
- `⌘N` — Create a new personal note
- `⌘F` — Search passages, places, notes, and keywords
- `⌘G` (or click the game canvas) — Return keyboard focus to the game
