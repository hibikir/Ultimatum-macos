# Moongate Almanac & Non-Destructive Dialogue Enhancement Spec

## 1. Philosophy & Goal

Ultima IV's original `.TLK` conversation files were constrained to **288 bytes and 2 custom keywords per NPC** so the game could fit on 1985 floppy disks. That constraint created awkward dead ends — for example, **Luke** in Jhelom says *"I come from Skara Brae and am on my way to Yew,"* yet could only answer `LIGH` and `YEW` (never `SKARA`, `MOON`, or `MOONGATE`).

Even more importantly, vanilla Ultima IV contains **no NPC** who explains the Trammel/Felucca rule or any town's Moongate phase, leaving new players (especially Fighters in Jhelom, Mages in Moonglow, Rangers in Skara Brae, and Shepherds in Magincia) either stranded on islands or forced to read an out-of-game chart.

**Our goal:** keep Ultima IV's world, puzzles, and tone intact while using modern memory and a **non-destructive in-memory dialogue overlay** (`src/dialogue_patches.cpp`) to:
1. Make Moongate travel naturally discoverable in-world through existing canon travelers, mages, and astronomers (**Phase 1 — Implemented**).
2. Turn the Britannia Atlas Lunar Almanac from a pre-solved table into a **discoverable, handwritten almanac** that helps with the puzzle as you learn it (**Phase 2 — Planned**).
3. Establish a clean, extensible home for future dialogue polish (fixing `.TLK` typos/dead keywords, expanding truncated multi-topic NPCs, and enriching companion lore without ever mutating original `.TLK` data files).

---

## 2. Phase 1: Moongate Traveler Dialogue Overlay (Implemented)

### Architecture
- **Files:** `vendor/ultima4-ios/src/dialogue_patches.h`, `vendor/ultima4-ios/src/dialogue_patches.cpp`
- **Hook point:** `CityMapLoader::load()` in `vendor/ultima4-ios/src/maploader.cpp`, immediately after `U4TlkDialogueLoader::load()` populates each `Dialogue*`.
- **Invariants:**
  - Never modifies `.TLK` files on disk.
  - Preserves all original keywords, `ResponsePart::ASK` question triggers, `ResponsePart::END`, and `HUMBLE`/`BRAGGED` flags (extra text is always inserted *before* command parts).
  - Strictly **7-bit ASCII** prose so both Classic 320×200 DOS text rendering and the macOS Retina panel render cleanly.
  - Registers forgiving 4-char aliases (`moon`, `gate`, `trav`, plus specific town names) while using the single word `"moongate"` in prose so the macOS `Mentioned Here` UI surfaces one clean `Moongate` pill without duplicates.
  - Added **Moongates** (`keyword: "moon"`) as a manual-baseline topic in `Ask About ▾` (`src/u4_codex.cpp`), alongside `Rune`, `Mantra`, and `Shrine`, and added `trammel` / `felucca` to `zu4_codex_is_quest_clue()`.
  - Runtime toggle API already exposed: `zu4_dialogue_patches_enabled()` / `zu4_set_dialogue_patches_enabled(bool)` (defaults to `true`).

### Patched Cast (All 8 Phases + Core Law + Timing)

| Town & Phase | NPC | Patch Summary |
| :--- | :--- | :--- |
| **Jhelom** (`2` `🌓` First Quarter — *Fighter start*) | **Luke** | Appends Skara Brae moongate instructions to `NO` answer & Yew instructions to `YEW`; adds `SKAR`, `MOON`/`GATE`/`TRAV` covering Jhelom (`🌓`) → Britain (`🌒`), Yew (`🌔`), Skara Brae (`🌗`). |
| **Moonglow** (`0` `🌑` New Moon — *Mage start*) | **Calabrini** | Mentions west moongate in `JOB`; adds `MOON`/`GATE`/`TRAV`/`BRIT` covering Moonglow (`🌑`) → Britain (`🌒`). |
| **Moonglow** (`0` `🌑`) | **Daranor** | Appends Trammel/Felucca rant to existing `MOON`; adds `GATE`/`TRAM`/`FELU`. |
| **Skara Brae** (`6` `🌗` Last Quarter — *Ranger start*) | **Michaelangelo** | Mentions moongate in `JOUR`; adds `MOON`/`GATE`/`TRAV`/`BRIT` covering Skara Brae (`🌗`) → Britain (`🌒`), Jhelom (`🌓`), Minoc (`🌕`). |
| **Magincia** (`7` `🌘` Waning Crescent — *Shepherd start*) | **Katrina** | Mentions escape by moongate in `SURV` (humility test untouched); adds `ESCA`/`MOON`/`GATE`/`TRAV`/`BRIT` covering Magincia (`🌘`) → Britain (`🌒`). |
| **Britain** (`1` `🌒` Waxing Crescent — *Bard start*) | **Mentor** | Mentions moongate escape in `JOB` (humility test untouched); adds `ESCA`/`MOON`/`GATE`/`TRAV` confirming Magincia (`🌘`) → Britain (`🌒`). |
| **Britain** (`1` `🌒`) | **Iolo** | Adds `MOON`/`GATE`/`TRAV` noting Britain's east gate opens on Waxing Crescent (`🌒`). |
| **Minoc** (`4` `🌕` Full Moon — *Tinker start*) | **Mike Ward** | Mentions moongate in `ROOM`; adds `MOON`/`GATE`/`TRAV` covering Skara Brae (`🌗`) ↔ Minoc (`🌕`) plus a non-spoiler nod to twin full moons. |
| **Yew** (`3` `🌔` Waxing Gibbous — *Druid start*) | **Druid** | Adds `MOON`/`GATE`/`TRAV` covering Yew (`🌔`) → Britain (`🌒`), Jhelom (`🌓`). |
| **Trinsic** (`5` `🌖` Waning Gibbous — *Paladin start*) | **Quix** | Adds `MOON`/`GATE`/`TRAV` noting Trinsic's southern gate opens on Waning Gibbous (`🌖`). |
| **Lycaeum** *(Core Law)* | **Palamar** | Mentions charting the twin moons in `TELE` (preserving `ASK`); adds `MOON`/`GATE`/`TRAM`/`FELU`/`TRAV` teaching the Trammel/Felucca 3× rule and 8-phase cycle. |
| **Vesper** *(Timing Trick)* | **Traveling Dan** | Mentions catching moongates in `TRAV`; adds `MOON`/`GATE` teaching the practical waiting-by-the-gate timing trick. |

