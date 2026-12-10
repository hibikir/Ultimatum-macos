import AppKit
import Combine
import CoreGraphics
import Foundation
import SwiftUI

struct AtlasLandmarkItem: Identifiable, Equatable {
    var id: String { "\(name)::\(x)::\(y)" }
    let name: String
    let subtitle: String
    let kind: Int // 0 = Castle/Keep, 1 = Virtue Town, 2 = Village, 3 = Dungeon
    let x: Int
    let y: Int
}

enum GrimoireMode: Int, CaseIterable, Identifiable {
    case manual = 0
    case alchemist = 1
    case openRef = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .manual: return "Manual"
        case .alchemist: return "Alchemist"
        case .openRef: return "Open Ref"
        }
    }

    var description: String {
        switch self {
        case .manual:
            return "1985 Manual — 23 spells woven into treatise prose; Gate, Resurrect & Undead left as mysteries; numeric MP recorded when cast."
        case .alchemist:
            return "Alchemist Hard Mode — 4 worked examples; deduce the remaining 22 formulas from Herbarium essences; numeric MP recorded when cast."
        case .openRef:
            return "Open Reference — all 26 formulas, quick-mixing, and exact MP costs revealed immediately."
        }
    }
}

struct SpellbookEntry: Identifiable, Equatable {
    let id: Int
    let letter: String
    let name: String
    let mp: Int
    let reagentsMask: UInt8
    let contextLabel: String
    let summary: String
    let manualProse: String
    let grimoireHint: String
    let exertion: String
    let exertionNote: String
    let school: String
    let mixedCount: Int
    let canMixNow: Bool
    let maxMixCount: Int
    let slotCount: Int
    let isKnown: Bool
    let isWorkedExample: Bool
    let isMystery: Bool
    let isMpKnown: Bool
    let failedMasks: [UInt8]
    let personalNote: String
}

struct ReagentShopSighting: Identifiable, Equatable {
    var id: String { place }
    let place: String
    let vendor: String
    let price: Int // 0 = seen on shelf (price not yet asked), >0 = exact gold price quoted
}

struct ReagentHarvestSighting: Identifiable, Equatable {
    var id: String { "\(x)::\(y)" }
    let x: Int
    let y: Int
    let label: String
}

struct HerbariumEntry: Identifiable, Equatable {
    let id: Int
    let name: String
    let essence: String
    let lore: String
    let isRare: Bool
    let shops: [ReagentShopSighting]
    let harvests: [ReagentHarvestSighting]
    let personalNote: String

    var lowestQuotedPrice: Int? {
        shops.filter { $0.price > 0 }.map(\.price).min()
    }
}

enum TradeCategory: Int, CaseIterable, Identifiable {
    case weapon = 0
    case armour = 1
    case guild = 2
    case food = 3
    case inn = 4
    case stables = 5
    case healer = 6

    var id: Int { rawValue }

    var sectionTitle: String {
        switch self {
        case .weapon: return "Weapons"
        case .armour: return "Armour"
        case .guild: return "Guild Gear"
        case .food: return "Provisions"
        case .inn: return "Inns & Lodging"
        case .stables: return "Stables"
        case .healer: return "Healers"
        }
    }

    var shortLabel: String {
        switch self {
        case .weapon: return "Weapon"
        case .armour: return "Armour"
        case .guild: return "Guild"
        case .food: return "Food"
        case .inn: return "Inn"
        case .stables: return "Stables"
        case .healer: return "Healer"
        }
    }
}

struct TradeSighting: Identifiable, Equatable {
    var id: String { "\(category.rawValue)::\(item)::\(place)" }
    let category: TradeCategory
    let item: String
    let place: String
    let shop: String
    let price: Int // 0 = seen on shelf/offered, >0 = quoted gp
}

let kMoongateTownNames: [String] = [
    "Moonglow",
    "Britain",
    "Jhelom",
    "Yew",
    "Minoc",
    "Trinsic",
    "Skara Brae",
    "Magincia"
]

func moongatePhaseSymbol(_ phase: Int) -> String {
    let symbols = ["🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘"]
    let idx = ((phase % 8) + 8) % 8
    return symbols[idx]
}

func moongatePhaseName(_ phase: Int) -> String {
    let names = ["New Moon", "Waxing Crescent", "First Quarter", "Waxing Gibbous",
                 "Full Moon", "Waning Gibbous", "Last Quarter", "Waning Crescent"]
    let idx = ((phase % 8) + 8) % 8
    return names[idx]
}

func moongateTownName(_ phase: Int) -> String {
    let idx = ((phase % 8) + 8) % 8
    return kMoongateTownNames[idx]
}

private func refCString<T>(_ tuple: T) -> String {
    var copy = tuple
    return withUnsafePointer(to: &copy) { ptr in
        ptr.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) { cPtr in
            String(cString: cPtr)
        }
    }
}

@MainActor
final class UltimatumReferenceModel: ObservableObject {
    static let shared = UltimatumReferenceModel()

    @Published var worldMapImage: NSImage? = nil
    @Published var hasWorld: Bool = false
    @Published var hasSextant: Bool = false
    @Published var positionKnown: Bool = false
    @Published var playerX: Int = 0
    @Published var playerY: Int = 0
    @Published var inSubmap: Bool = false
    @Published var trammelPhase: Int = 0
    @Published var feluccaPhase: Int = 0
    @Published var moongateCoords: [(Int, Int)] = Array(repeating: (0, 0), count: 8)
    @Published var nearestLandmark: String = ""
    @Published var nearestSummary: String = ""
    @Published var landmarks: [AtlasLandmarkItem] = []

    @Published var spells: [SpellbookEntry] = []
    @Published var herbarium: [HerbariumEntry] = []
    @Published var tradeSightings: [TradeSighting] = []
    @Published var grimoireKnownCount: Int = 4
    @Published var grimoireMode: GrimoireMode = .manual
    @Published var openReferenceMode: Bool = false
    @Published var canMixInCurrentMode: Bool = false

    private init() {
        refresh()
    }

    func ensureWorldMapLoaded() {
        if worldMapImage != nil { return }
        let width = 256
        let height = 256
        let byteCount = width * height * 4
        var buffer = [UInt8](repeating: 0, count: byteCount)
        let ok = buffer.withUnsafeMutableBytes { rawBuf -> Int32 in
            guard let base = rawBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return 0 }
            return zu4_desktop_world_map_rgba(base, Int32(byteCount))
        }
        guard ok != 0 else { return }

        let data = Data(buffer)
        guard let provider = CGDataProvider(data: data as CFData) else { return }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        if let cgImg = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) {
            worldMapImage = NSImage(cgImage: cgImg, size: NSSize(width: width, height: height))
        }
    }

    func refresh() {
        ensureWorldMapLoaded()

        var raw = Zu4DesktopAtlasState()
        zu4_desktop_get_atlas_state(&raw)
        hasWorld = raw.hasWorld != 0
        hasSextant = raw.hasSextant != 0
        positionKnown = raw.positionKnown != 0
        playerX = Int(raw.playerX)
        playerY = Int(raw.playerY)
        inSubmap = raw.inSubmap != 0
        trammelPhase = Int(raw.trammelPhase)
        feluccaPhase = Int(raw.feluccaPhase)
        nearestLandmark = refCString(raw.nearestLandmark)
        nearestSummary = refCString(raw.nearestSummary)

        var gates: [(Int, Int)] = []
        withUnsafePointer(to: &raw.moongateX) { xPtr in
            withUnsafePointer(to: &raw.moongateY) { yPtr in
                xPtr.withMemoryRebound(to: Int32.self, capacity: 8) { xs in
                    yPtr.withMemoryRebound(to: Int32.self, capacity: 8) { ys in
                        for i in 0..<8 {
                            gates.append((Int(xs[i]), Int(ys[i])))
                        }
                    }
                }
            }
        }
        moongateCoords = gates

        let lmCount = Int(raw.landmarkCount)
        var loadedLandmarks: [AtlasLandmarkItem] = []
        loadedLandmarks.reserveCapacity(lmCount)
        withUnsafePointer(to: &raw.landmarks) { ptr in
            ptr.withMemoryRebound(to: Zu4DesktopLandmark.self, capacity: 24) { arr in
                for i in 0..<min(lmCount, 24) {
                    let item = arr[i]
                    loadedLandmarks.append(AtlasLandmarkItem(
                        name: refCString(item.name),
                        subtitle: refCString(item.subtitle),
                        kind: Int(item.kind),
                        x: Int(item.x),
                        y: Int(item.y)
                    ))
                }
            }
        }
        landmarks = loadedLandmarks

        var loadedSpells: [SpellbookEntry] = []
        loadedSpells.reserveCapacity(26)
        for i in 0..<26 {
            var sp = Zu4DesktopSpellInfo()
            if zu4_desktop_get_spell_info(Int32(i), &sp) != 0 {
                let letter = String(UnicodeScalar(UInt8(bitPattern: sp.letter)))
                let fCount = Int(zu4_grimoire_failed_count(Int32(i)))
                var failed: [UInt8] = []
                failed.reserveCapacity(fCount)
                for fi in 0..<fCount {
                    failed.append(zu4_grimoire_failed_mask_at(Int32(i), Int32(fi)))
                }
                let manualProse = zu4_grimoire_spell_manual_prose(Int32(i)).map { String(cString: $0) } ?? ""
                let hint = zu4_grimoire_spell_hint(Int32(i)).map { String(cString: $0) } ?? ""
                let exertion = zu4_grimoire_spell_exertion(Int32(i)).map { String(cString: $0) } ?? ""
                let exertionNote = zu4_grimoire_spell_exertion_note(Int32(i)).map { String(cString: $0) } ?? ""
                let school = zu4_grimoire_spell_school(Int32(i)).map { String(cString: $0) } ?? ""
                let note = zu4_grimoire_spell_note(Int32(i)).map { String(cString: $0) } ?? ""
                loadedSpells.append(SpellbookEntry(
                    id: Int(sp.index),
                    letter: letter,
                    name: refCString(sp.name),
                    mp: Int(sp.mp),
                    reagentsMask: sp.reagentsMask,
                    contextLabel: refCString(sp.contextLabel),
                    summary: refCString(sp.summary),
                    manualProse: manualProse,
                    grimoireHint: hint,
                    exertion: exertion,
                    exertionNote: exertionNote,
                    school: school,
                    mixedCount: Int(sp.mixedCount),
                    canMixNow: sp.canMixNow != 0,
                    maxMixCount: Int(sp.maxMixCount),
                    slotCount: Int(sp.slotCount),
                    isKnown: zu4_grimoire_is_known(Int32(i)) != 0,
                    isWorkedExample: zu4_grimoire_is_worked_example(Int32(i)) != 0,
                    isMystery: zu4_grimoire_is_mystery_spell(Int32(i)) != 0,
                    isMpKnown: zu4_grimoire_is_mp_known(Int32(i)) != 0,
                    failedMasks: failed,
                    personalNote: note
                ))
            }
        }
        spells = loadedSpells
        grimoireKnownCount = Int(zu4_grimoire_known_count())
        grimoireMode = GrimoireMode(rawValue: Int(zu4_grimoire_mode())) ?? .manual
        openReferenceMode = (grimoireMode == .openRef)
        canMixInCurrentMode = zu4_desktop_can_mix_now() != 0

        let names = ["Sulfurous Ash", "Ginseng", "Garlic", "Spider Silk",
                     "Blood Moss", "Black Pearl", "Nightshade", "Mandrake Root"]
        var loadedHerbs: [HerbariumEntry] = []
        loadedHerbs.reserveCapacity(8)
        for r in 0..<8 {
            let ess = zu4_grimoire_reagent_essence(Int32(r)).map { String(cString: $0) } ?? ""
            let lore = zu4_grimoire_reagent_lore(Int32(r)).map { String(cString: $0) } ?? ""
            let note = zu4_grimoire_reagent_note(Int32(r)).map { String(cString: $0) } ?? ""

            let shopCount = Int(zu4_grimoire_reagent_shop_count(Int32(r)))
            var shops: [ReagentShopSighting] = []
            shops.reserveCapacity(shopCount)
            for si in 0..<shopCount {
                var rawShop = Zu4ReagentShop()
                if zu4_grimoire_reagent_shop_at(Int32(r), Int32(si), &rawShop) != 0 {
                    shops.append(ReagentShopSighting(
                        place: rawShop.place.map { String(cString: $0) } ?? "",
                        vendor: rawShop.vendor.map { String(cString: $0) } ?? "",
                        price: Int(rawShop.price)
                    ))
                }
            }

            let harvestCount = Int(zu4_grimoire_reagent_harvest_count(Int32(r)))
            var harvests: [ReagentHarvestSighting] = []
            harvests.reserveCapacity(harvestCount)
            for hi in 0..<harvestCount {
                var rawHv = Zu4ReagentHarvest()
                if zu4_grimoire_reagent_harvest_at(Int32(r), Int32(hi), &rawHv) != 0 {
                    harvests.append(ReagentHarvestSighting(
                        x: Int(rawHv.x),
                        y: Int(rawHv.y),
                        label: rawHv.label.map { String(cString: $0) } ?? ""
                    ))
                }
            }

            loadedHerbs.append(HerbariumEntry(
                id: r,
                name: names[r],
                essence: ess,
                lore: lore,
                isRare: r >= 6,
                shops: shops,
                harvests: harvests,
                personalNote: note
            ))
        }
        herbarium = loadedHerbs

        let tradeCount = Int(zu4_codex_trade_count())
        var loadedTrades: [TradeSighting] = []
        loadedTrades.reserveCapacity(tradeCount)
        for ti in 0..<tradeCount {
            var rawTrade = Zu4TradeItem()
            if zu4_codex_trade_at(Int32(ti), &rawTrade) != 0,
               let cat = TradeCategory(rawValue: Int(rawTrade.category)) {
                loadedTrades.append(TradeSighting(
                    category: cat,
                    item: rawTrade.item.map { String(cString: $0) } ?? "",
                    place: rawTrade.place.map { String(cString: $0) } ?? "",
                    shop: rawTrade.shop.map { String(cString: $0) } ?? "",
                    price: Int(rawTrade.price)
                ))
            }
        }
        tradeSightings = loadedTrades
    }

    func setGrimoireMode(_ mode: GrimoireMode) {
        zu4_grimoire_set_mode(Int32(mode.rawValue))
        refresh()
    }

    func toggleOpenReferenceMode() {
        setGrimoireMode(grimoireMode == .openRef ? .manual : .openRef)
    }

    func mixSpell(_ spellId: Int, count: Int) {
        _ = zu4_desktop_mix_spell(Int32(spellId), Int32(count))
        refresh()
        UltimatumUiStateModel.shared.refresh()
    }

    func experimentSpell(_ spellId: Int, reagentMask: UInt8) -> Int {
        let result = Int(zu4_desktop_experiment_spell(Int32(spellId), reagentMask))
        refresh()
        UltimatumUiStateModel.shared.refresh()
        return result
    }

    func saveSpellNote(_ spellId: Int, note: String) {
        note.trimmingCharacters(in: .whitespacesAndNewlines).withCString { cStr in
            zu4_grimoire_set_spell_note(Int32(spellId), cStr)
        }
        refresh()
    }

    func saveReagentNote(_ herbId: Int, note: String) {
        note.trimmingCharacters(in: .whitespacesAndNewlines).withCString { cStr in
            zu4_grimoire_set_reagent_note(Int32(herbId), cStr)
        }
        refresh()
    }

    var nearestMoongatePhase: Int {
        guard hasWorld else { return 0 }
        var best = 0
        var bestD2 = Int.max
        for p in 0..<8 {
            let (gx, gy) = moongateCoords[p]
            var dx = gx - playerX
            var dy = gy - playerY
            if dx > 128 { dx -= 256 }
            if dx < -128 { dx += 256 }
            if dy > 128 { dy -= 256 }
            if dy < -128 { dy += 256 }
            let d2 = dx * dx + dy * dy
            if d2 < bestD2 {
                bestD2 = d2
                best = p
            }
        }
        return best
    }
}

