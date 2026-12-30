import SwiftUI

/// A setting the owner changed in FORScan, or wants to change. Written by them, kept on this Mac only. Plugd never writes to the car.
struct Mod: Codable, Equatable, Identifiable {
    /// One setting in one of the car's computers. The place is a name ("Double honk") or an As-Built address ("726-63-02"), and the values
    /// are words ("Disabled") or hex. From two backups they are always the address and hex: what an address means differs between model years.
    struct Line: Codable, Equatable, Identifiable {
        var id = UUID()
        var place = "", old = "", new = ""
        /// The computer the owner picked ("BdyCM"). Nil: the address says it. Lists saved before 0.5.0 have none.
        var module: String?
        private enum CodingKeys: String, CodingKey { case place, old, new, module }

        var empty: Bool { place.isEmpty && old.isEmpty && new.isEmpty && module == nil }
        /// "726-63-02", also while it is being typed.
        var isAddress: Bool { place.range(of: "^[0-9A-Fa-f]{3}(-[0-9]|-?$)", options: .regularExpression) != nil }
        var computer: String? { module ?? (isAddress ? Mod.modules[String(place.prefix(3)).uppercased()] : nil) }
        /// "BdyCM 726-63-02"
        var shownPlace: String { [computer, place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }
        var words: Bool { !isAddress && ![old, new].contains { $0.range(of: "^[0-9A-Fa-fXx* ]+$", options: .regularExpression) != nil } }
    }

    var id = UUID()
    /// The car's label, "" when unknown.
    var car = ""
    var name = ""
    var note = ""
    /// When it was changed in the car. Nil: not yet, or changed back.
    var done: Date?
    var lines: [Line] = []

    /// The modules people change most, by the start of the address, with FORScan's names.
    static let modules = ["706": "IPMA", "716": "GWM", "720": "IPC", "724": "SCCM", "726": "BdyCM", "727": "ACM", "730": "PSCM", "731": "RFA", "733": "HVAC", "734": "HCM", "736": "PAM",
                          "737": "RCM", "740": "DDM", "741": "PDM", "754": "TCU", "760": "ABS", "764": "CCM", "783": "DSP", "7A7": "FCIM", "7B1": "IPMB", "7D0": "APIM", "7E0": "PCM", "7E9": "TCM"]

    /// What each of them does, in the order of the list to pick from.
    static let computers = [("BdyCM", "Lights, locks, horn"), ("IPC", "Gauges"), ("APIM", "Screen, SYNC"), ("IPMA", "Front camera"), ("ACM", "Radio"), ("DSP", "Sound"), ("FCIM", "Dashboard buttons"),
                            ("HVAC", "Heating and cooling"), ("PCM", "Engine"), ("TCM", "Gearbox"), ("ABS", "Brakes"), ("PSCM", "Steering"), ("SCCM", "Steering wheel buttons"), ("CCM", "Cruise control"),
                            ("PAM", "Parking sensors"), ("IPMB", "Rear and side cameras"), ("HCM", "Headlights"), ("DDM", "Driver's door"), ("PDM", "Passenger's door"), ("RFA", "Keys"), ("RCM", "Airbags"),
                            ("TCU", "Modem"), ("GWM", "Gateway")]

    /// "BdyCM · Lights, locks, horn"
    static func title(_ module: String) -> String { [module, computers.first { $0.0 == module }.map { L($0.1) }].compactMap { $0 }.joined(separator: " · ") }

    static func lines(_ changes: [AsBuilt.Change]) -> [Line] { changes.map { Line(place: $0.id, old: hex($0.old ?? ""), new: hex($0.new ?? "")) } }

    /// "AAAA010000" as FORScan shows it: "AAAA 0100 00".
    static func hex(_ s: String) -> String {
        AsBuilt.bytes(s).enumerated().map { ($0.offset > 0 && $0.offset % 2 == 0 ? " " : "") + $0.element }.joined()
    }

