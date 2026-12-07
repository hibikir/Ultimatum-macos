/*
 * u4_codex.cpp
 * Zero-spoiler, Ultima IV-aware Quest Codex, Virtue Dossier, Active Leads,
 * and Meaningful Quest Topic extractor.
 *
 * Operates strictly on passages already observed by the player (TopicJournal)
 * plus live SaveGame state — never reads unread .tlk data or spoils answers.
 */

#include "u4_codex.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <fstream>
#include <set>
#include <string>
#include <vector>

#include "context.h"
#include "location.h"
#include "map.h"
#include "names.h"
#include "player.h"
#include "savegame.h"
#include "topicjournal.h"

namespace {

struct ClueRecord {
    std::string category;
    std::string speaker;
    std::string place;
    std::string text;
};

struct DeedRecord {
    bool isPositive;
    std::string text;
};

struct VirtueRecord {
    int index;
    std::string name;
    std::string town;
    std::string companion;
    std::string stoneName;
    std::string mantra;
    std::string mantraSource;
    std::string hawkwindNote;
    bool readyForShrine;
    bool hasRune;
    bool hasStone;
    bool isAvatar;
    bool hasCompanion;
    std::vector<ClueRecord> clues;
    std::vector<DeedRecord> deeds;
};

struct QuestItemRecord {
    int index;
    std::string title;
    std::string group;
    std::string status;
    std::string detail;
    bool discovered;
    bool completed;
    std::vector<ClueRecord> clues;
};

struct LeadRecord {
    std::string targetName;
    std::string topic;
    std::string fromSpeaker;
    std::string fromPlace;
    std::string text;
    bool completed;
};

struct AskTopicRecord {
    std::string keyword;
    std::string title;
    std::string group;
};

struct VirtueMeta {
    const char *name;
    const char *town;
    const char *townMatch;
    const char *companion;
    const char *stoneName;
    const char *stoneWord;
    const char *dungeonWord;
};

static const VirtueMeta kVirtueMeta[8] = {
    { "Honesty",      "Moonglow",        "moonglow", "Mariah",  "Blue",   "blue",   "deceit"   },
    { "Compassion",   "Britain",         "britain",  "Iolo",    "Yellow", "yellow", "despise"  },
    { "Valor",        "Jhelom",          "jhelom",   "Geoffrey","Red",    "red",    "destard"  },
    { "Justice",      "Yew",             "yew",      "Jaana",   "Green",  "green",  "wrong"    },
    { "Sacrifice",    "Minoc",           "minoc",    "Julia",   "Orange", "orange", "covetous" },
    { "Honor",        "Trinsic",         "trinsic",  "Dupre",   "Purple", "purple", "shame"    },
    { "Spirituality", "Skara Brae",      "skara",    "Shamino", "White",  "white",  "hythloth" },
    { "Humility",     "Magincia/Vesper", "magincia", "Katrina", "Black",  "black",  "abyss"    }
};

enum QuestIdx {
    Q_BELL = 0,
    Q_BOOK,
    Q_CANDLE,
    Q_THREE_PART_KEY,
    Q_WORD_OF_PASSAGE,
    Q_ABYSS_CODEX,
    Q_MANDRAKE,
    Q_NIGHTSHADE,
    Q_SEXTANT,
    Q_MYSTIC_GEAR,
    Q_SILVER_HORN,
    Q_WHEEL,
    Q_SKULL,
    Q_BALLOON,
    Q_COUNT
};

struct QuestItemSpec {
    const char *title;
    const char *group;
};

static const QuestItemSpec kQuestSpecs[Q_COUNT] = {
    { "Bell of Courage",          "Great Quest" },
    { "Book of Truth",            "Great Quest" },
    { "Candle of Love",           "Great Quest" },
    { "Three-Part Key & Altars",  "Great Quest" },
    { "Word of Passage",          "Great Quest" },
    { "Stygian Abyss & Codex",    "Great Quest" },
    { "Mandrake Root",            "Reagents & Lore" },
    { "Nightshade",               "Reagents & Lore" },
    { "Sextant",                  "Reagents & Lore" },
    { "Mystic Arms & Armor",      "Reagents & Lore" },
    { "Silver Horn",              "Reagents & Lore" },
    { "Wheel of the HMS Cape",    "Reagents & Lore" },
    { "Skull of Mondain",         "Reagents & Lore" },
    { "Hot-Air Balloon",          "Reagents & Lore" }
};

struct AskConceptSpec {
    const char *keyword;
    const char *title;
    const char *group;
    const char *detectWord;
    bool inManualBaseline;
};

static const AskConceptSpec kAskConcepts[] = {
    { "rune",         "Rune",         "Quest",   "rune",       true  },
    { "mantra",       "Mantra",       "Quest",   "mantra",     true  },
    { "shrine",       "Shrine",       "Quest",   "shrine",     true  },
    { "stone",        "Stone",        "Quest",   "stone",      false },
    { "bell",         "Bell",         "Quest",   "bell",       false },
    { "book",         "Book",         "Quest",   "book",       false },
    { "candle",       "Candle",       "Quest",   "candle",     false },
    { "word",         "Word",         "Quest",   "word",       false },
    { "key",          "Key",          "Quest",   "key",        false },
    { "altar",        "Altar",        "Quest",   "altar",      false },
    { "codex",        "Codex",        "Quest",   "codex",      false },
    { "abyss",        "Abyss",        "Quest",   "abyss",      false },
    { "axiom",        "Axiom",        "Quest",   "axiom",      false },
    { "mandrake",     "Mandrake",     "Reagent", "mandrake",   true  },
    { "nightshade",   "Nightshade",   "Reagent", "nightshade", true  },
    { "sextant",      "Sextant",      "Reagent", "sextant",    false },
    { "mystic",       "Mystic",       "Reagent", "mystic",     false },
    { "horn",         "Horn",         "Reagent", "horn",       false },
    { "wheel",        "Wheel",        "Reagent", "wheel",      false },
    { "skull",        "Skull",        "Reagent", "skull",      false },
    { "honesty",      "Honesty",      "Virtue",  "honesty",    false },
    { "compassion",   "Compassion",   "Virtue",  "compassion", false },
    { "valor",        "Valor",        "Virtue",  "valor",      false },
    { "justice",      "Justice",      "Virtue",  "justice",    false },
    { "sacrifice",    "Sacrifice",    "Virtue",  "sacrifice",  false },
    { "honor",        "Honor",        "Virtue",  "honor",      false },
    { "spirituality", "Spirituality", "Virtue",  "spirituality", false },
    { "humility",     "Humility",     "Virtue",  "humility",   false }
};

// Notable referral targets across Britannia (used only to link "Ask X" clues
// to the target person once the player has actually heard the referral).
static const char *const kKnownLeadTargets[] = {
    "Cricket", "Julio", "Blissful", "Nostro", "Aesop", "Zorin", "Antos",
    "Zircon", "Heywood", "Faultless", "Demitry", "Barren", "Alkerion",
    "Mischief", "Garam", "Ambule", "Talfourd", "Kline", "Virgil",
    "Swindrik", "Chuckles", "Singsong", "Nate", "Sentri", "Shamino",
    "Dupre", "Iolo", "Mariah", "Geoffrey", "Jaana", "Julia", "Katrina",
    "Hawkwind", "Lord British"
};

bool g_visitedCastleBritannia = false;
uint32_t g_discoveredDeedsMask = 0;
VirtueRecord g_virtues[8];
QuestItemRecord g_questItems[Q_COUNT];
std::vector<LeadRecord> g_leads;
std::vector<AskTopicRecord> g_askableTopics;

const char *const kDeedsFilename = "deeds.txt";

struct DeedDef {
    int action;
    uint32_t bit;
    uint8_t virtueMask;
    bool isPositive;
    bool logOnlyOnce;
    const char *deedText;
    const char *logText;
};

static const DeedDef kDeedDefs[] = {
    { KA_DIDNT_CHEAT_REAGENTS, 1u << 0,  (1u<<0)|(1u<<3)|(1u<<5), true,  false,
      "Paying blind reagent merchants fairly",
      "Fair dealing with a blind merchant upholds Honesty, Justice, and Honor." },
    { KA_CHEAT_REAGENTS,       1u << 1,  (1u<<0)|(1u<<3)|(1u<<5), false, false,
      "Cheating a blind reagent merchant",
      "Underpaying a blind merchant weighs heavily against Honesty, Justice, and Honor." },
    { KA_STOLE_CHEST,          1u << 2,  (1u<<0)|(1u<<3)|(1u<<5), false, false,
      "Taking chests inside towns",
      "Taking chests that are not yours weighs against Honesty, Justice, and Honor." },
    { KA_FOUND_ITEM,           1u << 3,  (1u<<5),                 true,  false,
      "Finding runes, stones, and quest relics",
      "Uncovering a quest relic uplifts Honor." },
    { KA_GAVE_TO_BEGGAR,       1u << 4,  (1u<<1),                 true,  false,
      "Giving gold to beggars",
      "Sharing gold with the poor uplifts Compassion." },
    { KA_GAVE_ALL_TO_BEGGAR,   1u << 4,  (1u<<1),                 true,  false,
      "Giving gold to beggars",
      "Sharing gold with the poor uplifts Compassion." },
    { KA_SPARED_GOOD,          1u << 5,  (1u<<1)|(1u<<3),         true,  false,
      "Sparing non-evil creatures",
      "Showing mercy to non-evil creatures uplifts Compassion and Justice." },
    { KA_FLED_GOOD,            1u << 5,  (1u<<1)|(1u<<3),         true,  false,
      "Sparing non-evil creatures",
      "Turning away from non-evil creatures uplifts Compassion and Justice." },
    { KA_ATTACKED_GOOD,        1u << 6,  (1u<<1)|(1u<<3)|(1u<<5), false, false,
      "Attacking townsfolk or non-evil beings",
      "Attacking peaceful or non-evil beings harms Compassion, Justice, and Honor." },
    { KA_KILLED_EVIL,          1u << 7,  (1u<<2),                 true,  true,
      "Slaying evil foes in battle",
      "Standing firm against evil foes builds Valor." },
    { KA_FLED_EVIL,            1u << 8,  (1u<<2),                 false, false,
      "Fleeing from evil foes",
      "Fleeing from evil foes tests thy Valor." },
    { KA_HEALTHY_FLED_EVIL,    1u << 9,  (1u<<2)|(1u<<4),         false, false,
      "Fleeing evil while healthy",
      "Fleeing evil while still healthy diminishes Valor and Sacrifice." },
    { KA_DONATED_BLOOD,        1u << 10, (1u<<4),                 true,  false,
      "Donating blood at healers",
      "Giving of thy blood at a healer strengthens Sacrifice." },
    { KA_DIDNT_DONATE_BLOOD,   1u << 11, (1u<<4),                 false, false,
      "Refusing to donate blood",
      "Refusing to give blood when asked weakens Sacrifice." },
    { KA_HAWKWIND,             1u << 12, (1u<<6),                 true,  false,
      "Consulting Hawkwind & meditating at shrines",
      "Contemplation with Hawkwind deepens Spirituality." },
    { KA_MEDITATION,           1u << 12, (1u<<6),                 true,  false,
      "Consulting Hawkwind & meditating at shrines",
      "Meditating at a shrine deepens Spirituality." },
    { KA_BAD_MANTRA,           1u << 13, (1u<<6),                 false, false,
      "Chanting an incorrect mantra",
      "Chanting the wrong mantra clouds Spirituality." },
    { KA_HUMBLE,               1u << 14, (1u<<7),                 true,  false,
      "Answering NPC questions humbly",
      "Speaking with modesty deepens Humility." },
    { KA_BRAGGED,              1u << 15, (1u<<7),                 false, false,
      "Boasting when questioned",
      "Boasting diminishes Humility." },
    { KA_USED_SKULL,           1u << 16, 0xFF,                    false, false,
      "Using the Skull of Mondain",
      "Unleashing the Skull of Mondain stains all Eight Virtues." },
    { KA_DESTROYED_SKULL,      1u << 17, 0xFF,                    true,  false,
      "Destroying the Skull of Mondain",
      "Destroying the Skull of Mondain elevates all Eight Virtues." }
};

void rebuildVirtueDeeds() {
    for (int v = 0; v < 8; ++v) {
        g_virtues[v].deeds.clear();
    }
    uint32_t addedBits = 0;
    for (const auto &def : kDeedDefs) {
        if ((g_discoveredDeedsMask & def.bit) == 0) continue;
        if (addedBits & def.bit) continue;
        addedBits |= def.bit;
        for (int v = 0; v < 8; ++v) {
            if (def.virtueMask & (1u << v)) {
                g_virtues[v].deeds.push_back({def.isPositive, def.deedText});
            }
        }
    }
}

void saveDeedsFile(const std::string &saveDirectory) {
    if (saveDirectory.empty()) return;
    std::ofstream out(saveDirectory + kDeedsFilename, std::ios::trunc);
    if (!out) return;
    out << "U4DEEDS 1\n" << g_discoveredDeedsMask << "\n";
}

std::string toLowerStr(const std::string &s) {
    std::string out = s;
    std::transform(out.begin(), out.end(), out.begin(),
                   [](unsigned char ch) { return (char)std::tolower(ch); });
    return out;
}

std::string cleanReflow(const std::string &raw) {
    std::string out;
    out.reserve(raw.size());
    for (size_t i = 0; i < raw.size(); ++i) {
        unsigned char ch = (unsigned char)raw[i];
        if (ch == '\r') continue;
        if (ch == '\n' || ch == '\t') {
            if (!out.empty() && out.back() != ' ') out += ' ';
        } else if (ch >= 32 && ch < 127) {
            out += (char)ch;
        }
    }
    size_t s = 0;
    while (s < out.size() && out[s] == ' ') ++s;
    size_t e = out.size();
    while (e > s && out[e - 1] == ' ') --e;
    return out.substr(s, e - s);
}

bool containsWord(const std::string &hayLower, const std::string &wordLower) {
    if (wordLower.empty()) return false;
    size_t pos = 0;
    while ((pos = hayLower.find(wordLower, pos)) != std::string::npos) {
        bool leftOk = (pos == 0) || !std::isalpha((unsigned char)hayLower[pos - 1]);
        size_t end = pos + wordLower.size();
        bool rightOk = (end == hayLower.size()) || !std::isalpha((unsigned char)hayLower[end]);
        if (leftOk && rightOk) return true;
        pos += 1;
    }
    return false;
}

bool containsSubstring(const std::string &hayLower, const std::string &needle) {
    return hayLower.find(needle) != std::string::npos;
}

int virtueFromPlace(const std::string &placeLower) {
    if (containsSubstring(placeLower, "moonglow")) return 0;
    if (containsSubstring(placeLower, "britain") && !containsSubstring(placeLower, "castle")) return 1;
    if (containsSubstring(placeLower, "jhelom")) return 2;
    if (containsSubstring(placeLower, "yew")) return 3;
    if (containsSubstring(placeLower, "minoc")) return 4;
    if (containsSubstring(placeLower, "trinsic")) return 5;
    if (containsSubstring(placeLower, "skara")) return 6;
    if (containsSubstring(placeLower, "magincia") || containsSubstring(placeLower, "vesper")) return 7;
    return -1;
}

int virtueFromTextOrPlace(const std::string &textLower, const std::string &placeLower) {
    // 1. Explicit virtue name
    for (int v = 0; v < 8; ++v) {
        if (containsWord(textLower, toLowerStr(kVirtueMeta[v].name))) return v;
    }
    // 2. Explicit pride/humility or stone color + "stone" or dungeon name
    if (containsWord(textLower, "pride")) return 7;
    if (containsWord(textLower, "stone")) {
        for (int v = 0; v < 8; ++v) {
            if (containsWord(textLower, kVirtueMeta[v].stoneWord)) return v;
        }
    }
    for (int v = 0; v < 7; ++v) { // skip generic "abyss" for virtue 7
        if (containsWord(textLower, kVirtueMeta[v].dungeonWord)) return v;
    }
    // 3. Fall back to the town's patron virtue
    return virtueFromPlace(placeLower);
}

void addUniqueClue(std::vector<ClueRecord> &list,
                   const std::string &category,
                   const std::string &speaker,
                   const std::string &place,
                   const std::string &text) {
    for (const auto &c : list) {
        if (c.text == text && c.speaker == speaker) return;
    }
    list.push_back({category, speaker, place, text});
}

bool isFillerPassage(const std::string &textLower) {
    if (textLower.size() < 12) return true;
    if (textLower == "fine." || textLower == "well." || textLower == "good." ||
        textLower == "bye." || textLower == "farewell." ||
        textLower == "that i cannot help thee with." ||
        textLower == "i cannot join thee." ||
        textLower == "i do not need thy gold. keep it!" ||
        textLower == "i do not need thy gold.  keep it!") {
        return true;
    }
    if (textLower.compare(0, 12, "you meet a ") == 0 ||
        textLower.compare(0, 13, "you meet an ") == 0 ||
        textLower.compare(0, 14, "you meet the ") == 0 ||
        textLower.compare(0, 8, "you see ") == 0) {
        return true;
    }
    if (containsSubstring(textLower, "says: i am ") && textLower.size() < 48) {
        return true;
    }
    return false;
}

std::string detectLeadTopic(const std::string &textLower) {
    static const char *const kTopics[] = {
        "mantra", "rune", "stone", "shrine", "nightshade", "mandrake",
        "sextant", "bell", "book", "candle", "skull", "mystic",
        "altar", "word", "key", "abyss", "codex", "compassion",
        "honesty", "valor", "justice", "sacrifice", "honor",
        "spirituality", "humility", "clue", "gate"
    };
    for (const char *t : kTopics) {
        if (containsWord(textLower, t)) return t;
    }
    return "";
}

} // namespace

