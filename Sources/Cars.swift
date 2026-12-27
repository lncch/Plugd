import SwiftUI

/// The body types Plugd has pictures of (assets/cars, made by tools/cars).
enum CarShape: String, CaseIterable, Codable, Identifiable {
    case sedan, hatchback, suv, pickup, coupe, mpv, van
    var id: Self { self }

    var title: String {
        switch self {
        case .sedan: "Sedan"
        case .hatchback: "Hatchback"
        case .suv: "SUV"
        case .pickup: "Pickup"
        case .coupe: "Coupe"
        case .mpv: "Minivan"
        case .van: "Van"
        }
    }

    /// Model words in FORScan's name for the car → its body. The first match wins, so longer names come first.
    static let models: [(String, CarShape)] = [
        ("transit connect", .mpv), ("tourneo", .mpv), ("grand c-max", .mpv), ("c-max", .mpv), ("b-max", .mpv), ("s-max", .mpv), ("galaxy", .mpv),
        ("windstar", .mpv), ("freestar", .mpv), ("monterey", .mpv), ("mazda 5", .mpv), ("mazda5", .mpv), ("mpv", .mpv), ("premacy", .mpv),
        ("mustang mach", .suv), ("mach-e", .suv), ("mustang", .coupe), ("mx-5", .coupe), ("miata", .coupe), ("rx-8", .coupe), ("probe", .coupe), ("cougar", .coupe), ("thunderbird", .coupe), ("ford gt", .coupe), ("puma", .suv),
        ("sport trac", .pickup), ("f-150", .pickup), ("f150", .pickup), ("f-250", .pickup), ("f-350", .pickup), ("f-450", .pickup), ("f-550", .pickup), ("f-series", .pickup), ("super duty", .pickup),
        ("raptor", .pickup), ("lightning", .pickup), ("ranger", .pickup), ("maverick", .pickup), ("bt-50", .pickup), ("mark lt", .pickup), ("b-series", .pickup),
        ("transit", .van), ("e-150", .van), ("e-250", .van), ("e-350", .van), ("e-450", .van), ("e-series", .van), ("econoline", .van),
        ("explorer", .suv), ("expedition", .suv), ("escape", .suv), ("edge", .suv), ("bronco", .suv), ("kuga", .suv), ("ecosport", .suv), ("everest", .suv), ("territory", .suv), ("endeavour", .suv), ("excursion", .suv), ("flex", .suv), ("freestyle", .suv), ("taurus x", .suv),
        ("navigator", .suv), ("aviator", .suv), ("nautilus", .suv), ("corsair", .suv), ("mkc", .suv), ("mkx", .suv), ("mkt", .suv), ("mountaineer", .suv), ("mariner", .suv), ("cx-", .suv), ("tribute", .suv),
        ("ka", .hatchback), ("ka+", .hatchback), ("fiesta", .hatchback), ("focus", .hatchback), ("fusion", .sedan), ("figo", .hatchback), ("mazda 2", .hatchback), ("mazda2", .hatchback), ("mazda 3", .hatchback), ("mazda3", .hatchback), ("demio", .hatchback), ("axela", .hatchback),
        ("taurus", .sedan), ("mondeo", .sedan), ("five hundred", .sedan), ("crown victoria", .sedan), ("contour", .sedan), ("escort", .sedan), ("falcon", .sedan), ("sable", .sedan), ("milan", .sedan), ("marquis", .sedan), ("montego", .sedan),
        ("continental", .sedan), ("town car", .sedan), ("zephyr", .sedan), ("mkz", .sedan), ("mks", .sedan), ("lincoln ls", .sedan), ("mazda 6", .sedan), ("mazda6", .sedan), ("atenza", .sedan),
    ]

    /// nil when the name is not in the list: the car then stays under its cover until its owner picks a shape.
    static func of(_ name: String) -> CarShape? {
        let n = " " + name.lowercased() + " "
        return models.first { n.contains(" " + $0.0 + ($0.0.count < 3 ? " " : "")) }?.1
    }
}

enum Paint: String, CaseIterable, Codable, Identifiable {
    case blue, white, silver, gray, black, red, orange, green
    var id: Self { self }

