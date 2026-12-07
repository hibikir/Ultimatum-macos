import Foundation
import SwiftUI

struct CodexClueItem: Identifiable, Equatable {
    var id: String { "\(category)::\(speaker)::\(text)" }
    let category: String
    let speaker: String
    let place: String
    let text: String
}

struct CodexDeedItem: Identifiable, Equatable {
    var id: String { "\(isPositive)::\(text)" }
    let isPositive: Bool
    let text: String
}

struct CodexVirtueItem: Identifiable, Equatable {
    let id: Int
    let name: String
    let town: String
    let companion: String
    let stoneName: String
    let mantra: String
    let mantraSource: String
    let hawkwindNote: String
    let readyForShrine: Bool
    let hasRune: Bool
    let hasStone: Bool
    let isAvatar: Bool
    let hasCompanion: Bool
    let clues: [CodexClueItem]
    let deeds: [CodexDeedItem]
}

struct CodexQuestItem: Identifiable, Equatable {
    let id: Int
    let title: String
    let group: String
    let status: String
    let detail: String
    let discovered: Bool
    let completed: Bool
    let clues: [CodexClueItem]
}

struct CodexLeadItem: Identifiable, Equatable {
    var id: String { "\(targetName)::\(topic)::\(fromSpeaker)" }
    let targetName: String
    let topic: String
    let fromSpeaker: String
    let fromPlace: String
    let text: String
    let completed: Bool
}

struct CodexAskTopicItem: Identifiable, Equatable {
    var id: String { keyword }
    let keyword: String
    let title: String
    let group: String
}

struct UltimatumCodexView: View {
    @ObservedObject var model: UltimatumJournalModel
    @State private var guideExpanded: Bool = true
    @State private var didAutoCollapseGuide: Bool = false
    @State private var showCompletedLeads: Bool = false
    @State private var expandedVirtues: Set<Int> = []
    @State private var expandedQuests: Set<Int> = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                adventurerGuideCard

                let openLeads = model.codexLeads.filter { !$0.completed }
                let doneLeads = model.codexLeads.filter { $0.completed }
                if !model.codexLeads.isEmpty {
                    activeLeadsSection(open: openLeads, completed: doneLeads)
                }

