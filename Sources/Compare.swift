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
        /// Lines only in the first file ("- …"), then lines only in the second ("+ …").
        case lines([String])
    }

    /// The file's text, read only. Nil when it cannot be opened.
    static func read(_ url: URL) -> String? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        if d.starts(with: [0xFF, 0xFE]) || d.starts(with: [0xFE, 0xFF]) { return String(data: d, encoding: .utf16) }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1)
    }

    static func compare(_ a: String, _ b: String) -> Result {
        if a == b { return .identical }
        if let x = blocks(a), let y = blocks(b) {
            let dx = Dictionary(x, uniquingKeysWith: { $1 }), dy = Dictionary(y, uniquingKeysWith: { $1 })
            var seen = Set<String>()
            let changes = (x + y).map(\.0).filter { seen.insert($0).inserted && dx[$0] != dy[$0] }
                .map { Change(id: $0, old: dx[$0], new: dy[$0]) }
            if changes.isEmpty { return .identical }
            let modules = { (list: [(String, String)]) in Set(list.map { $0.0.prefix { $0 != "-" } }) }
            return .blocks(changes, sameModules: modules(x) == modules(y))
        }
        let lines = { (s: String) in s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        let diff = lines(b).difference(from: lines(a))
        let out = (diff.removals + diff.insertions).map { change -> String in
            switch change { case .remove(_, let l, _): return "- " + l; case .insert(_, let l, _): return "+ " + l }
        }
        // shortcut: shows the first 500 differing lines only, raise it if people compare huge non-As-Built files.
        return out.isEmpty ? .identical : .lines(Array(out.prefix(500)))
    }

    /// Block id ("726-01-01") and data bytes as hex without the checksum, in file order.
    /// Nil when the text is not As-Built data Plugd can read (then `compare` falls back to lines).
    static func blocks(_ text: String) -> [(String, String)]? {
        let text = text.replacingOccurrences(of: "\u{FEFF}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let list = text.hasPrefix("<") ? xmlBlocks(text) : abtBlocks(text)
        return list?.isEmpty == false ? list : nil
    }

    /// FORScan .abt: ";" comments, then lines like 726G1G1AAAA00000083 (new) or 7260101AAAA00000083 (before 2.3.23).
    private static func abtBlocks(_ text: String) -> [(String, String)]? {
        var out: [(String, String)] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = Array(raw.trimmingCharacters(in: .whitespaces).uppercased())
            if line.isEmpty || line[0] == ";" { continue }
            guard line.count >= 11, line.count % 2 == 1, line[0..<3].allSatisfy(\.isHexDigit),
                  let block = number(line[3], line[4]), let row = number(line[5], line[6]),
                  line[7...].allSatisfy(\.isHexDigit) else { return nil }
            out.append((id(String(line[0..<3]), block, row), String(line[7..<(line.count - 2)])))
        }
        return out
    }

    /// Two digits in the old format ("28"), or one byte in the new one: high half as a letter from G, low half hex ("HC").
    private static func number(_ hi: Character, _ lo: Character) -> Int? {
        if hi.isASCII, hi.isNumber { return lo.isASCII && lo.isNumber ? Int(String([hi, lo])) : nil }
        guard let h = hi.asciiValue, h >= 71, h <= 86, let l = lo.hexDigitValue else { return nil }   // G...V
        return Int(h - 71) * 16 + l
    }

    private static func id(_ module: String, _ block: Int, _ row: Int) -> String {
        String(format: "%@-%02d-%02d", module, block, row)
    }

    /// Ford .ab: <DATA LABEL="726-02-01"><CODE>1E1E</CODE><CODE>0000</CODE><CODE>006C</CODE></DATA>, last byte the checksum.
    private static func xmlBlocks(_ text: String) -> [(String, String)]? {
        guard let doc = try? XMLDocument(xmlString: text, options: [.nodeLoadExternalEntitiesNever]),
              let nodes = try? doc.nodes(forXPath: "//DATA[@LABEL]") else { return nil }
        var out: [(String, String)] = []
        for case let e as XMLElement in nodes {
            // Real files have one LABEL="" block under VEHICLE_DATA; .abt has no such block, so skip it like a missing label.
            guard let label = e.attribute(forName: "LABEL")?.stringValue?.uppercased(), !label.isEmpty else { continue }
            let hex = e.elements(forName: "CODE").compactMap(\.stringValue).joined().filter { !$0.isWhitespace }.uppercased()
            guard hex.allSatisfy(\.isHexDigit) else { return nil }
            let parts = label.split(separator: "-")
            if parts.count == 3, parts[0].count == 3, parts[0].allSatisfy(\.isHexDigit),
               let block = Int(parts[1]), let row = Int(parts[2]), hex.count >= 4, hex.count % 2 == 0 {
                out.append((id(String(parts[0]), block, row), String(hex.dropLast(2))))
            } else {
                out.append((label, hex))   // a label in another shape: compare it whole
            }
        }
        return out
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
        check("identical", compare(a, a), .identical)
        check("one byte", compare(a, oneByte), .blocks([Change(id: "726-01-01", old: "AAAA000000", new: "AAAA010000")], sameModules: true))
        check("added block", compare(a, added), .blocks([Change(id: "726-03-01", old: nil, new: "FFFF")], sameModules: true))
        check("removed block", compare(added, a), .blocks([Change(id: "726-03-01", old: "FFFF", new: nil)], sameModules: true))
        check("old format", compare(old, a), .identical)
        check("ab and abt", compare(ab, a), .identical)
        if case .blocks(_, let same) = compare(a, other), !same {} else { fails.append("AsBuilt other modules") }
        check("junk falls back", compare(a, a + "this is not As-Built\n"), .lines(["+ this is not As-Built"]))
        if case .lines = compare("", "\u{0}\u{1}\u{FFFD}binary") {} else { fails.append("AsBuilt binary") }
        if blocks("") != nil || blocks("<not xml") != nil || blocks(";only a comment\n") != nil { fails.append("AsBuilt empty") }
        if bytes("AAAA01") != ["AA", "AA", "01"] { fails.append("AsBuilt bytes") }
        return fails
    }
}

