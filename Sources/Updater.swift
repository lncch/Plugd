import Sparkle
import SwiftUI

/// Plugd's own updates, through Sparkle. The feed is appcast.xml on plugd.almoayyad.dev (SUFeedURL in Info.plist).
/// Sparkle checks once a day while "Check for updates" is on and shows its own Install window;
/// the probe at launch also feeds the banner on Home and the menu bar line.
@MainActor
final class Updater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = Updater()
    /// A newer version from the last check, or nil.
    @Published var latest: String?
    private var controller: SPUStandardUpdaterController!

    static var current: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    /// What's new in this version, from CHANGELOG.md in the app. The same file feeds Sparkle's update window (tools/appcast.sh).
    /// Read once: the sidebar asks on every redraw.
    static let currentNotes: [String] = {
        let file = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md")
        return notes(for: current, in: file.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
    }()

    /// The "- " lines under "## <version>".
    nonisolated static func notes(for version: String, in text: String) -> [String] {
        var inside = false
        var out: [String] = []
        for line in text.split(separator: "\n") {
            if line.hasPrefix("## ") {
                if inside { break }
                inside = line.dropFirst(3).trimmingCharacters(in: .whitespaces) == version
            } else if inside, line.hasPrefix("- ") {
                out.append(String(line.dropFirst(2)))
            }
        }
        return out
    }

    nonisolated static func notesSelfTest() -> [String] {
        let text = "# What's new\n- not a note\n## 0.3.10\n- ten\n## 0.3.1\n- one a\n- one b\n\n## 0.3.0\n- zero\n"
        var fails: [String] = []
        if notes(for: "0.3.1", in: text) != ["one a", "one b"] { fails.append("notes 0.3.1: \(notes(for: "0.3.1", in: text))") }
        if notes(for: "0.3.10", in: text) != ["ten"] { fails.append("notes 0.3.10") }
        if !notes(for: "9.9", in: text).isEmpty { fails.append("notes for a missing version") }
        return fails
    }

    private override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        controller.updater.automaticallyChecksForUpdates = Settings.checkUpdates
        if Settings.checkUpdates { controller.updater.checkForUpdateInformation() }
    }

    /// Shows Sparkle's window: Install and Relaunch when there's an update, "up to date" when not.
    func checkNow() { controller.checkForUpdates(nil) }

    func setAutomatic(_ on: Bool) { controller.updater.automaticallyChecksForUpdates = on }

    // PLUGD_FEED points a test copy at a local feed.
    func feedURLString(for updater: SPUUpdater) -> String? { ProcessInfo.processInfo.environment["PLUGD_FEED"] }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) { latest = item.displayVersionString }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) { latest = nil }
}

/// Shown once after an update, and from the version under the sidebar.
struct WhatsNewSheet: View {
    let notes: [String]
    /// The version whose pages were shown last.
    let seen: String
    let done: () -> Void
    // PLUGD_WHATSNEW=2 opens on the third page, for screenshots.
    @State private var step = Int(ProcessInfo.processInfo.environment["PLUGD_WHATSNEW"] ?? "") ?? 0
    @State private var forward = true
    /// Pages exist for one version; any other version shows the plain list from CHANGELOG.md.
    private var pages: [WhatsNew.Page] { Updater.current == WhatsNew.version ? WhatsNew.pages(seen: seen) : [] }

    var body: some View {
        if pages.isEmpty { list } else { paged }
    }

    /// A wide picture, a title and one line per page, with Back and Next.
    private var paged: some View {
        let last = pages.count - 1
        let page = pages[min(max(step, 0), last)]
        return VStack(spacing: 0) {
            WhatsNewPage(page: page).id(page).transition(.page(forward: forward)).frame(height: 412, alignment: .top).clipped()
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(pages.count > 1 ? pages : [], id: \.self) { p in
                        Capsule().fill(p == page ? Theme.accent : Theme.edgeOver).frame(width: p == page ? 20 : 7, height: 7)
                    }
                }
                .accessibilityHidden(true)
                Spacer()
                if step < last { Button("Skip", action: done).buttonStyle(TextButtonStyle()).keyboardShortcut(.cancelAction).padding(.trailing, 6) }
                if step > 0 { Button("Back") { go(-1) } }
                Button(LocalizedStringKey(step < last ? "Next" : "Done")) { if step < last { go(1) } else { done() } }
                    .buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 28).padding(.bottom, 24)
        }
        // The sheet keeps a strip free at its top, as for a title bar: the picture's color fills it.
        .background { VStack(spacing: 0) { Theme.canvas.frame(height: 200); Spacer(minLength: 0) }.ignoresSafeArea(edges: .top) }
        .frame(width: 580)
    }

    private func go(_ by: Int) {
        forward = by > 0
        withAnimation(.plugd) { step += by }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What's New in Plugd \(Updater.current)").headline()
            ForEach(notes, id: \.self) { note in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(Theme.ink)
                    Text(L(note)).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                Button("Continue", action: done).buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .padding(24)
        .frame(width: 460)
    }
}

