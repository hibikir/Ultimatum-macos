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
#include <cstring>
#include <fstream>
#include <iomanip>
#include <map>
#include <set>
#include <sstream>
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
    { "moon",         "Moongates",    "Quest",   "moongate",   true  },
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
    "Pepper", "Terrin", "William", "Ankh", "Sprite", "Christen", "Winthrop",
    "Azure", "Mitre", "Vorpal", "Flamis",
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
const char *const kGrimoireFilename = "grimoire.txt";

// Worked example tutorial spells: Cure (2), Heal (7), Light (11), Magic Missile (12)
const uint32_t kWorkedExamplesMask = (1u << 2) | (1u << 7) | (1u << 11) | (1u << 12);
// The 3 spells whose components were intentionally withheld in the 1985 manual:
// Gate (6), Resurrect (17), Undead (20)
const uint32_t kMysterySpellsMask = (1u << 6) | (1u << 17) | (1u << 20);

uint32_t g_grimoireKnownMask = kWorkedExamplesMask;
uint32_t g_grimoireCastMask = 0;
int g_grimoireMode = 0; // 0 = Manual-Faithful, 1 = Alchemist Hard Mode, 2 = Open Reference
std::string g_grimoireSaveDir;
std::vector<uint8_t> g_grimoireFailed[26];
std::string g_grimoireNotes[26];

struct ReagentShopRecord {
    std::string place;
    std::string vendor;
    int price; // 0 = seen on shelf (price not yet asked), >0 = exact gold price quoted
};

struct ReagentHarvestRecord {
    int x;
    int y;
    std::string label;
};

struct TradeItemRecord {
    int category; // 0=Weapon, 1=Armour, 2=Guild, 3=Food, 4=Inn, 5=Stables, 6=Healer
    std::string item;
    std::string place;
    std::string shop;
    int price; // 0 = seen on shelf/offered, >0 = quoted gp
};

std::vector<ReagentShopRecord> g_reagentShops[8];
std::vector<ReagentHarvestRecord> g_reagentHarvests[8];
std::string g_reagentNotes[8];
std::map<std::string, std::string> g_vendorOwnerByPlace;
std::vector<TradeItemRecord> g_tradeItems;
std::map<std::pair<std::string, int>, std::string> g_shopNameByPlaceCat;

static const char *const kGrimoireSpellExertion[26] = {
    "Trivial",        // A Awaken (5)
    "Moderate",       // B Blink (15)
    "Trivial",        // C Cure (5)
    "Considerable",   // D Dispell (20)
    "Light",          // E Energy Field (10)
    "Moderate",       // F Fireball (15)
    "Extraordinary",  // G Gate (40)
    "Light",          // H Heal (10)
    "Considerable",   // I Iceball (20)
    "Heavy",          // J Jinx (30)
    "Heavy",          // K Kill (25)
    "Trivial",        // L Light (5)
    "Trivial",        // M Magic missile (5)
    "Considerable",   // N Negate (20)
    "Trivial",        // O Open (5)
    "Moderate",       // P Protection (15)
    "Considerable",   // Q Quickness (20)
    "Extraordinary",  // R Resurrect (45)
    "Moderate",       // S Sleep (15)
    "Heavy",          // T Tremor (30)
    "Moderate",       // U Undead (15)
    "Moderate",       // V View (15)
    "Light",          // W Winds (10)
    "Moderate",       // X X-it (15)
    "Light",          // Y Y-up (10)
    "Trivial"         // Z Z-down (5)
};

static const char *const kGrimoireSpellExertionNote[26] = {
    "Scarcely taxes the caster's reserve.",
    "Draws a steady draught of mystic strength.",
    "Scarcely taxes the caster's reserve.",
    "Demands disciplined concentration.",
    "Calls for a modest measure of focus.",
    "Draws a steady draught of mystic strength.",
    "Exhausts nearly the full well of arcane power.",
    "Calls for a modest measure of focus.",
    "Demands disciplined concentration.",
    "Strains even a seasoned mage.",
    "Strains even a seasoned mage.",
    "Scarcely taxes the caster's reserve.",
    "Scarcely taxes the caster's reserve.",
    "Demands disciplined concentration.",
    "Scarcely taxes the caster's reserve.",
    "Draws a steady draught of mystic strength.",
    "Demands disciplined concentration.",
    "Exhausts nearly the full well of arcane power.",
    "Draws a steady draught of mystic strength.",
    "Strains even a seasoned mage.",
    "Draws a steady draught of mystic strength.",
    "Draws a steady draught of mystic strength.",
    "Calls for a modest measure of focus.",
    "Draws a steady draught of mystic strength.",
    "Calls for a modest measure of focus.",
    "Scarcely taxes the caster's reserve."
};

static const char *const kGrimoireSpellSchool[26] = {
    "Healing & Restoration",  // A Awaken
    "Travel & Dungeon",       // B Blink
    "Healing & Restoration",  // C Cure
    "Utility & Warding",      // D Dispell
    "Combat & Destruction",   // E Energy Field
    "Combat & Destruction",   // F Fireball
    "Travel & Dungeon",       // G Gate
    "Healing & Restoration",  // H Heal
    "Combat & Destruction",   // I Iceball
    "Combat & Destruction",   // J Jinx
    "Combat & Destruction",   // K Kill
    "Travel & Dungeon",       // L Light
    "Combat & Destruction",   // M Magic missile
    "Utility & Warding",      // N Negate
    "Utility & Warding",      // O Open
    "Utility & Warding",      // P Protection
    "Utility & Warding",      // Q Quickness
    "Healing & Restoration",  // R Resurrect
    "Combat & Destruction",   // S Sleep
    "Combat & Destruction",   // T Tremor
    "Combat & Destruction",   // U Undead
    "Travel & Dungeon",       // V View
    "Travel & Dungeon",       // W Winds
    "Travel & Dungeon",       // X X-it
    "Travel & Dungeon",       // Y Y-up
    "Travel & Dungeon"        // Z Z-down
};

