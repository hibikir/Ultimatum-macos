/*
 * desktop_journal.cpp
 * Portable desktop bridge exposing Ultimatum's TopicJournal, JournalNotebook,
 * live message log, and smart active conversation state to a native desktop UI host.
 */

#include "desktop_journal.h"

#include <SDL.h>
#include <algorithm>
#include <cctype>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <set>
#include <string>
#include <sys/stat.h>
#include <vector>

#include "context.h"
#include "conversation.h"
#include "error.h"
#include "event.h"
#include "game.h"
#include "journal_notebook.h"
#include "location.h"
#include "map.h"
#include "names.h"
#include "person.h"
#include "topicjournal.h"
#include "u4_codex.h"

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
    bool isQuestClue;
};

struct ActiveTopic {
    std::string keyword;
    std::string title;
    bool isContextual;
    bool isDismiss;
    bool alreadyAsked;
};

struct LogLine {
    uint64_t id;
    int kind; /* 0 = normal, 1 = conversation summary */
    std::string text;
};

struct ConvTurn {
    uint64_t id;
    bool isPlayer;
    std::string speaker;
    std::string text;
};

std::vector<FilteredPassage> g_filteredPassages;
std::vector<ActiveTopic> g_activeTopics;
std::string g_activeSpeaker;
std::string g_lastLocationSummary;

// Live message log state
const size_t kMaxLogLines = 160;
std::vector<LogLine> g_logLines;
std::string g_logPartial;
uint64_t g_nextLogId = 1;
uint64_t g_partialLogId = 1;

// Active conversation state (NPCs & Vendors)
bool g_convActive = false;
int g_convPromptMode = ZU4_CONV_PROMPT_NONE;
int g_convAmountMaxDigits = 4;
std::string g_convPromptHint;
std::string g_convAppearance;
bool g_convHasStandardLook = false;
bool g_globalTopicHints = false;
bool g_conscienceNotesEnabled = true;
std::string g_convNpcText;
std::set<std::string> g_convAskedKeys;
std::vector<ConvTurn> g_convTurns;
uint64_t g_nextTurnId = 1;

void notifyHostChanged() {
#ifdef ZU4_MACOS
    zu4_macos_journal_notify_changed();
#endif
}

std::string toLowerCopy(const std::string &s) {
    std::string out = s;
    std::transform(out.begin(), out.end(), out.begin(),
                   [](unsigned char ch) { return (char)std::tolower(ch); });
    return out;
}

std::string capitalizeWord(const std::string &s) {
    if (s.empty()) return "";
    std::string out = toLowerCopy(s);
    out[0] = (char)std::toupper((unsigned char)out[0]);
    return out;
}

std::string sanitizeDisplayText(const std::string &raw) {
    std::string out;
    out.reserve(raw.size());
    int newlineRun = 0;
    for (unsigned char ch : raw) {
        if (ch == '\r') continue;
        if (ch == '\n') {
            if (++newlineRun <= 2) out += '\n';
        } else if (ch == '\t') {
            newlineRun = 0;
            out += ' ';
        } else if (ch >= 32 && ch < 127) {
            newlineRun = 0;
            out += (char)ch;
        }
    }
    size_t start = 0;
    while (start < out.size() && (out[start] == ' ' || out[start] == '\n')) ++start;
    size_t end = out.size();
    while (end > start && (out[end - 1] == ' ' || out[end - 1] == '\n')) --end;
    return out.substr(start, end - start);
}

std::string canonicalU4Key(const std::string &word) {
    std::string lower = toLowerCopy(word);
    size_t s = 0;
    while (s < lower.size() && std::isspace((unsigned char)lower[s])) ++s;
    size_t e = lower.size();
    while (e > s && std::isspace((unsigned char)lower[e - 1])) --e;
    lower = lower.substr(s, e - s);
    if (lower.size() > 4) return lower.substr(0, 4);
    return lower;
}

