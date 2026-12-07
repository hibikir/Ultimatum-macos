#ifndef ZU4_U4_CODEX_H
#define ZU4_U4_CODEX_H

#include <stdint.h>

#ifdef __cplusplus
#include <string>
#include <vector>
class TopicJournal;

void zu4_codex_rebuild(const TopicJournal &journal);
void zu4_codex_load_deeds(const std::string &saveDirectory);
void zu4_codex_reset_deeds(const std::string &saveDirectory);
void zu4_grimoire_load(const std::string &saveDirectory);
void zu4_grimoire_reset(const std::string &saveDirectory);
void zu4_grimoire_record_success(int spellIndex, const std::string &saveDirectory);
void zu4_grimoire_record_failure(int spellIndex, uint8_t reagentMask, const std::string &saveDirectory);
void zu4_grimoire_record_cast(int spellIndex, const std::string &saveDirectory);
bool zu4_codex_record_karma_action(int karmaAction,
                                   const std::string &saveDirectory,
                                   std::string &outLogText,
                                   bool &outIsPositive);
bool zu4_codex_is_quest_clue(const std::string &text,
                             const std::string &speaker,
                             const std::string &place);
std::vector<std::string> zu4_codex_referred_topics_for_speaker(const std::string &speaker);
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct Zu4CodexClue {
    const char *category; /* "Mantra", "Rune", "Shrine", "Stone", "Lore", "Quest" */
    const char *speaker;
    const char *place;
    const char *text;
} Zu4CodexClue;

typedef struct Zu4CodexDeed {
    int isPositive;
    const char *text;
} Zu4CodexDeed;

typedef struct Zu4CodexVirtue {
    int index;            /* 0..7 */
    const char *name;
    const char *town;
    const char *companion;    /* Empty until actually met or recruited */
    const char *stoneName;    /* Empty until stone color heard or stone found */
    const char *mantra;       /* Empty until actually heard */
    const char *mantraSource;
    const char *hawkwindNote; /* Latest Hawkwind assessment heard by player */
    int readyForShrine;
    int hasRune;
    int hasStone;
    int isAvatar;
    int hasCompanion;
    int clueCount;
    int deedCount;
} Zu4CodexVirtue;

typedef struct Zu4CodexQuestItem {
    int index;
    const char *title;
    const char *group;   /* "Great Quest" or "Lore & Reagents" */
    const char *status;  /* e.g. "Found", "2/3 Parts", "1/3 Syllables", "Clues Heard", "Undiscovered" */
    const char *detail;  /* e.g. discovered syllables "VER · ? · ?" */
    int discovered;      /* 1 if heard any clue or acquired */
    int completed;       /* 1 if acquired / completed */
    int clueCount;
} Zu4CodexQuestItem;

typedef struct Zu4CodexLead {
    const char *targetName;
    const char *topic;
    const char *fromSpeaker;
    const char *fromPlace;
    const char *text;
    int completed;
} Zu4CodexLead;

typedef struct Zu4CodexAskTopic {
    const char *keyword;
    const char *title;
    const char *group;   /* "Quest", "Virtue", "Reagent" */
} Zu4CodexAskTopic;

int zu4_codex_visited_castle_britannia(void);

int zu4_codex_virtue_info(int virtueIndex, Zu4CodexVirtue *out);
int zu4_codex_virtue_clue_count(int virtueIndex);
int zu4_codex_virtue_clue_at(int virtueIndex, int clueIndex, Zu4CodexClue *out);
int zu4_codex_virtue_deed_count(int virtueIndex);
int zu4_codex_virtue_deed_at(int virtueIndex, int deedIndex, Zu4CodexDeed *out);

int zu4_codex_quest_item_count(void);
int zu4_codex_quest_item_at(int itemIndex, Zu4CodexQuestItem *out);
int zu4_codex_quest_clue_count(int itemIndex);
int zu4_codex_quest_clue_at(int itemIndex, int clueIndex, Zu4CodexClue *out);

int zu4_codex_lead_count(void);
int zu4_codex_lead_at(int leadIndex, Zu4CodexLead *out);

int zu4_codex_askable_topic_count(void);
int zu4_codex_askable_topic_at(int index, Zu4CodexAskTopic *out);

/* Interactive Book of Mystic Wisdom (Grimoire & Herbarium)
 * Grimoire modes: 0 = Manual-Faithful, 1 = Alchemist Hard Mode, 2 = Open Reference */
int zu4_grimoire_is_known(int spellIndex);
int zu4_grimoire_is_worked_example(int spellIndex);
int zu4_grimoire_is_mystery_spell(int spellIndex);
int zu4_grimoire_is_mp_known(int spellIndex);
int zu4_grimoire_known_count(void);
int zu4_grimoire_mode(void);
void zu4_grimoire_set_mode(int mode);
int zu4_grimoire_open_reference_mode(void);
void zu4_grimoire_set_open_reference_mode(int enabled);
int zu4_grimoire_failed_count(int spellIndex);
uint8_t zu4_grimoire_failed_mask_at(int spellIndex, int idx);
const char *zu4_grimoire_spell_note(int spellIndex);
void zu4_grimoire_set_spell_note(int spellIndex, const char *note);
const char *zu4_grimoire_spell_manual_prose(int spellIndex);
const char *zu4_grimoire_spell_hint(int spellIndex);
const char *zu4_grimoire_spell_exertion(int spellIndex);
const char *zu4_grimoire_spell_exertion_note(int spellIndex);
const char *zu4_grimoire_spell_school(int spellIndex);
const char *zu4_grimoire_reagent_essence(int reagentIndex);
const char *zu4_grimoire_reagent_lore(int reagentIndex);

#ifdef __cplusplus
}
#endif

#endif /* ZU4_U4_CODEX_H */