// Manual-faithful treatise prose: 23 spells weave their exact components into atmospheric lore;
// Gate (6), Resurrect (17), and Undead (20) faithfully withhold their ingredients.
static const char *const kGrimoireManualProse[26] = {
    "When a companion falls into an enchanted slumber, crush fragrant Ginseng with a clove of Garlic to draw them back to waking clarity. The draught steadies both mind and limb, whether in quiet halls or amidst the clash of arms.",
    "Under the open sky, bind a pinch of Blood Moss within strands of Spider Silk to slip across the leagues in a single heartbeat. Cast only on foot or horseback, for neither hull nor keel will bear the leap, and heed the direction you choose.",
    "An apprentice's first safeguard against venom: steep Ginseng to restore the body's vigor alongside Garlic to drive corruption from the blood. Keep several doses mixed whenever you venture near swamps or venomous beasts.",
    "To shatter a standing wall of flame, lightning, poison, or slumber, combine Sulfurous Ash and Garlic around a Black Pearl, then cast the working directly toward the barrier. The ward dissolves upon contact, clearing the path ahead.",
    "Unite Sulfurous Ash and Black Pearl with weaving Spider Silk to conjure a crackling wall of fire, lightning, poison, or sleep across an open square. Wise mages use such barriers to funnel foes in narrow corridors and battlefields.",
    "A staple of battlecraft: kindle Sulfurous Ash with the kinetic force of a Black Pearl to hurl a blazing sphere downrange. Though it demands deeper focus than a simple bolt, its searing impact punishes armored adversaries.",
    "Ancient covenant among the mages of Britannia forbids setting the components of this working to parchment, lest reckless travelers unravel the lunar paths. It is said only that the rite bends the power of the Moongates themselves, carrying the caster beneath open skies to whichever phase they name. Study the Herbarium well if you dare reconstruct it.",
    "The foundation of every healer's satchel: pair restorative Ginseng with fine Spider Silk to knit torn flesh and revive battered companions. Simple to prepare and reliable in any hour, no party should depart town without it.",
    "Channel the supreme potency of Mandrake Root through a Black Pearl to launch a shard of bitter, freezing force across the battlefield. Far colder and harsher than mortal fire, it bites deep into creatures that scoff at lesser spells.",
    "A perilous enchantment born of Nightshade's dark illusion, propelled by Black Pearl and magnified with Mandrake Root. When loosed, it clouds the wits of hostile ranks so thoroughly that foes turn their blades upon one another.",
    "Grim and unforgiving, this combat working binds the lethal shadow of Nightshade to the driving force of a Black Pearl. Aimed true across the field, a single bolt can fell even stalwart enemies outright.",
    "The humblest working in the arcane arts: a solitary pinch of Sulfurous Ash, sparked in the gloom of a dungeon, radiates a steady glow like a fresh torch. Every novice learns it before stepping past their first subterranean arch.",
    "Pair a spark of Sulfurous Ash with a Black Pearl to fling a swift bolt of raw force at a distant foe. Light in toll and swift to prepare, it serves every young mage well in their earliest skirmishes.",
    "When enemy sorcerers fill the air with ruinous incantations, fuse Sulfurous Ash and warding Garlic with potent Mandrake Root. For a brief span, a dampening hush settles over the field, choking off all hostile magic—though your own castings will fall silent beside it.",
    "Before prying open a suspicious chest with bare fingers, blend Sulfurous Ash with nimble Blood Moss. The working springs the latch and discharges hidden traps from a safe remove.",
    "Kindle Sulfurous Ash with restorative Ginseng and stalwart Garlic to mantle the entire party in a shimmering ward. Blows glance off more easily for a time, buying precious turns in desperate fights.",
    "Stir Sulfurous Ash, invigorating Ginseng, and swift Blood Moss together to quicken the party's stride and sword-arm alike. While the surge lasts, your companions act with uncanny haste.",
    "The crowning miracle of the mystic arts—calling a fallen comrade back from the threshold of death outside the heat of combat. The elder sages deliberately left its ingredients unwritten, holding that only a mage who truly understands the harmony of the Herbarium may attempt so solemn a communion.",
    "Invert the soothing virtue of Ginseng and weave it into a clinging veil of Spider Silk to lull foes across the battlefield into sudden slumber. Sleeping enemies cannot strike, though a sharp blow will wake them.",
    "Blend explosive Sulfurous Ash and restless Blood Moss with the towering might of Mandrake Root to convulse the very ground beneath your enemies. Stone shudders, ranks scatter, and all but the mightiest foes reel from the shock.",
    "When skeletons, ghouls, and phantoms press close in battle, this incantation drives the restless dead back in terror. Its precise formula is left as a test for the apprentice: consult the Herbarium and discern which two reagents combine to sear and repel unholy creatures.",
    "Steep the two rarest wild herbs of Britannia—Nightshade for second sight and Mandrake Root for far-reaching power—to lift your vision high above the realm. Like peering into a magic gem, the surrounding terrain or dungeon layout unfolds clearly before you.",
    "A mariner's quiet ally upon the open sea: spark Sulfurous Ash with restless Blood Moss to command the gale to shift toward whichever compass point you choose. Useless indoors or beneath stone, yet priceless when headwinds stall your sails.",
    "Deep beneath the earth, when torches gutter and wounds mount, combine Sulfurous Ash, binding Spider Silk, and swift Blood Moss to wrench the entire party instantaneously back to the surface air.",
    "Weave a lifting strand of Spider Silk around nimble Blood Moss to carry the party upward through dungeon stone by a single level. Take care where you ascend, lest solid rock turn the working aside.",
    "As Y-up lifts, so this sister working descends: pair Spider Silk with Blood Moss to drop one level deeper into a dungeon's depths without hunting for ladders. Watch your footing, for deeper floors hold sterner perils."
};

static const char *const kReagentEssences[8] = {
    "Fire · Light · Energy",
    "Vitality · Healing · Body",
    "Warding · Cleansing · Repelling Evil",
    "Binding · Weaving · Holding Form",
    "Movement · Wind · Swift Passage",
    "Projection · Force · Distance",
    "Illusion · Dark Power · Second Sight",
    "Amplification · Supreme Potency"
};

static const char *const kReagentLore[8] = {
    "Volcanic brimstone ground fine. The spark behind flame, illumination, and raw arcane energy.",
    "A fragrant root prized by healers. Channels living vigor to mend wounds, quiet the body, or stir life.",
    "Pungent cloves hung at thresholds since ancient days. Wards off venom, hostile magic, and the restless dead.",
    "Gossamer strands gathered from deep caves. Binds flesh, weaves barriers, holds enchantments, and tethers movement.",
    "Crimson lichen that pulses with restless vitality. Governs swiftness, shifting winds, and passage through stone or locks.",
    "A rare dark orb from coastal waters. Propels a spell's force across distance — the kinetic hand of combat magic.",
    "A shadowy wild herb unknown to ordinary apothecaries. Harnesses lethal dark power, illusion, and sight beyond sight.",
    "A mythical wild root sought by archmages. Multiplies a working to supreme potency, bending earth, space, and death itself."
};

// Evocative, fair alchemical clues aligned with the Herbarium properties above
static const char *const kGrimoireSpellHints[26] = {
    "Stirs a companion out of unnatural slumber by pairing living vitality with a cleansing ward.",
    "Weaves a brief tether through space to carry the party in swift movement across the open land.",
    "Neutralizes venom by uniting living vitality (Ginseng) with a cleansing ward (Garlic).",
    "Propels a cleansing ward charged with raw energy across distance to shatter an adjacent magical field.",
    "Projects raw elemental energy across distance and weaves it into a standing barrier of fire, lightning, poison, or sleep.",
    "Ignites a fierce sphere of fiery energy and propels it across the battlefield toward a foe.",
    "Projects a surge of raw energy amplified to supreme potency to tear open a personal Moongate.",
    "Mends wounds by channeling living vitality (Ginseng) and binding torn flesh (Spider Silk).",
    "Propels a bolt of bitter frost across distance, fueled by supreme potency.",
    "Projects a twisting illusion of dark power amplified to supreme potency, turning enemies against one another.",
    "Hurls a bolt of pure deadly dark power across distance straight into a single foe.",
    "A single pinch of fiery illumination (Sulfurous Ash) banishes dungeon darkness.",
    "Sparks a bolt of arcane energy (Sulfurous Ash) and propels it at a foe (Black Pearl).",
    "Sparks a cleansing ward magnified to supreme potency, silencing enemy spellcasting across the field.",
    "Sends a nimble spark of energy and swift movement into a chest's mechanism to spring it safely.",
    "Energizes the party's bodily vitality behind a stalwart ward to turn aside blows.",
    "Ignites vigor of the body and swift movement with a jolt of raw energy for uncanny battle speed.",
    "The grand working of life: binds flesh, restores vitality, wards off death, sparks breath, stirs movement, and crowns all with supreme potency.",
    "Weaves a heavy binding veil that quiets the bodily vitality of foes into slumber.",
    "Unleashes explosive energy and violent movement amplified to earth-shattering supreme potency.",
    "Pairs a threshold ward against evil with a searing flash of energy to turn the restless dead away.",
    "Unites the two rarest wild herbs — second sight magnified to supreme potency — to reveal the land from above.",
    "Stirs swift currents with a burst of raw energy to turn the winds at sea.",
    "Energizes a woven tether of swift passage to pull the party straight out of a dungeon.",
    "Weaves a lifting strand of swift passage to ascend one level upward in a dungeon.",
    "Weaves a descending strand of swift passage to drop one level deeper into a dungeon."
};

void saveGrimoireFile(const std::string &saveDirectory) {
    const std::string &dir = saveDirectory.empty() ? g_grimoireSaveDir : saveDirectory;
    if (dir.empty()) return;
    std::ofstream out(dir + kGrimoireFilename, std::ios::trunc);
    if (!out) return;
    out << "U4GRIMOIRE 1\n";
    out << "K " << g_grimoireKnownMask << "\n";
    out << "C " << g_grimoireCastMask << "\n";
    out << "M " << g_grimoireMode << "\n";
    for (int s = 0; s < 26; ++s) {
        for (uint8_t mask : g_grimoireFailed[s]) {
            out << "F " << s << " " << (unsigned int)mask << "\n";
        }
        if (!g_grimoireNotes[s].empty()) {
            out << "N " << s << " " << std::quoted(g_grimoireNotes[s]) << "\n";
        }
    }
    for (int r = 0; r < 8; ++r) {
        for (const auto &sh : g_reagentShops[r]) {
            out << "S " << r << " " << sh.price << " "
                << std::quoted(sh.place) << " " << std::quoted(sh.vendor) << "\n";
        }
        for (const auto &hv : g_reagentHarvests[r]) {
            out << "H " << r << " " << hv.x << " " << hv.y << " "
                << std::quoted(hv.label) << "\n";
        }
        if (!g_reagentNotes[r].empty()) {
            out << "R " << r << " " << std::quoted(g_reagentNotes[r]) << "\n";
        }
    }
    for (const auto &tr : g_tradeItems) {
        out << "T " << tr.category << " " << tr.price << " "
            << std::quoted(tr.item) << " " << std::quoted(tr.place) << " "
            << std::quoted(tr.shop) << "\n";
    }
}