    /// Without spaces around the texts and without empty lines.
    var tidy: Mod {
        let trim = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        var m = self
        m.name = trim(name); m.note = trim(note)
        m.lines = lines.map { var l = $0; l.place = trim(l.place); l.old = trim(l.old); l.new = trim(l.new); return l }.filter { !$0.empty }
        return m
    }

    /// Still to do first, then the newest change.
    static func sorted(_ all: [Mod]) -> [Mod] { all.filter { $0.done == nil } + all.filter { $0.done != nil }.sorted { $0.done! > $1.done! } }

    /// For Excel, Numbers and Google Sheets: one row for each address. A value alone would become a number there ("0001", "12E4"), so old and new share a cell.
    static func table(_ all: [Mod]) -> String {
        let cell = { (s: String) in s.components(separatedBy: CharacterSet(charactersIn: "\t\r\n")).joined(separator: " ") }
        let head = [L("Name"), L("Changed in the car"), L("Computer"), L("Setting or address"), L("Old value") + " → " + L("New value"), L("Note")]
        let rows = all.flatMap { m in
            (m.lines.isEmpty ? [Line()] : m.lines).map { l in
                [m.name, m.done.map(\.shownDate) ?? L("Not yet"), l.computer ?? "", l.place, l.old.isEmpty && l.new.isEmpty ? "" : "\(l.old) → \(l.new)", m.note]
            }
        }
        return ([head] + rows).map { $0.map(cell).joined(separator: "\t") }.joined(separator: "\n")
    }

