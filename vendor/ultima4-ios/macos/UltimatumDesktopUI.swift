import AppKit
import Combine
import Foundation
import SwiftUI

struct PartyMemberSnapshot: Identifiable, Equatable {
    let id: Int
    let name: String
    let className: String
    let weaponName: String
    let armorName: String
    let statusChar: Character
    let hp: Int
    let hpMax: Int
    let mp: Int
    let xp: Int
    let level: Int
    let str: Int
    let dex: Int
    let intel: Int
    let active: Bool

    var statusLabel: String {
        switch statusChar {
        case "P": return "Poisoned"
        case "S": return "Sleeping"
        case "D": return "Dead"
        default: return "Good"
        }
    }
}

struct ReagentCount: Identifiable, Equatable {
    let id: Int
    let name: String
    let count: Int
}

struct SpellCount: Identifiable, Equatable {
    let id: Int
    let letter: String
    let name: String
    let count: Int
}

struct VirtueProgress: Identifiable, Equatable {
    let id: Int
    let name: String
    let stoneName: String
    let hasRune: Bool
    let hasStone: Bool
    let isAvatar: Bool
}

struct CommandDef: Identifiable {
    var id: String { "\(key)-\(label)" }
    let key: String
    let charCode: Int8
    let label: String
    let detail: String
    let prominent: Bool

    init(key: String, charCode: Int8, label: String, detail: String = "", prominent: Bool = false) {
        self.key = key
        self.charCode = charCode
        self.label = label
        self.detail = detail
        self.prominent = prominent
    }
}

private func cStringFromTuple<T>(_ tuple: T) -> String {
    var copy = tuple
    return withUnsafePointer(to: &copy) { ptr in
        ptr.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) { cPtr in
            String(cString: cPtr)
        }
    }
}

private func moonPhaseSymbol(_ phase: Int) -> String {
    let symbols = ["🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘"]
    let idx = ((phase % 8) + 8) % 8
    return symbols[idx]
}

private func moonPhaseName(_ phase: Int) -> String {
    let names = ["New", "Waxing Crescent", "First Quarter", "Waxing Gibbous",
                 "Full", "Waning Gibbous", "Last Quarter", "Waning Crescent"]
    let idx = ((phase % 8) + 8) % 8
    return names[idx]
}

@MainActor
final class UltimatumUiStateModel: ObservableObject {
    static let shared = UltimatumUiStateModel()

    @Published var mode: Int = Int(ZU4_UI_MODE_LOADING.rawValue)
    @Published var promptHint: String = ""
    @Published var hoverText: String = ""
    @Published var hoverClickable: Bool = false
    @Published var contextKey: String = ""
    @Published var contextChar: Int8 = 0
    @Published var contextLabel: String = ""
    @Published var choiceALabel: String = "Card A"
    @Published var choiceBLabel: String = "Card B"
    @Published var canSave: Bool = false

    @Published var hasGame: Bool = false
    @Published var locationName: String = ""
    @Published var moves: UInt32 = 0
    @Published var gold: Int = 0
    @Published var food: Int = 0
    @Published var torches: Int = 0
    @Published var gems: Int = 0
    @Published var keys: Int = 0
    @Published var sextants: Int = 0
    @Published var trammelPhase: Int = 0
    @Published var feluccaPhase: Int = 0
    @Published var windDirName: String = ""
    @Published var shipHull: Int = 0
    @Published var inShip: Bool = false
    @Published var itemsMask: UInt16 = 0
    @Published var members: [PartyMemberSnapshot] = []
    @Published var reagents: [ReagentCount] = []
    @Published var mixtures: [SpellCount] = []
    @Published var virtues: [VirtueProgress] = []

    private init() {
        refresh()
    }