/// The What's New pages. Change `version` and the pages together with each update that has something to show.
enum WhatsNew {
    static let version = "0.5.1"
    enum Page: CaseIterable { case look, live, history, changes, languages, rosetta }

    /// 0.5.1 came right after 0.5.0: someone who saw those pages gets only the new one, and none on a Mac that can't use it.
    static func pages(seen: String, canSkipRosetta: Bool = Engine.canSkipRosetta) -> [Page] {
        Page.allCases.filter { $0 == .rosetta ? canSkipRosetta : seen != "0.5.0" }
    }

    static func selfTest() -> [String] {
        pages(seen: "0.5.0", canSkipRosetta: true) == [.rosetta] && pages(seen: "0.5.0", canSkipRosetta: false).isEmpty
            && pages(seen: "0.4.4", canSkipRosetta: true) == Page.allCases && pages(seen: "0.5.1", canSkipRosetta: false).count == 5 ? [] : ["WhatsNew pages"]
    }
}

/// One page: a picture drawn by Plugd's own views, a title and one line.
private struct WhatsNewPage: View {
    let page: WhatsNew.Page
    /// Each picture moves once when its page opens, then rests.
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picture
                .frame(maxWidth: .infinity).frame(height: 272).background(Theme.canvas).clipped()
                .accessibilityHidden(true)   // the words below say the same
            VStack(alignment: .leading, spacing: 6) {
                Text("What's New in Plugd \(Updater.current)").font(.ui(12)).foregroundStyle(Theme.dim)
                Text(LocalizedStringKey(title)).headline()
                Text(LocalizedStringKey(detail)).font(.ui(14)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28).padding(.top, 22)
        }
        .onAppear { withAnimation(Animation.still ? nil : .timingCurve(0.65, 0, 0.35, 1, duration: 0.9).delay(0.25)) { shown = true } }
    }

    private var title: String {
        switch page {
        case .look: "A whole new Plugd"
        case .live: "Pick your live readings"
        case .history: "Your car's history"
        case .changes: "Remember what you changed"
        case .languages: "Plugd speaks 13 languages"
        case .rosetta: "Try FORScan without Rosetta"
        }
    }

    private var detail: String {
        switch page {
        case .look: "See at a glance if your Mac, adapter and car are connected"
        case .live: "Drag in the readings you want, and see each one as a line"
        case .history: "Codes, backups and recorded drives, by date"
        case .changes: "Your own list of FORScan settings, with the old and new values"
        case .languages: "Pick yours in Settings. Miles and Fahrenheit work too"
        case .rosetta: "Apple is ending Rosetta after macOS 27. You can already try the new way in Settings"
        }
    }

    @ViewBuilder private var picture: some View {
        switch page {
        case .look: look
        case .live: live
        case .history: history
        case .changes: changes
        case .languages: languages
        case .rosetta: rosetta
        }
    }

    /// The window's corner: the sidebar with the connection, running off the picture.
    private var look: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                Ladder(stops: [("Your Mac", "FORScan"), ("Adapter", L("Connected")), ("Car", L("Connected"))].map { .init(title: $0.0, detail: $0.1, state: shown ? .on : .off) })
                    .padding(12).background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(["My car", "Engine codes", "Live readings"], id: \.self) { Text(LocalizedStringKey($0)).font(.ui(13)).foregroundStyle($0 == "My car" ? Theme.ink : Theme.soft).lineLimit(1) }
                }
                .padding(.leading, 14)
            }
            .padding(14).frame(width: 190)
            Rectangle().fill(Theme.line).frame(width: 1)
            VStack(alignment: .leading, spacing: 4) {
                Text("Your car is connected").font(.ui(20, .semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Port(lit: shown ? Port.talking : []).scaleEffect(0.5, anchor: .topLeading).frame(width: 220, height: 101, alignment: .topLeading).padding(.top, 22)
            }
            .padding(.horizontal, 24).padding(.top, 26).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 480, height: 330, alignment: .top)
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.edge, lineWidth: 1))
        .padding(.top, 30).frame(height: 272, alignment: .top)
    }

    private var live: some View {
        VStack(spacing: 14) {
            trace("Engine speed", "1850", L("rpm"), [0.3, 0.32, 0.3, 0.55, 0.85, 0.6, 0.4, 0.42, 0.7, 0.62, 0.66])
            trace("Engine load", "34", "%", [0.2, 0.22, 0.2, 0.6, 0.75, 0.4, 0.3, 0.35, 0.5, 0.42, 0.45])
            trace("Battery", OS.volts("14.2"), "V", [0.5, 0.52, 0.5, 0.46, 0.5, 0.53, 0.5, 0.5, 0.48, 0.5, 0.5])
                .background(Theme.marked, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.edgeOver))
                .rotationEffect(.degrees(shown ? 0 : 3)).offset(x: shown ? 0 : 120, y: shown ? 0 : 26)
        }
        .frame(width: 440)
    }

    private func trace(_ name: String, _ value: String, _ unit: String, _ y: [CGFloat]) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(LocalizedStringKey(name)).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.7)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(verbatim: value).font(.system(size: 23, weight: .semibold).monospacedDigit())
                    Text(verbatim: unit).foregroundStyle(Theme.dim)
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .frame(width: 140, alignment: .leading)
            Curve(y: y).trim(from: 0, to: shown ? 1 : 0).stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)).frame(height: 40)
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }

    private struct Curve: Shape {
        let y: [CGFloat]
        func path(in r: CGRect) -> Path {
            let at = y.enumerated().map { CGPoint(x: r.width * CGFloat($0.offset) / CGFloat(y.count - 1), y: r.height * (1 - $0.element)) }
            return Path { p in
                p.move(to: at[0])
                for (a, b) in zip(at, at.dropFirst()) {
                    let mid = (a.x + b.x) / 2
                    p.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
                }
            }
        }
    }

    private var history: some View {
        let now = Date(), day = 86_400.0
        return VStack(alignment: .leading, spacing: 22) {
            moment("No codes", now, Theme.good)
            moment("Codes cleared", now - day, Theme.good)
            moment("Engine codes", now - 4 * day, Theme.warn, "P0171, P0420")
            moment("Backup saved", now - 30 * day, Theme.good)
        }
        .background(alignment: .topLeading) {
            Rectangle().fill(Theme.edgeOver).frame(width: 1.5).padding(.vertical, 12).offset(x: 3.75).scaleEffect(y: shown ? 1 : 0, anchor: .top)
        }
        .frame(width: 460, alignment: .leading)
    }

    private func moment(_ what: String, _ day: Date, _ color: Color, _ more: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(LocalizedStringKey(what)).font(.ui(16, .semibold)).lineLimit(1)
            if let more { Text(verbatim: "\u{2066}\(more)\u{2069}").font(.ui(13)).foregroundStyle(Theme.dim).lineLimit(1) }
            Spacer(minLength: 8)
            Text(verbatim: day.shownDay).font(.ui(13)).foregroundStyle(Theme.dim).lineLimit(1)
        }
    }

    private var changes: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 9) {
                change("No honk when locking", done: shown)
                HStack(spacing: 8) {
                    Text(verbatim: "BdyCM").padding(.trailing, 6)
                    Text("Enabled").foregroundStyle(Theme.soft)
                    Image(systemName: "arrow.forward").font(.system(size: 10)).foregroundStyle(Theme.dim)
                    Text("Disabled")
                }
                .font(.ui(14)).padding(.leading, 33)
            }
            change("Speed in numbers", done: true)
            change("Fog lights with high beams", done: false)
        }
        .frame(width: 460, alignment: .leading)
    }

    private func change(_ name: String, done: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 18)).foregroundStyle(done ? Theme.good : Theme.dim).frame(width: 19)
            Text(LocalizedStringKey(name)).font(.ui(16, .semibold)).lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: done ? Date().shownDay : L("Not yet")).font(.ui(13)).foregroundStyle(Theme.dim).lineLimit(1)
        }
    }

    private var languages: some View {
        let names = Settings.languages.map(\.1), rows = [names.prefix(4), names.dropFirst(4).prefix(3), names.dropFirst(7).prefix(3), names.dropFirst(10)]
        return VStack(spacing: 18) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                HStack(spacing: 28) {
                    ForEach(Array(row), id: \.self) { n in
                        Text(verbatim: n).font(.system(size: 20, weight: .semibold)).foregroundStyle(n == Self.own ? Theme.accent : Theme.dim).lineLimit(1).fixedSize()
                    }
                }
                .offset(x: shown ? 0 : (i % 2 == 0 ? -24 : 24)).opacity(shown ? 1 : 0)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Rosetta lifts out from between the Mac and FORScan, and the two connect directly.
    private var rosetta: some View {
        ZStack {
            Rectangle().fill(shown ? Theme.good : Theme.edgeOver).frame(width: 208, height: 2)
            HStack(spacing: 72) {
                part("laptopcomputer", "Your Mac")
                part("arrow.left.arrow.right", "Rosetta").opacity(shown ? 0.4 : 1).offset(y: shown ? -84 : 0)
                part("car", "FORScan")
            }
        }
        .offset(y: 32)
    }

    private func part(_ icon: String, _ name: String) -> some View {
        Image(systemName: icon).font(.system(size: 24)).foregroundStyle(Theme.ink).frame(width: 68, height: 68)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.edgeOver))
            .overlay(alignment: .bottom) { Text(LocalizedStringKey(name)).font(.ui(13, .medium)).foregroundStyle(Theme.soft).fixedSize().offset(y: 26) }
    }

    /// The language Plugd shows now, by its own name.
    private static var own: String? {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Settings.languages.first { $0.0 == code }?.1
    }
}
