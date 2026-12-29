import SwiftUI

/// Something Plugd saw or did on a car. Kept on this Mac only, never sent.
struct Event: Codable, Equatable {
    /// Text, not an enum: an older Plugd must be able to read what a newer one saved.
    static let codes = "codes", clean = "clean", cleared = "cleared", battery = "battery"
    var date: Date
    /// The car's label, "" when unknown.
    var car: String
    var kind: String
    var codes: [String] = []
    var volts: String?
}

/// One entry on the History page.
struct Moment: Identifiable, Equatable {
    enum What: Equatable { case event(Event), backup(URL), drive(URL) }
    let date: Date
    let what: What

    var id: String {
        switch what {
        case .event(let e): "\(e.kind) \(e.date.timeIntervalSince1970) \(e.codes.joined())"
        case .backup(let u), .drive(let u): u.lastPathComponent
        }
    }
}

extension Engine {
    func note(_ kind: String, car: String?, codes: [String] = [], volts: String? = nil) {
        events = Self.adding(Event(date: Date(), car: car ?? "", kind: kind, codes: codes, volts: volts), to: events)
    }

    /// The same result twice on one day is one entry. "No codes" right after a clear says nothing new.
    nonisolated static func adding(_ e: Event, to old: [Event], calendar: Calendar = .current) -> [Event] {
        var all = old
        if let i = all.lastIndex(where: { $0.car == e.car && ($0.kind == Event.battery) == (e.kind == Event.battery) }), calendar.isDate(all[i].date, inSameDayAs: e.date) {
            if all[i].kind == e.kind, Set(all[i].codes) == Set(e.codes) { all[i] = e; return all }
            if all[i].kind == Event.cleared, e.kind == Event.clean { return all }
        }
        return Array((all + [e]).suffix(1000))
    }

    /// Entries this Plugd can't read are left out; the rest stay.
    nonisolated static func savedEvents(_ data: Data?) -> [Event] {
        struct Maybe: Decodable { let event: Event?; init(from d: Decoder) { event = try? Event(from: d) } }
        return data.flatMap { try? JSONDecoder().decode([Maybe].self, from: $0) }?.compactMap(\.event) ?? []
    }

    /// Everything about one car, the newest first. Codes of an unknown car are shown when there is only one car, and files of an unknown car always.
    nonisolated static func moments(car: String, cars: Int, events: [Event], seen: [String: [String: CodeSeen]], files: [(url: URL, date: Date)], fileCars: [String: String], calendar: Calendar = .current) -> [Moment] {
        let mine = { (label: String) in label == car || label.isEmpty && cars < 2 }
        let own = events.filter { mine($0.car) && [Event.codes, Event.clean, Event.cleared, Event.battery].contains($0.kind) }
        // Codes read before this page existed: only their first day is known.
        var older: [Date: [String]] = [:]
        for (label, codes) in seen where mine(label) {
            for (code, s) in codes where !own.contains(where: { $0.codes.contains(code) && ($0.date <= s.first || calendar.isDate($0.date, inSameDayAs: s.first)) }) {
                older[calendar.startOfDay(for: s.first), default: []].append(code)
            }
        }
        let past = older.map { Event(date: $0.key, car: car, kind: Event.codes, codes: $0.value.sorted()) }
        let saved = files.compactMap { f -> Moment? in
            let name = f.url.lastPathComponent, backup = isBackup(f.url)
            guard backup || isDrive(f.url), fileCars[name].map({ $0 == car || car.isEmpty }) ?? true else { return nil }
            return Moment(date: backup ? f.date : driveDate(name) ?? f.date, what: backup ? .backup(f.url) : .drive(f.url))
        }
        return ((own + past).map { Moment(date: $0.date, what: .event($0)) } + saved).sorted { $0.date > $1.date }
    }

    /// A file Record made.
    nonisolated static func isDrive(_ url: URL) -> Bool { url.pathExtension.lowercased() == "csv" && url.lastPathComponent.hasPrefix("Dashboard ") }
    private nonisolated static func driveDate(_ name: String) -> Date? { isoFormatter("yyyy-MM-dd HH.mm.ss").date(from: String(name.dropFirst(10).dropLast(4))) }