// MARK: - Britannia Atlas & Live Moongate Almanac

struct UltimatumAtlasView: View {
    @ObservedObject var model: UltimatumReferenceModel = .shared
    @State private var showMoongates: Bool = true
    @State private var showDungeons: Bool = false
    @State private var showGrid: Bool = true
    @State private var selectedFromPhase: Int = 1
    @State private var selectedDestPhase: Int = 1 // Default target: Britain / Castle Britannia
    @State private var hoveredLabel: String = ""

    var body: some View {
        VStack(spacing: 0) {
            atlasHeaderBar

            ZStack {
                LinearGradient(
                    colors: [BookTheme.leatherDark, BookTheme.leatherMid, BookTheme.leatherDark],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                HStack(spacing: 0) {
                    mapPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Subtle book-fold spine between the cloth map and the parchment Almanac
                    LinearGradient(
                        stops: [
                            .init(color: BookTheme.parchmentEdge, location: 0.0),
                            .init(color: Color.black.opacity(0.18), location: 0.45),
                            .init(color: Color.black.opacity(0.26), location: 0.52),
                            .init(color: BookTheme.parchmentBase, location: 1.0)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 10)

                    almanacSidebar
                        .frame(width: 280)
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BookTheme.goldMuted.opacity(0.65), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.45), radius: 5, x: 0, y: 2)
                .padding(8)
                .environment(\.colorScheme, .light)
            }
        }
        .frame(minWidth: 760, minHeight: 560)
        .background(BookTheme.leatherDark)
        .onAppear {
            model.refresh()
        }
    }

    // MARK: - Oxblood Leather Header Bar

    private var atlasHeaderBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "map.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(BookTheme.goldBright)
                VStack(alignment: .leading, spacing: 0) {
                    Text("THE LANDS OF BRITANNIA")
                        .font(BookFont.printTitle(12.5))
                        .tracking(1.1)
                        .foregroundStyle(BookTheme.goldBright)
                        .lineLimit(1)
                    Text("Cloth Atlas & Lunar Almanac")
                        .font(BookFont.printItalic(10))
                        .foregroundStyle(BookTheme.goldMuted)
                        .lineLimit(1)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 8)

            // Layer 3: Compact magical/digital map layer toggles
            HStack(spacing: 5) {
                atlasTogglePill("Moongates", icon: "moon.stars.fill", isOn: $showMoongates)
                atlasTogglePill("Dungeons", icon: "mountain.2.fill", isOn: $showDungeons)
                atlasTogglePill("Sextant Grid", icon: "grid", isOn: $showGrid)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            LinearGradient(
                colors: [BookTheme.leatherMid, BookTheme.leatherDark],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(BookTheme.goldMuted.opacity(0.45))
                .frame(height: 1)
        }
    }

    private func atlasTogglePill(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5))
                Text(title)
                    .font(BookFont.magic(10.5, weight: isOn.wrappedValue ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(isOn.wrappedValue ? BookTheme.magicTeal : BookTheme.magicMuted)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(isOn.wrappedValue ? BookTheme.magicSurface : BookTheme.leatherLight.opacity(0.38))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(isOn.wrappedValue ? BookTheme.magicTeal.opacity(0.55) : BookTheme.goldMuted.opacity(0.28), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    // MARK: - Cloth Map Pane (Vibrant Blue-Sea Map Mounted on Aged Parchment Mat)

    private var mapPane: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let axisMargin: CGFloat = showGrid ? 16 : 6
                let outerPad: CGFloat = 14
                let availW = geo.size.width - outerPad * 2 - axisMargin
                let availH = geo.size.height - outerPad * 2 - axisMargin
                let side = max(220, min(availW, availH))

                ZStack {
                    RadialGradient(
                        colors: [BookTheme.parchmentBase, BookTheme.parchmentEdge],
                        center: .center,
                        startRadius: 40,
                        endRadius: 420
                    )

                    VStack(spacing: 3) {
                        if showGrid {
                            HStack(spacing: 0) {
                                Spacer().frame(width: axisMargin)
                                ForEach(0..<16, id: \.self) { col in
                                    Text(String(UnicodeScalar(65 + col)!))
                                        .font(BookFont.printSemiBold(8.5))
                                        .foregroundStyle(BookTheme.inkMid)
                                        .frame(width: side / 16.0)
                                }
                            }
                            .frame(width: side + axisMargin, height: axisMargin - 2)
                        }

                        HStack(spacing: 3) {
                            if showGrid {
                                VStack(spacing: 0) {
                                    ForEach(0..<16, id: \.self) { row in
                                        Text(String(UnicodeScalar(65 + row)!))
                                            .font(BookFont.printSemiBold(8.5))
                                            .foregroundStyle(BookTheme.inkMid)
                                            .frame(height: side / 16.0)
                                    }
                                }
                                .frame(width: axisMargin - 3, height: side)
                            }

                            ZStack(alignment: .topLeading) {
                                if let img = model.worldMapImage {
                                    Image(nsImage: img)
                                        .interpolation(.none)
                                        .resizable()
                                        .frame(width: side, height: side)
                                } else {
                                    Rectangle()
                                        .fill(Color(red: 0.18, green: 0.34, blue: 0.57))
                                        .frame(width: side, height: side)
                                        .overlay(
                                            Text("Start or load a journey to unfurl the Atlas of Britannia.")
                                                .font(BookFont.printItalic(14))
                                                .foregroundStyle(BookTheme.parchmentCard)
                                        )
                                }

                                if showGrid {
                                    sextantGridOverlay(side: side)
                                }

                                if showMoongates {
                                    moongateOverlay(side: side)
                                }

                                landmarksOverlay(side: side)

                                if model.hasWorld && model.positionKnown {
                                    playerMarker(side: side)
                                }
                            }
                            .frame(width: side, height: side)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                            .overlay(
                                RoundedRectangle(cornerRadius: 2)
                                    .stroke(BookTheme.inkDark.opacity(0.85), lineWidth: 1.5)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(BookTheme.goldMuted.opacity(0.9), lineWidth: 1.5)
                                    .padding(-3)
                            )
                            .shadow(color: .black.opacity(0.24), radius: 5, x: 0, y: 2)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Rectangle().fill(BookTheme.inkRule).frame(height: 0.9)

            // Parchment footer legend bar
            HStack(spacing: 10) {
                if !hoveredLabel.isEmpty {
                    Text(hoveredLabel)
                        .font(BookFont.printIndex(12, bold: true))
                        .foregroundStyle(BookTheme.inkDark)
                } else if model.hasWorld && model.positionKnown {
                    HStack(spacing: 6) {
                        Text(model.nearestSummary)
                            .font(BookFont.printIndex(12, bold: true))
                            .foregroundStyle(BookTheme.inkDark)
                        if model.hasSextant {
                            Text("·")
                                .foregroundStyle(BookTheme.inkFaint)
                            Text("Lat \(sextantCoord(model.playerY))  Long \(sextantCoord(model.playerX))")
                                .font(BookFont.magicMono(10.5, weight: .semibold))
                                .foregroundStyle(BookTheme.handInk)
                            Text("(\(model.playerX), \(model.playerY))")
                                .font(BookFont.magicMono(10, weight: .regular))
                                .foregroundStyle(BookTheme.inkFaint)
                        }
                    }
                } else {
                    Text("The Realm of Britannia — Hover a landmark for details.")
                        .font(BookFont.printItalic(12))
                        .foregroundStyle(BookTheme.inkMid)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(BookTheme.parchmentIndex)
        }
    }

    private func sextantCoord(_ val: Int) -> String {
        let major = (val / 16) % 16
        let minor = val % 16
        let a = Character(UnicodeScalar(65 + major)!)
        let b = Character(UnicodeScalar(65 + minor)!)
        return "\(a)'\(b)\""
    }

    private func sextantGridOverlay(side: CGFloat) -> some View {
        Canvas { ctx, size in
            let step = size.width / 16.0
            var path = Path()
            for i in 1..<16 {
                let p = CGFloat(i) * step
                path.move(to: CGPoint(x: p, y: 0))
                path.addLine(to: CGPoint(x: p, y: size.height))
                path.move(to: CGPoint(x: 0, y: p))
                path.addLine(to: CGPoint(x: size.width, y: p))
            }
            ctx.stroke(path, with: .color(BookTheme.inkDark.opacity(0.22)), lineWidth: 0.6)
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
    }

    private func mapPoint(x: Int, y: Int, side: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(x) + 0.5) / 256.0 * side,
                y: (CGFloat(y) + 0.5) / 256.0 * side)
    }

    private func moongateOverlay(side: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            // Draw active travel arc from Trammel (open gate) -> Felucca (destination)
            if model.hasWorld {
                let src = model.moongateCoords[model.trammelPhase % 8]
                let dst = model.moongateCoords[model.feluccaPhase % 8]
                if src.0 != 0 || src.1 != 0 {
                    let p1 = mapPoint(x: src.0, y: src.1, side: side)
                    let p2 = mapPoint(x: dst.0, y: dst.1, side: side)
                    Canvas { ctx, _ in
                        var line = Path()
                        line.move(to: p1)
                        let mid = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5 - 18)
                        line.addQuadCurve(to: p2, control: mid)
                        ctx.stroke(
                            line,
                            with: .color(BookTheme.magicTeal),
                            style: StrokeStyle(lineWidth: 2.2, dash: [5, 4])
                        )
                    }
                    .frame(width: side, height: side)
                    .allowsHitTesting(false)
                }
            }

            ForEach(0..<8, id: \.self) { phase in
                let (gx, gy) = model.moongateCoords[phase]
                if gx != 0 || gy != 0 {
                    let pt = mapPoint(x: gx, y: gy, side: side)
                    let isOpen = model.hasWorld && phase == model.trammelPhase
                    let isDest = model.hasWorld && phase == model.feluccaPhase
                    let gateText = "Moongate \(phase) (\(moongatePhaseSymbol(phase)) \(moongateTownName(phase)))" +
                        (isOpen ? " — OPEN NOW" : "") +
                        (isDest ? " — CURRENT DESTINATION" : "")
                    Circle()
                        .fill(isOpen ? BookTheme.magicTeal : (isDest ? BookTheme.goldBright : Color(red: 0.25, green: 0.24, blue: 0.58)))
                        .frame(width: isOpen || isDest ? 11 : 7.5, height: isOpen || isDest ? 11 : 7.5)
                        .overlay(
                            Circle()
                                .stroke(BookTheme.inkDark, lineWidth: isOpen || isDest ? 1.4 : 0.8)
                        )
                        .shadow(color: isOpen ? BookTheme.magicTeal : (isDest ? BookTheme.goldBright : .clear), radius: 5)
                        .padding(4)
                        .contentShape(Circle())
                        .onHover { hovering in
                            if hovering {
                                hoveredLabel = gateText
                            } else if hoveredLabel == gateText {
                                hoveredLabel = ""
                            }
                        }
                        .position(pt)
                }
            }
        }
        .frame(width: side, height: side)
    }

    private func landmarksOverlay(side: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(model.landmarks) { lm in
                if lm.kind != 3 || showDungeons {
                    let pt = mapPoint(x: lm.x, y: lm.y, side: side)
                    let lmText = "\(lm.name) — \(lm.subtitle) (\(lm.x), \(lm.y))" + (lm.kind != 3 ? " · Click to open folio" : "")
                    VStack(spacing: 1) {
                        Circle()
                            .fill(landmarkColor(lm.kind))
                            .frame(width: lm.kind == 0 ? 7.5 : 5.5, height: lm.kind == 0 ? 7.5 : 5.5)
                            .overlay(Circle().stroke(BookTheme.inkDark, lineWidth: 1.0))
                        Text(lm.name)
                            .font(lm.kind == 0
                                  ? BookFont.printTitle(9.5)
                                  : BookFont.printIndex(9, bold: lm.kind <= 1))
                            .foregroundStyle(lm.kind == 3 ? BookTheme.crimsonSeal : BookTheme.inkDark)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(BookTheme.parchmentCard.opacity(0.88))
                            .clipShape(RoundedRectangle(cornerRadius: 2.5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 2.5)
                                    .stroke(BookTheme.inkDark.opacity(0.35), lineWidth: 0.6)
                            )
                    }
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        if hovering {
                            hoveredLabel = lmText
                        } else if hoveredLabel == lmText {
                            hoveredLabel = ""
                        }
                    }
                    .onTapGesture {
                        if lm.kind != 3 {
                            UltimatumTomeModel.shared.openPlace(matching: lm.name)
                        }
                    }
                    .position(x: min(max(pt.x, 40), side - 40),
                              y: min(max(pt.y + 9, 12), side - 12))
                }
            }
        }
        .frame(width: side, height: side)
    }

    private func landmarkColor(_ kind: Int) -> Color {
        switch kind {
        case 0: return BookTheme.goldBright
        case 1: return BookTheme.parchmentCard
        case 2: return BookTheme.parchmentEdge
        default: return BookTheme.crimsonSeal
        }
    }

    private func playerMarker(side: CGFloat) -> some View {
        let pt = mapPoint(x: model.playerX, y: model.playerY, side: side)
        return ZStack {
            Circle()
                .fill(BookTheme.crimsonSeal.opacity(0.35))
                .frame(width: 18, height: 18)
            Circle()
                .fill(Color(red: 0.85, green: 0.14, blue: 0.14))
                .frame(width: 8.5, height: 8.5)
                .overlay(Circle().stroke(BookTheme.parchmentCard, lineWidth: 1.6))
        }
        .position(pt)
        .allowsHitTesting(false)
    }

    // MARK: - Parchment Moongate Almanac Sidebar

    private var almanacSidebar: some View {
        ZStack {
            LinearGradient(
                colors: [BookTheme.parchmentBase, BookTheme.parchmentEdge.opacity(0.9)],
                startPoint: .top,
                endPoint: .bottom
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    // Layer 3 (Digital): Live Position & Sextant Readout
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: "location.north.circle.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(BookTheme.magicTeal)
                            Text("CURRENT POSITION")
                                .font(BookFont.magic(9, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(BookTheme.magicTeal)
                        }
                        if model.hasWorld && model.positionKnown {
                            Text(model.nearestSummary.isEmpty ? "Britannia" : model.nearestSummary)
                                .font(BookFont.magic(12.5, weight: .semibold))
                                .foregroundStyle(BookTheme.magicText)
                            if model.hasSextant {
                                Text("Lat \(sextantCoord(model.playerY))  Long \(sextantCoord(model.playerX))  ·  (\(model.playerX), \(model.playerY))")
                                    .font(BookFont.magicMono(10, weight: .medium))
                                    .foregroundStyle(BookTheme.magicMuted)
                            }
                        } else if model.hasWorld {
                            Text("Wilds of Britannia")
                                .font(BookFont.magic(12.5, weight: .semibold))
                                .foregroundStyle(BookTheme.magicText)
                            Text("Bearings unmeasured on open land or sea.")
                                .font(BookFont.magic(10, weight: .regular))
                                .foregroundStyle(BookTheme.magicMuted)
                        } else {
                            Text("Not in Britannia yet")
                                .font(BookFont.magic(11.5, weight: .regular))
                                .foregroundStyle(BookTheme.magicMuted)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BookTheme.magicSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(BookTheme.magicTeal.opacity(0.32), lineWidth: 0.8)
                    )

                    // Layer 3 (Digital): Live Moongates Right Now + Pass Turn
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: "moon.stars.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(BookTheme.goldBright)
                                Text("MOONGATES NOW")
                                    .font(BookFont.magic(9, weight: .bold))
                                    .tracking(0.8)
                                    .foregroundStyle(BookTheme.goldBright)
                            }
                            Spacer()
                            if model.hasWorld {
                                Button("Pass Turn") {
                                    zu4_macos_return_focus_to_game()
                                    zu4_desktop_send_key(Int32(UnicodeScalar(" ").value))
                                }
                                .font(BookFont.magic(10, weight: .semibold))
                                .foregroundStyle(BookTheme.magicSurface)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(BookTheme.magicTeal)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .buttonStyle(.plain)
                                .help("Press Space in-game to advance time")
                            }
                        }

                        HStack(spacing: 6) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Open (Trammel)")
                                    .font(BookFont.magic(9.5, weight: .regular))
                                    .foregroundStyle(BookTheme.magicMuted)
                                HStack(spacing: 4) {
                                    Text(moongatePhaseSymbol(model.trammelPhase))
                                        .font(.caption)
                                    Text(moongateTownName(model.trammelPhase))
                                        .font(BookFont.magic(12.5, weight: .bold))
                                        .foregroundStyle(BookTheme.magicTeal)
                                }
                            }
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(BookTheme.magicMuted)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Leads To (Felucca)")
                                    .font(BookFont.magic(9.5, weight: .regular))
                                    .foregroundStyle(BookTheme.magicMuted)
                                HStack(spacing: 4) {
                                    Text(moongatePhaseSymbol(model.feluccaPhase))
                                        .font(.caption)
                                    Text(moongateTownName(model.feluccaPhase))
                                        .font(BookFont.magic(12.5, weight: .bold))
                                        .foregroundStyle(BookTheme.goldBright)
                                }
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BookTheme.magicSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(BookTheme.goldMuted.opacity(0.45), lineWidth: 0.8)
                    )

                    // Layer 2 (Handwritten): Navigator's Lunar Rule
                    Text("Trammel opens the gate; Felucca (3× faster) chooses where it sends you.")
                        .font(BookFont.hand(13.5))
                        .foregroundStyle(BookTheme.handInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 9)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(BookTheme.handInk.opacity(0.45))
                                .frame(width: 2)
                        }

