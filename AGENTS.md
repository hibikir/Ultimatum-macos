## Project

Ultimatum U4 is a native macOS modernization of Ultima IV built on the xu4
engine. Read `docs/GOALS.md` before planning feature work. The emphasis is
automated journaling; features must never reveal information the player has
not discovered.

- Engine and game logic: `src/`
- macOS app layer (SwiftUI/AppKit and the Objective-C++ bridge): `macos/`
- Build: `make -f macos/Makefile.macos -j8` from the repository root. Swift
  compilation may need to run outside restricted sandboxes.
- The project is GPL-2.0-or-later (see `LICENSE` and `NOTICE`). Keep third-party
  notices intact and do not add original Ultima IV game data to the repository.

## Runtime verification

Finish features by exercising the changed flows in the real running app,
including cancellation and return to normal controls. Use an isolated test
adventure so the user's real saves in `~/.xu4/` are preserved. Builds and
unit checks alone do not establish feature completion. Record the evidence and
any remaining coverage gaps honestly.
