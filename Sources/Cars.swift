import SwiftUI

/// A car Plugd has seen in FORScan's log, or one the owner added.
struct Car: Codable, Equatable, Identifiable {
    /// The label code history and backups use, "Ford Mondeo · VIN …23456". Empty before the first car is known.
    /// A car added by hand has "Ford F-150 · added 1A2B3C4D" until FORScan connects to it.
    var id = ""
    var model = ""
    var year: String?
    /// What the owner typed, instead of FORScan's name.
    var name: String?
    /// The end of the VIN a car added by hand gave when its codes were read.
    var tail: String?

    var byHand: Bool { id.contains(Self.added) }
    static let added = " · added "
    static func newID(_ model: String) -> String { model + added + String(UUID().uuidString.prefix(8)) }

    var title: String { name ?? (model.isEmpty ? L("Your car") : model) }
    var vinTail: Substring? { tail?.suffix(5) ?? (id.isEmpty || byHand ? nil : id.suffix(5)) }

    /// The year, and the end of the VIN when another car has the same name and year. Kept left to right in Arabic.
    func detail(among cars: [Car]) -> String? {
        let same = cars.contains { $0.id != id && $0.title == title && $0.year == year }
        let parts = [year, same ? vinTail.map { "\u{2066}…\($0)\u{2069}" } : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: "  ")
    }

    /// One line for the car menu.
    func line(among cars: [Car]) -> String { [title, detail(among: cars)].compactMap { $0 }.joined(separator: "  ") }
}

extension Engine {
    var car: Car { cars.first { $0.id == carID } ?? Car(id: "") }

    func edit(_ change: (inout Car) -> Void) {
        var c = car
        change(&c)
        if c.id.isEmpty, cars.contains(where: { !$0.id.isEmpty }) { c.id = Car.newID(""); move("", to: c.id) }   // a name for a car Plugd does not know
        if let i = cars.firstIndex(where: { $0.id == c.id }) { cars[i] = c } else { cars.append(c) }
        carID = c.id
    }

    /// The owner adds a car. Codes read before belong to the car that was on the page.
    func addCar(name: String, model: String, year: String?) {
        let new = Car(id: Car.newID(model), model: model, year: year, name: name.isEmpty ? nil : name)
        if car.id.isEmpty, cars.contains(where: { !$0.id.isEmpty }) {
            move("", to: new.id)   // Plugd did not know the connected car: it is this one
        } else if cars.count < 2 {
            var first = cars.first ?? Car()
            if first.id.isEmpty { first.id = Car.newID("") }
            cars = [first]
            move("", to: first.id)
        }
        cars.append(new)
        carID = new.id
    }

    /// Everything saved under one car's label goes to another. Anything new that is saved by car belongs here too.
    private func move(_ old: String, to new: String) {
        if let codes = codeHistory[old] {
            codeHistory[old] = nil
            codeHistory[new] = (codeHistory[new] ?? [:]).merging(codes) { CodeSeen(first: min($0.first, $1.first), last: max($0.last, $1.last), count: $0.count + $1.count) }
        }
        if events.contains(where: { $0.car == old }) { events = events.map { var e = $0; if e.car == old { e.car = new }; return e } }
        if backupCars.values.contains(old) { backupCars = backupCars.mapValues { $0 == old ? new : $0 } }
        if mods.contains(where: { $0.car == old }) { mods = mods.map { var m = $0; if m.car == old { m.car = new }; return m } }
        if codes != nil, (codesCar ?? "") == old { codesCar = new }
    }

    /// The cars the owner added that can be this one. A car whose VIN Plugd has seen is another one.
    var unmatched: [Car] { cars.filter { $0.byHand && $0.tail == nil } }

    /// A car the owner added is one FORScan found: they become one, with the owner's name.
    private func join(_ hand: Car, to id: String) {
        guard let i = cars.firstIndex(where: { $0.id == id }) else { return }
        cars[i].name = hand.name ?? cars[i].name
        cars.removeAll { $0.id == hand.id }
        move(hand.id, to: id)
        if carID == hand.id { carID = id }
    }

    /// Asks once which car FORScan found, when the owner added some. The question waits for another sheet to close.
    private func askWhichCar() {
        guard let id = askCar else { return }
        guard !unmatched.isEmpty, cars.contains(where: { $0.id == id }) else { askCar = nil; return }
        if prompt == nil { prompt = .whichCar(id) }
    }

