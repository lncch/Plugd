import SwiftUI

/// Reads two As-Built backups (FORScan .abt or Ford .ab) and says which blocks differ. Never writes a file.
/// Formats: see design/2026-12-04-group-d-compare.md.
enum AsBuilt {
    /// One block that differs. `old` or `new` is nil when the block is only in one backup.
    struct Change: Hashable {
        let id: String
        let old: String?
        let new: String?
        var module: String { String(id.prefix { $0 != "-" }) }
    }

    enum Result: Equatable {
        case identical
        case blocks([Change], sameModules: Bool)
        /// Lines only in the first file ("- …"), then only in the second ("+ …"): up to 250 of each, and how many more there are.
        case lines([String], more: Int)
        /// Not As-Built data, and too long to compare line by line.
        case tooLong
    }

    /// The file's text, read only. Nil when it cannot be opened.
    static func read(_ url: URL) -> String? { (try? Data(contentsOf: url)).flatMap(text) }

    static func text(_ d: Data) -> String? {
        if d.starts(with: [0xFF, 0xFE]) || d.starts(with: [0xFE, 0xFF]) { return String(data: d, encoding: .utf16) }
        // UTF-16 without a byte-order mark: plain text then has a 0 in every other byte.
        if d.count >= 2, d[d.startIndex] != 0, d[d.startIndex + 1] == 0, let s = String(data: d, encoding: .utf16LittleEndian) { return s }
        if d.count >= 2, d[d.startIndex] == 0, d[d.startIndex + 1] != 0, let s = String(data: d, encoding: .utf16BigEndian) { return s }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1)
    }

    static func compare(_ a: String, _ b: String) -> Result {
        if a == b { return .identical }
        if let x = blocks(a), let y = blocks(b) {
            let dx = Dictionary(x, uniquingKeysWith: { $1 }), dy = Dictionary(y, uniquingKeysWith: { $1 })
            // A block id twice in one file would hide one copy here, so such files are compared line by line.
            if dx.count == x.count, dy.count == y.count {
                var seen = Set<String>()
                let changes = (x + y).map(\.0).filter { seen.insert($0).inserted && dx[$0] != dy[$0] }
                    .map { Change(id: $0, old: dx[$0], new: dy[$0]) }
                if changes.isEmpty { return .identical }
                let modules = { (list: [(String, String)]) in Set(list.map { $0.0.prefix { $0 != "-" } }) }
                return .blocks(changes, sameModules: modules(x) == modules(y))
            }
        }
        let lines = { (s: String) in s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        let la = lines(a), lb = lines(b)
        // shortcut: no line diff past 2,000 lines a file (all-different files take about 2 s there); raise it if real backups ever get that long.
        if la.count > 2000 || lb.count > 2000 { return .tooLong }
        let diff = lb.difference(from: la)
        let removed = diff.removals.compactMap { c -> String? in if case .remove(_, let l, _) = c { return "- " + l }; return nil }
        let added = diff.insertions.compactMap { c -> String? in if case .insert(_, let l, _) = c { return "+ " + l }; return nil }
        if removed.isEmpty, added.isEmpty { return .identical }
        let shown = Array(removed.prefix(250)) + Array(added.prefix(250))
        // An .ab that fell back here still holds the VIN: never show one.
        return .lines(shown.map { Engine.redact($0, secrets: [], user: "") }, more: removed.count + added.count - shown.count)
    }

    /// Block id ("726-01-01") and data bytes as hex without the checksum, in file order.
    /// Nil when the text is not As-Built data Plugd can read (then `compare` falls back to lines).
    static func blocks(_ text: String) -> [(String, String)]? {
        let text = text.replacingOccurrences(of: "\u{FEFF}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let list = text.hasPrefix("<") ? xmlBlocks(text) : abtBlocks(text)
        return list?.isEmpty == false ? list : nil
    }

    private static func isHex(_ c: Character) -> Bool { c.isASCII && c.isHexDigit }

    /// FORScan .abt: ";" comments, then lines like 726G1G1AAAA00000083 (new) or 7260101AAAA00000083 (before 2.3.23).
    private static func abtBlocks(_ text: String) -> [(String, String)]? {
        var out: [(String, String)] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = Array(raw.trimmingCharacters(in: .whitespaces).uppercased())
            if line.isEmpty || line[0] == ";" { continue }
            guard line.count >= 11, line.count % 2 == 1, line[0..<3].allSatisfy(isHex),
                  let block = number(line[3], line[4]), let row = number(line[5], line[6]),
                  line[7...].allSatisfy(isHex) else { return nil }
            out.append((id(String(line[0..<3]), block, row), String(line[7..<(line.count - 2)])))
        }
        return out
    }

    /// Two digits in the old format ("28"), or one byte in the new one: high half as a letter from G, low half hex ("HC").
    private static func number(_ hi: Character, _ lo: Character) -> Int? {
        if hi.isASCII, hi.isNumber { return lo.isASCII && lo.isNumber ? Int(String([hi, lo])) : nil }
        guard let h = hi.asciiValue, h >= 71, h <= 86, isHex(lo), let l = lo.hexDigitValue else { return nil }   // G...V
        return Int(h - 71) * 16 + l
    }

    private static func id(_ module: String, _ block: Int, _ row: Int) -> String {
        String(format: "%@-%02d-%02d", module, block, row)
    }

    /// Ford .ab: <DATA LABEL="726-02-01"><CODE>1E1E</CODE><CODE>0000</CODE><CODE>006C</CODE></DATA>, last byte the checksum.
    private static func xmlBlocks(_ text: String) -> [(String, String)]? {
        // No DTD (<!DOCTYPE, <!ENTITY …) means no entities, so no "billion laughs" or outside files. Real .ab files have none.
        // Only <!-- comments and <![CDATA[ may follow "<!". A byte scan: searching the text is slow on big files.
        let u = Array(text.utf8)
        guard u.count < 4_000_000 else { return nil }
        for i in u.indices.dropLast(2) where u[i] == 0x3C && u[i + 1] == 0x21 && u[i + 2] != 0x2D && u[i + 2] != 0x5B { return nil }
        // The text is already decoded, so an encoding="UTF-16" in the <?xml …?> line would only mislead the parser.
        var body = Substring(text)
        if body.hasPrefix("<?xml"), let end = body.range(of: "?>") { body = body[end.upperBound...] }
        // A streaming parser: no tree, so deep nesting cannot use up the stack.
        let reader = ABReader()
        let parser = XMLParser(data: Data(body.utf8))
        parser.delegate = reader
        return parser.parse() && !reader.bad ? reader.out : nil
    }

    /// One .ab block under the same id .abt uses. Nil when the codes are not hex.
    fileprivate static func abBlock(_ label: String, _ codes: String) -> (String, String)? {
        let hex = codes.filter { !$0.isWhitespace }.uppercased()
        guard hex.allSatisfy(isHex) else { return nil }
        let data = hex.count >= 2 && hex.count % 2 == 0 ? String(hex.dropLast(2)) : hex
        let parts = label.split(separator: "-", omittingEmptySubsequences: false)
        if parts.count == 3, parts[0].count == 3, parts[0].allSatisfy(isHex),
           parts[1...].allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }), let block = Int(parts[1]), let row = Int(parts[2]) {
            return (id(String(parts[0]), block, row), data)
        }
        return (Engine.redact(label, secrets: [], user: ""), data)   // a label in another shape: compare it under its own name
    }

    /// "AAAA01" -> ["AA", "AA", "01"], to mark the bytes that changed.
    static func bytes(_ hex: String) -> [String] {
        stride(from: 0, to: hex.count, by: 2).map { i in
            String(hex.dropFirst(i).prefix(2))
        }
    }

    static func selfTest() -> [String] {
        let a = ";Block 1\r\n726G1G1AAAA00000083\r\n726G1G2112263\r\n;Block 28\r\n726HCG101024D\r\n"
        let old = ";Block 1\n7260101AAAA00000083\n7260102112263\n;Block 28\n726280101024D\n"
        let oneByte = a.replacingOccurrences(of: "726G1G1AAAA00000083", with: "726G1G1AAAA01000084")
        let added = a + ";Block 3\r\n726G3G1FFFF2F\r\n"
        let other = ";Block 1\n720G1G1AAAA0000007D\n"
        let ab = #"<?xml version="1.0"?><AS_BUILT_DATA><VEHICLE><VIN>FAKE</VIN><VEHICLE_DATA><DATA LABEL=""><CODE>00</CODE></DATA></VEHICLE_DATA><BCE_MODULE>"#
            + #"<DATA LABEL="726-01-01"><CODE>AAAA</CODE><CODE>0000</CODE><CODE>0083</CODE></DATA>"#
            + #"<DATA LABEL="726-01-02"><CODE>1122</CODE><CODE>63</CODE></DATA>"#
            + #"<DATA LABEL="726-28-01"><CODE>0102</CODE><CODE>4D</CODE></DATA></BCE_MODULE></VEHICLE></AS_BUILT_DATA>"#
        var fails: [String] = []
        func check(_ name: String, _ got: Result, _ want: Result) { if got != want { fails.append("AsBuilt \(name): \(got)") } }
        func flat(_ b: [(String, String)]?) -> [String]? { b?.map { $0.0 + "=" + $0.1 } }
        check("identical", compare(a, a), .identical)
        check("one byte", compare(a, oneByte), .blocks([Change(id: "726-01-01", old: "AAAA000000", new: "AAAA010000")], sameModules: true))
        check("added block", compare(a, added), .blocks([Change(id: "726-03-01", old: nil, new: "FFFF")], sameModules: true))
        check("removed block", compare(added, a), .blocks([Change(id: "726-03-01", old: "FFFF", new: nil)], sameModules: true))
        check("old format", compare(old, a), .identical)
        check("ab and abt", compare(ab, a), .identical)
        if case .blocks(_, let same) = compare(a, other), !same {} else { fails.append("AsBuilt other modules") }
        check("junk falls back", compare(a, a + "this is not As-Built\n"), .lines(["+ this is not As-Built"], more: 0))
        if case .lines = compare("", "\u{0}\u{1}\u{FFFD}binary") {} else { fails.append("AsBuilt binary") }
        if blocks("") != nil || blocks("<not xml") != nil || blocks(";only a comment\n") != nil { fails.append("AsBuilt empty") }
        if bytes("AAAA01") != ["AA", "AA", "01"] { fails.append("AsBuilt bytes") }
        // A block id twice: the changed first copy must not hide behind the second.
        let dup = ";Block 1\n726G1G1AAAA00000083\n726G1G1AAAA00000083\n"
        check("duplicate ids", compare(dup, dup.replacingOccurrences(of: "726G1G1AAAA00000083\n726", with: "726G1G1AAAA01000084\n726")),
              .lines(["- 726G1G1AAAA00000083", "+ 726G1G1AAAA01000084"], more: 0))
        // Entities and deep nesting fall back at once, with no hang or crash.
        let start = Date()
        let laughs = #"<?xml version="1.0"?><!DOCTYPE R [<!ENTITY a "AAAAAAAAAA"><!ENTITY b "&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;"><!ENTITY c "&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;">]><R><DATA LABEL="726-01-01"><CODE>&c;</CODE></DATA></R>"#
        if blocks(laughs) != nil || blocks(laughs.replacingOccurrences(of: "<!DOCTYPE", with: "<!doctype")) != nil { fails.append("AsBuilt DOCTYPE") }
        if blocks(String(repeating: "<A>", count: 50_000) + String(repeating: "</A>", count: 50_000)) != nil { fails.append("AsBuilt deep nesting") }
        if Date().timeIntervalSince(start) > 1 { fails.append("AsBuilt entities or nesting took over 1 s") }
        // Line diffs: capped per side with a count, too long refused, VINs never shown.
        if case .lines(let l, let more) = compare((0..<300).map { "old \($0)" }.joined(separator: "\n"), (0..<300).map { "new \($0)" }.joined(separator: "\n")),
           l.count == 500, more == 100, l.filter({ $0.hasPrefix("+") }).count == 250 {} else { fails.append("AsBuilt line cap") }
        check("too long", compare(String(repeating: "x\n", count: 2001), String(repeating: "y\n", count: 2001)), .tooLong)
        check("VIN hidden", compare("<R/>", "<R><VIN>1FAHP2E89DG123456</VIN></R>"), .lines(["- <R/>", "+ <R><VIN>[VIN]</VIN></R>"], more: 0))
        // .ab edge cases: odd count kept as is, encoding line ignored, only ASCII hex.
        if flat(blocks(#"<R><DATA LABEL="726-01-01"><CODE>AAA</CODE></DATA></R>"#)) != ["726-01-01=AAA"] { fails.append("AsBuilt ab odd") }
        if flat(blocks(#"<?xml version="1.0" encoding="UTF-16"?><R><DATA LABEL="726-01-01"><CODE>AAAA00</CODE></DATA></R>"#)) != ["726-01-01=AAAA"] { fails.append("AsBuilt ab UTF-16 line") }
        if blocks("726G1G1\u{FF21}\u{FF21}00") != nil { fails.append("AsBuilt full-width hex") }
        if text(";x\n".data(using: .utf16LittleEndian)!) != ";x\n" || text(Data(";x".utf8)) != ";x" { fails.append("AsBuilt UTF-16 without mark") }
        return fails
    }
}

/// Collects DATA blocks with a LABEL from an .ab file, one tag at a time.
private final class ABReader: NSObject, XMLParserDelegate {
    var out: [(String, String)] = []
    var bad = false
    private var label: String?
    private var codes = ""
    private var inCode = false

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        if name == "DATA" {
            // Real files have one LABEL="" block under VEHICLE_DATA; .abt has no such block, so skip it like a missing label.
            label = attributes["LABEL"].flatMap { $0.isEmpty ? nil : $0.uppercased() }
            codes = ""
        } else if name == "CODE" {
            inCode = label != nil
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inCode { codes += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "CODE" { inCode = false }
        guard name == "DATA", let l = label else { return }
        label = nil
        if let block = AsBuilt.abBlock(l, codes) { out.append(block) } else { bad = true; parser.abortParsing() }
    }
}

/// Two pickers and what differs between the chosen backups. Reads the files only.
struct CompareSheet: View {
    @EnvironmentObject var engine: Engine
    let backups: [URL]
    let cars: [String: String]
    @State var before: URL?
    @State var after: URL?
    @State private var outcome = Outcome.working
    @State private var name = ""
    @State private var tall: CGFloat = 0
    @Environment(\.dismiss) private var dismiss

    private enum Outcome: Equatable { case working, unreadable, done(AsBuilt.Result) }

    init(backups: [URL], cars: [String: String], first: URL?) {
        self.backups = backups
        self.cars = cars
        let pair = Self.pair(backups, first: first)
        _before = State(initialValue: pair.before)
        _after = State(initialValue: pair.after)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Compare Backups").headline()
            HStack(spacing: 12) { side("Before", $before); side("After", $after) }.padding(.bottom, 8)
            result
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                if case .done(.blocks(let changes, _)) = outcome, before != after {
                    TextField("What did you change?", text: $name).field().frame(maxWidth: 260).accessibilityLabel("What did you change?")
                    Button("Add to My Changes") { add(changes) }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Spacer(minLength: 0)
                Button("Done") { dismiss() }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 580).frame(minHeight: 300)   // room for the lists of backups to open in
        .fixedSize(horizontal: false, vertical: true)
        // Once per pick, off the main thread: a big line diff can take a while.
        .task(id: [before, after]) {
            outcome = .working
            guard let a = before, let b = after, a != b else { return }
            let r = await Task.detached { () -> Outcome in
                guard let x = AsBuilt.read(a), let y = AsBuilt.read(b) else { return .unreadable }
                return .done(AsBuilt.compare(x, y))
            }.value
            if !Task.isCancelled { outcome = r }
        }
    }

    /// `first`, or the newest backup, and the newest other one. The older of the two is "Before": My changes saves its values as the old ones.
    static func pair<T: Equatable>(_ newestFirst: [T], first: T?) -> (before: T?, after: T?) {
        let a = first ?? newestFirst.first, two = newestFirst.filter { $0 == a } + newestFirst.filter { $0 != a }.prefix(1)
        let inOrder = newestFirst.filter(two.contains)
        return (inOrder.last, inOrder.count > 1 ? inOrder.first : nil)
    }

    private func add(_ changes: [AsBuilt.Change]) {
        let date = after.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate } ?? Date()
        engine.save(Mod(car: after.flatMap { engine.backupCars[$0.lastPathComponent] } ?? engine.car.id, name: name, done: date, lines: Mod.lines(changes)))
        engine.tell(L("Added to My changes"))
        dismiss()
    }

    /// As tall as what is in it, up to a point, and then it scrolls.
    private func scroll<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            content().background(GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { tall = $0 } })
        }
        .frame(height: min(tall, 300))
    }

    private func side(_ title: LocalizedStringKey, _ choice: Binding<URL?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.ui(12)).foregroundStyle(Theme.soft).accessibilityHidden(true)
            Dropdown(title: title, choice: choice, wide: true, options: backups.map { url in
                .init(id: url, text: [url.lastPathComponent, cars[url.lastPathComponent]].compactMap { $0 }.joined(separator: " · "))
            })
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var result: some View {
        if before != nil, after != nil {
            if before == after {
                Text("Pick two different backups").foregroundStyle(Theme.soft)
            } else {
                switch outcome {
                case .working: ProgressView().controlSize(.small)
                case .unreadable: Label("Plugd could not open one of these files", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warn)
                case .done(let r): changes(r)
                }
            }
        }
    }

    @ViewBuilder private func changes(_ r: AsBuilt.Result) -> some View {
        switch r {
        case .identical:
            Label("These backups are the same", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.good)
        case .blocks(let changes, let sameModules):
            if !sameModules {
                Label("These backups hold different modules. They may be from different cars", systemImage: "exclamationmark.triangle.fill")
                    .font(.ui(12)).foregroundStyle(Theme.warn)
            }
            Text(String(format: L("Blocks that differ: %lld"), changes.count)).font(.ui(12)).foregroundStyle(Theme.soft)
            scroll {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(changes.reduce(into: [String]()) { if !$0.contains($1.module) { $0.append($1.module) } }, id: \.self) { module in
                        Text(verbatim: Mod.modules[module].map(Mod.title) ?? module).font(.ui(13, .medium)).padding(.top, 6)
                        ForEach(changes.filter { $0.module == module }, id: \.self) { c in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(verbatim: c.id).frame(width: 100, alignment: .leading)
                                hex(c.old, other: c.new)
                                Image(systemName: "arrow.right").foregroundStyle(Theme.soft)
                                hex(c.new, other: c.old)
                            }
                            .environment(\.layoutDirection, .leftToRight)   // hex and ids read left to right, also in Arabic
                        }
                    }
                }
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .lines(let lines, let more):
            Text("Plugd could not read these as As-Built data, so it shows the lines that differ").font(.ui(12)).foregroundStyle(Theme.soft)
            scroll {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line).foregroundStyle(line.hasPrefix("-") ? Theme.bad : Theme.good)
                    }
                    if more > 0 { Text(String(format: L("%lld more lines not shown"), more)).foregroundStyle(Theme.soft) }
                }
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .leftToRight)
            }
        case .tooLong:
            Label("Plugd could not read these as As-Built data, and they are too long to compare line by line", systemImage: "exclamationmark.triangle.fill")
                .font(.ui(12)).foregroundStyle(Theme.warn)
        }
    }

    /// The bytes as FORScan shows them ("AAAA 0100 00"), the ones that differ from `other` in orange.
    private func hex(_ value: String?, other: String?) -> Text {
        guard let value else { return Text("not in this backup").italic().foregroundColor(Theme.soft) }
        let mine = AsBuilt.bytes(value), theirs = AsBuilt.bytes(other ?? "")
        return mine.enumerated().reduce(Text(verbatim: "")) { text, e in
            let byte = Text(verbatim: (e.offset > 0 && e.offset % 2 == 0 ? " " : "") + e.element)
            let changed = other != nil && (e.offset >= theirs.count || theirs[e.offset] != e.element)
            return text + (changed ? byte.bold().foregroundColor(Theme.warn) : byte)
        }
    }
}