bool zu4_codex_is_quest_clue(const std::string &text,
                             const std::string &speaker,
                             const std::string &place) {
    std::string clean = cleanReflow(text);
    std::string low = toLowerStr(clean);
    if (isFillerPassage(low)) return false;

    static const char *const kSignals[] = {
        "mantra", "rune", "shrine", "stone", "bell", "book", "candle",
        "skull", "mandrake", "nightshade", "altar", "three part", "three-part",
        "key of 3", "word of passage", "syllable", "codex", "abyss", "axiom",
        "wheel", "balloon", "sextant", "mystic", "horn", "moongate", "gate spell",
        "deceit", "despise", "destard", "wrong", "covetous", "shame", "hythloth",
        "lat-", "long-", "latitude", "longitude", "pub", "tavern", "barkeep",
        "avatar", "principle", "beh...", "'ahm'", "'mu'", "'ra'", "'cah'",
        "'summ'", "'om'", "'lum'", "'mul'", "'ver'", "'amo'", "'cor'"
    };
    for (const char *sig : kSignals) {
        if (containsSubstring(low, sig)) return true;
    }
    if ((containsWord(low, "ask") || containsWord(low, "seek")) &&
        !containsSubstring(low, "ask too many") &&
        !containsSubstring(low, "what dost thou ask")) {
        for (const char *target : kKnownLeadTargets) {
            if (containsWord(low, toLowerStr(target))) return true;
        }
    }
    (void)speaker;
    (void)place;
    return false;
}