                    // Moongate Jump Planner (Parchment card + Handwritten advice)
                    if model.hasWorld {
                        let fromPhase = model.positionKnown ? model.nearestMoongatePhase : selectedFromPhase
                        let phasesToWait = (fromPhase - model.trammelPhase + 8) % 8
                        VStack(alignment: .leading, spacing: 6) {
                            Text("PASSAGE PLANNER")
                                .font(BookFont.printSemiBold(10))
                                .tracking(1.1)
                                .foregroundStyle(BookTheme.crimsonSeal)

                            if model.positionKnown {
                                HStack(spacing: 5) {
                                    Text("Nearest gate:")
                                        .font(BookFont.printBody(12))
                                        .foregroundStyle(BookTheme.inkMid)
                                    Text("\(moongatePhaseSymbol(fromPhase)) \(moongateTownName(fromPhase))")
                                        .font(BookFont.printIndex(12.5, bold: true))
                                        .foregroundStyle(BookTheme.inkDark)
                                }
                            } else {
                                HStack(spacing: 6) {
                                    Text("From gate:")
                                        .font(BookFont.printBody(12))
                                        .foregroundStyle(BookTheme.inkMid)
                                    Picker("From gate", selection: $selectedFromPhase) {
                                        ForEach(0..<8, id: \.self) { p in
                                            Text("\(moongatePhaseSymbol(p)) \(moongateTownName(p))").tag(p)
                                        }
                                    }
                                    .labelsHidden()
                                    .controlSize(.small)
                                }
                            }
                            HStack(spacing: 6) {
                                Text("Destination:")
                                    .font(BookFont.printBody(12))
                                    .foregroundStyle(BookTheme.inkMid)
                                Picker("Destination", selection: $selectedDestPhase) {
                                    ForEach(0..<8, id: \.self) { p in
                                        Text("\(moongatePhaseSymbol(p)) \(moongateTownName(p))").tag(p)
                                    }
                                }
                                .labelsHidden()
                                .controlSize(.small)
                            }

                            if phasesToWait == 0 {
                                if model.feluccaPhase == selectedDestPhase {
                                    Text("Step into \(moongateTownName(fromPhase))'s gate now to arrive at \(moongateTownName(selectedDestPhase))!")
                                        .font(BookFont.hand(14))
                                        .foregroundStyle(BookTheme.sageInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                } else {
                                    Text("\(moongateTownName(fromPhase))'s gate is open — wait until Felucca shows \(moongatePhaseSymbol(selectedDestPhase)) (\(moongateTownName(selectedDestPhase))), then enter.")
                                        .font(BookFont.hand(13.5))
                                        .foregroundStyle(BookTheme.handInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            } else {
                                Text("Wait \(phasesToWait) phase\(phasesToWait == 1 ? "" : "s") for Trammel to reach \(moongatePhaseSymbol(fromPhase)), then step in when Felucca shows \(moongatePhaseSymbol(selectedDestPhase)).")
                                    .font(BookFont.hand(13.5))
                                    .foregroundStyle(BookTheme.handInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BookTheme.parchmentCard.opacity(0.84))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BookTheme.inkRule.opacity(0.85), lineWidth: 0.8)
                        )
                    }

                    // Layer 1 (Printed): The Eight Moongates Almanac Table
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("THE EIGHT MOONGATES")
                                .font(BookFont.printSemiBold(10))
                                .tracking(1.1)
                                .foregroundStyle(BookTheme.crimsonSeal)
                            Rectangle().fill(BookTheme.inkRule).frame(height: 0.8)
                        }
                        .padding(.bottom, 2)

                        ForEach(0..<8, id: \.self) { p in
                            let isOpen = model.hasWorld && p == model.trammelPhase
                            let isDest = model.hasWorld && p == model.feluccaPhase
                            HStack(spacing: 6) {
                                Text("\(p)")
                                    .font(BookFont.printSemiBold(10.5))
                                    .foregroundStyle(BookTheme.inkFaint)
                                    .frame(width: 13, alignment: .trailing)
                                Text(moongatePhaseSymbol(p))
                                    .font(.caption)
                                Text(moongateTownName(p))
                                    .font(BookFont.printIndex(13, bold: isOpen || isDest))
                                    .foregroundStyle(BookTheme.inkDark)
                                Spacer()
                                if isOpen {
                                    Text("OPEN")
                                        .font(BookFont.magicMono(8.5, weight: .bold))
                                        .foregroundStyle(BookTheme.magicTeal)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 1.5)
                                        .background(BookTheme.magicSurface)
                                        .clipShape(Capsule())
                                }
                                if isDest {
                                    Text("DEST")
                                        .font(BookFont.magicMono(8.5, weight: .bold))
                                        .foregroundStyle(BookTheme.goldBright)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 1.5)
                                        .background(BookTheme.magicSurface)
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background((isOpen || isDest) ? BookTheme.parchmentCard.opacity(0.9) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 3.5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5)
                                    .stroke((isOpen || isDest) ? BookTheme.inkRule.opacity(0.75) : Color.clear, lineWidth: 0.6)
                            )
                        }
                    }
                }
                .padding(12)
            }
        }
    }
}