    nonisolated static func eventsSelfTest() -> [String] {
        var fails: [String] = []
        let check = { (what: String, ok: Bool) in if !ok { fails.append("history: " + what) } }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let day = { (d: Double) in Date(timeIntervalSince1970: d * 86400 + 36000) }
        let event = { (d: Double, kind: String, codes: [String], car: String) in Event(date: day(d), car: car, kind: kind, codes: codes) }
        let add = { (new: [Event]) in new.reduce(into: [Event]()) { $0 = adding($1, to: $0, calendar: cal) } }
        check("same day", add([event(1, "codes", ["A", "B"], "x"), event(1.1, "codes", ["B", "A"], "x")]).map(\.date) == [day(1.1)])
        check("next day", add([event(1, "codes", ["A"], "x"), event(2, "codes", ["A"], "x")]).count == 2)
        check("another car", add([event(1, "clean", [], "x"), event(1.1, "clean", [], "y")]).count == 2)
        check("clean after a clear", add([event(1, "cleared", ["A"], "x"), event(1.1, "clean", [], "x")]).map(\.kind) == ["cleared"])
        check("code back after a clear", add([event(1, "cleared", ["A"], "x"), event(1.1, "codes", ["A"], "x")]).count == 2)
        check("battery stands alone", add([event(1, "clean", [], "x"), event(1.1, "battery", [], "x"), event(1.2, "clean", [], "x")]).map(\.kind) == ["clean", "battery"])
        let data = Data(#"[{"date":0,"car":"x","kind":"codes","codes":["A"]},{"when":1},{"date":0,"car":"x","kind":"later","codes":[],"more":2}]"#.utf8)
        check("newer entries", savedEvents(data).map(\.kind) == ["codes", "later"] && savedEvents(Data("[".utf8)).isEmpty)
        let url = { URL(fileURLWithPath: "/tmp/" + $0) }
        let files = [(url: url("BCM.abt"), date: day(3)), (url: url("Dashboard 1970-01-05 10.00.00.csv"), date: day(9)), (url: url("license.key"), date: day(3)), (url: url("Notes.csv"), date: day(3))]
        let seen = ["x": ["A": CodeSeen(first: day(1), last: day(6), count: 2), "B": CodeSeen(first: day(2), last: day(2), count: 1)], "y": ["C": CodeSeen(first: day(1), last: day(1), count: 1)]]
        let list = { (car: String, cars: Int) in moments(car: car, cars: cars, events: [event(2, "codes", ["B"], "x"), event(6, "cleared", ["A"], "x"), event(7, "later", [], "x")], seen: seen, files: files, fileCars: ["BCM.abt": "x"], calendar: cal) }
        check("order", list("x", 1).map { m -> String in if case .event(let e) = m.what { return e.kind + e.codes.joined() }; return m.id } == ["clearedA", "Dashboard 1970-01-05 10.00.00.csv", "BCM.abt", "codesB", "codesA"])
        check("two cars", list("x", 2).count == 5 && list("y", 2).map(\.id) == ["Dashboard 1970-01-05 10.00.00.csv", list("y", 2).last!.id] && list("y", 2).last!.id.hasSuffix(" C"))
        for commas in [false, true] {   // a name with a comma, in both ways of writing numbers
            let d = Drive(csv: csv([0x67, 0x0C], [csvRow(0, [80, 800], commas: commas), csvRow(1.5, [80.5, nil], commas: commas)], commas: commas))
            check("drive, name with a comma \(commas)", d?.seconds == 1.5 && d?.lines.map(\.pid.id) == [0x67, 0x0C] && d?.lines.first?.high == 80.5)
        }
        let drive = Drive(csv: csv([0x0C, 0x05], [csvRow(0, [800, nil]), csvRow(1.5, [900.4, 80]), "broken", "2.0,nan,inf", "nan,1,2"]))
        check("drive", drive?.seconds == 2 && drive?.lines.map(\.pid.id) == [0x0C, 0x05] && drive?.lines.map(\.points.count) == [2, 1] && Drive(csv: "Seconds,Engine speed (rpm)\n") == nil && Drive(csv: "a,b\n1,2\n") == nil)
        check("long drive", Drive.thin((0..<5000).map { Trace.Point(t: Double($0), v: $0 == 777 ? 99 : 1) }).count < 900 && Drive.thin((0..<5000).map { Trace.Point(t: Double($0), v: $0 == 777 ? 99 : 1) }).contains { $0.v == 99 })
        return fails
    }
}

/// A recording, read back from its CSV file.
struct Drive {
    struct Line { let pid: ELM.PID; let low, high: Double; let points: [Trace.Point] }
    let seconds: Double
    let lines: [Line]

