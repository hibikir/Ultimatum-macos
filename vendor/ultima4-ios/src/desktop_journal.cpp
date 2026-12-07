/*
 * desktop_journal.cpp
 * Portable desktop bridge exposing Ultimatum's TopicJournal & JournalNotebook
 * to a native desktop UI host (macOS AppKit/SwiftUI, etc.).
 */

#include "desktop_journal.h"

#include <SDL.h>
#include <algorithm>
#include <cctype>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <string>
#include <sys/stat.h>
#include <vector>

#include "context.h"
#include "error.h"
#include "game.h"
#include "journal_notebook.h"
#include "location.h"
#include "map.h"
#include "names.h"
#include "person.h"
#include "topicjournal.h"

#ifdef ZU4_MACOS
#include "macos_host.h"
#endif

namespace {

TopicJournal g_journal;
JournalNotebook g_notebook;
bool g_writable = true;
std::string g_saveDirectory;
const char *const kTopicsFilename = "topics.txt";
const char *const kNotebookFilename = "journal-notebook.dat";

struct FilteredPassage {
    int historyIndex;
};

std::vector<FilteredPassage> g_filteredPassages;
std::vector<TopicJournal::Choice> g_activeTopics;
std::string g_activeSpeaker;
std::string g_lastLocationSummary;

void notifyHostChanged() {
#ifdef ZU4_MACOS
    zu4_macos_journal_notify_changed();
#endif
}

std::string normalizeForNoiseFilter(const std::string &text) {
    std::string normalized;
    normalized.reserve(text.size());
    for (unsigned char ch : text) {
        if (std::isalnum(ch)) {
            normalized += (char)std::tolower(ch);
        }
    }
    return normalized;
}

bool isTrivialPassage(const std::string &text) {
    const std::string normalized = normalizeForNoiseFilter(text);
    return normalized.empty() || normalized == "bye" || normalized == "farewell" ||
           normalized == "yourinterest" || normalized == "whatelse";
}

void rebuildFilteredPassages() {
    g_filteredPassages.clear();
    const auto &history = g_journal.history();
    g_filteredPassages.reserve(history.size());
    for (int i = 0; i < (int)history.size(); ++i) {
        if (!isTrivialPassage(history[i].text)) {
            g_filteredPassages.push_back({i});
        }
    }
}

std::string notebookKeyForIndex(int historyIndex) {
    const auto &history = g_journal.history();
    if (historyIndex < 0 || historyIndex >= (int)history.size()) return "";
    return JournalNotebook::key(history[historyIndex]);
}

std::string activeSaveDirectory() {
    if (!g_saveDirectory.empty()) return g_saveDirectory;
    return gameSaveDirectory();
}

bool commitNotebook(const JournalNotebook &previous) {
    const std::string dir = activeSaveDirectory();
    if (g_writable && !dir.empty() &&
        g_journal.save(dir + kTopicsFilename) &&
        g_notebook.save(dir + kNotebookFilename)) {
        notifyHostChanged();
        return true;
    }
    g_notebook = previous;
    return false;
}

void pushKey(SDL_Keycode sym) {
    SDL_Event ev;
    SDL_zero(ev);
    ev.type = SDL_KEYDOWN;
    ev.key.state = SDL_PRESSED;
    ev.key.keysym.sym = sym;
    ev.key.keysym.scancode = SDL_GetScancodeFromKey(sym);
    SDL_PushEvent(&ev);

    ev.type = SDL_KEYUP;
    ev.key.state = SDL_RELEASED;
    SDL_PushEvent(&ev);
}

} // namespace

void zu4_desktop_journal_load(const std::string &saveDirectory) {
    g_saveDirectory = saveDirectory;
    g_journal.clear();
    g_notebook.clear();
    g_activeTopics.clear();
    g_activeSpeaker.clear();

    struct stat info;
    const std::string topicsPath = saveDirectory + kTopicsFilename;
    const int found = stat(topicsPath.c_str(), &info);
    bool topicsOk = (found == 0) ? g_journal.load(topicsPath) : (errno == ENOENT);
    bool notebookOk = g_notebook.load(saveDirectory + kNotebookFilename) &&
                      g_notebook.validFor(g_journal);
    g_writable = topicsOk && notebookOk;
    if (!g_writable) {
        zu4_error(ZU4_LOG_WRN,
                  "Journal notes could not be read; preserved on disk and editing disabled.");
    }
    rebuildFilteredPassages();
    notifyHostChanged();
}

bool zu4_desktop_journal_save(const std::string &saveDirectory) {
    g_saveDirectory = saveDirectory;
    if (!g_writable) return true;
    return g_journal.save(saveDirectory + kTopicsFilename) &&
           g_notebook.save(saveDirectory + kNotebookFilename);
}

