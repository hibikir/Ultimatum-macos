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

struct SpellbookEntry: Identifiable, Equatable {
    let id: Int
    let letter: String
    let name: String
    let mp: Int
    let reagentsMask: UInt8
    let contextLabel: String
    let summary: String
    let mixedCount: Int
    let canMixNow: Bool
    let maxMixCount: Int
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
                loadedSpells.append(SpellbookEntry(
                    id: Int(sp.index),
                    letter: letter,
                    name: refCString(sp.name),
                    mp: Int(sp.mp),
                    reagentsMask: sp.reagentsMask,
                    contextLabel: refCString(sp.contextLabel),
                    summary: refCString(sp.summary),
                    mixedCount: Int(sp.mixedCount),
                    canMixNow: sp.canMixNow != 0,
                    maxMixCount: Int(sp.maxMixCount)
                ))
            }
        }
        spells = loadedSpells
        canMixInCurrentMode = zu4_desktop_can_mix_now() != 0
    }

    func mixSpell(_ spellId: Int, count: Int) {
        _ = zu4_desktop_mix_spell(Int32(spellId), Int32(count))
        refresh()
        UltimatumUiStateModel.shared.refresh()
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
    @State private var selectedDestPhase: Int = 1 // Default target: Britain / Castle Britannia
    @State private var hoveredLabel: String = ""

    var body: some View {
        HStack(spacing: 0) {
            mapPane
            Divider()
            almanacSidebar
                .frame(width: 270)
        }
        .frame(minWidth: 740, minHeight: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            model.refresh()
        }
    }

    private var mapPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Label("Atlas of Britannia", systemImage: "map.fill")
                    .font(.headline)
                Spacer()
                Toggle("Moongates", isOn: $showMoongates)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                Toggle("Dungeons", isOn: $showDungeons)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                Toggle("Sextant Grid", isOn: $showGrid)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            GeometryReader { geo in
                let pad: CGFloat = 18
                let side = max(200, min(geo.size.width - pad * 2, geo.size.height - pad * 2))
                ZStack {
                    Color(red: 0.08, green: 0.11, blue: 0.16)

                    ZStack(alignment: .topLeading) {
                        if let img = model.worldMapImage {
                            Image(nsImage: img)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: side, height: side)
                        } else {
                            Rectangle()
                                .fill(Color(red: 0.10, green: 0.18, blue: 0.28))
                                .frame(width: side, height: side)
                                .overlay(
                                    Text("Start or load a game to render the Britannia Atlas.")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                )
                        }

                        if showGrid {
                            sextantGridOverlay(side: side)
                        }

                        if showMoongates {
                            moongateOverlay(side: side)
                        }

                        landmarksOverlay(side: side)

                        if model.hasWorld {
                            playerMarker(side: side)
                        }
                    }
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(Color(red: 0.65, green: 0.56, blue: 0.36).opacity(0.65), lineWidth: 1.5)
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider()

            HStack(spacing: 10) {
                if !hoveredLabel.isEmpty {
                    Text(hoveredLabel)
                        .font(.caption.weight(.medium))
                } else if model.hasWorld {
                    Text("Position: \(model.nearestSummary) · (\(model.playerX), \(model.playerY)) · Lat \(sextantCoord(model.playerY)) Long \(sextantCoord(model.playerX))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Cloth-map landmarks shown · Hidden shrines, Cove & secret locations stay unspoiled.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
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
            ctx.stroke(path, with: .color(.white.opacity(0.09)), lineWidth: 0.5)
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
            // Draw active travel arrow from Trammel (open gate) -> Felucca (destination)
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
                            with: .color(Color.cyan.opacity(0.85)),
                            style: StrokeStyle(lineWidth: 2, dash: [5, 4])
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
                    Circle()
                        .fill(isOpen ? Color.cyan : (isDest ? Color.yellow : Color.indigo.opacity(0.85)))
                        .frame(width: isOpen || isDest ? 11 : 7, height: isOpen || isDest ? 11 : 7)
                        .overlay(
                            Circle()
                                .stroke(Color.white, lineWidth: isOpen || isDest ? 1.5 : 0.8)
                        )
                        .shadow(color: isOpen ? .cyan : (isDest ? .yellow : .clear), radius: 5)
                        .position(pt)
                        .onHover { hovering in
                            if hovering {
                                hoveredLabel = "Moongate \(phase) (\(moongatePhaseSymbol(phase)) \(moongateTownName(phase)))" +
                                    (isOpen ? " — OPEN NOW" : "") +
                                    (isDest ? " — CURRENT DESTINATION" : "")
                            } else {
                                hoveredLabel = ""
                            }
                        }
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
                    VStack(spacing: 1) {
                        Circle()
                            .fill(landmarkColor(lm.kind))
                            .frame(width: lm.kind == 0 ? 7 : 5, height: lm.kind == 0 ? 7 : 5)
                            .overlay(Circle().stroke(Color.black.opacity(0.75), lineWidth: 0.8))
                        Text(lm.name)
                            .font(.system(size: lm.kind == 0 ? 9.5 : 8.5, weight: lm.kind <= 1 ? .semibold : .medium))
                            .foregroundStyle(lm.kind == 3 ? Color.orange.opacity(0.95) : Color.white)
                            .padding(.horizontal, 3)
                            .padding(.vertical, 0.5)
                            .background(Color.black.opacity(0.62))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .position(x: min(max(pt.x, 36), side - 36),
                              y: min(max(pt.y + 8, 12), side - 12))
                    .onHover { hovering in
                        hoveredLabel = hovering ? "\(lm.name) — \(lm.subtitle) (\(lm.x), \(lm.y))" : ""
                    }
                }
            }
        }
        .frame(width: side, height: side)
    }

    private func landmarkColor(_ kind: Int) -> Color {
        switch kind {
        case 0: return .yellow
        case 1: return .white
        case 2: return Color(red: 0.85, green: 0.80, blue: 0.65)
        default: return .orange
        }
    }

    private func playerMarker(side: CGFloat) -> some View {
        let pt = mapPoint(x: model.playerX, y: model.playerY, side: side)
        return ZStack {
            Circle()
                .fill(Color.red.opacity(0.35))
                .frame(width: 18, height: 18)
            Circle()
                .fill(Color.red)
                .frame(width: 8, height: 8)
                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
        }
        .position(pt)
        .allowsHitTesting(false)
    }

    private var almanacSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Live location card
                VStack(alignment: .leading, spacing: 5) {
                    Text("YOUR LOCATION")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if model.hasWorld {
                        Text(model.nearestSummary.isEmpty ? "Britannia" : model.nearestSummary)
                            .font(.subheadline.weight(.semibold))
                        Text("World (\(model.playerX), \(model.playerY)) · Lat \(sextantCoord(model.playerY)) Long \(sextantCoord(model.playerX))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Not in world yet")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                // Live Moongate status
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("MOONGATES RIGHT NOW")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if model.hasWorld {
                            Button("Pass Turn") {
                                zu4_macos_return_focus_to_game()
                                zu4_desktop_send_key(Int32(UnicodeScalar(" ").value))
                            }
                            .controlSize(.mini)
                            .buttonStyle(.bordered)
                            .help("Press Space in-game to advance time")
                        }
                    }

                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Open Gate (Trammel)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 4) {
                                Text(moongatePhaseSymbol(model.trammelPhase))
                                Text(moongateTownName(model.trammelPhase))
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.cyan)
                            }
                        }
                        Spacer()
                        Image(systemName: "arrow.right")
                            .foregroundStyle(.secondary)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Leads To (Felucca)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 4) {
                                Text(moongatePhaseSymbol(model.feluccaPhase))
                                Text(moongateTownName(model.feluccaPhase))
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.yellow)
                            }
                        }
                    }

                    Text("Rule: Trammel decides which gate is open; Felucca (3× faster) decides where it sends you.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.cyan.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.cyan.opacity(0.24), lineWidth: 1)
                )

                // Moongate Jump Planner
                if model.hasWorld {
                    let fromPhase = model.nearestMoongatePhase
                    let phasesToWait = (fromPhase - model.trammelPhase + 8) % 8
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MOONGATE PLANNER")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack {
                            Text("Nearest gate:")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("\(moongatePhaseSymbol(fromPhase)) \(moongateTownName(fromPhase))")
                                .font(.caption.weight(.semibold))
                        }
                        HStack {
                            Text("Go to:")
                                .font(.caption)
                                .foregroundStyle(.secondary)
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
                                Text("Enter \(moongateTownName(fromPhase))'s gate RIGHT NOW to land at \(moongateTownName(selectedDestPhase))!")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                            } else {
                                Text("\(moongateTownName(fromPhase))'s gate is OPEN! Wait a few turns until Felucca shows \(moongatePhaseSymbol(selectedDestPhase)) (\(moongateTownName(selectedDestPhase))), then step in.")
                                    .font(.caption)
                                    .foregroundStyle(.yellow)
                            }
                        } else {
                            Text("Wait for Trammel to reach \(moongatePhaseSymbol(fromPhase)) (\(phasesToWait) phase\(phasesToWait == 1 ? "" : "s") away), then enter when Felucca shows \(moongatePhaseSymbol(selectedDestPhase)).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                // 8-Phase Reference Table
                VStack(alignment: .leading, spacing: 4) {
                    Text("THE EIGHT MOONGATES")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(0..<8, id: \.self) { p in
                        let isOpen = model.hasWorld && p == model.trammelPhase
                        let isDest = model.hasWorld && p == model.feluccaPhase
                        HStack(spacing: 6) {
                            Text("\(p)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                                .frame(width: 12)
                            Text(moongatePhaseSymbol(p))
                                .font(.caption)
                            Text(moongateTownName(p))
                                .font(.caption.weight(isOpen || isDest ? .semibold : .regular))
                            Spacer()
                            if isOpen {
                                Text("OPEN")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.cyan.opacity(0.22))
                                    .foregroundStyle(.cyan)
                                    .clipShape(Capsule())
                            }
                            if isDest {
                                Text("DEST")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.yellow.opacity(0.22))
                                    .foregroundStyle(.yellow)
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background((isOpen || isDest) ? Color.primary.opacity(0.05) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }
            .padding(10)
        }
    }
}

// MARK: - The Book of Mystic Wisdom (Spellbook & Reagent Reference)

enum SpellbookFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case canMix = "Can Mix"
    case mixed = "Mixed"
    case combat = "Combat"
    case utility = "Field"

    var id: String { rawValue }
}

struct UltimatumSpellbookView: View {
    @ObservedObject var refModel: UltimatumReferenceModel = .shared
    @ObservedObject var uiModel: UltimatumUiStateModel = .shared
    @State private var filter: SpellbookFilter = .all
    @State private var searchText: String = ""

    private var filteredSpells: [SpellbookEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return refModel.spells.filter { sp in
            switch filter {
            case .all: break
            case .canMix: if !sp.canMixNow { return false }
            case .mixed: if sp.mixedCount <= 0 { return false }
            case .combat: if !sp.contextLabel.contains("Combat") { return false }
            case .utility: if sp.contextLabel == "Combat" { return false }
            }
            if q.isEmpty { return true }
            if sp.name.lowercased().contains(q) || sp.summary.lowercased().contains(q) { return true }
            for r in 0..<8 {
                if (sp.reagentsMask & UInt8(1 << r)) != 0 {
                    let rName = zu4_desktop_reagent_name(Int32(r)).map { String(cString: $0).lowercased() } ?? ""
                    if rName.contains(q) { return true }
                }
            }
            return false
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Label("Book of Mystic Wisdom", systemImage: "book.pages.fill")
                    .font(.headline)
                Spacer()
                if uiModel.hasGame {
                    if !refModel.canMixInCurrentMode {
                        Text("No mixing in combat")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    Button {
                        uiModel.triggerChar(Int8(UnicodeScalar("c").value))
                    } label: {
                        Label("Cast (C)", systemImage: "wand.and.stars")
                            .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            Divider()

            // Live reagent stock strip
            if uiModel.hasGame && !uiModel.reagents.isEmpty {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: 4)
                LazyVGrid(columns: cols, spacing: 4) {
                    ForEach(uiModel.reagents) { r in
                        HStack(spacing: 4) {
                            Text(shortReagentName(r.id))
                                .font(.caption2)
                                .foregroundStyle(r.count > 0 ? .primary : .tertiary)
                                .lineLimit(1)
                            Spacer()
                            Text("\(r.count)")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(r.count > 0 ? .green : .secondary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                Divider()
            }

            // Filter + search
            VStack(spacing: 6) {
                Picker("Filter", selection: $filter) {
                    ForEach(SpellbookFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Search spell or reagent…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.callout)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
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
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 7) {
                    ForEach(filteredSpells) { sp in
                        spellCard(sp)
                    }
                }
                .padding(10)
            }
        }
        .frame(minWidth: 400, minHeight: 500)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            refModel.refresh()
        }
    }

    private func spellCard(_ sp: SpellbookEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(sp.letter)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .frame(width: 20, height: 20)
                    .background(sp.mixedCount > 0 ? Color.accentColor : Color.secondary.opacity(0.22))
                    .foregroundStyle(sp.mixedCount > 0 ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                Text(sp.name)
                    .font(.callout.weight(.semibold))

                Text("\(sp.mp) MP")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.blue.opacity(0.16))
                    .foregroundStyle(.blue)
                    .clipShape(Capsule())

                Text(sp.contextLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer()

                if sp.mixedCount > 0 {
                    Text("×\(sp.mixedCount) mixed")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.green)
                }
            }

            Text(sp.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 4) {
                ForEach(0..<8, id: \.self) { r in
                    if (sp.reagentsMask & UInt8(1 << r)) != 0 {
                        let owned = (r < uiModel.reagents.count) ? uiModel.reagents[r].count > 0 : true
                        Text(shortReagentName(r))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(owned ? Color.green.opacity(0.16) : Color.red.opacity(0.14))
                            .foregroundStyle(owned ? .green : .red)
                            .clipShape(Capsule())
                    }
                }
                Spacer(minLength: 4)
                if refModel.canMixInCurrentMode && sp.canMixNow {
                    Button("Mix +1") {
                        refModel.mixSpell(sp.id, count: 1)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)

                    if sp.maxMixCount >= 5 {
                        Button("+5") {
                            refModel.mixSpell(sp.id, count: 5)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }
        }
        .padding(9)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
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
        let view = NSHostingView(rootView: UltimatumSpellbookView(refModel: UltimatumReferenceModel.shared, uiModel: UltimatumUiStateModel.shared))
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
