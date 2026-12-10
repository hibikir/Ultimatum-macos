# UI Standards

Ultimatum U4 has two kinds of interface, with deliberately different visual
languages. Keeping them distinct is the core UI rule.

## The conceit

We are not role-playing the Avatar. We are role-playing **a person playing
Ultima IV when it launched in 1985**, on a computer that is far too good for
the era. The screen is the game. The desk beside it holds everything that
came in the box.

## 1. The main window: the workstation

The main window holds the xu4 viewport and everything needed to play moment
to moment:

- party status (character HP and the like)
- talking to characters
- saving and loading the game
- the command bar
- buttons at the top that open the map and the books

**Visual language:** modernized but **digital and old-school**. It should read
as a retro-futurist workstation screen, a computer interface of the era
imagined with modern fidelity. It should **not** look like a modern Mac app:
no system-standard controls, translucency or default SwiftUI styling.

Rules:
- The game viewport stays the visual center. Side panels and bars frame it.
- Conversation is plain text with a serif face. Status readouts (roster, gear,
  bag) are monospace.
- Keycap-style buttons with the key shown, where a keyboard command exists.
- The workstation palette and typography live in
  `macos/UltimatumDesktopUI.swift` and must not be mixed with the book theme.

## 2. The feelies: books and maps beside the game

"Feelies" were the physical extras that shipped in game boxes. Ultima IV came
with a spellbook, a cloth map, a history of Britannia and more. Ours are the
same objects, living **outside the main window** as their own detached
windows:

| Feelie | Based on |
|---|---|
| History of Britannia / Quest Codex | the history book that shipped with the game |
| Book of Mystic Wisdom (spellbook, herbarium) | the spellbook |
| Britannia Atlas and Moongate Almanac | the cloth map |
| Gazetteer, Chronicle and Field Notes | the notes a player kept on paper |

**Visual language:** skeuomorphic. A feelie should look like the physical
object it stands for: paper, parchment, cloth, ink, handwriting. This is the
opposite of the workstation style. The feelie theme (`BookTheme`) belongs
only to feelies.

### How we go beyond the real thing

A feelie is as close to the era's object as makes sense, but we cheat where
the screen allows it:

- **Higher quality** than the 1985 originals.
- **More room to fill in.** Books have blanks, dossiers and fill-in fields
  that the player completes by playing.
- **Connected to the running game.** The atlas reflects the game you are
  playing, and spells can be mixed from the spellbook.
- **Resizable and rearrangeable** where a real object would be fixed.
- **Automatic cross-referencing.** On paper this would be miserable for most
  players. For us it is free, so we do it everywhere.

### Discovery rule

Feelies fill in only from what the player has found. Blank fields stay blank.
Nothing is pre-solved. See the authenticity boundary in
[GOALS.md](GOALS.md).

## Choosing where a feature goes

- Needed during play, moment to moment? Put it in the **main window**, in the
  workstation style.
- Reference, planning or record-keeping that a player would have looked up in
  the box or on paper? Make it a **feelie**, in the skeuomorphic style.
- Shortcuts that open feelies belong in the main window. The feelie itself
  never takes over the main window.