void sortReagentShops(int r) {
    if (r < 0 || r >= 8) return;
    auto &list = g_reagentShops[r];
    std::sort(list.begin(), list.end(), [](const ReagentShopRecord &a, const ReagentShopRecord &b) {
        bool aPriced = a.price > 0;
        bool bPriced = b.price > 0;
        if (aPriced != bPriced) return aPriced; // priced quotes first
        if (aPriced && a.price != b.price) return a.price < b.price; // cheapest first
        return a.place < b.place;
    });
}

bool upsertReagentShop(int r, const std::string &place, const std::string &vendor, int price) {
    if (r < 0 || r >= 8 || place.empty()) return false;
    auto &list = g_reagentShops[r];
    for (auto &rec : list) {
        if (rec.place == place) {
            bool changed = false;
            if (!vendor.empty() && rec.vendor != vendor) {
                rec.vendor = vendor;
                changed = true;
            }
            if (price > 0 && rec.price != price) {
                rec.price = price;
                changed = true;
            }
            if (changed) sortReagentShops(r);
            return changed;
        }
    }
    list.push_back({place, vendor, price});
    sortReagentShops(r);
    return true;
}

static const char *const kReagentNamePatterns[8] = {
    "sulfurous ash",
    "ginseng",
    "garlic",
    "spider silk",
    "blood moss",
    "black pearl",
    "nightshade",
    "mandrake"
};

int tradeItemRank(int category, const std::string &item) {
    static const char *const kWeapons[] = {
        "Staff", "Dagger", "Sling", "Mace", "Axe", "Sword", "Bow",
        "Crossbow", "Flaming Oil", "Halberd", "Magic Axe", "Magic Sword",
        "Magic Bow", "Magic Wand"
    };
    static const char *const kArmour[] = {
        "Cloth", "Leather", "Chain Mail", "Plate Mail", "Magic Chain", "Magic Plate"
    };
    static const char *const kGuild[] = {
        "Torches (x5)", "Magic Gems (x5)", "Magic Keys (x6)", "Sextant"
    };
    if (category == 0) {
        for (int i = 0; i < (int)(sizeof(kWeapons) / sizeof(kWeapons[0])); ++i) {
            if (item == kWeapons[i]) return i;
        }
    } else if (category == 1) {
        for (int i = 0; i < (int)(sizeof(kArmour) / sizeof(kArmour[0])); ++i) {
            if (item == kArmour[i]) return i;
        }
    } else if (category == 2) {
        for (int i = 0; i < (int)(sizeof(kGuild) / sizeof(kGuild[0])); ++i) {
            if (item == kGuild[i]) return i;
        }
    }
    return 99;
}

void sortTradeItems() {
    std::sort(g_tradeItems.begin(), g_tradeItems.end(),
              [](const TradeItemRecord &a, const TradeItemRecord &b) {
        if (a.category != b.category) return a.category < b.category;
        int ra = tradeItemRank(a.category, a.item);
        int rb = tradeItemRank(b.category, b.item);
        if (ra != rb) return ra < rb;
        if (a.item != b.item) return a.item < b.item;
        bool aPriced = a.price > 0;
        bool bPriced = b.price > 0;
        if (aPriced != bPriced) return aPriced;
        if (aPriced && a.price != b.price) return a.price < b.price;
        return a.place < b.place;
    });
}

bool upsertTradeItem(int category,
                     const std::string &item,
                     const std::string &place,
                     const std::string &shop,
                     int price) {
    if (category < 0 || category > 6 || item.empty() || place.empty()) return false;
    std::string resolvedShop = shop;
    if (resolvedShop.empty()) {
        auto it = g_shopNameByPlaceCat.find({place, category});
        if (it != g_shopNameByPlaceCat.end()) resolvedShop = it->second;
    } else {
        g_shopNameByPlaceCat[{place, category}] = resolvedShop;
    }
    for (auto &rec : g_tradeItems) {
        if (rec.category == category && rec.item == item && rec.place == place) {
            bool changed = false;
            if (!resolvedShop.empty() && rec.shop != resolvedShop) {
                rec.shop = resolvedShop;
                changed = true;
            }
            if (price > 0 && rec.price != price) {
                rec.price = price;
                changed = true;
            }
            if (changed) sortTradeItems();
            return changed;
        }
    }
    g_tradeItems.push_back({category, item, place, resolvedShop, price});
    sortTradeItems();
    return true;
}

bool backfillTradeShopName(int category, const std::string &place, const std::string &shop) {
    if (shop.empty() || place.empty()) return false;
    g_shopNameByPlaceCat[{place, category}] = shop;
    bool changed = false;
    for (auto &rec : g_tradeItems) {
        if (rec.category == category && rec.place == place && rec.shop.empty()) {
            rec.shop = shop;
            changed = true;
        }
    }
    return changed;
}

std::string extractShopNameFromRaw(const std::string &rawText, const char *markerLower) {
    std::string rawLower = rawText;
    std::transform(rawLower.begin(), rawLower.end(), rawLower.begin(),
                   [](unsigned char ch) { return (char)std::tolower(ch); });
    size_t pos = rawLower.find(markerLower);
    if (pos == std::string::npos) return "";
    size_t i = pos + std::strlen(markerLower);
    // Skip spaces/tabs and at most one newline (handles "Welcome to\n{name}")
    bool skippedNl = false;
    while (i < rawText.size()) {
        char ch = rawText[i];
        if (ch == ' ' || ch == '\t' || ch == '\r') {
            ++i;
        } else if (ch == '\n' && !skippedNl) {
            skippedNl = true;
            ++i;
        } else {
            break;
        }
    }
    size_t start = i;
    while (i < rawText.size() && rawText[i] != '\n' && rawText[i] != '\r' && rawText[i] != '.') {
        ++i;
    }
    std::string name;
    bool lastSpace = false;
    for (size_t k = start; k < i; ++k) {
        unsigned char ch = (unsigned char)rawText[k];
        if (ch == ' ' || ch == '\t') {
            if (!lastSpace && !name.empty()) {
                name += ' ';
                lastSpace = true;
            }
        } else if (ch >= 32 && ch < 127) {
            name += (char)ch;
            lastSpace = false;
        }
    }
    while (!name.empty() && name.back() == ' ') name.pop_back();

    // Fallback when TopicJournal reflowed newlines into single spaces:
    // trim before " i am ", " like to see ", or "<Owner> says:"
    std::string nameLow = name;
    std::transform(nameLow.begin(), nameLow.end(), nameLow.begin(),
                   [](unsigned char ch) { return (char)std::tolower(ch); });
    size_t cut = std::string::npos;
    size_t pIam = nameLow.find(" i am ");
    if (pIam != std::string::npos) cut = std::min(cut, pIam);
    size_t pLike = nameLow.find(" like to see ");
    if (pLike != std::string::npos) cut = std::min(cut, pLike);
    size_t pSays = nameLow.find(" says:");
    if (pSays != std::string::npos) {
        // Drop the owner token immediately preceding " says:"
        size_t ownerStart = nameLow.rfind(' ', pSays > 0 ? pSays - 1 : 0);
        if (ownerStart != std::string::npos) {
            cut = std::min(cut, ownerStart);
        }
    }
    if (cut != std::string::npos) {
        name = name.substr(0, cut);
        while (!name.empty() && name.back() == ' ') name.pop_back();
    }
    if (name.size() > 40) return "";
    return name;
}