std::string reflowProse(const std::string &cleaned) {
    std::string out;
    out.reserve(cleaned.size());
    for (size_t i = 0; i < cleaned.size(); ++i) {
        if (cleaned[i] == '\n') {
            if (i + 1 < cleaned.size() && cleaned[i + 1] == '\n') {
                out += "\n\n";
                while (i + 1 < cleaned.size() && cleaned[i + 1] == '\n') ++i;
            } else {
                if (!out.empty() && out.back() != ' ' && out.back() != '\n') {
                    out += ' ';
                }
            }
        } else {
            out += cleaned[i];
        }
    }
    return out;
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
    std::string prevSpeaker;
    std::string prevPlace;
    std::string prevTopic;
    for (int i = 0; i < (int)history.size(); ++i) {
        std::string topicLow = toLowerCopy(history[i].topic);
        std::string effectiveTopic = history[i].topic;
        if ((topicLow == "yes" || topicLow == "no") &&
            !history[i].speaker.empty() &&
            history[i].speaker == prevSpeaker &&
            history[i].place == prevPlace &&
            !prevTopic.empty()) {
            effectiveTopic = prevTopic;
        }
        prevSpeaker = history[i].speaker;
        prevPlace = history[i].place;
        if (topicLow != "yes" && topicLow != "no") {
            prevTopic = history[i].topic;
        }
        if (!isTrivialPassage(history[i].text)) {
            bool isClue = zu4_codex_is_quest_clue(history[i].text,
                                                  history[i].speaker,
                                                  history[i].place,
                                                  effectiveTopic);
            g_filteredPassages.push_back({i, isClue});
        }
    }
    zu4_codex_rebuild(g_journal);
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

std::string speakerLabelFor(Person *talker, const std::string &overrideSpeaker = "") {
    if (!overrideSpeaker.empty()) return overrideSpeaker;
    if (!talker) return "";
    std::string speaker = talker->getName();
    if (speaker == "(unnamed person)") speaker.clear();
    return speaker;
}

std::vector<std::string> extractSpokenWords(const std::string &text) {
    std::vector<std::string> words;
    std::string cur;
    for (unsigned char ch : text) {
        if (std::isalpha(ch)) {
            cur += (char)std::tolower(ch);
        } else {
            if (cur.size() >= 2) words.push_back(cur);
            cur.clear();
        }
    }
    if (cur.size() >= 2) words.push_back(cur);
    return words;
}

bool keywordMatchesSpokenWord(const std::string &validKwLower, const std::string &spokenLower) {
    if (validKwLower.empty() || spokenLower.empty()) return false;
    if (validKwLower.size() >= 4) {
        return spokenLower.size() >= 4 &&
               spokenLower.compare(0, 4, validKwLower, 0, 4) == 0;
    }
    return spokenLower == validKwLower;
}

bool isBaseStandardKeyword(const std::string &kwLower) {
    return kwLower == "name" || kwLower == "job" || kwLower == "look" ||
           kwLower == "bye" || kwLower == "give" || kwLower == "join" ||
           kwLower == "yes" || kwLower == "no";
}

void pushLogLine(const std::string &rawLine, int kind = 0) {
    std::string cleaned = sanitizeDisplayText(rawLine);
    if (cleaned.empty()) return;
    if (cleaned == "Press Alt-h for help" || cleaned == "Press Opt-h for help") return;
    if (!g_logLines.empty() && g_logLines.back().text == cleaned && g_logLines.back().kind == kind) {
        return;
    }
    g_logLines.push_back({g_nextLogId++, kind, cleaned});
    if (g_logLines.size() > kMaxLogLines) {
        g_logLines.erase(g_logLines.begin(),
                         g_logLines.begin() + (ptrdiff_t)(g_logLines.size() - kMaxLogLines));
    }
}

} // namespace