    static func selfTest() -> [String] {
        var fails: [String] = []
        let check = { (what: String, ok: Bool) in if !ok { fails.append("changes: " + what) } }
        let day = { Date(timeIntervalSince1970: $0 * 86_400) }
        let honk = Mod(car: "x", name: " No double honk ", note: "from\ta forum\nsite", done: day(20_000), lines: [Line(place: " 726-63-02 ", old: "0001", new: "0000"), Line()]).tidy
        let plan = Mod(name: "Plan"), old = Mod(name: "Old", done: day(10))
        check("tidy", honk.name == "No double honk" && honk.lines.count == 1 && honk.lines[0].shownPlace == "BdyCM 726-63-02")
        check("order", sorted([old, honk, plan]).map(\.name) == ["Plan", "No double honk", "Old"])
        let rows = table([honk, plan]).components(separatedBy: "\n").map { $0.components(separatedBy: "\t") }
        check("table", rows.count == 3 && rows.allSatisfy { $0.count == 6 } && rows[1][2...] == ["BdyCM", "726-63-02", "0001 → 0000", "from a forum site"] && rows[2][4].isEmpty)
        let lane = Line(place: "Lane keeping", old: "Disabled", new: "Enabled", module: "IPMA")
        check("in words", lane.shownPlace == "IPMA Lane keeping" && lane.words && !honk.lines[0].words && !Line(place: "Add-on lights").isAddress && Line(place: "Fog lights").computer == nil && Line(place: "726-01-01", module: "GEM").computer == "GEM")
        check("every computer explained", Set(modules.values) == Set(computers.map(\.0)) && computers.count == modules.count)
        let past = try? JSONDecoder().decode(Line.self, from: Data(#"{"place":"720-01-01","old":"01","new":"02"}"#.utf8))
        check("a list saved before", past?.shownPlace == "IPC 720-01-01" && past?.module == nil)
        check("from backups", lines([.init(id: "726-01-01", old: "AAAA010000", new: nil)]).map { [$0.place, $0.old, $0.new] } == [["726-01-01", "AAAA 0100 00", ""]])
        let pair = { (first: Int?) in CompareSheet.pair([3, 2, 1], first: first) }
        check("older backup is Before", pair(nil) == (2, 3) && pair(1) == (1, 3) && pair(3) == (2, 3) && CompareSheet.pair([1], first: nil) == (1, nil))
        // Lines get a new id when they are read, so compare the texts.
        let back = (try? JSONEncoder().encode([honk, plan])).flatMap { try? JSONDecoder().decode([Mod].self, from: $0) } ?? []
        check("saved", back.map(\.id) == [honk.id, plan.id] && back.first?.done == honk.done && back.first?.lines.map(\.old) == ["0001"] && table(back) == table([honk, plan]))
        return fails
    }
}

extension Engine {
    /// The current car's list. A car that was removed no longer has a page, so its changes show on every car rather than being lost.
    var carMods: [Mod] { Mod.sorted(mods.filter { m in m.car == car.id || !cars.contains { $0.id == m.car } }) }

    func save(_ mod: Mod) {
        let m = mod.tidy
        if let i = mods.firstIndex(where: { $0.id == m.id }) { mods[i] = m } else { mods.insert(m, at: 0) }
    }

    func delete(_ mod: Mod) {
        guard let i = mods.firstIndex(where: { $0.id == mod.id }) else { return }
        let gone = mods.remove(at: i)
        tell(Note(title: String(format: L("Removed: %@"), gone.name), action: (L("Undo"), { [weak self] in
            guard let self, !self.mods.contains(where: { $0.id == gone.id }) else { return }
            self.mods.insert(gone, at: min(i, self.mods.count))
        })))
    }

    /// A backup just came from the car. When it differs from the one before it, offer to write down what was changed.
    func offerToNote(_ name: String, car: String) async {
        guard let new = backups.first(where: { $0.lastPathComponent == name }) else { return }
        let older = backups.filter { $0 != new && backupCars[$0.lastPathComponent] == car }.prefix(20)   // the newest first
        let changes = await Task.detached { () -> [AsBuilt.Change] in
            guard let now = AsBuilt.read(new) else { return [] }
            for url in older {
                guard let before = AsBuilt.read(url) else { continue }
                switch AsBuilt.compare(before, now) {
                case .identical: return []
                case .blocks(let c, sameModules: true): return c
                default: continue   // a backup of another module
                }
            }
            return []
        }.value
        guard !changes.isEmpty else { return }
        changesFound = true
        dropCompareReminder()
        let mod = Mod(car: car, done: Date(), lines: Mod.lines(changes))
        tell(Note(title: L("Settings changed since your last backup"), detail: L("Write down what you changed, so you can find it later"), stays: true,
                  action: (L("Write It Down"), { [weak self] in self?.prompt = .change(mod) })))
    }
}

/// The owner's own list of settings they changed, or want to change.
struct ChangesPage: View {
    @EnvironmentObject var engine: Engine

    var body: some View {
        let all = engine.carMods
        PageFrame(.changes, most: 920, actions: {
            if !all.isEmpty {
                Button { engine.copy(Mod.table(all)); engine.tell(Note(title: L("Copied"), detail: L("Paste it into Excel, Numbers or Google Sheets"))) } label: { BarLabel("Copy as Table", icon: "tablecells") }
                    .help("Paste it into Excel, Numbers or Google Sheets")
            }
            Button("Add a Change") { add() }.buttonStyle(BrandButtonStyle())
        }) {
            VStack(alignment: .leading, spacing: 4) {
                Text(all.isEmpty ? L("Nothing here yet") : engine.car.title).headline(page: true)
                Text("Your own list of settings to turn on or off in FORScan").foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            if all.isEmpty {
                HStack(alignment: .top, spacing: 28) {
                    RingPath(stops: [("Write down a setting", "What it does, which computer it is in, and the old and new value"),
                                     ("Change it in FORScan", "Then click its circle here. Plugd keeps the date"),
                                     ("Change it back any time", "The old value stays in your list")]).frame(maxWidth: .infinity, alignment: .leading)
                    Drawing(kind: .change)
                }
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 0) { ForEach(all) { ModRow(mod: $0) } }.padding(.horizontal, -8)
            }
        }
    }

    private func add() { engine.prompt = .change(Mod(car: engine.car.id, lines: [Mod.Line()])) }
}

private struct ModRow: View {
    @EnvironmentObject var engine: Engine
    let mod: Mod
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 2) {
                Button {
                    var m = mod
                    m.done = m.done == nil ? Date() : nil
                    withAnimation(.plugd) { engine.save(m) }
                } label: {
                    Image(systemName: mod.done == nil ? "circle" : "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(mod.done == nil ? Theme.dim : Theme.good).frame(width: 36, height: 44)
                }
                .buttonStyle(RowButtonStyle()).help(mod.done == nil ? "Mark as changed in the car" : "Mark as not changed")
                .accessibilityLabel(Text("Changed in the car") + Text(verbatim: ": \(mod.name)")).accessibilityAddTraits(mod.done == nil ? [] : .isSelected)
                Button { withAnimation(.plugd) { open.toggle() } } label: {
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: mod.name).font(.ui(17, .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 6) {
                                Text(verbatim: mod.done.map(\.shownDay) ?? L("Not yet"))
                                if let first = mod.lines.first, !first.place.isEmpty {
                                    Text(verbatim: "·").accessibilityHidden(true)
                                    Text(verbatim: "\u{2066}\(first.shownPlace)\u{2069}" + (mod.lines.count > 1 ? " +\(mod.lines.count - 1)" : "")).lineLimit(1)
                                }
                            }
                            .font(.ui(13)).foregroundStyle(Theme.dim)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.dim).rotationEffect(.degrees(open ? 180 : 0)).padding(.top, 7)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 11)
                }
                .buttonStyle(RowButtonStyle()).accessibilityValue(Text(open ? "Open" : "Closed"))
                .contextMenu { Button("Edit…") { edit() }; Divider(); Button("Remove") { engine.delete(mod) } }
            }
            if open { opened.padding(.leading, 46).padding(.trailing, 8).padding(.top, 4).padding(.bottom, 20).transition(.opacity) }
        }
        .clipped()
    }

    private var opened: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !mod.lines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(mod.lines) { l in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: l.computer ?? "–").fontWeight(.medium).frame(width: 58, alignment: .leading).help(l.computer.map(Mod.title) ?? "")
                            Text(verbatim: l.place).foregroundStyle(Theme.soft).frame(width: l.words ? 210 : 100, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                            if !l.old.isEmpty || !l.new.isEmpty {
                                Text(verbatim: l.old.isEmpty ? "?" : l.old).foregroundStyle(Theme.soft)
                                Image(systemName: l.words ? "arrow.forward" : "arrow.right").font(.system(size: 11)).foregroundStyle(Theme.dim).accessibilityLabel("New value")
                                Text(verbatim: l.new.isEmpty ? "?" : l.new)
                            }
                        }
                        .font(l.words ? .ui(14) : .system(size: 14, design: .monospaced))
                        .environment(\.layoutDirection, l.words && Settings.rightToLeft ? .rightToLeft : .leftToRight)   // addresses and hex read left to right, also in Arabic
                    }
                }
                .textSelection(.enabled)
            }
            if !mod.note.isEmpty { Text(verbatim: mod.note).foregroundStyle(Theme.soft).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 18) {
                Button("Edit…") { edit() }
                Button("Remove") { engine.delete(mod) }
            }
            .buttonStyle(TextButtonStyle()).font(.ui(13))
        }
    }

    private func edit() { engine.prompt = .change(mod) }
}

