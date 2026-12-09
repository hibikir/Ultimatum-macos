import AppKit
import Combine
import Foundation
import SwiftUI

struct JournalPassageItem: Identifiable, Equatable {
    let id: Int
    let text: String
    let source: String
    let speaker: String
    let place: String
    let kind: String
    let topic: String
    let favorite: Bool
    let isQuestClue: Bool
    let noteId: UInt64
}

struct PersonPassageGroup: Identifiable {
    var id: String { "\(place)::\(speaker)" }
    let speaker: String
    let place: String
    let passages: [JournalPassageItem]
}

struct JournalNoteItem: Identifiable, Equatable {
    let id: UInt64
    let passageIndex: Int
    let text: String
}

struct ActiveTopicItem: Identifiable, Equatable {
    var id: String { "\(keyword)::\(title)" }
    let keyword: String
    let title: String
    let isContextual: Bool
    let isDismiss: Bool
    let alreadyAsked: Bool
}

struct KnownWordItem: Identifiable, Equatable {
    var id: String { "\(word)::\(source)" }
    let word: String
    let source: String
}

struct LiveLogItem: Identifiable, Equatable {
    let id: UInt64
    let kind: Int
    let text: String
}

struct ConvTurnItem: Identifiable, Equatable {
    let id: UInt64
    let isPlayer: Bool
    let speaker: String
    let text: String
}

enum JournalTab: String, CaseIterable, Identifiable {
    case live = "Live"
    case overview = "Overview"
    case party = "Party"

    var id: String { rawValue }
}

enum PassageFilter: String, CaseIterable, Identifiable {
    case clues = "Clues"
    case all = "All"
    case starred = "Starred"
    case noted = "Noted"

    var id: String { rawValue }
}

private func liveMoonSymbol(_ phase: Int) -> String {
    let symbols = ["🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘"]
    let idx = ((phase % 8) + 8) % 8
    return symbols[idx]
}

@MainActor
final class UltimatumJournalModel: ObservableObject {
    static let shared = UltimatumJournalModel()

    @Published var writable: Bool = true
    @Published var classicLayout: Bool = false
    @Published var locationSummary: String = ""
    @Published var passages: [JournalPassageItem] = []
    @Published var notes: [JournalNoteItem] = []
    @Published var knownWords: [KnownWordItem] = []

    @Published var visitedCastleBritannia: Bool = false
    @Published var codexVirtues: [CodexVirtueItem] = []
    @Published var codexQuestItems: [CodexQuestItem] = []
    @Published var codexLeads: [CodexLeadItem] = []
    @Published var askableTopics: [CodexAskTopicItem] = []

    @Published var logLines: [LiveLogItem] = []
    @Published var convActive: Bool = false
    @Published var convPromptMode: Int = Int(ZU4_CONV_PROMPT_NONE.rawValue)
    @Published var convAmountMaxDigits: Int = 4
    @Published var convPromptHint: String = ""
    @Published var convTurns: [ConvTurnItem] = []
    @Published var activeSpeaker: String = ""
    @Published var convAppearance: String = ""
    @Published var activeTopics: [ActiveTopicItem] = []
    @Published var activeInputText: String = ""

    @Published var selectedTab: JournalTab = .live
    @Published var searchText: String = ""
    @Published var passageFilter: PassageFilter = .clues
    @Published var groupByPerson: Bool = true
    @Published var selectedPlace: String = ""

    @Published var editingNote: NoteEditorState? = nil
    @Published var focusSearchTrigger: Int = 0

    private var wasConvActive: Bool = false

    struct NoteEditorState: Identifiable, Equatable {
        let id = UUID()
        let passageIndex: Int // -1 for standalone note
        let existingNoteId: UInt64 // 0 for new note
        let passagePreview: String?
        var draftText: String
    }

    private init() {
        refresh()
    }