// MARK: - The Book of Mystic Wisdom (Illuminated Parchment Spread)

enum BookTheme {
    // Scholar's dark walnut study desk
    static let deskWoodTop    = Color(red: 0.145, green: 0.102, blue: 0.078)
    static let deskWoodBottom = Color(red: 0.085, green: 0.058, blue: 0.043)
    static let deskBevel      = Color(red: 0.24,  green: 0.17,  blue: 0.12)

    // Volume I: The History of Britannia — warm buckram & saddle-tan binding
    static let historyLeatherDark  = Color(red: 0.27, green: 0.18, blue: 0.10)
    static let historyLeatherMid   = Color(red: 0.38, green: 0.26, blue: 0.14)
    static let historyLeatherLight = Color(red: 0.49, green: 0.35, blue: 0.20)
    static let historyTrim         = Color(red: 0.87, green: 0.76, blue: 0.50)

    // Volume II: The Book of Mystic Wisdom — deep oxblood leather & burnished gold
    static let leatherDark  = Color(red: 0.19, green: 0.06, blue: 0.07)
    static let leatherMid   = Color(red: 0.29, green: 0.09, blue: 0.11)
    static let leatherLight = Color(red: 0.40, green: 0.14, blue: 0.16)
    static let goldBright   = Color(red: 0.87, green: 0.74, blue: 0.44)
    static let goldMuted    = Color(red: 0.67, green: 0.53, blue: 0.28)

    // Volume III: Traveler's Field Notebook — slate-navy stitched cloth & ruled paper
    static let notebookLeatherDark  = Color(red: 0.10, green: 0.15, blue: 0.22)
    static let notebookLeatherMid   = Color(red: 0.15, green: 0.23, blue: 0.33)
    static let notebookLeatherLight = Color(red: 0.21, green: 0.31, blue: 0.44)
    static let notebookTrim         = Color(red: 0.82, green: 0.86, blue: 0.90)
    static let notebookPaper        = Color(red: 0.968, green: 0.948, blue: 0.892)
    static let notebookRule         = Color(red: 0.46, green: 0.58, blue: 0.72).opacity(0.20)

    // Folded Cloth Atlas accent
    static let atlasClothDark  = Color(red: 0.12, green: 0.23, blue: 0.39)
    static let atlasClothLight = Color(red: 0.20, green: 0.35, blue: 0.56)

    // Layer 1: Printed 1985 Tome — aged parchment & iron-gall sepia ink
    static let parchmentBase  = Color(red: 0.953, green: 0.918, blue: 0.820) // #F3EAD1
    static let parchmentEdge  = Color(red: 0.902, green: 0.847, blue: 0.710) // #E6D8B5
    static let parchmentIndex = Color(red: 0.925, green: 0.878, blue: 0.761) // #ECE0C2
    static let parchmentCard  = Color(red: 0.973, green: 0.945, blue: 0.875) // #F8F1DF

    static let inkDark     = Color(red: 0.20, green: 0.12, blue: 0.07) // #331F12
    static let inkMid      = Color(red: 0.36, green: 0.24, blue: 0.15) // #5C3D26
    static let inkFaint    = Color(red: 0.53, green: 0.42, blue: 0.31) // #876B4F
    static let inkRule     = Color(red: 0.45, green: 0.33, blue: 0.21).opacity(0.32)
    static let crimsonSeal = Color(red: 0.56, green: 0.14, blue: 0.14)
    static let sageInk     = Color(red: 0.18, green: 0.38, blue: 0.23)

    // Layer 2: Handwritten Marginalia — fountain-pen cobalt ink & chalk strike
    static let handInk     = Color(red: 0.11, green: 0.25, blue: 0.45) // #1C4073
    static let handInkSoft = Color(red: 0.16, green: 0.31, blue: 0.50).opacity(0.68)
    static let handLine    = Color(red: 0.15, green: 0.30, blue: 0.48).opacity(0.24)
    static let chalkRed    = Color(red: 0.62, green: 0.18, blue: 0.18)

    // Layer 3: Magical / Digital UI — dark obsidian-slate & luminous arcane teal/gold
    static let magicSurface       = Color(red: 0.11, green: 0.13, blue: 0.17)
    static let magicSurfaceRaised = Color(red: 0.16, green: 0.19, blue: 0.25)
    static let magicTeal          = Color(red: 0.44, green: 0.84, blue: 0.79)
    static let magicEmerald       = Color(red: 0.42, green: 0.85, blue: 0.60)
    static let magicCoral         = Color(red: 0.94, green: 0.48, blue: 0.44)
    static let magicText          = Color(red: 0.94, green: 0.96, blue: 0.98)
    static let magicMuted         = Color(red: 0.63, green: 0.69, blue: 0.76)
}

enum BookFont {
    // Layer 1: Printed 1985 manual typography
    static func printDropCap(_ size: CGFloat = 34) -> Font {
        .custom("Hoefler Text", size: size).weight(.bold)
    }
    static func printTitle(_ size: CGFloat = 27) -> Font {
        .custom("Hoefler Text", size: size).weight(.bold)
    }
    static func printBody(_ size: CGFloat = 15) -> Font {
        .custom("Baskerville", size: size)
    }
    static func printItalic(_ size: CGFloat = 13) -> Font {
        .custom("Baskerville-Italic", size: size)
    }
    static func printSemiBold(_ size: CGFloat = 11.5) -> Font {
        .custom("Baskerville-SemiBold", size: size)
    }
    static func printIndex(_ size: CGFloat = 13, bold: Bool = false) -> Font {
        .custom(bold ? "Baskerville-Bold" : "Baskerville", size: size)
    }

    // Layer 2: Handwritten margin annotations filled in by the player
    static func hand(_ size: CGFloat = 15) -> Font {
        .custom("Bradley Hand", size: size)
    }

