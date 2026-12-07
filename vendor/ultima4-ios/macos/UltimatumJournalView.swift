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
    case quests = "Quests"
    case journal = "Journal"
    case notes = "Notes"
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
        selectedTab = .notes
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

    func commitNoteEdit() {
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
        zu4_macos_return_focus_to_game()
    }

    func deleteNote(id: UInt64) {
        _ = zu4_desktop_journal_delete_note(id)
        if editingNote?.existingNoteId == id {
            editingNote = nil
        }
        refresh()
    }

    func updateInputBuffer(_ text: String) {
        activeInputText = text
        text.withCString { cStr in
            zu4_desktop_set_input_buffer(cStr)
        }
    }

    func submitTopic(_ keyword: String) {
        activeInputText = ""
        zu4_macos_return_focus_to_game()
        keyword.withCString { cStr in
            zu4_desktop_submit_topic(cStr)
        }
    }

    func submitChoice(_ keyStr: String) {
        zu4_macos_return_focus_to_game()
        keyStr.withCString { cStr in
            zu4_desktop_submit_choice(cStr)
        }
    }
}

struct UltimatumJournalSidebarView: View {
    @ObservedObject var model: UltimatumJournalModel
    @ObservedObject var uiModel: UltimatumUiStateModel = .shared
    @FocusState private var searchFocused: Bool
    @FocusState private var convInputFocused: Bool