    func refresh() {
        writable = zu4_desktop_journal_is_writable() != 0
        classicLayout = zu4_macos_is_classic_layout() != 0

        var locBuf = [CChar](repeating: 0, count: 256)
        if zu4_desktop_world_location(&locBuf, Int32(locBuf.count)) != 0 {
            locationSummary = String(cString: locBuf)
        } else {
            locationSummary = ""
        }

        let pCount = Int(zu4_desktop_journal_passage_count())
        var loadedPassages: [JournalPassageItem] = []
        loadedPassages.reserveCapacity(pCount)
        for i in 0..<pCount {
            var raw = Zu4DesktopPassage()
            if zu4_desktop_journal_passage_at(Int32(i), &raw) != 0 {
                loadedPassages.append(JournalPassageItem(
                    id: Int(raw.index),
                    text: raw.text.map { String(cString: $0) } ?? "",
                    source: raw.source.map { String(cString: $0) } ?? "",
                    speaker: raw.speaker.map { String(cString: $0) } ?? "",
                    place: raw.place.map { String(cString: $0) } ?? "",
                    kind: raw.kind.map { String(cString: $0) } ?? "",
                    topic: raw.topic.map { String(cString: $0) } ?? "",
                    favorite: raw.favorite != 0,
                    isQuestClue: raw.isQuestClue != 0,
                    noteId: raw.noteId
                ))
            }
        }
        passages = loadedPassages

        let nCount = Int(zu4_desktop_journal_note_count())
        var loadedNotes: [JournalNoteItem] = []
        loadedNotes.reserveCapacity(nCount)
        for i in 0..<nCount {
            var raw = Zu4DesktopNote()
            if zu4_desktop_journal_note_at(Int32(i), &raw) != 0 {
                loadedNotes.append(JournalNoteItem(
                    id: raw.id,
                    passageIndex: Int(raw.passageIndex),
                    text: raw.text.map { String(cString: $0) } ?? ""
                ))
            }
        }
        notes = loadedNotes

        let wCount = Int(zu4_desktop_journal_known_word_count())
        var loadedWords: [KnownWordItem] = []
        loadedWords.reserveCapacity(wCount)
        for i in 0..<wCount {
            var raw = Zu4DesktopKnownWord()
            if zu4_desktop_journal_known_word_at(Int32(i), &raw) != 0 {
                loadedWords.append(KnownWordItem(
                    word: raw.word.map { String(cString: $0) } ?? "",
                    source: raw.source.map { String(cString: $0) } ?? ""
                ))
            }
        }
        knownWords = loadedWords

        let lCount = Int(zu4_desktop_log_count())
        var loadedLogs: [LiveLogItem] = []
        loadedLogs.reserveCapacity(lCount)
        for i in 0..<lCount {
            var raw = Zu4DesktopLogEntry()
            if zu4_desktop_log_at(Int32(i), &raw) != 0 {
                loadedLogs.append(LiveLogItem(
                    id: raw.id,
                    kind: Int(raw.kind),
                    text: raw.text.map { String(cString: $0) } ?? ""
                ))
            }
        }
        logLines = loadedLogs

        let isConv = zu4_desktop_conv_active() != 0
        convActive = isConv
        convPromptMode = Int(zu4_desktop_conv_prompt_mode())
        convAmountMaxDigits = Int(zu4_desktop_conv_amount_max_digits())
        if let hintPtr = zu4_desktop_conv_prompt_hint() {
            convPromptHint = String(cString: hintPtr)
        } else {
            convPromptHint = ""
        }

        let turnCount = Int(zu4_desktop_conv_turn_count())
        var loadedTurns: [ConvTurnItem] = []
        loadedTurns.reserveCapacity(turnCount)
        for i in 0..<turnCount {
            var raw = Zu4DesktopConvTurn()
            if zu4_desktop_conv_turn_at(Int32(i), &raw) != 0 {
                loadedTurns.append(ConvTurnItem(
                    id: raw.id,
                    isPlayer: raw.isPlayer != 0,
                    speaker: raw.speaker.map { String(cString: $0) } ?? "",
                    text: raw.text.map { String(cString: $0) } ?? ""
                ))
            }
        }
        convTurns = loadedTurns

        if let speakerPtr = zu4_desktop_journal_active_speaker() {
            activeSpeaker = String(cString: speakerPtr)
        } else {
            activeSpeaker = ""
        }

        if let appPtr = zu4_desktop_conv_appearance() {
            convAppearance = String(cString: appPtr)
        } else {
            convAppearance = ""
        }

        let tCount = Int(zu4_desktop_journal_active_topic_count())
        var loadedTopics: [ActiveTopicItem] = []
        loadedTopics.reserveCapacity(tCount)
        for i in 0..<tCount {
            var raw = Zu4DesktopTopic()
            if zu4_desktop_journal_active_topic_at(Int32(i), &raw) != 0 {
                loadedTopics.append(ActiveTopicItem(
                    keyword: raw.keyword.map { String(cString: $0) } ?? "",
                    title: raw.title.map { String(cString: $0) } ?? "",
                    isContextual: raw.isContextual != 0,
                    isDismiss: raw.isDismiss != 0,
                    alreadyAsked: raw.alreadyAsked != 0
                ))
            }
        }
        activeTopics = loadedTopics

        let engineInput = zu4_desktop_input_buffer().map { String(cString: $0) } ?? ""
        if activeInputText != engineInput {
            activeInputText = engineInput
        }

        // Load Quest Codex data
        visitedCastleBritannia = zu4_codex_visited_castle_britannia() != 0

        var loadedVirtues: [CodexVirtueItem] = []
        loadedVirtues.reserveCapacity(8)
        for v in 0..<8 {
            var raw = Zu4CodexVirtue()
            if zu4_codex_virtue_info(Int32(v), &raw) != 0 {
                let cCount = Int(zu4_codex_virtue_clue_count(Int32(v)))
                var clues: [CodexClueItem] = []
                clues.reserveCapacity(cCount)
                for ci in 0..<cCount {
                    var cRaw = Zu4CodexClue()
                    if zu4_codex_virtue_clue_at(Int32(v), Int32(ci), &cRaw) != 0 {
                        clues.append(CodexClueItem(
                            category: cRaw.category.map { String(cString: $0) } ?? "",
                            speaker: cRaw.speaker.map { String(cString: $0) } ?? "",
                            place: cRaw.place.map { String(cString: $0) } ?? "",
                            text: cRaw.text.map { String(cString: $0) } ?? ""
                        ))
                    }
                }
                let dCount = Int(zu4_codex_virtue_deed_count(Int32(v)))
                var deeds: [CodexDeedItem] = []
                deeds.reserveCapacity(dCount)
                for di in 0..<dCount {
                    var dRaw = Zu4CodexDeed()
                    if zu4_codex_virtue_deed_at(Int32(v), Int32(di), &dRaw) != 0 {
                        deeds.append(CodexDeedItem(
                            isPositive: dRaw.isPositive != 0,
                            text: dRaw.text.map { String(cString: $0) } ?? ""
                        ))
                    }
                }
                loadedVirtues.append(CodexVirtueItem(
                    id: Int(raw.index),
                    name: raw.name.map { String(cString: $0) } ?? "",
                    town: raw.town.map { String(cString: $0) } ?? "",
                    companion: raw.companion.map { String(cString: $0) } ?? "",
                    stoneName: raw.stoneName.map { String(cString: $0) } ?? "",
                    mantra: raw.mantra.map { String(cString: $0) } ?? "",
                    mantraSource: raw.mantraSource.map { String(cString: $0) } ?? "",
                    hawkwindNote: raw.hawkwindNote.map { String(cString: $0) } ?? "",
                    readyForShrine: raw.readyForShrine != 0,
                    hasRune: raw.hasRune != 0,
                    hasStone: raw.hasStone != 0,
                    isAvatar: raw.isAvatar != 0,
                    hasCompanion: raw.hasCompanion != 0,
                    clues: clues,
                    deeds: deeds
                ))
            }
        }
        codexVirtues = loadedVirtues

        let qCount = Int(zu4_codex_quest_item_count())
        var loadedQuests: [CodexQuestItem] = []
        loadedQuests.reserveCapacity(qCount)
        for qi in 0..<qCount {
            var raw = Zu4CodexQuestItem()
            if zu4_codex_quest_item_at(Int32(qi), &raw) != 0 {
                let cCount = Int(zu4_codex_quest_clue_count(Int32(qi)))
                var clues: [CodexClueItem] = []
                clues.reserveCapacity(cCount)
                for ci in 0..<cCount {
                    var cRaw = Zu4CodexClue()
                    if zu4_codex_quest_clue_at(Int32(qi), Int32(ci), &cRaw) != 0 {
                        clues.append(CodexClueItem(
                            category: cRaw.category.map { String(cString: $0) } ?? "",
                            speaker: cRaw.speaker.map { String(cString: $0) } ?? "",
                            place: cRaw.place.map { String(cString: $0) } ?? "",
                            text: cRaw.text.map { String(cString: $0) } ?? ""
                        ))
                    }
                }
                loadedQuests.append(CodexQuestItem(
                    id: Int(raw.index),
                    title: raw.title.map { String(cString: $0) } ?? "",
                    group: raw.group.map { String(cString: $0) } ?? "",
                    status: raw.status.map { String(cString: $0) } ?? "",
                    detail: raw.detail.map { String(cString: $0) } ?? "",
                    discovered: raw.discovered != 0,
                    completed: raw.completed != 0,
                    clues: clues
                ))
            }
        }
        codexQuestItems = loadedQuests

        let leadCount = Int(zu4_codex_lead_count())
        var loadedLeads: [CodexLeadItem] = []
        loadedLeads.reserveCapacity(leadCount)
        for li in 0..<leadCount {
            var raw = Zu4CodexLead()
            if zu4_codex_lead_at(Int32(li), &raw) != 0 {
                loadedLeads.append(CodexLeadItem(
                    targetName: raw.targetName.map { String(cString: $0) } ?? "",
                    topic: raw.topic.map { String(cString: $0) } ?? "",
                    fromSpeaker: raw.fromSpeaker.map { String(cString: $0) } ?? "",
                    fromPlace: raw.fromPlace.map { String(cString: $0) } ?? "",
                    text: raw.text.map { String(cString: $0) } ?? "",
                    completed: raw.completed != 0
                ))
            }
        }
        codexLeads = loadedLeads

        let askCount = Int(zu4_codex_askable_topic_count())
        var loadedAsk: [CodexAskTopicItem] = []
        loadedAsk.reserveCapacity(askCount)
        for ai in 0..<askCount {
            var raw = Zu4CodexAskTopic()
            if zu4_codex_askable_topic_at(Int32(ai), &raw) != 0 {
                loadedAsk.append(CodexAskTopicItem(
                    keyword: raw.keyword.map { String(cString: $0) } ?? "",
                    title: raw.title.map { String(cString: $0) } ?? "",
                    group: raw.group.map { String(cString: $0) } ?? ""
                ))
            }
        }
        askableTopics = loadedAsk

        if isConv && !wasConvActive && editingNote == nil {
            selectedTab = .live
        }
        wasConvActive = isConv
    }

