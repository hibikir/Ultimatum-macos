/*
 * dialogue_patches.cpp
 * Non-destructive, in-memory dialogue overlay for Ultimatum Ultima IV.
 *
 * Original .TLK records on 1985 floppy disks were limited to 288 bytes and two
 * custom keywords per NPC. This module augments select dialogues at load time
 * without modifying any original game data files, preserving all existing
 * keywords, triggers (ASK / END), and humility tests (HUMBLE / BRAGGED).
 */

#include "dialogue_patches.h"

#include <algorithm>
#include <cctype>
#include <string>
#include <vector>

#include "conversation.h"

namespace {

bool g_dialoguePatchesEnabled = true;

std::string toLowerTrim(const std::string &raw) {
    size_t start = 0;
    while (start < raw.size() && std::isspace((unsigned char)raw[start])) ++start;
    size_t end = raw.size();
    while (end > start && std::isspace((unsigned char)raw[end - 1])) --end;
    std::string out = raw.substr(start, end - start);
    std::transform(out.begin(), out.end(), out.begin(),
                   [](unsigned char ch) { return (char)std::tolower(ch); });
    return out;
}

/**
 * Builds a replacement Response that preserves every original text fragment
 * and trailing command trigger (such as ASK, HUMBLE, BRAGGED, END), inserting
 * extraText right after the existing prose and before any commands.
 */
Response *makeAppendedResponse(Response *original, const std::string &extraText) {
    if (!original) return new Response(extraText);
    const std::vector<ResponsePart> &parts = original->getParts();

    std::string combinedText;
    std::vector<ResponsePart> commands;
    for (const ResponsePart &part : parts) {
        if (part.isCommand()) {
            commands.push_back(part);
        } else {
            combinedText += static_cast<std::string>(part);
        }
    }

    if (!combinedText.empty() && !extraText.empty()) {
        char last = combinedText.back();
        char first = extraText.front();
        if (!std::isspace((unsigned char)last) && !std::isspace((unsigned char)first)) {
            combinedText += ' ';
        }
    }
    combinedText += extraText;

    Response *updated = new Response(combinedText);
    for (const ResponsePart &cmd : commands) {
        updated->add(cmd);
    }
    return updated;
}

void appendToKeyword(Dialogue *dlg, const std::string &keyword, const std::string &extraText) {
    if (!dlg || extraText.empty()) return;
    Dialogue::Keyword *existing = (*dlg)[keyword];
    if (!existing || !existing->getResponse()) return;
    Response *updated = makeAppendedResponse(existing->getResponse(), extraText);
    dlg->addKeyword(existing->getKeyword(), updated);
}

void appendToQuestionAnswer(Dialogue *dlg, bool yesAnswer, const std::string &extraText) {
    if (!dlg || !dlg->getQuestion() || extraText.empty()) return;
    Dialogue::Question *q = dlg->getQuestion();
    Response *origYes = q->getResponse(true);
    Response *origNo = q->getResponse(false);
    if (!origYes || !origNo) return;

    Response *newYes = yesAnswer ? makeAppendedResponse(origYes, extraText)
                                 : makeAppendedResponse(origYes, "");
    Response *newNo = yesAnswer ? makeAppendedResponse(origNo, "")
                                : makeAppendedResponse(origNo, extraText);
    dlg->setQuestion(new Dialogue::Question(q->getText(), newYes, newNo));
}

/**
 * Registers one or more keyword aliases sharing a single Response.
 * Existing keywords are left untouched unless overwriteExisting is true.
 */
void addTopicAliases(Dialogue *dlg,
                     const std::vector<std::string> &keywords,
                     const std::string &replyText,
                     bool overwriteExisting = false) {
    if (!dlg || keywords.empty() || replyText.empty()) return;
    std::string formatted = (replyText.front() == '\n') ? replyText : (std::string("\n") + replyText);
    Response *sharedResp = new Response(formatted);
    bool attached = false;
    for (const std::string &kw : keywords) {
        if (!overwriteExisting && (*dlg)[kw] != NULL) {
            continue;
        }
        dlg->addKeyword(kw, sharedResp);
        attached = true;
    }
    if (!attached) {
        delete sharedResp;
    }
}

void attachQuestionTrigger(Dialogue *dlg, const std::string &keyword) {
    if (!dlg) return;
    Dialogue::Keyword *existing = (*dlg)[keyword];
    if (!existing || !existing->getResponse()) return;
    Response *orig = existing->getResponse();
    for (const ResponsePart &part : orig->getParts()) {
        if (part == ResponsePart::ASK) return;
    }
    Response *updated = makeAppendedResponse(orig, "");
    updated->add(ResponsePart::ASK);
    dlg->addKeyword(existing->getKeyword(), updated);
}

void aliasExistingKeyword(Dialogue *dlg,
                          const std::string &existingKeyword,
                          const std::vector<std::string> &aliases) {
    if (!dlg || aliases.empty()) return;
    Dialogue::Keyword *existing = (*dlg)[existingKeyword];
    if (!existing || !existing->getResponse()) return;
    Response *resp = existing->getResponse();
    for (const std::string &alias : aliases) {
        if ((*dlg)[alias] == NULL) {
            dlg->addKeyword(alias, resp);
        }
    }
}

Response *makeReplacedResponse(Response *original,
                               const std::string &from,
                               const std::string &to) {
    if (!original || from.empty()) return NULL;
    const std::vector<ResponsePart> &parts = original->getParts();
    std::string combinedText;
    std::vector<ResponsePart> commands;
    for (const ResponsePart &part : parts) {
        if (part.isCommand()) {
            commands.push_back(part);
        } else {
            combinedText += static_cast<std::string>(part);
        }
    }
    size_t pos = combinedText.find(from);
    if (pos == std::string::npos) return NULL;
    combinedText.replace(pos, from.size(), to);

    Response *updated = new Response(combinedText);
    for (const ResponsePart &cmd : commands) {
        updated->add(cmd);
    }
    return updated;
}

void replaceInKeyword(Dialogue *dlg,
                      const std::string &keyword,
                      const std::string &from,
                      const std::string &to) {
    if (!dlg) return;
    Dialogue::Keyword *existing = (*dlg)[keyword];
    if (!existing || !existing->getResponse()) return;
    Response *updated = makeReplacedResponse(existing->getResponse(), from, to);
    if (updated) {
        dlg->addKeyword(existing->getKeyword(), updated);
    }
}

void replaceInQuestion(Dialogue *dlg,
                       const std::string &from,
                       const std::string &to) {
    if (!dlg || !dlg->getQuestion()) return;
    Dialogue::Question *q = dlg->getQuestion();
    std::string qText = q->getText();
    Response *origYes = q->getResponse(true);
    Response *origNo = q->getResponse(false);
    if (!origYes || !origNo) return;

    bool changed = false;
    size_t pos = qText.find(from);
    if (pos != std::string::npos) {
        qText.replace(pos, from.size(), to);
        changed = true;
    }
    Response *newYes = makeReplacedResponse(origYes, from, to);
    Response *newNo = makeReplacedResponse(origNo, from, to);
    if (newYes || newNo) changed = true;
    if (!changed) return;

    dlg->setQuestion(new Dialogue::Question(
        qText,
        newYes ? newYes : makeAppendedResponse(origYes, ""),
        newNo ? newNo : makeAppendedResponse(origNo, "")));
}

/**
 * Fixes known vanilla Ultima IV .TLK conversation bugs (matching the Ultima IV
 * Upgrade Patch): unreachable questions with missing/corrupt triggers,
 * misspelled or multi-word keywords, and clear text typos.
 */
void applyVanillaConversationBugFixes(const std::string &cityLow,
                                      const std::string &speakerLow,
                                      Dialogue *dlg) {
    // --- 1. Unreachable Questions (qtrig == 0 or invalid qtrig == 10 in .TLK) ---

    // Castle Britannia: Water (well) — ALTA failed to trigger "More?" explaining the 3-part key.
    if ((cityLow == "britannia" || cityLow == "castle britannia") && speakerLow == "water") {
        attachQuestionTrigger(dlg, "alta");
        return;
    }

    // Cove: Charm — AXIO failed to trigger "Know ye what they are?" (Three Principles).
    if (cityLow == "cove" && speakerLow == "charm") {
        attachQuestionTrigger(dlg, "axio");
        return;
    }

    // Skara Brae: Shamino — TRUT failed to trigger "Dost thou seek this 'truth'?".
    if ((cityLow == "skara brae" || cityLow == "skara") && speakerLow == "shamino") {
        attachQuestionTrigger(dlg, "trut");
        return;
    }

    // Minoc: Alkerion — corrupt qtrig byte (10) prevented "Seeketh thou?" after STON.
    if (cityLow == "minoc" && speakerLow == "alkerion") {
        attachQuestionTrigger(dlg, "ston");
        return;
    }

    // --- 2. Misspelled / Unreachable Keywords ---

    // Lycaeum: Estro — JOB says "Research", KW1 misspelled "REAS".
    if (cityLow == "lycaeum" && speakerLow == "estro") {
        aliasExistingKeyword(dlg, "reas", {"rese"});
        return;
    }

    // Yew: poor beggar in jail — JOB says "I have sinned.", KW1 misspelled "SINE".
    if (cityLow == "yew" && speakerLow.find("beggar") != std::string::npos) {
        aliasExistingKeyword(dlg, "sine", {"sinn", "sin"});
        return;
    }

    // Buccaneer's Den: Sniflet — JOB says "I am hiding.", KW1 is "HIDE".
    if ((cityLow == "buccaneers den" || cityLow == "buccaneer's den") && speakerLow == "sniflet") {
        aliasExistingKeyword(dlg, "hide", {"hidi"});
        return;
    }

    // Britain: singing child — SING says "Ho eyo he hum!", KW2 has a space ("HO E").
    if (cityLow == "britain" && speakerLow == "a child") {
        aliasExistingKeyword(dlg, "ho e", {"ho", "eyo"});
        return;
    }

    // --- 3. Clear Vanilla Text Typos ---

    // Trinsic: Sailor Sam — "I sail the the seas of Britannia!"
    if (cityLow == "trinsic" && speakerLow == "sailor sam") {
        replaceInKeyword(dlg, "job", "the the ", "the ");
        return;
    }

    // Serpent's Hold: training ranger — "she knowns much!"
    if ((cityLow == "serpents hold" || cityLow == "serpent's hold") &&
        (speakerLow == "a ranger." || speakerLow == "a ranger")) {
        replaceInQuestion(dlg, "knowns", "knows");
        return;
    }

    // Skara Brae: White — "Art thou fearless in all thing?"
    if ((cityLow == "skara brae" || cityLow == "skara") && speakerLow == "white") {
        replaceInQuestion(dlg, "all thing?", "all things?");
        return;
    }

    // Vesper: Flatbush — "I am the Calumny's favorite!"
    if (cityLow == "vesper" && speakerLow == "flatbush") {
        replaceInKeyword(dlg, "mage", "the Calumny's", "Calumny's");
        return;
    }

    // Cove: Circe — missing space "obstacles,the truth"
    if (cityLow == "cove" && speakerLow == "circe") {
        replaceInKeyword(dlg, "part", "obstacles,the", "obstacles, the");
        return;
    }
}

void applyMoongateTravelerPatches(const std::string &cityLow,
                                  const std::string &speakerLow,
                                  Dialogue *dlg) {
    // 1. Jhelom (Phase 2: First Quarter — Fighter start): Luke
    // Canon traveler from Skara Brae bound for Yew; lifts the 2-keyword limit
    // so he can speak of both Skara Brae and Yew and explain Jhelom's moongate.
    if (cityLow == "jhelom" && speakerLow == "luke") {
        appendToQuestionAnswer(
            dlg, true,
            "The moongate made swift passage between our isles.");
        appendToQuestionAnswer(
            dlg, false,
            "Shouldst thou wish to see it, wait by the moongate outside Jhelom when Trammel shows first quarter, and step through when Felucca reaches last quarter!");
        appendToKeyword(
            dlg, "yew",
            "I await the moongate outside town: when Trammel shows first quarter and Felucca waxes gibbous, it shall carry me straight to Yew's woods.");
        addTopicAliases(
            dlg, {"skar"},
            "'Tis a spiritual city upon the western isle. To reach it from Jhelom, step into our moongate when Trammel stands at first quarter and Felucca shows last quarter.");
        addTopicAliases(
            dlg, {"moon", "gate", "trav"},
            "I travel Britannia by moongate. Jhelom's gate opens when Trammel shows first quarter; step through on waxing crescent for Britain, waxing gibbous for Yew, or last quarter for Skara Brae.");
        return;
    }

    // 2. Moonglow (Phase 0: New Moon — Mage start): Calabrini
    if (cityLow == "moonglow" && speakerLow == "calabrini") {
        appendToKeyword(
            dlg, "job",
            "Many mages arrive and depart by the moongate west of town.");
        addTopicAliases(
            dlg, {"moon", "gate", "trav", "brit"},
            "Moonglow's moongate shimmers west of our walls whenever Trammel is dark at new moon. Step into it while Felucca shows waxing crescent to reach Britain and Lord British's castle!");
        return;
    }

    // 3. Moonglow (Phase 0): Daranor (already has MOON)
    if (cityLow == "moonglow" && speakerLow == "daranor") {
        appendToKeyword(
            dlg, "moon",
            "Watch them mock us! Slow Trammel opens each blue moongate in turn, while swift Felucca laughs and hurls travelers wherever its phase points!");
        addTopicAliases(
            dlg, {"gate", "tram", "felu"},
            "Trammel opens the gate, Felucca chooses the shore! Eight phases, eight gates, and both moons conspire against me!");
        return;
    }

    // 4. Skara Brae (Phase 6: Last Quarter — Ranger start): Michaelangelo
    if ((cityLow == "skara brae" || cityLow == "skara") && speakerLow == "michaelangelo") {
        appendToKeyword(
            dlg, "jour",
            "From our misty isle, most journeys begin at the moongate.");
        addTopicAliases(
            dlg, {"moon", "gate", "trav", "brit"},
            "Skara Brae's moongate opens when Trammel stands at last quarter. Step through on waxing crescent for Britain, first quarter for Jhelom, or full moon for Minoc.");
        return;
    }

    // 5. Magincia (Phase 7: Waning Crescent — Shepherd start): Katrina
    // Keeps her humility test question untouched.
    if (cityLow == "magincia" && speakerLow == "katrina") {
        appendToKeyword(
            dlg, "surv",
            "Those few who fled this ruined isle escaped through the moongate.");
        addTopicAliases(
            dlg, {"esca", "moon", "gate", "trav", "brit"},
            "Magincia's moongate appears near these ruins when Trammel wanes to a crescent. Step through when Felucca shows waxing crescent to reach Britain upon the mainland.");
        return;
    }

    // 6. Britain (Phase 1: Waxing Crescent — Bard start / hub): Mentor
    // Keeps his humility test question untouched.
    if (cityLow == "britain" && speakerLow == "mentor") {
        appendToKeyword(
            dlg, "job",
            "I fled the ruins by moongate to reach Britain.");
        addTopicAliases(
            dlg, {"esca", "moon", "gate", "trav"},
            "When Magincia fell, I waited for Trammel's waning crescent to open its moongate and stepped through as Felucca showed waxing crescent, emerging just east of Britain.");
        return;
    }

    // 7. Britain (Phase 1): Iolo
    if (cityLow == "britain" && speakerLow == "iolo") {
        addTopicAliases(
            dlg, {"moon", "gate", "trav"},
            "Many travelers pass through the moongate just east of Britain. It opens whenever Trammel shows waxing crescent; watch swift Felucca to choose thy destination across the realm!");
        return;
    }

    // 8. Minoc (Phase 4: Full Moon — Tinker start): Mike Ward
    if (cityLow == "minoc" && speakerLow == "mike ward") {
        appendToKeyword(
            dlg, "room",
            "By moongate, across the whole breadth of Britannia!");
        addTopicAliases(
            dlg, {"moon", "gate", "trav"},
            "I came from Skara Brae's last-quarter moongate to Minoc's gate, which answers to the full moon. Yet beware stepping in when both moons stand full, for strange tales follow twin full moons!");
        return;
    }

    // 9. Yew (Phase 3: Waxing Gibbous — Druid start): Druid (wandering druid)
    if (cityLow == "yew" && speakerLow == "druid") {
        addTopicAliases(
            dlg, {"moon", "gate", "trav"},
            "The moongate outside Yew opens beneath Trammel's waxing gibbous moon. Step through on waxing crescent for Britain, or first quarter to visit the fighters of Jhelom.");
        return;
    }

    // 10. Trinsic (Phase 5: Waning Gibbous — Paladin start): Quix
    if (cityLow == "trinsic" && speakerLow == "quix") {
        addTopicAliases(
            dlg, {"moon", "gate", "trav"},
            "A wandering mage relies on the moongates. South of Trinsic's walls our gate opens under Trammel's waning gibbous moon, far swifter than hiring a ship!");
        return;
    }

    // 11. Lycaeum (Observatory — Core Trammel/Felucca Law): Palamar
    if (cityLow == "lycaeum" && speakerLow == "palamar") {
        appendToKeyword(
            dlg, "tele",
            "With it I have charted the twin moons and their moongates.");
        addTopicAliases(
            dlg, {"moon", "gate", "tram", "felu", "trav"},
            "Listen well: eight moongates circle Britannia, one for each phase of the moons. Slow Trammel governs where a blue gate opens; swifter Felucca turns three times as fast and chooses which town's gate it leads unto, from new moon at Moonglow around to waning crescent at Magincia!");
        return;
    }

    // 12. Vesper (Practical Timing Trick): Traveling Dan
    if (cityLow == "vesper" && speakerLow == "traveling dan") {
        appendToKeyword(
            dlg, "trav",
            "And I know how to catch a moongate without walking thy boots thin!");
        addTopicAliases(
            dlg, {"moon", "gate"},
            "Here is my trick for moongates: arrive outside town as Trammel nears that gate's phase, then wait patiently beside the blue shimmer. Felucca cycles three times faster, so thy destination will roll around before Trammel moves on!");
        return;
    }
}

} // namespace

bool zu4_dialogue_patches_enabled(void) {
    return g_dialoguePatchesEnabled;
}

void zu4_set_dialogue_patches_enabled(bool enabled) {
    g_dialoguePatchesEnabled = enabled;
}

void zu4_apply_city_dialogue_patches(const std::string &cityName, Dialogue *dlg) {
    if (!dlg) return;
    std::string cityLow = toLowerTrim(cityName);
    std::string speakerLow = toLowerTrim(dlg->getName());
    if (cityLow.empty() || speakerLow.empty()) return;

    // Always repair broken vanilla .TLK triggers, typos, and misspelled keywords.
    applyVanillaConversationBugFixes(cityLow, speakerLow, dlg);

    if (g_dialoguePatchesEnabled) {
        applyMoongateTravelerPatches(cityLow, speakerLow, dlg);
    }
}