    init?(csv: String) {
        let rows = csv.replacingOccurrences(of: "\u{FEFF}", with: "").split(whereSeparator: \.isNewline).map(Self.cells)
        guard let head = rows.first, head.first == "Seconds" else { return nil }
        let body = rows.dropFirst().filter { $0.count == head.count && Double($0[0])?.isFinite == true }
        guard let end = body.last.flatMap({ Double($0[0]) }) else { return nil }
        seconds = end
        lines = head.indices.dropFirst().compactMap { i in
            guard let pid = ELM.known(nil).first(where: { "\($0.name) (\($0.unit))" == head[i] }) else { return nil }
            let p = body.compactMap { r in Double(r[i]).flatMap { $0.isFinite ? Trace.Point(t: Double(r[0]) ?? 0, v: $0) : nil } }
            guard let low = p.map(\.v).min(), let high = p.map(\.v).max() else { return nil }
            return Line(pid: pid, low: low, high: high, points: Self.thin(p))
        }
        if lines.isEmpty { return nil }
    }

    /// The columns of one line. With ";" between them the numbers have a decimal comma. A comma inside quotes belongs to the name.
    static func cells(_ line: Substring) -> [String] {
        if line.contains(";") { return line.split(separator: ";", omittingEmptySubsequences: false).map { $0.hasPrefix("\"") ? $0.filter { $0 != "\"" } : $0.replacingOccurrences(of: ",", with: ".") } }
        var quoted = false, cells = [""]
        for c in line {
            if c == "\"" { quoted.toggle() } else if c == ",", !quoted { cells.append("") } else { cells[cells.count - 1].append(c) }
        }
        return cells
    }

    /// Fewer points than the screen has, keeping every top and bottom.
    static func thin(_ p: [Trace.Point], to most: Int = 400) -> [Trace.Point] {
        guard p.count > most * 2 else { return p }
        let step = (p.count + most - 1) / most
        return stride(from: 0, to: p.count, by: step).flatMap { i -> [Trace.Point] in
            let part = p[i..<min(i + step, p.count)]
            let ends = [part.min { $0.v < $1.v }, part.max { $0.v < $1.v }].compactMap { $0 }
            return ends.sorted { $0.t < $1.t }
        }
    }

    var length: String { seconds < 60 ? String(format: L("%lld sec"), Int(seconds)) : String(format: L("%lld min"), Int((seconds / 60).rounded())) }
}

/// What happened to the car, through time: codes, clears, backups and recorded drives.
struct HistoryPage: View {
    @EnvironmentObject var engine: Engine
    @State private var most = 30

    private var moments: [Moment] {
        Engine.moments(car: engine.car.id, cars: engine.cars.count, events: engine.events, seen: engine.codeHistory,
                       files: engine.files.filter { $0 != engine.recordFile?.url }.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()) }, fileCars: engine.backupCars)
    }

    var body: some View {
        let all = moments
        PageFrame(.history, most: 920) {
            VStack(alignment: .leading, spacing: 4) {
                Text(all.isEmpty ? L("Nothing here yet") : engine.car.title).headline(page: true)
                Text("What Plugd finds and saves, with the date").foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            if all.isEmpty {
                HStack(alignment: .top, spacing: 28) {
                    RingPath(stops: [("Engine codes", "When they were found and cleared, so you see if one comes back"),
                                     ("Backups", "What you can go back to, and from which day"),
                                     ("Drives", "Click Record on Live readings while you drive. The graphs then open here")]).frame(maxWidth: .infinity, alignment: .leading)
                    Drawing(kind: .history)
                }
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    let shown = Array(all.prefix(most))
                    ForEach(shown) { MomentRow(moment: $0, last: $0.id == shown.last?.id) }
                    if all.count > most {
                        Button { withAnimation(.plugd) { most += 30 } } label: { Text("Show more") }.buttonStyle(TextButtonStyle()).padding(.leading, 31).padding(.top, 8)
                    }
                }
                .padding(.horizontal, -8)
            }
        }
    }
}

