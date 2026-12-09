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

/// Condensed, scannable book-style Quest Overview for the right side panel.
/// Selecting any Virtue, Lead, Relic, or chapter button opens the full reading
/// folio in the unified Companion Tome window — no cramped accordions.
struct UltimatumCodexView: View {
    @ObservedObject var model: UltimatumJournalModel
    @State private var showCompletedLeads: Bool = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [BookTheme.parchmentBase, BookTheme.parchmentEdge.opacity(0.85)],
                startPoint: .top,
                endPoint: .bottom
            )

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    tomeLauncherCard

                    if !model.visitedCastleBritannia {
                        prefaceNoticeCard
                    }

                    let openLeads = model.codexLeads.filter { !$0.completed }
                    let doneLeads = model.codexLeads.filter { $0.completed }
                    if !model.codexLeads.isEmpty {
                        activeLeadsSection(open: openLeads, completed: doneLeads)
                    }

                    virtuesLedgerSection
                    greatQuestSection
                    artifactsSection
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
        .environment(\.colorScheme, .light)
    }

    // MARK: - Companion Tome Quick Launcher

    private var tomeLauncherCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(BookTheme.goldBright)
                VStack(alignment: .leading, spacing: 1) {
                    Text("COMPANION TOME")
                        .font(BookFont.printTitle(11.5))
                        .tracking(1.0)
                        .foregroundStyle(BookTheme.goldBright)
                    Text("History, Gazetteer, Chronicle & Grimoire")
                        .font(BookFont.printItalic(10.5))
                        .foregroundStyle(BookTheme.goldMuted)
                }
                Spacer()
                Button {
                    UltimatumTomeModel.shared.openQuestOverview()
                } label: {
                    Text("Open (⌘K)")
                        .font(BookFont.magic(10, weight: .semibold))
                        .foregroundStyle(BookTheme.magicSurface)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 4)
                        .background(BookTheme.goldBright)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 5) {
                tomeShortcutChip("Britannia", icon: "building.columns") {
                    if !model.locationSummary.isEmpty {
                        UltimatumTomeModel.shared.openPlace(matching: model.locationSummary)
                    } else {
                        UltimatumTomeModel.shared.selectChapter(.britannia)
                        zu4_macos_open_tome()
                    }
                }
                tomeShortcutChip("Chronicle", icon: "text.book.closed") {
                    UltimatumTomeModel.shared.openChronicle()
                }
                tomeShortcutChip("Notes", icon: "pencil.line") {
                    UltimatumTomeModel.shared.openFieldNotes()
                }
                tomeShortcutChip("Grimoire", icon: "sparkles") {
                    UltimatumTomeModel.shared.openGrimoire()
                }
            }
        }
        .padding(10)
        .background(
            LinearGradient(
                colors: [BookTheme.leatherMid, BookTheme.leatherDark],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(BookTheme.goldMuted.opacity(0.65), lineWidth: 0.9)
        )
    }

    private func tomeShortcutChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 9))
                Text(title)
                    .font(BookFont.magic(9.8, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(BookTheme.goldBright.opacity(0.92))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(BookTheme.leatherLight.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(BookTheme.goldMuted.opacity(0.32), lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Compact Preface Callout (Until Castle Britannia Visited)

    private var prefaceNoticeCard: some View {
        Button {
            UltimatumTomeModel.shared.openQuestPreface()
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "compass.drawing")
                    .font(.system(size: 13))
                    .foregroundStyle(BookTheme.crimsonSeal)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("First Step: Visit Castle Britannia")
                        .font(BookFont.printTitle(14))
                        .foregroundStyle(BookTheme.inkDark)
                    Text("Seek Lord British and Hawkwind the Seer west of Britain. Click to read the Adventurer's Preface.")
                        .font(BookFont.printItalic(11.5))
                        .foregroundStyle(BookTheme.inkMid)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.right")
                    .font(.system(size: 10))
                    .foregroundStyle(BookTheme.inkFaint)
                    .padding(.top, 3)
            }
            .padding(10)
            .background(BookTheme.parchmentCard.opacity(0.84))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(BookTheme.inkRule.opacity(0.9), lineWidth: 0.85)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Active Leads (Handwritten Cobalt Reminders)

    private func activeLeadsSection(open: [CodexLeadItem], completed: [CodexLeadItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionHeader("Active Leads", count: open.count)
                Spacer()
                if !completed.isEmpty {
                    Button(showCompletedLeads ? "hide done" : "show done (\(completed.count))") {
                        showCompletedLeads.toggle()
                    }
                    .buttonStyle(.plain)
                    .font(BookFont.hand(12.5))
                    .foregroundStyle(BookTheme.handInkSoft)
                }
            }

            if open.isEmpty && !showCompletedLeads {
                Text("All noted referrals followed up.")
                    .font(BookFont.hand(13.5))
                    .foregroundStyle(BookTheme.handInkSoft)
                    .padding(.leading, 8)
            } else {
                ForEach(open) { lead in
                    leadRow(lead)
                }
                if showCompletedLeads {
                    ForEach(completed) { lead in
                        leadRow(lead)
                    }
                }
            }
        }
    }

    private func leadRow(_ lead: CodexLeadItem) -> some View {
        Button {
            if !lead.fromPlace.isEmpty {
                UltimatumTomeModel.shared.openPlace(matching: lead.fromPlace)
            } else {
                UltimatumTomeModel.shared.openQuestOverview()
            }
        } label: {
            HStack(alignment: .top, spacing: 6) {
                Text(lead.completed ? "✓" : "→")
                    .font(BookFont.hand(14))
                    .foregroundStyle(lead.completed ? BookTheme.sageInk : BookTheme.handInk)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text("Ask \(lead.targetName)" + (lead.topic.isEmpty ? "" : " about \(lead.topic.capitalized)"))
                        .font(BookFont.hand(14))
                        .strikethrough(lead.completed, color: BookTheme.handInkSoft)
                        .foregroundStyle(lead.completed ? BookTheme.handInkSoft : BookTheme.handInk)
                    if !lead.fromSpeaker.isEmpty || !lead.fromPlace.isEmpty {
                        Text("— \([lead.fromSpeaker, lead.fromPlace].filter { !$0.isEmpty }.joined(separator: ", "))")
                            .font(BookFont.hand(11.5))
                            .foregroundStyle(BookTheme.inkFaint)
                    }
                }
                Spacer(minLength: 4)
            }
            .padding(.leading, 9)
            .padding(.vertical, 4)
            .padding(.trailing, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(lead.completed ? BookTheme.sageInk.opacity(0.45) : BookTheme.handInk.opacity(0.5))
                    .frame(width: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Condensed Eight Virtues Ledger (Every Row Opens Its Town Folio)

    private var virtuesLedgerSection: some View {
        let avatars = model.codexVirtues.filter(\.isAvatar).count
        let runes = model.codexVirtues.filter(\.hasRune).count
        let mantras = model.codexVirtues.filter { !$0.mantra.isEmpty }.count

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                sectionHeader("The Eight Virtues", count: nil)
                Spacer()
                Text("\(mantras)/8 M · \(runes)/8 R · \(avatars)/8 A")
                    .font(BookFont.magicMono(9.5, weight: .medium))
                    .foregroundStyle(BookTheme.inkFaint)
            }

            VStack(spacing: 0) {
                ForEach(Array(model.codexVirtues.enumerated()), id: \.element.id) { idx, v in
                    Button {
                        UltimatumTomeModel.shared.openVirtue(v.id)
                    } label: {
                        HStack(spacing: 6) {
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(v.name)
                                        .font(BookFont.printTitle(14.5))
                                        .foregroundStyle(BookTheme.inkDark)
                                    if v.isAvatar {
                                        HStack(spacing: 2.5) {
                                            Image(systemName: "crown.fill")
                                                .font(.system(size: 8))
                                            Text("Avatar")
                                                .font(BookFont.magic(8.5, weight: .bold))
                                        }
                                        .foregroundStyle(BookTheme.goldBright)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 1.5)
                                        .background(BookTheme.magicSurface)
                                        .clipShape(Capsule())
                                    } else if v.readyForShrine {
                                        Text("Shrine Ready")
                                            .font(BookFont.magic(8.5, weight: .bold))
                                            .foregroundStyle(BookTheme.goldBright)
                                            .padding(.horizontal, 5.5)
                                            .padding(.vertical, 1.5)
                                            .background(BookTheme.magicSurface)
                                            .clipShape(Capsule())
                                    }
                                }

                                HStack(spacing: 4) {
                                    Text(v.town)
                                        .font(BookFont.printItalic(11))
                                        .foregroundStyle(BookTheme.inkFaint)
                                    if !v.companion.isEmpty {
                                        Text("·").foregroundStyle(BookTheme.inkFaint)
                                        Text(v.companion)
                                            .font(BookFont.hand(12.5))
                                            .foregroundStyle(BookTheme.handInk)
                                    }
                                }
                            }

                            Spacer(minLength: 4)

                            if !v.mantra.isEmpty {
                                Text(v.mantra)
                                    .font(BookFont.hand(14))
                                    .foregroundStyle(BookTheme.handInk)
                                    .rotationEffect(.degrees(-1.4))
                                    .padding(.horizontal, 3)
                            }

                            statusPill("R", active: v.hasRune, activeColor: BookTheme.magicTeal, help: "Rune of \(v.name)")
                            statusPill("S", active: v.hasStone, activeColor: BookTheme.goldBright, help: v.stoneName.isEmpty ? "Virtue Stone" : "\(v.stoneName) Stone")

                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(BookTheme.inkFaint.opacity(0.7))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Open \(v.town) & \(v.name) Folio in the Companion Tome")

                    if idx < model.codexVirtues.count - 1 {
                        Rectangle().fill(BookTheme.inkRule.opacity(0.6)).frame(height: 0.7)
                    }
                }
            }
            .background(BookTheme.parchmentCard.opacity(0.84))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(BookTheme.inkRule.opacity(0.85), lineWidth: 0.8)
            )
        }
    }

    // MARK: - Great Quest & Artifacts Condensed Lists

    private var greatQuestSection: some View {
        let items = model.codexQuestItems.filter { $0.group == "Great Quest" && $0.discovered }
        return VStack(alignment: .leading, spacing: 6) {
            sectionHeader("The Great Quest", count: items.isEmpty ? nil : items.count)
            if items.isEmpty {
                Text("Speak with Lord British and sages across Britannia — major relics will be chronicled here.")
                    .font(BookFont.printItalic(12))
                    .foregroundStyle(BookTheme.inkMid)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BookTheme.parchmentCard.opacity(0.65))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BookTheme.inkRule.opacity(0.7), lineWidth: 0.7)
                    )
            } else {
                compactQuestList(items)
            }
        }
    }

    private var artifactsSection: some View {
        let discoveredItems = model.codexQuestItems.filter { $0.group != "Great Quest" && $0.discovered }
        return Group {
            if !discoveredItems.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    sectionHeader("Reagents & Artifacts", count: discoveredItems.count)
                    compactQuestList(discoveredItems)
                }
            }
        }
    }

    private func compactQuestList(_ items: [CodexQuestItem]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                Button {
                    UltimatumTomeModel.shared.openQuestRelic(item)
                } label: {
                    HStack(spacing: 6) {
                        Text(item.completed ? "✓" : "❖")
                            .font(item.completed ? BookFont.hand(13.5) : .system(size: 9.5))
                            .foregroundStyle(item.completed ? BookTheme.sageInk : BookTheme.crimsonSeal)

                        Text(item.title)
                            .font(BookFont.printTitle(14))
                            .foregroundStyle(BookTheme.inkDark)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if !item.detail.isEmpty {
                            Text(item.detail)
                                .font(BookFont.hand(13))
                                .foregroundStyle(BookTheme.handInk)
                        } else {
                            Text(item.status)
                                .font(BookFont.magic(9.2, weight: .semibold))
                                .foregroundStyle(item.completed ? BookTheme.magicEmerald : BookTheme.inkMid)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(item.completed ? BookTheme.magicSurface : BookTheme.parchmentEdge.opacity(0.7))
                                .clipShape(Capsule())
                        }

                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(BookTheme.inkFaint.opacity(0.7))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open \(item.title) in the Companion Tome")

                if idx < items.count - 1 {
                    Rectangle().fill(BookTheme.inkRule.opacity(0.6)).frame(height: 0.7)
                }
            }
        }
        .background(BookTheme.parchmentCard.opacity(0.84))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BookTheme.inkRule.opacity(0.85), lineWidth: 0.8)
        )
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String, count: Int?) -> some View {
        Text(count != nil ? "\(title.uppercased()) (\(count!))" : title.uppercased())
            .font(BookFont.printSemiBold(10))
            .tracking(1.1)
            .foregroundStyle(BookTheme.crimsonSeal)
            .padding(.top, 2)
    }

    private func statusPill(_ letter: String, active: Bool, activeColor: Color, help: String) -> some View {
        Text(letter)
            .font(BookFont.magicMono(9.5, weight: .bold))
            .frame(width: 17, height: 17)
            .background(active ? BookTheme.magicSurface : BookTheme.parchmentEdge.opacity(0.6))
            .foregroundStyle(active ? activeColor : BookTheme.inkFaint.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 3.5))
            .overlay(
                RoundedRectangle(cornerRadius: 3.5)
                    .stroke(active ? activeColor.opacity(0.5) : BookTheme.inkRule.opacity(0.6), lineWidth: 0.7)
            )
            .help(help + (active ? " (Found)" : " (Not yet found)"))
    }
}
