#ifndef ZU4_DESKTOP_JOURNAL_H
#define ZU4_DESKTOP_JOURNAL_H

#include <stdint.h>

#ifdef __cplusplus
#include <string>
#include <utility>
#include <vector>
struct Person;

void zu4_desktop_journal_load(const std::string &saveDirectory);
bool zu4_desktop_journal_save(const std::string &saveDirectory);
bool zu4_desktop_journal_reset(const std::string &saveDirectory);
void zu4_desktop_journal_observe(const std::string &text,
                                 const std::string &source,
                                 const std::string &speaker = "",
                                 const std::string &place = "",
                                 const std::string &kind = "",
                                 const std::string &topic = "");
void zu4_desktop_journal_dialogue(const std::string &text,
                                  Person *talker,
                                  const std::string &topic = "",
                                  const std::string &speakerOverride = "");
void zu4_desktop_journal_vendor_dialogue(const std::string &text);
void zu4_desktop_journal_set_conversation(Person *talker,
                                          const std::vector<std::string> &validKeywords,
                                          bool isHawkwind,
                                          bool isBeggar,
                                          bool canJoin);
void zu4_desktop_journal_clear_conversation(void);
void zu4_desktop_journal_notify_location(void);
void zu4_desktop_observe_karma(int karmaAction);

/* Live message log & active conversation lifecycle (NPCs and Vendors). */
void zu4_desktop_log_message(const char *text);
void zu4_desktop_conv_begin(Person *talker, const std::string &overrideSpeaker = "");
void zu4_desktop_conv_append_turn(bool isPlayer,
                                  const std::string &text,
                                  const std::string &speakerOverride = "",
                                  bool preserveLineBreaks = false);
void zu4_desktop_conv_mark_asked(const std::string &keyword);
void zu4_desktop_conv_set_prompt_hint(const std::string &hint);
void zu4_desktop_conv_set_yesno(Person *talker);
void zu4_desktop_conv_set_amount(Person *talker, int maxDigits);
void zu4_desktop_conv_set_choices(const std::vector<std::pair<std::string, std::string>> &choices,
                                  bool lastIsDismiss = false);
void zu4_desktop_conv_set_vendor_topics(const std::vector<std::string> &validTopics);
void zu4_desktop_conv_clear_prompt(void);
void zu4_desktop_conv_end(void);
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef enum Zu4DesktopConvPrompt {
    ZU4_CONV_PROMPT_NONE = 0,
    ZU4_CONV_PROMPT_TOPICS,
    ZU4_CONV_PROMPT_YESNO,
    ZU4_CONV_PROMPT_CHOICES,
    ZU4_CONV_PROMPT_AMOUNT
} Zu4DesktopConvPrompt;

typedef struct Zu4DesktopPassage {
    int index;
    const char *text;
    const char *source;
    const char *speaker;
    const char *place;
    const char *kind;
    const char *topic;
    int favorite;
    int isQuestClue;
    uint64_t noteId;
} Zu4DesktopPassage;

typedef struct Zu4DesktopNote {
    uint64_t id;
    int passageIndex;
    const char *text;
} Zu4DesktopNote;

typedef struct Zu4DesktopTopic {
    const char *keyword;
    const char *title;
    int isContextual;
    int isDismiss;
    int alreadyAsked;
} Zu4DesktopTopic;

typedef struct Zu4DesktopKnownWord {
    const char *word;
    const char *source;
} Zu4DesktopKnownWord;

typedef struct Zu4DesktopLogEntry {
    uint64_t id;
    int kind; /* 0 = normal, 1 = conversation summary, 2 = virtue positive, 3 = virtue lapse */
    const char *text;
} Zu4DesktopLogEntry;

typedef struct Zu4DesktopConvTurn {
    uint64_t id;
    int isPlayer;
    const char *speaker;
    const char *text;
} Zu4DesktopConvTurn;

int zu4_desktop_journal_is_writable(void);
int zu4_desktop_journal_passage_count(void);
int zu4_desktop_journal_passage_at(int listIndex, Zu4DesktopPassage *out);

int zu4_desktop_journal_note_count(void);
int zu4_desktop_journal_note_at(int index, Zu4DesktopNote *out);

int zu4_desktop_journal_toggle_favorite(int passageIndex);
uint64_t zu4_desktop_journal_save_note(int passageIndex, uint64_t noteId, const char *text);
int zu4_desktop_journal_delete_note(uint64_t noteId);

int zu4_desktop_journal_known_word_count(void);
int zu4_desktop_journal_known_word_at(int index, Zu4DesktopKnownWord *out);

int zu4_desktop_journal_active_topic_count(void);
int zu4_desktop_journal_active_topic_at(int index, Zu4DesktopTopic *out);
const char *zu4_desktop_journal_active_speaker(void);
const char *zu4_desktop_conv_appearance(void);

int zu4_desktop_log_count(void);
int zu4_desktop_log_at(int index, Zu4DesktopLogEntry *out);

int zu4_desktop_conv_active(void);
int zu4_desktop_conv_prompt_mode(void);
int zu4_desktop_conv_amount_max_digits(void);
const char *zu4_desktop_conv_prompt_hint(void);
int zu4_desktop_conv_turn_count(void);
int zu4_desktop_conv_turn_at(int index, Zu4DesktopConvTurn *out);

int zu4_desktop_world_location(char *buffer, int capacity);
int zu4_desktop_global_topic_hints_enabled(void);
void zu4_desktop_set_global_topic_hints(int enabled);
int zu4_desktop_conscience_notes_enabled(void);
void zu4_desktop_set_conscience_notes(int enabled);
const char *zu4_desktop_input_buffer(void);
void zu4_desktop_set_input_buffer(const char *text);
void zu4_desktop_submit_topic(const char *keyword);
void zu4_desktop_submit_choice(const char *keyStr);

#ifdef __cplusplus
}
#endif

#endif /* ZU4_DESKTOP_JOURNAL_H */