    func refresh() {
        var snap = Zu4DesktopUiSnapshot()
        zu4_desktop_get_ui_snapshot(&snap)
        mode = Int(snap.mode)
        hoverClickable = snap.hoverClickable != 0
        canSave = snap.canSave != 0
        promptHint = cStringFromTuple(snap.promptHint)
        hoverText = cStringFromTuple(snap.hoverText)
        contextChar = snap.contextKey
        if snap.contextKey != 0 {
            contextKey = String(UnicodeScalar(UInt8(bitPattern: snap.contextKey))).uppercased()
        } else {
            contextKey = ""
        }
        contextLabel = cStringFromTuple(snap.contextLabel)
        let labelA = cStringFromTuple(snap.choiceALabel)
        let labelB = cStringFromTuple(snap.choiceBLabel)
        choiceALabel = labelA.isEmpty ? "Card A" : labelA
        choiceBLabel = labelB.isEmpty ? "Card B" : labelB

        var gs = Zu4DesktopGameState()
        zu4_desktop_get_game_state(&gs)
        hasGame = gs.hasGame != 0
        if !hasGame {
            members = []
            return
        }

        locationName = cStringFromTuple(gs.locationName)
        moves = gs.moves
        gold = Int(gs.gold)
        food = Int(gs.food)
        torches = Int(gs.torches)
        gems = Int(gs.gems)
        keys = Int(gs.keys)
        sextants = Int(gs.sextants)
        trammelPhase = Int(gs.trammelPhase)
        feluccaPhase = Int(gs.feluccaPhase)
        windDirName = cStringFromTuple(gs.windDirName)
        shipHull = Int(gs.shipHull)
        inShip = gs.inShip != 0
        itemsMask = gs.itemsMask

        let count = Int(gs.memberCount)
        var loadedMembers: [PartyMemberSnapshot] = []
        loadedMembers.reserveCapacity(count)
        withUnsafePointer(to: &gs.members) { ptr in
            ptr.withMemoryRebound(to: Zu4DesktopPartyMember.self, capacity: 8) { arr in
                for i in 0..<min(count, 8) {
                    let m = arr[i]
                    let statusScalar = UnicodeScalar(UInt8(bitPattern: m.statusChar))
                    loadedMembers.append(PartyMemberSnapshot(
                        id: i,
                        name: cStringFromTuple(m.name),
                        className: cStringFromTuple(m.className),
                        weaponName: cStringFromTuple(m.weaponName),
                        armorName: cStringFromTuple(m.armorName),
                        statusChar: Character(statusScalar),
                        hp: Int(m.hp),
                        hpMax: Int(m.hpMax),
                        mp: Int(m.mp),
                        xp: Int(m.xp),
                        level: Int(m.level),
                        str: Int(m.str),
                        dex: Int(m.dex),
                        intel: Int(m.intel),
                        active: m.active != 0
                    ))
                }
            }
        }
        members = loadedMembers

        var loadedReagents: [ReagentCount] = []
        withUnsafePointer(to: &gs.reagents) { ptr in
            ptr.withMemoryRebound(to: Int32.self, capacity: 8) { arr in
                for i in 0..<8 {
                    let name = zu4_desktop_reagent_name(Int32(i)).map { String(cString: $0) } ?? ""
                    loadedReagents.append(ReagentCount(id: i, name: name, count: Int(arr[i])))
                }
            }
        }
        reagents = loadedReagents

        var loadedSpells: [SpellCount] = []
        withUnsafePointer(to: &gs.mixtures) { ptr in
            ptr.withMemoryRebound(to: Int32.self, capacity: 26) { arr in
                for i in 0..<26 {
                    let name = zu4_desktop_spell_name(Int32(i)).map { String(cString: $0) } ?? ""
                    let letter = String(UnicodeScalar(65 + i)!)
                    loadedSpells.append(SpellCount(id: i, letter: letter, name: name, count: Int(arr[i])))
                }
            }
        }
        mixtures = loadedSpells

        var loadedVirtues: [VirtueProgress] = []
        for v in 0..<8 {
            let bit = UInt8(1 << v)
            let name = zu4_desktop_virtue_name(Int32(v)).map { String(cString: $0) } ?? ""
            let stone = zu4_desktop_stone_name(Int32(v)).map { String(cString: $0) } ?? ""
            loadedVirtues.append(VirtueProgress(
                id: v,
                name: name,
                stoneName: stone,
                hasRune: (gs.runesMask & bit) != 0,
                hasStone: (gs.stonesMask & bit) != 0,
                isAvatar: (gs.avatarhoodMask & bit) != 0
            ))
        }
        virtues = loadedVirtues
    }