    // Layer 3: Magical / digital game-integrated UI controls
    static func magic(_ size: CGFloat = 11.5, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
    static func magicMono(_ size: CGFloat = 10.5, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

enum BookSection: String, CaseIterable, Identifiable {
    case grimoire = "Grimoire"
    case herbarium = "Herbarium"

    var id: String { rawValue }
}

enum SpellbookFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case inked = "Inked"
    case uninked = "Uninked"
    case ready = "Ready"

    var id: String { rawValue }
}

private func romanNumeral(_ n: Int) -> String {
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

struct UltimatumGrimoireSpreadView: View {
    @ObservedObject var tome: UltimatumTomeModel = .shared
    @ObservedObject var refModel: UltimatumReferenceModel = .shared
    @ObservedObject var uiModel: UltimatumUiStateModel = .shared
    @ObservedObject var journalModel: UltimatumJournalModel = .shared

    @State private var filter: SpellbookFilter = .all
    @State private var searchText: String = ""

    // Inline Alchemy Cauldron state for the open spell page
    @State private var selectedMask: UInt8 = 0
    @State private var lastFizzleSpellId: Int? = nil
    @State private var justSolvedSpellId: Int? = nil

    // Inline handwritten margin note editor
    @State private var editingNoteSpellId: Int? = nil
    @State private var draftNoteText: String = ""
    @State private var editingNoteHerbId: Int? = nil
    @State private var draftHerbNoteText: String = ""

    private var isHerbarium: Bool {
        tome.chapter == .herbarium
    }

    private var filteredSpells: [SpellbookEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return refModel.spells.filter { sp in
            switch filter {
            case .all: break
            case .inked: if !sp.isKnown { return false }
            case .uninked: if sp.isKnown { return false }
            case .ready: if !(sp.isKnown && sp.canMixNow) { return false }
            }
            if q.isEmpty { return true }
            if sp.name.lowercased().contains(q) ||
               sp.school.lowercased().contains(q) ||
               sp.personalNote.lowercased().contains(q) {
                return true
            }
            let activeText = (refModel.grimoireMode == .alchemist) ? sp.grimoireHint : sp.manualProse
            if activeText.lowercased().contains(q) {
                return true
            }
            if sp.isKnown {
                for r in 0..<8 where (sp.reagentsMask & UInt8(1 << r)) != 0 {
                    if shortReagentName(r).lowercased().contains(q) { return true }
                }
            }
            return false
        }
    }

    private var activeSpell: SpellbookEntry? {
        if let exact = refModel.spells.first(where: { $0.id == tome.selectedSpellId }) {
            return exact
        }
        return filteredSpells.first ?? refModel.spells.first
    }

    private var activeHerb: HerbariumEntry? {
        if let exact = refModel.herbarium.first(where: { $0.id == tome.selectedHerbId }) {
            return exact
        }
        return refModel.herbarium.first
    }

    private func selectSpell(_ id: Int) {
        if tome.selectedSpellId != id {
            tome.selectedSpellId = id
            selectedMask = 0
            lastFizzleSpellId = nil
            editingNoteSpellId = nil
        }
        tome.selectChapter(.grimoire)
    }

    private func selectHerb(_ id: Int) {
        if tome.selectedHerbId != id {
            tome.selectedHerbId = id
            editingNoteHerbId = nil
        }
        tome.selectChapter(.herbarium)
    }

    var body: some View {
        HStack(spacing: 0) {
            leftIndexFolio
                .frame(width: 244)

            bookSpineGutter

            rightReadingFolio
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            refModel.refresh()
        }
    }

    // MARK: - Center Binding Spine

    private var bookSpineGutter: some View {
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

    // MARK: - Left Folio (Index + Reagent Satchel)

    private var leftIndexFolio: some View {
        VStack(spacing: 0) {
            if !isHerbarium {
                grimoireIndexView
            } else {
                herbariumIndexView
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

    private var grimoireIndexView: some View {
        VStack(spacing: 0) {
            // Index heading (Printed) + compact digital filters & search
            VStack(spacing: 6) {
                HStack {
                    Text("INDEX OF SPELLS")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.1)
                        .foregroundStyle(BookTheme.inkMid)
                    Spacer()
                    Text("\(refModel.grimoireKnownCount)/26 inked")
                        .font(BookFont.hand(11.5))
                        .foregroundStyle(BookTheme.handInk)
                }

                // Compact digital filter ribbon (SF Pro)
                HStack(spacing: 3) {
                    ForEach(SpellbookFilter.allCases) { f in
                        Button {
                            filter = f
                            if let cur = activeSpell, !filteredSpells.contains(where: { $0.id == cur.id }) {
                                if let first = filteredSpells.first {
                                    selectSpell(first.id)
                                }
                            }
                        } label: {
                            Text(f.rawValue)
                                .font(BookFont.magic(9.5, weight: filter == f ? .semibold : .regular))
                                .foregroundStyle(filter == f ? BookTheme.magicText : BookTheme.inkMid)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 3)
                                .background(filter == f ? BookTheme.magicSurface : BookTheme.parchmentCard.opacity(0.65))
                                .clipShape(RoundedRectangle(cornerRadius: 3.5))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Compact digital search box (SF Pro)
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundStyle(BookTheme.inkFaint)
                    TextField("Search spells…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(BookFont.magic(11, weight: .regular))
                        .foregroundStyle(BookTheme.inkDark)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(BookTheme.inkFaint)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(BookTheme.parchmentCard.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(BookTheme.inkRule, lineWidth: 0.8)
                )
            }
            .padding(9)

            Rectangle().fill(BookTheme.inkRule).frame(height: 1)

            // Printed A-Z Spell list (Baskerville) with handwritten ink checks / live prepared counts
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(filteredSpells) { sp in
                            let isSelected = (activeSpell?.id == sp.id)
                            Button {
                                selectSpell(sp.id)
                            } label: {
                                HStack(spacing: 7) {
                                    Text(sp.letter)
                                        .font(BookFont.printIndex(11.5, bold: true))
                                        .foregroundStyle(isSelected ? BookTheme.parchmentCard : BookTheme.crimsonSeal)
                                        .frame(width: 19, height: 19)
                                        .background(isSelected ? BookTheme.crimsonSeal : BookTheme.crimsonSeal.opacity(0.10))
                                        .clipShape(RoundedRectangle(cornerRadius: 3))

                                    Text(sp.name)
                                        .font(BookFont.printIndex(13.5, bold: isSelected))
                                        .foregroundStyle(BookTheme.inkDark)
                                        .lineLimit(1)

                                    Spacer(minLength: 4)

                                    if sp.mixedCount > 0 {
                                        Text("×\(sp.mixedCount)")
                                            .font(BookFont.magicMono(10, weight: .bold))
                                            .foregroundStyle(BookTheme.magicEmerald)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(BookTheme.magicSurface)
                                            .clipShape(Capsule())
                                    } else if sp.isKnown {
                                        Text("✓")
                                            .font(BookFont.hand(13))
                                            .foregroundStyle(BookTheme.handInk)
                                    } else if sp.isMystery {
                                        Text("?")
                                            .font(BookFont.printItalic(12))
                                            .foregroundStyle(BookTheme.crimsonSeal)
                                    } else {
                                        Text("·")
                                            .font(BookFont.printBody(12))
                                            .foregroundStyle(BookTheme.inkFaint)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4.5)
                                .background(
                                    isSelected
                                        ? BookTheme.goldMuted.opacity(0.24)
                                        : Color.clear
                                )
                                .overlay(alignment: .leading) {
                                    if isSelected {
                                        Rectangle()
                                            .fill(BookTheme.crimsonSeal)
                                            .frame(width: 3)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(sp.id)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onChange(of: tome.selectedSpellId) { _, newId in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }

            // Live Magical Reagent Satchel pocket at bottom of left folio (Layer 3: Digital)
            if uiModel.hasGame && !uiModel.reagents.isEmpty {
                reagentSatchelFooter
            }
        }
    }

    private var reagentSatchelFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "bag.fill")
                        .font(.system(size: 8.5))
                        .foregroundStyle(BookTheme.magicTeal)
                    Text("LIVE SATCHEL")
                        .font(BookFont.magic(9, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(BookTheme.magicTeal)
                }
                Spacer()
                Text("Inspect lore")
                    .font(BookFont.magic(9, weight: .regular))
                    .foregroundStyle(BookTheme.magicMuted)
            }

            let cols = [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)]
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(uiModel.reagents) { r in
                    Button {
                        selectHerb(r.id)
                    } label: {
                        HStack(spacing: 3) {
                            Text(compactReagentName(r.id))
                                .font(BookFont.magic(10, weight: r.count > 0 ? .medium : .regular))
                                .foregroundStyle(r.count > 0 ? BookTheme.magicText : BookTheme.magicMuted.opacity(0.55))
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text("\(r.count)")
                                .font(BookFont.magicMono(10, weight: .bold))
                                .foregroundStyle(r.count > 0 ? BookTheme.magicEmerald : BookTheme.magicMuted.opacity(0.45))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3.5)
                        .background(BookTheme.magicSurfaceRaised.opacity(r.count > 0 ? 0.95 : 0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(r.count > 0 ? BookTheme.magicTeal.opacity(0.28) : Color.white.opacity(0.06), lineWidth: 0.7)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("\(shortReagentName(r.id)) — \(reagentShortEssence(r.id))")
                }
            }
        }
        .padding(9)
        .background(BookTheme.magicSurface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(BookTheme.magicTeal.opacity(0.35))
                .frame(height: 1)
        }
    }

    private var herbariumIndexView: some View {
        VStack(spacing: 0) {
            HStack {
                Text("HERBARIUM PLATES")
                    .font(BookFont.printSemiBold(10.5))
                    .tracking(1.1)
                    .foregroundStyle(BookTheme.inkMid)
                Spacer()
                Text("VIII Reagents")
                    .font(BookFont.printItalic(10.5))
                    .foregroundStyle(BookTheme.inkFaint)
            }
            .padding(10)

            Rectangle().fill(BookTheme.inkRule).frame(height: 1)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(refModel.herbarium) { herb in
                        let isSelected = (activeHerb?.id == herb.id)
                        let stock = (herb.id < uiModel.reagents.count) ? uiModel.reagents[herb.id].count : 0
                        Button {
                            selectHerb(herb.id)
                        } label: {
                            HStack(spacing: 7) {
                                Text(romanNumeral(herb.id + 1))
                                    .font(BookFont.printIndex(10.5, bold: true))
                                    .foregroundStyle(isSelected ? BookTheme.parchmentCard : (herb.isRare ? BookTheme.crimsonSeal : BookTheme.sageInk))
                                    .frame(width: 24, height: 19)
                                    .background(isSelected ? (herb.isRare ? BookTheme.crimsonSeal : BookTheme.sageInk) : BookTheme.inkRule.opacity(0.35))
                                    .clipShape(RoundedRectangle(cornerRadius: 3))

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(herb.name)
                                        .font(BookFont.printIndex(13.5, bold: isSelected))
                                        .foregroundStyle(BookTheme.inkDark)
                                        .lineLimit(1)
                                    if herb.isRare {
                                        if !herb.harvests.isEmpty {
                                            Text("✦ \(herb.harvests.count) site\(herb.harvests.count == 1 ? "" : "s") found")
                                                .font(BookFont.hand(11))
                                                .foregroundStyle(BookTheme.handInk)
                                        } else {
                                            Text("Rare Wild Herb")
                                                .font(BookFont.printItalic(10))
                                                .foregroundStyle(BookTheme.crimsonSeal)
                                        }
                                    } else if let best = herb.lowestQuotedPrice {
                                        let bestPlace = herb.shops.first(where: { $0.price == best })?.place ?? ""
                                        Text("from \(best)gp" + (bestPlace.isEmpty ? "" : " · \(bestPlace)"))
                                            .font(BookFont.hand(11))
                                            .foregroundStyle(BookTheme.handInk)
                                            .lineLimit(1)
                                    } else if !herb.shops.isEmpty {
                                        Text("\(herb.shops.count) trader\(herb.shops.count == 1 ? "" : "s") noted")
                                            .font(BookFont.hand(11))
                                            .foregroundStyle(BookTheme.handInkSoft)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 4)

                                if uiModel.hasGame {
                                    Text("\(stock)")
                                        .font(BookFont.magicMono(10, weight: .bold))
                                        .foregroundStyle(stock > 0 ? BookTheme.magicEmerald : BookTheme.magicMuted)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 1.5)
                                        .background(BookTheme.magicSurface.opacity(stock > 0 ? 0.92 : 0.45))
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(isSelected ? BookTheme.goldMuted.opacity(0.24) : Color.clear)
                            .overlay(alignment: .leading) {
                                if isSelected {
                                    Rectangle()
                                        .fill(herb.isRare ? BookTheme.crimsonSeal : BookTheme.sageInk)
                                        .frame(width: 3)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 5)
            }

            Rectangle().fill(BookTheme.inkRule).frame(height: 1)

            Text("Study each reagent's mystic essence to deduce unwritten formulas in the Grimoire.")
                .font(BookFont.printItalic(11.5))
                .foregroundStyle(BookTheme.inkMid)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BookTheme.parchmentEdge.opacity(0.55))
        }
    }

    // MARK: - Right Folio (Illuminated Reading Page)

    private var rightReadingFolio: some View {
        ZStack {
            RadialGradient(
                colors: [BookTheme.parchmentCard, BookTheme.parchmentBase, BookTheme.parchmentEdge],
                center: .center,
                startRadius: 40,
                endRadius: 420
            )

            // Double-line illuminated page border
            RoundedRectangle(cornerRadius: 2)
                .stroke(BookTheme.inkRule.opacity(0.95), lineWidth: 1.2)
                .padding(10)
            RoundedRectangle(cornerRadius: 1)
                .stroke(BookTheme.inkRule.opacity(0.45), lineWidth: 0.6)
                .padding(14)

            if !isHerbarium, let sp = activeSpell {
                spellFolioPage(sp)
            } else if isHerbarium, let herb = activeHerb {
                herbariumFolioPage(herb)
            }
        }
    }

    // MARK: - Illuminated Spell Page

    private func spellFolioPage(_ sp: SpellbookEntry) -> some View {
        let currentIdx = filteredSpells.firstIndex(where: { $0.id == sp.id })
        let prevSpell: SpellbookEntry? = {
            if let idx = currentIdx, idx > 0 { return filteredSpells[idx - 1] }
            if sp.id > 0 { return refModel.spells.first(where: { $0.id == sp.id - 1 }) }
            return nil
        }()
        let nextSpell: SpellbookEntry? = {
            if let idx = currentIdx, idx + 1 < filteredSpells.count { return filteredSpells[idx + 1] }
            if sp.id + 1 < refModel.spells.count { return refModel.spells.first(where: { $0.id == sp.id + 1 }) }
            return nil
        }()

        let isJustSolved = (justSolvedSpellId == sp.id)
        let isEditingNote = (editingNoteSpellId == sp.id)
        let proseText = (refModel.grimoireMode == .alchemist) ? sp.grimoireHint : sp.manualProse

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Layer 1 (Printed): Folio Header · School · Page Turn Controls
                HStack(spacing: 8) {
                    Text("FOLIO \(romanNumeral(sp.id + 1))")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.4)
                        .foregroundStyle(BookTheme.inkFaint)

                    Text("·")
                        .foregroundStyle(BookTheme.inkFaint)

                    HStack(spacing: 4) {
                        Image(systemName: schoolSymbol(sp.school))
                            .font(.system(size: 10))
                            .foregroundStyle(BookTheme.crimsonSeal)
                        Text(sp.school)
                            .font(BookFont.printItalic(11.5))
                            .foregroundStyle(BookTheme.inkMid)
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        pageTurnButton(icon: "chevron.left", disabled: prevSpell == nil) {
                            if let p = prevSpell { selectSpell(p.id) }
                        }
                        pageTurnButton(icon: "chevron.right", disabled: nextSpell == nil) {
                            if let n = nextSpell { selectSpell(n.id) }
                        }
                    }
                }

                // Layer 1 (Printed): Illuminated Drop-Cap + Spell Heading
                // + Layer 2 (Handwritten): Measured MP stamp (ONLY once cast!)
                // + Layer 3 (Digital): Live Prepared ×N badge
                HStack(alignment: .center, spacing: 14) {
                    illuminatedDropCap(letter: sp.letter, accent: sp.isMystery && !sp.isKnown ? BookTheme.crimsonSeal : BookTheme.leatherMid)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(sp.name)
                                .font(BookFont.printTitle(28))
                                .foregroundStyle(BookTheme.inkDark)

                            Spacer(minLength: 4)

                            if sp.mixedCount > 0 {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(BookTheme.magicEmerald)
                                        .frame(width: 5.5, height: 5.5)
                                    Text("Prepared ×\(sp.mixedCount)")
                                        .font(BookFont.magicMono(10.5, weight: .bold))
                                        .foregroundStyle(BookTheme.magicText)
                                }
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 3.5)
                                .background(BookTheme.magicSurface)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule().stroke(BookTheme.magicEmerald.opacity(0.45), lineWidth: 0.8)
                                )
                            }
                        }

                        // Printed metadata (Context · Exertion) + Handwritten MP ONLY when known
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            HStack(spacing: 4) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 10))
                                    .foregroundStyle(BookTheme.inkFaint)
                                Text(sp.contextLabel)
                                    .font(BookFont.printBody(12.5))
                                    .foregroundStyle(BookTheme.inkMid)
                            }

                            Text("·")
                                .foregroundStyle(BookTheme.inkFaint)

                            Text("Exertion: \(sp.exertion)")
                                .font(BookFont.printBody(12.5))
                                .foregroundStyle(BookTheme.inkMid)
                                .help(sp.exertionNote)

                            if sp.isMpKnown {
                                Text("·")
                                    .foregroundStyle(BookTheme.handInkSoft)
                                Text("(\(sp.mp) MP)")
                                    .font(BookFont.hand(15))
                                    .foregroundStyle(BookTheme.handInk)
                                    .rotationEffect(.degrees(-1.8))
                                    .help(refModel.grimoireMode == .openRef
                                          ? "Exact MP cost (Open Reference mode)"
                                          : "Measured and jotted in your margin upon casting")
                            }
                        }
                    }
                }

                ornamentalDivider

                // Layer 1 (Printed): Treatise Prose directly on aged parchment
                VStack(alignment: .leading, spacing: 8) {
                    if refModel.grimoireMode == .alchemist && !sp.isWorkedExample {
                        Text("ALCHEMIST STUDY CLUE")
                            .font(BookFont.magic(9.5, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(BookTheme.magicTeal)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(BookTheme.magicSurface)
                            .clipShape(Capsule())
                    }

                    Text(proseText)
                        .font(BookFont.printBody(15.5))
                        .foregroundStyle(BookTheme.inkDark)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Casting toll: \(sp.exertionNote)")
                        .font(BookFont.printItalic(13))
                        .foregroundStyle(BookTheme.inkMid)

                    // Printed rubric for the 3 omitted-formula spells (no boxed SaaS alert!)
                    if sp.isMystery && !sp.isKnown && refModel.grimoireMode != .openRef {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("❧ Components omitted from the printed treatise.")
                                .font(BookFont.printItalic(12.5))
                                .foregroundStyle(BookTheme.crimsonSeal)
                            Button {
                                tome.selectChapter(.herbarium)
                            } label: {
                                Text("→ check Herbarium")
                                    .font(BookFont.hand(13.5))
                                    .foregroundStyle(BookTheme.handInk)
                                    .underline()
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 2)
                    }
                }

                // Celebratory Unlock Ribbon (Layer 3: Magical spark)
                if isJustSolved {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(BookTheme.magicTeal)
                        Text("Formula verified & inked into your Grimoire — quick-mixing unlocked.")
                            .font(BookFont.magic(11.5, weight: .semibold))
                            .foregroundStyle(BookTheme.magicText)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(BookTheme.magicSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(BookTheme.magicTeal.opacity(0.65), lineWidth: 1)
                    )
                }

                // Layer 2 (Handwritten Inked Formula + Layer 3 Quick-Mix) OR Layer 3 (Enchanted Cauldron)
                if sp.isKnown {
                    handwrittenFormulaSection(for: sp)
                } else {
                    enchantedCauldronBox(for: sp)
                }

                // Layer 2 (Handwritten): Crossed-out failed trials in margin chalk
                if !sp.isKnown && !sp.failedMasks.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("crossed out:")
                            .font(BookFont.hand(12.5))
                            .foregroundStyle(BookTheme.inkFaint)
                        ForEach(sp.failedMasks, id: \.self) { fMask in
                            Text("✗  \(maskDescription(fMask))")
                                .font(BookFont.hand(14.5))
                                .strikethrough(true, color: BookTheme.chalkRed.opacity(0.85))
                                .foregroundStyle(BookTheme.chalkRed.opacity(0.82))
                        }
                    }
                    .padding(.leading, 6)
                }

                // Layer 2 (Handwritten): Apprentice's Personal Margin Notes
                marginNotesSection(for: sp, isEditing: isEditingNote)
            }
            .padding(24)
        }
    }

    // Layer 2 (Handwritten formula on parchment) paired with Layer 3 (Digital Quick-Mix controls)
    private func handwrittenFormulaSection(for sp: SpellbookEntry) -> some View {
        HStack(alignment: .center, spacing: 12) {
            // Left: Handwritten cobalt-ink marginalia directly on the parchment
            VStack(alignment: .leading, spacing: 4) {
                Text(refModel.grimoireMode == .openRef ? "Formula (reference):" : "My formula:")
                    .font(BookFont.hand(13))
                    .foregroundStyle(BookTheme.handInkSoft)

                HandwrittenFormulaLine(
                    reagentsMask: sp.reagentsMask,
                    reagentCounts: uiModel.reagents.map(\.count),
                    hasGame: uiModel.hasGame,
                    nameFor: shortReagentName,
                    onTapReagent: { r in selectHerb(r) }
                )
            }
            .padding(.leading, 10)
            .padding(.vertical, 4)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(BookTheme.handInk.opacity(0.45))
                    .frame(width: 2)
            }

            Spacer(minLength: 8)

            // Right: Layer 3 Enchanted Digital Quick-Mix controls
            if uiModel.hasGame {
                if !refModel.canMixInCurrentMode {
                    Text("Cannot mix in combat")
                        .font(BookFont.magic(10.5, weight: .medium))
                        .foregroundStyle(BookTheme.inkFaint)
                } else if sp.canMixNow {
                    HStack(spacing: 5) {
                        Button {
                            refModel.mixSpell(sp.id, count: 1)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 10))
                                    .foregroundStyle(BookTheme.magicTeal)
                                Text("Mix +1")
                                    .font(BookFont.magic(11.5, weight: .semibold))
                                    .foregroundStyle(BookTheme.magicText)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(BookTheme.magicSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(BookTheme.magicTeal.opacity(0.55), lineWidth: 0.9)
                            )
                            .shadow(color: .black.opacity(0.16), radius: 2, x: 0, y: 1)
                        }
                        .buttonStyle(.plain)

                        if sp.maxMixCount >= 5 {
                            Button {
                                refModel.mixSpell(sp.id, count: 5)
                            } label: {
                                Text("+5")
                                    .font(BookFont.magicMono(11, weight: .bold))
                                    .foregroundStyle(BookTheme.magicTeal)
                                    .padding(.horizontal, 8.5)
                                    .padding(.vertical, 6)
                                    .background(BookTheme.magicSurfaceRaised)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(BookTheme.magicTeal.opacity(0.4), lineWidth: 0.8)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    Text("Missing reagent")
                        .font(BookFont.magic(10.5, weight: .medium))
                        .foregroundStyle(BookTheme.crimsonSeal)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BookTheme.crimsonSeal.opacity(0.08))
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.vertical, 4)
    }

    // Layer 3 (Truly Magical / Digital): Dark Obsidian Arcane Cauldron Workbench
    private func enchantedCauldronBox(for sp: SpellbookEntry) -> some View {
        let selectedCount = (0..<8).filter { (selectedMask & UInt8(1 << $0)) != 0 }.count
        let alreadyTried = sp.failedMasks.contains(selectedMask) && selectedMask != 0
        let cols = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "flask.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(BookTheme.magicTeal)
                    Text("ALCHEMY CAULDRON")
                        .font(BookFont.magic(10, weight: .bold))
                        .tracking(0.9)
                        .foregroundStyle(BookTheme.magicTeal)
                }
                Spacer()
                Text(selectedCount == 0
                     ? "Select reagents to mix & ink formula"
                     : "\(selectedCount) reagent\(selectedCount == 1 ? "" : "s") selected")
                    .font(BookFont.magic(10.5, weight: .medium))
                    .foregroundStyle(selectedCount > 0 ? BookTheme.magicText : BookTheme.magicMuted)
            }

            LazyVGrid(columns: cols, spacing: 5.5) {
                ForEach(0..<8, id: \.self) { r in
                    let stock = (r < uiModel.reagents.count) ? uiModel.reagents[r].count : 0
                    let bit = UInt8(1 << r)
                    let isSelected = (selectedMask & bit) != 0
                    Button {
                        if isSelected {
                            selectedMask &= ~bit
                        } else if stock > 0 {
                            selectedMask |= bit
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 11.5))
                                .foregroundStyle(isSelected ? BookTheme.magicTeal : (stock > 0 ? BookTheme.magicMuted : BookTheme.magicMuted.opacity(0.32)))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(shortReagentName(r))
                                    .font(BookFont.magic(11.5, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? BookTheme.magicText : (stock > 0 ? BookTheme.magicText.opacity(0.92) : BookTheme.magicMuted.opacity(0.45)))
                                    .lineLimit(1)
                                Text(reagentShortEssence(r))
                                    .font(BookFont.magic(9.5, weight: .regular))
                                    .foregroundStyle(isSelected ? BookTheme.magicTeal.opacity(0.9) : BookTheme.magicMuted.opacity(stock > 0 ? 0.8 : 0.35))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 2)
                            Text("\(stock)")
                                .font(BookFont.magicMono(10.5, weight: .bold))
                                .foregroundStyle(isSelected ? BookTheme.magicTeal : (stock > 0 ? BookTheme.magicEmerald : BookTheme.magicMuted.opacity(0.35)))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(isSelected ? BookTheme.magicTeal.opacity(0.18) : BookTheme.magicSurfaceRaised.opacity(stock > 0 ? 0.92 : 0.40))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(isSelected ? BookTheme.magicTeal : Color.white.opacity(stock > 0 ? 0.10 : 0.04), lineWidth: isSelected ? 1.1 : 0.7)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled((stock <= 0 && !isSelected) || !uiModel.hasGame)
                }
            }

            if lastFizzleSpellId == sp.id {
                HStack(spacing: 5) {
                    Image(systemName: "smoke.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(BookTheme.magicCoral)
                    Text("Fizzle — those reagents were spent and crossed out in your margin.")
                        .font(BookFont.magic(10.5, weight: .medium))
                        .foregroundStyle(BookTheme.magicCoral)
                }
            } else if alreadyTried {
                Text("Already tried \(maskDescription(selectedMask)) — it fizzled.")
                    .font(BookFont.magic(10.5, weight: .medium))
                    .foregroundStyle(BookTheme.goldBright)
            }

            HStack {
                if !uiModel.hasGame {
                    Text("Load or start a journey to mix reagents.")
                        .font(BookFont.magic(10.5, weight: .regular))
                        .foregroundStyle(BookTheme.magicMuted)
                } else if !refModel.canMixInCurrentMode {
                    Text("Cannot mix reagents during combat.")
                        .font(BookFont.magic(10.5, weight: .medium))
                        .foregroundStyle(BookTheme.magicCoral)
                } else {
                    Button("Clear") {
                        selectedMask = 0
                    }
                    .font(BookFont.magic(11, weight: .medium))
                    .foregroundStyle(BookTheme.magicText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(BookTheme.magicSurfaceRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.14), lineWidth: 0.7))
                    .buttonStyle(.plain)
                    .disabled(selectedMask == 0)
                    .opacity(selectedMask == 0 ? 0.4 : 1)
                }

                Spacer()

                Button {
                    let result = refModel.experimentSpell(sp.id, reagentMask: selectedMask)
                    if result == 1 {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            justSolvedSpellId = sp.id
                            lastFizzleSpellId = nil
                            selectedMask = 0
                        }
                    } else if result == 0 {
                        lastFizzleSpellId = sp.id
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5))
                        Text("Mix in Cauldron")
                            .font(BookFont.magic(11.5, weight: .semibold))
                    }
                    .foregroundStyle(selectedMask == 0 || !refModel.canMixInCurrentMode ? BookTheme.magicMuted : BookTheme.magicSurface)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5.5)
                    .background(
                        selectedMask == 0 || !refModel.canMixInCurrentMode
                            ? AnyShapeStyle(BookTheme.magicSurfaceRaised)
                            : AnyShapeStyle(LinearGradient(
                                colors: [BookTheme.magicTeal, BookTheme.goldBright],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .disabled(selectedMask == 0 || !refModel.canMixInCurrentMode)
            }
        }
        .padding(12)
        .background(BookTheme.magicSurface)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(BookTheme.magicTeal.opacity(0.38), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 5, x: 0, y: 2)
    }