bool zu4_desktop_journal_reset(const std::string &saveDirectory) {
    g_saveDirectory = saveDirectory;
    g_journal.clear();
    g_notebook.clear();
    g_activeTopics.clear();
    g_activeSpeaker.clear();
    g_writable = true;
    rebuildFilteredPassages();
    bool ok = TopicJournal().save(saveDirectory + kTopicsFilename) &&
              JournalNotebook().save(saveDirectory + kNotebookFilename);
    notifyHostChanged();
    return ok;
}

void zu4_desktop_journal_observe(const std::string &text,
                                 const std::string &source,
                                 const std::string &speaker,
                                 const std::string &place,
                                 const std::string &kind,
                                 const std::string &topic) {
    if (!g_writable || text.empty()) return;
    const size_t beforeCount = g_journal.history().size();
    const size_t beforeWords = g_journal.entries().size();
    g_journal.observe(text, source, speaker, place, kind, topic);
    if (g_journal.history().size() != beforeCount || g_journal.entries().size() != beforeWords) {
        const std::string dir = activeSaveDirectory();
        if (!dir.empty() && !g_journal.save(dir + kTopicsFilename)) {
            zu4_error(ZU4_LOG_WRN, "Unable to save discovered conversation topics.");
        }
        rebuildFilteredPassages();
        notifyHostChanged();
    }
}

void zu4_desktop_journal_dialogue(const std::string &text,
                                  Person *talker,
                                  const std::string &topic) {
    if (text.empty() || !c || !c->location || !c->location->map) return;
    const std::string place = c->location->map->getName();
    std::string speaker = talker ? talker->getName() : "";
    if (speaker == "(unnamed person)") speaker.clear();
    const std::string source =
        speaker.empty() ? ("Conversation in " + place) : (speaker + " in " + place);
    zu4_desktop_journal_observe(text, source, speaker, place,
                                speaker.empty() ? "conversation" : "person", topic);
}

void zu4_desktop_journal_set_conversation(Person *talker,
                                          const std::vector<std::string> &validKeywords,
                                          bool isHawkwind,
                                          bool isBeggar,
                                          bool canJoin) {
    g_activeTopics.clear();
    std::string speaker = talker ? talker->getName() : "";
    if (speaker == "(unnamed person)") speaker.clear();
    g_activeSpeaker = speaker;

    if (isHawkwind) {
        for (int i = 0; i < 8; ++i) {
            std::string virtue = getVirtueName(static_cast<Virtue>(i));
            std::string lower = virtue;
            std::transform(lower.begin(), lower.end(), lower.begin(),
                           [](unsigned char ch) { return (char)std::tolower(ch); });
            g_activeTopics.push_back(
                TopicJournal::Choice(lower, virtue, TopicJournal::CHOICE_ACTION));
        }
        g_activeTopics.push_back(TopicJournal::Choice("bye", "Bye", TopicJournal::CHOICE_DISMISS));
    } else {
        g_activeTopics = g_journal.choices(validKeywords);
        auto hasKeyword = [&](const std::string &kw) {
            return std::any_of(g_activeTopics.begin(), g_activeTopics.end(),
                               [&](const TopicJournal::Choice &ch) { return ch.keyword == kw; });
        };
        if (isBeggar && !hasKeyword("give")) {
            g_activeTopics.push_back(TopicJournal::Choice("give", "Give", TopicJournal::CHOICE_ACTION));
        }
        if (canJoin && !hasKeyword("join")) {
            g_activeTopics.push_back(TopicJournal::Choice("join", "Join", TopicJournal::CHOICE_ACTION));
        }
    }
    notifyHostChanged();
}

void zu4_desktop_journal_clear_conversation(void) {
    if (g_activeTopics.empty() && g_activeSpeaker.empty()) return;
    g_activeTopics.clear();
    g_activeSpeaker.clear();
    notifyHostChanged();
}

void zu4_desktop_journal_notify_location(void) {
    char buf[256];
    if (zu4_desktop_world_location(buf, sizeof(buf))) {
        if (g_lastLocationSummary != buf) {
            g_lastLocationSummary = buf;
            notifyHostChanged();
        }
    }
}