    /// The answer; nil means it is a new car.
    func answerWhichCar(_ hand: Car?, for id: String) {
        askCar = nil
        prompt = nil
        guard let hand else { return }
        let before = (cars, carID, codeHistory, events, backupCars, codesCar, mods)
        join(hand, to: id)
        tell(Note(title: String(format: L("Saved as one car: %@"), hand.title), action: (L("Undo"), { [weak self] in
            guard let self else { return }
            (self.cars, self.carID, self.codeHistory, self.events, self.backupCars, self.codesCar, self.mods) = before
        })))
    }

    /// A car's label for the screen: a car added by hand has its name.
    func shownLabel(_ id: String) -> String {
        guard let r = id.range(of: Car.added) else { return id }
        return cars.first { $0.id == id }?.title ?? (r.lowerBound == id.startIndex ? L("Your car") : String(id[..<r.lowerBound]))
    }

    /// Looks for cars in what FORScan added to its log since the last look. The newest one becomes the current car.
    func findCars() {
        askWhichCar()
        guard !findingCars, let log = forscanLog() else { return }
        let size = fileSize(log)
        let restarted = size < carLogRead   // a new log
        if restarted { carLogRead = 0 }
        guard size > carLogRead else { return }
        findingCars = true
        let from = carLogRead
        Task {
            var (found, read) = await Task.detached { Self.newCars(in: log, from: from) }.value
            findingCars = false
            carLogRead = read
            (found, removedCars) = Self.withoutRemoved(found, removed: removedCars, fresh: from > 0 || restarted)
            guard !found.isEmpty else { return }
            let old = cars
            let (all, newest) = Self.merged(old, found)
            cars = all
            // The first look reads the whole log again: it must not undo a car the owner switched to.
            if from > 0 || !all.contains(where: { $0.id == carID }) { carID = newest }
            for c in found where !old.contains(where: { $0.id == c.id }) {
                if let hand = cars.first(where: { $0.byHand && $0.tail != nil && $0.tail == c.vinTail.map(String.init) }) { join(hand, to: c.id) }   // the same VIN
                else if c.id == newest { askCar = c.id }
            }
            askWhichCar()
        }
    }

    /// Old log lines don't bring a removed car back. A new connection (`fresh`) does.
    nonisolated static func withoutRemoved(_ found: [Car], removed: Set<String>, fresh: Bool) -> ([Car], Set<String>) {
        fresh ? (found, removed.subtracting(found.map(\.id))) : (found.filter { !removed.contains($0.id) }, removed)
    }

    /// Forgets a car: its name and code history. Backup files stay.
    func remove(_ c: Car) {
        let place = cars.firstIndex { $0.id == c.id } ?? cars.count, history = codeHistory[c.id], past = events, picked = carID
        defer {
            tell(Note(title: String(format: L("Removed: %@"), c.title), detail: c.byHand ? L("Plugd forgets its name and code history. Its backup files stay") : L("Plugd forgets its name and code history. Its backup files stay. If you connect FORScan to this car again, it comes back"),
                      action: (L("Undo"), { [weak self] in self?.bringBack(c, at: place, history: history, events: past.filter { $0.car == c.id }, picked: picked) })))
        }
        removedCars.insert(c.id)
        cars.removeAll { $0.id == c.id }
        codeHistory[c.id] = nil
        events.removeAll { $0.car == c.id }
        if carID == c.id { carID = cars.last?.id }
    }

    private func bringBack(_ c: Car, at place: Int, history: [String: CodeSeen]?, events old: [Event], picked: String?) {
        removedCars.remove(c.id)
        guard !cars.contains(where: { $0.id == c.id }) else { return }
        cars.insert(c, at: min(place, cars.count))
        codeHistory[c.id] = history
        events = (events + old).sorted { $0.date < $1.date }
        carID = picked
    }

    nonisolated static func newCars(in log: URL, from: UInt64) -> ([Car], UInt64) {
        guard let f = try? FileHandle(forReadingFrom: log) else { return ([], from) }
        defer { try? f.close() }
        guard (try? f.seek(toOffset: from)) != nil, let data = try? f.readToEnd(), let end = data.lastIndex(of: 10) else { return ([], from) }
        // A line FORScan is still writing waits for the next look.
        let whole = data[data.startIndex...end]
        return (logCars(Engine.logLines(whole, with: " Vehicle] ")), from + UInt64(whole.count))
    }