void zu4_desktop_journal_load(const std::string &saveDirectory) {
    g_saveDirectory = saveDirectory;
    g_journal.clear();
    g_notebook.clear();
    g_activeTopics.clear();
    g_activeSpeaker.clear();
    g_convActive = false;
    g_convPromptMode = ZU4_CONV_PROMPT_NONE;
    g_convPromptHint.clear();
    g_convAppearance.clear();
    g_convHasStandardLook = false;
    g_convNpcText.clear();
    g_convAskedKeys.clear();
    g_convTurns.clear();
    g_logLines.clear();
    g_logPartial.clear();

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
    zu4_codex_load_deeds(saveDirectory);
    zu4_grimoire_load(saveDirectory);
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
    g_convActive = false;
    g_convPromptMode = ZU4_CONV_PROMPT_NONE;
    g_convPromptHint.clear();
    g_convAppearance.clear();
    g_convHasStandardLook = false;
    g_convNpcText.clear();
    g_convAskedKeys.clear();
    g_convTurns.clear();
    g_logLines.clear();
    g_logPartial.clear();
    g_writable = true;
    rebuildFilteredPassages();
    zu4_codex_reset_deeds(saveDirectory);
    zu4_grimoire_reset(saveDirectory);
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
                                  const std::string &topic,
                                  const std::string &speakerOverride) {
    if (text.empty() || !c || !c->location || !c->location->map) return;
    const std::string place = c->location->map->getName();
    std::string speaker = speakerLabelFor(talker, speakerOverride);
    const std::string source =
        speaker.empty() ? ("Conversation in " + place) : (speaker + " in " + place);
    zu4_desktop_journal_observe(text, source, speaker, place,
                                speaker.empty() ? "conversation" : "person", topic);
}

void zu4_desktop_journal_vendor_dialogue(const std::string &text) {
    if (text.empty() || !c || !c->location || !c->location->map) return;
    const std::string place = c->location->map->getName();
    const std::string source = "Conversation in " + place;
    zu4_desktop_journal_observe(text, source, "", place, "conversation", "");
    if (zu4_grimoire_observe_vendor_text(text, place, activeSaveDirectory())) {
#ifdef ZU4_MACOS
        zu4_macos_ui_notify_changed();
#endif
    }
}

void zu4_desktop_log_message(const char *text) {
    if (!text || !text[0]) return;
    // Conversations are rendered cleanly in the dedicated Active Conversation
    // view and recorded in the Journal — suppress raw 16-column DOS chatter here.
    if (g_convActive) return;

    // Reflow multi-line DOS-wrapped prose messages while preserving paragraph breaks.
    std::string input(text);
    bool hasInternalNewline = false;
    {
        size_t firstNl = input.find('\n');
        if (firstNl != std::string::npos && firstNl + 1 < input.size()) {
            // Check if there's printable text after the newline (not just trailing \n)
            for (size_t k = firstNl + 1; k < input.size(); ++k) {
                if ((unsigned char)input[k] > 32 && (unsigned char)input[k] < 127) {
                    hasInternalNewline = true;
                    break;
                }
            }
        }
    }
    if (hasInternalNewline && input.find('\b') == std::string::npos) {
        std::string cleaned = sanitizeDisplayText(input);
        std::string flowed = reflowProse(cleaned);
        if (!flowed.empty()) {
            if (!g_logPartial.empty()) {
                pushLogLine(g_logPartial);
                g_logPartial.clear();
            }
            // Split on paragraph breaks (\n\n) into clean log entries.
            size_t pos = 0;
            while (pos < flowed.size()) {
                size_t sep = flowed.find("\n\n", pos);
                if (sep == std::string::npos) {
                    pushLogLine(flowed.substr(pos));
                    break;
                }
                pushLogLine(flowed.substr(pos, sep - pos));
                pos = sep + 2;
            }
            g_partialLogId = g_nextLogId;
            notifyHostChanged();
        }
        return;
    }

    bool changed = false;
    for (const unsigned char *p = (const unsigned char *)text; *p; ++p) {
        unsigned char ch = *p;
        if (ch == '\r') continue;
        if (ch == '\b') {
            if (!g_logPartial.empty()) {
                g_logPartial.pop_back();
                changed = true;
            }
        } else if (ch == '\n') {
            if (!g_logPartial.empty()) {
                pushLogLine(g_logPartial);
                g_logPartial.clear();
                g_partialLogId = g_nextLogId;
                changed = true;
            }
        } else if (ch == '\t') {
            g_logPartial += ' ';
            changed = true;
        } else if (ch >= 32 && ch < 127) {
            if (g_logPartial.empty()) {
                g_partialLogId = g_nextLogId;
            }
            g_logPartial += (char)ch;
            changed = true;
        }
    }
    if (changed) {
        notifyHostChanged();
    }
}

