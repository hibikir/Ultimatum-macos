# Ultimatum U4: Goals and Quality-of-Life Direction

Ultimatum U4 is a **modernization of Ultima IV for the Mac**, built on the xu4
engine. Its emphasis is **automated journaling**: the game keeps the Avatar's
notes so the player doesn't have to. Everything else supports that goal or
removes obstacles that stop a new player from getting started.

This is a mod of a game we don't own. No original game data is shipped.

## Vision

The aim is a game that plays like a modern retro RPG, in the spirit of the
quality-of-life in the Ocarina of Time remake or Outer Wilds, while still being
the actual late-80s game underneath. Its rules, world and puzzles don't change.

Ultima IV was designed around out-of-game material: the manual, the maps, the
cloth map, the notes players kept on paper. Modern games like Tunic and Mina
the Hollower bring that material inside the game. We do the same, but instead
of a NES-style pamphlet, the companion material is a **magical workbook**:
journal and quest-log features you'd expect from a game like Skyrim, presented
as **feelies**, the books and maps that shipped in game boxes of the era,
rather than as menus. How feelies and the main window differ is covered in
[UI_STANDARDS.md](UI_STANDARDS.md).

## Guiding principles

- Preserve the rules, information, timing and player agency of *Ultima IV*.
- Record only what the player has actually encountered. Never reveal
  undiscovered topics, locations, runes, mantras, recipes or answers.
- Reduce bookkeeping and out-of-game note-taking, not intellectual discovery.
- Make assistance that changes the original experience opt-in.
- Never mutate the original game data files. Enhancements are runtime overlays.

> The working rule: **reduce bookkeeping and friction, but never solve
> Britannia's mysteries on the player's behalf.**

## Current focus

### 1. Automatic journal (the main feature)

The Britannia Journal records conversations and discoveries as the player
plays. User data lives in `~/.xu4/` (see [macos/README.md](../macos/README.md)).

- **Automatic recording** of dialogue passages and discovered keywords
  (`topics.txt`), grouped by location and speaker, with each NPC kept as one
  continuous record.
- **Search** across passages, places, people, notes and keywords (`⌘F`).
- **Bookmarks and personal notes** (`journal-notebook.dat`, `⌘N`). Player
  writing never changes recorded text and never teaches the game new keywords.
- **Topic navigation.** Discovered keywords can be reused in the current
  conversation when valid.
- **Quest tracking across characters.** Quest codex entries (virtues, runes,
  mantras, shrines, stones, companions) are assembled from clues heard from
  different NPCs, including referrals ("ask Cricket") and Y/N follow-up
  answers that upgrade an earlier teaser. Leads show as complete only when the
  player has the answer, and nothing is filled in ahead of discovery.

Ideas not yet done:
- Message filters for movement, combat rolls and routine confirmations.
- Recording signs, books, visions and inscriptions.
- Unread indicators for newly recorded clues.
- Plain-text export of the journal.

### 2. The Study Desk (feelie-style companion books)

The journal's information is presented through a set of in-world books that
open from the Study Desk. Each one shows only what the player has found.

- **Quest Codex:** virtues, leads and relics.
- **Gazetteer:** per-town dossiers with merchants, wares and prices, and a
  Town Directory. Reagent prices and harvests are annotated automatically.
- **Britannia Atlas and Moongate Almanac.** Overworld coordinates and the Atlas
  marker stay hidden until the party owns a Sextant.
- **Book of Mystic Wisdom:** spellbook, herbarium and reagent mixing.

### 3. Moongate discovery for new players

Vanilla Ultima IV has no NPC who explains moongates or the Trammel/Felucca
rule. A new character who starts on an island (Fighters in Jhelom, Mages in
Moonglow, Rangers in Skara Brae, Shepherds in Magincia) can be stuck with no
in-game hint about how to reach the mainland.

A non-destructive in-memory dialogue overlay (`src/dialogue_patches.cpp`)
adds moongate hints to existing travelers, mages and astronomers, and the
Moongates topic is available in the journal. It never changes `.TLK` files.

Still to do: make the Moongate Almanac fill in as the player learns each gate
(Phase 2 of the spec). Details and the full patched cast are in
[MOONGATE_ALMANAC_AND_DIALOGUE_SPEC.md](MOONGATE_ALMANAC_AND_DIALOGUE_SPEC.md).

### 4. Small Mac conveniences

Keyboard shortcuts, a contextual bottom command bar, party and quest status
panels and direct mouse support on the game canvas, all in the SwiftUI/AppKit
layer under `macos/`.

## Possible future work

- Spell castability explanations and visible reagent counts.
- Optional reagent shopping list from favorite spells.
- Optional virtue history that records witnessed gains and losses without
  showing hidden numbers.
- Optional coordinates and a discovery-gated moongate cycle view.
- Fixing `.TLK` typos and dead keywords through the dialogue overlay.

## Authenticity boundary

Features must not:

- Reveal conversation topics the player has not encountered.
- Reveal map locations, recipes, runes, mantras or quest solutions early.
- Display hidden virtue scores by default.
- Automate choices with moral or strategic consequences.
- Change combat probabilities, resource costs or world rules unless added as
  an explicitly separate gameplay option.