void zu4_codex_rebuild(const TopicJournal &journal) {
    // 1. Reset state
    g_visitedCastleBritannia = false;
    g_leads.clear();
    g_askableTopics.clear();

    for (int v = 0; v < 8; ++v) {
        g_virtues[v].index = v;
        g_virtues[v].name = kVirtueMeta[v].name;
        g_virtues[v].town = kVirtueMeta[v].town;
        g_virtues[v].companion.clear();
        g_virtues[v].stoneName.clear();
        g_virtues[v].mantra.clear();
        g_virtues[v].mantraSource.clear();
        g_virtues[v].hawkwindNote.clear();
        g_virtues[v].readyForShrine = false;
        g_virtues[v].hasRune = false;
        g_virtues[v].hasStone = false;
        g_virtues[v].isAvatar = false;
        g_virtues[v].hasCompanion = false;
        g_virtues[v].clues.clear();
        g_virtues[v].deeds.clear();
    }

    for (int q = 0; q < Q_COUNT; ++q) {
        g_questItems[q].index = q;
        g_questItems[q].title = kQuestSpecs[q].title;
        g_questItems[q].group = kQuestSpecs[q].group;
        g_questItems[q].status = "Not yet learned";
        g_questItems[q].detail.clear();
        g_questItems[q].discovered = false;
        g_questItems[q].completed = false;
        g_questItems[q].clues.clear();
    }

    // 2. Populate live SaveGame facts
    if (c && c->saveGame) {
        const SaveGame *sg = c->saveGame;
        for (int v = 0; v < 8; ++v) {
            uint8_t bit = (uint8_t)(1u << v);
            g_virtues[v].hasRune = (sg->runes & bit) != 0;
            g_virtues[v].hasStone = (sg->stones & bit) != 0;
            if (g_virtues[v].hasStone) {
                g_virtues[v].stoneName = kVirtueMeta[v].stoneName;
            }
            g_virtues[v].isAvatar = (sg->karma[v] == 0);
            if (g_virtues[v].isAvatar) {
                g_visitedCastleBritannia = true;
            }
        }
        int avatarVirtue = -1;
        if (c->party && c->party->size() > 0 && c->party->member(0)) {
            PartyMember *avatar = c->party->member(0);
            avatarVirtue = (int)avatar->getClass();
            if (avatarVirtue >= 0 && avatarVirtue < 8) {
                g_virtues[avatarVirtue].hasCompanion = true;
                g_virtues[avatarVirtue].companion = avatar->getName() + " (You)";
            }
            for (int i = 1; i < c->party->size(); ++i) {
                PartyMember *pm = c->party->member(i);
                if (!pm) continue;
                int v = (int)pm->getClass();
                if (v >= 0 && v < 8 && v != avatarVirtue) {
                    g_virtues[v].hasCompanion = true;
                    g_virtues[v].companion = pm->getName();
                }
            }
        }
        if (c->location && c->location->map) {
            std::string curMap = toLowerStr(c->location->map->getName());
            if (containsSubstring(curMap, "britannia") && containsSubstring(curMap, "castle")) {
                g_visitedCastleBritannia = true;
            }
        }

        if (sg->items & (ITEM_BELL | ITEM_BELL_USED)) {
            g_questItems[Q_BELL].discovered = true;
            g_questItems[Q_BELL].completed = true;
            g_questItems[Q_BELL].status = (sg->items & ITEM_BELL_USED) ? "Used" : "Found";
        }
        if (sg->items & (ITEM_BOOK | ITEM_BOOK_USED)) {
            g_questItems[Q_BOOK].discovered = true;
            g_questItems[Q_BOOK].completed = true;
            g_questItems[Q_BOOK].status = (sg->items & ITEM_BOOK_USED) ? "Used" : "Found";
        }
        if (sg->items & (ITEM_CANDLE | ITEM_CANDLE_USED)) {
            g_questItems[Q_CANDLE].discovered = true;
            g_questItems[Q_CANDLE].completed = true;
            g_questItems[Q_CANDLE].status = (sg->items & ITEM_CANDLE_USED) ? "Used" : "Found";
        }
        int keyParts = ((sg->items & ITEM_KEY_T) ? 1 : 0) +
                       ((sg->items & ITEM_KEY_L) ? 1 : 0) +
                       ((sg->items & ITEM_KEY_C) ? 1 : 0);
        if (keyParts > 0) {
            g_questItems[Q_THREE_PART_KEY].discovered = true;
            g_questItems[Q_THREE_PART_KEY].completed = (keyParts == 3);
            g_questItems[Q_THREE_PART_KEY].status =
                (keyParts == 3) ? "Complete (3/3)" : (std::to_string(keyParts) + "/3 Parts");
        }
        if (sg->sextants > 0) {
            g_questItems[Q_SEXTANT].discovered = true;
            g_questItems[Q_SEXTANT].completed = true;
            g_questItems[Q_SEXTANT].status = "Owned";
        }
        if (sg->items & ITEM_HORN) {
            g_questItems[Q_SILVER_HORN].discovered = true;
            g_questItems[Q_SILVER_HORN].completed = true;
            g_questItems[Q_SILVER_HORN].status = "Found";
        }
        if (sg->items & ITEM_WHEEL) {
            g_questItems[Q_WHEEL].discovered = true;
            g_questItems[Q_WHEEL].completed = true;
            g_questItems[Q_WHEEL].status = "Found";
        }
        if (sg->items & (ITEM_SKULL | ITEM_SKULL_DESTROYED)) {
            g_questItems[Q_SKULL].discovered = true;
            g_questItems[Q_SKULL].completed = (sg->items & ITEM_SKULL_DESTROYED) != 0;
            g_questItems[Q_SKULL].status = (sg->items & ITEM_SKULL_DESTROYED) ? "Destroyed" : "Found";
        }
        if (sg->reagents[REAG_MANDRAKE] > 0) {
            g_questItems[Q_MANDRAKE].discovered = true;
            g_questItems[Q_MANDRAKE].completed = true;
            g_questItems[Q_MANDRAKE].status = "Harvested (" + std::to_string(sg->reagents[REAG_MANDRAKE]) + ")";
        }
        if (sg->reagents[REAG_NIGHTSHADE] > 0) {
            g_questItems[Q_NIGHTSHADE].discovered = true;
            g_questItems[Q_NIGHTSHADE].completed = true;
            g_questItems[Q_NIGHTSHADE].status = "Harvested (" + std::to_string(sg->reagents[REAG_NIGHTSHADE]) + ")";
        }
    }

    // Track speakers the player has actually spoken to (to mark leads complete)
    std::set<std::string> spokenSpeakers;
    bool hasVer = false, hasAmo = false, hasCor = false;
    bool sawMulPride = false, sawHumilityReverse = false;
    std::string mulSource;

    // 3. Scan ONLY passages already witnessed by the player
    for (const auto &p : journal.history()) {
        std::string speaker = p.speaker;
        std::string place = p.place;
        std::string text = cleanReflow(p.text);
        if (text.empty()) continue;

        std::string low = toLowerStr(text);
        std::string spLow = toLowerStr(speaker);
        std::string plLow = toLowerStr(place);

        if (!spLow.empty()) {
            spokenSpeakers.insert(spLow);
            for (int v = 0; v < 8; ++v) {
                if (g_virtues[v].hasCompanion) continue;
                if (spLow == toLowerStr(kVirtueMeta[v].companion)) {
                    g_virtues[v].companion = kVirtueMeta[v].companion;
                }
            }
        }
        if (containsSubstring(plLow, "britannia") && containsSubstring(plLow, "castle")) {
            g_visitedCastleBritannia = true;
        }
        if (containsSubstring(spLow, "lord british") || containsSubstring(spLow, "hawkwind") ||
            toLowerStr(p.kind) == "shrine") {
            g_visitedCastleBritannia = true;
        }

        // Capture Hawkwind's latest standing assessment per virtue
        if (spLow == "hawkwind") {
            std::string topicLow = toLowerStr(p.topic);
            for (int v = 0; v < 8; ++v) {
                std::string vLow = toLowerStr(kVirtueMeta[v].name);
                if (topicLow.size() >= 4 && topicLow.compare(0, 4, vLow, 0, 4) == 0) {
                    g_virtues[v].hawkwindNote = text;
                    g_virtues[v].readyForShrine =
                        containsSubstring(low, "go to the shrine") ||
                        containsSubstring(low, "seek elevation") ||
                        containsSubstring(low, "ready");
                    break;
                }
            }
        }

        if (isFillerPassage(low)) continue;

        std::string sourceTag = speaker.empty() ? place : (place.empty() ? speaker : (speaker + " · " + place));

        // --- Mantra extraction (strictly from actually heard text) ---
        if (containsSubstring(low, "'ahm'")) {
            g_virtues[0].mantra = "AHM";
            g_virtues[0].mantraSource = sourceTag;
        }
        if (containsSubstring(low, "'mu'")) {
            g_virtues[1].mantra = "MU";
            g_virtues[1].mantraSource = sourceTag;
        }
        if (containsSubstring(low, "'ra'")) {
            g_virtues[2].mantra = "RA";
            g_virtues[2].mantraSource = sourceTag;
        }
        if (containsSubstring(low, "beh...") || containsSubstring(low, "'beh'")) {
            g_virtues[3].mantra = "BEH";
            g_virtues[3].mantraSource = sourceTag;
        }
        if (containsSubstring(low, "'cah'")) {
            g_virtues[4].mantra = "CAH";
            g_virtues[4].mantraSource = sourceTag;
        }
        if (containsSubstring(low, "'summ'")) {
            g_virtues[5].mantra = "SUMM";
            g_virtues[5].mantraSource = sourceTag;
        }
        if (containsSubstring(low, "'om'")) {
            g_virtues[6].mantra = "OM";
            g_virtues[6].mantraSource = sourceTag;
        }
        if (containsSubstring(low, "'lum'")) {
            g_virtues[7].mantra = "LUM";
            g_virtues[7].mantraSource = sourceTag;
        }
        if (containsSubstring(low, "'mul'")) {
            sawMulPride = true;
            mulSource = sourceTag;
        }
        if (containsWord(low, "humility") && containsWord(low, "opposite") && containsWord(low, "mantra")) {
            sawHumilityReverse = true;
        }

        // --- Word of Passage syllables (strictly from actually heard text) ---
        if (containsSubstring(low, "'ver'")) hasVer = true;
        if (containsSubstring(low, "'amo'")) hasAmo = true;
        if (containsSubstring(low, "'cor'")) hasCor = true;

        // --- Categorize Virtue clues ---
        int vIdx = virtueFromTextOrPlace(low, plLow);
        if (vIdx >= 0 && vIdx < 8) {
            if (containsWord(low, "mantra") || containsSubstring(low, "beh...") ||
                containsSubstring(low, "'ahm'") || containsSubstring(low, "'mu'") ||
                containsSubstring(low, "'ra'") || containsSubstring(low, "'cah'") ||
                containsSubstring(low, "'summ'") || containsSubstring(low, "'om'") ||
                containsSubstring(low, "'lum'") || containsSubstring(low, "'mul'")) {
                addUniqueClue(g_virtues[vIdx].clues, "Mantra", speaker, place, text);
            } else if (containsWord(low, "rune")) {
                addUniqueClue(g_virtues[vIdx].clues, "Rune", speaker, place, text);
            } else if (containsWord(low, "shrine")) {
                addUniqueClue(g_virtues[vIdx].clues, "Shrine", speaker, place, text);
            } else if (containsWord(low, "stone") || containsWord(low, kVirtueMeta[vIdx].dungeonWord)) {
                if (containsWord(low, kVirtueMeta[vIdx].stoneWord) && containsWord(low, "stone")) {
                    g_virtues[vIdx].stoneName = kVirtueMeta[vIdx].stoneName;
                }
                addUniqueClue(g_virtues[vIdx].clues, "Stone", speaker, place, text);
            }
        }

        // --- Categorize Great Quest & Artifact clues ---
        auto addQuestClue = [&](int qi, const std::string &cat) {
            g_questItems[qi].discovered = true;
            if (!g_questItems[qi].completed && g_questItems[qi].status == "Not yet learned") {
                g_questItems[qi].status = "Clues heard";
            }
            addUniqueClue(g_questItems[qi].clues, cat, speaker, place, text);
        };

        if (containsWord(low, "bell")) addQuestClue(Q_BELL, "Quest");
        if (containsWord(low, "book") && (containsWord(low, "truth") || containsWord(low, "lycaeum") || containsWord(low, "antos") || containsWord(low, "bell") || containsWord(low, "candle"))) {
            addQuestClue(Q_BOOK, "Quest");
        }
        if (containsWord(low, "candle")) addQuestClue(Q_CANDLE, "Quest");
        if (containsWord(low, "altar") || containsSubstring(low, "three part") ||
            containsSubstring(low, "three-part") || containsSubstring(low, "key of 3")) {
            addQuestClue(Q_THREE_PART_KEY, "Quest");
        }
        if (containsSubstring(low, "word of passage") || containsWord(low, "syllable") ||
            containsSubstring(low, "'ver'") || containsSubstring(low, "'amo'") || containsSubstring(low, "'cor'")) {
            addQuestClue(Q_WORD_OF_PASSAGE, "Quest");
        }
        if (containsWord(low, "codex") || containsWord(low, "abyss") || containsWord(low, "axiom")) {
            addQuestClue(Q_ABYSS_CODEX, "Quest");
        }
        if (containsWord(low, "mandrake")) addQuestClue(Q_MANDRAKE, "Reagent");
        if (containsWord(low, "nightshade")) addQuestClue(Q_NIGHTSHADE, "Reagent");
        if (containsWord(low, "sextant") || containsWord(low, "sextants")) addQuestClue(Q_SEXTANT, "Lore");
        if (containsWord(low, "mystic") || containsWord(low, "mystics")) addQuestClue(Q_MYSTIC_GEAR, "Lore");
        if (containsWord(low, "horn") && (containsWord(low, "silver") || containsWord(low, "daemon") || containsWord(low, "shrine"))) {
            addQuestClue(Q_SILVER_HORN, "Lore");
        }
        if (containsWord(low, "wheel")) addQuestClue(Q_WHEEL, "Lore");
        if (containsWord(low, "skull")) addQuestClue(Q_SKULL, "Lore");
        if (containsWord(low, "balloon")) addQuestClue(Q_BALLOON, "Lore");

        // --- Active Leads ("Ask X about Y" / "pub in Z") ---
        if ((containsWord(low, "ask") || containsWord(low, "seek")) &&
            !containsSubstring(low, "ask too many") &&
            !containsSubstring(low, "what dost thou ask")) {
            std::string leadTopic = detectLeadTopic(low);
            bool matchedTarget = false;
            for (const char *target : kKnownLeadTargets) {
                std::string tLow = toLowerStr(target);
                if (tLow == spLow) continue; // Don't refer to self
                if (containsWord(low, tLow)) {
                    matchedTarget = true;
                    bool dup = false;
                    for (const auto &l : g_leads) {
                        if (toLowerStr(l.targetName) == tLow && l.topic == leadTopic) {
                            dup = true;
                            break;
                        }
                    }
                    if (!dup) {
                        g_leads.push_back({target, leadTopic, speaker, place, text, false});
                    }
                    break;
                }
            }
            if (!matchedTarget && (containsWord(low, "pub") || containsWord(low, "tavern") || containsWord(low, "barkeep")) && !leadTopic.empty()) {
                std::string targetLabel = "Tavern Barkeep";
                if (containsWord(low, "jhelom")) targetLabel = "Pub in Jhelom";
                else if (containsWord(low, "britain")) targetLabel = "Pub in Britain";
                else if (containsWord(low, "vesper")) targetLabel = "Axe-n-Ale in Vesper";
                else if (containsWord(low, "trinsic")) targetLabel = "Tap in Trinsic";
                else if (containsWord(low, "folley")) targetLabel = "Folley Tavern";
                bool dup = false;
                for (const auto &l : g_leads) {
                    if (l.targetName == targetLabel && l.topic == leadTopic) {
                        dup = true;
                        break;
                    }
                }
                if (!dup) {
                    g_leads.push_back({targetLabel, leadTopic, speaker, place, text, false});
                }
            }
        }
    }

    // Finalize Humility mantra deduction if player learned 'MUL' (+ reverse clue)
    if (g_virtues[7].mantra.empty() && sawMulPride) {
        if (sawHumilityReverse) {
            g_virtues[7].mantra = "LUM";
            g_virtues[7].mantraSource = mulSource + " (reversed)";
        } else {
            g_virtues[7].mantra = "'MUL' (Pride)";
            g_virtues[7].mantraSource = mulSource;
        }
    }

    // Finalize Word of Passage syllable summary
    int sylCount = (hasVer ? 1 : 0) + (hasAmo ? 1 : 0) + (hasCor ? 1 : 0);
    if (sylCount > 0) {
        g_questItems[Q_WORD_OF_PASSAGE].discovered = true;
        g_questItems[Q_WORD_OF_PASSAGE].completed = (sylCount == 3);
        g_questItems[Q_WORD_OF_PASSAGE].status =
            (sylCount == 3) ? "Complete (3/3)" : (std::to_string(sylCount) + "/3 Syllables");
        g_questItems[Q_WORD_OF_PASSAGE].detail =
            std::string(hasVer ? "VER" : "?") + " · " +
            (hasAmo ? "AMO" : "?") + " · " +
            (hasCor ? "COR" : "?");
    }

    // Mark leads completed if the player has spoken to that named NPC
    for (auto &lead : g_leads) {
        std::string tLow = toLowerStr(lead.targetName);
        for (const std::string &sp : spokenSpeakers) {
            if (sp == tLow || containsWord(sp, tLow)) {
                lead.completed = true;
                break;
            }
        }
    }

    // 4. Build unfiltered "Ask About…" meaningful quest concepts
    // (manual-baseline Rune/Mantra/Shrine + any other concept actually encountered)
    for (const auto &spec : kAskConcepts) {
        if (spec.inManualBaseline ||
            journal.knowsExact(spec.detectWord) || journal.knowsPhrase(spec.detectWord)) {
            g_askableTopics.push_back({spec.keyword, spec.title, spec.group});
        }
    }

    // 5. Populate discovered deeds per virtue
    rebuildVirtueDeeds();
}