void zu4_desktop_conv_begin(Person *talker, const std::string &overrideSpeaker) {
    // Flush any pending "Talk: East" partial line cleanly before entering conversation.
    if (!g_logPartial.empty()) {
        pushLogLine(g_logPartial);
        g_logPartial.clear();
        g_partialLogId = g_nextLogId;
    }
    g_convActive = true;
    g_convPromptMode = ZU4_CONV_PROMPT_NONE;
    g_convAmountMaxDigits = 4;
    g_convPromptHint.clear();
    g_convAppearance.clear();
    g_convHasStandardLook = false;
    g_convNpcText.clear();
    g_convAskedKeys.clear();
    g_convTurns.clear();
    g_activeTopics.clear();
    g_activeSpeaker = speakerLabelFor(talker, overrideSpeaker);

    if (talker && talker->getDialogue()) {
        Dialogue::Keyword *lookKw = (*talker->getDialogue())["look"];
        if (lookKw && lookKw->getResponse() &&
            !dynamic_cast<DynamicResponse *>(lookKw->getResponse())) {
            std::string raw = reflowProse(sanitizeDisplayText(
                static_cast<std::string>(*lookKw->getResponse())));
            const std::string prefix = "You see ";
            if (raw.compare(0, prefix.size(), prefix) == 0) {
                std::string desc = raw.substr(prefix.size());
                if (!desc.empty()) {
                    desc[0] = (char)std::toupper((unsigned char)desc[0]);
                    g_convAppearance = desc;
                    g_convHasStandardLook = true;
                }
            }
        }
    }
    notifyHostChanged();
}

void zu4_desktop_conv_append_turn(bool isPlayer,
                                  const std::string &text,
                                  const std::string &speakerOverride,
                                  bool preserveLineBreaks) {
    std::string cleaned = sanitizeDisplayText(text);
    if (!isPlayer && !preserveLineBreaks) {
        cleaned = reflowProse(cleaned);
    }
    if (cleaned.empty()) return;

    // Avoid duplicating identical consecutive vendor frames
    if (!isPlayer && !g_convTurns.empty() && !g_convTurns.back().isPlayer &&
        g_convTurns.back().text == cleaned) {
        return;
    }

    std::string speaker;
    if (isPlayer) {
        speaker = "You";
    } else if (!speakerOverride.empty()) {
        speaker = speakerOverride;
    } else if (!g_activeSpeaker.empty()) {
        speaker = g_activeSpeaker;
    } else {
        speaker = "Townsperson";
    }

    g_convTurns.push_back({g_nextTurnId++, isPlayer, speaker, cleaned});
    if (!isPlayer) {
        if (!g_convNpcText.empty()) g_convNpcText += ' ';
        g_convNpcText += cleaned;
    }
    notifyHostChanged();
}

void zu4_desktop_conv_mark_asked(const std::string &keyword) {
    std::string lower = toLowerCopy(keyword);
    std::string key = (lower == "health") ? std::string("health") : canonicalU4Key(keyword);
    if (!key.empty()) {
        g_convAskedKeys.insert(key);
    }
}

void zu4_desktop_conv_set_prompt_hint(const std::string &hint) {
    std::string cleaned = sanitizeDisplayText(hint);
    if (g_convPromptHint != cleaned) {
        g_convPromptHint = cleaned;
        notifyHostChanged();
    }
}

void zu4_desktop_conv_set_yesno(Person *talker) {
    if (!g_convActive) {
        zu4_desktop_conv_begin(talker);
    } else if (g_activeSpeaker.empty()) {
        g_activeSpeaker = speakerLabelFor(talker);
    }
    g_convPromptMode = ZU4_CONV_PROMPT_YESNO;
    g_activeTopics.clear();
    g_activeTopics.push_back({"y", "Yes", true, false, false});
    g_activeTopics.push_back({"n", "No", false, true, false});
    notifyHostChanged();
}