    /// Every car in the log, oldest first, each once at its last place.
    nonisolated static func logCars(_ log: String) -> [Car] {
        var all: [Car] = []
        for line in log.split(whereSeparator: \.isNewline) where line.contains(" Vehicle] ") {
            guard let id = carLabel(log: String(line)), let v = line.range(of: " Vehicle] "), let vin = line.range(of: ", VIN: ", options: .backwards) else { continue }
            let words = line[v.upperBound..<vin.lowerBound].split(separator: " ")
            let two = words.prefix(2).joined(separator: " ")
            let model = words.count > 2 && twoWordModels.contains(words[2].lowercased()) ? two + " " + words[2] : two
            all.removeAll { $0.id == id }
            all.append(Car(id: id, model: model, year: carInfo(log: String(line))?.year))
        }
        return all
    }
    /// The second half of names like Transit Connect, Grand C-Max and Town Car.
    private nonisolated static let twoWordModels: Set = ["connect", "custom", "c-max", "victoria", "car", "marquis", "hundred", "trac", "mach-e", "duty", "x", "gt"]

    /// Adds the found cars and keeps what the owner chose. Choices made before any car was known go to the newest one.
    nonisolated static func merged(_ old: [Car], _ found: [Car]) -> ([Car], String?) {
        var all = old
        for c in found {
            if let i = all.firstIndex(where: { $0.id == c.id }) { all[i].model = c.model; all[i].year = c.year } else { all.append(c) }
        }
        if let last = found.last, let i = all.firstIndex(where: \.id.isEmpty) {
            let draft = all.remove(at: i)
            if !old.contains(where: { $0.id == last.id }), let j = all.firstIndex(where: { $0.id == last.id }) {
                all[j].name = draft.name
            }
        }
        return (all, found.last?.id)
    }

    /// The car itself gave its VIN: show that car, or an unknown one when Plugd has not seen it yet. Only the end of the VIN is kept.
    func recognize(vin: String?) {
        guard let vin, cars.contains(where: { !$0.id.isEmpty }) else { return }
        let id = Self.carRead(vin: vin, chosen: car, last: nil, in: cars)
        if let i = cars.firstIndex(where: { $0.id == id && $0.byHand && $0.tail == nil }) { cars[i].tail = String(vin.suffix(5)) }
        if carID != id { carID = id }
    }

    /// The car an answer came from. Its VIN beats everything. A car added by hand has none until its first answer, so then the owner's choice counts.
    /// Without a VIN it is the chosen car when it was added by hand, else the `last` one FORScan connected to.
    nonisolated static func carRead(vin: String?, chosen: Car, last: String?, in cars: [Car]) -> String? {
        guard let vin else { return chosen.byHand ? chosen.id : last }
        return known(vin: vin, in: cars)?.id ?? (chosen.byHand && chosen.tail == nil ? chosen.id : nil)
    }

    nonisolated static func known(vin: String, in cars: [Car]) -> Car? {
        cars.first { $0.vinTail.map { vin.hasSuffix($0) } ?? false }
    }