private struct MomentRow: View {
    @EnvironmentObject var engine: Engine
    let moment: Moment
    let last: Bool
    @State private var open = false
    @State private var drive: Drive?
    @State private var unreadable = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch moment.what {
            case .event(let e): face { event(e) }
            case .backup(let url):
                Button { engine.reveal(url) } label: { face { words("Backup saved", url.lastPathComponent) } }.buttonStyle(RowButtonStyle()).help("Show in Finder")
            case .drive(let url):
                Button { withAnimation(.plugd) { open.toggle() } } label: {
                    face(chevron: true) { words("Drive recorded", drive?.length) }
                }
                .buttonStyle(RowButtonStyle()).accessibilityValue(Text(open ? "Open" : "Closed"))
                .contextMenu { Button("Show in Finder") { engine.reveal(url) }; Divider(); Button("Move to Trash") { engine.trash(url) } }
                .task(id: url) {
                    let read = await Task.detached { (try? String(contentsOf: url, encoding: .utf8)).flatMap(Drive.init(csv:)) }.value
                    drive = read; unreadable = read == nil
                }
                if open { opened(url).padding(.leading, 31).padding(.trailing, 8).padding(.top, 6).padding(.bottom, 20).transition(.opacity) }
            }
        }
        .clipped()
        .overlay(alignment: .topLeading) {
            if !last { GeometryReader { g in Rectangle().fill(Theme.edgeOver).frame(width: 1.5, height: max(0, g.size.height - 15)).offset(x: 11.75, y: 29.5) }.allowsHitTesting(false).accessibilityHidden(true) }
        }
    }

    private func face<Words: View>(chevron: Bool = false, @ViewBuilder _ words: () -> Words) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Circle().fill(color).frame(width: 9, height: 9).padding(.top, 6.5).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) { words() }
            Spacer(minLength: 8)
            if chevron { Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.dim).rotationEffect(.degrees(open ? 180 : 0)).padding(.top, 7) }
        }
        .padding(.horizontal, 8).padding(.vertical, 11)
    }

    private var color: Color {
        guard case .event(let e) = moment.what else { return Theme.ink }
        return [Event.codes, Event.battery].contains(e.kind) ? Theme.warn : Theme.good
    }

    @ViewBuilder private func words(_ title: String, _ detail: String?) -> some View {
        Text(LocalizedStringKey(title)).font(.ui(17, .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 6) {
            Text(verbatim: moment.date.shownDay)
            if let detail { Text(verbatim: "·").accessibilityHidden(true); Text(verbatim: "\u{2068}\(detail)\u{2069}").lineLimit(1).truncationMode(.middle) }
        }
        .font(.ui(13)).foregroundStyle(Theme.dim)
    }

    @ViewBuilder private func event(_ e: Event) -> some View {
        switch e.kind {
        case Event.cleared: words("Codes cleared", e.codes.isEmpty ? nil : e.codes.joined(separator: ", "))
        case Event.clean: words("No codes", e.volts.map(OS.volts))
        case Event.battery: words("Battery is low", e.volts.map(OS.volts))
        default:
            words(e.codes.count == 1 ? CodeRow.meaning(e.codes[0], car: e.car) : String(format: L("Codes found: %lld"), e.codes.count), e.codes.count == 1 ? e.codes[0] : nil)
            if e.codes.count > 1 {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(e.codes, id: \.self) { code in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: CodeRow.meaning(code, car: e.car)).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Text(verbatim: code).font(.system(size: 14, design: .monospaced)).foregroundStyle(Theme.soft).fixedSize()
                        }
                    }
                }
                .padding(.top, 6)
            }
        }
    }

    @ViewBuilder private func opened(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let drive {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 28)], alignment: .leading, spacing: 18) {
                    ForEach(drive.lines, id: \.pid.id) { DriveLine(line: $0, seconds: drive.seconds) }
                }
            } else if unreadable { Text("Plugd can't read this recording").foregroundStyle(Theme.warn) }
            Button("Show in Finder") { engine.reveal(url) }.buttonStyle(TextButtonStyle())
        }
    }
}

extension Date {
    /// "Today", "Yesterday" or the date.
    var shownDay: String { text(relative: true) }
    var shownDate: String { text(relative: false) }

    private func text(relative: Bool) -> String {
        let f = DateFormatter()
        f.locale = OS.westernDigits; f.dateStyle = .medium; f.timeStyle = .none; f.doesRelativeDateFormatting = relative
        let day = f.string(from: self)
        return day.prefix(1).capitalized + day.dropFirst()   // "oggi" and "hoy" start a line here
    }
}

/// One reading of a recorded drive: its name, lowest and highest value, and the whole line.
private struct DriveLine: View {
    let line: Drive.Line
    let seconds: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: line.pid.title).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(verbatim: "\u{2066}\(line.pid.format(line.low)) – \(line.pid.format(line.high)) \(L(line.pid.shownUnit()))\u{2069}").font(.ui(13, .medium).monospacedDigit()).fixedSize()
            }
            GeometryReader { g in
                let scale = Trace.scale([line.low, line.high], least: Trace.least(line.pid.unit), old: nil), span = scale.upperBound - scale.lowerBound
                Path { p in
                    p.addLines(line.points.map { CGPoint(x: g.size.width * $0.t / max(seconds, 1), y: g.size.height * (1 - ($0.v - scale.lowerBound) / span)) })
                }
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 44).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}