    var availablePlaces: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for p in passages where !p.place.isEmpty {
            if seen.insert(p.place).inserted {
                result.append(p.place)
            }
        }
        return result.sorted()
    }

    func note(forPassage passageIndex: Int) -> JournalNoteItem? {
        notes.first { $0.passageIndex == passageIndex }
    }

    func passage(forIndex passageIndex: Int) -> JournalPassageItem? {
        passages.first { $0.id == passageIndex }
    }

    var filteredPassages: [JournalPassageItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return passages.reversed().filter { item in
            if passageFilter == .clues && !item.isQuestClue && !item.favorite && item.noteId == 0 { return false }
            if passageFilter == .starred && !item.favorite { return false }
            if passageFilter == .noted && item.noteId == 0 { return false }
            if !selectedPlace.isEmpty && item.place != selectedPlace { return false }
            if query.isEmpty { return true }
            if item.text.lowercased().contains(query) ||
               item.speaker.lowercased().contains(query) ||
               item.place.lowercased().contains(query) ||
               item.source.lowercased().contains(query) ||
               item.topic.lowercased().contains(query) {
                return true
            }
            if let attached = note(forPassage: item.id),
               attached.text.lowercased().contains(query) {
                return true
            }
            return false
        }
    }

    var groupedPassagesByPerson: [PersonPassageGroup] {
        var order: [String] = []
        var buckets: [String: (speaker: String, place: String, items: [JournalPassageItem])] = [:]
        for item in filteredPassages {
            let sp = item.speaker.isEmpty ? item.source : item.speaker
            let pl = item.place
            let key = "\(pl)::\(sp)"
            if buckets[key] == nil {
                order.append(key)
                buckets[key] = (sp, pl, [])
            }
            buckets[key]?.items.append(item)
        }
        return order.compactMap { key in
            guard let b = buckets[key] else { return nil }
            return PersonPassageGroup(speaker: b.speaker, place: b.place, passages: b.items.reversed())
        }
    }

    var filteredNotes: [JournalNoteItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return notes.reversed().filter { item in
            if query.isEmpty { return true }
            if item.text.lowercased().contains(query) { return true }
            if item.passageIndex >= 0, let p = passage(forIndex: item.passageIndex) {
                return p.text.lowercased().contains(query) ||
                       p.speaker.lowercased().contains(query) ||
                       p.place.lowercased().contains(query)
            }
            return false
        }
    }

    var filteredWords: [KnownWordItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return knownWords.reversed().filter { item in
            if query.isEmpty { return true }
            return item.word.lowercased().contains(query) ||
                   item.source.lowercased().contains(query)
        }
    }

    func toggleFavorite(passageIndex: Int) {
        _ = zu4_desktop_journal_toggle_favorite(Int32(passageIndex))
        refresh()
    }

    func beginNewStandaloneNote() {
        editingNote = NoteEditorState(
            passageIndex: -1,
            existingNoteId: 0,
            passagePreview: nil,
            draftText: ""
        )
    }

    func beginEditingNote(forPassage item: JournalPassageItem) {
        let existing = note(forPassage: item.id)
        editingNote = NoteEditorState(
            passageIndex: item.id,
            existingNoteId: existing?.id ?? 0,
            passagePreview: "\(item.source): \(item.text)",
            draftText: existing?.text ?? ""
        )
    }

    func beginEditingExistingNote(_ item: JournalNoteItem) {
        let preview: String?
        if item.passageIndex >= 0, let p = passage(forIndex: item.passageIndex) {
            preview = "\(p.source): \(p.text)"
        } else {
            preview = nil
        }
        editingNote = NoteEditorState(
            passageIndex: item.passageIndex,
            existingNoteId: item.id,
            passagePreview: preview,
            draftText: item.text
        )
    }

    func commitNoteEdit(returnFocusToGame: Bool = true) {
        guard let state = editingNote else { return }
        let trimmed = state.draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if state.existingNoteId != 0 {
                _ = zu4_desktop_journal_delete_note(state.existingNoteId)
            }
        } else {
            trimmed.withCString { cStr in
                _ = zu4_desktop_journal_save_note(Int32(state.passageIndex), state.existingNoteId, cStr)
            }
        }
        editingNote = nil
        refresh()
        if returnFocusToGame {
            zu4_macos_return_focus_to_game()
        }
    }

    func deleteNote(id: UInt64) {
        _ = zu4_desktop_journal_delete_note(id)
        if editingNote?.existingNoteId == id {
            editingNote = nil
        }
        refresh()
    }

    private var isSubmittingTopic = false

    func updateInputBuffer(_ text: String) {
        if isSubmittingTopic { return }
        activeInputText = text
        text.withCString { cStr in
            zu4_desktop_set_input_buffer(cStr)
        }
    }

    func submitTopic(_ keyword: String) {
        isSubmittingTopic = true
        defer { isSubmittingTopic = false }
        activeInputText = ""
        keyword.withCString { cStr in
            zu4_desktop_submit_topic(cStr)
        }
        zu4_macos_return_focus_to_game()
    }

    func submitChoice(_ keyStr: String) {
        zu4_macos_return_focus_to_game()
        keyStr.withCString { cStr in
            zu4_desktop_submit_choice(cStr)
        }
    }
}