/// Adds a change to the list, or edits one.
struct ChangeSheet: View {
    @EnvironmentObject var engine: Engine
    @State var mod: Mod
    @FocusState private var inName: Bool

    private var ready: Bool { !mod.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(engine.mods.contains { $0.id == mod.id } ? "Edit Change" : "Add a Change").headline()
            VStack(alignment: .leading, spacing: 6) {
                label("What it does")
                TextField("For example: no honk when you lock the car", text: $mod.name).field().focused($inName).accessibilityLabel("What it does")
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    label("Computer").frame(width: 104, alignment: .leading)
                    label("Setting or address").frame(width: 180, alignment: .leading)
                    label("Old value").frame(maxWidth: .infinity, alignment: .leading)
                    label("New value").frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(width: 28, height: 1)
                }
                .accessibilityHidden(true)
                ScrollView {
                    VStack(spacing: 8) { ForEach($mod.lines) { line($0) } }.padding(2)
                }
                .frame(height: min(CGFloat(max(mod.lines.count, 1)) * 40 - 4, 156)).padding(-2)
                Button("Add Another Setting") { mod.lines.append(Mod.Line()) }.buttonStyle(TextButtonStyle()).font(.ui(12)).padding(.top, 4)
            }
            VStack(alignment: .leading, spacing: 6) {
                label("Note")
                TextEditor(text: $mod.note).field(lines: 64).accessibilityLabel("Note")
            }
            Toggle("Changed in the car", isOn: Binding(get: { mod.done != nil }, set: { mod.done = $0 ? Date() : nil }))
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { engine.prompt = nil }.keyboardShortcut(.cancelAction)
                Button("Save") { engine.save(mod); engine.prompt = nil }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction).disabled(!ready)
            }
        }
        .padding(24).frame(width: 660)
        .onAppear { DispatchQueue.main.async { inName = true } }
    }

    private func label(_ text: LocalizedStringKey) -> some View { Text(text).font(.ui(12)).foregroundStyle(Theme.soft) }

    private func line(_ l: Binding<Mod.Line>) -> some View {
        HStack(spacing: 8) {
            ComputerPick(line: l).frame(width: 104)
            TextField("726-01-01", text: l.place).field().frame(width: 180).accessibilityLabel("Setting or address")
            ValueField(title: "Old value", text: l.old, other: l.new)
            ValueField(title: "New value", text: l.new, other: l.old)
            Button { mod.lines.removeAll { $0.id == l.wrappedValue.id } } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 28, height: 28) }
                .buttonStyle(RowButtonStyle(quiet: Theme.dim)).help("Remove").accessibilityLabel("Remove")
        }
    }
}