/// Two pickers and what differs between the chosen backups. Reads the files only.
struct CompareSheet: View {
    let backups: [URL]
    let cars: [String: String]
    @State var before: URL?
    @State var after: URL?
    @Environment(\.dismiss) private var dismiss

    init(backups: [URL], cars: [String: String], first: URL?) {
        self.backups = backups
        self.cars = cars
        let a = first ?? backups.first
        _before = State(initialValue: a)
        _after = State(initialValue: backups.first { $0 != a })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Compare Backups").font(.headline)
            Picker("Before", selection: $before) { items }
            Picker("After", selection: $after) { items }
            Divider()
            result
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 580, height: 480)
    }

    private var items: some View {
        ForEach(backups, id: \.self) { url in
            Text(verbatim: [url.lastPathComponent, cars[url.lastPathComponent]].compactMap { $0 }.joined(separator: " · ")).tag(Optional(url))
        }
    }

    @ViewBuilder private var result: some View {
        if let a = before, let b = after {
            if a == b {
                Text("Pick two different backups.").foregroundStyle(.secondary)
            } else if let x = AsBuilt.read(a), let y = AsBuilt.read(b) {
                outcome(AsBuilt.compare(x, y))
            } else {
                Label("Plugd could not open one of these files.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder private func outcome(_ r: AsBuilt.Result) -> some View {
        switch r {
        case .identical:
            Label("These backups are the same.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .blocks(let changes, let sameModules):
            if !sameModules {
                Label("These backups hold different modules. They may be from different modules or different cars.", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange)
            }
            Text(String(format: L("Blocks that differ: %lld"), changes.count)).font(.callout).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(changes.reduce(into: [String]()) { if !$0.contains($1.module) { $0.append($1.module) } }, id: \.self) { module in
                        Text("Module \(module)").font(.callout.weight(.medium)).padding(.top, 6)
                        ForEach(changes.filter { $0.module == module }, id: \.self) { c in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(verbatim: c.id).frame(width: 100, alignment: .leading)
                                hex(c.old, other: c.new)
                                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                                hex(c.new, other: c.old)
                            }
                        }
                    }
                }
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .environment(\.layoutDirection, .leftToRight)   // hex and ids read left to right, also in Arabic
        case .lines(let lines):
            Text("Plugd could not read these as As-Built data, so it shows the lines that differ.").font(.callout).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line).foregroundStyle(line.hasPrefix("-") ? Color.red : Color.green)
                    }
                }
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    /// The bytes as FORScan shows them ("AAAA 0100 00"), the ones that differ from `other` in orange.
    private func hex(_ value: String?, other: String?) -> Text {
        guard let value else { return Text("not in this backup").italic().foregroundColor(.secondary) }
        let mine = AsBuilt.bytes(value), theirs = AsBuilt.bytes(other ?? "")
        return mine.enumerated().reduce(Text(verbatim: "")) { text, e in
            let byte = Text(verbatim: (e.offset > 0 && e.offset % 2 == 0 ? " " : "") + e.element)
            let changed = other != nil && (e.offset >= theirs.count || theirs[e.offset] != e.element)
            return text + (changed ? byte.bold().foregroundColor(.orange) : byte)
        }
    }
}