    func triggerChar(_ ch: Int8) {
        zu4_macos_return_focus_to_game()
        zu4_desktop_send_char(ch)
    }

    func triggerSdlKey(_ key: Int32) {
        zu4_macos_return_focus_to_game()
        zu4_desktop_send_key(key)
    }
}

/// Retro-futurist workstation screen palette & typography for the live game window.
/// Intentionally distinct from `BookTheme`, which belongs exclusively to the
/// detached physical feelies (Tome, Grimoire, Field Notebook, Cloth Atlas).
enum ScreenTheme {
    static let bg          = Color(red: 0.055, green: 0.063, blue: 0.082)
    static let bgSubtle    = Color(red: 0.084, green: 0.096, blue: 0.124)
    static let rule        = Color.white.opacity(0.11)
    static let ruleStrong  = Color.white.opacity(0.18)

    static let inkPrimary  = Color(red: 0.91, green: 0.89, blue: 0.84)
    static let inkMuted    = Color(red: 0.54, green: 0.58, blue: 0.65)
    static let inkFaint    = Color(red: 0.36, green: 0.40, blue: 0.46)

    static let amber       = Color(red: 0.89, green: 0.73, blue: 0.42)
    static let cyan        = Color(red: 0.45, green: 0.82, blue: 0.78)
    static let green       = Color(red: 0.44, green: 0.82, blue: 0.56)
    static let red         = Color(red: 0.90, green: 0.45, blue: 0.42)

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func prose(_ size: CGFloat = 14) -> Font {
        .custom("Charter", size: size)
    }

    static func proseItalic(_ size: CGFloat = 12) -> Font {
        .custom("Charter", size: size).italic()
    }
}

