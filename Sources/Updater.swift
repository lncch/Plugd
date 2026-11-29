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
                    Text(note).fixedSize(horizontal: false, vertical: true)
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
    static let version = "0.3.8"
    enum Page: CaseIterable { case codes, adapters, arabic, speed }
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
        case .codes: "Engine codes do more"
        case .adapters: "More adapters work"
        case .arabic: "Plugd in Arabic"
        case .speed: "Faster, with history"
        }
    }

    private var detail: String {
        switch page {
        case .codes: "Each code now says what it means. You can clear codes, copy them as text, and see which of the car's self-checks have finished."
        case .adapters: "Wi-Fi adapters connect from Settings. If a USB adapter needs a driver, Plugd says which one and links to it."
        case .arabic: "Pick English or Arabic in Settings, whatever language your Mac uses."
        case .speed: "FORScan opens sooner, and each Dashboard reading draws a small line of its recent values."
        }
    }

    private func chip(_ text: String) -> some View {
        Text(LocalizedStringKey(text)).font(.caption).padding(.horizontal, 10).padding(.vertical, 4)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder private var picture: some View {
        switch page {
        case .codes:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(verbatim: "P0133").font(.system(.body, design: .monospaced).weight(.semibold))
                    Text("Stored").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.orange.opacity(0.18), in: Capsule())
                    Spacer()
                    chip("Copy")
                    chip("Clear…")
                }
                Text(LocalizedStringKey(DTC.meaning("P0133") ?? "")).font(.callout).foregroundStyle(.secondary)
                Divider()
                Label(String(format: L("Self-checks: %lld of %lld finished"), 6, 7), systemImage: "clock").font(.callout)
            }
        case .adapters:
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "laptopcomputer")
                    Image(systemName: "wifi").foregroundStyle(Color.accentColor)
                    Image(systemName: "car")
                }
                .font(.system(size: 34))
                Text(verbatim: Settings.wifiDefault).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                Label(String(format: L("Get the %@ driver"), "CH340"), systemImage: "arrow.down.circle")
                    .font(.callout).foregroundStyle(Color.accentColor)
            }
        case .arabic:
            HStack(spacing: 12) {
                ForEach(["Engine codes", "أعطال المحرك"], id: \.self) { name in
                    Label { Text(verbatim: name) } icon: { Image(systemName: "engine.combustion") }
                        .font(.body.weight(.medium))
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        case .speed:
            VStack(alignment: .leading, spacing: 8) {
                Text("Engine speed").font(.caption).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: "1726").font(.system(size: 30, weight: .semibold)).monospacedDigit()
                    Text(verbatim: "rpm").foregroundStyle(.secondary)
                }
                Sparkline(values: [800, 820, 900, 1400, 1900, 2100, 1750, 1500, 1726, 1800, 1650, 1726]).frame(height: 36)
            }
            .frame(maxWidth: 260, alignment: .leading)
        }
    }
}
