import AppKit
import Combine
import Foundation
import SwiftUI

// MARK: - Unified Companion Tome Navigation Model

enum TomeChapter: String, CaseIterable, Identifiable {
    case quest = "Quest"
    case britannia = "Britannia"
    case chronicle = "Chronicle"
    case grimoire = "Grimoire"
    case herbarium = "Herbarium"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .quest: return "compass.drawing"
        case .britannia: return "building.columns"
        case .chronicle: return "text.book.closed"
        case .grimoire: return "sparkles"
        case .herbarium: return "leaf.fill"
        }
    }

    var isMagicVolume: Bool {
        self == .grimoire || self == .herbarium
    }
}

enum QuestFolioTarget: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case greatQuest = "The Great Quest"
    case artifacts = "Artifacts & Rare Lore"
    case merchants = "Merchants & Wares"
    case preface = "Adventurer's Preface"

    var id: String { rawValue }
}

enum ChronicleTarget: Hashable {
    case allPassages
    case fieldNotes
    case person(id: String)
}

struct GazetteerPlace: Identifiable, Equatable {
    enum Category: String {
        case keeps = "Castles & Keeps"
        case virtueTowns = "The Eight Virtue Towns"
        case villages = "Villages & Havens"
        case discovered = "Discovered Lands"
    }

    let id: String
    let name: String
    let epithet: String
    let category: Category
    let folioNumeral: String
    let matchNames: [String] // lowercase exact place strings from TopicJournal
    let virtueIndex: Int?
    let printedProse: String
    let isDiscoveredOnly: Bool
}

enum BritanniaGazetteer {
    static let printedPlaces: [GazetteerPlace] = [
        // Castles & Keeps
        GazetteerPlace(
            id: "castle_britannia",
            name: "Castle Britannia",
            epithet: "Seat of Lord British & the Seer Hawkwind",
            category: .keeps,
            folioNumeral: "I",
            matchNames: ["britannia", "castle britannia"],
            virtueIndex: nil,
            printedProse: "At the heart of the realm, across a broad stone causeway west of Britannia Bay, rise the twin towers of Castle Britannia. Within its upper throne hall Lord British welcomes seekers of the Avatar with counsel and healing, while below in his quiet chamber Hawkwind the Seer weighs a traveler's standing in each of the Eight Virtues.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "lycaeum",
            name: "The Lycaeum",
            epithet: "Citadel of Truth upon Verity Isle",
            category: .keeps,
            folioNumeral: "II",
            matchNames: ["lycaeum", "the lycaeum"],
            virtueIndex: nil,
            printedProse: "Upon the northern reaches of Verity Isle stands the Lycaeum, sanctuary of scholars, scribes, and astronomers devoted to the Principle of Truth. Its great library preserves ancient histories of the realm, and high in its tower an observatory watches the twin moons and distant shores.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "empath_abbey",
            name: "Empath Abbey",
            epithet: "Sanctuary of Love in the Deep Forest",
            category: .keeps,
            folioNumeral: "III",
            matchNames: ["empath abbey", "empath"],
            virtueIndex: nil,
            printedProse: "Sheltered among the ancient boughs of the northwestern woods lies Empath Abbey, stronghold of the Principle of Love. Monks and vintners tend its quiet cloisters and vineyards, offering solace to weary travelers far from the tumult of war.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "serpents_hold",
            name: "Serpent's Hold",
            epithet: "Southern Bastion of Courage",
            category: .keeps,
            folioNumeral: "IV",
            matchNames: ["serpents hold", "serpent's hold"],
            virtueIndex: nil,
            printedProse: "Guarding the southern sea upon a rocky isle stands Serpent's Hold, fortress of knights and defenders sworn to the Principle of Courage. Its barracks ring with steel and martial lore, and seasoned warriors gather here to speak of arms, valor, and peril at sea.",
            isDiscoveredOnly: false
        ),

        // The Eight Virtue Towns
        GazetteerPlace(
            id: "moonglow",
            name: "Moonglow",
            epithet: "Town of Mages · Seat of Honesty",
            category: .virtueTowns,
            folioNumeral: "V",
            matchNames: ["moonglow"],
            virtueIndex: 0,
            printedProse: "Set upon southern Verity Isle where the first Moongate shimmers beneath a new moon, Moonglow is the home of Britannia's mages and students of Honesty. Herb shops and scholarly halls line its quiet lanes, and wise townsfolk weigh every word with care.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "britain",
            name: "Britain",
            epithet: "Town of Bards · Seat of Compassion",
            category: .virtueTowns,
            folioNumeral: "VI",
            matchNames: ["britain"],
            virtueIndex: 1,
            printedProse: "Just west of Castle Britannia, where river meets bay, lies the lively town of Britain—haven of bards, merchants, and open-hearted citizens devoted to Compassion. Music drifts from its taverns and street corners, and travelers of every calling pass through its gates.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "jhelom",
            name: "Jhelom",
            epithet: "Bastion of Fighters · Seat of Valor",
            category: .virtueTowns,
            folioNumeral: "VII",
            matchNames: ["jhelom"],
            virtueIndex: 2,
            printedProse: "Among the Valorian Isles of the southwest stands Jhelom, walled stronghold of fighters and champions of Valor. Armory, tavern, and healer's hall stand side by side, for those who test their mettle here prize courage above comfort.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "yew",
            name: "Yew",
            epithet: "Grove of Druids · Seat of Justice",
            category: .virtueTowns,
            folioNumeral: "VIII",
            matchNames: ["yew"],
            virtueIndex: 3,
            printedProse: "Deep within the northern forest, beneath towering trunks and shadowed paths, rests the woodland town of Yew. Here the Druids keep the High Court of Justice, weighing truth and mercy alike within chambers ringed by living trees.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "minoc",
            name: "Minoc",
            epithet: "Town of Tinkers · Seat of Sacrifice",
            category: .virtueTowns,
            folioNumeral: "IX",
            matchNames: ["minoc"],
            virtueIndex: 4,
            printedProse: "Upon the shores of Lost Hope Bay in the rugged northeast lies Minoc, city of tinkers, smiths, and artisans who honor Sacrifice. Forge smoke curls over its workshops, where craftspeople labor not merely for coin, but for the strength of the whole realm.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "trinsic",
            name: "Trinsic",
            epithet: "Walled City of Paladins · Seat of Honor",
            category: .virtueTowns,
            folioNumeral: "X",
            matchNames: ["trinsic"],
            virtueIndex: 5,
            printedProse: "Beside the southern waters of the Cape of Heroes rise the stout stone walls of Trinsic, stronghold of paladins sworn to Honor. Orderly streets, watchful guards, and proud halls mark a city where one's word is held as sacred as steel.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "skara_brae",
            name: "Skara Brae",
            epithet: "Isle of Rangers · Seat of Spirituality",
            category: .virtueTowns,
            folioNumeral: "XI",
            matchNames: ["skara brae", "skara"],
            virtueIndex: 6,
            printedProse: "Off the western coast upon a misty isle lies Skara Brae, quiet refuge of rangers and seekers of Spirituality. Cut off from the mainland save by vessel or Moongate, its inhabitants turn their gaze inward toward the unity of Truth, Love, and Courage.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "magincia",
            name: "Magincia",
            epithet: "Ruined Isle · Seat of Humility",
            category: .virtueTowns,
            folioNumeral: "XII",
            matchNames: ["magincia"],
            virtueIndex: 7,
            printedProse: "Once the proudest marble jewel of the eastern seas, Magincia was laid waste when arrogance called down ruin upon its towers. Today ghosts and humble shepherds wander its broken stones—a stark testament to the enduring necessity of Humility.",
            isDiscoveredOnly: false
        ),

        // Villages & Havens
        GazetteerPlace(
            id: "paws",
            name: "Paws",
            epithet: "Crossroads Village South of Britain",
            category: .villages,
            folioNumeral: "XIII",
            matchNames: ["paws"],
            virtueIndex: nil,
            printedProse: "South of Britain along the coastal road sits the modest farming village of Paws. Stables, market stalls, and humble cottages serve wayfarers bound for the southern cape, and quiet folk here sometimes keep secrets overlooked in grander cities.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "buccaneers_den",
            name: "Buccaneer's Den",
            epithet: "Seafarers' & Rogues' Haven",
            category: .villages,
            folioNumeral: "XIV",
            matchNames: ["buccaneers den", "buccaneer's den"],
            virtueIndex: nil,
            printedProse: "Tucked upon an island in the central sea lies Buccaneer's Den, a rough port favored by privateers, smugglers, and guild merchants who sell rare wares not found on honest shelves. Keep a hand on your purse, yet listen closely in its tavern.",
            isDiscoveredOnly: false
        ),
        GazetteerPlace(
            id: "vesper",
            name: "Vesper",
            epithet: "Oasis Village of the Eastern Drylands",
            category: .villages,
            folioNumeral: "XV",
            matchNames: ["vesper"],
            virtueIndex: nil,
            printedProse: "Bordering the arid sands of the northeast stands Vesper, an oasis settlement of timber bridges, guild halls, and desert wayfarers. Travelers bound for distant shores or dryland mysteries often pause here to trade rumor and supply.",
            isDiscoveredOnly: false
        )
    ]

    static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "’", with: "")
    }

    static func allPlaces(including passages: [JournalPassageItem]) -> [GazetteerPlace] {
        var result = printedPlaces
        var knownKeys = Set<String>()
        for place in printedPlaces {
            for m in place.matchNames {
                knownKeys.insert(normalized(m))
            }
        }

        var extraOrder: [String] = []
        var extraDisplay: [String: String] = [:]
        for p in passages {
            let trimmed = p.place.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = normalized(trimmed)
            if !knownKeys.contains(key) && extraDisplay[key] == nil {
                extraOrder.append(key)
                extraDisplay[key] = trimmed
            }
        }

        for (idx, key) in extraOrder.sorted().enumerated() {
            let display = extraDisplay[key] ?? key.capitalized
            result.append(GazetteerPlace(
                id: "discovered_\(key)",
                name: display,
                epithet: "Recorded During Your Travels",
                category: .discovered,
                folioNumeral: tomeRomanNumeral(printedPlaces.count + idx + 1),
                matchNames: [key],
                virtueIndex: nil,
                printedProse: "",
                isDiscoveredOnly: true
            ))
        }
        return result
    }

    static func placeId(matching rawName: String, passages: [JournalPassageItem]) -> String? {
        let needle = normalized(rawName)
        guard !needle.isEmpty else { return nil }
        let all = allPlaces(including: passages)
        if let exact = all.first(where: { place in
            place.matchNames.contains(where: { normalized($0) == needle }) || normalized(place.name) == needle
        }) {
            return exact.id
        }
        // Handle "Magincia/Vesper" or "Castle Britannia (Floor 2)"
        if needle.contains("castle britannia") {
            return "castle_britannia"
        }
        if let partial = all.first(where: { place in
            place.matchNames.contains(where: { needle.contains(normalized($0)) && normalized($0).count >= 4 })
        }) {
            return partial.id
        }
        return nil
    }
}

