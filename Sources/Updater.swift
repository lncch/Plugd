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
                .transition(.page(forward: forward))
                .frame(height: 340)
                .clipped()
            HStack(spacing: 6) {
                ForEach(pages, id: \.self) { p in
                    Capsule().fill(p == page ? Theme.link : Theme.soft.opacity(0.35))
                        .frame(width: p == page ? 20 : 7, height: 7)
                }
            }
            .padding(.bottom, 18)
            .accessibilityHidden(true)
            HStack {
                if step < last { Button("Skip", action: done).buttonStyle(TextButtonStyle()).keyboardShortcut(.cancelAction) }
                if step > 0 { Button("Back") { go(-1) } }
                Spacer()
                Button(LocalizedStringKey(step < last ? "Next" : "Done")) { if step < last { go(1) } else { done() } }
                    .buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 480)
    }

    private func go(_ by: Int) {
        forward = by > 0
        withAnimation(.plugd) { step += by }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What's New in Plugd \(Updater.current)").font(.title2.weight(.bold))
            ForEach(notes, id: \.self) { note in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(Theme.link)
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
    static let version = "0.4.4"
    enum Page: CaseIterable { case fast, awake, antivirus, retry }
}

/// One page: a picture drawn by Plugd's own views, a title and one line.
private struct WhatsNewPage: View {
    let page: WhatsNew.Page

    var body: some View {
        VStack(spacing: 18) {
            picture
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: 170)
                .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 12))
            VStack(spacing: 8) {
                Text(LocalizedStringKey(title)).font(.title3.weight(.semibold))
                Text(LocalizedStringKey(detail)).foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 28)
        .frame(maxHeight: .infinity)
    }

    private var title: String {
        switch page {
        case .fast: "Fast adapters work now"
        case .awake: "Bluetooth, ready before FORScan"
        case .antivirus: "Antivirus help, step by step"
        case .retry: "Set Up doesn't give up so soon"
        }
    }

    private var detail: String {
        switch page {
        case .fast: "Some adapters talk faster than FORScan could use on a Mac. Plugd now finds them and passes everything on to FORScan."
        case .awake: "Plugd wakes your Bluetooth adapter first. FORScan opens when the adapter is ready to answer."
        case .antivirus: "If an antivirus app blocks the download, Set Up now shows how to allow it, with a button that copies the folder for you."
        case .retry: "When forscan.org doesn't answer, Plugd tries again by itself. If your network blocks it, Plugd says what to do."
        }
    }

    private func iconRow(_ text: String, _ icon: String, mark: String, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).frame(width: 22)
            Text(LocalizedStringKey(text))
            Spacer()
            Image(systemName: mark).foregroundStyle(color)
        }
    }

    private func stop(_ name: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: OS.symbol(icon, or: "bolt.horizontal")).font(.title2).frame(height: 28)
            Text(LocalizedStringKey(name)).font(.callout)
        }
        .frame(width: 70)
    }

    @ViewBuilder private var picture: some View {
        switch page {
        case .fast:
            VStack(alignment: .leading, spacing: 12) {
                ForEach(["38400", "115200", "500000", "2000000"], id: \.self) { speed in
                    iconRow(speed, "speedometer", mark: "checkmark.circle.fill", Theme.good)
                }
            }
            .font(.callout.monospacedDigit()).frame(maxWidth: 300, alignment: .leading)
        case .awake:
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    stop("Adapter", "antenna.radiowaves.left.and.right")
                    Image(systemName: "arrow.left.and.right").foregroundStyle(Theme.soft)
                    stop("Plugd", "cable.connector")
                    Image(systemName: "arrow.left.and.right").foregroundStyle(Theme.soft)
                    stop("FORScan", "macwindow")
                }
                Label(LocalizedStringKey("Adapter is awake"), systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(Theme.good)
            }
        case .antivirus:
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(["Click Copy Folder Path", "Add it to your antivirus app's Exceptions", "Click Set Up again"].enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)").font(.callout.monospacedDigit().weight(.semibold)).frame(width: 14)
                        Text(LocalizedStringKey(step)).font(.callout)
                    }
                }
            }
            .frame(maxWidth: 320, alignment: .leading)
        case .retry:
            VStack(alignment: .leading, spacing: 12) {
                iconRow("First try", "arrow.down.circle", mark: "xmark.circle.fill", Theme.soft)
                iconRow("Second try", "arrow.down.circle", mark: "xmark.circle.fill", Theme.soft)
                iconRow("Third try", "arrow.down.circle", mark: "checkmark.circle.fill", Theme.good)
            }
            .font(.callout).frame(maxWidth: 300, alignment: .leading)
        }
    }
}