void zu4_desktop_conv_set_amount(Person *talker, int maxDigits) {
    if (!g_convActive) {
        zu4_desktop_conv_begin(talker);
    } else if (g_activeSpeaker.empty()) {
        g_activeSpeaker = speakerLabelFor(talker);
    }
    g_convPromptMode = ZU4_CONV_PROMPT_AMOUNT;
    g_convAmountMaxDigits = maxDigits > 0 ? maxDigits : 4;
    g_activeTopics.clear();
    notifyHostChanged();
}

void zu4_desktop_conv_set_choices(const std::vector<std::pair<std::string, std::string>> &choices,
                                  bool lastIsDismiss) {
    g_convActive = true;
    g_convPromptMode = ZU4_CONV_PROMPT_CHOICES;
    g_activeTopics.clear();
    for (size_t i = 0; i < choices.size(); ++i) {
        bool isDismiss = lastIsDismiss && (i + 1 == choices.size());
        bool isCtx = !isDismiss && (i == 0 || choices.size() <= 3);
        g_activeTopics.push_back({choices[i].first, choices[i].second, isCtx, isDismiss, false});
    }
    notifyHostChanged();
}

void zu4_desktop_conv_set_vendor_topics(const std::vector<std::string> &validTopics) {
    g_convActive = true;
    g_convPromptMode = ZU4_CONV_PROMPT_TOPICS;
    g_activeTopics.clear();

    std::vector<std::string> spokenWords = extractSpokenWords(g_convNpcText);
    std::set<std::string> seenLower;

    for (const std::string &topic : validTopics) {
        std::string lower = toLowerCopy(topic);
        if (lower.empty() || seenLower.count(lower)) continue;
        bool known = g_journal.knowsPhrase(topic);
        if (!known) {
            for (const std::string &w : spokenWords) {
                if (keywordMatchesSpokenWord(lower, w)) {
                    known = true;
                    break;
                }
            }
        }
        if (known) {
            seenLower.insert(lower);
            bool asked = g_convAskedKeys.count(canonicalU4Key(lower)) > 0;
            g_activeTopics.push_back({lower, capitalizeWord(topic), true, false, asked});
        }
    }
    g_activeTopics.push_back({"", "Never mind", false, true, false});
    notifyHostChanged();
}

void zu4_desktop_conv_clear_prompt(void) {
    g_convPromptMode = ZU4_CONV_PROMPT_NONE;
    g_convPromptHint.clear();
    g_activeTopics.clear();
    notifyHostChanged();
}

void zu4_desktop_conv_end(void) {
    if (!g_convActive && g_activeTopics.empty() && g_activeSpeaker.empty()) return;

    if (!g_convTurns.empty()) {
        std::string who = g_activeSpeaker.empty() ? "a townsperson" : g_activeSpeaker;
        std::string place;
        if (c && c->location && c->location->map) {
            place = c->location->map->getName();
        }
        std::string summary = "Spoke with " + who;
        if (!place.empty()) summary += " in " + place;
        pushLogLine(summary, 1);
    }

    g_logPartial.clear();
    g_convActive = false;
    g_convPromptMode = ZU4_CONV_PROMPT_NONE;
    g_convPromptHint.clear();
    g_convAppearance.clear();
    g_convHasStandardLook = false;
    g_convNpcText.clear();
    g_convAskedKeys.clear();
    g_convTurns.clear();
    g_activeTopics.clear();
    g_activeSpeaker.clear();
    notifyHostChanged();
#ifdef ZU4_MACOS
    zu4_macos_ui_notify_changed();
#endif
}

