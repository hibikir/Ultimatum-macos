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
    let noteId: UInt64
}

struct JournalNoteItem: Identifiable, Equatable {
    let id: UInt64
    let passageIndex: Int
    let text: String
}

struct ActiveTopicItem: Identifiable, Equatable {
    var id: String { keyword }
    let keyword: String
    let title: String
}

struct KnownWordItem: Identifiable, Equatable {
    var id: String { "\(word)::\(source)" }
    let word: String
    let source: String
}

enum JournalTab: String, CaseIterable, Identifiable {
    case journal = "Journal"
    case notes = "Notes"
    case keywords = "Keywords"
    case party = "Party"

    var id: String { rawValue }
}

enum PassageFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case starred = "Starred"
    case noted = "Noted"

    var id: String { rawValue }
}

@MainActor
final class UltimatumJournalModel: ObservableObject {
    static let shared = UltimatumJournalModel()

    @Published var writable: Bool = true
    @Published var locationSummary: String = ""
    @Published var passages: [JournalPassageItem] = []
    @Published var notes: [JournalNoteItem] = []
    @Published var knownWords: [KnownWordItem] = []
    @Published var activeSpeaker: String = ""
    @Published var activeTopics: [ActiveTopicItem] = []

    @Published var selectedTab: JournalTab = .journal
    @Published var searchText: String = ""
    @Published var passageFilter: PassageFilter = .all
    @Published var selectedPlace: String = ""

    @Published var editingNote: NoteEditorState? = nil
    @Published var focusSearchTrigger: Int = 0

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

        if let speakerPtr = zu4_desktop_journal_active_speaker() {
            activeSpeaker = String(cString: speakerPtr)
        } else {
            activeSpeaker = ""
        }

        let tCount = Int(zu4_desktop_journal_active_topic_count())
        var loadedTopics: [ActiveTopicItem] = []
        loadedTopics.reserveCapacity(tCount)
        for i in 0..<tCount {
            var raw = Zu4DesktopTopic()
            if zu4_desktop_journal_active_topic_at(Int32(i), &raw) != 0 {
                loadedTopics.append(ActiveTopicItem(
                    keyword: raw.keyword.map { String(cString: $0) } ?? "",
                    title: raw.title.map { String(cString: $0) } ?? ""
                ))
            }
        }
        activeTopics = loadedTopics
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

    func submitTopic(_ keyword: String) {
        zu4_macos_return_focus_to_game()
        keyword.withCString { cStr in
            zu4_desktop_submit_topic(cStr)
        }
    }
}

struct UltimatumJournalSidebarView: View {
    @ObservedObject var model: UltimatumJournalModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if !model.activeTopics.isEmpty {
                activeConversationBar
                Divider()
            }

            if let editor = model.editingNote {
                noteEditorPane(editor)
            } else {
                controlsBar
                Divider()
                contentList
            }

            Divider()
            footerBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: model.focusSearchTrigger) { _, _ in
            model.editingNote = nil
            searchFocused = true
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Britannia Journal")
                    .font(.headline)
                Text(model.locationSummary.isEmpty ? "Title Screen" : model.locationSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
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
            .help("Toggle Journal Sidebar (⌘J)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var activeConversationBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .foregroundStyle(.tint)
                    .font(.caption)
                Text(model.activeSpeaker.isEmpty ? "Ask a Known Topic" : "Speaking with \(model.activeSpeaker)")
                    .font(.caption.weight(.semibold))
                Spacer()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.activeTopics) { topic in
                        Button(topic.title) {
                            model.submitTopic(topic.keyword)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.08))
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

            if model.selectedTab != .party {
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
                            Text("All Places").tag("")
                            ForEach(model.availablePlaces, id: \.self) { place in
                                Text(place).tag(place)
                            }
                        }
                        .controlSize(.small)
                        .labelsHidden()
                        .frame(maxWidth: 130)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var contentList: some View {
        switch model.selectedTab {
        case .journal:
            if model.filteredPassages.isEmpty {
                emptyState(
                    icon: "book.closed",
                    title: model.passages.isEmpty ? "No Journal Entries Yet" : "No Matching Entries",
                    subtitle: model.passages.isEmpty
                        ? "Talk to townsfolk, visit shrines, or speak with vendors — everything you hear is recorded here automatically."
                        : "Try clearing your search or place filter."
                )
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
                        ? "Press ⌘N or click the note button on any journal entry to keep track of runes, mantras, and clues."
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

        case .keywords:
            if model.filteredWords.isEmpty {
                emptyState(
                    icon: "key",
                    title: model.knownWords.isEmpty ? "No Discovered Keywords" : "No Matching Keywords",
                    subtitle: "Keywords you encounter in dialogue appear here without spoiling anything you haven't heard yet."
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(model.filteredWords) { item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(item.word.capitalized)
                                    .font(.callout.weight(.semibold))
                                Spacer()
                                Text(item.source)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color(nsColor: .controlBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                    }
                    .padding(10)
                }
            }

        case .party:
            UltimatumPartyStateView(model: UltimatumUiStateModel.shared)
        }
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
            Text("Click game or press ⌘G to play")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Focus Game") {
                searchFocused = false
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
        case .journal: return "Journal"
        case .notes: return "Notes"
        case .keywords: return "Words"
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