    // Layer 2 (Handwritten): Margin notes directly on faint ruled parchment lines
    private func marginNotesSection(for sp: SpellbookEntry, isEditing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "pencil.tip")
                        .font(.system(size: 10))
                        .foregroundStyle(BookTheme.handInkSoft)
                    Text("margin notes:")
                        .font(BookFont.hand(13))
                        .foregroundStyle(BookTheme.handInkSoft)
                }
                Spacer()
                if !isEditing && !sp.personalNote.isEmpty {
                    Button("edit") {
                        draftNoteText = sp.personalNote
                        editingNoteSpellId = sp.id
                    }
                    .font(BookFont.hand(12.5))
                    .foregroundStyle(BookTheme.handInkSoft)
                    .buttonStyle(.plain)
                }
            }

            if isEditing {
                HStack(spacing: 6) {
                    TextField("Jot your own observation…", text: $draftNoteText)
                        .textFieldStyle(.plain)
                        .font(BookFont.hand(15))
                        .foregroundStyle(BookTheme.handInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BookTheme.parchmentCard.opacity(0.9))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BookTheme.handInk.opacity(0.45), lineWidth: 0.8)
                        )
                        .onSubmit {
                            refModel.saveSpellNote(sp.id, note: draftNoteText)
                            editingNoteSpellId = nil
                        }

                    Button("Save") {
                        refModel.saveSpellNote(sp.id, note: draftNoteText)
                        editingNoteSpellId = nil
                    }
                    .font(BookFont.magic(11, weight: .semibold))
                    .foregroundStyle(BookTheme.parchmentCard)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(BookTheme.handInk)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .buttonStyle(.plain)
                }
            } else if !sp.personalNote.isEmpty {
                Text(sp.personalNote)
                    .font(BookFont.hand(15.5))
                    .foregroundStyle(BookTheme.handInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 3)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(BookTheme.handLine).frame(height: 0.7)
                    }
                    .onTapGesture {
                        draftNoteText = sp.personalNote
                        editingNoteSpellId = sp.id
                    }
            } else {
                Text("Write a note in the margin…")
                    .font(BookFont.hand(14))
                    .foregroundStyle(BookTheme.handInkSoft.opacity(0.58))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 3)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(BookTheme.handLine).frame(height: 0.7)
                    }
                    .onTapGesture {
                        draftNoteText = ""
                        editingNoteSpellId = sp.id
                    }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Illuminated Herbarium Page

    private func herbariumFolioPage(_ herb: HerbariumEntry) -> some View {
        let stock = (herb.id < uiModel.reagents.count) ? uiModel.reagents[herb.id].count : 0
        let wildClues = wildCluesForReagent(herb.id)
        let bit = UInt8(1 << herb.id)
        // Zero-spoiler: ONLY cross-reference spells the player has already inked into their Grimoire!
        let inkedSpellsUsingHerb = refModel.spells.filter { $0.isKnown && (($0.reagentsMask & bit) != 0) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("HERBARIUM · PLATE \(romanNumeral(herb.id + 1))")
                        .font(BookFont.printSemiBold(10.5))
                        .tracking(1.4)
                        .foregroundStyle(BookTheme.inkFaint)
                    Spacer()
                    HStack(spacing: 4) {
                        pageTurnButton(icon: "chevron.left", disabled: herb.id <= 0) {
                            if herb.id > 0 { selectHerb(herb.id - 1) }
                        }
                        pageTurnButton(icon: "chevron.right", disabled: herb.id >= refModel.herbarium.count - 1) {
                            if herb.id + 1 < refModel.herbarium.count { selectHerb(herb.id + 1) }
                        }
                    }
                }

                HStack(alignment: .center, spacing: 14) {
                    illuminatedDropCap(
                        letter: String(herb.name.prefix(1)),
                        accent: herb.isRare ? BookTheme.crimsonSeal : BookTheme.sageInk
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(herb.name)
                                .font(BookFont.printTitle(26))
                                .foregroundStyle(BookTheme.inkDark)
                            if herb.isRare {
                                Text("Rare Wild")
                                    .font(BookFont.printItalic(11.5))
                                    .foregroundStyle(BookTheme.crimsonSeal)
                            }
                            Spacer()
                            if uiModel.hasGame {
                                Text("In Satchel: \(stock)")
                                    .font(BookFont.magicMono(10.5, weight: .bold))
                                    .foregroundStyle(stock > 0 ? BookTheme.magicEmerald : BookTheme.magicMuted)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(BookTheme.magicSurface)
                                    .clipShape(Capsule())
                            }
                        }

                        Text(herb.essence)
                            .font(BookFont.printItalic(14))
                            .foregroundStyle(herb.isRare ? BookTheme.crimsonSeal : BookTheme.sageInk)
                    }
                }

                ornamentalDivider

                // Layer 1 (Printed): Herbarium treatise prose
                Text(herb.lore)
                    .font(BookFont.printBody(15.5))
                    .foregroundStyle(BookTheme.inkDark)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)

                // Layer 2 (Handwritten): Zero-spoiler cross-reference of spells you've inked
                VStack(alignment: .leading, spacing: 6) {
                    Text("Spells I've inked with \(herb.name):")
                        .font(BookFont.hand(13.5))
                        .foregroundStyle(BookTheme.handInkSoft)

                    if inkedSpellsUsingHerb.isEmpty {
                        Text("None recorded yet.")
                            .font(BookFont.hand(14.5))
                            .foregroundStyle(BookTheme.handInkSoft.opacity(0.65))
                    } else {
                        let cols = [GridItem(.adaptive(minimum: 118), spacing: 6)]
                        LazyVGrid(columns: cols, alignment: .leading, spacing: 5) {
                            ForEach(inkedSpellsUsingHerb) { sp in
                                Button {
                                    selectSpell(sp.id)
                                } label: {
                                    HStack(spacing: 4) {
                                        Text("\(sp.letter).")
                                            .font(BookFont.hand(14))
                                            .foregroundStyle(BookTheme.handInkSoft)
                                        Text(sp.name)
                                            .font(BookFont.hand(15))
                                            .foregroundStyle(BookTheme.handInk)
                                            .underline(true, color: BookTheme.handLine)
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.leading, 10)
                .padding(.vertical, 4)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(BookTheme.handInk.opacity(0.4))
                        .frame(width: 2)
                }

                // Layer 2 (Handwritten): Traders & Prices (Apothecary Herbs) OR Harvest Sites & Rumors (Wild Herbs)
                if !herb.isRare {
                    let pricedShops = herb.shops.filter { $0.price > 0 }
                    let cheapest = pricedShops.map(\.price).min()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Traders & prices noted:")
                            .font(BookFont.hand(13.5))
                            .foregroundStyle(BookTheme.handInkSoft)

                        if herb.shops.isEmpty {
                            Text("No apothecaries noted yet — visit herb shops across Britannia and ask their prices.")
                                .font(BookFont.hand(14.5))
                                .foregroundStyle(BookTheme.handInkSoft.opacity(0.65))
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            ForEach(herb.shops) { shop in
                                let isBest = (pricedShops.count >= 2 && shop.price > 0 && shop.price == cheapest)
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Button {
                                        tome.openPlace(matching: shop.place)
                                    } label: {
                                        Text(shop.place == "Buccaneers Den" ? "Buccaneer's Den" : shop.place)
                                            .font(BookFont.hand(15.5))
                                            .foregroundStyle(BookTheme.handInk)
                                            .underline(true, color: BookTheme.handLine)
                                    }
                                    .buttonStyle(.plain)

                                    if !shop.vendor.isEmpty {
                                        Text("(\(shop.vendor))")
                                            .font(BookFont.hand(13.5))
                                            .foregroundStyle(BookTheme.handInkSoft)
                                    }

                                    Spacer(minLength: 6)

                                    if shop.price > 0 {
                                        if isBest {
                                            Text("★ best")
                                                .font(BookFont.hand(12.5))
                                                .foregroundStyle(BookTheme.sageInk)
                                        }
                                        Text("\(shop.price) gp")
                                            .font(BookFont.hand(16))
                                            .foregroundStyle(isBest ? BookTheme.sageInk : BookTheme.handInk)
                                            .rotationEffect(.degrees(-1.2))
                                    } else {
                                        Text("price unasked")
                                            .font(BookFont.hand(13))
                                            .foregroundStyle(BookTheme.handInkSoft.opacity(0.75))
                                    }
                                }
                                .padding(.vertical, 1)
                            }
                        }
                    }
                    .padding(.leading, 10)
                    .padding(.vertical, 4)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(BookTheme.sageInk.opacity(0.45))
                            .frame(width: 2)
                    }
                } else {
                    // Wild Herb: Confirmed Harvest Sites
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Confirmed harvest sites:")
                            .font(BookFont.hand(13.5))
                            .foregroundStyle(BookTheme.handInkSoft)

                        if herb.harvests.isEmpty {
                            Text("None harvested yet — search promising ground beneath twin new moons.")
                                .font(BookFont.hand(14.5))
                                .foregroundStyle(BookTheme.handInkSoft.opacity(0.65))
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            ForEach(herb.harvests) { hv in
                                HStack(alignment: .top, spacing: 6) {
                                    Text("✦")
                                        .font(BookFont.hand(14))
                                        .foregroundStyle(BookTheme.sageInk)
                                    Text(hv.label)
                                        .font(BookFont.hand(15))
                                        .foregroundStyle(BookTheme.handInk)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(.leading, 10)
                    .padding(.vertical, 4)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(BookTheme.sageInk.opacity(0.5))
                            .frame(width: 2)
                    }

                    // Wild Herb: Rumors Heard in Britannia
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Rumors heard in Britannia:")
                            .font(BookFont.hand(13.5))
                            .foregroundStyle(BookTheme.handInkSoft)

                        if wildClues.isEmpty {
                            Text("No rumors jotted down yet — ask mages and travelers about \(herb.name).")
                                .font(BookFont.hand(14.5))
                                .foregroundStyle(BookTheme.handInkSoft.opacity(0.65))
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            ForEach(wildClues) { clue in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("“\(clue.text)”")
                                        .font(BookFont.hand(15))
                                        .foregroundStyle(BookTheme.handInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Button {
                                        if !clue.place.isEmpty {
                                            tome.openPlace(matching: clue.place)
                                        }
                                    } label: {
                                        Text("— \(clue.speaker.isEmpty ? clue.place : "\(clue.speaker), \(clue.place)")")
                                            .font(BookFont.hand(13))
                                            .foregroundStyle(BookTheme.handInkSoft)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .padding(.leading, 10)
                    .padding(.vertical, 4)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(BookTheme.chalkRed.opacity(0.45))
                            .frame(width: 2)
                    }
                }

                // Layer 2 (Handwritten): Personal Herbarium Margin Notes (all 8 reagents)
                herbMarginNotesSection(for: herb, isEditing: editingNoteHerbId == herb.id)
            }
            .padding(24)
        }
    }

    private func herbMarginNotesSection(for herb: HerbariumEntry, isEditing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "pencil.tip")
                        .font(.system(size: 10))
                        .foregroundStyle(BookTheme.handInkSoft)
                    Text("margin notes:")
                        .font(BookFont.hand(13))
                        .foregroundStyle(BookTheme.handInkSoft)
                }
                Spacer()
                if !isEditing && !herb.personalNote.isEmpty {
                    Button("edit") {
                        draftHerbNoteText = herb.personalNote
                        editingNoteHerbId = herb.id
                    }
                    .font(BookFont.hand(12.5))
                    .foregroundStyle(BookTheme.handInkSoft)
                    .buttonStyle(.plain)
                }
            }

            if isEditing {
                HStack(spacing: 6) {
                    TextField("Jot trader prices, harvest cues, or reminders…", text: $draftHerbNoteText)
                        .textFieldStyle(.plain)
                        .font(BookFont.hand(15))
                        .foregroundStyle(BookTheme.handInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BookTheme.parchmentCard.opacity(0.9))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BookTheme.handInk.opacity(0.45), lineWidth: 0.8)
                        )
                        .onSubmit {
                            refModel.saveReagentNote(herb.id, note: draftHerbNoteText)
                            editingNoteHerbId = nil
                        }

                    Button("Save") {
                        refModel.saveReagentNote(herb.id, note: draftHerbNoteText)
                        editingNoteHerbId = nil
                    }
                    .font(BookFont.magic(11, weight: .semibold))
                    .foregroundStyle(BookTheme.parchmentCard)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(BookTheme.handInk)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .buttonStyle(.plain)
                }
            } else if !herb.personalNote.isEmpty {
                Text(herb.personalNote)
                    .font(BookFont.hand(15.5))
                    .foregroundStyle(BookTheme.handInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 3)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(BookTheme.handLine).frame(height: 0.7)
                    }
                    .onTapGesture {
                        draftHerbNoteText = herb.personalNote
                        editingNoteHerbId = herb.id
                    }
            } else {
                Text("Jot a price, trader, or harvest reminder in the margin…")
                    .font(BookFont.hand(14))
                    .foregroundStyle(BookTheme.handInkSoft.opacity(0.58))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 3)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(BookTheme.handLine).frame(height: 0.7)
                    }
                    .onTapGesture {
                        draftHerbNoteText = ""
                        editingNoteHerbId = herb.id
                    }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Illuminated Ornaments & Helpers

    private func illuminatedDropCap(letter: String, accent: Color) -> some View {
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
            Text(letter)
                .font(BookFont.printDropCap(34))
                .foregroundStyle(BookTheme.goldBright)
                .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
        }
        .frame(width: 54, height: 54)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BookTheme.inkDark.opacity(0.5), lineWidth: 0.8)
        )
    }

    private var ornamentalDivider: some View {
        HStack(spacing: 8) {
            Rectangle().fill(BookTheme.inkRule).frame(height: 0.9)
            Text("❖")
                .font(.system(size: 10))
                .foregroundStyle(BookTheme.goldMuted)
            Rectangle().fill(BookTheme.inkRule).frame(height: 0.9)
        }
    }

    private func pageTurnButton(icon: String, disabled: Bool, action: @escaping () -> Void) -> some View {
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

    private func schoolSymbol(_ school: String) -> String {
        if school.contains("Combat") { return "flame.fill" }
        if school.contains("Healing") { return "cross.vial.fill" }
        if school.contains("Travel") { return "safari.fill" }
        return "shield.lefthalf.filled"
    }

    private func wildCluesForReagent(_ reagentId: Int) -> [CodexClueItem] {
        let targetTitle: String? = (reagentId == 6) ? "Nightshade" : (reagentId == 7 ? "Mandrake Root" : nil)
        guard let targetTitle else { return [] }
        return journalModel.codexQuestItems.first(where: { $0.title == targetTitle })?.clues ?? []
    }

    private func maskDescription(_ mask: UInt8) -> String {
        let parts = (0..<8).compactMap { r -> String? in
            (mask & UInt8(1 << r)) != 0 ? shortReagentName(r) : nil
        }
        return parts.joined(separator: " + ")
    }

    private func shortReagentName(_ index: Int) -> String {
        switch index {
        case 0: return "Sulfurous Ash"
        case 1: return "Ginseng"
        case 2: return "Garlic"
        case 3: return "Spider Silk"
        case 4: return "Blood Moss"
        case 5: return "Black Pearl"
        case 6: return "Nightshade"
        case 7: return "Mandrake"
        default: return ""
        }
    }

    private func compactReagentName(_ index: Int) -> String {
        switch index {
        case 0: return "Ash"
        case 1: return "Ginseng"
        case 2: return "Garlic"
        case 3: return "Silk"
        case 4: return "Moss"
        case 5: return "Pearl"
        case 6: return "Nightsh."
        case 7: return "Mandrake"
        default: return ""
        }
    }

    private func reagentShortEssence(_ index: Int) -> String {
        switch index {
        case 0: return "Fire · Light · Energy"
        case 1: return "Vitality · Healing"
        case 2: return "Ward · Evil · Cure"
        case 3: return "Binding · Weaving"
        case 4: return "Movement · Wind"
        case 5: return "Projection · Force"
        case 6: return "Dark · Sight"
        case 7: return "Supreme Potency"
        default: return ""
        }
    }
}