void zu4_codex_load_deeds(const std::string &saveDirectory) {
    g_discoveredDeedsMask = 0;
    if (!saveDirectory.empty()) {
        std::ifstream in(saveDirectory + kDeedsFilename);
        std::string header;
        uint32_t mask = 0;
        if (in && std::getline(in, header) && header == "U4DEEDS 1" && (in >> mask)) {
            g_discoveredDeedsMask = mask;
        }
    }
    rebuildVirtueDeeds();
}

void zu4_codex_reset_deeds(const std::string &saveDirectory) {
    g_discoveredDeedsMask = 0;
    saveDeedsFile(saveDirectory);
    rebuildVirtueDeeds();
}

bool zu4_codex_record_karma_action(int karmaAction,
                                   const std::string &saveDirectory,
                                   std::string &outLogText,
                                   bool &outIsPositive) {
    outLogText.clear();
    outIsPositive = true;

    // Consulting Hawkwind or meditating at a shrine itself unlocks Virtue awareness.
    if (karmaAction == KA_HAWKWIND || karmaAction == KA_MEDITATION) {
        g_visitedCastleBritannia = true;
    }

    // Gate Conscience notes & Deeds Discovered until the player has actually
    // learned of the Quest of the Avatar (Castle Britannia / Lord British / Hawkwind / Shrine).
    if (!g_visitedCastleBritannia) {
        return false;
    }

    for (const auto &def : kDeedDefs) {
        if (def.action != karmaAction) continue;
        bool wasAlreadyKnown = (g_discoveredDeedsMask & def.bit) != 0;
        if (!wasAlreadyKnown) {
            g_discoveredDeedsMask |= def.bit;
            saveDeedsFile(saveDirectory);
            rebuildVirtueDeeds();
        }
        if (def.logOnlyOnce && wasAlreadyKnown) {
            return false;
        }
        outLogText = def.logText;
        outIsPositive = def.isPositive;
        return true;
    }
    return false;
}