struct KeycapActionButton: View {
    let keyLabel: String
    let title: String
    var prominent: Bool = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text("[\(keyLabel)]")
                    .font(ScreenTheme.mono(10.5, weight: .bold))
                    .foregroundStyle(prominent ? ScreenTheme.cyan : ScreenTheme.amber)
                Text(title)
                    .font(ScreenTheme.mono(11, weight: prominent ? .semibold : .regular))
                    .foregroundStyle(prominent ? ScreenTheme.inkPrimary : (hovered ? ScreenTheme.inkPrimary : ScreenTheme.inkPrimary.opacity(0.84)))
                    .lineLimit(1)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(hovered ? Color.white.opacity(0.06) : (prominent ? ScreenTheme.cyan.opacity(0.10) : Color.clear))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct UltimatumBottomBarView: View {
    @ObservedObject var model: UltimatumUiStateModel
    @State private var showAllCommands = false

    private let allCommandGroups: [(String, [CommandDef])] = [
        ("Interact & Explore", [
            CommandDef(key: "T", charCode: Int8(UnicodeScalar("t").value), label: "Talk", detail: "Speak to an NPC"),
            CommandDef(key: "E", charCode: Int8(UnicodeScalar("e").value), label: "Enter", detail: "Enter town, castle, shrine or dungeon"),
            CommandDef(key: "O", charCode: Int8(UnicodeScalar("o").value), label: "Open", detail: "Open an unlocked door"),
            CommandDef(key: "J", charCode: Int8(UnicodeScalar("j").value), label: "Jimmy", detail: "Unlock a door with a key"),
            CommandDef(key: "G", charCode: Int8(UnicodeScalar("g").value), label: "Get", detail: "Open a treasure chest"),
            CommandDef(key: "S", charCode: Int8(UnicodeScalar("s").value), label: "Search", detail: "Search your current tile for secrets"),
            CommandDef(key: "L", charCode: Int8(UnicodeScalar("l").value), label: "Look", detail: "Locate position (sextant) or inspect"),
            CommandDef(key: "U", charCode: Int8(UnicodeScalar("u").value), label: "Use", detail: "Use a special quest item or stone")
        ]),
        ("Travel & Dungeon", [
            CommandDef(key: "B", charCode: Int8(UnicodeScalar("b").value), label: "Board", detail: "Board a ship, horse or balloon"),
            CommandDef(key: "X", charCode: Int8(UnicodeScalar("x").value), label: "X-it", detail: "Leave your current transport"),
            CommandDef(key: "K", charCode: Int8(UnicodeScalar("k").value), label: "Klimb", detail: "Climb up a ladder or rise in balloon"),
            CommandDef(key: "D", charCode: Int8(UnicodeScalar("d").value), label: "Descend", detail: "Climb down a ladder or land balloon"),
            CommandDef(key: "I", charCode: Int8(UnicodeScalar("i").value), label: "Ignite", detail: "Light a torch in a dungeon"),
            CommandDef(key: "P", charCode: Int8(UnicodeScalar("p").value), label: "Peer", detail: "Use a gem to view the map"),
            CommandDef(key: "Y", charCode: Int8(UnicodeScalar("y").value), label: "Yell", detail: "Furl/unfurl sails or spur horse"),
            CommandDef(key: "H", charCode: Int8(UnicodeScalar("h").value), label: "Hole Up", detail: "Make camp to rest and heal")
        ]),
        ("Combat & Magic", [
            CommandDef(key: "A", charCode: Int8(UnicodeScalar("a").value), label: "Attack", detail: "Attack in a direction"),
            CommandDef(key: "F", charCode: Int8(UnicodeScalar("f").value), label: "Fire", detail: "Fire ship cannons"),
            CommandDef(key: "C", charCode: Int8(UnicodeScalar("c").value), label: "Cast", detail: "Cast a mixed spell"),
            CommandDef(key: "M", charCode: Int8(UnicodeScalar("m").value), label: "Mix", detail: "Mix reagents into spell mixtures"),
            CommandDef(key: "R", charCode: Int8(UnicodeScalar("r").value), label: "Ready", detail: "Equip a weapon"),
            CommandDef(key: "W", charCode: Int8(UnicodeScalar("w").value), label: "Wear", detail: "Equip armor")
        ]),
        ("Party & System", [
            CommandDef(key: "Z", charCode: Int8(UnicodeScalar("z").value), label: "Ztats", detail: "Cycle classic status pages"),
            CommandDef(key: "N", charCode: Int8(UnicodeScalar("n").value), label: "New Order", detail: "Swap two party members"),
            CommandDef(key: "Q", charCode: Int8(UnicodeScalar("q").value), label: "Quit & Save", detail: "Save progress (overworld/dungeon)"),
            CommandDef(key: "V", charCode: Int8(UnicodeScalar("v").value), label: "Volume", detail: "Toggle music volume")
        ])
    ]

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(ScreenTheme.ruleStrong).frame(height: 1)
            statusStrip
            Rectangle().fill(ScreenTheme.rule).frame(height: 0.5)
            actionStrip
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ScreenTheme.bg)
    }

    private var statusStrip: some View {
        HStack(spacing: 7) {
            Text(model.hoverText.isEmpty ? "·" : (model.hoverClickable ? "▸" : "◦"))
                .font(ScreenTheme.mono(11, weight: .bold))
                .foregroundStyle(model.hoverClickable ? ScreenTheme.cyan : ScreenTheme.amber)

            Text(model.hoverText.isEmpty ? model.promptHint : model.hoverText)
                .font(ScreenTheme.mono(11, weight: .regular))
                .foregroundStyle(model.hoverText.isEmpty ? ScreenTheme.inkMuted : ScreenTheme.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(height: 24)
    }

    private var actionStrip: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    actionButtons
                }
                .padding(.vertical, 1)
            }

            if isGameplayMode {
                Button {
                    showAllCommands.toggle()
                } label: {
                    Text("[?] Keys")
                        .font(ScreenTheme.mono(10.5, weight: .medium))
                        .foregroundStyle(ScreenTheme.inkMuted)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showAllCommands, arrowEdge: .top) {
                    commandsPopover
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }

    private var isGameplayMode: Bool {
        let m = Zu4DesktopUiMode(rawValue: UInt32(model.mode))
        return m == ZU4_UI_MODE_OVERWORLD || m == ZU4_UI_MODE_TOWN ||
               m == ZU4_UI_MODE_DUNGEON || m == ZU4_UI_MODE_COMBAT
    }

    @ViewBuilder
    private var actionButtons: some View {
        switch Zu4DesktopUiMode(rawValue: UInt32(model.mode)) {
        case ZU4_UI_MODE_TITLE_ANIM:
            KeycapActionButton(keyLabel: "Space", title: "Open Main Menu", prominent: true) {
                model.triggerChar(Int8(UnicodeScalar(" ").value))
            }

        case ZU4_UI_MODE_TITLE_MENU:
            KeycapActionButton(keyLabel: "J", title: "Journey Onward", prominent: true) {
                model.triggerChar(Int8(UnicodeScalar("j").value))
            }
            KeycapActionButton(keyLabel: "I", title: "Initiate New Game") {
                model.triggerChar(Int8(UnicodeScalar("i").value))
            }
            KeycapActionButton(keyLabel: "C", title: "Configure") {
                model.triggerChar(Int8(UnicodeScalar("c").value))
            }
            KeycapActionButton(keyLabel: "R", title: "View Map") {
                model.triggerChar(Int8(UnicodeScalar("r").value))
            }
            KeycapActionButton(keyLabel: "A", title: "About") {
                model.triggerChar(Int8(UnicodeScalar("a").value))
            }

        case ZU4_UI_MODE_CONFIG_MENU:
            KeycapActionButton(keyLabel: "↩", title: "Toggle / Select", prominent: true) {
                model.triggerChar(13)
            }
            KeycapActionButton(keyLabel: "Space", title: "Back / Cancel") {
                model.triggerChar(Int8(UnicodeScalar(" ").value))
            }

        case ZU4_UI_MODE_CHOICE_AB:
            KeycapActionButton(keyLabel: "A", title: model.choiceALabel, prominent: true) {
                model.triggerChar(Int8(UnicodeScalar("a").value))
            }
            KeycapActionButton(keyLabel: "B", title: model.choiceBLabel, prominent: true) {
                model.triggerChar(Int8(UnicodeScalar("b").value))
            }

        case ZU4_UI_MODE_CHOICE_MF:
            KeycapActionButton(keyLabel: "M", title: "Male", prominent: true) {
                model.triggerChar(Int8(UnicodeScalar("m").value))
            }
            KeycapActionButton(keyLabel: "F", title: "Female", prominent: true) {
                model.triggerChar(Int8(UnicodeScalar("f").value))
            }

        case ZU4_UI_MODE_CHOICE_YN:
            KeycapActionButton(keyLabel: "Y", title: "Yes", prominent: true) {
                model.triggerChar(Int8(UnicodeScalar("y").value))
            }
            KeycapActionButton(keyLabel: "N", title: "No") {
                model.triggerChar(Int8(UnicodeScalar("n").value))
            }

        case ZU4_UI_MODE_CHOICE_ANY:
            KeycapActionButton(keyLabel: "Space", title: "Continue", prominent: true) {
                model.triggerChar(Int8(UnicodeScalar(" ").value))
            }

        case ZU4_UI_MODE_PROMPT_DIR:
            KeycapActionButton(keyLabel: "↑", title: "North") { model.triggerSdlKey(1073741906) }
            KeycapActionButton(keyLabel: "↓", title: "South") { model.triggerSdlKey(1073741905) }
            KeycapActionButton(keyLabel: "←", title: "West") { model.triggerSdlKey(1073741904) }
            KeycapActionButton(keyLabel: "→", title: "East") { model.triggerSdlKey(1073741903) }
            KeycapActionButton(keyLabel: "Esc", title: "Cancel") { model.triggerChar(27) }

        case ZU4_UI_MODE_PROMPT_PLAYER:
            ForEach(model.members) { m in
                KeycapActionButton(keyLabel: "\(m.id + 1)", title: m.name) {
                    model.triggerChar(Int8(49 + m.id))
                }
            }
            KeycapActionButton(keyLabel: "Esc", title: "Cancel") { model.triggerChar(27) }

        case ZU4_UI_MODE_PROMPT_TEXT:
            KeycapActionButton(keyLabel: "↩", title: "Submit", prominent: true) { model.triggerChar(13) }
            KeycapActionButton(keyLabel: "Esc", title: "Cancel") { model.triggerChar(27) }

        case ZU4_UI_MODE_COMBAT:
            KeycapActionButton(keyLabel: "A", title: "Attack", prominent: true) { model.triggerChar(Int8(UnicodeScalar("a").value)) }
            KeycapActionButton(keyLabel: "C", title: "Cast") { model.triggerChar(Int8(UnicodeScalar("c").value)) }
            KeycapActionButton(keyLabel: "R", title: "Ready") { model.triggerChar(Int8(UnicodeScalar("r").value)) }
            KeycapActionButton(keyLabel: "W", title: "Wear") { model.triggerChar(Int8(UnicodeScalar("w").value)) }
            KeycapActionButton(keyLabel: "Space", title: "Pass") { model.triggerChar(Int8(UnicodeScalar(" ").value)) }

        case ZU4_UI_MODE_DUNGEON:
            if !model.contextKey.isEmpty {
                KeycapActionButton(keyLabel: model.contextKey, title: model.contextLabel, prominent: true) {
                    model.triggerChar(model.contextChar)
                }
            }
            KeycapActionButton(keyLabel: "I", title: "Torch (\(model.torches))") { model.triggerChar(Int8(UnicodeScalar("i").value)) }
            KeycapActionButton(keyLabel: "S", title: "Search") { model.triggerChar(Int8(UnicodeScalar("s").value)) }
            KeycapActionButton(keyLabel: "P", title: "Peer (\(model.gems))") { model.triggerChar(Int8(UnicodeScalar("p").value)) }
            KeycapActionButton(keyLabel: "C", title: "Cast") { model.triggerChar(Int8(UnicodeScalar("c").value)) }
            KeycapActionButton(keyLabel: "H", title: "Camp") { model.triggerChar(Int8(UnicodeScalar("h").value)) }
            KeycapActionButton(keyLabel: "Q", title: "Save") { model.triggerChar(Int8(UnicodeScalar("q").value)) }

        case ZU4_UI_MODE_TOWN:
            if !model.contextKey.isEmpty {
                KeycapActionButton(keyLabel: model.contextKey, title: model.contextLabel, prominent: true) {
                    model.triggerChar(model.contextChar)
                }
            }
            KeycapActionButton(keyLabel: "T", title: "Talk") { model.triggerChar(Int8(UnicodeScalar("t").value)) }
            KeycapActionButton(keyLabel: "O", title: "Open") { model.triggerChar(Int8(UnicodeScalar("o").value)) }
            KeycapActionButton(keyLabel: "G", title: "Get") { model.triggerChar(Int8(UnicodeScalar("g").value)) }
            KeycapActionButton(keyLabel: "S", title: "Search") { model.triggerChar(Int8(UnicodeScalar("s").value)) }
            KeycapActionButton(keyLabel: "C", title: "Cast") { model.triggerChar(Int8(UnicodeScalar("c").value)) }
            KeycapActionButton(keyLabel: "M", title: "Mix") { model.triggerChar(Int8(UnicodeScalar("m").value)) }

        case ZU4_UI_MODE_OVERWORLD:
            if !model.contextKey.isEmpty {
                KeycapActionButton(keyLabel: model.contextKey, title: model.contextLabel, prominent: true) {
                    model.triggerChar(model.contextChar)
                }
            }
            KeycapActionButton(keyLabel: "S", title: "Search") { model.triggerChar(Int8(UnicodeScalar("s").value)) }
            KeycapActionButton(keyLabel: "L", title: "Locate") { model.triggerChar(Int8(UnicodeScalar("l").value)) }
            KeycapActionButton(keyLabel: "C", title: "Cast") { model.triggerChar(Int8(UnicodeScalar("c").value)) }
            KeycapActionButton(keyLabel: "M", title: "Mix") { model.triggerChar(Int8(UnicodeScalar("m").value)) }
            KeycapActionButton(keyLabel: "H", title: "Camp") { model.triggerChar(Int8(UnicodeScalar("h").value)) }
            KeycapActionButton(keyLabel: "Q", title: "Save") { model.triggerChar(Int8(UnicodeScalar("q").value)) }

        default:
            EmptyView()
        }
    }

    private var commandsPopover: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Ultima IV Commands")
                    .font(.headline)
                ForEach(allCommandGroups, id: \.0) { groupTitle, cmds in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(groupTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(cmds) { cmd in
                            Button {
                                showAllCommands = false
                                model.triggerChar(cmd.charCode)
                            } label: {
                                HStack(spacing: 8) {
                                    Text(cmd.key)
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .frame(width: 22)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.2))
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                    Text(cmd.label)
                                        .font(.callout.weight(.medium))
                                        .frame(width: 84, alignment: .leading)
                                    Text(cmd.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(14)
        }
        .frame(width: 340, height: 460)
    }
}

struct UltimatumPartyStateView: View {
    @ObservedObject var model: UltimatumUiStateModel

    var body: some View {
        if !model.hasGame {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: "shield")
                    .font(.largeTitle)
                    .foregroundStyle(.tertiary)
                Text("No Active Party")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("Start a new game or choose Journey Onward to view live party stats, supplies, runes, stones, and spells here.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    suppliesCard
                    partyCard
                    questProgressCard
                    reagentsCard
                    spellsCard
                }
                .padding(10)
            }
        }
    }

    private var suppliesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("World & Supplies")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Turn \(model.moves)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                statPill("Gold", "\(model.gold)")
                statPill("Food", "\(model.food)")
                statPill("Torches", "\(model.torches)")
                statPill("Gems", "\(model.gems)")
                statPill("Keys", "\(model.keys)")
                statPill("Sextants", "\(model.sextants)")
            }

            HStack {
                Text("Moons: \(moonPhaseSymbol(model.trammelPhase)) \(moonPhaseName(model.trammelPhase)) · \(moonPhaseSymbol(model.feluccaPhase)) \(moonPhaseName(model.feluccaPhase))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text("Wind: \(model.windDirName)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var partyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Party (\(model.members.count))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ForEach(model.members) { m in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("\(m.id + 1). \(m.name)")
                            .font(.subheadline.weight(.semibold))
                        Text("Lv \(m.level) \(m.className)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if m.statusChar != "G" {
                            Text(m.statusLabel)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(m.statusChar == "D" ? Color.red.opacity(0.2) : Color.orange.opacity(0.25))
                                .foregroundStyle(m.statusChar == "D" ? .red : .orange)
                                .clipShape(Capsule())
                        }
                    }

                    HStack(spacing: 8) {
                        ProgressView(value: Double(max(0, m.hp)), total: Double(max(1, m.hpMax)))
                            .tint(m.hp * 4 < m.hpMax ? .red : (m.hp * 2 < m.hpMax ? .orange : .green))
                        Text("HP \(m.hp)/\(m.hpMax)")
                            .font(.caption2.monospacedDigit())
                        if m.mp > 0 {
                            Text("MP \(m.mp)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.blue)
                        }
                    }

                    HStack {
                        Text("\(m.weaponName) · \(m.armorName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("S\(m.str) D\(m.dex) I\(m.intel)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(8)
                .background(m.active ? Color.accentColor.opacity(0.08) : Color(nsColor: .windowBackgroundColor).opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var questProgressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Virtues, Runes & Stones")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                HStack {
                    Text("Virtue").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                    Spacer()
                    Text("Rune").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary).frame(width: 38)
                    Text("Stone").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary).frame(width: 44)
                    Text("Avatar").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary).frame(width: 44)
                }
                ForEach(model.virtues) { v in
                    Button {
                        UltimatumTomeModel.shared.openVirtue(v.id)
                    } label: {
                        HStack {
                            Text(v.name).font(.caption)
                            Spacer()
                            Image(systemName: v.hasRune ? "checkmark.circle.fill" : "circle")
                                .font(.caption)
                                .foregroundStyle(v.hasRune ? .green : .secondary.opacity(0.35))
                                .frame(width: 38)
                            Image(systemName: v.hasStone ? "diamond.fill" : "diamond")
                                .font(.caption)
                                .foregroundStyle(v.hasStone ? .cyan : .secondary.opacity(0.35))
                                .frame(width: 44)
                                .help(v.stoneName)
                            Image(systemName: v.isAvatar ? "star.fill" : "star")
                                .font(.caption)
                                .foregroundStyle(v.isAvatar ? .yellow : .secondary.opacity(0.35))
                                .frame(width: 44)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            HStack(spacing: 6) {
                relicBadge("Bell", owned: (model.itemsMask & 0x10) != 0)
                relicBadge("Book", owned: (model.itemsMask & 0x08) != 0)
                relicBadge("Candle", owned: (model.itemsMask & 0x04) != 0)
                relicBadge("Horn", owned: (model.itemsMask & 0x100) != 0)
                relicBadge("Wheel", owned: (model.itemsMask & 0x200) != 0)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var reagentsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Reagents")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                ForEach(model.reagents) { r in
                    Button {
                        UltimatumTomeModel.shared.openHerbarium(herbId: r.id)
                    } label: {
                        HStack {
                            Text(r.name).font(.caption).lineLimit(1)
                            Spacer()
                            Text("\(r.count)")
                                .font(.caption.monospacedDigit().weight(.medium))
                                .foregroundStyle(r.count > 0 ? .primary : .tertiary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color(nsColor: .windowBackgroundColor).opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var spellsCard: some View {
        let prepared = model.mixtures.filter { $0.count > 0 }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Prepared Spells")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Mix (M)") {
                    model.triggerChar(Int8(UnicodeScalar("m").value))
                }
                .controlSize(.mini)
                .buttonStyle(.bordered)
            }
            if prepared.isEmpty {
                Text("No spells mixed yet. Press M to mix reagents.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                    ForEach(prepared) { s in
                        Button {
                            UltimatumTomeModel.shared.openGrimoire(spellId: s.id)
                        } label: {
                            HStack(spacing: 4) {
                                Text(s.letter)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Text(s.name).font(.caption).lineLimit(1)
                                Spacer()
                                Text("×\(s.count)")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color(nsColor: .windowBackgroundColor).opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func statPill(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption2).foregroundStyle(.tertiary)
            Text(value).font(.callout.monospacedDigit().weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: 5))
    }

    private func relicBadge(_ title: String, owned: Bool) -> some View {
        Text(title)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(owned ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1))
            .foregroundStyle(owned ? Color.accentColor : Color.secondary.opacity(0.45))
            .clipShape(Capsule())
    }
}

@_cdecl("zu4_swift_create_bottom_bar_hosting_view")
public func zu4_swift_create_bottom_bar_hosting_view() -> UnsafeMutableRawPointer {
    let bits: UInt = MainActor.assumeIsolated {
        let view = NSHostingView(rootView: UltimatumBottomBarView(model: UltimatumUiStateModel.shared))
        return UInt(bitPattern: Unmanaged.passRetained(view).toOpaque())
    }
    return UnsafeMutableRawPointer(bitPattern: bits)!
}

@_cdecl("zu4_swift_ui_refresh")
public func zu4_swift_ui_refresh() {
    MainActor.assumeIsolated {
        UltimatumUiStateModel.shared.refresh()
    }
}