    var color: Color {
        let h: UInt32 = switch self {
        case .blue: 0x2F5D8C
        case .white: 0xF4F4F4
        case .silver: 0xB4B8BB
        case .gray: 0x6B6F73
        case .black: 0x1F1F21
        case .red: 0xA8322A
        case .orange: 0xD9772B
        case .green: 0x3F5E4A
        }
        return Color(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255)
    }

    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// A car Plugd has seen in FORScan's log, and how its owner wants it to look.
struct Car: Codable, Equatable, Identifiable {
    /// The label code history and backups use, "Ford Mondeo · VIN …23456". Empty before the first car is known.
    var id = ""
    var model = ""
    var year: String?
    /// What the owner typed or picked, instead of FORScan's name and Plugd's guess.
    var name: String?
    var picked: CarShape?
    var paint = Paint.blue

    var shape: CarShape? { picked ?? CarShape.of(model) }
    var title: String { name ?? (model.isEmpty ? L("Your car") : model) }
    var vinTail: Substring? { id.isEmpty ? nil : id.suffix(5) }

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
        if let i = cars.firstIndex(where: { $0.id == c.id }) { cars[i] = c } else { cars.append(c) }
        carID = c.id
    }

    /// Looks for cars in what FORScan added to its log since the last look. The newest one becomes the current car.
    func findCars() {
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
            let (all, newest) = Self.merged(cars, found)
            cars = all
            // The first look reads the whole log again: it must not undo a car the owner switched to.
            if from > 0 || !found.contains(where: { $0.id == carID }) { carID = newest }
        }
    }

    /// Old log lines don't bring a removed car back. A new connection (`fresh`) does.
    nonisolated static func withoutRemoved(_ found: [Car], removed: Set<String>, fresh: Bool) -> ([Car], Set<String>) {
        fresh ? (found, removed.subtracting(found.map(\.id))) : (found.filter { !removed.contains($0.id) }, removed)
    }

    /// Forgets a car: its name, look and code history. Backup files stay.
    func remove(_ c: Car) {
        removedCars.insert(c.id)
        cars.removeAll { $0.id == c.id }
        codeHistory[c.id] = nil
        if carID == c.id { carID = cars.last?.id }
    }

    nonisolated static func newCars(in log: URL, from: UInt64) -> ([Car], UInt64) {
        guard let f = try? FileHandle(forReadingFrom: log) else { return ([], from) }
        defer { try? f.close() }
        guard (try? f.seek(toOffset: from)) != nil, let data = try? f.readToEnd(), let end = data.lastIndex(of: 10) else { return ([], from) }
        // A line FORScan is still writing waits for the next look.
        let whole = data[data.startIndex...end]
        return (logCars(String(decoding: whole, as: UTF8.self)), from + UInt64(whole.count))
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
                (all[j].name, all[j].picked, all[j].paint) = (draft.name, draft.picked, draft.paint)
            }
        }
        return (all, found.last?.id)
    }

    /// The car itself gave its VIN: show that car, or an unknown one when FORScan has not connected to it yet. The VIN is not kept.
    func recognize(vin: String?) {
        guard let vin, cars.contains(where: { !$0.id.isEmpty }) else { return }
        let known = Self.known(vin: vin, in: cars)?.id
        if carID != known { carID = known }
    }

    nonisolated static func known(vin: String, in cars: [Car]) -> Car? {
        cars.first { $0.vinTail.map { vin.hasSuffix($0) } ?? false }
    }

    nonisolated static func carsSelfTest() -> [String] {
        var fails: [String] = []
        let check = { (what: String, ok: Bool) in if !ok { fails.append("cars: " + what) } }
        for (name, want) in [("Ford Mondeo EVOS", CarShape.sedan), ("Ford F-150", .pickup), ("Ford Transit Connect", .mpv), ("Ford Transit", .van), ("Ford Mustang", .coupe),
                             ("Ford Mustang Mach-E", .suv), ("Ford Escape", .suv), ("Ford Focus", .hatchback), ("MAZDA CX-5", .suv), ("Ford Grand C-Max", .mpv), ("Lincoln Town Car", .sedan), ("Ford Ka", .hatchback)] {
            check(name, CarShape.of(name) == want)
        }
        check("unknown model", CarShape.of("Ford Something") == nil && CarShape.of("") == nil)
        let a = "2026 [Ford Vehicle] Ford Focus 1.0L ( 2018 MY ), VIN: 1FA*********11111\r\n"
        let b = "2026 [Ford Vehicle] Ford Transit Connect 1.5L ( 2021 MY ), VIN: 1FA*********23456\r\n"
        let demo = "2026 [Ford Vehicle] Ford Focus Zetec 1.8L 2002 MY, VIN: FOR*********\r\n"
        let got = logCars(a + b + demo + a)
        check("log", got.map(\.id) == ["Ford Transit · VIN …23456", "Ford Focus · VIN …11111"] && got.first?.model == "Ford Transit Connect" && got.last?.year == "2018")
        let draft = Car(name: "Blue one", picked: .suv, paint: .red)
        let (first, id) = merged([draft], [got[1]])
        check("draft moves to the first car", first.count == 1 && first[0].name == "Blue one" && first[0].shape == .suv && first[0].paint == .red && id == got[1].id)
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
        for (text, want) in [("014 \r0: 49 02 01 31 46 41 \r1: 48 50 32 45 38 39 44 \r2: 47 31 32 33 34 35 36 \r\r>", "1FAHP2E89DG123456"),
                             ("49 02 01 00 00 00 31\r49 02 02 46 41 48 50\r49 02 03 32 45 38 39\r49 02 04 44 47 31 32\r49 02 05 33 34 35 36\r>", "1FAHP2E89DG123456"),
                             ("NO DATA\r>", nil), ("7F 09 12\r>", nil), ("49 02 01 31 46 41\r>", nil)] as [(String, String?)] {
            check("VIN reply \(want ?? text.debugDescription)", ELM.vin(text) == want)
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-cars-\(getpid()).log")
        defer { try? FileManager.default.removeItem(at: dir) }
        try? Data((a + b.dropLast(6)).utf8).write(to: dir)
        let (one, read) = newCars(in: dir, from: 0)
        try? Data((a + b).utf8).write(to: dir)
        let (two, _) = newCars(in: dir, from: read)
        check("half-written line", one.count == 1 && two.map(\.model) == ["Ford Transit Connect"])
        let pictures = ["cover", "laptop", "adapter"] + CarShape.allCases.flatMap { s in ["\(s)-lit"] + Paint.allCases.map { "\(s)-\($0)" } }
        for name in pictures where (Picture.read(name)?.size.width ?? 0) < 100 { fails.append("cars: picture \(name)") }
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
    func vin() -> String? { Self.vin(send("0902", timeout: 3)) }
}

// MARK: - Pictures

/// The studio pictures in the app's Resources/cars. Each one is read once, when it is first shown.
@MainActor enum Picture {
    private static var seen: [String: NSImage] = [:]

    static func load(_ name: String) -> NSImage? {
        if let i = seen[name] { return i }
        seen[name] = read(name)
        return seen[name]
    }

    nonisolated static func read(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "heic", subdirectory: "cars").flatMap { NSImage(contentsOf: $0) }
    }

    @ViewBuilder static func view(_ name: String) -> some View {
        if let i = load(name) { Image(nsImage: i).resizable().interpolation(.high) }
    }
}

/// One car, seen from the front corner. Without a shape it stands under its dust cover.
/// The picture is larger than the 370 × 150 box, because the shadow runs past the car.
struct CarView: View, Equatable {
    let shape: CarShape?
    var paint = Paint.blue
    var lights = false

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / 370
            ZStack(alignment: .topLeading) {
                if let shape {
                    ZStack {
                        Picture.view("\(shape)-\(paint)").id(paint).transition(.opacity)
                        Picture.view("\(shape)-lit").opacity(lights ? 1 : 0).animation(.lights, value: lights)
                    }
                    .id(shape).transition(.opacity)
                } else {
                    // The cover is pulled up and away.
                    Picture.view("cover").transition(.asymmetric(insertion: .opacity, removal: .offset(y: -46 * k).combined(with: .opacity)))
                }
            }
            .frame(width: 430 * k, height: 206.4 * k).offset(x: -30 * k, y: -21 * k)
            .animation(.uncover, value: shape).animation(.plugd, value: paint)
        }
        .aspectRatio(370 / 150, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
