#ifndef ZU4_DESKTOP_JOURNAL_H
#define ZU4_DESKTOP_JOURNAL_H

#include <stdint.h>

#ifdef __cplusplus
#include <string>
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
                                  const std::string &topic = "");
void zu4_desktop_journal_set_conversation(Person *talker,
                                          const std::vector<std::string> &validKeywords,
                                          bool isHawkwind,
                                          bool isBeggar,
                                          bool canJoin);
void zu4_desktop_journal_clear_conversation(void);
void zu4_desktop_journal_notify_location(void);
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct Zu4DesktopPassage {
    int index;
    const char *text;
    const char *source;
    const char *speaker;
    const char *place;
    const char *kind;
    const char *topic;
    int favorite;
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
} Zu4DesktopTopic;

typedef struct Zu4DesktopKnownWord {
    const char *word;
    const char *source;
} Zu4DesktopKnownWord;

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

int zu4_desktop_world_location(char *buffer, int capacity);
void zu4_desktop_submit_topic(const char *keyword);

#ifdef __cplusplus
}
#endif

#endif /* ZU4_DESKTOP_JOURNAL_H */