func tomeRomanNumeral(_ n: Int) -> String {
    let table: [(Int, String)] = [
        (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")
    ]
    var rem = max(1, n)
    var out = ""
    for (val, sym) in table {
        while rem >= val {
            out += sym
            rem -= val
        }
    }
    return out
}

enum DeskVolume: String, CaseIterable, Identifiable {
    case history = "History"
    case mystic = "Mystic"
    case notebook = "Notebook"

    var id: String { rawValue }
}

@MainActor
final class UltimatumTomeModel: ObservableObject {
    static let shared = UltimatumTomeModel()

    @Published var chapter: TomeChapter = .quest
    @Published var lastHistoryChapter: TomeChapter = .quest
    @Published var lastHistoryBookChapter: TomeChapter = .quest
    @Published var lastMysticBookChapter: TomeChapter = .grimoire

    // Quest chapter selection
    @Published var questFolio: QuestFolioTarget = .overview
    @Published var highlightedQuestItemId: Int? = nil

    // Britannia Gazetteer selection
    @Published var selectedPlaceId: String = "castle_britannia"
    @Published var showAllVoicesInPlace: Bool = false

    // Chronicle chapter selection
    @Published var chronicleTarget: ChronicleTarget = .allPassages
    @Published var chronicleFocusSearchTrigger: Int = 0

    // Book of Mystic Wisdom selection (shared with UltimatumGrimoireSpreadView)
    @Published var selectedSpellId: Int = 2
    @Published var selectedHerbId: Int = 0

    private init() {}

    var activeVolume: DeskVolume {
        switch chapter {
        case .quest, .britannia: return .history
        case .grimoire, .herbarium: return .mystic
        case .chronicle: return .notebook
        }
    }

    func selectVolume(_ vol: DeskVolume) {
        switch vol {
        case .history:
            selectChapter(lastHistoryBookChapter)
        case .mystic:
            selectChapter(lastMysticBookChapter)
        case .notebook:
            selectChapter(.chronicle)
        }
    }

    func selectChapter(_ next: TomeChapter) {
        chapter = next
        if !next.isMagicVolume {
            lastHistoryChapter = next
        }
        switch next {
        case .quest, .britannia:
            lastHistoryBookChapter = next
        case .grimoire, .herbarium:
            lastMysticBookChapter = next
        case .chronicle:
            break
        }
    }

    func openQuestOverview() {
        selectChapter(.quest)
        questFolio = .overview
        highlightedQuestItemId = nil
        zu4_macos_open_tome()
    }

    func openQuestRelic(_ item: CodexQuestItem) {
        selectChapter(.quest)
        questFolio = (item.group == "Great Quest") ? .greatQuest : .artifacts
        highlightedQuestItemId = item.id
        zu4_macos_open_tome()
    }

    func openQuestPreface() {
        selectChapter(.quest)
        questFolio = .preface
        zu4_macos_open_tome()
    }

    func openMerchants() {
        selectChapter(.quest)
        questFolio = .merchants
        highlightedQuestItemId = nil
        zu4_macos_open_tome()
    }

    func openVirtue(_ virtueId: Int) {
        if let place = BritanniaGazetteer.printedPlaces.first(where: { $0.virtueIndex == virtueId }) {
            selectedPlaceId = place.id
            selectChapter(.britannia)
            zu4_macos_open_tome()
        } else {
            openQuestOverview()
        }
    }

    func openPlace(matching name: String) {
        let passages = UltimatumJournalModel.shared.passages
        if let pid = BritanniaGazetteer.placeId(matching: name, passages: passages) {
            selectedPlaceId = pid
            selectChapter(.britannia)
        } else {
            selectChapter(.chronicle)
            chronicleTarget = .allPassages
            UltimatumJournalModel.shared.searchText = name
        }
        zu4_macos_open_tome()
    }

    func openChronicle(speaker: String? = nil, place: String? = nil, focusSearch: Bool = false) {
        let journal = UltimatumJournalModel.shared
        selectChapter(.chronicle)
        if let speaker, !speaker.isEmpty {
            let groupId = "\(place ?? "")::\(speaker)"
            journal.passageFilter = .all
            journal.searchText = ""
            if journal.groupedPassagesByPerson.contains(where: { $0.id == groupId }) {
                chronicleTarget = .person(id: groupId)
            } else if let match = journal.groupedPassagesByPerson.first(where: {
                $0.speaker.caseInsensitiveCompare(speaker) == .orderedSame
            }) {
                chronicleTarget = .person(id: match.id)
            } else {
                chronicleTarget = .allPassages
            }
        } else {
            chronicleTarget = .allPassages
        }
        if focusSearch {
            chronicleFocusSearchTrigger += 1
        }
        zu4_macos_open_tome()
    }

    func openFieldNotes(startNew: Bool = false) {
        selectChapter(.chronicle)
        chronicleTarget = .fieldNotes
        if startNew {
            UltimatumJournalModel.shared.beginNewStandaloneNote()
        }
        zu4_macos_open_tome()
    }

    func openGrimoire(spellId: Int? = nil) {
        if let spellId {
            selectedSpellId = spellId
        }
        selectChapter(.grimoire)
        zu4_macos_open_tome()
    }

    func openHerbarium(herbId: Int? = nil) {
        if let herbId {
            selectedHerbId = herbId
        }
        selectChapter(.herbarium)
        zu4_macos_open_tome()
    }
}

// MARK: - Unified Companion Tome View

struct UltimatumTomeView: View {
    @ObservedObject var tome: UltimatumTomeModel = .shared
    @ObservedObject var journal: UltimatumJournalModel = .shared
    @ObservedObject var refModel: UltimatumReferenceModel = .shared
    @ObservedObject var uiModel: UltimatumUiStateModel = .shared

    @FocusState private var chronicleSearchFocused: Bool
    @State private var showCompletedLeads: Bool = false

    private var allGazetteerPlaces: [GazetteerPlace] {
        BritanniaGazetteer.allPlaces(including: journal.passages)
    }

    private var activePlace: GazetteerPlace {
        if let exact = allGazetteerPlaces.first(where: { $0.id == tome.selectedPlaceId }) {
            return exact
        }
        return allGazetteerPlaces.first ?? BritanniaGazetteer.printedPlaces[0]
    }

    var body: some View {
        ZStack {
            // Scholar's dark walnut writing desk
            LinearGradient(
                colors: [BookTheme.deskWoodTop, BookTheme.deskWoodBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Subtle warm desk-lamp vignette
            RadialGradient(
                colors: [BookTheme.goldMuted.opacity(0.08), Color.clear],
                center: UnitPoint(x: 0.58, y: 0.12),
                startRadius: 20,
                endRadius: 520
            )
            .allowsHitTesting(false)

            HStack(spacing: 12) {
                // Left side of the desk: Three physical bound volumes + folded Cloth Atlas
                deskBookshelfTray
                    .frame(width: 84)

                // Right main desk surface: Bookmark ribbons protruding from the open book
                VStack(spacing: 0) {
                    deskBookmarkStrip
                        .padding(.horizontal, 12)

                    openPhysicalBookSpread
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .padding(.top, 8)
            .padding(.bottom, 11)
        }
        .frame(minWidth: 780, minHeight: 540)
        .onAppear {
            journal.refresh()
            refModel.refresh()
        }
        .onChange(of: tome.chronicleFocusSearchTrigger) { _, _ in
            tome.selectChapter(.chronicle)
            journal.editingNote = nil
            DispatchQueue.main.async {
                chronicleSearchFocused = true
            }
        }
    }

    // MARK: - Left Desk Tray: Physical Bound Volumes & Folded Cloth Map

    private var deskBookshelfTray: some View {
        VStack(spacing: 10) {
            physicalBookCard(
                volume: .history,
                title: "History of\nBritannia",
                subtitle: "Quest & Lore",
                icon: "compass.drawing",
                coverDark: BookTheme.historyLeatherDark,
                coverMid: BookTheme.historyLeatherMid,
                coverLight: BookTheme.historyLeatherLight,
                trim: BookTheme.historyTrim,
                handwrittenTitle: false
            )

            physicalBookCard(
                volume: .mystic,
                title: "Mystic\nWisdom",
                subtitle: "\(refModel.grimoireKnownCount)/26 Inked",
                icon: "sparkles",
                coverDark: BookTheme.leatherDark,
                coverMid: BookTheme.leatherMid,
                coverLight: BookTheme.leatherLight,
                trim: BookTheme.goldBright,
                handwrittenTitle: false
            )

            physicalBookCard(
                volume: .notebook,
                title: "Field\nNotes",
                subtitle: "\(journal.notes.count) Notes",
                icon: "pencil.line",
                coverDark: BookTheme.notebookLeatherDark,
                coverMid: BookTheme.notebookLeatherMid,
                coverLight: BookTheme.notebookLeatherLight,
                trim: BookTheme.notebookTrim,
                handwrittenTitle: true
            )

            Spacer(minLength: 4)

            // Folded Blue Cloth Atlas tucked at the bottom of the desk
            Button {
                zu4_macos_toggle_atlas()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "map.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(BookTheme.goldBright)
                    Text("Cloth Atlas")
                        .font(BookFont.printSemiBold(10))
                        .foregroundStyle(BookTheme.parchmentCard)
                        .lineLimit(1)
                    Text("⌘M")
                        .font(BookFont.magicMono(8.5, weight: .medium))
                        .foregroundStyle(BookTheme.goldBright.opacity(0.75))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    LinearGradient(
                        colors: [BookTheme.atlasClothLight, BookTheme.atlasClothDark],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(style: StrokeStyle(lineWidth: 0.9, dash: [3, 2]))
                        .foregroundStyle(BookTheme.goldBright.opacity(0.55))
                        .padding(3)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.black.opacity(0.45), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.45), radius: 3, x: 1, y: 2)
            }
            .buttonStyle(.plain)
            .help("Unfurl the Cloth Atlas of Britannia & Moongates (⌘M)")
        }
        .padding(.top, 24)
    }

    private func physicalBookCard(
        volume: DeskVolume,
        title: String,
        subtitle: String,
        icon: String,
        coverDark: Color,
        coverMid: Color,
        coverLight: Color,
        trim: Color,
        handwrittenTitle: Bool
    ) -> some View {
        let isOpen = (tome.activeVolume == volume)
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                tome.selectVolume(volume)
            }
        } label: {
            ZStack(alignment: .leading) {
                // Book cover body
                RoundedRectangle(cornerRadius: 3.5)
                    .fill(
                        LinearGradient(
                            colors: isOpen ? [coverLight, coverMid] : [coverMid, coverDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Raised leather spine on the left edge with stitched horizontal cords
                ZStack {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [coverDark.opacity(0.95), coverMid.opacity(0.5)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    VStack(spacing: 18) {
                        ForEach(0..<4, id: \.self) { _ in
                            Rectangle()
                                .fill(trim.opacity(isOpen ? 0.55 : 0.25))
                                .frame(height: 1)
                        }
                    }
                    .padding(.vertical, 12)
                }
                .frame(width: 9)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3.5, bottomLeadingRadius: 3.5, bottomTrailingRadius: 0, topTrailingRadius: 0))

                // Subtle cream page-edge peek on the right edge of closed book
                HStack(spacing: 0) {
                    Spacer()
                    Rectangle()
                        .fill(BookTheme.parchmentEdge.opacity(isOpen ? 0.85 : 0.45))
                        .frame(width: 2.5)
                        .padding(.vertical, 3)
                }

                // Embossed cover frame & title
                VStack(spacing: 4) {
                    Image(systemName: icon)
                        .font(.system(size: 13))
                        .foregroundStyle(trim.opacity(isOpen ? 1.0 : 0.72))

                    Text(title)
                        .font(handwrittenTitle ? BookFont.hand(13.5) : BookFont.printTitle(11.2))
                        .foregroundStyle(trim.opacity(isOpen ? 1.0 : 0.82))
                        .multilineTextAlignment(.center)
                        .lineSpacing(1)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(subtitle)
                        .font(handwrittenTitle ? BookFont.hand(10.5) : BookFont.printItalic(9.2))
                        .foregroundStyle(trim.opacity(isOpen ? 0.80 : 0.55))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.leading, 11)
                .padding(.trailing, 5)
                .padding(.vertical, 10)
            }
            .frame(height: 106)
            .overlay(
                RoundedRectangle(cornerRadius: 2.5)
                    .stroke(trim.opacity(isOpen ? 0.65 : 0.24), lineWidth: isOpen ? 1.0 : 0.65)
                    .padding(.leading, 11)
                    .padding(.trailing, 5)
                    .padding(.vertical, 4)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 3.5)
                    .stroke(isOpen ? trim.opacity(0.95) : Color.black.opacity(0.55), lineWidth: isOpen ? 1.2 : 0.8)
            )
            .shadow(color: .black.opacity(isOpen ? 0.6 : 0.4), radius: isOpen ? 6 : 3, x: isOpen ? 2 : 1, y: 2)
            .offset(x: isOpen ? 4 : 0)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Top Desk Edge: Tucked Silk Ribbon Bookmarks & Corner Tools

    private var deskBookmarkStrip: some View {
        HStack(alignment: .bottom, spacing: 6) {
            switch tome.activeVolume {
            case .history:
                bookmarkTab(
                    title: "Quest Ledger",
                    icon: "compass.drawing",
                    active: tome.chapter == .quest,
                    ribbonColor: BookTheme.crimsonSeal,
                    paperSlip: false
                ) {
                    tome.selectChapter(.quest)
                }
                bookmarkTab(
                    title: "Britannia Gazetteer",
                    icon: "building.columns",
                    active: tome.chapter == .britannia,
                    ribbonColor: BookTheme.historyLeatherLight,
                    paperSlip: false
                ) {
                    tome.selectChapter(.britannia)
                }

            case .mystic:
                bookmarkTab(
                    title: "Grimoire (\(refModel.grimoireKnownCount)/26)",
                    icon: "sparkles",
                    active: tome.chapter == .grimoire,
                    ribbonColor: BookTheme.crimsonSeal,
                    paperSlip: false
                ) {
                    tome.selectChapter(.grimoire)
                }
                bookmarkTab(
                    title: "Herbarium (VIII)",
                    icon: "leaf.fill",
                    active: tome.chapter == .herbarium,
                    ribbonColor: BookTheme.sageInk,
                    paperSlip: false
                ) {
                    tome.selectChapter(.herbarium)
                }

            case .notebook:
                bookmarkTab(
                    title: "Traveler's Chronicle",
                    icon: "text.book.closed",
                    active: tome.chronicleTarget != .fieldNotes,
                    ribbonColor: BookTheme.notebookLeatherLight,
                    paperSlip: false
                ) {
                    journal.editingNote = nil
                    tome.chronicleTarget = .allPassages
                }
                bookmarkTab(
                    title: "My Field Notes (\(journal.notes.count))",
                    icon: "pencil.line",
                    active: tome.chronicleTarget == .fieldNotes,
                    ribbonColor: BookTheme.parchmentCard,
                    paperSlip: true
                ) {
                    journal.editingNote = nil
                    tome.chronicleTarget = .fieldNotes
                }
            }

            Spacer(minLength: 8)

            // Subtle context actions resting on the right desk corner
            Group {
                switch tome.activeVolume {
                case .mystic:
                    magicVolumeHeaderControls
                case .notebook:
                    notebookCornerControls
                case .history:
                    historyCornerLabel
                }
            }
            .padding(.bottom, 4)
        }
        .frame(height: 30, alignment: .bottom)
    }

    private func bookmarkTab(
        title: String,
        icon: String,
        active: Bool,
        ribbonColor: Color,
        paperSlip: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 9.5))
                Text(title)
                    .font(paperSlip
                          ? BookFont.hand(active ? 14 : 13)
                          : BookFont.printIndex(12, bold: active))
                    .lineLimit(1)
            }
            .foregroundStyle(
                paperSlip
                    ? BookTheme.handInk.opacity(active ? 1.0 : 0.72)
                    : (active ? BookTheme.parchmentCard : BookTheme.parchmentEdge.opacity(0.75))
            )
            .padding(.horizontal, 12)
            .padding(.top, active ? 6 : 4)
            .padding(.bottom, active ? 5 : 3.5)
            .background(
                UnevenRoundedRectangle(
                    topLeadingRadius: 5,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 5
                )
                .fill(
                    paperSlip
                        ? (active ? BookTheme.notebookPaper : BookTheme.parchmentEdge.opacity(0.75))
                        : (active ? ribbonColor : ribbonColor.opacity(0.55))
                )
            )
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 5,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 5
                )
                .stroke(
                    paperSlip
                        ? BookTheme.inkRule.opacity(active ? 0.85 : 0.45)
                        : BookTheme.goldBright.opacity(active ? 0.75 : 0.25),
                    lineWidth: 0.85
                )
            )
            .shadow(color: .black.opacity(active ? 0.28 : 0.14), radius: 2, x: 0, y: -1)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var historyCornerLabel: some View {
        HStack(spacing: 6) {
            Text("THE HISTORY OF BRITANNIA")
                .font(BookFont.printSemiBold(9.5))
                .tracking(1.1)
                .foregroundStyle(BookTheme.historyTrim.opacity(0.78))
            if !journal.locationSummary.isEmpty {
                Text("·")
                    .foregroundStyle(BookTheme.historyTrim.opacity(0.4))
                Text(journal.locationSummary)
                    .font(BookFont.printItalic(10.5))
                    .foregroundStyle(BookTheme.historyTrim.opacity(0.65))
                    .lineLimit(1)
            }
        }
    }

    private var notebookCornerControls: some View {
        Button {
            tome.openFieldNotes(startNew: true)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 10))
                Text("New Note")
                    .font(BookFont.magic(10.5, weight: .semibold))
            }
            .foregroundStyle(BookTheme.magicSurface)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(BookTheme.notebookTrim)
            .clipShape(RoundedRectangle(cornerRadius: 4.5))
        }
        .buttonStyle(.plain)
        .disabled(!journal.writable)
        .opacity(journal.writable ? 1 : 0.45)
        .fixedSize()
        .help("Jot a new handwritten field note (⌘N)")
    }

    // MARK: - Open Physical Hardcover Book Spread

    private var activeCoverColors: (dark: Color, mid: Color, trim: Color) {
        switch tome.activeVolume {
        case .history:
            return (BookTheme.historyLeatherDark, BookTheme.historyLeatherMid, BookTheme.historyTrim)
        case .mystic:
            return (BookTheme.leatherDark, BookTheme.leatherMid, BookTheme.goldBright)
        case .notebook:
            return (BookTheme.notebookLeatherDark, BookTheme.notebookLeatherMid, BookTheme.notebookTrim)
        }
    }

    private var openPhysicalBookSpread: some View {
        let cover = activeCoverColors
        return ZStack {
            // Hardbound cover board peeking out around the open pages
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    LinearGradient(
                        colors: [cover.mid, cover.dark, cover.mid],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(cover.trim.opacity(0.55), lineWidth: 1.0)
                )
                .shadow(color: .black.opacity(0.62), radius: 10, x: 0, y: 5)

            // Layered page stack + open two-page spread
            HStack(spacing: 0) {
                pageForeEdgeStack(isLeft: true)

                Group {
                    if tome.chapter.isMagicVolume {
                        UltimatumGrimoireSpreadView(
                            tome: tome,
                            refModel: refModel,
                            uiModel: uiModel,
                            journalModel: journal
                        )
                    } else {
                        HStack(spacing: 0) {
                            historyLeftIndexFolio
                                .frame(width: 244)

                            tomeSpineGutter

                            historyRightReadingFolio
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))

                pageForeEdgeStack(isLeft: false)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 7)
            .environment(\.colorScheme, .light)
        }
    }

    private func pageForeEdgeStack(isLeft: Bool) -> some View {
        HStack(spacing: 0) {
            if isLeft {
                Rectangle().fill(BookTheme.inkDark.opacity(0.28)).frame(width: 1)
                Rectangle().fill(BookTheme.parchmentEdge.opacity(0.85)).frame(width: 1.5)
                Rectangle().fill(BookTheme.inkDark.opacity(0.18)).frame(width: 0.8)
                Rectangle().fill(BookTheme.parchmentBase.opacity(0.92)).frame(width: 1.5)
                Rectangle().fill(BookTheme.inkDark.opacity(0.14)).frame(width: 0.7)
            } else {
                Rectangle().fill(BookTheme.inkDark.opacity(0.14)).frame(width: 0.7)
                Rectangle().fill(BookTheme.parchmentBase.opacity(0.92)).frame(width: 1.5)
                Rectangle().fill(BookTheme.inkDark.opacity(0.18)).frame(width: 0.8)
                Rectangle().fill(BookTheme.parchmentEdge.opacity(0.85)).frame(width: 1.5)
                Rectangle().fill(BookTheme.inkDark.opacity(0.28)).frame(width: 1)
            }
        }
        .padding(.vertical, 2)
    }

    private var magicVolumeHeaderControls: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(GrimoireMode.allCases) { mode in
                    Button {
                        refModel.setGrimoireMode(mode)
                    } label: {
                        HStack {
                            Text(mode.title)
                            if refModel.grimoireMode == mode {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Divider()
                Text(refModel.grimoireMode.description)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: refModel.grimoireMode == .openRef ? "eye" : (refModel.grimoireMode == .alchemist ? "flask" : "book.pages"))
                        .font(.system(size: 10))
                    Text(refModel.grimoireMode.title)
                        .font(BookFont.magic(10.5, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
                }
                .foregroundStyle(BookTheme.magicText)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4.5)
                .background(BookTheme.magicSurfaceRaised.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(BookTheme.magicTeal.opacity(0.32), lineWidth: 0.8)
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(refModel.grimoireMode.description)

            if uiModel.hasGame {
                Button {
                    uiModel.triggerChar(Int8(UnicodeScalar("c").value))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 10))
                        Text("Cast (C)")
                            .font(BookFont.magic(10.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(BookTheme.magicSurface)
                    .padding(.horizontal, 9.5)
                    .padding(.vertical, 4.5)
                    .background(
                        LinearGradient(
                            colors: [BookTheme.magicTeal, BookTheme.goldBright],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("Cast a mixed spell in-game (C)")
            }
        }
    }

    // MARK: - Spine Gutter

    private var tomeSpineGutter: some View {
        LinearGradient(
            stops: [
                .init(color: BookTheme.parchmentIndex, location: 0.0),
                .init(color: Color.black.opacity(0.14), location: 0.35),
                .init(color: Color.black.opacity(0.28), location: 0.50),
                .init(color: Color.black.opacity(0.12), location: 0.68),
                .init(color: BookTheme.parchmentBase, location: 1.0)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: 14)
    }

    // MARK: - Left Folio (Chapter-Specific Index)

    private var historyLeftIndexFolio: some View {
        VStack(spacing: 0) {
            switch tome.chapter {
            case .quest:
                questIndexView
            case .britannia:
                gazetteerIndexView
            case .chronicle:
                chronicleIndexView
            case .grimoire, .herbarium:
                EmptyView()
            }
        }
        .background(
            LinearGradient(
                colors: [BookTheme.parchmentEdge, BookTheme.parchmentIndex],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
    }

    // MARK: - Right Folio (Illuminated Printed Page OR Ruled Field Notebook Page)

    private var historyRightReadingFolio: some View {
        let isNotebook = (tome.activeVolume == .notebook)
        return ZStack {
            if isNotebook {
                // Personal Field Notebook: lighter cream paper with subtle ruled lines & margin rule
                LinearGradient(
                    colors: [BookTheme.notebookPaper, BookTheme.parchmentBase.opacity(0.95)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Canvas { ctx, size in
                    // Faint horizontal notebook ruling
                    var hLines = Path()
                    var y: CGFloat = 34
                    while y < size.height - 16 {
                        hLines.move(to: CGPoint(x: 16, y: y))
                        hLines.addLine(to: CGPoint(x: size.width - 16, y: y))
                        y += 26
                    }
                    ctx.stroke(hLines, with: .color(BookTheme.notebookRule), lineWidth: 0.7)

                    // Faint vertical margin line
                    var vLine = Path()
                    vLine.move(to: CGPoint(x: 22, y: 12))
                    vLine.addLine(to: CGPoint(x: 22, y: size.height - 12))
                    ctx.stroke(vLine, with: .color(BookTheme.chalkRed.opacity(0.18)), lineWidth: 0.8)
                }
                .allowsHitTesting(false)
            } else {
                // Printed 1985 Manual: warm aged parchment + illuminated double-line page frame
                RadialGradient(
                    colors: [BookTheme.parchmentCard, BookTheme.parchmentBase, BookTheme.parchmentEdge],
                    center: .center,
                    startRadius: 40,
                    endRadius: 480
                )

                RoundedRectangle(cornerRadius: 2)
                    .stroke(BookTheme.inkRule.opacity(0.95), lineWidth: 1.2)
                    .padding(10)
                RoundedRectangle(cornerRadius: 1)
                    .stroke(BookTheme.inkRule.opacity(0.45), lineWidth: 0.6)
                    .padding(14)
            }

            if let editor = journal.editingNote {
                tomeInlineNoteEditor(editor)
            } else {
                switch tome.chapter {
                case .quest:
                    questReadingFolio
                case .britannia:
                    gazetteerPlaceFolio(activePlace)
                case .chronicle:
                    chronicleReadingFolio
                case .grimoire, .herbarium:
                    EmptyView()
                }
            }
        }
    }

    // =========================================================================
    // MARK: - CHAPTER I: QUEST OF THE AVATAR
    // =========================================================================

    private var questIndexView: some View {
        let avatars = journal.codexVirtues.filter(\.isAvatar).count
        let runes = journal.codexVirtues.filter(\.hasRune).count
        let stones = journal.codexVirtues.filter(\.hasStone).count
        let openLeads = journal.codexLeads.filter { !$0.completed }.count
        let discoveredGreat = journal.codexQuestItems.filter { $0.group == "Great Quest" && $0.discovered }.count
        let discoveredArtifacts = journal.codexQuestItems.filter { $0.group != "Great Quest" && $0.discovered }.count
        let notedWareCount = Set(refModel.tradeSightings.map { "\($0.category.rawValue)::\($0.item)" }).count

        return VStack(spacing: 0) {
            HStack {
                Text("THE QUEST")
                    .font(BookFont.printSemiBold(10.5))
                    .tracking(1.1)
                    .foregroundStyle(BookTheme.inkMid)
                Spacer()
                Text("\(avatars)/8 Avatar")
                    .font(BookFont.hand(12))
                    .foregroundStyle(BookTheme.handInk)
            }
            .padding(10)

            Rectangle().fill(BookTheme.inkRule).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    questIndexRow(
                        numeral: "I",
                        title: "Quest Overview",
                        subtitle: openLeads > 0 ? "\(openLeads) open lead\(openLeads == 1 ? "" : "s")" : "Virtues, Leads & Relics",
                        target: .overview
                    )
                    questIndexRow(
                        numeral: "II",
                        title: "The Great Quest",
                        subtitle: discoveredGreat > 0 ? "\(discoveredGreat) chronicled" : "Seek Lord British",
                        target: .greatQuest
                    )
                    questIndexRow(
                        numeral: "III",
                        title: "Artifacts & Lore",
                        subtitle: discoveredArtifacts > 0 ? "\(discoveredArtifacts) noted" : "Rare herbs & relics",
                        target: .artifacts
                    )
                    questIndexRow(
                        numeral: "IV",
                        title: "Merchants & Wares",
                        subtitle: notedWareCount > 0 ? "\(notedWareCount) ware\(notedWareCount == 1 ? "" : "s") noted" : "Shops & gear by town",
                        target: .merchants
                    )
                    questIndexRow(
                        numeral: "0",
                        title: "Adventurer's Preface",
                        subtitle: journal.visitedCastleBritannia ? "Castle Visited ✓" : "Beginning the Journey",
                        target: .preface
                    )

                    // Quick cross-reference index to the Eight Virtues in the Gazetteer
                    HStack(spacing: 6) {
                        Text("VIRTUE FOLIOS")
                            .font(BookFont.printSemiBold(9.5))
                            .tracking(1.0)
                            .foregroundStyle(BookTheme.crimsonSeal)
                        Rectangle().fill(BookTheme.inkRule).frame(height: 0.7)
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 12)
                    .padding(.bottom, 4)

                    ForEach(journal.codexVirtues) { v in
                        Button {
                            tome.openVirtue(v.id)
                        } label: {
                            HStack(spacing: 6) {
                                Text(v.name)
                                    .font(BookFont.printIndex(13, bold: false))
                                    .foregroundStyle(BookTheme.inkDark)
                                Spacer(minLength: 4)
                                if !v.mantra.isEmpty {
                                    Text(v.mantra)
                                        .font(BookFont.hand(12.5))
                                        .foregroundStyle(BookTheme.handInk)
                                }
                                if v.isAvatar {
                                    Image(systemName: "crown.fill")
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(BookTheme.goldMuted)
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(BookTheme.inkFaint)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }

            // Live Progress Ledger Footer (Layer 3)
            VStack(alignment: .leading, spacing: 5) {
                Text("AVATAR STANDING")
                    .font(BookFont.magic(8.5, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(BookTheme.magicTeal)
                HStack(spacing: 10) {
                    standingCounter("Runes", count: runes, total: 8, color: BookTheme.magicTeal)
                    standingCounter("Stones", count: stones, total: 8, color: BookTheme.goldBright)
                    standingCounter("Avatar", count: avatars, total: 8, color: BookTheme.magicEmerald)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BookTheme.magicSurface)
            .overlay(alignment: .top) {
                Rectangle().fill(BookTheme.magicTeal.opacity(0.35)).frame(height: 1)
            }
        }
    }

    private func standingCounter(_ label: String, count: Int, total: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(BookFont.magic(9, weight: .regular))
                .foregroundStyle(BookTheme.magicMuted)
            Text("\(count)/\(total)")
                .font(BookFont.magicMono(11.5, weight: .bold))
                .foregroundStyle(count > 0 ? color : BookTheme.magicText.opacity(0.75))
        }
    }

    private func questIndexRow(numeral: String, title: String, subtitle: String, target: QuestFolioTarget) -> some View {
        let isSelected = (tome.questFolio == target)
        return Button {
            tome.questFolio = target
            tome.highlightedQuestItemId = nil
        } label: {
            HStack(spacing: 8) {
                Text(numeral)
                    .font(BookFont.printIndex(10.5, bold: true))
                    .foregroundStyle(isSelected ? BookTheme.parchmentCard : BookTheme.crimsonSeal)
                    .frame(width: 24, height: 19)
                    .background(isSelected ? BookTheme.crimsonSeal : BookTheme.crimsonSeal.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(BookFont.printIndex(13.5, bold: isSelected))
                        .foregroundStyle(BookTheme.inkDark)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(BookFont.printItalic(10.5))
                        .foregroundStyle(BookTheme.inkFaint)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(isSelected ? BookTheme.goldMuted.opacity(0.24) : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(BookTheme.crimsonSeal).frame(width: 3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var questReadingFolio: some View {
        switch tome.questFolio {
        case .overview:
            questOverviewPage
        case .greatQuest:
            questItemsBookPage(
                folioLabel: "FOLIO II · THE GREAT QUEST",
                dropCap: "G",
                title: "The Great Quest",
                subtitle: "Relics of Truth, Love & Courage — and the Stygian Abyss",
                emptyHint: "Speak with Lord British at Castle Britannia and listen to sages across the realm. Major relics and mysteries of the Great Quest will be written here as you uncover them.",
                items: journal.codexQuestItems.filter { $0.group == "Great Quest" && $0.discovered }
            )
        case .artifacts:
            questItemsBookPage(
                folioLabel: "FOLIO III · ARTIFACTS & RARE LORE",
                dropCap: "A",
                title: "Artifacts & Rare Lore",
                subtitle: "Wild Reagents, Instruments & Fabled Relics",
                emptyHint: "As you hear word of rare wild herbs, tools of navigation, or fabled arms across Britannia, those discoveries will be gathered here.",
                items: journal.codexQuestItems.filter { $0.group != "Great Quest" && $0.discovered }
            )
        case .merchants:
            merchantsBookPage
        case .preface:
            adventurerPrefacePage
        }
    }

    private var merchantsBookPage: some View {
        let weapons = groupedTradeItems(categories: [.weapon])
        let armour = groupedTradeItems(categories: [.armour])
        let guild = groupedTradeItems(categories: [.guild])
        let provisions = groupedTradeItems(categories: [.food, .stables, .inn, .healer])
        let hasAny = !refModel.tradeSightings.isEmpty

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("FOLIO IV · MERCHANTS & WARES")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.4)
                        .foregroundStyle(BookTheme.inkFaint)
                    Spacer()
                    if hasAny {
                        let townCount = Set(refModel.tradeSightings.map { BritanniaGazetteer.normalized($0.place) }).count
                        Text("\(townCount) town\(townCount == 1 ? "" : "s") logged")
                            .font(BookFont.hand(13))
                            .foregroundStyle(BookTheme.handInkSoft)
                    }
                }

                HStack(alignment: .center, spacing: 14) {
                    tomeDropCap(letter: "M", accent: BookTheme.sageInk)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Merchants & Wares")
                            .font(BookFont.printTitle(26))
                            .foregroundStyle(BookTheme.inkDark)
                        Text("Arms, armour, guild outfitters, and provisions noted as you visit shops across Britannia.")
                            .font(BookFont.printItalic(13))
                            .foregroundStyle(BookTheme.inkMid)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                tomeOrnamentalRule

                if !hasAny {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No merchant inventories have been recorded yet.")
                            .font(BookFont.printTitle(16))
                            .foregroundStyle(BookTheme.inkMid)
                        Text("Step into weapon shops, armourers, guild outfitters, food markets, stables, inns, and healers as you travel. Wares and quoted prices will be inked into this ledger automatically so you can remember which town carries rare gear or offers the best bargain.")
                            .font(BookFont.printBody(14.5))
                            .foregroundStyle(BookTheme.inkMid)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 6)
                } else {
                    if !weapons.isEmpty {
                        merchantsCategorySection("WEAPONS", groups: weapons)
                    }
                    if !armour.isEmpty {
                        merchantsCategorySection("ARMOUR", groups: armour)
                    }
                    if !guild.isEmpty {
                        merchantsCategorySection("GUILD GEAR", groups: guild)
                    }
                    if !provisions.isEmpty {
                        merchantsCategorySection("PROVISIONS & SERVICES", groups: provisions)
                    }
                }

                Rectangle().fill(BookTheme.inkRule.opacity(0.6)).frame(height: 0.8)

                Button {
                    tome.openHerbarium(herbId: 0)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "leaf")
                            .font(.system(size: 11))
                        Text("For apothecary reagent prices & harvest sites, open the Herbarium →")
                            .font(BookFont.hand(14))
                            .underline(true, color: BookTheme.handLine)
                    }
                    .foregroundStyle(BookTheme.sageInk)
                }
                .buttonStyle(.plain)
            }
            .padding(24)
        }
    }

    private struct TradeItemGroup: Identifiable {
        var id: String { "\(category.rawValue)::\(item)" }
        let category: TradeCategory
        let item: String
        let sightings: [TradeSighting]

        var lowestQuotedPrice: Int? {
            sightings.filter { $0.price > 0 }.map(\.price).min()
        }

        var pricedCount: Int {
            sightings.filter { $0.price > 0 }.count
        }
    }

    private func groupedTradeItems(categories: [TradeCategory]) -> [TradeItemGroup] {
        let catSet = Set(categories)
        let matching = refModel.tradeSightings.filter { catSet.contains($0.category) }
        var order: [String] = []
        var buckets: [String: (cat: TradeCategory, item: String, list: [TradeSighting])] = [:]
        for s in matching {
            let key = "\(s.category.rawValue)::\(s.item)"
            if buckets[key] == nil {
                order.append(key)
                buckets[key] = (s.category, s.item, [])
            }
            buckets[key]?.list.append(s)
        }
        return order.compactMap { key in
            guard let b = buckets[key] else { return nil }
            return TradeItemGroup(category: b.cat, item: b.item, sightings: b.list)
        }
    }

    private func merchantsCategorySection(_ heading: String, groups: [TradeItemGroup]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(heading)
                .font(BookFont.printSemiBold(10.5))
                .tracking(1.2)
                .foregroundStyle(BookTheme.crimsonSeal)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(group.item)
                                .font(BookFont.printTitle(15.5))
                                .foregroundStyle(BookTheme.inkDark)
                            Spacer(minLength: 4)
                            Text("\(group.sightings.count) \(group.sightings.count == 1 ? "town" : "towns")")
                                .font(BookFont.printItalic(11))
                                .foregroundStyle(BookTheme.inkFaint)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(group.sightings) { s in
                                let isBest = (group.pricedCount >= 2 && s.price > 0 && s.price == group.lowestQuotedPrice)
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Button {
                                        tome.openPlace(matching: s.place)
                                    } label: {
                                        Text(s.place)
                                            .font(BookFont.hand(15))
                                            .foregroundStyle(BookTheme.handInk)
                                            .underline(true, color: BookTheme.handLine)
                                    }
                                    .buttonStyle(.plain)

                                    if !s.shop.isEmpty {
                                        Text("— \(s.shop)")
                                            .font(BookFont.hand(13.5))
                                            .foregroundStyle(BookTheme.handInkSoft)
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 6)

                                    if s.price > 0 {
                                        Text(isBest ? "★ \(s.price) gp" : "\(s.price) gp")
                                            .font(BookFont.hand(15))
                                            .foregroundStyle(isBest ? BookTheme.sageInk : BookTheme.handInk)
                                    } else if s.category == .healer {
                                        Text("available")
                                            .font(BookFont.hand(13.5))
                                            .foregroundStyle(BookTheme.handInkSoft)
                                    }
                                }
                            }
                        }
                        .padding(.leading, 10)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(BookTheme.handInk.opacity(0.35))
                                .frame(width: 2)
                        }
                    }
                }
            }
        }
    }

    private var questOverviewPage: some View {
        let openLeads = journal.codexLeads.filter { !$0.completed }
        let doneLeads = journal.codexLeads.filter { $0.completed }
        let discoveredGreat = journal.codexQuestItems.filter { $0.group == "Great Quest" && $0.discovered }
        let discoveredArtifacts = journal.codexQuestItems.filter { $0.group != "Great Quest" && $0.discovered }

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("FOLIO I · OVERVIEW")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.4)
                        .foregroundStyle(BookTheme.inkFaint)
                    Spacer()
                    if !journal.visitedCastleBritannia {
                        Button {
                            tome.questFolio = .preface
                        } label: {
                            Text("Read Adventurer's Preface →")
                                .font(BookFont.hand(13.5))
                                .foregroundStyle(BookTheme.handInk)
                                .underline(true, color: BookTheme.handLine)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(alignment: .center, spacing: 14) {
                    tomeDropCap(letter: "Q", accent: BookTheme.leatherMid)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("The Quest of the Avatar")
                            .font(BookFont.printTitle(26))
                            .foregroundStyle(BookTheme.inkDark)
                        Text("A condensed ledger of the Eight Virtues, active leads, and relics. Select any line to turn directly to its full folio.")
                            .font(BookFont.printItalic(13))
                            .foregroundStyle(BookTheme.inkMid)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                tomeOrnamentalRule

                // Condensed Eight Virtues Ledger (zero accordions — click any row to jump to its Town/Virtue folio!)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("THE EIGHT VIRTUES")
                            .font(BookFont.printSemiBold(10.5))
                            .tracking(1.2)
                            .foregroundStyle(BookTheme.crimsonSeal)
                        Spacer()
                        Text("Click a Virtue to open its Town Folio")
                            .font(BookFont.printItalic(11))
                            .foregroundStyle(BookTheme.inkFaint)
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(journal.codexVirtues.enumerated()), id: \.element.id) { idx, v in
                            Button {
                                tome.openVirtue(v.id)
                            } label: {
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack(spacing: 6) {
                                            Text(v.name)
                                                .font(BookFont.printTitle(15.5))
                                                .foregroundStyle(BookTheme.inkDark)
                                            if v.isAvatar {
                                                tomeLiveChip("Avatar", icon: "crown.fill", color: BookTheme.goldBright)
                                            } else if v.readyForShrine {
                                                tomeLiveChip("Shrine Ready", icon: nil, color: BookTheme.goldBright)
                                            }
                                        }
                                        HStack(spacing: 5) {
                                            Text(v.town)
                                                .font(BookFont.printItalic(12))
                                                .foregroundStyle(BookTheme.inkMid)
                                            if !v.companion.isEmpty {
                                                Text("·").foregroundStyle(BookTheme.inkFaint)
                                                Text(v.hasCompanion ? "\(v.companion) (Joined)" : v.companion)
                                                    .font(BookFont.hand(13.5))
                                                    .foregroundStyle(BookTheme.handInk)
                                            }
                                        }
                                    }

                                    Spacer(minLength: 6)

                                    if !v.mantra.isEmpty {
                                        Text(v.mantra)
                                            .font(BookFont.hand(15))
                                            .foregroundStyle(BookTheme.handInk)
                                            .rotationEffect(.degrees(-1.4))
                                            .padding(.horizontal, 4)
                                    }

                                    tomeStatusPill("R", active: v.hasRune, activeColor: BookTheme.magicTeal, help: "Rune of \(v.name)")
                                    tomeStatusPill("S", active: v.hasStone, activeColor: BookTheme.goldBright, help: v.stoneName.isEmpty ? "Virtue Stone" : "\(v.stoneName) Stone")

                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 10))
                                        .foregroundStyle(BookTheme.inkFaint)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 7)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if idx < journal.codexVirtues.count - 1 {
                                Rectangle().fill(BookTheme.inkRule.opacity(0.65)).frame(height: 0.7)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .overlay(alignment: .top) { Rectangle().fill(BookTheme.inkRule).frame(height: 0.9) }
                    .overlay(alignment: .bottom) { Rectangle().fill(BookTheme.inkRule).frame(height: 0.9) }
                }

                // Active Leads in Handwritten Cobalt Ink
                if !journal.codexLeads.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("ACTIVE LEADS (\(openLeads.count))")
                                .font(BookFont.printSemiBold(10.5))
                                .tracking(1.2)
                                .foregroundStyle(BookTheme.crimsonSeal)
                            Spacer()
                            if !doneLeads.isEmpty {
                                Button(showCompletedLeads ? "hide completed" : "show completed (\(doneLeads.count))") {
                                    showCompletedLeads.toggle()
                                }
                                .buttonStyle(.plain)
                                .font(BookFont.hand(13))
                                .foregroundStyle(BookTheme.handInkSoft)
                            }
                        }

                        if openLeads.isEmpty && !showCompletedLeads {
                            Text("All noted referrals have been followed up.")
                                .font(BookFont.hand(14.5))
                                .foregroundStyle(BookTheme.handInkSoft)
                                .padding(.leading, 8)
                        } else {
                            ForEach(openLeads) { lead in
                                tomeLeadLine(lead)
                            }
                            if showCompletedLeads {
                                ForEach(doneLeads) { lead in
                                    tomeLeadLine(lead)
                                }
                            }
                        }
                    }
                }

                // Great Quest & Discovered Relics Summary
                if !discoveredGreat.isEmpty || !discoveredArtifacts.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("RELICS & MYSTERIES CHRONICLED")
                            .font(BookFont.printSemiBold(10.5))
                            .tracking(1.2)
                            .foregroundStyle(BookTheme.crimsonSeal)

                        ForEach(discoveredGreat + discoveredArtifacts) { item in
                            Button {
                                tome.openQuestRelic(item)
                            } label: {
                                HStack(spacing: 8) {
                                    Text(item.completed ? "✓" : "❖")
                                        .font(item.completed ? BookFont.hand(14.5) : .system(size: 10))
                                        .foregroundStyle(item.completed ? BookTheme.sageInk : BookTheme.crimsonSeal)
                                    Text(item.title)
                                        .font(BookFont.printTitle(15))
                                        .foregroundStyle(BookTheme.inkDark)
                                    Spacer()
                                    if !item.detail.isEmpty {
                                        Text(item.detail)
                                            .font(BookFont.hand(14))
                                            .foregroundStyle(BookTheme.handInk)
                                    } else {
                                        Text(item.status)
                                            .font(BookFont.printItalic(12))
                                            .foregroundStyle(item.completed ? BookTheme.sageInk : BookTheme.inkMid)
                                    }
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 10))
                                        .foregroundStyle(BookTheme.inkFaint)
                                }
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    private func questItemsBookPage(
        folioLabel: String,
        dropCap: String,
        title: String,
        subtitle: String,
        emptyHint: String,
        items: [CodexQuestItem]
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(folioLabel)
                    .font(BookFont.printSemiBold(10.5))
                    .tracking(1.4)
                    .foregroundStyle(BookTheme.inkFaint)

                HStack(alignment: .center, spacing: 14) {
                    tomeDropCap(letter: dropCap, accent: BookTheme.crimsonSeal)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(BookFont.printTitle(26))
                            .foregroundStyle(BookTheme.inkDark)
                        Text(subtitle)
                            .font(BookFont.printItalic(13.5))
                            .foregroundStyle(BookTheme.inkMid)
                    }
                }

                tomeOrnamentalRule

                if items.isEmpty {
                    Text(emptyHint)
                        .font(BookFont.printBody(15))
                        .foregroundStyle(BookTheme.inkMid)
                        .lineSpacing(5)
                } else {
                    ForEach(items) { item in
                        let isHighlighted = (tome.highlightedQuestItemId == item.id)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(item.completed ? "✓" : "❧")
                                    .font(item.completed ? BookFont.hand(16) : BookFont.printTitle(16))
                                    .foregroundStyle(item.completed ? BookTheme.sageInk : BookTheme.crimsonSeal)
                                Text(item.title)
                                    .font(BookFont.printTitle(18))
                                    .foregroundStyle(BookTheme.inkDark)
                                Spacer()
                                if !item.detail.isEmpty {
                                    Text(item.detail)
                                        .font(BookFont.hand(15))
                                        .foregroundStyle(BookTheme.handInk)
                                } else {
                                    Text(item.status)
                                        .font(BookFont.magic(10, weight: .semibold))
                                        .foregroundStyle(item.completed ? BookTheme.magicEmerald : BookTheme.inkMid)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(item.completed ? BookTheme.magicSurface : BookTheme.parchmentEdge.opacity(0.75))
                                        .clipShape(Capsule())
                                }
                            }

                            if item.title == "Nightshade" || item.title == "Mandrake Root" {
                                Button {
                                    tome.openHerbarium(herbId: item.title == "Nightshade" ? 6 : 7)
                                } label: {
                                    Text("→ Turn to \(item.title) in the Herbarium")
                                        .font(BookFont.hand(13.5))
                                        .foregroundStyle(BookTheme.handInk)
                                        .underline(true, color: BookTheme.handLine)
                                }
                                .buttonStyle(.plain)
                            }

                            if item.clues.isEmpty {
                                Text("Word of this has reached your ears, though no detailed accounts are yet recorded.")
                                    .font(BookFont.printItalic(13.5))
                                    .foregroundStyle(BookTheme.inkFaint)
                            } else {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(item.clues) { clue in
                                        tomeClueQuote(clue)
                                    }
                                }
                                .padding(.leading, 12)
                                .overlay(alignment: .leading) {
                                    Rectangle()
                                        .fill(isHighlighted ? BookTheme.crimsonSeal.opacity(0.65) : BookTheme.inkRule)
                                        .frame(width: isHighlighted ? 2.5 : 1.5)
                                }
                            }
                        }
                        .padding(.vertical, 4)

                        if item.id != items.last?.id {
                            Rectangle().fill(BookTheme.inkRule.opacity(0.65)).frame(height: 0.8)
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    private var adventurerPrefacePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Text("FOLIO 0 · PREFACE")
                    .font(BookFont.printSemiBold(10.5))
                    .tracking(1.4)
                    .foregroundStyle(BookTheme.inkFaint)

                HStack(alignment: .center, spacing: 14) {
                    tomeDropCap(letter: "B", accent: BookTheme.leatherMid)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("To the Seeker of the Avatar")
                            .font(BookFont.printTitle(26))
                            .foregroundStyle(BookTheme.inkDark)
                        Text("Notes on Beginning Your Pilgrimage Through Britannia")
                            .font(BookFont.printItalic(13.5))
                            .foregroundStyle(BookTheme.inkMid)
                    }
                }

                tomeOrnamentalRule

                prefaceParagraph(
                    numeral: "I.",
                    heading: "Audience at Castle Britannia",
                    body: "Make your way first to Lord British's castle, just across the bridge east of Britain. Speak with Lord British in his upper hall for counsel and healing, and visit Hawkwind the Seer below to learn where your spirit stands in each of the Eight Virtues."
                )

                prefaceParagraph(
                    numeral: "II.",
                    heading: "The Eight Towns & Their Companions",
                    body: "Each of the Eight Virtues holds a home town, a hidden Rune, a spoken Mantra, a sacred Shrine, and a Virtue Stone. In the seven towns other than your own dwells a worthy companion who may join your fellowship—one companion may travel with you for each level you attain."
                )

                prefaceParagraph(
                    numeral: "III.",
                    heading: "Moongates, Spellcraft & Conversation",
                    body: "Watch the twin moons overhead: Trammel opens a blue Moongate near its town, while swifter Felucca decides the gate to which it leads. Before casting spells in battle or dungeon, mix reagents in the Book of Mystic Wisdom (M). Above all, speak widely with townsfolk—every clue you hear will gather automatically inside these pages."
                )

                HStack(spacing: 10) {
                    Button {
                        tome.openPlace(matching: "Castle Britannia")
                    } label: {
                        Text("→ Turn to Castle Britannia")
                            .font(BookFont.hand(14.5))
                            .foregroundStyle(BookTheme.handInk)
                            .underline(true, color: BookTheme.handLine)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        tome.openGrimoire()
                    } label: {
                        Text("→ Open Book of Mystic Wisdom")
                            .font(BookFont.hand(14.5))
                            .foregroundStyle(BookTheme.handInk)
                            .underline(true, color: BookTheme.handLine)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .padding(24)
        }
    }

    private func prefaceParagraph(numeral: String, heading: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(numeral)
                .font(BookFont.printTitle(16))
                .foregroundStyle(BookTheme.crimsonSeal)
                .frame(width: 26, alignment: .trailing)
            VStack(alignment: .leading, spacing: 4) {
                Text(heading)
                    .font(BookFont.printTitle(16.5))
                    .foregroundStyle(BookTheme.inkDark)
                Text(body)
                    .font(BookFont.printBody(15))
                    .foregroundStyle(BookTheme.inkDark)
                    .lineSpacing(4.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // =========================================================================
    // MARK: - CHAPTER II: THE GAZETTEER OF BRITANNIA (TOWN & VIRTUE FOLIOS)
    // =========================================================================

    private var gazetteerIndexView: some View {
        let places = allGazetteerPlaces
        let keeps = places.filter { $0.category == .keeps }
        let towns = places.filter { $0.category == .virtueTowns }
        let villages = places.filter { $0.category == .villages }
        let discovered = places.filter { $0.category == .discovered }

        return VStack(spacing: 0) {
            HStack {
                Text("GAZETTEER")
                    .font(BookFont.printSemiBold(10.5))
                    .tracking(1.1)
                    .foregroundStyle(BookTheme.inkMid)
                Spacer()
                Text("Towns & Virtues")
                    .font(BookFont.printItalic(10.5))
                    .foregroundStyle(BookTheme.inkFaint)
            }
            .padding(10)

            Rectangle().fill(BookTheme.inkRule).frame(height: 1)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        gazetteerIndexSection("CASTLES & KEEPS", places: keeps)
                        gazetteerIndexSection("THE EIGHT VIRTUE TOWNS", places: towns)
                        gazetteerIndexSection("VILLAGES & HAVENS", places: villages)
                        if !discovered.isEmpty {
                            gazetteerIndexSection("DISCOVERED LANDS", places: discovered)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .onChange(of: tome.selectedPlaceId) { _, newId in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func gazetteerIndexSection(_ header: String, places: [GazetteerPlace]) -> some View {
        Text(header)
            .font(BookFont.printSemiBold(9.2))
            .tracking(1.0)
            .foregroundStyle(BookTheme.crimsonSeal)
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 2)

        ForEach(places) { place in
            let isSelected = (activePlace.id == place.id)
            let virtue = place.virtueIndex.flatMap { idx in journal.codexVirtues.first(where: { $0.id == idx }) }
            let heardCount = passagesForPlace(place).count

            Button {
                tome.selectedPlaceId = place.id
                tome.showAllVoicesInPlace = false
            } label: {
                HStack(spacing: 7) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(place.name)
                            .font(place.isDiscoveredOnly
                                  ? BookFont.hand(14.5)
                                  : BookFont.printIndex(13.5, bold: isSelected))
                            .foregroundStyle(place.isDiscoveredOnly ? BookTheme.handInk : BookTheme.inkDark)
                            .lineLimit(1)
                        if let virtue {
                            Text(virtue.name)
                                .font(BookFont.printItalic(10.5))
                                .foregroundStyle(BookTheme.inkFaint)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    if let virtue {
                        if virtue.isAvatar {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(BookTheme.goldMuted)
                        } else if !virtue.mantra.isEmpty {
                            Text(virtue.mantra)
                                .font(BookFont.hand(12))
                                .foregroundStyle(BookTheme.handInk)
                        }
                    }

                    if heardCount > 0 {
                        Text("\(heardCount)")
                            .font(BookFont.magicMono(9, weight: .medium))
                            .foregroundStyle(BookTheme.inkFaint)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(isSelected ? BookTheme.goldMuted.opacity(0.24) : Color.clear)
                .overlay(alignment: .leading) {
                    if isSelected {
                        Rectangle()
                            .fill(place.isDiscoveredOnly ? BookTheme.handInk : BookTheme.crimsonSeal)
                            .frame(width: 3)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .id(place.id)
        }
    }

    private func gazetteerPlaceFolio(_ place: GazetteerPlace) -> some View {
        let all = allGazetteerPlaces
        let currentIdx = all.firstIndex(where: { $0.id == place.id })
        let prevPlace = (currentIdx != nil && currentIdx! > 0) ? all[currentIdx! - 1] : nil
        let nextPlace = (currentIdx != nil && currentIdx! + 1 < all.count) ? all[currentIdx! + 1] : nil

        let virtue = place.virtueIndex.flatMap { idx in journal.codexVirtues.first(where: { $0.id == idx }) }
        let localPassages = passagesForPlace(place)
        let localGroups = speakerGroups(from: localPassages, virtue: virtue, notableOnly: !tome.showAllVoicesInPlace)
        let allLocalGroups = speakerGroups(from: localPassages, virtue: virtue, notableOnly: false)
        let relatedLeads = leadsRelated(to: place, virtue: virtue, localSpeakers: Set(allLocalGroups.map { $0.speaker.lowercased() }))
        let virtueLeadTopics: Set<String> = virtue != nil ? ["mantra", "rune", "shrine", "stone"] : []
        let otherLeads = relatedLeads.filter { !virtueLeadTopics.contains($0.topic.lowercased()) }
        let elsewhereClues = cluesHeardElsewhere(for: place, virtue: virtue, excludeVirtueClues: virtue != nil)
        let apothecaryQuotes = apothecaryQuotesForPlace(place)
        let localTrades = tradeSightingsForPlace(place)

        return ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                // Folio header & page turners
                HStack(spacing: 8) {
                    Text("FOLIO \(place.folioNumeral)")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.4)
                        .foregroundStyle(BookTheme.inkFaint)
                    Text("·").foregroundStyle(BookTheme.inkFaint)
                    Text(virtue != nil ? virtue!.name.uppercased() : place.category.rawValue.uppercased())
                        .font(BookFont.printSemiBold(10))
                        .tracking(1.0)
                        .foregroundStyle(BookTheme.crimsonSeal)

                    Spacer()

                    HStack(spacing: 4) {
                        tomePageTurnButton(icon: "chevron.left", disabled: prevPlace == nil) {
                            if let p = prevPlace {
                                tome.selectedPlaceId = p.id
                                tome.showAllVoicesInPlace = false
                            }
                        }
                        tomePageTurnButton(icon: "chevron.right", disabled: nextPlace == nil) {
                            if let n = nextPlace {
                                tome.selectedPlaceId = n.id
                                tome.showAllVoicesInPlace = false
                            }
                        }
                    }
                }

                // Illuminated Title & Virtue Status
                HStack(alignment: .center, spacing: 14) {
                    tomeDropCap(
                        letter: String(place.name.prefix(1)),
                        accent: place.isDiscoveredOnly ? BookTheme.handInk : (virtue != nil ? BookTheme.leatherMid : BookTheme.sageInk)
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(place.name)
                                .font(place.isDiscoveredOnly ? BookFont.hand(27) : BookFont.printTitle(27))
                                .foregroundStyle(place.isDiscoveredOnly ? BookTheme.handInk : BookTheme.inkDark)

                            Spacer(minLength: 4)

                            if let virtue {
                                HStack(spacing: 5) {
                                    if virtue.isAvatar {
                                        tomeLiveChip("Avatar", icon: "crown.fill", color: BookTheme.goldBright)
                                    } else if virtue.readyForShrine {
                                        tomeLiveChip("Shrine Ready", icon: nil, color: BookTheme.goldBright)
                                    }
                                    tomeStatusPill("R", active: virtue.hasRune, activeColor: BookTheme.magicTeal, help: "Rune of \(virtue.name)")
                                    tomeStatusPill("S", active: virtue.hasStone, activeColor: BookTheme.goldBright, help: virtue.stoneName.isEmpty ? "Virtue Stone" : "\(virtue.stoneName) Stone")
                                }
                            }
                        }

                        Text(place.epithet)
                            .font(BookFont.printItalic(13.5))
                            .foregroundStyle(BookTheme.inkMid)
                    }
                }

                tomeOrnamentalRule

                // Layer 1 (Printed): History of Britannia Gazetteer Prose
                if !place.printedProse.isEmpty {
                    Text(place.printedProse)
                        .font(BookFont.printBody(15.5))
                        .foregroundStyle(BookTheme.inkDark)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Fixed Fill-In-The-Blank Virtue Dossier (always same 5 slots, fills in as you play)
                if let virtue {
                    virtueFieldDossier(virtue, place: place, relatedLeads: relatedLeads)
                }

                // Fixed Town Directory Slot (Merchants, Wares & Apothecary — always same spot)
                if !place.isDiscoveredOnly || !localTrades.isEmpty || !apothecaryQuotes.isEmpty {
                    gazetteerTownDirectorySection(localTrades: localTrades, apothecaryQuotes: apothecaryQuotes)
                }

                // Other non-virtue leads touching this place (e.g. Mandrake, Sextant, Great Quest)
                if !otherLeads.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("OTHER LEADS TOUCHING \(place.name.uppercased())")
                            .font(BookFont.printSemiBold(10))
                            .tracking(1.1)
                            .foregroundStyle(BookTheme.crimsonSeal)
                        ForEach(otherLeads) { lead in
                            tomeLeadLine(lead)
                        }
                    }
                }

                // What We Learned Here — Stable Chronological Order by Speaker
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("VOICES IN \(place.name.uppercased())")
                            .font(BookFont.printSemiBold(10.5))
                            .tracking(1.2)
                            .foregroundStyle(BookTheme.crimsonSeal)
                        Spacer()
                        if !localPassages.isEmpty {
                            HStack(spacing: 3) {
                                voiceFilterPill("Notable", active: !tome.showAllVoicesInPlace) {
                                    tome.showAllVoicesInPlace = false
                                }
                                voiceFilterPill("All Voices (\(allLocalGroups.count))", active: tome.showAllVoicesInPlace) {
                                    tome.showAllVoicesInPlace = true
                                }
                            }
                        }
                    }

                    if localPassages.isEmpty {
                        Text("You have not yet recorded any conversations in \(place.name). Speak with its inhabitants and their words will appear here automatically.")
                            .font(BookFont.printItalic(13.5))
                            .foregroundStyle(BookTheme.inkFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if localGroups.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("No notable quest clues or starred remarks recorded in \(place.name) yet.")
                                .font(BookFont.printItalic(13.5))
                                .foregroundStyle(BookTheme.inkFaint)
                            Button {
                                tome.showAllVoicesInPlace = true
                            } label: {
                                Text("→ Show all \(allLocalGroups.count) townsfolk spoken with here")
                                    .font(BookFont.hand(14))
                                    .foregroundStyle(BookTheme.handInk)
                                    .underline(true, color: BookTheme.handLine)
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        ForEach(localGroups) { group in
                            folioSpeakerProseBlock(group, showPlace: false)
                        }
                    }
                }

                // Cross-referenced non-virtue Great Quest mentions heard in OTHER towns
                if !elsewhereClues.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Rectangle().fill(BookTheme.inkRule.opacity(0.65)).frame(height: 0.8)
                        Text("MENTIONED ELSEWHERE")
                            .font(BookFont.printSemiBold(10))
                            .tracking(1.1)
                            .foregroundStyle(BookTheme.crimsonSeal)

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(elsewhereClues) { clue in
                                tomeClueQuote(clue)
                            }
                        }
                        .padding(.leading, 10)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(BookTheme.handInk.opacity(0.35)).frame(width: 2)
                        }
                    }
                }

                // Footer quick note prompt
                if journal.writable {
                    HStack {
                        Button {
                            tome.openFieldNotes(startNew: true)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "pencil.tip")
                                    .font(.system(size: 11))
                                Text("Jot a field note in your notebook…")
                                    .font(BookFont.hand(14))
                            }
                            .foregroundStyle(BookTheme.handInkSoft)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .padding(.top, 4)
                }
            }
            .padding(24)
        }
    }

    // Fixed 5-Slot Fill-In-The-Blank Virtue Dossier (stays anchored as you play)
    private func virtueFieldDossier(_ v: CodexVirtueItem, place: GazetteerPlace, relatedLeads: [CodexLeadItem]) -> some View {
        let localTargets = Set(place.matchNames.map { BritanniaGazetteer.normalized($0) })

        let mantraLeads = relatedLeads.filter { $0.topic.lowercased() == "mantra" }
        let runeLeads   = relatedLeads.filter { $0.topic.lowercased() == "rune" }
        let shrineLeads = relatedLeads.filter { $0.topic.lowercased() == "shrine" }
        let stoneLeads  = relatedLeads.filter { $0.topic.lowercased() == "stone" }

        let mantraClues = v.clues.filter { $0.category == "Mantra" }
        let runeClues   = v.clues.filter { $0.category == "Rune" }
        let shrineClues = v.clues.filter { $0.category == "Shrine" }
        let stoneClues  = v.clues.filter { $0.category == "Stone" }

        let companionText: String = {
            if v.companion.isEmpty { return "— not yet met —" }
            if v.companion.hasSuffix("(You)") { return v.companion }
            return v.hasCompanion ? "\(v.companion) — rides with our company." : "\(v.companion) — met in \(v.town)."
        }()

        let mantraText: String = {
            if v.mantra.isEmpty { return "— not yet learned —" }
            return v.mantraSource.isEmpty ? v.mantra : "\(v.mantra)  (\(v.mantraSource))"
        }()

        let shrineText = v.isAvatar ? "Avatar ✓" : (v.readyForShrine ? "Ready for elevation" : "Seeking")
        let stoneLabel = v.stoneName.isEmpty ? "STONE" : "\(v.stoneName.uppercased()) STONE"

        return VStack(alignment: .leading, spacing: 0) {
            Text("\(v.name.uppercased()) · FIELD DOSSIER")
                .font(BookFont.printSemiBold(10))
                .tracking(1.2)
                .foregroundStyle(BookTheme.crimsonSeal)
                .padding(.bottom, 6)

            Rectangle().fill(BookTheme.inkRule).frame(height: 0.9)

            // Slot 1: Companion
            dossierSlotRow(
                label: "COMPANION",
                value: companionText,
                valueColor: v.companion.isEmpty ? BookTheme.handInkSoft.opacity(0.65) : (v.hasCompanion ? BookTheme.sageInk : BookTheme.handInk),
                isSolved: v.hasCompanion,
                clues: [],
                leads: [],
                localTargets: localTargets,
                extraNote: nil
            )

            Rectangle().fill(BookTheme.inkRule.opacity(0.55)).frame(height: 0.6)

            // Slot 2: Mantra
            dossierSlotRow(
                label: "MANTRA",
                value: mantraText,
                valueColor: v.mantra.isEmpty ? BookTheme.handInkSoft.opacity(0.65) : BookTheme.handInk,
                isSolved: !v.mantra.isEmpty,
                clues: mantraClues,
                leads: mantraLeads,
                localTargets: localTargets,
                extraNote: nil
            )

            Rectangle().fill(BookTheme.inkRule.opacity(0.55)).frame(height: 0.6)

            // Slot 3: Rune
            dossierSlotRow(
                label: "RUNE",
                value: v.hasRune ? "Found ✓" : "Unfound",
                valueColor: v.hasRune ? BookTheme.sageInk : BookTheme.handInkSoft.opacity(0.75),
                isSolved: v.hasRune,
                clues: runeClues,
                leads: runeLeads,
                localTargets: localTargets,
                extraNote: nil
            )

            Rectangle().fill(BookTheme.inkRule.opacity(0.55)).frame(height: 0.6)

            // Slot 4: Shrine & Hawkwind Standing
            dossierSlotRow(
                label: "SHRINE",
                value: shrineText,
                valueColor: v.isAvatar ? BookTheme.sageInk : (v.readyForShrine ? BookTheme.crimsonSeal : BookTheme.handInkSoft.opacity(0.75)),
                isSolved: v.isAvatar,
                clues: shrineClues,
                leads: shrineLeads,
                localTargets: localTargets,
                extraNote: v.hawkwindNote.isEmpty ? nil : ("Hawkwind", v.hawkwindNote)
            )

            Rectangle().fill(BookTheme.inkRule.opacity(0.55)).frame(height: 0.6)

            // Slot 5: Virtue Stone
            dossierSlotRow(
                label: stoneLabel,
                value: v.hasStone ? "Found ✓" : "Unfound",
                valueColor: v.hasStone ? BookTheme.sageInk : BookTheme.handInkSoft.opacity(0.75),
                isSolved: v.hasStone,
                clues: stoneClues,
                leads: stoneLeads,
                localTargets: localTargets,
                extraNote: nil
            )

            if !v.deeds.isEmpty {
                Rectangle().fill(BookTheme.inkRule.opacity(0.55)).frame(height: 0.6)
                VStack(alignment: .leading, spacing: 3) {
                    Text("DEEDS NOTED")
                        .font(BookFont.printSemiBold(9))
                        .tracking(0.9)
                        .foregroundStyle(BookTheme.inkMid)
                    ForEach(v.deeds) { deed in
                        HStack(alignment: .top, spacing: 5) {
                            Text(deed.isPositive ? "+" : "−")
                                .font(BookFont.hand(14.5))
                                .foregroundStyle(deed.isPositive ? BookTheme.sageInk : BookTheme.chalkRed)
                                .frame(width: 12)
                            Text(deed.text)
                                .font(BookFont.hand(14))
                                .foregroundStyle(deed.isPositive ? BookTheme.inkDark : BookTheme.chalkRed)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.vertical, 7)
            }

            Rectangle().fill(BookTheme.inkRule).frame(height: 0.9)
        }
    }

    private func dossierSlotRow(
        label: String,
        value: String,
        valueColor: Color,
        isSolved: Bool,
        clues: [CodexClueItem],
        leads: [CodexLeadItem],
        localTargets: Set<String>,
        extraNote: (speaker: String, text: String)?
    ) -> some View {
        // Avoid duplicating a lead's exact quote if it's already shown via leads
        let leadTexts = Set(leads.map { $0.text.lowercased() })
        let distinctClues = clues.filter { !leadTexts.contains($0.text.lowercased()) }

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(label)
                    .font(BookFont.printSemiBold(9.5))
                    .tracking(0.9)
                    .foregroundStyle(BookTheme.inkMid)
                    .frame(width: 96, alignment: .leading)

                Text(value)
                    .font(BookFont.hand(15.5))
                    .foregroundStyle(valueColor)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)
            }

            // Active leads attached directly to this slot (e.g. "Ask Cricket about Mantra")
            if !leads.isEmpty || !distinctClues.isEmpty || extraNote != nil {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(leads) { lead in
                        let highlight = !isSolved && !lead.completed
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(lead.completed ? "✓" : "→")
                                    .font(BookFont.hand(14.5))
                                    .foregroundStyle(lead.completed ? BookTheme.sageInk : BookTheme.crimsonSeal)
                                Text("Ask \(lead.targetName)" + (lead.topic.isEmpty ? "" : " about \(lead.topic.capitalized)"))
                                    .font(BookFont.hand(14.5))
                                    .strikethrough(lead.completed, color: BookTheme.handInkSoft)
                                    .foregroundStyle(lead.completed ? BookTheme.handInkSoft : BookTheme.crimsonSeal)
                                Spacer(minLength: 4)
                                if !lead.fromSpeaker.isEmpty {
                                    Text("— \(lead.fromSpeaker)")
                                        .font(BookFont.hand(12.5))
                                        .foregroundStyle(BookTheme.inkFaint)
                                }
                            }
                            Text("“\(lead.text)”")
                                .font(BookFont.printBody(13.5))
                                .foregroundStyle(lead.completed ? BookTheme.inkMid : BookTheme.inkDark)
                                .lineSpacing(3)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, highlight ? 8 : 6)
                        .padding(.vertical, highlight ? 5 : 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(highlight ? BookTheme.goldBright.opacity(0.16) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(highlight ? BookTheme.crimsonSeal.opacity(0.85) : BookTheme.inkRule)
                                .frame(width: highlight ? 2.5 : 1.5)
                        }
                    }

                    ForEach(distinctClues) { clue in
                        let highlight = !isSolved
                        let fromOtherTown = !clue.place.isEmpty && !localTargets.contains(BritanniaGazetteer.normalized(clue.place))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(highlight ? "★ \(clue.category.uppercased()) HINT" : "· \(clue.category.uppercased())")
                                    .font(BookFont.printSemiBold(8.8))
                                    .tracking(0.8)
                                    .foregroundStyle(highlight ? BookTheme.crimsonSeal : BookTheme.inkFaint)
                                if fromOtherTown {
                                    Button {
                                        tome.openPlace(matching: clue.place)
                                    } label: {
                                        Text([clue.speaker, clue.place].filter { !$0.isEmpty }.joined(separator: ", "))
                                            .font(BookFont.hand(13))
                                            .foregroundStyle(BookTheme.handInkSoft)
                                            .underline(true, color: BookTheme.handLine)
                                    }
                                    .buttonStyle(.plain)
                                } else if !clue.speaker.isEmpty {
                                    Text("· \(clue.speaker)")
                                        .font(BookFont.hand(13))
                                        .foregroundStyle(BookTheme.handInkSoft)
                                }
                            }
                            Text("“\(clue.text)”")
                                .font(BookFont.printBody(14))
                                .foregroundStyle(highlight ? BookTheme.inkDark : BookTheme.inkMid)
                                .lineSpacing(3)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, highlight ? 8 : 6)
                        .padding(.vertical, highlight ? 5 : 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(highlight ? BookTheme.goldBright.opacity(0.14) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(highlight ? BookTheme.crimsonSeal.opacity(0.85) : BookTheme.inkRule)
                                .frame(width: highlight ? 2.5 : 1.5)
                        }
                    }

                    if let extra = extraNote {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(extra.speaker)'s counsel:")
                                .font(BookFont.hand(12.5))
                                .foregroundStyle(BookTheme.handInkSoft)
                            Text("“\(extra.text)”")
                                .font(BookFont.hand(14.5))
                                .foregroundStyle(BookTheme.handInk)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, 8)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(BookTheme.handInk.opacity(0.4)).frame(width: 1.8)
                        }
                    }
                }
                .padding(.leading, 14)
            }
        }
        .padding(.vertical, 7)
    }

    // Fixed Town Directory Slot (Merchants, Wares & Apothecary)
    private func gazetteerTownDirectorySection(
        localTrades: [TradeSighting],
        apothecaryQuotes: [PlaceApothecaryQuote]
    ) -> some View {
        let hasAny = !localTrades.isEmpty || !apothecaryQuotes.isEmpty
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text("TOWN DIRECTORY · MERCHANTS & APOTHECARY")
                    .font(BookFont.printSemiBold(10))
                    .tracking(1.1)
                    .foregroundStyle(BookTheme.crimsonSeal)
                Spacer(minLength: 4)
                if !localTrades.isEmpty {
                    Button {
                        tome.openMerchants()
                    } label: {
                        Text("Compare all towns →")
                            .font(BookFont.hand(13))
                            .foregroundStyle(BookTheme.handInk)
                            .underline(true, color: BookTheme.handLine)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !hasAny {
                Text("No shops or apothecaries noted here yet.")
                    .font(BookFont.hand(14))
                    .foregroundStyle(BookTheme.handInkSoft.opacity(0.65))
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(BookTheme.inkRule.opacity(0.6)).frame(width: 1.5)
                    }
            } else {
                if !localTrades.isEmpty {
                    gazetteerLocalTradesSection(localTrades)
                }
                if !apothecaryQuotes.isEmpty {
                    let vendorName = apothecaryQuotes.first(where: { !$0.vendor.isEmpty })?.vendor ?? ""
                    let heading = vendorName.isEmpty ? "Apothecary:" : "Apothecary (\(vendorName)):"
                    VStack(alignment: .leading, spacing: 4) {
                        Text(heading)
                            .font(BookFont.hand(14))
                            .foregroundStyle(BookTheme.handInkSoft)
                        FlowWrapLayout(horizontalSpacing: 10, verticalSpacing: 3) {
                            ForEach(apothecaryQuotes, id: \.herbId) { q in
                                Button {
                                    tome.openHerbarium(herbId: q.herbId)
                                } label: {
                                    let priceStr = q.price > 0 ? " (\(q.isBest ? "★ " : "")\(q.price) gp)" : ""
                                    Text(q.herbName + priceStr)
                                        .font(BookFont.hand(14.5))
                                        .foregroundStyle(q.isBest ? BookTheme.sageInk : BookTheme.handInk)
                                        .underline(true, color: BookTheme.handLine)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.leading, 12)
                    .padding(.vertical, 3)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(BookTheme.sageInk.opacity(0.45))
                            .frame(width: 2)
                    }
                }
            }
        }
    }

    // =========================================================================
    // MARK: - CHAPTER III: TRAVELER'S CHRONICLE & FIELD NOTES
    // =========================================================================

    private var chronicleIndexView: some View {
        let people = journal.groupedPassagesByPerson
        return VStack(spacing: 0) {
            VStack(spacing: 6) {
                HStack {
                    Text("CHRONICLE")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.1)
                        .foregroundStyle(BookTheme.inkMid)
                    Spacer()
                    Text("\(journal.passages.count) entries")
                        .font(BookFont.hand(12))
                        .foregroundStyle(BookTheme.handInk)
                }

                // Filter ribbon
                HStack(spacing: 2.5) {
                    ForEach(PassageFilter.allCases) { f in
                        let sel = (journal.passageFilter == f)
                        Button {
                            journal.passageFilter = f
                            if case .fieldNotes = tome.chronicleTarget {
                                tome.chronicleTarget = .allPassages
                            }
                        } label: {
                            Text(f.rawValue)
                                .font(BookFont.magic(9.5, weight: sel ? .semibold : .regular))
                                .foregroundStyle(sel ? BookTheme.magicText : BookTheme.inkMid)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 3)
                                .background(sel ? BookTheme.magicSurface : BookTheme.parchmentCard.opacity(0.65))
                                .clipShape(RoundedRectangle(cornerRadius: 3.5))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Search box
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundStyle(BookTheme.inkFaint)
                    TextField("Search voices, places, notes…", text: $journal.searchText)
                        .textFieldStyle(.plain)
                        .font(BookFont.magic(11, weight: .regular))
                        .foregroundStyle(BookTheme.inkDark)
                        .focused($chronicleSearchFocused)
                    if !journal.searchText.isEmpty {
                        Button { journal.searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(BookTheme.inkFaint)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(BookTheme.parchmentCard.opacity(0.88))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BookTheme.inkRule, lineWidth: 0.8)
                )
            }
            .padding(9)

            Rectangle().fill(BookTheme.inkRule).frame(height: 1)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    chronicleIndexRow(
                        icon: "text.book.closed",
                        title: "Complete Chronicle",
                        subtitle: "\(journal.filteredPassages.count) matching passage\(journal.filteredPassages.count == 1 ? "" : "s")",
                        isSelected: tome.chronicleTarget == .allPassages
                    ) {
                        journal.editingNote = nil
                        tome.chronicleTarget = .allPassages
                    }

                    chronicleIndexRow(
                        icon: "pencil.line",
                        title: "Field Notebook",
                        subtitle: "\(journal.notes.count) personal note\(journal.notes.count == 1 ? "" : "s")",
                        isSelected: tome.chronicleTarget == .fieldNotes,
                        handwrittenAccent: true
                    ) {
                        journal.editingNote = nil
                        tome.chronicleTarget = .fieldNotes
                    }

                    if !people.isEmpty {
                        HStack(spacing: 6) {
                            Text("VOICES SPOKEN WITH")
                                .font(BookFont.printSemiBold(9.2))
                                .tracking(1.0)
                                .foregroundStyle(BookTheme.crimsonSeal)
                            Rectangle().fill(BookTheme.inkRule).frame(height: 0.7)
                        }
                        .padding(.horizontal, 10)
                        .padding(.top, 10)
                        .padding(.bottom, 3)

                        ForEach(people) { group in
                            let selected = (tome.chronicleTarget == .person(id: group.id))
                            Button {
                                journal.editingNote = nil
                                tome.chronicleTarget = .person(id: group.id)
                            } label: {
                                HStack(spacing: 6) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(group.speaker)
                                            .font(BookFont.printIndex(13, bold: selected))
                                            .foregroundStyle(BookTheme.inkDark)
                                            .lineLimit(1)
                                        if !group.place.isEmpty {
                                            Text(group.place)
                                                .font(BookFont.printItalic(10.5))
                                                .foregroundStyle(BookTheme.inkFaint)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    Text("\(group.passages.count)")
                                        .font(BookFont.magicMono(9, weight: .medium))
                                        .foregroundStyle(BookTheme.inkFaint)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4.5)
                                .background(selected ? BookTheme.goldMuted.opacity(0.24) : Color.clear)
                                .overlay(alignment: .leading) {
                                    if selected {
                                        Rectangle().fill(BookTheme.crimsonSeal).frame(width: 3)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    private func chronicleIndexRow(
        icon: String,
        title: String,
        subtitle: String,
        isSelected: Bool,
        handwrittenAccent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundStyle(isSelected ? BookTheme.parchmentCard : (handwrittenAccent ? BookTheme.handInk : BookTheme.crimsonSeal))
                    .frame(width: 22, height: 22)
                    .background(isSelected ? (handwrittenAccent ? BookTheme.handInk : BookTheme.crimsonSeal) : BookTheme.inkRule.opacity(0.28))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(handwrittenAccent ? BookFont.hand(14.5) : BookFont.printIndex(13.5, bold: isSelected))
                        .foregroundStyle(handwrittenAccent ? BookTheme.handInk : BookTheme.inkDark)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(BookFont.printItalic(10.5))
                        .foregroundStyle(BookTheme.inkFaint)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(isSelected ? BookTheme.goldMuted.opacity(0.24) : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(handwrittenAccent ? BookTheme.handInk : BookTheme.crimsonSeal).frame(width: 3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var chronicleReadingFolio: some View {
        switch tome.chronicleTarget {
        case .allPassages:
            completeChroniclePage
        case .fieldNotes:
            fieldNotebookPage
        case .person(let groupId):
            if let group = journal.groupedPassagesByPerson.first(where: { $0.id == groupId }) {
                singlePersonChroniclePage(group)
            } else {
                completeChroniclePage
            }
        }
    }

    private var completeChroniclePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Text("TRAVELER'S CHRONICLE")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.4)
                        .foregroundStyle(BookTheme.inkFaint)
                    Spacer()
                    HStack(spacing: 4) {
                        voiceFilterPill("By Person", active: journal.groupByPerson) {
                            journal.groupByPerson = true
                        }
                        voiceFilterPill("Timeline", active: !journal.groupByPerson) {
                            journal.groupByPerson = false
                        }
                    }
                }

                HStack(alignment: .center, spacing: 14) {
                    tomeDropCap(letter: "C", accent: BookTheme.leatherMid)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Traveler's Chronicle")
                            .font(BookFont.printTitle(26))
                            .foregroundStyle(BookTheme.inkDark)
                        Text("All conversations, rumors, and counsel witnessed on your journey.")
                            .font(BookFont.printItalic(13.5))
                            .foregroundStyle(BookTheme.inkMid)
                    }
                }

                tomeOrnamentalRule

                if journal.filteredPassages.isEmpty {
                    Text(journal.passages.isEmpty
                         ? "Speak with townsfolk, healers, sages, and seers across Britannia — their words will be set down here automatically."
                         : (journal.passageFilter == .clues
                            ? "No quest clues match this filter yet. Switch to All on the left folio to browse general conversation."
                            : "No chronicle entries match your current search."))
                        .font(BookFont.printItalic(14))
                        .foregroundStyle(BookTheme.inkFaint)
                        .lineSpacing(4)
                } else if journal.groupByPerson {
                    ForEach(journal.groupedPassagesByPerson) { group in
                        folioSpeakerProseBlock(group, showPlace: true)
                    }
                } else {
                    ForEach(journal.filteredPassages) { item in
                        folioSinglePassageLine(item, showSpeaker: true, showPlace: true)
                        if item.id != journal.filteredPassages.last?.id {
                            Rectangle().fill(BookTheme.inkRule.opacity(0.45)).frame(height: 0.6)
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    private func singlePersonChroniclePage(_ group: PersonPassageGroup) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Button {
                        tome.chronicleTarget = .allPassages
                    } label: {
                        Text("← Complete Chronicle")
                            .font(BookFont.hand(13.5))
                            .foregroundStyle(BookTheme.handInk)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if !group.place.isEmpty {
                        Button {
                            tome.openPlace(matching: group.place)
                        } label: {
                            Text("Open \(group.place) Folio →")
                                .font(BookFont.hand(13.5))
                                .foregroundStyle(BookTheme.handInk)
                                .underline(true, color: BookTheme.handLine)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(alignment: .center, spacing: 14) {
                    tomeDropCap(letter: String(group.speaker.prefix(1)), accent: BookTheme.crimsonSeal)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.speaker)
                            .font(BookFont.printTitle(26))
                            .foregroundStyle(BookTheme.inkDark)
                        if !group.place.isEmpty {
                            Text("Spoken with in \(group.place)")
                                .font(BookFont.printItalic(13.5))
                                .foregroundStyle(BookTheme.inkMid)
                        }
                    }
                }

                tomeOrnamentalRule

                ForEach(group.passages) { item in
                    folioSinglePassageLine(item, showSpeaker: false, showPlace: false)
                    if item.id != group.passages.last?.id {
                        Rectangle().fill(BookTheme.inkRule.opacity(0.45)).frame(height: 0.6)
                    }
                }
            }
            .padding(24)
        }
    }

    private var fieldNotebookPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Text("PERSONAL FIELD NOTEBOOK")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.4)
                        .foregroundStyle(BookTheme.inkFaint)
                    Spacer()
                    if journal.writable {
                        Button {
                            journal.beginNewStandaloneNote()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                Text("New Note")
                                    .font(BookFont.magic(10.5, weight: .semibold))
                            }
                            .foregroundStyle(BookTheme.parchmentCard)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(BookTheme.handInk)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(alignment: .center, spacing: 14) {
                    tomeDropCap(letter: "N", accent: BookTheme.handInk)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Field Notes")
                            .font(BookFont.printTitle(26))
                            .foregroundStyle(BookTheme.inkDark)
                        Text("Your own handwritten deductions, coordinates, and reminders.")
                            .font(BookFont.printItalic(13.5))
                            .foregroundStyle(BookTheme.inkMid)
                    }
                }

                tomeOrnamentalRule

                if journal.filteredNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(journal.notes.isEmpty
                             ? "Your notebook pages are still blank. Press ⌘N or click New Note above to jot deductions in your own hand, or click the quill beside any chronicle quote."
                             : "No field notes match your current search.")
                            .font(BookFont.hand(15.5))
                            .foregroundStyle(BookTheme.handInkSoft)
                            .lineSpacing(4)
                    }
                } else {
                    ForEach(journal.filteredNotes) { item in
                        let linked = item.passageIndex >= 0 ? journal.passage(forIndex: item.passageIndex) : nil
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                if let linked {
                                    Button {
                                        if !linked.place.isEmpty {
                                            tome.openPlace(matching: linked.place)
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "link")
                                                .font(.system(size: 9.5))
                                            Text(linked.speaker.isEmpty ? linked.source : "\(linked.speaker) · \(linked.place)")
                                                .font(BookFont.printSemiBold(11))
                                        }
                                        .foregroundStyle(BookTheme.inkMid)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Text("Field Note")
                                        .font(BookFont.hand(12.5))
                                        .foregroundStyle(BookTheme.handInkSoft)
                                }
                                Spacer()
                                Button {
                                    journal.beginEditingExistingNote(item)
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(BookTheme.handInkSoft)
                                }
                                .buttonStyle(.plain)
                                .disabled(!journal.writable)

                                Button {
                                    journal.deleteNote(id: item.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(BookTheme.chalkRed.opacity(0.75))
                                }
                                .buttonStyle(.plain)
                                .disabled(!journal.writable)
                            }

                            Text(item.text)
                                .font(BookFont.hand(16))
                                .foregroundStyle(BookTheme.handInk)
                                .lineSpacing(3.5)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)

                            if let linked {
                                Text("“\(linked.text.trimmingCharacters(in: .whitespacesAndNewlines))”")
                                    .font(BookFont.printItalic(12.5))
                                    .foregroundStyle(BookTheme.inkFaint)
                                    .lineLimit(3)
                            }
                        }
                        .padding(.leading, 12)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(BookTheme.handInk.opacity(0.45)).frame(width: 2.2)
                        }

                        if item.id != journal.filteredNotes.last?.id {
                            Rectangle().fill(BookTheme.handLine).frame(height: 0.7)
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    // MARK: - Inline Handwritten Note Composer (Stays Inside the Tome)

    private func tomeInlineNoteEditor(_ state: UltimatumJournalModel.NoteEditorState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(state.existingNoteId == 0 ? "NEW HANDWRITTEN NOTE" : "EDIT MARGIN NOTE")
                    .font(BookFont.printSemiBold(10.5))
                    .tracking(1.3)
                    .foregroundStyle(BookTheme.crimsonSeal)
                Spacer()
                Button("Cancel") {
                    journal.editingNote = nil
                }
                .font(BookFont.magic(11, weight: .medium))
                .foregroundStyle(BookTheme.inkMid)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(BookTheme.parchmentCard)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(BookTheme.inkRule, lineWidth: 0.8))
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                Button("Save Note") {
                    journal.commitNoteEdit(returnFocusToGame: false)
                }
                .font(BookFont.magic(11, weight: .semibold))
                .foregroundStyle(BookTheme.parchmentCard)
                .padding(.horizontal, 12)
                .padding(.vertical, 4.5)
                .background(BookTheme.handInk)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: .command)
            }

            tomeOrnamentalRule

            if let preview = state.passagePreview {
                Text("“\(preview)”")
                    .font(BookFont.printItalic(13.5))
                    .foregroundStyle(BookTheme.inkMid)
                    .lineSpacing(3)
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(BookTheme.inkRule).frame(width: 2)
                    }
            }

            TextEditor(text: Binding(
                get: { journal.editingNote?.draftText ?? "" },
                set: { newValue in
                    if var current = journal.editingNote {
                        current.draftText = newValue
                        journal.editingNote = current
                    }
                }
            ))
            .font(BookFont.hand(17))
            .foregroundStyle(BookTheme.handInk)
            .scrollContentBackground(.hidden)
            .padding(10)
            .background(BookTheme.parchmentCard.opacity(0.92))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(BookTheme.handInk.opacity(0.35), lineWidth: 0.9)
            )

            HStack {
                if state.existingNoteId != 0 {
                    Button {
                        journal.deleteNote(id: state.existingNoteId)
                    } label: {
                        Label("Delete Note", systemImage: "trash")
                            .font(BookFont.magic(11, weight: .medium))
                            .foregroundStyle(BookTheme.chalkRed)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("⌘↩ Save · Esc Cancel")
                    .font(BookFont.magic(10, weight: .regular))
                    .foregroundStyle(BookTheme.inkFaint)
            }
        }
        .padding(24)
    }

    // =========================================================================
    // MARK: - Shared Flowing Prose Components (Book-Like, Zero Card Bloat)
    // =========================================================================

    private func folioSpeakerProseBlock(_ group: PersonPassageGroup, showPlace: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(group.speaker)
                    .font(BookFont.printTitle(16.5))
                    .foregroundStyle(BookTheme.inkDark)
                if showPlace && !group.place.isEmpty {
                    Button {
                        tome.openPlace(matching: group.place)
                    } label: {
                        Text("· \(group.place)")
                            .font(BookFont.printItalic(12.5))
                            .foregroundStyle(BookTheme.crimsonSeal.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 7) {
                ForEach(group.passages) { item in
                    folioSinglePassageLine(item, showSpeaker: false, showPlace: false)
                }
            }
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                Rectangle().fill(BookTheme.inkRule.opacity(0.7)).frame(width: 1.4)
            }
        }
        .padding(.bottom, 6)
    }

    private func folioSinglePassageLine(_ item: JournalPassageItem, showSpeaker: Bool, showPlace: Bool) -> some View {
        let attached = journal.note(forPassage: item.id)
        let cleanedText = item.text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 5) {
                if showSpeaker {
                    Text(item.speaker.isEmpty ? item.source : item.speaker)
                        .font(BookFont.printTitle(14.5))
                        .foregroundStyle(BookTheme.inkDark)
                }
                if showPlace && !item.place.isEmpty {
                    Button {
                        tome.openPlace(matching: item.place)
                    } label: {
                        Text(item.place)
                            .font(BookFont.printItalic(12))
                            .foregroundStyle(BookTheme.crimsonSeal.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
                if item.isQuestClue {
                    let topicBadge = (!item.topic.isEmpty && item.topic.lowercased() != "introduction")
                        ? "★ \(item.topic.uppercased()) HINT"
                        : "★ IMPORTANT HINT"
                    Text(topicBadge)
                        .font(BookFont.printSemiBold(8.8))
                        .tracking(0.8)
                        .foregroundStyle(BookTheme.crimsonSeal)
                } else if !item.topic.isEmpty && item.topic.lowercased() != "introduction" {
                    Text(item.topic.uppercased())
                        .font(BookFont.printSemiBold(9))
                        .tracking(0.8)
                        .foregroundStyle(BookTheme.inkFaint)
                }

                Spacer()

                Button {
                    journal.toggleFavorite(passageIndex: item.id)
                } label: {
                    Image(systemName: item.favorite ? "star.fill" : "star")
                        .font(.system(size: 11))
                        .foregroundStyle(item.favorite ? BookTheme.goldMuted : BookTheme.inkFaint.opacity(0.55))
                }
                .buttonStyle(.plain)
                .disabled(!journal.writable)
                .help(item.favorite ? "Remove Bookmark" : "Bookmark Remark")

                Button {
                    journal.beginEditingNote(forPassage: item)
                } label: {
                    Image(systemName: attached != nil ? "pencil.tip.crop.circle.badge.plus" : "pencil.tip")
                        .font(.system(size: 11.5))
                        .foregroundStyle(attached != nil ? BookTheme.handInk : BookTheme.inkFaint.opacity(0.65))
                }
                .buttonStyle(.plain)
                .disabled(!journal.writable)
                .help(attached != nil ? "Edit Margin Note" : "Jot a Margin Note")
            }

            Text("“\(cleanedText)”")
                .font(BookFont.printBody(14.5))
                .foregroundStyle(BookTheme.inkDark)
                .lineSpacing(3.5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if let attached {
                Text("✎ \(attached.text)")
                    .font(BookFont.hand(15))
                    .foregroundStyle(BookTheme.handInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 8)
                    .onTapGesture {
                        journal.beginEditingNote(forPassage: item)
                    }
            }
        }
        .padding(.horizontal, item.isQuestClue ? 8 : 0)
        .padding(.vertical, item.isQuestClue ? 5 : 0)
        .background(item.isQuestClue ? BookTheme.goldBright.opacity(0.13) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(alignment: .leading) {
            if item.isQuestClue {
                Rectangle()
                    .fill(BookTheme.crimsonSeal.opacity(0.8))
                    .frame(width: 2.5)
            }
        }
    }

    private func tomeClueQuote(_ clue: CodexClueItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(clue.category.uppercased())
                    .font(BookFont.printSemiBold(8.8))
                    .tracking(0.7)
                    .foregroundStyle(BookTheme.crimsonSeal)
                Text("·").foregroundStyle(BookTheme.inkFaint)
                if !clue.place.isEmpty {
                    Button {
                        tome.openPlace(matching: clue.place)
                    } label: {
                        Text([clue.speaker, clue.place].filter { !$0.isEmpty }.joined(separator: ", "))
                            .font(BookFont.hand(13))
                            .foregroundStyle(BookTheme.handInkSoft)
                            .underline(true, color: BookTheme.handLine)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(clue.speaker)
                        .font(BookFont.hand(13))
                        .foregroundStyle(BookTheme.handInkSoft)
                }
            }
            Text("“\(clue.text)”")
                .font(BookFont.printBody(14))
                .foregroundStyle(BookTheme.inkDark)
                .lineSpacing(3.5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tomeLeadLine(_ lead: CodexLeadItem) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text(lead.completed ? "✓" : "→")
                .font(BookFont.hand(15))
                .foregroundStyle(lead.completed ? BookTheme.sageInk : BookTheme.handInk)
            VStack(alignment: .leading, spacing: 2) {
                Text("Ask \(lead.targetName)" + (lead.topic.isEmpty ? "" : " about \(lead.topic.capitalized)"))
                    .font(BookFont.hand(15))
                    .strikethrough(lead.completed, color: BookTheme.handInkSoft)
                    .foregroundStyle(lead.completed ? BookTheme.handInkSoft : BookTheme.handInk)
                Text("“\(lead.text)”")
                    .font(BookFont.printItalic(12.5))
                    .foregroundStyle(BookTheme.inkMid)
                    .fixedSize(horizontal: false, vertical: true)
                if !lead.fromSpeaker.isEmpty || !lead.fromPlace.isEmpty {
                    Button {
                        if !lead.fromPlace.isEmpty {
                            tome.openPlace(matching: lead.fromPlace)
                        }
                    } label: {
                        Text("— \([lead.fromSpeaker, lead.fromPlace].filter { !$0.isEmpty }.joined(separator: ", "))")
                            .font(BookFont.hand(12.5))
                            .foregroundStyle(BookTheme.inkFaint)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.leading, 10)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(lead.completed ? BookTheme.sageInk.opacity(0.45) : BookTheme.handInk.opacity(0.45))
                .frame(width: 2)
        }
    }

    // =========================================================================
    // MARK: - Cross-Reference Helpers (Intentionally Duplicating Data into Folios)
    // =========================================================================

    private func passagesForPlace(_ place: GazetteerPlace) -> [JournalPassageItem] {
        let targets = Set(place.matchNames.map { BritanniaGazetteer.normalized($0) })
        return journal.passages.filter { item in
            let p = BritanniaGazetteer.normalized(item.place)
            return targets.contains(p)
        }
    }

    private struct PlaceApothecaryQuote {
        let herbId: Int
        let herbName: String
        let vendor: String
        let price: Int
        let isBest: Bool
    }

    private func apothecaryQuotesForPlace(_ place: GazetteerPlace) -> [PlaceApothecaryQuote] {
        let targets = Set(place.matchNames.map { BritanniaGazetteer.normalized($0) })
        var out: [PlaceApothecaryQuote] = []
        for herb in refModel.herbarium {
            if let shop = herb.shops.first(where: { targets.contains(BritanniaGazetteer.normalized($0.place)) }) {
                let pricedCount = herb.shops.filter { $0.price > 0 }.count
                let isBest = (pricedCount >= 2 && shop.price > 0 && shop.price == herb.lowestQuotedPrice)
                out.append(PlaceApothecaryQuote(
                    herbId: herb.id,
                    herbName: herb.name,
                    vendor: shop.vendor,
                    price: shop.price,
                    isBest: isBest
                ))
            }
        }
        return out
    }

    private func tradeSightingsForPlace(_ place: GazetteerPlace) -> [TradeSighting] {
        let targets = Set(place.matchNames.map { BritanniaGazetteer.normalized($0) })
        return refModel.tradeSightings.filter { targets.contains(BritanniaGazetteer.normalized($0.place)) }
    }

    private func isBestTradePrice(_ sighting: TradeSighting) -> Bool {
        guard sighting.price > 0 else { return false }
        let peers = refModel.tradeSightings.filter {
            $0.category == sighting.category && $0.item == sighting.item && $0.price > 0
        }
        guard peers.count >= 2, let lowest = peers.map(\.price).min() else { return false }
        return sighting.price == lowest
    }

    private func gazetteerLocalTradesSection(_ sightings: [TradeSighting]) -> some View {
        let categoriesPresent = TradeCategory.allCases.filter { cat in
            sightings.contains(where: { $0.category == cat })
        }

        return VStack(alignment: .leading, spacing: 5) {
            ForEach(categoriesPresent) { cat in
                let items = sightings.filter { $0.category == cat }
                let shopName = items.first(where: { !$0.shop.isEmpty })?.shop ?? ""

                if cat == .healer {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("Healer:")
                            .font(BookFont.hand(14))
                            .foregroundStyle(BookTheme.handInkSoft)
                        Text(shopName.isEmpty ? "Available" : shopName)
                            .font(BookFont.hand(14.5))
                            .foregroundStyle(BookTheme.handInk)
                    }
                } else {
                    let heading = shopName.isEmpty ? "\(cat.sectionTitle):" : "\(shopName):"
                    let summary = items.map { s -> String in
                        if s.price > 0 {
                            let mark = isBestTradePrice(s) ? "★ " : ""
                            if s.item.hasSuffix(")") {
                                return "\(s.item) · \(mark)\(s.price) gp"
                            }
                            return "\(s.item) (\(mark)\(s.price) gp)"
                        }
                        return s.item
                    }.joined(separator: ", ")

                    (Text(heading + " ")
                        .font(BookFont.hand(14))
                        .foregroundStyle(BookTheme.handInkSoft)
                    + Text(summary)
                        .font(BookFont.hand(14.5))
                        .foregroundStyle(BookTheme.handInk))
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, 12)
        .padding(.vertical, 3)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(BookTheme.handInk.opacity(0.45))
                .frame(width: 2)
        }
    }

    private func isInterestingPassage(_ item: JournalPassageItem, virtue: CodexVirtueItem?) -> Bool {
        if item.isQuestClue || item.favorite || item.noteId != 0 {
            return true
        }
        let lowerTopic = item.topic.lowercased()
        if lowerTopic == "bye" || lowerTopic == "health" || lowerTopic == "look" {
            return false
        }
        let lowerText = item.text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if lowerText.contains("cannot help thee with that") ||
           lowerText.contains("i am fine") ||
           lowerText.contains("i am well") ||
           lowerText.contains("feel great") ||
           lowerText == "fine." ||
           lowerText == "good." ||
           lowerText == "well." {
            return false
        }
        // Always include companion / Lord British / Hawkwind substantive remarks
        let speakerLower = item.speaker.lowercased()
        if speakerLower.contains("lord british") || speakerLower.contains("hawkwind") {
            return true
        }
        if let comp = virtue?.companion.lowercased(), !comp.isEmpty {
            let cleanComp = comp.replacingOccurrences(of: " (you)", with: "").trimmingCharacters(in: .whitespaces)
            if !cleanComp.isEmpty && speakerLower.contains(cleanComp) {
                return true
            }
        }
        // Include notable keyword mentions in prose (without flooding Notable with casual chatter)
        let interestingTokens = ["rune", "mantra", "shrine", "stone", "bell", "book", "candle",
                                 "codex", "abyss", "mandrake", "nightshade", "sextant", "horn",
                                 "wheel", "skull", "mystic", "balloon", "join", "avatar",
                                 "buried", "end of a hall", "end of the hall", "knows of",
                                 "ask ", "moongate", "trammel", "felucca"]
        return interestingTokens.contains(where: { lowerText.contains($0) })
    }

    private func speakerGroups(from items: [JournalPassageItem], virtue: CodexVirtueItem?, notableOnly: Bool) -> [PersonPassageGroup] {
        let filtered = notableOnly ? items.filter { isInterestingPassage($0, virtue: virtue) } : items
        var order: [String] = []
        var buckets: [String: (speaker: String, place: String, items: [JournalPassageItem])] = [:]
        for item in filtered {
            let sp = item.speaker.isEmpty ? item.source : item.speaker
            let pl = item.place
            let key = "\(pl)::\(sp)"
            if buckets[key] == nil {
                order.append(key)
                buckets[key] = (sp, pl, [])
            }
            buckets[key]?.items.append(item)
        }
        // Keep speakers in stable chronological order so the folio doesn't shuffle as you play
        return order.compactMap { key -> PersonPassageGroup? in
            guard let b = buckets[key] else { return nil }
            return PersonPassageGroup(speaker: b.speaker, place: b.place, passages: b.items)
        }
    }

    private func cluesHeardElsewhere(for place: GazetteerPlace, virtue: CodexVirtueItem?, excludeVirtueClues: Bool = false) -> [CodexClueItem] {
        let targets = Set(place.matchNames.map { BritanniaGazetteer.normalized($0) })
        var results: [CodexClueItem] = []
        var seen = Set<String>()

        if !excludeVirtueClues, let virtue {
            for clue in virtue.clues {
                let p = BritanniaGazetteer.normalized(clue.place)
                if !targets.contains(p) && seen.insert(clue.id).inserted {
                    results.append(clue)
                }
            }
        }
        // Also pick up any Great Quest clues mentioning this place by name from elsewhere
        let placeNeedle = place.name.lowercased()
        if placeNeedle.count >= 4 {
            for qItem in journal.codexQuestItems where qItem.discovered {
                for clue in qItem.clues {
                    let p = BritanniaGazetteer.normalized(clue.place)
                    if !targets.contains(p) && clue.text.lowercased().contains(placeNeedle) && seen.insert(clue.id).inserted {
                        results.append(clue)
                    }
                }
            }
        }
        return results
    }

    private func leadsRelated(to place: GazetteerPlace, virtue: CodexVirtueItem?, localSpeakers: Set<String>) -> [CodexLeadItem] {
        let targets = Set(place.matchNames.map { BritanniaGazetteer.normalized($0) })
        let placeNeedle = place.name.lowercased()
        let virtueNeedle = virtue?.name.lowercased() ?? ""
        return journal.codexLeads.filter { lead in
            if targets.contains(BritanniaGazetteer.normalized(lead.fromPlace)) { return true }
            if localSpeakers.contains(lead.targetName.lowercased()) { return true }
            let lowerText = lead.text.lowercased()
            if placeNeedle.count >= 4 && lowerText.contains(placeNeedle) { return true }
            if !virtueNeedle.isEmpty && lowerText.contains(virtueNeedle) { return true }
            return false
        }
    }

    // MARK: - Illuminated Ornaments

    private func tomeDropCap(letter: String, accent: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(
                    LinearGradient(
                        colors: [accent, accent.opacity(0.84)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: 2.5)
                .stroke(BookTheme.goldBright.opacity(0.85), lineWidth: 1.2)
                .padding(3.5)
            Text(letter.uppercased())
                .font(BookFont.printDropCap(33))
                .foregroundStyle(BookTheme.goldBright)
                .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
        }
        .frame(width: 52, height: 52)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BookTheme.inkDark.opacity(0.5), lineWidth: 0.8)
        )
    }

    private var tomeOrnamentalRule: some View {
        HStack(spacing: 8) {
            Rectangle().fill(BookTheme.inkRule).frame(height: 0.9)
            Text("❖")
                .font(.system(size: 10))
                .foregroundStyle(BookTheme.goldMuted)
            Rectangle().fill(BookTheme.inkRule).frame(height: 0.9)
        }
    }

    private func tomePageTurnButton(icon: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(disabled ? BookTheme.inkFaint.opacity(0.35) : BookTheme.inkMid)
                .frame(width: 24, height: 22)
                .background(BookTheme.parchmentCard.opacity(disabled ? 0.35 : 0.85))
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BookTheme.inkRule.opacity(disabled ? 0.35 : 0.9), lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func voiceFilterPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(BookFont.magic(9.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? BookTheme.magicText : BookTheme.inkMid)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(active ? BookTheme.magicSurface : BookTheme.parchmentEdge.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    private func tomeStatusPill(_ letter: String, active: Bool, activeColor: Color, help: String) -> some View {
        Text(letter)
            .font(BookFont.magicMono(9.5, weight: .bold))
            .frame(width: 18, height: 18)
            .background(active ? BookTheme.magicSurface : BookTheme.parchmentEdge.opacity(0.6))
            .foregroundStyle(active ? activeColor : BookTheme.inkFaint.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 3.5))
            .overlay(
                RoundedRectangle(cornerRadius: 3.5)
                    .stroke(active ? activeColor.opacity(0.5) : BookTheme.inkRule.opacity(0.6), lineWidth: 0.7)
            )
            .help(help + (active ? " (Found)" : " (Not yet found)"))
    }

    private func tomeLiveChip(_ title: String, icon: String?, color: Color) -> some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 8.5))
            }
            Text(title)
                .font(BookFont.magic(9, weight: .bold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2)
        .background(BookTheme.magicSurface)
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(color.opacity(0.5), lineWidth: 0.7)
        )
    }
}

// MARK: - C Bridge Hooks for Companion Tome

@_cdecl("zu4_swift_tome_select_grimoire")
public func zu4_swift_tome_select_grimoire() {
    MainActor.assumeIsolated {
        UltimatumTomeModel.shared.selectChapter(.grimoire)
    }
}

@_cdecl("zu4_swift_tome_select_history")
public func zu4_swift_tome_select_history() {
    MainActor.assumeIsolated {
        let tome = UltimatumTomeModel.shared
        tome.selectChapter(tome.lastHistoryChapter)
    }
}

@_cdecl("zu4_swift_tome_is_magic_chapter")
public func zu4_swift_tome_is_magic_chapter() -> Int32 {
    MainActor.assumeIsolated {
        UltimatumTomeModel.shared.chapter.isMagicVolume ? 1 : 0
    }
}