extern "C" {

int zu4_desktop_journal_is_writable(void) {
    return g_writable ? 1 : 0;
}

int zu4_desktop_journal_passage_count(void) {
    return (int)g_filteredPassages.size();
}

int zu4_desktop_journal_passage_at(int listIndex, Zu4DesktopPassage *out) {
    if (!out || listIndex < 0 || listIndex >= (int)g_filteredPassages.size()) return 0;
    const int histIndex = g_filteredPassages[listIndex].historyIndex;
    const auto &history = g_journal.history();
    if (histIndex < 0 || histIndex >= (int)history.size()) return 0;
    const auto &p = history[histIndex];
    const std::string key = JournalNotebook::key(p);

    out->index = histIndex;
    out->text = p.text.c_str();
    out->source = p.source.c_str();
    out->speaker = p.speaker.c_str();
    out->place = p.place.c_str();
    out->kind = p.kind.c_str();
    out->topic = p.topic.c_str();
    out->favorite = g_notebook.favorite(key) ? 1 : 0;
    out->noteId = g_notebook.attachedNote(key);
    return 1;
}

int zu4_desktop_journal_note_count(void) {
    return (int)g_notebook.notes().size();
}

int zu4_desktop_journal_note_at(int index, Zu4DesktopNote *out) {
    if (!out || index < 0 || index >= (int)g_notebook.notes().size()) return 0;
    const auto &note = g_notebook.notes()[index];
    out->id = note.id;
    out->text = note.text.c_str();
    out->passageIndex = -1;
    if (!note.passage.empty()) {
        const auto &history = g_journal.history();
        for (int i = 0; i < (int)history.size(); ++i) {
            if (JournalNotebook::key(history[i]) == note.passage) {
                out->passageIndex = i;
                break;
            }
        }
    }
    return 1;
}

int zu4_desktop_journal_toggle_favorite(int passageIndex) {
    if (!g_writable) return 0;
    const std::string key = notebookKeyForIndex(passageIndex);
    if (key.empty()) return 0;
    JournalNotebook previous = g_notebook;
    return (g_notebook.toggleFavorite(key) && commitNotebook(previous)) ? 1 : 0;
}

uint64_t zu4_desktop_journal_save_note(int passageIndex, uint64_t noteId, const char *text) {
    if (!g_writable || !text || passageIndex < -1) return 0;
    const std::string key = (passageIndex < 0) ? "" : notebookKeyForIndex(passageIndex);
    if (passageIndex >= 0 && key.empty()) return 0;
    JournalNotebook previous = g_notebook;
    uint64_t savedId = g_notebook.setNote(noteId, key, text);
    return (savedId && commitNotebook(previous)) ? savedId : 0;
}

int zu4_desktop_journal_delete_note(uint64_t noteId) {
    if (!g_writable) return 0;
    JournalNotebook previous = g_notebook;
    return (g_notebook.deleteNote(noteId) && commitNotebook(previous)) ? 1 : 0;
}

int zu4_desktop_journal_known_word_count(void) {
    return (int)g_journal.entries().size();
}

int zu4_desktop_journal_known_word_at(int index, Zu4DesktopKnownWord *out) {
    const auto &entries = g_journal.entries();
    if (!out || index < 0 || index >= (int)entries.size()) return 0;
    out->word = entries[index].word.c_str();
    out->source = entries[index].source.c_str();
    return 1;
}

int zu4_desktop_journal_active_topic_count(void) {
    return (int)g_activeTopics.size();
}

int zu4_desktop_journal_active_topic_at(int index, Zu4DesktopTopic *out) {
    if (!out || index < 0 || index >= (int)g_activeTopics.size()) return 0;
    out->keyword = g_activeTopics[index].keyword.c_str();
    out->title = g_activeTopics[index].title.c_str();
    return 1;
}

const char *zu4_desktop_journal_active_speaker(void) {
    return g_activeSpeaker.c_str();
}

int zu4_desktop_world_location(char *buffer, int capacity) {
    if (!buffer || capacity <= 0) return 0;
    if (!c || !c->location || !c->location->map) {
        buffer[0] = '\0';
        return 0;
    }
    const char *mapName = c->location->map->getName().c_str();
    if (c->location->context & CTX_DUNGEON) {
        snprintf(buffer, (size_t)capacity, "%s · Level %d (%d, %d)",
                 mapName, c->location->coords.z + 1,
                 c->location->coords.x, c->location->coords.y);
    } else if (c->location->context & CTX_COMBAT) {
        snprintf(buffer, (size_t)capacity, "%s · Combat", mapName);
    } else {
        snprintf(buffer, (size_t)capacity, "%s (%d, %d)",
                 mapName, c->location->coords.x, c->location->coords.y);
    }
    return 1;
}

void zu4_desktop_submit_topic(const char *keyword) {
    if (!keyword || !keyword[0]) return;
    for (const unsigned char *p = (const unsigned char *)keyword; *p; ++p) {
        int ch = std::tolower(*p);
        if (ch >= 32 && ch < 127) {
            pushKey((SDL_Keycode)ch);
        }
    }
    pushKey(SDLK_RETURN);
}

} // extern "C"