private struct HandwrittenFormulaLine: View {
    let reagentsMask: UInt8
    let reagentCounts: [Int]
    let hasGame: Bool
    let nameFor: (Int) -> String
    let onTapReagent: (Int) -> Void

    private var activeReagents: [Int] {
        (0..<8).filter { (reagentsMask & UInt8(1 << $0)) != 0 }
    }

    var body: some View {
        let cols = [GridItem(.adaptive(minimum: 98), spacing: 6)]
        LazyVGrid(columns: cols, alignment: .leading, spacing: 4) {
            ForEach(Array(activeReagents.enumerated()), id: \.element) { idx, r in
                let owned = !hasGame || (r < reagentCounts.count && reagentCounts[r] > 0)
                Button {
                    onTapReagent(r)
                } label: {
                    HStack(spacing: 4) {
                        if idx > 0 {
                            Text("+")
                                .font(BookFont.hand(14))
                                .foregroundStyle(BookTheme.handInkSoft)
                        }
                        Text(nameFor(r))
                            .font(BookFont.hand(16))
                            .foregroundStyle(owned ? BookTheme.handInk : BookTheme.chalkRed)
                            .underline(true, color: (owned ? BookTheme.handInk : BookTheme.chalkRed).opacity(0.35))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .help(owned ? "Open \(nameFor(r)) in the Herbarium" : "Out of \(nameFor(r)) — click to inspect in Herbarium")
            }
        }
    }
}

@_cdecl("zu4_swift_create_atlas_hosting_view")
public func zu4_swift_create_atlas_hosting_view() -> UnsafeMutableRawPointer {
    let bits: UInt = MainActor.assumeIsolated {
        let view = NSHostingView(rootView: UltimatumAtlasView(model: UltimatumReferenceModel.shared))
        return UInt(bitPattern: Unmanaged.passRetained(view).toOpaque())
    }
    return UnsafeMutableRawPointer(bitPattern: bits)!
}

@_cdecl("zu4_swift_create_spellbook_hosting_view")
public func zu4_swift_create_spellbook_hosting_view() -> UnsafeMutableRawPointer {
    let bits: UInt = MainActor.assumeIsolated {
        let view = NSHostingView(rootView: UltimatumTomeView())
        return UInt(bitPattern: Unmanaged.passRetained(view).toOpaque())
    }
    return UnsafeMutableRawPointer(bitPattern: bits)!
}

@_cdecl("zu4_swift_reference_refresh")
public func zu4_swift_reference_refresh() {
    MainActor.assumeIsolated {
        UltimatumReferenceModel.shared.refresh()
    }
}