                virtuesSection
                greatQuestSection
                loreAndReagentsSection
            }
            .padding(10)
        }
        .onAppear {
            if !didAutoCollapseGuide && (model.visitedCastleBritannia || model.passages.count >= 6) {
                guideExpanded = false
                didAutoCollapseGuide = true
            }
        }
        .onChange(of: model.visitedCastleBritannia) { _, visited in
            if visited && !didAutoCollapseGuide {
                guideExpanded = false
                didAutoCollapseGuide = true
            }
        }
    }

    // MARK: - New Player Adventurer's Guide (Zero Spoilers)

    private var adventurerGuideCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    guideExpanded.toggle()
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "compass.drawing")
                        .foregroundStyle(.tint)
                    Text("Adventurer's Guide")
                        .font(.subheadline.weight(.semibold))
                    if model.visitedCastleBritannia {
                        Text("Castle Visited ✓")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.18))
                            .foregroundStyle(.green)
                            .clipShape(Capsule())
                    }
                    Spacer()
                    Image(systemName: guideExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if guideExpanded {
                VStack(alignment: .leading, spacing: 7) {
                    guideBullet(
                        icon: model.visitedCastleBritannia ? "checkmark.circle.fill" : "crown.fill",
                        tint: model.visitedCastleBritannia ? .green : .yellow,
                        title: "1. Visit Castle Britannia",
                        body: "Head to Lord British's castle (just northwest of Britain). Speak to Lord British for your quest and free healing, and visit Hawkwind the Seer inside to check your standing in each Virtue."
                    )
                    guideBullet(
                        icon: "sparkles",
                        tint: .accentColor,
                        title: "2. Master the Eight Virtues & Companions",
                        body: "Each Virtue has a home town, a hidden Rune, a Mantra to learn from townsfolk, a Shrine, and a Stone. The other seven Virtue towns each have a hero of that class who can Join your party (1 party slot per Avatar level, up to 8)."
                    )
                    guideBullet(
                        icon: "wand.and.stars",
                        tint: .purple,
                        title: "3. Magic, Moongates & Exploring",
                        body: "Mix (M) reagents into spell mixtures before you Cast (C). Blue Moongates open based on Trammel (where they appear) and Felucca (where they lead). Talk (T) to townsfolk and follow clues they mention."
                    )
                    HStack(spacing: 6) {
                        Button {
                            zu4_macos_toggle_atlas()
                        } label: {
                            Label("Britannia Atlas (⌘M)", systemImage: "map")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            zu4_macos_toggle_spellbook()
                        } label: {
                            Label("Spellbook (⌘B)", systemImage: "book.pages")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.top, 2)
                }
                .padding(.top, 2)
            }
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor.opacity(0.22), lineWidth: 1)
        )
    }

    private func guideBullet(icon: String, tint: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(tint)
                .frame(width: 14)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Active Leads

    private func activeLeadsSection(open: [CodexLeadItem], completed: [CodexLeadItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionHeader("Active Leads", count: open.count, icon: "arrow.triangle.turn.up.right.diamond")
                Spacer()
                if !completed.isEmpty {
                    Button(showCompletedLeads ? "Hide Done" : "Show Done (\(completed.count))") {
                        showCompletedLeads.toggle()
                    }
                    .buttonStyle(.plain)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }

            if open.isEmpty && !showCompletedLeads {
                Text("All noted referrals followed up.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            } else {
                ForEach(open) { lead in
                    leadCard(lead)
                }
                if showCompletedLeads {
                    ForEach(completed) { lead in
                        leadCard(lead)
                    }
                }
            }
        }
    }

    private func leadCard(_ lead: CodexLeadItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: lead.completed ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.caption)
                    .foregroundStyle(lead.completed ? .green : .orange)
                Text("Ask \(lead.targetName)" + (lead.topic.isEmpty ? "" : " about \(lead.topic.capitalized)"))
                    .font(.caption.weight(.semibold))
                    .strikethrough(lead.completed, color: .secondary)
                    .foregroundStyle(lead.completed ? .secondary : .primary)
                Spacer()
            }
            Text("“\(lead.text)”")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !lead.fromSpeaker.isEmpty || !lead.fromPlace.isEmpty {
                Text("From \([lead.fromSpeaker, lead.fromPlace].filter { !$0.isEmpty }.joined(separator: " · "))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(8)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 7))
    }

    // MARK: - The Eight Virtues

    private var virtuesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            let avatars = model.codexVirtues.filter { $0.isAvatar }.count
            let runes = model.codexVirtues.filter { $0.hasRune }.count
            let mantras = model.codexVirtues.filter { !$0.mantra.isEmpty }.count
            HStack {
                sectionHeader("The Eight Virtues", count: nil, icon: "seal")
                Spacer()
                Text("\(mantras)/8 Mantras · \(runes)/8 Runes · \(avatars)/8 Avatar")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            ForEach(model.codexVirtues) { v in
                virtueCard(v)
            }
        }
    }

    private func virtueCard(_ v: CodexVirtueItem) -> some View {
        let isExpanded = expandedVirtues.contains(v.id)
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.14)) {
                    if isExpanded { expandedVirtues.remove(v.id) }
                    else { expandedVirtues.insert(v.id) }
                }
            } label: {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(v.name)
                                .font(.callout.weight(.semibold))
                            if v.isAvatar {
                                Image(systemName: "crown.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.yellow)
                            } else if v.readyForShrine {
                                Text("Shrine Ready")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.yellow.opacity(0.22))
                                    .foregroundStyle(.yellow)
                                    .clipShape(Capsule())
                            }
                        }
                        Text(v.companion.isEmpty ? v.town : "\(v.town) · \(v.companion)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)

                    if !v.mantra.isEmpty {
                        Text(v.mantra)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.yellow.opacity(0.20))
                            .foregroundStyle(.yellow)
                            .clipShape(Capsule())
                    }

                    statusPill("R", active: v.hasRune, tint: .cyan, help: "Rune of \(v.name)")
                    statusPill("S", active: v.hasStone, tint: .purple, help: v.stoneName.isEmpty ? "Virtue Stone" : "\(v.stoneName) Stone")
                    if !v.clues.isEmpty {
                        Text("\(v.clues.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider().opacity(0.5)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        factChip("Mantra", value: v.mantra.isEmpty ? "Unknown" : v.mantra, active: !v.mantra.isEmpty)
                        factChip("Rune", value: v.hasRune ? "Found" : "Not found", active: v.hasRune)
                        factChip(v.stoneName.isEmpty ? "Stone" : "\(v.stoneName) Stone",
                                 value: v.hasStone ? "Found" : "Not found", active: v.hasStone)
                    }
                    HStack(spacing: 8) {
                        let compText: String = {
                            if v.companion.isEmpty { return "Not yet met" }
                            if v.companion.hasSuffix("(You)") { return v.companion }
                            return v.hasCompanion ? "\(v.companion) (Joined)" : v.companion
                        }()
                        factChip("Companion", value: compText, active: v.hasCompanion)
                        factChip("Shrine", value: v.isAvatar ? "Avatar ✓" : "Seeking", active: v.isAvatar)
                    }

                    if !v.hawkwindNote.isEmpty {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "eye.fill")
                                .font(.caption2)
                                .foregroundStyle(v.readyForShrine ? .yellow : .cyan)
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Hawkwind")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(v.readyForShrine ? .yellow : .cyan)
                                Text(v.hawkwindNote)
                                    .font(.caption)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background((v.readyForShrine ? Color.yellow : Color.cyan).opacity(0.09))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }

                    if !v.deeds.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Deeds Learned")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                            ForEach(v.deeds) { deed in
                                HStack(alignment: .top, spacing: 5) {
                                    Text(deed.isPositive ? "+" : "−")
                                        .font(.caption.monospaced().weight(.bold))
                                        .foregroundStyle(deed.isPositive ? .green : .orange)
                                        .frame(width: 10)
                                    Text(deed.text)
                                        .font(.caption)
                                        .foregroundStyle(.primary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .windowBackgroundColor).opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }

                    if v.clues.isEmpty {
                        Text("No clues heard yet — speak to townsfolk in \(v.town) about \(v.name.lowercased()), runes, mantras, and shrines.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 2)
                    } else {
                        ForEach(v.clues) { clue in
                            clueRow(clue)
                        }
                    }
                }
            }
        }
        .padding(9)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Great Quest & World Lore

    private var greatQuestSection: some View {
        let items = model.codexQuestItems.filter { $0.group == "Great Quest" && $0.discovered }
        return VStack(alignment: .leading, spacing: 6) {
            sectionHeader("The Great Quest", count: items.isEmpty ? nil : items.count, icon: "book.closed.fill")
            if items.isEmpty {
                Text("Speak with Lord British and explore Britannia — major quest relics and mysteries will appear here as you learn of them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                ForEach(items) { item in
                    questItemCard(item)
                }
            }
        }
    }

    private var loreAndReagentsSection: some View {
        let discoveredItems = model.codexQuestItems.filter { $0.group != "Great Quest" && $0.discovered }
        return Group {
            if !discoveredItems.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    sectionHeader("Reagents & Artifacts", count: discoveredItems.count, icon: "leaf")
                    ForEach(discoveredItems) { item in
                        questItemCard(item)
                    }
                }
            }
        }
    }

    private func questItemCard(_ item: CodexQuestItem) -> some View {
        let isExpanded = expandedQuests.contains(item.id)
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.14)) {
                    if isExpanded { expandedQuests.remove(item.id) }
                    else { expandedQuests.insert(item.id) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: item.completed ? "checkmark.circle.fill" : (item.discovered ? "sparkle" : "questionmark.circle"))
                        .font(.caption)
                        .foregroundStyle(item.completed ? .green : (item.discovered ? .yellow : .secondary))
                    Text(item.title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(item.discovered ? .primary : .secondary)
                    Spacer(minLength: 4)
                    if !item.detail.isEmpty {
                        Text(item.detail)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.18))
                            .foregroundStyle(.tint)
                            .clipShape(Capsule())
                    } else {
                        Text(item.status)
                            .font(.caption2)
                            .foregroundStyle(item.completed ? .green : .secondary)
                    }
                    if !item.clues.isEmpty {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                if item.clues.isEmpty {
                    Text("No clues recorded yet.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                } else {
                    Divider().opacity(0.5)
                    ForEach(item.clues) { clue in
                        clueRow(clue)
                    }
                }
            }
        }
        .padding(9)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String, count: Int?, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(count != nil ? "\(title) (\(count!))" : title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
        }
        .padding(.top, 4)
    }

    private func statusPill(_ letter: String, active: Bool, tint: Color, help: String) -> some View {
        Text(letter)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .frame(width: 16, height: 16)
            .background(active ? tint.opacity(0.24) : Color.secondary.opacity(0.12))
            .foregroundStyle(active ? tint : .secondary.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .help(help + (active ? " (Found)" : " (Not yet found)"))
    }

    private func factChip(_ label: String, value: String, active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(active ? .primary : .secondary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 5))
    }

    private func clueRow(_ clue: CodexClueItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(clue.category)
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.accentColor.opacity(0.16))
                    .foregroundStyle(.tint)
                    .clipShape(Capsule())
                Text([clue.speaker, clue.place].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(clue.text)
                .font(.caption)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}