int extractGoldPriceNear(const std::string &low, size_t startPos, size_t maxWindow) {
    size_t endPos = std::min(low.size(), startPos + maxWindow);
    size_t i = startPos;
    while (i < endPos) {
        if (std::isdigit((unsigned char)low[i])) {
            int val = 0;
            size_t p = i;
            while (p < endPos && std::isdigit((unsigned char)low[p])) {
                val = val * 10 + (low[p] - '0');
                ++p;
            }
            size_t q = p;
            if (q < low.size() && low[q] == ' ') ++q;
            bool isGold =
                (q + 2 <= low.size() && low.compare(q, 2, "gp") == 0) ||
                (q + 4 <= low.size() && low.compare(q, 4, "g.p.") == 0) ||
                (q + 4 <= low.size() && low.compare(q, 4, "gold") == 0);
            if (val > 0 && isGold) return val;
            i = p;
        } else {
            ++i;
        }
    }
    return 0;
}

bool observeTradeTextInternal(const std::string &rawText,
                              const std::string &low,
                              const std::string &place) {
    bool changed = false;

    // 1. Capture shop names from greetings (separate frame from shelf/quotes)
    if (low.find("welcome to") != std::string::npos) {
        std::string shop = extractShopNameFromRaw(rawText, "welcome to");
        if (!shop.empty()) {
            if (low.find("art thou here to buy or sell") != std::string::npos) {
                if (backfillTradeShopName(0, place, shop)) changed = true;
            } else if (low.find("want to buy or sell") != std::string::npos) {
                if (backfillTradeShopName(1, place, shop)) changed = true;
            } else if (low.find("like to see my goods") != std::string::npos ||
                       low.find("avast ye mate") != std::string::npos) {
                if (backfillTradeShopName(2, place, shop)) changed = true;
            } else if (low.find("interest you in some rations") != std::string::npos ||
                       low.find("good day, and welcome friend") != std::string::npos) {
                if (upsertTradeItem(3, "Rations (x25)", place, shop, 0)) changed = true;
            } else if (low.find("need of lodging") != std::string::npos) {
                if (upsertTradeItem(4, "Lodging", place, shop, 0)) changed = true;
            }
        }
    }
    if (low.find("welcome unto") != std::string::npos &&
        low.find("peace and joy be with you") != std::string::npos) {
        std::string shop = extractShopNameFromRaw(rawText, "welcome unto");
        if (upsertTradeItem(6, "Healer", place, shop, 0)) changed = true;
    }

    // 2. Weapons shelf listings ("We Have: B-Staff ...")
    if (low.find("we have:") != std::string::npos) {
        struct ShelfEntry { const char *tok; const char *name; };
        static const ShelfEntry kWeaponShelf[] = {
            { "b-staff",       "Staff" },
            { "c-dagger",      "Dagger" },
            { "d-sling",       "Sling" },
            { "e-mace",        "Mace" },
            { "f-axe",         "Axe" },
            { "g-sword",       "Sword" },
            { "h-bow",         "Bow" },
            { "i-crossbow",    "Crossbow" },
            { "j-flaming oil", "Flaming Oil" },
            { "k-halberd",     "Halberd" },
            { "l-magic axe",   "Magic Axe" },
            { "m-magic sword", "Magic Sword" },
            { "n-magic bow",   "Magic Bow" },
            { "o-magic wand",  "Magic Wand" }
        };
        for (const auto &e : kWeaponShelf) {
            if (low.find(e.tok) != std::string::npos) {
                if (upsertTradeItem(0, e.name, place, "", 0)) changed = true;
            }
        }
    }

    // 3. Weapons price quotes (tell_about)
    {
        struct QuoteRule { const char *needle; const char *name; };
        static const QuoteRule kWeaponQuotes[] = {
            { "staff makers",                "Staff" },
            { "deadly of daggers",           "Dagger" },
            { "slings are made",             "Sling" },
            { "maces have a hardened",       "Mace" },
            { "workmanship on this axe",     "Axe" },
            { "dread of thy foes",           "Sword" },
            { "bows are made of finest yew", "Bow" },
            { "crossbows made by iolo",      "Crossbow" },
            { "flasks of oil",               "Flaming Oil" },
            { "halberd is a mighty",         "Halberd" },
            { "magical axe can be thrown",   "Magic Axe" },
            { "magical swords such as these","Magic Sword" },
            { "magical bow will keep",       "Magic Bow" },
            { "magic wand casts mighty",     "Magic Wand" }
        };
        for (const auto &q : kWeaponQuotes) {
            size_t pos = low.find(q.needle);
            if (pos != std::string::npos) {
                int price = extractGoldPriceNear(low, pos, 140);
                if (price > 0 && upsertTradeItem(0, q.name, place, "", price)) changed = true;
            }
        }
    }

    // 4. Armour shelf listings ("We've got: B Cloth ...")
    if (low.find("we've got:") != std::string::npos) {
        struct ShelfEntry { const char *tok; const char *name; };
        static const ShelfEntry kArmourShelf[] = {
            { "b cloth",       "Cloth" },
            { "c leather",     "Leather" },
            { "d chain mail",  "Chain Mail" },
            { "e plate mail",  "Plate Mail" },
            { "f magic chain", "Magic Chain" },
            { "g magic plate", "Magic Plate" }
        };
        for (const auto &e : kArmourShelf) {
            if (low.find(e.tok) != std::string::npos) {
                if (upsertTradeItem(1, e.name, place, "", 0)) changed = true;
            }
        }
    }

    // 5. Armour price quotes (note literal "Chail Mail" typo in vanilla vendorScript.xml)
    {
        struct QuoteRule { const char *needle; const char *name; };
        static const QuoteRule kArmourQuotes[] = {
            { "cloth armour is good",           "Cloth" },
            { "leather armour is both",         "Leather" },
            { "chail mail is the armour",       "Chain Mail" },
            { "chain mail is the armour",       "Chain Mail" },
            { "full plate armour is the ultimate", "Plate Mail" },
            { "this chain sells for",           "Magic Chain" },
            { "magic plate armour is the best", "Magic Plate" }
        };
        for (const auto &q : kArmourQuotes) {
            size_t pos = low.find(q.needle);
            if (pos != std::string::npos) {
                int price = extractGoldPriceNear(low, pos, 140);
                if (price > 0 && upsertTradeItem(1, q.name, place, "", price)) changed = true;
            }
        }
    }

    // 6. Guild shelf listings & price quotes (Sextant is hidden and recorded ONLY when asked)
    if (low.find("ya see i gots:") != std::string::npos) {
        if (low.find("a-torches") != std::string::npos &&
            upsertTradeItem(2, "Torches (x5)", place, "", 0)) changed = true;
        if (low.find("b-magic gems") != std::string::npos &&
            upsertTradeItem(2, "Magic Gems (x5)", place, "", 0)) changed = true;
        if (low.find("c-magic keys") != std::string::npos &&
            upsertTradeItem(2, "Magic Keys (x6)", place, "", 0)) changed = true;
    }
    {
        size_t pos = low.find("long lasting torches");
        if (pos != std::string::npos) {
            int price = extractGoldPriceNear(low, pos, 80);
            if (price > 0 && upsertTradeItem(2, "Torches (x5)", place, "", price)) changed = true;
        }
        pos = low.find("magical mapping gems");
        if (pos != std::string::npos) {
            int price = extractGoldPriceNear(low, pos, 80);
            if (price > 0 && upsertTradeItem(2, "Magic Gems (x5)", place, "", price)) changed = true;
        }
        pos = low.find("magical keys, 1 use each");
        if (pos != std::string::npos) {
            int price = extractGoldPriceNear(low, pos, 80);
            if (price > 0 && upsertTradeItem(2, "Magic Keys (x6)", place, "", price)) changed = true;
        }
        pos = low.find("ya want a sextant");
        if (pos != std::string::npos) {
            int price = extractGoldPriceNear(low, pos, 120);
            if (price > 0 && upsertTradeItem(2, "Sextant", place, "", price)) changed = true;
        }
    }

    // 7. Food rations quote
    {
        size_t pos = low.find("best adventure rations");
        if (pos != std::string::npos) {
            int price = extractGoldPriceNear(low, pos, 80);
            if (price > 0 && upsertTradeItem(3, "Rations (x25)", place, "", price)) changed = true;
        }
    }

    // 8. Inn lodging quotes
    {
        size_t pos = low.find("for 30, 60 and 90 gp");
        if (pos != std::string::npos) {
            if (upsertTradeItem(4, "Lodging", place, "", 30)) changed = true;
        } else {
            static const char *const kInnMarkers[] = {
                "room with 2 beds that rents for",
                "modest sized room with 1 bed for",
                "secure room of modest size",
                "single bed room with a back door for",
                "wish to stay it costs",
                "cot over there"
            };
            for (const char *marker : kInnMarkers) {
                pos = low.find(marker);
                if (pos != std::string::npos) {
                    int price = extractGoldPriceNear(low, pos, 100);
                    if (price > 0 && upsertTradeItem(4, "Lodging", place, "", price)) changed = true;
                    break;
                }
            }
        }
    }

    // 9. Stables (Horses)
    if (low.find("interest thee in horses") != std::string::npos) {
        if (upsertTradeItem(5, "Horses", place, "Stables", 0)) changed = true;
    }
    {
        size_t pos = low.find("thou can have the best");
        if (pos != std::string::npos) {
            size_t searchStart = (pos > 30) ? (pos - 30) : 0;
            int price = extractGoldPriceNear(low, searchStart, 60);
            if (price > 0 && upsertTradeItem(5, "Horses", place, "Stables", price)) changed = true;
        }
    }

    return changed;
}