---

## 3. Phase 2: Discoverable Lunar Almanac & Gazetteer Integration (Next)

### 3.1 Data Model & Persistence (Zero-Spoiler)
Extend `u4_codex.cpp` (`grimoire.txt`, backward-compatible `U4GRIMOIRE 1` tags) with:
- `uint8_t g_chartedMoongatesMask` (bit `0..7` for phases `0..7`) + per-phase source string `g_moongateSource[8]` (e.g., `"heard from Luke, Jhelom"` or `"stepped through"`).
- `bool g_knowsMoonLaw` (Trammel opens gate, Felucca chooses destination, 3× speed) + source string.
- Persistence tags in `grimoire.txt`:
  - `G <phaseMask>` — charted gate bits discovered via overworld use/observation.
  - `L <0|1>` — moon law learned via experience (e.g., taking 2 distinct gate trips).
- Dialogue-derived discoveries are **also** rebuilt automatically in `zu4_codex_rebuild(const TopicJournal &journal)` from witnessed passages so older saves or newly heard traveler clues populate retroactively.

### 3.2 Automatic Discovery Triggers
A phase `p` (`0..7`) becomes **charted** when ANY of the following happens:
1. **Dialogue extraction (`zu4_codex_rebuild`):** Witnessed passage pairs a town name with its phase phrase (e.g., `"Jhelom"` + `"first quarter"`, `"Moonglow"` + `"new moon"`, `"Minoc"` + `"full moon"`, `"Skara Brae"` + `"last quarter"`, `"Magincia"` + `"waning crescent"`, `"Britain"` + `"waxing crescent"`, `"Yew"` + `"waxing gibbous"`, `"Trinsic"` + `"waning gibbous"`).
2. **Direct overworld observation (`game.cpp` / `movement.cpp`):**
   - Stepping through an open Moongate automatically charts **both** `trammelPhase` (departure town) and `feluccaPhase` (arrival town) — and after 2 distinct gate trips automatically unlocks `g_knowsMoonLaw`!
   - Standing adjacent to / seeing an open Moongate on the overworld charts that gate's `trammelPhase` (departure town).

### 3.3 C API Additions (`src/u4_codex.h`)
```c
int zu4_almanac_is_phase_known(int phase);         /* 1 if charted OR Open Ref mode */
const char *zu4_almanac_phase_source(int phase);   /* e.g. "heard from Luke" / "visited" */
int zu4_almanac_knows_moon_law(void);              /* 1 if learned OR Open Ref mode */
```
*(In `GrimoireMode::openRef`, all 8 phases and the moon law are revealed immediately, keeping one consistent study-mode setting across Grimoire + Almanac — or an explicit Almanac mode toggle in the Atlas header.)*

### 3.4 UI Behavior in Britannia Atlas (`UltimatumReferenceViews.swift`)
- **Map Overlays (`moongateOverlay`):**
  - Uncharted gates show a subtle unlabelled lunar dot when nearby/discovered, or only draw the dashed active travel arc once `knowsMoonLaw` and at least one endpoint is charted (with full map overlay in Open Ref mode).
  - Hover label shows `"Moongate (uncharted)"` for uncharted gates and `"Moongate · First Quarter 🌓 Jhelom"` once charted.