void zu4_desktop_journal_set_conversation(Person *talker,
                                          const std::vector<std::string> &validKeywords,
                                          bool isHawkwind,
                                          bool isBeggar,
                                          bool canJoin) {
    if (!g_convActive) {
        zu4_desktop_conv_begin(talker);
    }
    g_convPromptMode = ZU4_CONV_PROMPT_TOPICS;
    g_activeTopics.clear();
    std::string speaker = speakerLabelFor(talker);
    if (!speaker.empty()) g_activeSpeaker = speaker;

    if (isHawkwind) {
        for (int i = 0; i < 8; ++i) {
            std::string virtue = getVirtueName(static_cast<Virtue>(i));
            std::string lower = toLowerCopy(virtue);
            bool asked = g_convAskedKeys.count(canonicalU4Key(lower)) > 0;
            g_activeTopics.push_back({lower, virtue, true, false, asked});
        }
        g_activeTopics.push_back({"bye", "Goodbye", false, true, false});
        notifyHostChanged();
        return;
    }

    std::set<std::string> seenCanonicalKeys;
    std::vector<ActiveTopic> contextual;
    std::vector<ActiveTopic> standard;
    std::vector<ActiveTopic> actions;
    bool hasBye = false;

    // 1. Scan words the NPC actually spoke in this conversation against validKeywords.
    // Deduplicate by the canonical 4-char U4 keyword key so variants like "Welcomer"
    // and "Welcome" (both matching "welc") only produce one crisp button.
    const std::vector<std::string> spokenWords = extractSpokenWords(g_convNpcText);
    for (const std::string &w : spokenWords) {
        if (isBaseStandardKeyword(w)) continue;
        for (const std::string &rawKw : validKeywords) {
            std::string kwLower = toLowerCopy(rawKw);
            if (isBaseStandardKeyword(kwLower)) continue;
            // Don't promote "health" or "healed" as contextual; only distinct "healer" / "healing"
            if (kwLower == "health") continue;
            if (kwLower == "heal" && w != "healer" && w != "healing" && w != "healers") continue;
            if (keywordMatchesSpokenWord(kwLower, w)) {
                std::string canon = canonicalU4Key(kwLower);
                if (seenCanonicalKeys.insert(canon).second) {
                    bool asked = g_convAskedKeys.count(canon) > 0;
                    contextual.push_back({w, capitalizeWord(w), true, false, asked});
                }
                break;
            }
        }
    }

    // 1b. Direct Referrals: if another NPC explicitly told the player to ask THIS
    // specific person about a topic (e.g. Winthrop -> Kline about "rune"), surface it.
    for (const std::string &refTopic : zu4_codex_referred_topics_for_speaker(g_activeSpeaker)) {
        std::string canon = canonicalU4Key(refTopic);
        if (!canon.empty() && seenCanonicalKeys.insert(canon).second) {
            bool asked = g_convAskedKeys.count(canon) > 0;
            contextual.push_back({refTopic, capitalizeWord(refTopic), true, false, asked});
        }
    }

    // 2. Include standard defaults from TopicJournal (and optionally cross-NPC
    // discovered topics ONLY when the user enabled Global Topic Hints).
    const std::vector<TopicJournal::Choice> journalChoices = g_journal.choices(validKeywords);
    for (const auto &ch : journalChoices) {
        std::string kwLower = toLowerCopy(ch.keyword);
        if (ch.role == TopicJournal::CHOICE_DISMISS || kwLower == "bye") {
            hasBye = true;
            continue;
        }
        // Standard "look" (Appearance) is already displayed right under the NPC's name.
        if (kwLower == "look" && g_convHasStandardLook) {
            continue;
        }
        // Dummy "give" and "join" exist on every NPC so the engine can refuse them;
        // only expose them via the explicit isBeggar / canJoin checks below.
        if (kwLower == "give" || kwLower == "join" || kwLower == "ojna") {
            continue;
        }
        bool isStandard = (kwLower == "name" || kwLower == "job" ||
                           kwLower == "heal" || kwLower == "health" || kwLower == "look");
        std::string canon = (kwLower == "health" || kwLower == "heal")
                                ? std::string("health")
                                : canonicalU4Key(kwLower);
        bool asked = g_convAskedKeys.count(canon) > 0;
        if (!isStandard) {
            if (g_globalTopicHints && seenCanonicalKeys.insert(canon).second) {
                contextual.push_back({kwLower, ch.title, true, false, asked});
            }
        } else {
            // Standard defaults (Name, Job, Health)
            std::string submitKw = (kwLower == "heal") ? "health" : kwLower;
            std::string title = (submitKw == "health") ? "Health" : ch.title;
            if (seenCanonicalKeys.insert(canon).second) {
                standard.push_back({submitKw, title, false, false, asked});
            }
        }
    }

    // 3. Explicit contextual actions (Beggar "Give", Companion "Join").
    if (isBeggar && seenCanonicalKeys.insert("give").second) {
        actions.push_back({"give", "Give gold", true, false, g_convAskedKeys.count("give") > 0});
    }
    if (canJoin && seenCanonicalKeys.insert("join").second) {
        actions.push_back({"join", "Join party", true, false, g_convAskedKeys.count("join") > 0});
    }

    // Assemble: Contextual/discovered first, then action buttons, then standard, then Goodbye.
    for (auto &t : contextual) g_activeTopics.push_back(std::move(t));
    for (auto &t : actions) g_activeTopics.push_back(std::move(t));
    for (auto &t : standard) g_activeTopics.push_back(std::move(t));
    if (hasBye || !g_activeTopics.empty()) {
        g_activeTopics.push_back({"bye", "Goodbye", false, true, false});
    }

    notifyHostChanged();
}