    nonisolated static func carsSelfTest() -> [String] {
        var fails: [String] = []
        let check = { (what: String, ok: Bool) in if !ok { fails.append("cars: " + what) } }
        let a = "2026 [Ford Vehicle] Ford Focus 1.0L ( 2018 MY ), VIN: 1FA*********11111\r\n"
        let b = "2026 [Ford Vehicle] Ford Transit Connect 1.5L ( 2021 MY ), VIN: 1FA*********23456\r\n"
        let demo = "2026 [Ford Vehicle] Ford Focus Zetec 1.8L 2002 MY, VIN: FOR*********\r\n"
        let got = logCars(a + b + demo + a)
        check("log", got.map(\.id) == ["Ford Transit · VIN …23456", "Ford Focus · VIN …11111"] && got.first?.model == "Ford Transit Connect" && got.last?.year == "2018")
        check("car lines from bytes", logCars(Engine.logLines(Data(("noise\r\n" + a + "x\rVehicle]\n" + b + demo + a.dropLast()).utf8), with: " Vehicle] ")) == got)
        let draft = Car(name: "Blue one")
        let (first, id) = merged([draft], [got[1]])
        check("draft moves to the first car", first.count == 1 && first[0].name == "Blue one" && id == got[1].id)
        let (again, _) = merged(first, [got[1]])
        check("owner's choices stay", again == first)
        let gone: Set = [got[1].id]
        check("removed car stays away", withoutRemoved(got, removed: gone, fresh: false) == ([got[0]], gone))
        check("removed car returns when connected", withoutRemoved(got, removed: gone, fresh: true) == (got, []))
        let tags = ["a.abt": got[0].id, "b.abt": got[1].id]
        check("backups by car", carBackups(["a.abt"], of: got[1].id, cars: tags) == 0 && carBackups(["a.abt", "b.abt", "c.abt"], of: got[1].id, cars: tags) == 2 && carBackups(["a.abt"], of: "", cars: tags) == 1)
        var twin = got[1]; twin.id = "Ford Focus · VIN …22222"
        check("menu line", got[1].line(among: got) == "Ford Focus  2018" && twin.line(among: got + [twin]) == "Ford Focus  2018  \u{2066}…22222\u{2069}")
        check("vin", known(vin: "1FAHP2E89DG123456", in: got)?.model == "Ford Transit Connect" && known(vin: "1FAHP2E89DG100000", in: got) == nil && known(vin: "1FAHP2E89DG100000", in: [draft]) == nil)
        var hand = Car(id: Car.newID("Ford F-150"), model: "Ford F-150")
        let read = { (vin: String?, chosen: Car) in carRead(vin: vin, chosen: chosen, last: got[1].id, in: got + [hand]) }
        check("added car: no VIN end of its own", hand.byHand && hand.vinTail == nil && !got[0].byHand)
        check("added car: codes without a VIN", read(nil, hand) == hand.id && read(nil, got[0]) == got[1].id)
        check("added car: first VIN", read("1FAHP2E89DG100000", hand) == hand.id && read("1FAHP2E89DG123456", hand) == got[0].id && read("1FAHP2E89DG100000", got[0]) == nil)
        hand.tail = "00000"
        check("added car: its VIN is known", read("1FAHP2E89DG100000", got[0]) == hand.id && read("1FAHP2E89DG199999", hand) == nil)
        for (text, want) in [("014 \r0: 49 02 01 31 46 41 \r1: 48 50 32 45 38 39 44 \r2: 47 31 32 33 34 35 36 \r\r>", "1FAHP2E89DG123456"),
                             ("49 02 01 00 00 00 31\r49 02 02 46 41 48 50\r49 02 03 32 45 38 39\r49 02 04 44 47 31 32\r49 02 05 33 34 35 36\r>", "1FAHP2E89DG123456"),
                             ("NO DATA\r>", nil), ("7F 09 12\r>", nil), ("49 02 01 31 46 41\r>", nil)] as [(String, String?)] {
            check("VIN reply \(want ?? text.debugDescription)", ELM.vin(text) == want)
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-cars-\(getpid()).log")
        defer { try? FileManager.default.removeItem(at: dir) }
        try? Data((a + b.dropLast(6)).utf8).write(to: dir)
        let (one, end) = newCars(in: dir, from: 0)
        try? Data((a + b).utf8).write(to: dir)
        let (two, _) = newCars(in: dir, from: end)
        check("half-written line", one.count == 1 && two.map(\.model) == ["Ford Transit Connect"])
        // 0.4.x also saved a shape and a paint color.
        let old = Data(#"[{"id":"x","model":"Ford Focus","name":"Mine","picked":"suv","paint":"red"}]"#.utf8)
        check("cars saved by an older Plugd", (try? JSONDecoder().decode([Car].self, from: old))?.first?.name == "Mine")
        return fails
    }
}

extension ELM {
    /// The car's 17-character VIN from its answer to 0902, or nil when it is missing, cut short or mixed up.
    static func vin(_ text: String) -> String? {
        var bytes: [UInt8] = []
        for line in text.elmLines {
            let words = line.split(separator: " ").drop { $0.hasSuffix(":") }
            let b = words.compactMap { $0.count == 2 ? UInt8($0, radix: 16) : nil }
            guard b.count == words.count else { continue }   // the length line, or an error
            bytes += b.starts(with: [0x49, 0x02]) ? Array(b.dropFirst(3)) : b
        }
        let vin = String(decoding: bytes.filter { $0 != 0 }, as: UTF8.self)
        return vin.range(of: "^[A-HJ-NPR-Z0-9]{17}$", options: .regularExpression) == nil ? nil : vin
    }

    /// Headers must be off, and the car's protocol already found.
    func vin() -> String? { Self.vin(ask("0902", timeout: 3) { Self.vin($0) != nil || $0.contains("NO DATA") || $0.contains("7F") }) }
}
