## Project

Ultimatum U4 is a native macOS modernization of Ultima IV built on the xu4
engine. Read `docs/GOALS.md` before planning feature work, and
`docs/UI_STANDARDS.md` before changing any UI. The emphasis is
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

## Commit messages

Write commit messages so that someone reading only `git log` can tell what
changed and why, without opening the diff.

- Keep commits focused: one feature or fix per commit. Do not bundle unrelated
  changes (for example a new journal feature, a dialogue fix and a refactor).
  Split them.
- Subject line: imperative mood, about 72 characters, naming the user-visible
  change ("Add Gazetteer town dossiers"), not a list of everything touched.
- Include a body (blank line after the subject) for anything beyond a trivial
  change. Use short bullets covering:
  - **What** changed, at feature level, including each distinct feature or fix
    in the commit.
  - **Why**: the player problem or goal it serves, and any
    information-discovery rule it relies on (what is revealed, and when).
  - **Where**: the main files or modules involved (for example
    `src/u4_codex.cpp`, `macos/UltimatumTomeView.swift`).
  - **Behavior or data changes**: new or changed save and journal files under
    `~/.xu4/`, format changes, migrations, and anything that affects existing
    saves.
  - **Verification**: how it was exercised (see Runtime verification) and any
    known gaps or follow-ups.
- Say explicitly when a change removes code or files, and what replaced it.
- Do not use vague subjects such as "fixes", "updates" or "misc".
