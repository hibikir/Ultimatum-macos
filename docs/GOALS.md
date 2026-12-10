# Ultimatum U4: Goals and Quality-of-Life Direction

Ultimatum U4 is a **modernization of Ultima IV for the Mac**, built on the xu4
engine. Its emphasis is **automated journaling**: the game should keep the
Avatar's notes so the player doesn't have to. The rest of the quality-of-life
work supports that goal or removes obstacles that stop a new player from
getting started.

This is a mod of a game we don't own. No original game data is shipped.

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
- **Study Desk** of companion books: Quest Codex, Gazetteer (per-town
  dossiers with merchants, wares and prices, and a Town Directory), Britannia
  Atlas and Moongate Almanac, and the Book of Mystic Wisdom (spellbook,
  herbarium and mixing). Each shows only what the player has found. Overworld
  coordinates and the Atlas marker stay hidden until the party owns a Sextant.

Ideas not yet done:
- Message filters for movement, combat rolls and routine confirmations.
- Recording signs, books, visions and inscriptions.
- Unread indicators for newly recorded clues.
- Plain-text export of the journal.
- A discoverable Moongate Almanac that fills in as the player learns each gate
  (Phase 2 of the moongate spec).

### 2. Moongate discovery for new players

Vanilla Ultima IV has no NPC who explains moongates or the Trammel/Felucca
rule. A new character who starts on an island (Fighters in Jhelom, Mages in
Moonglow, Rangers in Skara Brae, Shepherds in Magincia) can be stuck with no
in-game hint about how to reach the mainland.

A non-destructive in-memory dialogue overlay (`src/dialogue_patches.cpp`)
adds moongate hints to existing travelers, mages and astronomers, and the
Moongates topic is available in the journal. It never changes `.TLK` files.

Details and the full patched cast are in
[MOONGATE_ALMANAC_AND_DIALOGUE_SPEC.md](MOONGATE_ALMANAC_AND_DIALOGUE_SPEC.md).

### 3. Small Mac conveniences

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