std::vector<std::string> zu4_codex_referred_topics_for_speaker(const std::string &speaker) {
    std::vector<std::string> out;
    if (speaker.empty()) return out;
    std::string spLow = toLowerStr(speaker);
    std::set<std::string> seen;
    for (const auto &lead : g_leads) {
        if (lead.topic.empty()) continue;
        std::string tLow = toLowerStr(lead.targetName);
        if (spLow == tLow || containsWord(spLow, tLow)) {
            if (seen.insert(lead.topic).second) {
                out.push_back(lead.topic);
            }
        }
    }
    return out;
}

extern "C" {

int zu4_codex_visited_castle_britannia(void) {
    return g_visitedCastleBritannia ? 1 : 0;
}

int zu4_codex_virtue_info(int virtueIndex, Zu4CodexVirtue *out) {
    if (!out || virtueIndex < 0 || virtueIndex >= 8) return 0;
    const auto &v = g_virtues[virtueIndex];
    out->index = v.index;
    out->name = v.name.c_str();
    out->town = v.town.c_str();
    out->companion = v.companion.c_str();
    out->stoneName = v.stoneName.c_str();
    out->mantra = v.mantra.c_str();
    out->mantraSource = v.mantraSource.c_str();
    out->hawkwindNote = v.hawkwindNote.c_str();
    out->readyForShrine = v.readyForShrine ? 1 : 0;
    out->hasRune = v.hasRune ? 1 : 0;
    out->hasStone = v.hasStone ? 1 : 0;
    out->isAvatar = v.isAvatar ? 1 : 0;
    out->hasCompanion = v.hasCompanion ? 1 : 0;
    out->clueCount = (int)v.clues.size();
    out->deedCount = (int)v.deeds.size();
    return 1;
}

int zu4_codex_virtue_clue_count(int virtueIndex) {
    if (virtueIndex < 0 || virtueIndex >= 8) return 0;
    return (int)g_virtues[virtueIndex].clues.size();
}

int zu4_codex_virtue_clue_at(int virtueIndex, int clueIndex, Zu4CodexClue *out) {
    if (!out || virtueIndex < 0 || virtueIndex >= 8) return 0;
    const auto &clues = g_virtues[virtueIndex].clues;
    if (clueIndex < 0 || clueIndex >= (int)clues.size()) return 0;
    out->category = clues[clueIndex].category.c_str();
    out->speaker = clues[clueIndex].speaker.c_str();
    out->place = clues[clueIndex].place.c_str();
    out->text = clues[clueIndex].text.c_str();
    return 1;
}

int zu4_codex_virtue_deed_count(int virtueIndex) {
    if (virtueIndex < 0 || virtueIndex >= 8) return 0;
    return (int)g_virtues[virtueIndex].deeds.size();
}

int zu4_codex_virtue_deed_at(int virtueIndex, int deedIndex, Zu4CodexDeed *out) {
    if (!out || virtueIndex < 0 || virtueIndex >= 8) return 0;
    const auto &deeds = g_virtues[virtueIndex].deeds;
    if (deedIndex < 0 || deedIndex >= (int)deeds.size()) return 0;
    out->isPositive = deeds[deedIndex].isPositive ? 1 : 0;
    out->text = deeds[deedIndex].text.c_str();
    return 1;
}

int zu4_codex_quest_item_count(void) {
    return Q_COUNT;
}

int zu4_codex_quest_item_at(int itemIndex, Zu4CodexQuestItem *out) {
    if (!out || itemIndex < 0 || itemIndex >= Q_COUNT) return 0;
    const auto &q = g_questItems[itemIndex];
    out->index = q.index;
    out->title = q.title.c_str();
    out->group = q.group.c_str();
    out->status = q.status.c_str();
    out->detail = q.detail.c_str();
    out->discovered = q.discovered ? 1 : 0;
    out->completed = q.completed ? 1 : 0;
    out->clueCount = (int)q.clues.size();
    return 1;
}

int zu4_codex_quest_clue_count(int itemIndex) {
    if (itemIndex < 0 || itemIndex >= Q_COUNT) return 0;
    return (int)g_questItems[itemIndex].clues.size();
}

int zu4_codex_quest_clue_at(int itemIndex, int clueIndex, Zu4CodexClue *out) {
    if (!out || itemIndex < 0 || itemIndex >= Q_COUNT) return 0;
    const auto &clues = g_questItems[itemIndex].clues;
    if (clueIndex < 0 || clueIndex >= (int)clues.size()) return 0;
    out->category = clues[clueIndex].category.c_str();
    out->speaker = clues[clueIndex].speaker.c_str();
    out->place = clues[clueIndex].place.c_str();
    out->text = clues[clueIndex].text.c_str();
    return 1;
}

int zu4_codex_lead_count(void) {
    return (int)g_leads.size();
}

int zu4_codex_lead_at(int leadIndex, Zu4CodexLead *out) {
    if (!out || leadIndex < 0 || leadIndex >= (int)g_leads.size()) return 0;
    const auto &l = g_leads[leadIndex];
    out->targetName = l.targetName.c_str();
    out->topic = l.topic.c_str();
    out->fromSpeaker = l.fromSpeaker.c_str();
    out->fromPlace = l.fromPlace.c_str();
    out->text = l.text.c_str();
    out->completed = l.completed ? 1 : 0;
    return 1;
}

int zu4_codex_askable_topic_count(void) {
    return (int)g_askableTopics.size();
}

int zu4_codex_askable_topic_at(int index, Zu4CodexAskTopic *out) {
    if (!out || index < 0 || index >= (int)g_askableTopics.size()) return 0;
    const auto &t = g_askableTopics[index];
    out->keyword = t.keyword.c_str();
    out->title = t.title.c_str();
    out->group = t.group.c_str();
    return 1;
}

} // extern "C"