bool observeVendorTextInternal(const std::string &rawText, const std::string &place) {
    if (rawText.empty() || place.empty()) return false;
    std::string clean;
    clean.reserve(rawText.size());
    bool lastSpace = false;
    for (unsigned char ch : rawText) {
        if (ch == '\r' || ch == '\n' || ch == '\t' || ch == ' ') {
            if (!lastSpace && !clean.empty()) {
                clean += ' ';
                lastSpace = true;
            }
        } else if (ch >= 32 && ch < 127) {
            clean += (char)ch;
            lastSpace = false;
        }
    }
    std::string low = clean;
    std::transform(low.begin(), low.end(), low.begin(),
                   [](unsigned char ch) { return (char)std::tolower(ch); });

    bool changed = observeTradeTextInternal(rawText, low, place);

    // Only treat text as a reagent apothecary if it actually mentions reagents or quotes a reagent sale.
    bool looksLikeApothecary =
        (low.find("reagent") != std::string::npos) ||
        (low.find("we sell ") != std::string::npos) ||
        (low.find("a-sulfurous ash") != std::string::npos) ||
        (low.find("b-ginseng") != std::string::npos);
    if (!looksLikeApothecary) return changed;

    // Extract vendor name if "I am <Name>" appears in the greeting.
    std::string vendor = g_vendorOwnerByPlace[place];
    size_t iamPos = low.find("i am ");
    if (iamPos != std::string::npos) {
        size_t nameStart = iamPos + 5;
        size_t nameEnd = nameStart;
        while (nameEnd < clean.size() &&
               (std::isalpha((unsigned char)clean[nameEnd]) || clean[nameEnd] == '\'')) {
            ++nameEnd;
        }
        if (nameEnd > nameStart) {
            std::string extracted = clean.substr(nameStart, nameEnd - nameStart);
            if (extracted != "in" && extracted != "not" && extracted != "here") {
                vendor = extracted;
                g_vendorOwnerByPlace[place] = vendor;
            }
        }
    }

    // 1. Check shelf inventory listings: "A-Sulfurous Ash", "B-Ginseng", etc.
    static const char *const kShelfTokens[6] = {
        "a-sulfurous ash", "b-ginseng", "c-garlic",
        "d-spider silk", "e-blood moss", "f-black pearl"
    };
    for (int r = 0; r < 6; ++r) {
        if (low.find(kShelfTokens[r]) != std::string::npos) {
            if (upsertReagentShop(r, place, vendor, 0)) changed = true;
        }
    }

    // 2. Scan all "we sell <Reagent> for <N>gp" quotes in the text.
    size_t searchPos = 0;
    while (true) {
        size_t sellPos = low.find("we sell ", searchPos);
        if (sellPos == std::string::npos) break;
        size_t afterSell = sellPos + 8;
        searchPos = afterSell;

        int matchedReag = -1;
        size_t afterName = afterSell;
        for (int r = 0; r < 8; ++r) {
            std::string pat = kReagentNamePatterns[r];
            if (low.compare(afterSell, pat.size(), pat) == 0) {
                matchedReag = r;
                afterName = afterSell + pat.size();
                break;
            }
        }
        if (matchedReag < 0) continue;

        size_t forPos = low.find(" for ", afterName);
        if (forPos == std::string::npos || forPos > afterName + 24) continue;
        size_t numPos = forPos + 5;
        while (numPos < low.size() && low[numPos] == ' ') ++numPos;
        int price = 0;
        size_t p = numPos;
        while (p < low.size() && std::isdigit((unsigned char)low[p])) {
            price = price * 10 + (low[p] - '0');
            ++p;
        }
        if (price > 0 && p < low.size() && low.compare(p, 2, "gp") == 0) {
            if (upsertReagentShop(matchedReag, place, vendor, price)) changed = true;
        }
    }

    // Backfill vendor name onto any existing records at this place if we just learned it.
    if (!vendor.empty()) {
        for (int r = 0; r < 8; ++r) {
            for (auto &rec : g_reagentShops[r]) {
                if (rec.place == place && rec.vendor.empty()) {
                    rec.vendor = vendor;
                    changed = true;
                }
            }
        }
    }

    return changed;
}

std::string formatHarvestLocationLabel(int x, int y) {
    char latA = (char)('A' + (((y / 16) % 16 + 16) % 16));
    char latB = (char)('A' + ((y % 16 + 16) % 16));
    char lonA = (char)('A' + (((x / 16) % 16 + 16) % 16));
    char lonB = (char)('A' + ((x % 16 + 16) % 16));

    // Identify nearest known public region from Britannia's geography strictly from (x, y)
    struct RegionRef { const char *name; int rx; int ry; };
    static const RegionRef kRegions[] = {
        { "near Spiritwood",     46, 149 },
        { "Bloody Plains",      182,  54 },
        { "Fens of the Dead",   100, 165 },
        { "near Vesper",        201,  59 },
        { "near Minoc",         159,  20 },
        { "near Trinsic",       106, 184 },
        { "near Paws",           98, 145 },
        { "near Britain",        82, 106 },
        { "near Yew",            58,  43 },
        { "near Jhelom",         36, 222 },
        { "near Skara Brae",     22, 128 },
        { "near Moonglow",      232, 135 },
        { "near Magincia",      187, 169 }
    };
    const char *nearest = "Britannia";
    int bestD2 = 1000000;
    for (const auto &rg : kRegions) {
        int dx = x - rg.rx;
        int dy = y - rg.ry;
        if (dx > 128) dx -= 256;
        if (dx < -128) dx += 256;
        if (dy > 128) dy -= 256;
        if (dy < -128) dy += 256;
        int d2 = dx * dx + dy * dy;
        if (d2 < bestD2) {
            bestD2 = d2;
            nearest = rg.name;
        }
    }

    char buf[128];
    std::snprintf(buf, sizeof(buf), "Lat %c'%c\" Long %c'%c\" (%s) · Twin New Moons",
                  latA, latB, lonA, lonB, nearest);
    return std::string(buf);
}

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
                   const std::string &text,
                   bool upgradeShortTeaser = false) {
    if (upgradeShortTeaser && !list.empty()) {
        ClueRecord &last = list.back();
        if (last.category == category && last.speaker == speaker &&
            last.text.size() < 40 && text.size() > last.text.size()) {
            last.text = text;
            return;
        }
    }
    for (const auto &c : list) {
        if (c.text == text && c.speaker == speaker) return;
    }
    list.push_back({category, speaker, place, text});
}

bool isNegativeYesNoReply(const std::string &low) {
    static const char *const kDismissals[] = {
        "alas, i may have been able",
        "that is too bad",
        "too bad.",
        "a shame",
        "thou art a liar",
        "i doubt that",
        "needst not",
        "what'ya have to ruin",
        "that is good.",
        "very well."
    };
    for (const char *d : kDismissals) {
        if (containsSubstring(low, d)) return true;
    }
    return false;
}