/// The computer a setting is in. An address already says it, so then it shows by itself.
private struct ComputerPick: View {
    @Binding var line: Mod.Line
    @State private var open = false

    var body: some View {
        Button { open = true } label: { OpensList(text: Text(verbatim: line.computer ?? L("Pick…")), wide: true) }
            .buttonStyle(SoftButtonStyle(large: false, held: open))
            .list($open, Mod.computers.map { c in Choice(text: Mod.title(c.0), on: line.computer == c.0) { line.module = c.0 } }
                  + [Choice(text: L("I don't know"), on: line.computer == nil, apart: true) { line.module = nil }])
            .accessibilityLabel("Computer").accessibilityValue(Text(verbatim: line.computer ?? ""))
    }
}

/// Words or hex, typed, or one of FORScan's two usual choices.
private struct ValueField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    /// The value on the other side of the arrow: picking one of the two fills in the opposite there while it is empty.
    @Binding var other: String
    @State private var open = false

    var body: some View {
        TextField("", text: $text).field().accessibilityLabel(title)
            .overlay(alignment: .trailing) {
                Button { open = true } label: { Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).frame(width: 24, height: 24) }
                    .buttonStyle(RowButtonStyle(quiet: Theme.dim)).padding(.trailing, 4)
                    .list($open, trailing: true, [pick("Enabled", "Disabled"), pick("Disabled", "Enabled")])
                    .accessibilityLabel(title)
            }
    }

    private func pick(_ this: String, _ opposite: String) -> Choice {
        Choice(text: L(this), on: text == L(this)) { text = L(this); if other.isEmpty { other = L(opposite) } }
    }
}