void zu4_desktop_journal_clear_conversation(void) {
    zu4_desktop_conv_clear_prompt();
}

void zu4_desktop_journal_notify_location(void) {
    char buf[256];
    if (zu4_desktop_world_location(buf, sizeof(buf))) {
        if (g_lastLocationSummary != buf) {
            g_lastLocationSummary = buf;
            zu4_codex_rebuild(g_journal);
            notifyHostChanged();
        }
    }
}

void zu4_desktop_observe_karma(int karmaAction) {
    std::string logText;
    bool isPositive = true;
    if (zu4_codex_record_karma_action(karmaAction, activeSaveDirectory(), logText, isPositive)) {
        if (g_conscienceNotesEnabled && !logText.empty()) {
            pushLogLine(logText, isPositive ? 2 : 3);
        }
        notifyHostChanged();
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
    out->isQuestClue = g_filteredPassages[listIndex].isQuestClue ? 1 : 0;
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
    out->isContextual = g_activeTopics[index].isContextual ? 1 : 0;
    out->isDismiss = g_activeTopics[index].isDismiss ? 1 : 0;
    out->alreadyAsked = g_activeTopics[index].alreadyAsked ? 1 : 0;
    return 1;
}

const char *zu4_desktop_journal_active_speaker(void) {
    return g_activeSpeaker.c_str();
}

const char *zu4_desktop_conv_appearance(void) {
    return g_convAppearance.c_str();
}

int zu4_desktop_log_count(void) {
    int count = (int)g_logLines.size();
    if (!g_logPartial.empty()) count += 1;
    return count;
}

int zu4_desktop_log_at(int index, Zu4DesktopLogEntry *out) {
    if (!out || index < 0) return 0;
    if (index < (int)g_logLines.size()) {
        out->id = g_logLines[index].id;
        out->kind = g_logLines[index].kind;
        out->text = g_logLines[index].text.c_str();
        return 1;
    }
    if (index == (int)g_logLines.size() && !g_logPartial.empty()) {
        out->id = g_partialLogId;
        out->kind = 0;
        out->text = g_logPartial.c_str();
        return 1;
    }
    return 0;
}

int zu4_desktop_conv_active(void) {
    return g_convActive ? 1 : 0;
}

int zu4_desktop_conv_prompt_mode(void) {
    return g_convPromptMode;
}

int zu4_desktop_conv_amount_max_digits(void) {
    return g_convAmountMaxDigits;
}

const char *zu4_desktop_conv_prompt_hint(void) {
    return g_convPromptHint.c_str();
}

int zu4_desktop_conv_turn_count(void) {
    return (int)g_convTurns.size();
}

int zu4_desktop_conv_turn_at(int index, Zu4DesktopConvTurn *out) {
    if (!out || index < 0 || index >= (int)g_convTurns.size()) return 0;
    out->id = g_convTurns[index].id;
    out->isPlayer = g_convTurns[index].isPlayer ? 1 : 0;
    out->speaker = g_convTurns[index].speaker.c_str();
    out->text = g_convTurns[index].text.c_str();
    return 1;
}

int zu4_desktop_world_location(char *buffer, int capacity) {
    if (!buffer || capacity <= 0) return 0;
    if (!c || !c->location || !c->location->map) {
        buffer[0] = '\0';
        return 0;
    }
    std::string mapNameStr = c->location->map->getName();
    const char *mapName = mapNameStr.c_str();
    if (c->location->context & CTX_DUNGEON) {
        snprintf(buffer, (size_t)capacity, "%s · Level %d (%d, %d)",
                 mapName, c->location->coords.z + 1,
                 c->location->coords.x, c->location->coords.y);
    } else if (c->location->context & CTX_COMBAT) {
        snprintf(buffer, (size_t)capacity, "%s · Combat", mapName);
    } else if (c->location->map->isWorldMap() && (!c->saveGame || c->saveGame->sextants <= 0)) {
        snprintf(buffer, (size_t)capacity, "%s", mapName);
    } else {
        snprintf(buffer, (size_t)capacity, "%s (%d, %d)",
                 mapName, c->location->coords.x, c->location->coords.y);
    }
    return 1;
}

int zu4_desktop_global_topic_hints_enabled(void) {
    return g_globalTopicHints ? 1 : 0;
}

void zu4_desktop_set_global_topic_hints(int enabled) {
    g_globalTopicHints = (enabled != 0);
    notifyHostChanged();
}

int zu4_desktop_conscience_notes_enabled(void) {
    return g_conscienceNotesEnabled ? 1 : 0;
}

void zu4_desktop_set_conscience_notes(int enabled) {
    g_conscienceNotesEnabled = (enabled != 0);
}

const char *zu4_desktop_input_buffer(void) {
    if (!eventHandler || EventHandler::getControllerDone()) return "";
    auto *rsc = dynamic_cast<ReadStringController *>(eventHandler->getController());
    if (!rsc) return "";
    return rsc->getBuffer().c_str();
}

void zu4_desktop_set_input_buffer(const char *text) {
    if (!eventHandler || EventHandler::getControllerDone()) return;
    auto *rsc = dynamic_cast<ReadStringController *>(eventHandler->getController());
    if (!rsc) return;
    rsc->setBuffer(text ? text : "");
}

void zu4_desktop_submit_topic(const char *keyword) {
    if (!keyword) return;
    if (EventHandler::getControllerDone()) return;
    if (eventHandler) {
        if (auto *rsc = dynamic_cast<ReadStringController *>(eventHandler->getController())) {
            SDL_FlushEvent(SDL_KEYDOWN);
            SDL_FlushEvent(SDL_KEYUP);
            rsc->submitBuffer(keyword);
            return;
        }
    }
    for (const unsigned char *p = (const unsigned char *)keyword; *p; ++p) {
        int ch = std::tolower(*p);
        if (ch >= 32 && ch < 127) {
            pushKey((SDL_Keycode)ch);
        }
    }
    pushKey(SDLK_RETURN);
}

void zu4_desktop_submit_choice(const char *keyStr) {
    if (!keyStr || !keyStr[0]) {
        pushKey(SDLK_RETURN);
        return;
    }
    unsigned char ch = (unsigned char)keyStr[0];
    if (ch == '\033') {
        pushKey(SDLK_ESCAPE);
    } else if (ch == '\r' || ch == '\n') {
        pushKey(SDLK_RETURN);
    } else if (ch == ' ') {
        pushKey(SDLK_SPACE);
    } else {
        pushKey((SDL_Keycode)std::tolower(ch));
    }
}

} // extern "C"