    private var liveInputBinding: Binding<String> {
        Binding(
            get: { model.activeInputText },
            set: { model.updateInputBuffer($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if model.convActive && model.selectedTab != .live && model.editingNote == nil {
                activeConversationReturnBanner
                Divider()
            }

            if let editor = model.editingNote {
                noteEditorPane(editor)
            } else {
                controlsBar
                Divider()
                contentArea
            }

            Divider()
            footerBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: model.focusSearchTrigger) { _, _ in
            model.editingNote = nil
            if model.selectedTab != .journal && model.selectedTab != .notes {
                model.selectedTab = .journal
            }
            searchFocused = true
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ultima IV · Britannia")
                    .font(.headline)
                Text(model.locationSummary.isEmpty ? "Title Screen" : model.locationSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()

            Button {
                zu4_macos_toggle_atlas()
            } label: {
                Image(systemName: "map")
            }
            .buttonStyle(.borderless)
            .help("Atlas of Britannia & Moongates (⌘M)")

            Button {
                zu4_macos_toggle_spellbook()
            } label: {
                Image(systemName: "book.pages")
            }
            .buttonStyle(.borderless)
            .help("Book of Mystic Wisdom / Spellbook (⌘B)")

            Button {
                zu4_macos_toggle_classic_layout()
            } label: {
                Image(systemName: model.classicLayout ? "rectangle.split.2x1.fill" : "square.dashed")
            }
            .buttonStyle(.borderless)
            .help(model.classicLayout
                  ? "Classic 320×200 Layout — click or press ⌘L for Focused 176×176 World"
                  : "Focused 176×176 World — click or press ⌘L for Classic 320×200 Layout")

            Button {
                model.beginNewStandaloneNote()
            } label: {
                Label("Note", systemImage: "square.and.pencil")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .help("New Journal Note (⌘N)")
            .disabled(!model.writable)

            Button {
                zu4_macos_toggle_sidebar()
            } label: {
                Image(systemName: "sidebar.right")
            }
            .buttonStyle(.borderless)
            .help("Toggle Side Panel (⌘J)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var activeConversationReturnBanner: some View {
        Button {
            model.selectedTab = .live
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .foregroundStyle(.tint)
                    .font(.caption)
                Text(model.activeSpeaker.isEmpty ? "Conversation in progress" : "Speaking with \(model.activeSpeaker)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text("Return to Live")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tint)
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.accentColor.opacity(0.10))
        }
        .buttonStyle(.plain)
    }

    private var controlsBar: some View {
        VStack(spacing: 8) {
            Picker("Section", selection: $model.selectedTab) {
                ForEach(JournalTab.allCases) { tab in
                    Text(tabLabel(tab)).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if model.selectedTab == .journal || model.selectedTab == .notes {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    TextField("Search passages, places, notes…", text: $model.searchText)
                        .textFieldStyle(.plain)
                        .font(.callout)
                        .focused($searchFocused)
                        .onExitCommand {
                            searchFocused = false
                            zu4_macos_return_focus_to_game()
                        }
                    if !model.searchText.isEmpty {
                        Button {
                            model.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            if model.selectedTab == .journal {
                HStack(spacing: 6) {
                    Picker("Filter", selection: $model.passageFilter) {
                        ForEach(PassageFilter.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .labelsHidden()

                    if !model.availablePlaces.isEmpty {
                        Picker("Place", selection: $model.selectedPlace) {
                            Text("All").tag("")
                            ForEach(model.availablePlaces, id: \.self) { place in
                                Text(place).tag(place)
                            }
                        }
                        .controlSize(.small)
                        .labelsHidden()
                        .frame(maxWidth: 98)
                    }

                    Button {
                        model.groupByPerson.toggle()
                    } label: {
                        Image(systemName: model.groupByPerson ? "person.2.fill" : "clock")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(model.groupByPerson ? "Grouped by Person (click for Timeline)" : "Timeline view (click to Group by Person)")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var contentArea: some View {
        switch model.selectedTab {
        case .live:
            liveTabView

        case .quests:
            UltimatumCodexView(model: model)

        case .journal:
            if model.filteredPassages.isEmpty {
                emptyState(
                    icon: "book.closed",
                    title: model.passages.isEmpty ? "No Journal Entries Yet" : "No Matching Entries",
                    subtitle: model.passages.isEmpty
                        ? "Talk to townsfolk, visit shrines, or speak with vendors — quest clues and dialogue are recorded here automatically."
                        : (model.passageFilter == .clues
                           ? "No quest clues match this filter yet. Switch to All to browse general dialogue."
                           : "Try clearing your search or place filter.")
                )
            } else if model.groupByPerson {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(model.groupedPassagesByPerson) { group in
                            personGroupCard(group)
                        }
                    }
                    .padding(10)
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(model.filteredPassages) { item in
                            passageCard(item)
                        }
                    }
                    .padding(10)
                }
            }

        case .notes:
            if model.filteredNotes.isEmpty {
                emptyState(
                    icon: "note.text",
                    title: model.notes.isEmpty ? "No Personal Notes" : "No Matching Notes",
                    subtitle: model.notes.isEmpty
                        ? "Press ⌘N or click the note button on any journal entry to keep track of clues and reminders."
                        : "Try clearing your search filter."
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(model.filteredNotes) { item in
                            noteCard(item)
                        }
                    }
                    .padding(10)
                }
            }

        case .party:
            UltimatumPartyStateView(model: uiModel)
        }
    }

    // MARK: - Live Tab (Compact Party HUD + Active Conversation or Live Log)

    private var liveTabView: some View {
        VStack(spacing: 0) {
            if uiModel.hasGame {
                compactPartyHudStrip
                Divider()
            }

            if model.convActive {
                activeConversationView
            } else {
                liveMessageLogView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var compactPartyHudStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label("\(uiModel.gold)g", systemImage: "dollarsign.circle.fill")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.yellow)
                Label("\(uiModel.food)", systemImage: "fork.knife")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if uiModel.inShip {
                    Label("Hull \(uiModel.shipHull)", systemImage: "ferry.fill")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.cyan)
                }
                Spacer(minLength: 4)
                Button {
                    zu4_macos_toggle_atlas()
                } label: {
                    HStack(spacing: 3) {
                        Text("\(liveMoonSymbol(uiModel.trammelPhase))\(liveMoonSymbol(uiModel.feluccaPhase))")
                            .font(.caption)
                        Text("\(moongateTownName(uiModel.trammelPhase))→\(moongateTownName(uiModel.feluccaPhase))")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.cyan)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.cyan.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("Open Moongate: \(moongateTownName(uiModel.trammelPhase)) → \(moongateTownName(uiModel.feluccaPhase)) · Click for Atlas (⌘M)")
                if !uiModel.windDirName.isEmpty {
                    Text(uiModel.windDirName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }

            if !uiModel.members.isEmpty {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: min(uiModel.members.count, 2))
                LazyVGrid(columns: cols, spacing: 4) {
                    ForEach(uiModel.members) { m in
                        Button {
                            model.selectedTab = .party
                        } label: {
                            HStack(spacing: 4) {
                                Text("\(m.id + 1).")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                Text(m.name)
                                    .font(.caption.weight(m.active ? .bold : .medium))
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                if m.statusChar != "G" {
                                    Text(String(m.statusChar))
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 3)
                                        .background(m.statusChar == "D" ? Color.red.opacity(0.28) : Color.orange.opacity(0.28))
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                }
                                Text("\(m.hp)")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(hpColor(m))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(m.active ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func hpColor(_ m: PartyMemberSnapshot) -> Color {
        if m.statusChar == "D" || m.hp <= 0 { return .red }
        if m.hpMax > 0 && Double(m.hp) / Double(m.hpMax) < 0.35 { return .orange }
        return .green
    }

    private var activeConversationView: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.caption)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.activeSpeaker.isEmpty ? "Active Conversation" : model.activeSpeaker)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if !model.convAppearance.isEmpty {
                        Text(model.convAppearance)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                Button {
                    model.selectedTab = .journal
                } label: {
                    Label("Journal", systemImage: "book")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.accentColor.opacity(0.08))

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(model.convTurns) { turn in
                            conversationBubble(turn)
                                .id(turn.id)
                        }
                    }
                    .padding(10)
                }
                .onChange(of: model.convTurns.last?.id) { _, lastId in
                    if let lastId {
                        withAnimation(.easeOut(duration: 0.16)) {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
            }

            Divider()
            conversationInputDeck
        }
    }

    private func conversationBubble(_ turn: ConvTurnItem) -> some View {
        HStack {
            if turn.isPlayer { Spacer(minLength: 48) }
            VStack(alignment: turn.isPlayer ? .trailing : .leading, spacing: 3) {
                Text(turn.speaker)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(turn.isPlayer ? Color.accentColor : Color.secondary)
                Text(turn.text)
                    .font(.callout)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(turn.isPlayer
                                ? Color.accentColor.opacity(0.18)
                                : Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(turn.isPlayer
                                    ? Color.accentColor.opacity(0.32)
                                    : Color.secondary.opacity(0.16), lineWidth: 1)
                    )
            }
            if !turn.isPlayer { Spacer(minLength: 16) }
        }
    }

    @ViewBuilder
    private var conversationInputDeck: some View {
        let promptMode = Zu4DesktopConvPrompt(rawValue: UInt32(model.convPromptMode))
        VStack(alignment: .leading, spacing: 8) {
            if !model.convPromptHint.isEmpty {
                Text(model.convPromptHint)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            switch promptMode {
            case ZU4_CONV_PROMPT_YESNO:
                HStack(spacing: 8) {
                    Button {
                        model.submitChoice("y")
                    } label: {
                        HStack(spacing: 6) {
                            keycapBadge("Y", inverted: true)
                            Text("Yes")
                                .font(.callout.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)

                    Button {
                        model.submitChoice("n")
                    } label: {
                        HStack(spacing: 6) {
                            keycapBadge("N", inverted: false)
                            Text("No")
                                .font(.callout.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                }

            case ZU4_CONV_PROMPT_CHOICES:
                let cols = model.activeTopics.count == 1
                    ? [GridItem(.flexible())]
                    : [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
                LazyVGrid(columns: cols, spacing: 6) {
                    ForEach(model.activeTopics) { choice in
                        let keyText = displayChoiceKey(choice.keyword)
                        Button {
                            model.submitChoice(choice.keyword)
                        } label: {
                            HStack(spacing: 5) {
                                if !keyText.isEmpty {
                                    keycapBadge(keyText, inverted: choice.isContextual && model.activeTopics.count == 1)
                                }
                                Text(choice.title)
                                    .font(.callout.weight(choice.isDismiss ? .regular : .medium))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        .tint(choice.isDismiss ? .secondary : (choice.isContextual ? .accentColor : .primary))
                    }
                }

            case ZU4_CONV_PROMPT_AMOUNT:
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        ForEach(quickAmounts(maxDigits: model.convAmountMaxDigits), id: \.self) { amt in
                            Button("\(amt)") {
                                convInputFocused = false
                                model.submitTopic("\(amt)")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    HStack(spacing: 6) {
                        TextField("Enter amount (Gold: \(uiModel.gold))…", text: liveInputBinding)
                            .textFieldStyle(.roundedBorder)
                            .font(.callout)
                            .focused($convInputFocused)
                            .onSubmit {
                                submitCustomAmount()
                            }
                            .onExitCommand {
                                convInputFocused = false
                                zu4_macos_return_focus_to_game()
                            }
                        Button("Send") {
                            submitCustomAmount()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }

            case ZU4_CONV_PROMPT_TOPICS:
                let contextual = model.activeTopics.filter { $0.isContextual && !$0.isDismiss }
                let standard = model.activeTopics.filter { !$0.isContextual && !$0.isDismiss }
                let dismiss = model.activeTopics.filter { $0.isDismiss }
                let cols = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

                if !contextual.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mentioned Here")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: cols, spacing: 6) {
                            ForEach(contextual) { topic in
                                if topic.alreadyAsked {
                                    Button {
                                        convInputFocused = false
                                        model.submitTopic(topic.keyword)
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(topic.title)
                                                .font(.callout)
                                                .lineLimit(1)
                                            Image(systemName: "checkmark")
                                                .font(.caption2.weight(.semibold))
                                        }
                                        .foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 3)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                } else {
                                    Button {
                                        convInputFocused = false
                                        model.submitTopic(topic.keyword)
                                    } label: {
                                        Text(topic.title)
                                            .font(.callout.weight(.semibold))
                                            .lineLimit(1)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 3)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                }

                if !standard.isEmpty || !dismiss.isEmpty {
                    LazyVGrid(columns: cols, spacing: 6) {
                        ForEach(standard) { topic in
                            Button {
                                convInputFocused = false
                                model.submitTopic(topic.keyword)
                            } label: {
                                HStack(spacing: 4) {
                                    Text(topic.title)
                                        .font(.callout)
                                        .lineLimit(1)
                                    if topic.alreadyAsked {
                                        Image(systemName: "checkmark")
                                            .font(.caption2)
                                    }
                                }
                                .foregroundStyle(topic.alreadyAsked ? .secondary : .primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 2)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        ForEach(dismiss) { topic in
                            Button {
                                convInputFocused = false
                                model.submitTopic(topic.keyword)
                            } label: {
                                Text(topic.title)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 2)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                HStack(spacing: 6) {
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
                            Label("Ask About", systemImage: "text.book.closed")
                                .font(.caption)
                        }
                        .menuStyle(.borderedButton)
                        .controlSize(.small)
                        .fixedSize()
                        .help("Ask about any quest concept you've heard of (unfiltered — no spoilers)")
                    }

                    TextField("Type a topic or word…", text: liveInputBinding)
                        .textFieldStyle(.roundedBorder)
                        .font(.callout)
                        .focused($convInputFocused)
                        .onSubmit {
                            submitCustomTopic()
                        }
                        .onExitCommand {
                            convInputFocused = false
                            zu4_macos_return_focus_to_game()
                        }
                    Button("Ask") {
                        submitCustomTopic()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(model.activeInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

            default:
                Text("Waiting for response…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.65))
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

    private func keycapBadge(_ label: String, inverted: Bool) -> some View {
        Text(label)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(inverted ? Color.white.opacity(0.22) : Color.secondary.opacity(0.22))
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private var liveMessageLogView: some View {
        Group {
            if model.logLines.isEmpty {
                emptyState(
                    icon: "text.alignleft",
                    title: uiModel.hasGame ? "Adventure Log Ready" : "Welcome to Britannia",
                    subtitle: uiModel.hasGame
                        ? "Game messages, combat results, and explorations will stream here in crisp Retina text."
                        : "Start or continue your quest. During play, conversations and game messages appear right here."
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(model.logLines.enumerated()), id: \.element.id) { idx, entry in
                                let isRecent = idx >= model.logLines.count - 3
                                if entry.kind == 1 {
                                    Button {
                                        model.selectedTab = .journal
                                    } label: {
                                        HStack(spacing: 7) {
                                            Image(systemName: "bubble.left.and.bubble.right")
                                                .font(.caption)
                                                .foregroundStyle(.tint)
                                            Text(entry.text)
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(2)
                                            Spacer(minLength: 4)
                                            Text("Journal")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(.tint)
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundStyle(.tint)
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .background(Color.accentColor.opacity(0.08))
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                    }
                                    .buttonStyle(.plain)
                                    .id(entry.id)
                                } else if entry.kind == 2 || entry.kind == 3 {
                                    let positive = (entry.kind == 2)
                                    HStack(alignment: .top, spacing: 6) {
                                        Text(positive ? "✦" : "✧")
                                            .font(.caption)
                                            .foregroundStyle(positive ? .yellow : .orange)
                                        Text(entry.text)
                                            .font(.caption)
                                            .foregroundStyle(positive ? Color.primary.opacity(0.92) : Color.orange.opacity(0.92))
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background((positive ? Color.yellow : Color.orange).opacity(0.09))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .id(entry.id)
                                } else {
                                    Text(entry.text)
                                        .font(.callout)
                                        .foregroundStyle(isRecent ? .primary : .secondary)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(isRecent ? Color(nsColor: .controlBackgroundColor).opacity(0.65) : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                        .id(entry.id)
                                }
                            }
                        }
                        .padding(10)
                    }
                    .onChange(of: model.logLines.last?.id) { _, lastId in
                        if let lastId {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Journal, Notes & Editor Views

    private func personGroupCard(_ group: PersonPassageGroup) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(group.speaker)
                    .font(.subheadline.weight(.semibold))
                if !group.place.isEmpty {
                    Text("· \(group.place)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(group.passages.count)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }

            ForEach(group.passages) { item in
                let attached = model.note(forPassage: item.id)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top, spacing: 6) {
                        if item.isQuestClue {
                            Text("CLUE")
                                .font(.system(size: 8, weight: .bold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.accentColor.opacity(0.18))
                                .foregroundStyle(.tint)
                                .clipShape(Capsule())
                                .padding(.top, 2)
                        }
                        if !item.topic.isEmpty && item.topic.lowercased() != "introduction" {
                            Text(item.topic.capitalized)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.top, 1)
                        }
                        Spacer()
                        Button {
                            model.toggleFavorite(passageIndex: item.id)
                        } label: {
                            Image(systemName: item.favorite ? "star.fill" : "star")
                                .font(.caption)
                                .foregroundStyle(item.favorite ? .yellow : .secondary)
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.writable)

                        Button {
                            model.beginEditingNote(forPassage: item)
                        } label: {
                            Image(systemName: attached != nil ? "note.text.badge.plus" : "square.and.pencil")
                                .font(.caption)
                                .foregroundStyle(attached != nil ? Color.accentColor : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.writable)
                    }

                    Text(item.text
                        .replacingOccurrences(of: "\n", with: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.callout)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)

                    if let attached {
                        HStack(alignment: .top, spacing: 5) {
                            Image(systemName: "note.text")
                                .font(.caption2)
                                .foregroundStyle(.tint)
                                .padding(.top, 2)
                            Text(attached.text)
                                .font(.caption)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        .padding(6)
                        .background(Color.accentColor.opacity(0.09))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .onTapGesture {
                            model.beginEditingNote(forPassage: item)
                        }
                    }
                }
                .padding(.top, 4)
                if item.id != group.passages.last?.id {
                    Divider().opacity(0.45)
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func passageCard(_ item: JournalPassageItem) -> some View {
        let attached = model.note(forPassage: item.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.speaker.isEmpty ? item.source : item.speaker)
                        .font(.subheadline.weight(.semibold))
                    HStack(spacing: 4) {
                        if !item.place.isEmpty {
                            Text(item.place)
                        }
                        if !item.topic.isEmpty {
                            Text("· \(item.topic)")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.toggleFavorite(passageIndex: item.id)
                } label: {
                    Image(systemName: item.favorite ? "star.fill" : "star")
                        .foregroundStyle(item.favorite ? .yellow : .secondary)
                }
                .buttonStyle(.plain)
                .disabled(!model.writable)
                .help(item.favorite ? "Remove Bookmark" : "Bookmark Entry")

                Button {
                    model.beginEditingNote(forPassage: item)
                } label: {
                    Image(systemName: attached != nil ? "note.text.badge.plus" : "square.and.pencil")
                        .foregroundStyle(attached != nil ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .disabled(!model.writable)
                .help(attached != nil ? "Edit Attached Note" : "Attach Note")
            }

            Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.callout)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if let attached {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "note.text")
                        .font(.caption)
                        .foregroundStyle(.tint)
                        .padding(.top, 2)
                    Text(attached.text)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(7)
                .background(Color.accentColor.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onTapGesture {
                    model.beginEditingNote(forPassage: item)
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func noteCard(_ item: JournalNoteItem) -> some View {
        let linked = item.passageIndex >= 0 ? model.passage(forIndex: item.passageIndex) : nil
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let linked {
                    Label(linked.speaker.isEmpty ? linked.source : "\(linked.speaker) (\(linked.place))",
                          systemImage: "link")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Label("Standalone Note", systemImage: "note.text")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.beginEditingExistingNote(item)
                } label: {
                    Image(systemName: "pencil")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .disabled(!model.writable)

                Button {
                    model.deleteNote(id: item.id)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .disabled(!model.writable)
            }

            Text(item.text)
                .font(.callout)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if let linked {
                Text("“\(linked.text.trimmingCharacters(in: .whitespacesAndNewlines))”")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .padding(.top, 2)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func noteEditorPane(_ state: UltimatumJournalModel.NoteEditorState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(state.existingNoteId == 0 ? "New Note" : "Edit Note")
                    .font(.headline)
                Spacer()
                Button("Cancel") {
                    model.editingNote = nil
                    zu4_macos_return_focus_to_game()
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    model.commitNoteEdit()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
            }

            if let preview = state.passagePreview {
                Text(preview)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            TextEditor(text: Binding(
                get: { model.editingNote?.draftText ?? "" },
                set: { newValue in
                    if var current = model.editingNote {
                        current.draftText = newValue
                        model.editingNote = current
                    }
                }
            ))
            .font(.body)
            .padding(4)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
            )

            HStack {
                if state.existingNoteId != 0 {
                    Button(role: .destructive) {
                        model.deleteNote(id: state.existingNoteId)
                        zu4_macos_return_focus_to_game()
                    } label: {
                        Label("Delete Note", systemImage: "trash")
                    }
                    .buttonStyle(.borderless)
                }
                Spacer()
                Text("⌘↩ Save · Esc Cancel")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footerBar: some View {
        HStack {
            Text("⌘L Layout · ⌘G Focus Game")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Focus Game") {
                searchFocused = false
                convInputFocused = false
                zu4_macos_return_focus_to_game()
            }
            .controlSize(.mini)
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func tabLabel(_ tab: JournalTab) -> String {
        switch tab {
        case .live: return model.convActive ? "Talk" : "Live"
        case .quests: return "Quests"
        case .journal: return "Journal"
        case .notes: return "Notes"
        case .party: return "Party"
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
        UltimatumJournalModel.shared.beginNewStandaloneNote()
    }
}

@_cdecl("zu4_swift_journal_focus_search")
public func zu4_swift_journal_focus_search() {
    MainActor.assumeIsolated {
        UltimatumJournalModel.shared.focusSearchTrigger += 1
    }
}