private enum ConsoleStatusMode: String, CaseIterable, Identifiable {
    case roster = "ROSTER"
    case gear   = "GEAR"
    case bag    = "BAG"

    var id: String { rawValue }
}

private struct ConsoleTextLink: View {
    let text: String
    let color: Color
    var hoverColor: Color? = nil
    var font: Font = ScreenTheme.mono(12, weight: .medium)
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(font)
                .foregroundStyle(hovered ? (hoverColor ?? ScreenTheme.inkPrimary) : color)
                .underline(hovered, color: (hoverColor ?? color).opacity(0.65))
                .lineLimit(1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct UltimatumJournalSidebarView: View {
    @ObservedObject var model: UltimatumJournalModel
    @ObservedObject var uiModel: UltimatumUiStateModel = .shared
    @FocusState private var convInputFocused: Bool
    @State private var statusMode: ConsoleStatusMode = .roster

    private var liveInputBinding: Binding<String> {
        Binding(
            get: { model.activeInputText },
            set: { model.updateInputBuffer($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            monitorHeaderBar
            Rectangle().fill(ScreenTheme.ruleStrong).frame(height: 1)

            if uiModel.hasGame {
                partyConsoleBlock
                Rectangle().fill(ScreenTheme.ruleStrong).frame(height: 1)
            }

            if model.convActive {
                activeConversationConsole
            } else {
                liveLogConsole
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ScreenTheme.bg)
    }

    // MARK: - Top Monitor Header (Location + Detached Feelie Links)

    private var monitorHeaderBar: some View {
        HStack(spacing: 8) {
            Text((model.locationSummary.isEmpty ? "ULTIMA IV" : model.locationSummary).uppercased())
                .font(ScreenTheme.mono(10.5, weight: .semibold))
                .foregroundStyle(ScreenTheme.amber)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 6)

            HStack(spacing: 7) {
                ConsoleTextLink(
                    text: "Atlas",
                    color: ScreenTheme.inkMuted,
                    hoverColor: ScreenTheme.amber,
                    font: ScreenTheme.mono(10.5, weight: .medium)
                ) {
                    zu4_macos_toggle_atlas()
                }
                .help("Open Cloth Atlas & Moongates (⌘M)")

                Text("·").font(ScreenTheme.mono(10)).foregroundStyle(ScreenTheme.inkFaint)

                ConsoleTextLink(
                    text: "Tome",
                    color: ScreenTheme.inkMuted,
                    hoverColor: ScreenTheme.amber,
                    font: ScreenTheme.mono(10.5, weight: .medium)
                ) {
                    zu4_macos_toggle_tome()
                }
                .help("Open History of Britannia, Gazetteer & Chronicle (⌘K)")

                Text("·").font(ScreenTheme.mono(10)).foregroundStyle(ScreenTheme.inkFaint)

                ConsoleTextLink(
                    text: "Grimoire",
                    color: ScreenTheme.inkMuted,
                    hoverColor: ScreenTheme.amber,
                    font: ScreenTheme.mono(10.5, weight: .medium)
                ) {
                    zu4_macos_toggle_spellbook()
                }
                .help("Open Book of Mystic Wisdom & Herbarium (⌘B)")
            }

            Text("|").font(ScreenTheme.mono(10)).foregroundStyle(ScreenTheme.inkFaint)

            Button {
                zu4_macos_toggle_classic_layout()
            } label: {
                Image(systemName: model.classicLayout ? "rectangle.split.2x1.fill" : "square.dashed")
                    .font(.system(size: 11))
                    .foregroundStyle(ScreenTheme.inkMuted)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(model.classicLayout
                  ? "Classic 320×200 Layout — click or press ⌘L for Focused World"
                  : "Focused 176×176 World — click or press ⌘L for Classic Layout")

            Button {
                zu4_macos_toggle_sidebar()
            } label: {
                Image(systemName: "sidebar.right")
                    .font(.system(size: 11))
                    .foregroundStyle(ScreenTheme.inkMuted)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Toggle Side Console (⌘J)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(ScreenTheme.bg)
    }

    // MARK: - Playable Party & World Status Block (Tabular Monospace, Zero Cards)

    private var partyConsoleBlock: some View {
        VStack(alignment: .leading, spacing: 5) {
            // World telemetry + inline Ztats mode switcher
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Text("GP \(uiModel.gold)")
                        .foregroundStyle(ScreenTheme.amber)
                    Text("FD \(uiModel.food)")
                        .foregroundStyle(ScreenTheme.inkPrimary.opacity(0.85))
                    if uiModel.inShip {
                        Text("HULL \(uiModel.shipHull)")
                            .foregroundStyle(ScreenTheme.cyan)
                    }
                    if !uiModel.windDirName.isEmpty {
                        Text(uiModel.windDirName.uppercased())
                            .foregroundStyle(ScreenTheme.inkMuted)
                    }
                }
                .font(ScreenTheme.mono(10.5, weight: .medium))
                .lineLimit(1)

                Spacer(minLength: 4)

                HStack(spacing: 8) {
                    ForEach(ConsoleStatusMode.allCases) { m in
                        let active = (statusMode == m)
                        Button {
                            statusMode = m
                        } label: {
                            Text(m.rawValue)
                                .font(ScreenTheme.mono(10, weight: active ? .bold : .regular))
                                .foregroundStyle(active ? ScreenTheme.amber : ScreenTheme.inkMuted)
                                .underline(active, color: ScreenTheme.amber.opacity(0.75))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Secondary quiet moon telemetry line
            HStack(spacing: 6) {
                Button {
                    zu4_macos_toggle_atlas()
                } label: {
                    HStack(spacing: 4) {
                        Text("\(liveMoonSymbol(uiModel.trammelPhase))\(liveMoonSymbol(uiModel.feluccaPhase))")
                            .font(.system(size: 10.5))
                        Text("\(moongateTownName(uiModel.trammelPhase)) → \(moongateTownName(uiModel.feluccaPhase))")
                            .font(ScreenTheme.mono(10.5, weight: .regular))
                            .foregroundStyle(ScreenTheme.cyan.opacity(0.9))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .help("Active Moongate · Click to open Cloth Atlas (⌘M)")

                Spacer(minLength: 4)

                if statusMode != .roster {
                    ConsoleTextLink(
                        text: "× close",
                        color: ScreenTheme.inkMuted,
                        hoverColor: ScreenTheme.amber,
                        font: ScreenTheme.mono(10, weight: .regular)
                    ) {
                        statusMode = .roster
                    }
                }
            }

            Rectangle().fill(ScreenTheme.rule).frame(height: 0.5)

            switch statusMode {
            case .roster:
                rosterTableView
            case .gear:
                gearTableView
            case .bag:
                bagTableView
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(ScreenTheme.bg)
    }

    private var rosterTableView: some View {
        VStack(alignment: .leading, spacing: 2.5) {
            ForEach(uiModel.members) { m in
                Button {
                    statusMode = .gear
                } label: {
                    HStack(spacing: 0) {
                        Text(m.active ? "▸" : " ")
                            .font(ScreenTheme.mono(11, weight: .bold))
                            .foregroundStyle(ScreenTheme.cyan)
                            .frame(width: 11, alignment: .leading)

                        Text("\(m.id + 1)")
                            .font(ScreenTheme.mono(11, weight: .regular))
                            .foregroundStyle(ScreenTheme.inkMuted)
                            .frame(width: 14, alignment: .leading)

                        Text(m.name)
                            .font(ScreenTheme.mono(11.5, weight: m.active ? .bold : .medium))
                            .foregroundStyle(m.active ? ScreenTheme.inkPrimary : ScreenTheme.inkPrimary.opacity(0.9))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text(m.className)
                            .font(ScreenTheme.mono(10.5, weight: .regular))
                            .foregroundStyle(ScreenTheme.inkMuted)
                            .lineLimit(1)
                            .frame(width: 68, alignment: .leading)

                        Text("\(m.hp)/\(m.hpMax)")
                            .font(ScreenTheme.mono(11, weight: .semibold))
                            .foregroundStyle(hpColor(m))
                            .frame(width: 60, alignment: .trailing)

                        Text(m.mp > 0 ? "\(m.mp)MP" : "—")
                            .font(ScreenTheme.mono(10.5, weight: .regular))
                            .foregroundStyle(m.mp > 0 ? ScreenTheme.cyan : ScreenTheme.inkFaint)
                            .frame(width: 40, alignment: .trailing)

                        Text(String(m.statusChar))
                            .font(ScreenTheme.mono(11, weight: m.statusChar == "G" ? .regular : .bold))
                            .foregroundStyle(statusColor(m.statusChar))
                            .frame(width: 18, alignment: .trailing)
                    }
                    .padding(.vertical, 1)
                    .background(m.active ? ScreenTheme.cyan.opacity(0.06) : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var gearTableView: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(uiModel.members) { m in
                        VStack(alignment: .leading, spacing: 1.5) {
                            HStack(spacing: 6) {
                                Text("\(m.id + 1). \(m.name)")
                                    .font(ScreenTheme.mono(11.5, weight: .semibold))
                                    .foregroundStyle(ScreenTheme.inkPrimary)
                                Text("Lv\(m.level) \(m.className)")
                                    .font(ScreenTheme.mono(10.5))
                                    .foregroundStyle(ScreenTheme.inkMuted)
                                Spacer(minLength: 4)
                                Text("S\(m.str) D\(m.dex) I\(m.intel) · XP \(m.xp)")
                                    .font(ScreenTheme.mono(10))
                                    .foregroundStyle(ScreenTheme.inkMuted)
                            }
                            HStack(spacing: 10) {
                                Text("Wpn: \(m.weaponName)")
                                    .font(ScreenTheme.mono(10.5))
                                    .foregroundStyle(ScreenTheme.inkPrimary.opacity(0.85))
                                    .lineLimit(1)
                                Text("Arm: \(m.armorName)")
                                    .font(ScreenTheme.mono(10.5))
                                    .foregroundStyle(ScreenTheme.inkPrimary.opacity(0.85))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.leading, 14)
                        }
                    }
                }
            }
            .frame(maxHeight: 155)

            HStack(spacing: 12) {
                ConsoleTextLink(text: "[R] Ready Weapon", color: ScreenTheme.amber, font: ScreenTheme.mono(10.5, weight: .medium)) {
                    uiModel.triggerChar(Int8(UnicodeScalar("r").value))
                }
                ConsoleTextLink(text: "[W] Wear Armour", color: ScreenTheme.amber, font: ScreenTheme.mono(10.5, weight: .medium)) {
                    uiModel.triggerChar(Int8(UnicodeScalar("w").value))
                }
                ConsoleTextLink(text: "[N] Order", color: ScreenTheme.inkMuted, hoverColor: ScreenTheme.amber, font: ScreenTheme.mono(10.5)) {
                    uiModel.triggerChar(Int8(UnicodeScalar("n").value))
                }
                Spacer()
            }
        }
    }

    private var bagTableView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("Torch \(uiModel.torches)")
                Text("Gem \(uiModel.gems)")
                Text("Key \(uiModel.keys)")
                Text("Sextant \(uiModel.sextants)")
                Spacer()
            }
            .font(ScreenTheme.mono(10.5, weight: .medium))
            .foregroundStyle(ScreenTheme.inkPrimary.opacity(0.88))

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    let carriedReags = uiModel.reagents.filter { $0.count > 0 }
                    if !carriedReags.isEmpty {
                        Text("REAGENTS")
                            .font(ScreenTheme.mono(9.5, weight: .semibold))
                            .foregroundStyle(ScreenTheme.inkMuted)
                        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                        LazyVGrid(columns: cols, alignment: .leading, spacing: 2) {
                            ForEach(carriedReags) { r in
                                HStack {
                                    Text(r.name)
                                        .font(ScreenTheme.mono(10.5))
                                        .foregroundStyle(ScreenTheme.inkPrimary.opacity(0.85))
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text("\(r.count)")
                                        .font(ScreenTheme.mono(10.5, weight: .semibold))
                                        .foregroundStyle(ScreenTheme.cyan)
                                }
                            }
                        }
                    }

                    let carriedMix = uiModel.mixtures.filter { $0.count > 0 }
                    if !carriedMix.isEmpty {
                        Text("MIXED SPELLS")
                            .font(ScreenTheme.mono(9.5, weight: .semibold))
                            .foregroundStyle(ScreenTheme.inkMuted)
                            .padding(.top, 2)
                        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                        LazyVGrid(columns: cols, alignment: .leading, spacing: 2) {
                            ForEach(carriedMix) { sp in
                                HStack {
                                    Text("\(sp.letter)-\(sp.name)")
                                        .font(ScreenTheme.mono(10.5))
                                        .foregroundStyle(ScreenTheme.inkPrimary.opacity(0.85))
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text("×\(sp.count)")
                                        .font(ScreenTheme.mono(10.5, weight: .semibold))
                                        .foregroundStyle(ScreenTheme.amber)
                                }
                            }
                        }
                    }

                    if carriedReags.isEmpty && carriedMix.isEmpty {
                        Text("Satchel empty.")
                            .font(ScreenTheme.mono(10.5))
                            .foregroundStyle(ScreenTheme.inkMuted)
                    }
                }
            }
            .frame(maxHeight: 135)

            HStack(spacing: 10) {
                ConsoleTextLink(
                    text: "Mix spells in Grimoire (⌘B) ↗",
                    color: ScreenTheme.cyan,
                    font: ScreenTheme.mono(10.5, weight: .medium)
                ) {
                    zu4_macos_open_spellbook()
                }
                Spacer()
                ConsoleTextLink(
                    text: "Quest & Gear Tome (⌘K) ↗",
                    color: ScreenTheme.inkMuted,
                    hoverColor: ScreenTheme.amber,
                    font: ScreenTheme.mono(10.5, weight: .regular)
                ) {
                    zu4_macos_open_tome()
                }
            }
        }
    }

    private func hpColor(_ m: PartyMemberSnapshot) -> Color {
        if m.statusChar == "D" || m.hp <= 0 { return ScreenTheme.red }
        if m.hpMax > 0 && Double(m.hp) / Double(m.hpMax) < 0.35 { return ScreenTheme.amber }
        return ScreenTheme.green
    }

    private func statusColor(_ status: Character) -> Color {
        switch status {
        case "D": return ScreenTheme.red
        case "P", "S": return ScreenTheme.amber
        default: return ScreenTheme.inkFaint
        }
    }

    // MARK: - Active Conversation Console (Flat Typographic Stream + Plain-Text Topics)

    private var activeConversationConsole: some View {
        VStack(spacing: 0) {
            // Single quiet speaker banner
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text((model.activeSpeaker.isEmpty ? "CONVERSATION" : model.activeSpeaker).uppercased())
                    .font(ScreenTheme.mono(11.5, weight: .bold))
                    .foregroundStyle(ScreenTheme.amber)
                    .lineLimit(1)
                if !model.convAppearance.isEmpty {
                    Text("·")
                        .font(ScreenTheme.mono(11))
                        .foregroundStyle(ScreenTheme.inkFaint)
                    Text(model.convAppearance)
                        .font(ScreenTheme.proseItalic(12))
                        .foregroundStyle(ScreenTheme.inkMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 6)
                ConsoleTextLink(
                    text: "Tome ↗",
                    color: ScreenTheme.inkMuted,
                    hoverColor: ScreenTheme.amber,
                    font: ScreenTheme.mono(10.5, weight: .regular)
                ) {
                    UltimatumTomeModel.shared.openChronicle(speaker: model.activeSpeaker)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            Rectangle().fill(ScreenTheme.rule).frame(height: 0.5)

            // Dense flat transcript (proportional serif for prose, bold cyan mono for player input)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(model.convTurns) { turn in
                            conversationLine(turn)
                                .id(turn.id)
                        }
                        Color.clear
                            .frame(height: 1)
                            .id("conv-bottom")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .onChange(of: model.convTurns.last?.id) { _, _ in
                    scrollConvToBottom(proxy)
                }
                .onChange(of: model.convPromptMode) { _, _ in
                    scrollConvToBottom(proxy)
                }
                .onChange(of: model.activeTopics.count) { _, _ in
                    scrollConvToBottom(proxy)
                }
                .onAppear {
                    scrollConvToBottom(proxy, animated: false)
                }
            }

            Rectangle().fill(ScreenTheme.ruleStrong).frame(height: 1)
            conversationInputArea
        }
        .background(ScreenTheme.bg)
    }

    private func scrollConvToBottom(_ proxy: ScrollViewProxy, animated: Bool = true) {
        DispatchQueue.main.async {
            if animated {
                withAnimation(.easeOut(duration: 0.14)) {
                    proxy.scrollTo("conv-bottom", anchor: .bottom)
                }
            } else {
                proxy.scrollTo("conv-bottom", anchor: .bottom)
            }
        }
    }

    @ViewBuilder
    private func conversationLine(_ turn: ConvTurnItem) -> some View {
        if turn.isPlayer {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(">")
                    .font(ScreenTheme.mono(11.5, weight: .bold))
                    .foregroundStyle(ScreenTheme.amber)
                Text(turn.text)
                    .font(ScreenTheme.mono(12, weight: .semibold))
                    .foregroundStyle(ScreenTheme.cyan)
                    .textSelection(.enabled)
            }
            .padding(.top, 4)
        } else {
            Text(turn.text)
                .font(ScreenTheme.prose(14.5))
                .foregroundStyle(ScreenTheme.inkPrimary)
                .lineSpacing(2.5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var conversationInputArea: some View {
        let promptMode = Zu4DesktopConvPrompt(rawValue: UInt32(model.convPromptMode))
        VStack(alignment: .leading, spacing: 6) {
            switch promptMode {
            case ZU4_CONV_PROMPT_YESNO:
                HStack(spacing: 16) {
                    if !model.convPromptHint.isEmpty {
                        Text(model.convPromptHint)
                            .font(ScreenTheme.proseItalic(12.5))
                            .foregroundStyle(ScreenTheme.inkMuted)
                            .lineLimit(1)
                    }
                    ConsoleTextLink(text: "[Y] Yes", color: ScreenTheme.cyan, font: ScreenTheme.mono(12.5, weight: .semibold)) {
                        model.submitChoice("y")
                    }
                    ConsoleTextLink(text: "[N] No", color: ScreenTheme.amber, font: ScreenTheme.mono(12.5, weight: .semibold)) {
                        model.submitChoice("n")
                    }
                    Spacer()
                }

            case ZU4_CONV_PROMPT_CHOICES:
                VStack(alignment: .leading, spacing: 4) {
                    if !model.convPromptHint.isEmpty {
                        Text(model.convPromptHint)
                            .font(ScreenTheme.proseItalic(12))
                            .foregroundStyle(ScreenTheme.inkMuted)
                            .lineLimit(1)
                    }
                    FlowWrapLayout(horizontalSpacing: 12, verticalSpacing: 4) {
                        ForEach(model.activeTopics) { choice in
                            let keyText = displayChoiceKey(choice.keyword)
                            let label = keyText.isEmpty ? choice.title : "[\(keyText)] \(choice.title)"
                            ConsoleTextLink(
                                text: label,
                                color: choice.isDismiss ? ScreenTheme.inkMuted : (choice.isContextual ? ScreenTheme.cyan : ScreenTheme.inkPrimary.opacity(0.9)),
                                hoverColor: ScreenTheme.amber,
                                font: ScreenTheme.mono(12, weight: choice.isDismiss ? .regular : .medium)
                            ) {
                                model.submitChoice(choice.keyword)
                            }
                        }
                    }
                }

            case ZU4_CONV_PROMPT_AMOUNT:
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 0) {
                        Text("Gold \(uiModel.gold)  ·  ")
                            .font(ScreenTheme.mono(11))
                            .foregroundStyle(ScreenTheme.inkMuted)
                        FlowWrapLayout(horizontalSpacing: 0, verticalSpacing: 3) {
                            let presets = quickAmounts(maxDigits: model.convAmountMaxDigits)
                            ForEach(Array(presets.enumerated()), id: \.element) { idx, amt in
                                HStack(spacing: 0) {
                                    ConsoleTextLink(text: "\(amt)", color: ScreenTheme.cyan, font: ScreenTheme.mono(11.5, weight: .medium)) {
                                        convInputFocused = false
                                        model.submitTopic("\(amt)")
                                    }
                                    if idx < presets.count - 1 {
                                        Text(" · ")
                                            .font(ScreenTheme.mono(11))
                                            .foregroundStyle(ScreenTheme.inkFaint)
                                    }
                                }
                            }
                        }
                    }
                    HStack(spacing: 6) {
                        Text(">")
                            .font(ScreenTheme.mono(12.5, weight: .bold))
                            .foregroundStyle(ScreenTheme.amber)
                        TextField("amount…", text: liveInputBinding)
                            .textFieldStyle(.plain)
                            .font(ScreenTheme.mono(12.5))
                            .foregroundStyle(ScreenTheme.inkPrimary)
                            .focused($convInputFocused)
                            .onSubmit { submitCustomAmount() }
                            .onExitCommand {
                                convInputFocused = false
                                zu4_macos_return_focus_to_game()
                            }
                        ConsoleTextLink(text: "↩", color: ScreenTheme.amber, font: ScreenTheme.mono(12.5, weight: .bold)) {
                            submitCustomAmount()
                        }
                    }
                    .padding(.vertical, 2)
                }

            case ZU4_CONV_PROMPT_TOPICS:
                let contextual = model.activeTopics.filter { $0.isContextual && !$0.isDismiss }
                let standard = model.activeTopics.filter { !$0.isContextual && !$0.isDismiss }
                let dismiss = model.activeTopics.filter { $0.isDismiss }

                // Plain-text inline list of legal words mentioned by this speaker
                if !contextual.isEmpty {
                    let wordFlow = FlowWrapLayout(horizontalSpacing: 0, verticalSpacing: 3) {
                        Text("Mentioned: ")
                            .font(ScreenTheme.mono(11, weight: .regular))
                            .foregroundStyle(ScreenTheme.inkMuted)

                        ForEach(Array(contextual.enumerated()), id: \.element.id) { idx, topic in
                            HStack(spacing: 0) {
                                ConsoleTextLink(
                                    text: topic.alreadyAsked ? "\(topic.title)✓" : topic.title,
                                    color: topic.alreadyAsked ? ScreenTheme.inkMuted.opacity(0.68) : ScreenTheme.cyan,
                                    hoverColor: ScreenTheme.amber,
                                    font: ScreenTheme.mono(11.5, weight: topic.alreadyAsked ? .regular : .semibold)
                                ) {
                                    convInputFocused = false
                                    model.submitTopic(topic.keyword)
                                }
                                if idx < contextual.count - 1 {
                                    Text(" · ")
                                        .font(ScreenTheme.mono(11))
                                        .foregroundStyle(ScreenTheme.inkFaint)
                                }
                            }
                        }
                    }

                    if contextual.count > 18 {
                        ScrollView(.vertical, showsIndicators: true) {
                            wordFlow
                                .padding(.trailing, 4)
                        }
                        .frame(height: 78)
                    } else {
                        wordFlow
                    }
                }

                // Single quiet line for standard baseline words + remembered Topics menu
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    ForEach(Array(standard.enumerated()), id: \.element.id) { idx, topic in
                        let shortTitle = (topic.title == "Appearance") ? "look" : topic.title.lowercased()
                        ConsoleTextLink(
                            text: topic.alreadyAsked ? "\(shortTitle)✓" : shortTitle,
                            color: topic.alreadyAsked ? ScreenTheme.inkMuted.opacity(0.55) : ScreenTheme.inkPrimary.opacity(0.75),
                            hoverColor: ScreenTheme.amber,
                            font: ScreenTheme.mono(11, weight: .regular)
                        ) {
                            convInputFocused = false
                            model.submitTopic(topic.keyword)
                        }
                        if idx < standard.count - 1 || !dismiss.isEmpty {
                            Text(" · ")
                                .font(ScreenTheme.mono(10.5))
                                .foregroundStyle(ScreenTheme.inkFaint)
                        }
                    }

                    ForEach(dismiss) { topic in
                        ConsoleTextLink(
                            text: topic.title == "Goodbye" ? "bye" : topic.title.lowercased(),
                            color: ScreenTheme.amber.opacity(0.82),
                            hoverColor: ScreenTheme.amber,
                            font: ScreenTheme.mono(11, weight: .medium)
                        ) {
                            convInputFocused = false
                            model.submitTopic(topic.keyword)
                        }
                    }

                    Spacer(minLength: 6)

                    if !model.askableTopics.isEmpty {
                        Menu {
                            let questItems = model.askableTopics.filter { $0.group == "Quest" }
                            let reagentItems = model.askableTopics.filter { $0.group == "Reagent" }
                            let virtueItems = model.askableTopics.filter { $0.group == "Virtue" }
                            if !questItems.isEmpty {
                                Section("Quest Topics") {
                                    ForEach(questItems) { item in
                                        Button(item.title) {
                                            convInputFocused = false
                                            model.submitTopic(item.keyword)
                                        }
                                    }
                                }
                            }
                            if !reagentItems.isEmpty {
                                Section("Reagents & Lore") {
                                    ForEach(reagentItems) { item in
                                        Button(item.title) {
                                            convInputFocused = false
                                            model.submitTopic(item.keyword)
                                        }
                                    }
                                }
                            }
                            if !virtueItems.isEmpty {
                                Section("Virtues") {
                                    ForEach(virtueItems) { item in
                                        Button(item.title) {
                                            convInputFocused = false
                                            model.submitTopic(item.keyword)
                                        }
                                    }
                                }
                            }
                        } label: {
                            Text("Known ▾")
                                .font(ScreenTheme.mono(10.5, weight: .medium))
                                .foregroundStyle(ScreenTheme.amber)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("Ask about a quest topic, virtue, or reagent you've heard of")
                    }
                }

                // Direct typing prompt line
                HStack(spacing: 6) {
                    Text(">")
                        .font(ScreenTheme.mono(12.5, weight: .bold))
                        .foregroundStyle(ScreenTheme.amber)

                    TextField(model.convPromptHint.isEmpty ? "type topic…" : model.convPromptHint, text: liveInputBinding)
                        .textFieldStyle(.plain)
                        .font(ScreenTheme.mono(12.5))
                        .foregroundStyle(ScreenTheme.inkPrimary)
                        .focused($convInputFocused)
                        .onSubmit {
                            submitCustomTopic()
                        }
                        .onExitCommand {
                            convInputFocused = false
                            zu4_macos_return_focus_to_game()
                        }

                    let canAsk = !model.activeInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    if canAsk {
                        ConsoleTextLink(text: "↩", color: ScreenTheme.cyan, font: ScreenTheme.mono(12.5, weight: .bold)) {
                            submitCustomTopic()
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(ScreenTheme.bgSubtle)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(convInputFocused ? ScreenTheme.cyan.opacity(0.45) : ScreenTheme.rule, lineWidth: 0.8)
                )

            default:
                Text("…")
                    .font(ScreenTheme.mono(11.5))
                    .foregroundStyle(ScreenTheme.inkMuted)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(ScreenTheme.bg)
    }

    private func submitCustomTopic() {
        let trimmed = model.activeInputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        convInputFocused = false
        model.submitTopic(trimmed)
    }

    private func submitCustomAmount() {
        let digits = model.activeInputText.filter { $0.isNumber }
        convInputFocused = false
        model.submitTopic(digits.isEmpty ? "0" : digits)
    }

    private func quickAmounts(maxDigits: Int) -> [Int] {
        let cap = maxDigits <= 1 ? 9 : (maxDigits == 2 ? 99 : 999)
        let presets = [1, 5, 10, 25, 50, 100]
        return presets.filter { $0 <= cap }
    }

    private func displayChoiceKey(_ raw: String) -> String {
        guard let first = raw.first else { return "↩" }
        if first == " " { return "Space" }
        if first == "\u{1b}" { return "Esc" }
        if first == "\r" || first == "\n" { return "↩" }
        return String(first).uppercased()
    }

    // MARK: - Exploration Live Log Console (Same Flat Typographic Plane)

    private var liveLogConsole: some View {
        Group {
            if model.logLines.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Spacer()
                    Text(uiModel.hasGame ? "BRITANNIA READY" : "ULTIMA IV · QUEST OF THE AVATAR")
                        .font(ScreenTheme.mono(11, weight: .semibold))
                        .foregroundStyle(ScreenTheme.amber)
                    Text(uiModel.hasGame
                         ? "Exploration messages, combat reports, and conversations stream here. Open the Tome (⌘K), Grimoire (⌘B), or Atlas (⌘M) anytime."
                         : "Begin your quest or choose Journey Onward.")
                        .font(ScreenTheme.prose(13.5))
                        .foregroundStyle(ScreenTheme.inkMuted)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(model.logLines.enumerated()), id: \.element.id) { idx, entry in
                                let isRecent = idx >= model.logLines.count - 3
                                if entry.kind == 1 {
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text("▸ \(entry.text)")
                                            .font(ScreenTheme.mono(11, weight: .regular))
                                            .foregroundStyle(ScreenTheme.inkMuted)
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                        Spacer(minLength: 4)
                                        ConsoleTextLink(
                                            text: "Tome ↗",
                                            color: ScreenTheme.amber.opacity(0.8),
                                            hoverColor: ScreenTheme.amber,
                                            font: ScreenTheme.mono(10, weight: .regular)
                                        ) {
                                            UltimatumTomeModel.shared.openChronicle()
                                        }
                                    }
                                    .padding(.vertical, 2)
                                    .id(entry.id)
                                } else if entry.kind == 2 || entry.kind == 3 {
                                    let positive = (entry.kind == 2)
                                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                                        Text(positive ? "✦" : "✧")
                                            .font(ScreenTheme.mono(11))
                                            .foregroundStyle(positive ? ScreenTheme.amber : ScreenTheme.red)
                                        Text(entry.text)
                                            .font(ScreenTheme.prose(13))
                                            .foregroundStyle(positive ? ScreenTheme.amber.opacity(0.92) : ScreenTheme.red.opacity(0.92))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(.vertical, 1)
                                    .id(entry.id)
                                } else {
                                    Text(entry.text)
                                        .font(ScreenTheme.prose(13.5))
                                        .foregroundStyle(isRecent ? ScreenTheme.inkPrimary : ScreenTheme.inkMuted)
                                        .lineSpacing(2)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(entry.id)
                                }
                            }
                            Color.clear
                                .frame(height: 1)
                                .id("log-bottom")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                    .onChange(of: model.logLines.last?.id) { _, _ in
                        DispatchQueue.main.async {
                            proxy.scrollTo("log-bottom", anchor: .bottom)
                        }
                    }
                }
            }
        }
    }
}

/// Compact left-to-right wrapping layout for conversation topic chips so rich
/// speakers (Lord British, Hawkwind) pack 3–4 chips per row instead of tall 2-col grids.
private struct FlowWrapLayout: Layout {
    var horizontalSpacing: CGFloat = 5
    var verticalSpacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
            usedWidth = max(usedWidth, min(maxWidth, x - horizontalSpacing))
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : usedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX + 0.5 {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
    }
}

@_cdecl("zu4_swift_create_journal_hosting_view")
public func zu4_swift_create_journal_hosting_view() -> UnsafeMutableRawPointer {
    let bits: UInt = MainActor.assumeIsolated {
        let view = NSHostingView(rootView: UltimatumJournalSidebarView(model: UltimatumJournalModel.shared))
        return UInt(bitPattern: Unmanaged.passRetained(view).toOpaque())
    }
    return UnsafeMutableRawPointer(bitPattern: bits)!
}

@_cdecl("zu4_swift_journal_refresh")
public func zu4_swift_journal_refresh() {
    MainActor.assumeIsolated {
        UltimatumJournalModel.shared.refresh()
    }
}

@_cdecl("zu4_swift_journal_new_note")
public func zu4_swift_journal_new_note() {
    MainActor.assumeIsolated {
        UltimatumTomeModel.shared.selectChapter(.chronicle)
        UltimatumTomeModel.shared.chronicleTarget = .fieldNotes
        UltimatumJournalModel.shared.beginNewStandaloneNote()
    }
}

@_cdecl("zu4_swift_journal_focus_search")
public func zu4_swift_journal_focus_search() {
    MainActor.assumeIsolated {
        UltimatumTomeModel.shared.selectChapter(.chronicle)
        UltimatumTomeModel.shared.chronicleTarget = .allPassages
        UltimatumTomeModel.shared.chronicleFocusSearchTrigger += 1
    }
}