- **Almanac Sidebar (`almanacSidebar`) — Three-Layer Design:**
  - **Printed (Layer 1):** The 8 moon phase symbols & names (`0 🌑 New Moon` … `7 🌘 Waning Crescent`).
  - **Handwritten (Layer 2 — `Bradley Hand` cobalt ink):** Charted town names appear in cobalt ink beside their phase (`Jhelom`, `Skara Brae`); uncharted rows stay blank ruled lines (`—`) until learned. The Trammel/Felucca navigator's note appears in cobalt ink once `knowsMoonLaw` is true (otherwise a faint prompt: *"Speak with astronomers or travelers, or test a blue moongate."*).
  - **Digital (Layer 3):** Live `OPEN` / `DEST` badges and the **Passage Planner** only list charted destinations (or all 8 in Open Ref mode), turning the planner into a genuine assistant for routes *you've already pieced together* rather than a spoiler table.
- **Gazetteer Cross-Reference (`UltimatumTomeView.swift`):**
  - On each of the 8 Virtue Town folios, once that town's Moongate phase is charted, show a handwritten line right in the Virtue Margin Dossier:
    `Moongate: First Quarter (🌓) — heard from Luke`

### 3.5 Optional Overworld Convenience: "Wait for Moon Shift"
- When standing outdoors on the overworld (not in combat, not poisoned), offer a small Layer-3 action in the Atlas Almanac (and/or bottom bar context): **Wait for Next Moon Shift**.
- Advances turns one-by-one using the normal turn loop until either `trammelPhase` or `feluccaPhase` changes, **aborting immediately** if a hostile creature moves nearby, attacks, or party HP drops.

---

## 4. Vanilla `.TLK` Conversation Bug Fixes (Implemented — Ultima IV Upgrade Patch Parity)

Alongside the Moongate traveler overlay, the following original `.TLK` bugs are repaired automatically at load time (`src/dialogueloader_tlk.cpp`, `src/dialogue_patches.cpp`, `src/desktop_journal.cpp`):

- **Unreachable Questions Restored:**
  - **Water** (`Castle Britannia` — `ALTA` lacked `ASK` trigger for *"More?"* / Three-Part Key clue).
  - **Charm** (`Cove` — `AXIO` lacked `ASK` trigger for *"Know ye what they are?"*).
  - **Shamino** (`Skara Brae` — `TRUT` lacked `ASK` trigger for *"Dost thou seek this 'truth'?"*).
  - **Alkerion** (`Minoc` — corrupt `qtrig = 10` prevented *"Seeketh thou?"* after `STON`).
- **`HEALTH` vs `HEAL` Collision Fixed Without Breaking `HEALTH`:**
  - **Calabrini** (`Moonglow`) & **Michelle** (`Serpent's Hold`): exact `"health"` now stays bound to their health response (restoring Michelle's broken `qtrig = HEALTH` *"Art thou well?"* question!), while `"heal"` / `"healer"` / `"healing"` reach their custom healer dialogue and remain distinct in the macOS `Talk` panel.
- **Misspelled / Unreachable Keywords Aliased:**
  - **Estro** (`Lycaeum`): `rese` → `REAS` (*"Research"*).
  - **Poor beggar** (`Yew` jail): `sinn`, `sin` → `SINE` (*"I have sinned."*).
  - **Sniflet** (`Buccaneer's Den`): `hidi` → `HIDE` (*"I am hiding."*).
  - **Singing child** (`Britain`): `ho`, `eyo` → `HO E` (*"Ho eyo he hum!"*, preserving `ASK`).
- **Dummy `"A"` Placeholder Keywords & Clear Text Typos Cleaned:**
  - Skipped dummy `"A"` → `"A"` placeholder keywords in `dialogueloader_tlk.cpp`.
  - Cleaned typos on **Sailor Sam** (`"the the"`), **Serpent's Hold ranger** (`"knowns"`), **White** (`"all thing?"`), **Flatbush** (`"the Calumny's"`), and **Circe** (`"obstacles,the"`).

---

## 5. Future Dialogue Polish Roadmap (Beyond Phase 1 & Upgrade Patch)

Because `dialogue_patches.cpp` is decoupled from `.TLK` files and runs cleanly on city load, it opens up further polish opportunities that keep Ultima IV feeling authentic while smoothing rough 1985 edges:

1. **Lift Remaining 2-Keyword Bottlenecks on Multi-Topic NPCs**
   - NPCs who mention two towns, two people, or a concept + a referral in `JOB`/`KW1` but ran out of slots (like Luke did with Skara Brae vs Yew).
   - **Companions (`Iolo`, `Mariah`, `Geoffrey`, `Jaana`, `Julia`, `Dupre`, `Shamino`, `Katrina`)**: add natural responses for their home town, their class/weapon craft, and their Virtue so talking to companions feels richer before recruiting them.
2. **Cross-Town Rumors for Apothecaries & Equipment**
   - Occasional hints from mages or travelers mentioning which towns have herb shops (`Moonglow`, `Skara Brae`, `Paws`, `Buccaneer's Den`) or rare wares (e.g., Black Pearl being oddly cheap in Buccaneer's Den) to pair organically with the Herbarium price ledger.
3. **Settings Menu Toggle**
   - Wire `zu4_dialogue_patches_enabled()` into a View menu item (*Enhanced Traveler Dialogue*, default ON) if players ever want strict 1985 vanilla traveler dialogue while still keeping the vanilla `.TLK` bug fixes active.