bool isFillerPassage(const std::string &textLower) {
    // Preserve terse referral lines like "Ask Cricket!" or "Ask Nate!"
    bool isShortReferral = (containsWord(textLower, "ask") || containsWord(textLower, "seek"));
    if (textLower.size() < 12 && !isShortReferral) return true;
    if (textLower == "fine." || textLower == "well." || textLower == "good." ||
        textLower == "bye." || textLower == "farewell." ||
        containsSubstring(textLower, "cannot help thee with") ||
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

std::string inferReferralTopicFromTarget(const std::string &targetLower) {
    // Only called AFTER the player has actually heard a direct referral ("Ask X!")
    // whose preceding Y/N question wasn't saved in an older topics.txt.
    static const char *const kMantraKeepers[] = {
        "cricket", "julio", "ambule", "barren", "singsong", "faultless", "blissful"
    };
    for (const char *name : kMantraKeepers) {
        if (targetLower == name) return "mantra";
    }
    static const char *const kRuneKeepers[] = {
        "pepper", "terrin", "william", "nostro", "zircon", "ankh", "talfourd", "vorpal"
    };
    for (const char *name : kRuneKeepers) {
        if (targetLower == name) return "rune";
    }
    return "";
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

bool isQuestTopicName(const std::string &topicLower) {
    if (topicLower.size() < 3) return false;
    static const char *const kQuestTopics[] = {
        "rune", "mant", "shri", "ston", "bell", "book", "cand", "word",
        "pass", "key", "alta", "code", "abys", "axio", "mand", "nigh",
        "sext", "myst", "horn", "whee", "skul", "ball", "moon", "gate",
        "tram", "felu"
    };
    for (const char *qt : kQuestTopics) {
        size_t qlen = std::strlen(qt);
        if (topicLower.size() >= qlen && topicLower.compare(0, qlen, qt) == 0) {
            return true;
        }
    }
    return false;
}

} // namespace

bool zu4_codex_is_quest_clue(const std::string &text,
                             const std::string &speaker,
                             const std::string &place,
                             const std::string &topic) {
    std::string clean = cleanReflow(text);
    std::string low = toLowerStr(clean);
    if (isFillerPassage(low)) return false;

    std::string topicLow = toLowerStr(cleanReflow(topic));
    if (isQuestTopicName(topicLow) && !isNegativeYesNoReply(low)) {
        return true;
    }

    static const char *const kSignals[] = {
        "mantra", "rune", "shrine", "stone", "bell", "book", "candle",
        "skull", "mandrake", "nightshade", "altar", "three part", "three-part",
        "key of 3", "word of passage", "syllable", "codex", "abyss", "axiom",
        "wheel", "balloon", "sextant", "mystic", "horn", "moongate", "gate spell",
        "trammel", "felucca",
        "buried", "end of a hall", "end of the hall", "southwest corner",
        "search ye well", "penance in a cell", "in a cell",
        "secret door", "secret passage", "treasure chamber", "knows of",
        "deceit", "despise", "destard", "wrong", "covetous", "shame", "hythloth",
        "lat-", "long-", "latitude", "longitude", "pub", "tavern", "barkeep",
        "avatar", "principle", "beh...", "'ahm'", "'mu'", "'ra'", "'cah'",
        "'summ'", "'om'", "'lum'", "'mul'", "'ver'", "'amo'", "'cor'"
    };
    for (const char *sig : kSignals) {
        if (containsSubstring(low, sig)) return true;
    }
    if ((containsWord(low, "ask") || containsWord(low, "seek") ||
         containsSubstring(low, "knows of") || containsSubstring(low, "knows where") ||
         containsSubstring(low, "knows the")) &&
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

    // 2. Populate live SaveGame facts (only once a real savegame is loaded)
    if (c && c->saveGame && c->saveGame->members > 0) {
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

    // Track substantive/clue replies per speaker (so merely bumping into an NPC
    // earlier and asking "health" doesn't prematurely cross off an open lead).
    std::set<std::string> clueSpeakers;
    std::map<std::string, std::vector<std::string>> speakerClueTexts;
    std::map<std::string, std::set<std::string>> speakerClueTopics;
    bool hasVer = false, hasAmo = false, hasCor = false;
    bool sawMulPride = false, sawHumilityReverse = false;
    std::string mulSource;

    // 3. Scan ONLY passages already witnessed by the player
    std::string prevSpeakerLow;
    std::string prevPlaceLow;
    std::string prevTopicLow;

    for (const auto &p : journal.history()) {
        std::string speaker = p.speaker;
        std::string place = p.place;
        std::string text = cleanReflow(p.text);
        if (text.empty()) continue;

        std::string low = toLowerStr(text);
        std::string spLow = toLowerStr(speaker);
        std::string plLow = toLowerStr(place);
        std::string topicLow = toLowerStr(cleanReflow(p.topic));

        bool isYesNoFollowUp =
            (topicLow == "yes" || topicLow == "no") &&
            !spLow.empty() && spLow == prevSpeakerLow && plLow == prevPlaceLow &&
            isQuestTopicName(prevTopicLow) && !isNegativeYesNoReply(low);
        std::string effectiveTopicLow = isYesNoFollowUp ? prevTopicLow : topicLow;

        // Update previous-passage tracker for the next iteration
        prevSpeakerLow = spLow;
        prevPlaceLow = plLow;
        if (topicLow != "yes" && topicLow != "no") {
            prevTopicLow = topicLow;
        }

        if (!spLow.empty()) {
            for (int v = 0; v < 8; ++v) {
                if (g_virtues[v].hasCompanion) continue;
                if (spLow == toLowerStr(kVirtueMeta[v].companion)) {
                    g_virtues[v].companion = kVirtueMeta[v].companion;
                }
            }
            if (!isFillerPassage(low) &&
                zu4_codex_is_quest_clue(text, speaker, place, effectiveTopicLow)) {
                clueSpeakers.insert(spLow);
                speakerClueTexts[spLow].push_back(low);
                if (!effectiveTopicLow.empty()) {
                    speakerClueTopics[spLow].insert(effectiveTopicLow);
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

        // --- Categorize Virtue clues (explicit text keywords take priority over inherited Y/N topic) ---
        int vIdx = virtueFromTextOrPlace(low, plLow);
        if (vIdx >= 0 && vIdx < 8) {
            std::string explicitCat;
            if (containsWord(low, "mantra") || containsSubstring(low, "beh...") ||
                containsSubstring(low, "'ahm'") || containsSubstring(low, "'mu'") ||
                containsSubstring(low, "'ra'") || containsSubstring(low, "'cah'") ||
                containsSubstring(low, "'summ'") || containsSubstring(low, "'om'") ||
                containsSubstring(low, "'lum'") || containsSubstring(low, "'mul'")) {
                explicitCat = "Mantra";
            } else if (containsWord(low, "rune")) {
                explicitCat = "Rune";
            } else if (containsWord(low, "shrine")) {
                explicitCat = "Shrine";
            } else if (containsWord(low, "stone") || containsWord(low, kVirtueMeta[vIdx].dungeonWord)) {
                if (containsWord(low, kVirtueMeta[vIdx].stoneWord) && containsWord(low, "stone")) {
                    g_virtues[vIdx].stoneName = kVirtueMeta[vIdx].stoneName;
                }
                explicitCat = "Stone";
            }

            if (!explicitCat.empty()) {
                addUniqueClue(g_virtues[vIdx].clues, explicitCat, speaker, place, text, isYesNoFollowUp);
            } else if (!isNegativeYesNoReply(low)) {
                if (effectiveTopicLow.size() >= 4 && effectiveTopicLow.compare(0, 4, "mant") == 0) {
                    addUniqueClue(g_virtues[vIdx].clues, "Mantra", speaker, place, text, isYesNoFollowUp);
                } else if (effectiveTopicLow.size() >= 4 && effectiveTopicLow.compare(0, 4, "rune") == 0) {
                    addUniqueClue(g_virtues[vIdx].clues, "Rune", speaker, place, text, isYesNoFollowUp);
                } else if (effectiveTopicLow.size() >= 4 && effectiveTopicLow.compare(0, 4, "shri") == 0) {
                    addUniqueClue(g_virtues[vIdx].clues, "Shrine", speaker, place, text, isYesNoFollowUp);
                } else if (effectiveTopicLow.size() >= 4 && effectiveTopicLow.compare(0, 4, "ston") == 0) {
                    addUniqueClue(g_virtues[vIdx].clues, "Stone", speaker, place, text, isYesNoFollowUp);
                }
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

        // --- Active Leads ("Ask X about Y" / "X knows of the Rune" / "pub in Z") ---
        if ((containsWord(low, "ask") || containsWord(low, "seek") ||
             containsSubstring(low, "knows of") || containsSubstring(low, "knows where") ||
             containsSubstring(low, "knows the")) &&
            !containsSubstring(low, "ask too many") &&
            !containsSubstring(low, "what dost thou ask")) {
            std::string leadTopic = detectLeadTopic(low);
            bool matchedTarget = false;
            for (const char *target : kKnownLeadTargets) {
                std::string tLow = toLowerStr(target);
                if (tLow == spLow) continue; // Don't refer to self
                if (containsWord(low, tLow)) {
                    matchedTarget = true;
                    std::string effectiveTopic = leadTopic;
                    if (effectiveTopic.empty()) {
                        effectiveTopic = inferReferralTopicFromTarget(tLow);
                    }
                    bool dup = false;
                    for (const auto &l : g_leads) {
                        if (toLowerStr(l.targetName) == tLow && l.topic == effectiveTopic) {
                            dup = true;
                            break;
                        }
                    }
                    if (!dup) {
                        g_leads.push_back({target, effectiveTopic, speaker, place, text, false});
                    }
                    // Also file virtue-specific referrals into the virtue's clue slot
                    // (e.g., "Ask Cricket!" in Britain -> Compassion Mantra slot)
                    if (vIdx >= 0 && vIdx < 8) {
                        if (effectiveTopic == "mantra") {
                            addUniqueClue(g_virtues[vIdx].clues, "Mantra", speaker, place, text);
                        } else if (effectiveTopic == "rune") {
                            addUniqueClue(g_virtues[vIdx].clues, "Rune", speaker, place, text);
                        } else if (effectiveTopic == "shrine") {
                            addUniqueClue(g_virtues[vIdx].clues, "Shrine", speaker, place, text);
                        } else if (effectiveTopic == "stone") {
                            addUniqueClue(g_virtues[vIdx].clues, "Stone", speaker, place, text);
                        }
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

    // Mark leads completed only when the player actually obtained the relevant
    // information (not merely because they once greeted the NPC earlier).
    for (auto &lead : g_leads) {
        std::string tLow = toLowerStr(lead.targetName);
        int leadVirtue = virtueFromTextOrPlace(toLowerStr(lead.text), toLowerStr(lead.fromPlace));

        // 1. If the underlying Mantra/Rune for that virtue is already learned/found, lead is satisfied.
        if (leadVirtue >= 0 && leadVirtue < 8) {
            if (lead.topic == "mantra" && !g_virtues[leadVirtue].mantra.empty()) {
                lead.completed = true;
                continue;
            }
            if (lead.topic == "rune" && g_virtues[leadVirtue].hasRune) {
                lead.completed = true;
                continue;
            }
        }

        // 2. Otherwise mark complete only if the target actually gave a clue reply
        //    (matching the lead's topic when known).
        for (const std::string &sp : clueSpeakers) {
            if (sp == tLow || containsWord(sp, tLow)) {
                if (lead.topic.empty()) {
                    lead.completed = true;
                    break;
                }
                std::string topicPrefix = lead.topic.size() >= 4 ? lead.topic.substr(0, 4) : lead.topic;
                bool topicMatched = false;
                auto tIt = speakerClueTopics.find(sp);
                if (tIt != speakerClueTopics.end()) {
                    for (const std::string &ansTopic : tIt->second) {
                        if (ansTopic.size() >= topicPrefix.size() &&
                            ansTopic.compare(0, topicPrefix.size(), topicPrefix) == 0) {
                            topicMatched = true;
                            break;
                        }
                    }
                }
                if (!topicMatched) {
                    auto txtIt = speakerClueTexts.find(sp);
                    if (txtIt != speakerClueTexts.end()) {
                        for (const std::string &ansText : txtIt->second) {
                            if (containsSubstring(ansText, lead.topic)) {
                                topicMatched = true;
                                break;
                            }
                        }
                    }
                }
                if (topicMatched) {
                    lead.completed = true;
                    break;
                }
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

    // 6. Retroactively gather any reagent shop prices witnessed in TopicJournal passages
    bool discoveredShops = false;
    for (const auto &p : journal.history()) {
        if (observeVendorTextInternal(p.text, p.place)) {
            discoveredShops = true;
        }
    }
    if (discoveredShops) {
        saveGrimoireFile("");
    }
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

void zu4_grimoire_load(const std::string &saveDirectory) {
    g_grimoireSaveDir = saveDirectory;
    g_grimoireKnownMask = kWorkedExamplesMask;
    g_grimoireCastMask = 0;
    g_grimoireMode = 0;
    for (int s = 0; s < 26; ++s) {
        g_grimoireFailed[s].clear();
        g_grimoireNotes[s].clear();
    }
    for (int r = 0; r < 8; ++r) {
        g_reagentShops[r].clear();
        g_reagentHarvests[r].clear();
        g_reagentNotes[r].clear();
    }
    g_vendorOwnerByPlace.clear();
    g_tradeItems.clear();
    g_shopNameByPlaceCat.clear();
    if (!saveDirectory.empty()) {
        std::ifstream in(saveDirectory + kGrimoireFilename);
        std::string header;
        if (in && std::getline(in, header) && header == "U4GRIMOIRE 1") {
            std::string line;
            while (std::getline(in, line)) {
                if (line.empty()) continue;
                std::istringstream iss(line);
                char tag = 0;
                iss >> tag;
                if (tag == 'K') {
                    uint32_t mask = 0;
                    if (iss >> mask) g_grimoireKnownMask |= mask;
                } else if (tag == 'C') {
                    uint32_t mask = 0;
                    if (iss >> mask) g_grimoireCastMask |= mask;
                } else if (tag == 'M') {
                    int m = 0;
                    if ((iss >> m) && m >= 0 && m <= 2) g_grimoireMode = m;
                } else if (tag == 'F') {
                    int s = -1;
                    unsigned int m = 0;
                    if ((iss >> s >> m) && s >= 0 && s < 26 && m > 0 && m <= 255) {
                        uint8_t b = (uint8_t)m;
                        if (std::find(g_grimoireFailed[s].begin(), g_grimoireFailed[s].end(), b) == g_grimoireFailed[s].end()) {
                            g_grimoireFailed[s].push_back(b);
                        }
                    }
                } else if (tag == 'N') {
                    int s = -1;
                    std::string note;
                    if ((iss >> s >> std::quoted(note)) && s >= 0 && s < 26) {
                        g_grimoireNotes[s] = note;
                    }
                } else if (tag == 'S') {
                    int r = -1;
                    int price = 0;
                    std::string place, vendor;
                    if ((iss >> r >> price >> std::quoted(place) >> std::quoted(vendor)) &&
                        r >= 0 && r < 8 && price >= 0 && !place.empty()) {
                        upsertReagentShop(r, place, vendor, price);
                        if (!vendor.empty()) g_vendorOwnerByPlace[place] = vendor;
                    }
                } else if (tag == 'H') {
                    int r = -1, x = 0, y = 0;
                    std::string label;
                    if ((iss >> r >> x >> y >> std::quoted(label)) && r >= 0 && r < 8) {
                        bool dup = false;
                        for (const auto &hv : g_reagentHarvests[r]) {
                            if (hv.x == x && hv.y == y) { dup = true; break; }
                        }
                        if (!dup) g_reagentHarvests[r].push_back({x, y, label});
                    }
                } else if (tag == 'R') {
                    int r = -1;
                    std::string note;
                    if ((iss >> r >> std::quoted(note)) && r >= 0 && r < 8) {
                        g_reagentNotes[r] = note;
                    }
                } else if (tag == 'T') {
                    int cat = -1, price = 0;
                    std::string item, place, shop;
                    if ((iss >> cat >> price >> std::quoted(item) >> std::quoted(place) >> std::quoted(shop)) &&
                        cat >= 0 && cat <= 6 && price >= 0 && !item.empty() && !place.empty()) {
                        upsertTradeItem(cat, item, place, shop, price);
                    }
                }
            }
        }
    }
    // Any spell already mixed in the savegame counts as known!
    if (c && c->saveGame) {
        for (int s = 0; s < 26; ++s) {
            if (c->saveGame->mixtures[s] > 0) {
                g_grimoireKnownMask |= (1u << s);
            }
        }
    }
}

void zu4_grimoire_reset(const std::string &saveDirectory) {
    g_grimoireSaveDir = saveDirectory;
    g_grimoireKnownMask = kWorkedExamplesMask;
    g_grimoireCastMask = 0;
    for (int s = 0; s < 26; ++s) {
        g_grimoireFailed[s].clear();
        g_grimoireNotes[s].clear();
    }
    for (int r = 0; r < 8; ++r) {
        g_reagentShops[r].clear();
        g_reagentHarvests[r].clear();
        g_reagentNotes[r].clear();
    }
    g_vendorOwnerByPlace.clear();
    g_tradeItems.clear();
    g_shopNameByPlaceCat.clear();
    saveGrimoireFile(saveDirectory);
}

void zu4_grimoire_record_success(int spellIndex, const std::string &saveDirectory) {
    if (spellIndex < 0 || spellIndex >= 26) return;
    g_grimoireKnownMask |= (1u << spellIndex);
    saveGrimoireFile(saveDirectory);
}

void zu4_grimoire_record_failure(int spellIndex, uint8_t reagentMask, const std::string &saveDirectory) {
    if (spellIndex < 0 || spellIndex >= 26 || reagentMask == 0) return;
    auto &list = g_grimoireFailed[spellIndex];
    if (std::find(list.begin(), list.end(), reagentMask) == list.end()) {
        list.push_back(reagentMask);
        if (list.size() > 16) list.erase(list.begin());
        saveGrimoireFile(saveDirectory);
    }
}

void zu4_grimoire_record_cast(int spellIndex, const std::string &saveDirectory) {
    if (spellIndex < 0 || spellIndex >= 26) return;
    uint32_t bit = (1u << spellIndex);
    if ((g_grimoireCastMask & bit) == 0) {
        g_grimoireCastMask |= bit;
        saveGrimoireFile(saveDirectory);
    }
}

bool zu4_grimoire_observe_vendor_text(const std::string &text,
                                      const std::string &place,
                                      const std::string &saveDirectory) {
    if (observeVendorTextInternal(text, place)) {
        saveGrimoireFile(saveDirectory);
        return true;
    }
    return false;
}

bool zu4_grimoire_record_harvest(int reagentIndex,
                                 int x,
                                 int y,
                                 const std::string &saveDirectory) {
    if (reagentIndex < 0 || reagentIndex >= 8) return false;
    for (const auto &hv : g_reagentHarvests[reagentIndex]) {
        if (hv.x == x && hv.y == y) return false;
    }
    g_reagentHarvests[reagentIndex].push_back({x, y, formatHarvestLocationLabel(x, y)});
    saveGrimoireFile(saveDirectory);
    return true;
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

int zu4_grimoire_is_known(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return 0;
    if (g_grimoireMode == 2) return 1;
    if (c && c->saveGame && c->saveGame->mixtures[spellIndex] > 0) {
        g_grimoireKnownMask |= (1u << spellIndex);
    }
    return (g_grimoireKnownMask & (1u << spellIndex)) ? 1 : 0;
}

int zu4_grimoire_is_worked_example(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return 0;
    return (kWorkedExamplesMask & (1u << spellIndex)) ? 1 : 0;
}

int zu4_grimoire_is_mystery_spell(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return 0;
    return (kMysterySpellsMask & (1u << spellIndex)) ? 1 : 0;
}

int zu4_grimoire_is_mp_known(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return 0;
    if (g_grimoireMode == 2) return 1;
    return (g_grimoireCastMask & (1u << spellIndex)) ? 1 : 0;
}

int zu4_grimoire_known_count(void) {
    int count = 0;
    for (int s = 0; s < 26; ++s) {
        if (c && c->saveGame && c->saveGame->mixtures[s] > 0) {
            g_grimoireKnownMask |= (1u << s);
        }
        if (g_grimoireKnownMask & (1u << s)) ++count;
    }
    return count;
}

int zu4_grimoire_mode(void) {
    return g_grimoireMode;
}

void zu4_grimoire_set_mode(int mode) {
    if (mode < 0 || mode > 2) return;
    g_grimoireMode = mode;
    saveGrimoireFile("");
}

int zu4_grimoire_open_reference_mode(void) {
    return (g_grimoireMode == 2) ? 1 : 0;
}

void zu4_grimoire_set_open_reference_mode(int enabled) {
    g_grimoireMode = (enabled != 0) ? 2 : 0;
    saveGrimoireFile("");
}

int zu4_grimoire_failed_count(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return 0;
    return (int)g_grimoireFailed[spellIndex].size();
}

uint8_t zu4_grimoire_failed_mask_at(int spellIndex, int idx) {
    if (spellIndex < 0 || spellIndex >= 26) return 0;
    if (idx < 0 || idx >= (int)g_grimoireFailed[spellIndex].size()) return 0;
    return g_grimoireFailed[spellIndex][idx];
}

const char *zu4_grimoire_spell_note(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return "";
    return g_grimoireNotes[spellIndex].c_str();
}

void zu4_grimoire_set_spell_note(int spellIndex, const char *note) {
    if (spellIndex < 0 || spellIndex >= 26) return;
    g_grimoireNotes[spellIndex] = note ? note : "";
    saveGrimoireFile("");
}

const char *zu4_grimoire_spell_manual_prose(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return "";
    return kGrimoireManualProse[spellIndex];
}

const char *zu4_grimoire_spell_hint(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return "";
    return kGrimoireSpellHints[spellIndex];
}

const char *zu4_grimoire_spell_exertion(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return "";
    return kGrimoireSpellExertion[spellIndex];
}

const char *zu4_grimoire_spell_exertion_note(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return "";
    return kGrimoireSpellExertionNote[spellIndex];
}

const char *zu4_grimoire_spell_school(int spellIndex) {
    if (spellIndex < 0 || spellIndex >= 26) return "";
    return kGrimoireSpellSchool[spellIndex];
}

const char *zu4_grimoire_reagent_essence(int reagentIndex) {
    if (reagentIndex < 0 || reagentIndex >= 8) return "";
    return kReagentEssences[reagentIndex];
}

const char *zu4_grimoire_reagent_lore(int reagentIndex) {
    if (reagentIndex < 0 || reagentIndex >= 8) return "";
    return kReagentLore[reagentIndex];
}

int zu4_grimoire_reagent_shop_count(int reagentIndex) {
    if (reagentIndex < 0 || reagentIndex >= 8) return 0;
    return (int)g_reagentShops[reagentIndex].size();
}

int zu4_grimoire_reagent_shop_at(int reagentIndex, int idx, Zu4ReagentShop *out) {
    if (!out || reagentIndex < 0 || reagentIndex >= 8) return 0;
    const auto &list = g_reagentShops[reagentIndex];
    if (idx < 0 || idx >= (int)list.size()) return 0;
    out->place = list[idx].place.c_str();
    out->vendor = list[idx].vendor.c_str();
    out->price = list[idx].price;
    return 1;
}

int zu4_grimoire_reagent_harvest_count(int reagentIndex) {
    if (reagentIndex < 0 || reagentIndex >= 8) return 0;
    return (int)g_reagentHarvests[reagentIndex].size();
}

int zu4_grimoire_reagent_harvest_at(int reagentIndex, int idx, Zu4ReagentHarvest *out) {
    if (!out || reagentIndex < 0 || reagentIndex >= 8) return 0;
    const auto &list = g_reagentHarvests[reagentIndex];
    if (idx < 0 || idx >= (int)list.size()) return 0;
    out->x = list[idx].x;
    out->y = list[idx].y;
    out->label = list[idx].label.c_str();
    return 1;
}

const char *zu4_grimoire_reagent_note(int reagentIndex) {
    if (reagentIndex < 0 || reagentIndex >= 8) return "";
    return g_reagentNotes[reagentIndex].c_str();
}

void zu4_grimoire_set_reagent_note(int reagentIndex, const char *note) {
    if (reagentIndex < 0 || reagentIndex >= 8) return;
    g_reagentNotes[reagentIndex] = note ? note : "";
    saveGrimoireFile("");
}

int zu4_codex_trade_count(void) {
    return (int)g_tradeItems.size();
}

int zu4_codex_trade_at(int idx, Zu4TradeItem *out) {
    if (!out || idx < 0 || idx >= (int)g_tradeItems.size()) return 0;
    const auto &tr = g_tradeItems[idx];
    out->category = tr.category;
    out->item = tr.item.c_str();
    out->place = tr.place.c_str();
    out->shop = tr.shop.c_str();
    out->price = tr.price;
    return 1;
}

} // extern "C"
