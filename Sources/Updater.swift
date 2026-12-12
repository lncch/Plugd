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
    static var currentNotes: [String] {
        let file = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md")
        return notes(for: current, in: file.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
    }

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
    let done: () -> Void
    // PLUGD_WHATSNEW=2 opens on the third page, for screenshots.
    @State private var step = Int(ProcessInfo.processInfo.environment["PLUGD_WHATSNEW"] ?? "") ?? 0
    @State private var forward = true
    /// Pages exist for one version; any other version shows the plain list from CHANGELOG.md.
    private var pages: [WhatsNew.Page] { Updater.current == WhatsNew.version ? WhatsNew.Page.allCases : [] }

    var body: some View {
        if pages.isEmpty { list } else { paged }
    }

    /// One picture, a title and a line per page, with Back and Next.
    private var paged: some View {
        let last = pages.count - 1
        let page = pages[min(max(step, 0), last)]
        return VStack(spacing: 0) {
            Text("What's New in Plugd \(Updater.current)").font(.title2.weight(.bold)).padding(.top, 26)
            WhatsNewPage(page: page)
                .id(page)
                .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                .frame(height: 340)
                .clipped()
            HStack(spacing: 6) {
                ForEach(pages, id: \.self) { p in
                    Capsule().fill(p == page ? Color.accentColor : Color.secondary.opacity(0.35))
                        .frame(width: p == page ? 20 : 7, height: 7)
                }
            }
            .padding(.bottom, 18)
            .accessibilityHidden(true)
            HStack {
                if step > 0 { Button("Back") { go(-1) } }
                Spacer()
                Button(LocalizedStringKey(step < last ? "Next" : "Done")) { if step < last { go(1) } else { done() } }
                    .keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 480)
    }

    private func go(_ by: Int) {
        forward = by > 0
        withAnimation(.easeInOut(duration: 0.25)) { step += by }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What's New in Plugd \(Updater.current)").font(.title2.weight(.bold))
            ForEach(notes, id: \.self) { note in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(Color.accentColor)
                    Text(L(note)).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                Button("Continue", action: done).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .padding(24)
        .frame(width: 460)
    }
}

/// The What's New pages. Change `version` and the pages together with each update that has something to show.
enum WhatsNew {
    static let version = "0.4.0"
    enum Page: CaseIterable { case compare, codes, safety }
}

/// One page: a picture drawn by Plugd's own views, a title and one line.
private struct WhatsNewPage: View {
    let page: WhatsNew.Page

    var body: some View {
        VStack(spacing: 18) {
            picture
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: 170)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            VStack(spacing: 8) {
                Text(LocalizedStringKey(title)).font(.title3.weight(.semibold))
                Text(LocalizedStringKey(detail)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 28)
        .frame(maxHeight: .infinity)
    }

    private var title: String {
        switch page {
        case .compare: "Compare two backups"
        case .codes: "Ford code meanings"
        case .safety: "Safer changes"
        }
    }

    private var detail: String {
        switch page {
        case .compare: "See which settings changed between two As-Built backups. Open Files & backups and click Compare Backups."
        case .codes: "Plugd now explains 98 Ford-only codes, and shows when it first saw each code on your car."
        case .safety: "Plugd warns you when the car battery is low, and reminds you to save a backup before FORScan opens."
        }
    }

    private func chip(_ text: String) -> some View {
        Text(LocalizedStringKey(text)).font(.caption).padding(.horizontal, 10).padding(.vertical, 4)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder private var picture: some View {
        switch page {
        case .compare:
            VStack(alignment: .leading, spacing: 8) {
                Text(String(format: L("Module %@"), "726")).font(.callout.weight(.medium))
                HStack(spacing: 10) {
                    Text(verbatim: "726-01-01").font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    Text("Before").font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: "2A04 0D40").font(.system(.callout, design: .monospaced))
                }
                HStack(spacing: 10) {
                    Text(verbatim: "726-01-01").font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    Text("After").font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: "2A04 4D40").font(.system(.callout, design: .monospaced)).foregroundStyle(Color.accentColor)
                }
            }
            .frame(maxWidth: 300, alignment: .leading)
        case .codes:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(verbatim: "P1131").font(.system(.body, design: .monospaced).weight(.semibold))
                    chip("New")
                }
                Text(String(format: L("Ford: %@"), L(DTC.fordMeanings["P1131"] ?? ""))).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 300, alignment: .leading)
        case .safety:
            VStack(alignment: .leading, spacing: 12) {
                Label("Car battery is low. Put a charger on before you change any settings.", systemImage: "bolt.fill")
                Label("No As-Built backup yet. Save one before you change any setting.", systemImage: "exclamationmark.triangle.fill")
            }
            .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 300, alignment: .leading)
        }
    }
}
