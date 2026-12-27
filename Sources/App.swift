import SwiftUI

/// What this Mac's macOS can do.
/// The text in the app's language. English has no table: the English text is the key.
func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

enum OS {
    /// False on macOS 12, which has no single-window scene, no menu bar item (MenuBarExtra)
    /// and no Open at login (SMAppService). PLUGD_LEGACY=1 takes the macOS 12 path on a newer Mac, for testing.
    static let modern: Bool = {
        guard #available(macOS 13, *) else { return false }
        return ProcessInfo.processInfo.environment["PLUGD_LEGACY"] == nil
    }()

    /// `name` when this macOS has that symbol, else `old`: a newer symbol draws as a blank on macOS 12.
    static func symbol(_ name: String, or old: String) -> String {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil ? name : old
    }
    /// The Mac's own language and region with 0-9 digits, like every other number in Plugd.
    static let westernDigits: Locale = {
        var parts = Locale.components(fromIdentifier: Locale.current.identifier)
        parts["numbers"] = "latn"
        return Locale(identifier: Locale.identifier(fromComponents: parts))
    }()
    static let engineSymbol = symbol("engine.combustion", or: "wrench.and.screwdriver")
}

/// Runs the test hooks, then starts PlugdApp, or PlugdLegacyApp on macOS 12.
@main
enum Launcher {
    @MainActor static func main() {
        // Not the app: the helper process between an adapter and FORScan. Before anything that touches AppKit.
        if let i = CommandLine.arguments.firstIndex(of: "--relay") { Relay.main(Array(CommandLine.arguments[(i + 1)...])) }
        // Arabic texts alone leave the window left to right (sidebar on the left). These two macOS switches
        // turn the whole app around: window, menus, alerts and every page.
        // They only count as launch arguments, so they are added to that list here; nothing is saved.
        // With a language picked in Settings they are set both ways, so English on an Arabic Mac reads left to right.
        _ = Settings.languageAtStart
        if Settings.rightToLeft || !Settings.language.isEmpty {
            var args = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            args["AppleTextDirection"] = Settings.rightToLeft
            args["NSForceRightToLeftWritingDirection"] = Settings.rightToLeft
            UserDefaults.standard.setVolatileDomain(args, forName: UserDefaults.argumentDomain)
        }
        // Test hook: run the whole setup with no window, print the log, exit.
        if CommandLine.arguments.contains("--headless-setup") {
            let e = Engine()
            e.autoAcceptEula = true
            // Progress every 10 s on stderr, so a hang shows which step it is stuck in.
            Task { @MainActor in
                while true {
                    FileHandle.standardError.write("rosetta=\(e.rosetta) wine=\(e.wine) forscan=\(e.forscan) log=\(e.log.last ?? "")\n".data(using: .utf8)!)
                    try? await Task.sleep(nanoseconds: 10_000_000_000)
                }
            }
            Task { @MainActor in
                await e.setUp()
                print(e.log.joined(separator: "\n"))
                print("READY=\(e.ready) rosetta=\(e.rosetta) wine=\(e.wine) forscan=\(e.forscan)")
                exit(e.ready ? 0 : 1)
            }
            RunLoop.main.run()
        }
        // Test hook: run the parser and redaction checks, exit 1 on any failure.
        if CommandLine.arguments.contains("--self-test") {
            var fails = DTC.selfTest() + Engine.redactSelfTest() + ELM.liveSelfTest() + Engine.portSelfTest() + Engine.driverSelfTest() + DTC.meaningSelfTest() + Engine.reportSelfTest() + ELM.wifiSelfTest() + ELM.wakeSelfTest() + Relay.selfTest() + Engine.relaySelfTest() + Engine.fetchPageSelfTest() + Blocked.selfTest() + DashboardTests.selfTest() + Updater.notesSelfTest() + Engine.wineAssetSelfTest() + Engine.carInfoSelfTest() + Engine.payloadSelfTest() + Engine.sessionCarSelfTest() + Engine.setupFailureSelfTest() + Engine.shownSelfTest() + Engine.removeSelfTest() + Engine.historySelfTest() + Engine.downloadSelfTest() + Engine.portHeldSelfTest() + AsBuilt.selfTest() + Engine.carsSelfTest()
            if !Engine.remindBackup(backups: 0, on: true, reminded: false) || Engine.remindBackup(backups: 1, on: true, reminded: false)
                || Engine.remindBackup(backups: 0, on: false, reminded: false) || Engine.remindBackup(backups: 0, on: true, reminded: true) { fails.append("remindBackup") }
            if ELM.baudOrder(remembered: nil) != [38400, 115200, 9600, 230400, 2_000_000, 500_000] { fails.append("baudOrder default") }
            if ELM.baudOrder(remembered: 9600) != [9600, 38400, 115200, 230400, 2_000_000, 500_000] { fails.append("baudOrder remembered") }
            if ELM.baudOrder(remembered: 1234) != ELM.bauds { fails.append("baudOrder unknown speed") }
            if Engine.setupVersion("FORScanSetup2.3.71.release.exe") != "2.3.71" { fails.append("setupVersion") }
            if !Engine.older("2.3.9", "2.3.71") || Engine.older("2.3.71", "2.3.71") { fails.append("older") }
            let log = "2026-10-22 12:40:00.000 [Ford Vehicle] Ford Focus 1.0L 2018 ( 2018 MY ), VIN: 1FA*********11111\r\n"
                + "2026-10-22 12:42:20.677 [Ford Vehicle] Ford Mondeo EVOS EcoBoost 2.0L 2023 ( 2021 MY ), VIN: 1FA*********23456\r\n"
                + "2026-10-22 12:42:21.000 [GUI Main Window] Connected\r\n"
            if Engine.carLabel(log: log) != "Ford Mondeo · VIN …23456" { fails.append("carLabel \(Engine.carLabel(log: log) ?? "nil")") }
            if Engine.carLabel(log: "no car here\n") != nil { fails.append("carLabel without a car") }
            if Engine.csv([0x0C, 0x05], [Engine.csvRow(1.5, [1726, nil])]) != "\u{FEFF}Seconds,Engine speed (rpm),Coolant (°C)\n1.5,1726.0,\n" { fails.append("csv") }
            let low = { (v: String?) in ELM.Info(version: "", volts: v).lowBattery }
            if !low("12.1 V") || !low("11.9 V") || low("12.4 V") || low("14.2 V") || low(nil) || low("? V") { fails.append("lowBattery") }            // A child that leaves a background process holding the pipe must not hang shell() (Wine installer on Intel).
            let start = Date()
            _ = Engine.shell("/bin/sh", ["-c", "sleep 30 & exit 0"], timeout: 1)
            if Date().timeIntervalSince(start) > 10 { fails.append("shell waited on a leftover process") }
            // A child that ignores SIGTERM must still be killed via SIGKILL rather than hanging shell().
            let killStart = Date()
            _ = Engine.shell("/bin/sh", ["-c", "trap '' TERM; exec /bin/sleep 30"], timeout: 0.3)
            if Date().timeIntervalSince(killStart) > 5 { fails.append("shell hung on SIGTERM-ignoring child") }
            print(fails.isEmpty ? "SELF-TEST OK" : fails.joined(separator: "\n"))
            exit(fails.isEmpty ? 0 : 1)
        }
        // Test hook: how long the main thread is blocked by one poll, in ms (median of 5). PLUGD_TIME_PORT is a port to check.
        if CommandLine.arguments.contains("--time-poll") {
            let e = Engine()
            let port = ProcessInfo.processInfo.environment["PLUGD_TIME_PORT"]
            func ms(_ f: () -> Void) -> Int {
                let t = (0..<5).map { _ -> Double in let s = Date(); f(); return Date().timeIntervalSince(s) * 1000 }.sorted()
                return Int(t[2].rounded())
            }
            print("forscanRunning \(ms { _ = Engine.forscanRunning(in: e.forscanDir) }) ms")
            print("portHeld \(ms { _ = Engine.portHeld(port) }) ms")
            print("poll on main \(ms { e.poll() }) ms")
            if let w = ProcessInfo.processInfo.environment["PLUGD_TIME_WIFI"] {
                print("wifi snapshot \(Engine.snapshot(chosen: Settings.wifiChoice, wifi: w, keep: nil, forscanDir: e.forscanDir).port ?? "none")")
            }
            exit(0)
        }
        // Test hook: the same path as the window: auto-read the adapter at PLUGD_PORT, then press Check.
        if CommandLine.arguments.contains("--headless-adapter") {
            let e = Engine()
            Task { @MainActor in
                for _ in 0..<120 where e.adapter == nil || e.serialBusy { try? await Task.sleep(nanoseconds: 200_000_000) }
                await e.checkCodes()
                print(e.log.joined(separator: "\n"))
                print("INFO=\(String(describing: e.adapter)) CODES=\(String(describing: e.codes)) READY=\(String(describing: e.readiness))")
                if let text = e.codesText { print(text) }
                exit(e.adapter != nil && e.codes != nil ? 0 : 1)
            }
            RunLoop.main.run()
        }
        // Test hook: clear the codes at PLUGD_PORT, print what the car reports afterwards.
        if CommandLine.arguments.contains("--headless-clear") {
            let e = Engine()
            Task { @MainActor in
                for _ in 0..<50 where e.adapter == nil || e.serialBusy { try? await Task.sleep(nanoseconds: 200_000_000) }
                await e.checkCodes()
                let before = e.codes
                await e.clearCodes()
                print("BEFORE=\(String(describing: before)) AFTER=\(String(describing: e.codes))")
                exit(e.codes == .ok(stored: [], pending: []) ? 0 : 1)
            }
            RunLoop.main.run()
        }
        // Test hook: draw the main cards to a PNG without a screen (works on a locked Mac). Uses the app's language.
        if let i = CommandLine.arguments.firstIndex(of: "--render"), CommandLine.arguments.count > i + 1, #available(macOS 13, *) {
            let out = URL(fileURLWithPath: CommandLine.arguments[i + 1])
            let e = Engine()
            Task { @MainActor in
                for _ in 0..<50 where e.adapter == nil || e.serialBusy { try? await Task.sleep(nanoseconds: 200_000_000) }
                await e.checkCodes()
                let rtl = Locale.characterDirection(forLanguage: Bundle.main.preferredLocalizations.first ?? "en") == .rightToLeft
                let view = VStack(alignment: .leading, spacing: 14) {
                    ForEach(Page.allCases) { p in Label(LocalizedStringKey(p.title), systemImage: p.icon) }
                    ForscanCard()
                    CodesCard()
                    FilesCard()
                    SettingsPage()
                }
                .padding(24).frame(width: 760).background(Color(nsColor: .windowBackgroundColor))
                .environmentObject(e).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight).environment(\.colorScheme, .dark)
                let r = ImageRenderer(content: view)
                r.scale = 2
                guard let img = r.nsImage, let tiff = img.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { exit(1) }
                try? png.write(to: out)
                print("LANG=\(Bundle.main.preferredLocalizations.first ?? "?") HOME=\(L("My car")) rendered \(out.path)")
                exit(0)
            }
            RunLoop.main.run()
        }
        // Test hook: run the Dashboard for 10 s against PLUGD_PORT, print what it read.
        if CommandLine.arguments.contains("--headless-live") {
            let e = Engine()
            Task { @MainActor in
                for _ in 0..<50 where e.adapter == nil || e.serialBusy { try? await Task.sleep(nanoseconds: 200_000_000) }
                e.startLive()
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                await e.stopLive()
                print(e.log.joined(separator: "\n"))
                print("SUPPORTED=\(e.liveSupported?.map { String(format: "%02X", $0) } ?? [])")
                for p in ELM.pids where e.readings.live[p.id] != nil { print("\(p.name)=\(e.readings.live[p.id]!) \(p.unit)") }
                print("ERROR=\(e.liveError ?? "none") BUSY=\(e.serialBusy)")
                exit(e.readings.live.isEmpty ? 1 : 0)
            }
            RunLoop.main.run()
        }
        // Test hook: run the FORScan update (license auto-accepted), exit 0 if FORScan is still there.
        if CommandLine.arguments.contains("--headless-update") {
            let e = Engine()
            e.autoAcceptEula = true
            Task { @MainActor in
                await e.updateForscan()
                print(e.log.joined(separator: "\n"))
                print("FORSCAN=\(e.forscan) VERSION=\(e.installedVersion ?? "none")")
                exit(e.forscan == .done ? 0 : 1)
            }
            RunLoop.main.run()
        }
        // Test hook: write a problem report into PLUGD_HOME, print its path.
        if CommandLine.arguments.contains("--headless-report") {
            let e = Engine()
            Task { @MainActor in
                print("REPORT=" + (e.saveReport(open: false, log: await e.reportText())?.path ?? "none"))
                exit(0)
            }
            RunLoop.main.run()
        }
        // Test hook: send one test problem report and one test "worked" answer to Links.reports.
        if CommandLine.arguments.contains("--headless-send-test") {
            let e = Engine()
            Task { @MainActor in
                let problem = await e.send(e.payload(kind: "problem", text: "Test report from --headless-send-test", log: await e.reportText()))
                let worked = await e.send(e.payload(kind: "worked", car: CarInfo(model: "Ford Focus", year: "2018")))
                print(e.log.suffix(2).joined(separator: "\n"))
                print("SENT problem=\(problem ? "ok" : "failed") worked=\(worked ? "ok" : "failed")")
                exit(problem && worked ? 0 : 1)
            }
            RunLoop.main.run()
        }
        // Test hook: link drive O:, add the given files, list the folder, exit.
        if let i = CommandLine.arguments.firstIndex(of: "--headless-files") {
            let e = Engine()
            e.linkFilesDrive()
            e.addFiles(CommandLine.arguments[(i + 1)...].map { URL(fileURLWithPath: $0) })
            print(e.log.joined(separator: "\n"))
            print("FILES=" + e.files.map(\.lastPathComponent).joined(separator: ","))
            if let n = e.notice { print("NOTICE=" + n.prefix(40)) }
            exit(0)
        }
        // Test hook: press "Open FORScan" with no window, report what happened, leave FORScan open.
        if CommandLine.arguments.contains("--headless-open") {
            let e = Engine()
            Task { @MainActor in
                // As in the window: Open waits for the adapter check, which finds the adapter's speed.
                for _ in 0..<100 where e.port != nil && (e.adapter == nil || e.serialBusy) && !e.noAnswer { try? await Task.sleep(nanoseconds: 200_000_000) }
                await e.openForscan()
                print(e.log.joined(separator: "\n"))
                print("RUNNING=\(e.running) COM1=\(e.mappedPort ?? "none")")
                exit(e.running ? 0 : 1)
            }
            RunLoop.main.run()
        }
        if #available(macOS 13, *), OS.modern { PlugdApp.main() } else { PlugdLegacyApp.main() }
    }
}

@available(macOS 13, *)
struct PlugdApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @StateObject private var engine = Engine(window: true)
    @AppStorage("showMenuBar") private var showMenuBar = true

    var body: some Scene {
        Window("Plugd", id: "main") {
            ContentView()
                .environmentObject(engine)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 980, height: 700)
        .windowResizability(.contentMinSize)
        .commands { PlugdCommands(engine: engine) }
        MenuBarExtra(isInserted: $showMenuBar) {
            MenuBarMenu().environmentObject(engine)
        } label: {
            Image(nsImage: MenuBarMenu.icon)
        }
    }
}

/// macOS 12: one window and no menu bar item, so closing the window quits (Settings.showMenuBar is off).
struct PlugdLegacyApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @StateObject private var engine = Engine(window: true)

    var body: some Scene {
        WindowGroup("Plugd") {
            ContentView()
                .environmentObject(engine)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}   // no File > New Window, one window only
            PlugdCommands(engine: engine)
        }
    }
}

/// The menus both versions share.
struct PlugdCommands: Commands {
    let engine: Engine

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Plugd") { Self.showAbout() }
            Button("Check for Updates…") { Updater.shared.checkNow() }
        }
        CommandGroup(replacing: .appSettings) {
            SettingsButton()
        }
        CommandGroup(replacing: .help) {
            Link("Which adapter do I need?", destination: Links.adapters)
            ReportButton(engine: engine)
            Divider()
            Link("FORScan Website", destination: URL(string: "https://forscan.org")!)
        }
    }

    static func showAbout() {
        let text = """
        Runs FORScan on Macs with Wine.
        Open source under the GPL-3.0 license.
        github.com/lncch/Plugd

        FORScan is made by Alexey Savin (forscan.org).
        Plugd is not affiliated with FORScan, Ford or Mazda.
        Uses Wine (LGPL) and innoextract (zlib).
        Cars from "Generic passenger car pack" by Comrade1280 (CC BY 4.0).
        """
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let credits = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: para,
        ])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }
}

extension Notification.Name {
    static let showSettings = Notification.Name("showSettings")
}

/// Plugd → Settings… (⌘,) opens the window on the Settings page.
struct SettingsButton: View {
    var body: some View {
        if #available(macOS 13, *), OS.modern {
            Reopening()
        } else {
            // macOS 12: the window is always there, since closing it quits Plugd.
            Self.button { NSApp.windows.first { $0.frame.width > 300 }?.makeKeyAndOrderFront(nil) }
        }
    }

    @available(macOS 13, *)
    private struct Reopening: View {
        @Environment(\.openWindow) private var openWindow
        var body: some View { SettingsButton.button { openWindow(id: "main") } }
    }

    static func button(showWindow: @escaping () -> Void) -> some View {
        Button("Settings…") {
            showWindow()
            NSApp.activate(ignoringOtherApps: true)
            NotificationCenter.default.post(name: .showSettings, object: nil)
        }
        .keyboardShortcut(",")
    }
}

/// The app menu's "Report a Problem…": opens the window first, since only the window shows the form (menu-bar mode).
struct ReportButton: View {
    let engine: Engine

    var body: some View {
        if #available(macOS 13, *), OS.modern {
            Reopening(engine: engine)
        } else {
            Self.button(engine) { NSApp.windows.first { $0.frame.width > 300 }?.makeKeyAndOrderFront(nil) }
        }
    }

    @available(macOS 13, *)
    private struct Reopening: View {
        let engine: Engine
        @Environment(\.openWindow) private var openWindow
        var body: some View { ReportButton.button(engine) { openWindow(id: "main") } }
    }

    static func button(_ engine: Engine, showWindow: @escaping () -> Void) -> some View {
        Button("Report a Problem…") {
            showWindow()
            NSApp.activate(ignoringOtherApps: true)
            engine.prompt = .report("")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// With the menu bar item on, closing the window leaves Plugd running there.
    func applicationWillTerminate(_ notification: Notification) {
        Engine.active?.stopRecording(reveal: false)   // a recording lives in memory until it is saved
        NSApp.windows.forEach { $0.orderOut(nil) }   // stopping Wine can take seconds: don't leave a frozen window up
        CATransaction.flush()
        Engine.active?.coolWine()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool {
        !Settings.showMenuBar
    }

    func applicationWillFinishLaunching(_ note: Notification) {
        Settings.applyDock()
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        _ = Updater.shared   // starts Sparkle
        Task { await Settings.checkOpenAtLogin() }
        // Started by "Open at login": stay in the menu bar, don't pop the window up.
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem, Settings.showMenuBar {
            DispatchQueue.main.async { NSApp.windows.filter { $0.frame.width > 300 }.forEach { $0.close() } }
        }
        // Test hook: PLUGD_CLOSE_WINDOW closes the window after 3 s.
        if ProcessInfo.processInfo.environment["PLUGD_CLOSE_WINDOW"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                NSApp.windows.first { $0.styleMask.contains(.closable) && $0.frame.width > 300 }?.close()
            }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var engine: Engine
    @AppStorage("seenWelcome") private var seenWelcome = false
    /// The version whose What's New was last shown; a new version shows it once.
    @AppStorage("whatsNewSeen") private var whatsNewSeen = ""
    @State private var showWhatsNew = ProcessInfo.processInfo.environment["PLUGD_WHATSNEW"] != nil
    // PLUGD_PAGE opens a page directly, for screenshots.
    @State private var page: Page? = Page(rawValue: ProcessInfo.processInfo.environment["PLUGD_PAGE"] ?? "") ?? .home
    @State private var dropTargeted = false
    @Namespace private var marked

    var body: some View {
        Group {
            if page == .settings && !engine.ready {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        SettingsPage()
                        Button("Done") { page = .home }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
                    }
                    .frame(maxWidth: 600).padding(48)
                }
                .frame(maxWidth: .infinity)
            } else if !seenWelcome {
                // Someone who just installed doesn't need What's New on top of the welcome.
                WelcomeView { seenWelcome = true; whatsNewSeen = Updater.current }
            } else if !engine.ready {
                SetupPanel()
            } else {
                main
            }
        }
        .animation(.plugd, value: engine.look)
        .animation(.plugd, value: seenWelcome)
        .frame(minWidth: 820, minHeight: 580)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { if !engine.ready || !seenWelcome { helpMenu().fixedSize().padding(14) } }
        .ignoresSafeArea(.container, edges: .top)   // no title bar: the page starts at the top
        .themed()
        .onReceive(NotificationCenter.default.publisher(for: .showSettings)) { _ in page = .settings }
        // Wine warms up once the window is showing a set-up Plugd, and stops with Plugd.
        .task(id: engine.ready) { engine.warmWine() }
        .onChange(of: page) { new in if new != .dashboard { Task { await engine.stopLive() } } }
        // Files can be dropped anywhere on the window once FORScan is set up.
        .onDrop(of: [.fileURL], isTargeted: Binding(get: { dropTargeted }, set: { dropTargeted = $0 && engine.ready })) { providers in
            guard engine.ready else { return false }
            Self.fileURLs(providers) { engine.addFiles($0) }
            return true
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Theme.link, style: StrokeStyle(lineWidth: 3, dash: [8, 5]))
                    .overlay(Text("Drop to give FORScan these files (drive O:)").font(.headline)
                        .padding(10).background(.regularMaterial, in: Capsule()))
                    .padding(6)
                    .transition(.opacity)
            }
        }
        .animation(.plugd, value: dropTargeted)
        .sheet(isPresented: Binding(get: { engine.eulaText != nil }, set: { _ in })) {
            EulaSheet(text: engine.eulaText ?? "").themed(sheet: true)
        }
        .alert(Text(engine.notice ?? ""), isPresented: Binding(get: { engine.notice != nil }, set: { if !$0 { engine.notice = nil; engine.noticeReportable = false } })) {
            Button("OK") { engine.notice = nil; engine.noticeReportable = false }
            if engine.noticeReportable {
                Button("Report This Problem") {
                    let text = engine.notice ?? ""
                    engine.notice = nil
                    engine.noticeReportable = false
                    // The form is a sheet: wait for the alert to finish closing first.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { engine.prompt = .report(text) }
                }
            }
        }
        .modifier(PromptHost(engine: engine))
    }

    /// The dropped files, all at once, on the main thread.
    static func fileURLs(_ providers: [NSItemProvider], then done: @escaping ([URL]) -> Void) {
        var urls: [URL] = []
        let group = DispatchGroup()
        for p in providers {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                DispatchQueue.main.async {
                    if let url { urls.append(url) }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { if !urls.isEmpty { done(urls) } }
    }

    private var main: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 226)
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            if whatsNewSeen != Updater.current { showWhatsNew = !Updater.currentNotes.isEmpty }
        }
        .sheet(isPresented: $showWhatsNew, onDismiss: { whatsNewSeen = Updater.current }) {
            WhatsNewSheet(notes: Updater.currentNotes) { showWhatsNew = false }.themed(sheet: true)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            CarRow(car: engine.car, scene: engine.scene, selected: (page ?? .home) == .home, glide: marked) { page = .home }
                .padding(.bottom, 14)
            ForEach([Page.dashboard, .codes, .files]) { item($0) }
            Spacer()
            ForEach([Page.guide, .settings]) { item($0) }
            Line().padding(.vertical, 8).padding(.horizontal, 10)
            HStack(spacing: 2) {
                Button("Plugd \(Updater.current)") { showWhatsNew = true }
                    .buttonStyle(.plain).font(.callout).foregroundStyle(Theme.soft)
                    .disabled(Updater.currentNotes.isEmpty).help("What's New")
                Spacer(minLength: 0)
                if let donate = Links.donate {
                    Button { NSWorkspace.shared.open(donate) } label: { small("heart") }
                        .buttonStyle(RowButtonStyle()).help("Support Plugd").accessibilityLabel("Support Plugd")
                }
                helpMenu(small: true).fixedSize()
            }
            .padding(.leading, 10)
        }
        .padding(.horizontal, 12).padding(.top, 50).padding(.bottom, 12)
        .frame(maxHeight: .infinity)
        .animation(.plugd, value: page)
        .background(Theme.side)
    }

    private func item(_ p: Page) -> some View {
        let selected = p == page
        return Button { page = p } label: {
            HStack(spacing: 10) {
                Image(systemName: p.icon).font(.system(size: 15)).frame(width: 22)
                Text(LocalizedStringKey(p.title)).font(.system(size: 14, weight: selected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Theme.ink : Theme.soft)
            .padding(.horizontal, 10).padding(.vertical, 8)
        }
        .buttonStyle(RowButtonStyle(selected: selected, glide: marked))
        .keyboardShortcut(KeyEquivalent(Character("\((Page.allCases.firstIndex(of: p) ?? 0) + 1)")))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func small(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 14)).foregroundStyle(Theme.soft).frame(width: 28, height: 26)
    }

    private func footer(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14)).frame(width: 22)
            Text(LocalizedStringKey(title))
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.soft)
        .padding(.horizontal, 10).padding(.vertical, 6)
    }

    private var detail: some View {
        let current = page ?? .home
        // The new page fades in and starts at its top; the old one goes at once, so a click always feels instant.
        return VStack(spacing: 0) {
            ZStack {
                Group {
                    switch current {
                    case .home: HomePage(page: $page)
                    case .dashboard: DashboardPage()
                    case .codes: CodesCard()
                    case .files: FilesCard()
                    case .guide: PageFrame(.guide) { GuidePage() }
                    case .settings: PageFrame(.settings) { SettingsPage() }
                    }
                }
                .id(current)
                .transition(.rise())
            }
            .frame(maxHeight: .infinity)
            if current != .home { ConnectionBar().transition(.move(edge: .bottom)) }   // My car shows the same thing, large
        }
        .animation(.plugd, value: current)
        .clipped()
        .navigationTitle(LocalizedStringKey(current.title))
    }

    @ViewBuilder private func helpMenu(small: Bool = false) -> some View {
        if #available(macOS 13, *) {
            helpItems(small).menuStyle(.button).buttonStyle(RowButtonStyle()).menuIndicator(.hidden)
        } else {
            helpItems(small).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
    }

    private func helpItems(_ isSmall: Bool) -> some View {
        Menu {
            // Before Set Up there is no Guide or Settings page yet, so the welcome is the help.
            if engine.ready { Button("How to Use Plugd") { seenWelcome = true; page = .guide } } else { Button("Show Welcome") { seenWelcome = false } }
            Link("Which adapter do I need?", destination: Links.adapters)
            Divider()
            Button("Report a Problem…") { engine.prompt = .report("") }
        } label: {
            if isSmall { small("questionmark.circle") } else { footer("Help", "questionmark.circle") }
        }
        .help("Help")
    }
}

enum Page: String, CaseIterable, Identifiable {
    case home, dashboard, codes, files, guide, settings
    var id: Self { self }

    var title: String {
        switch self {
        case .home: "My car"
        case .dashboard: "Live readings"
        case .codes: "Engine codes"
        case .files: "Files & backups"
        case .guide: "How to use"
        case .settings: "Settings"
        }
    }

    var subtitle: String {
        switch self {
        case .home: "Plug in your adapter and open FORScan."
        case .dashboard: "Straight from your car, while FORScan is closed."
        case .codes: "A quick look at the engine's trouble codes, without FORScan."
        case .files: "License keys, profiles and As-Built backups. FORScan sees them on the O: drive."
        case .guide: "Short steps for the things people do most."
        case .settings: "How Plugd starts, where it shows up, and which adapter it uses."
        }
    }

    var icon: String {
        switch self {
        case .home: "house"
        case .dashboard: OS.symbol("gauge.with.dots.needle.50percent", or: "speedometer")
        case .codes: OS.engineSymbol
        case .files: "folder"
        case .guide: "book"
        case .settings: "gearshape"
        }
    }
}

/// Every page but My car: its title and main buttons stay at the top while the rest scrolls.
struct PageFrame<Actions: View, Content: View>: View {
    let page: Page
    let actions: Actions
    let content: Content

    init(_ page: Page, @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content) {
        (self.page, self.actions, self.content) = (page, actions(), content())
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(LocalizedStringKey(page.title)).font(.system(size: 28, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75).accessibilityAddTraits(.isHeader)
                    Text(LocalizedStringKey(page.subtitle)).font(.system(size: 13.5)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 16)
                actions
            }
            .frame(minHeight: 54)
            .padding(.horizontal, 40).padding(.top, 34).padding(.bottom, 18).frame(maxWidth: 860).frame(maxWidth: .infinity)
            Line()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) { content }
                    .padding(.horizontal, 40).padding(.top, 24).padding(.bottom, 40)
                    .frame(maxWidth: 860, alignment: .leading).frame(maxWidth: .infinity)
            }
            .fadesAtBottom()
        }
    }
}

extension PageFrame where Actions == EmptyView {
    init(_ page: Page, @ViewBuilder content: () -> Content) { self.init(page, actions: { EmptyView() }, content: content) }
}

/// Car, adapter and Mac as three dots on one line: green where they are joined, amber and broken where they are not.
struct MiniCable: View {
    let scene: ConnectionScene

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "car.fill"); link(scene.car); Image(systemName: OS.symbol("cable.connector", or: "bolt.horizontal")).opacity(scene.adapter ? 1 : 0.45)
            link(scene.mac); Image(systemName: "laptopcomputer")
        }
        .font(.system(size: 13)).foregroundStyle(Theme.soft)
        .accessibilityHidden(true)   // the text beside it says the same
    }

    private func link(_ j: ConnectionScene.Join) -> some View {
        ZStack {
            Capsule().frame(width: 28, height: 3).opacity(j == .on ? 1 : 0)
            HStack(spacing: 4) { ForEach(0..<4, id: \.self) { _ in Circle().frame(width: 4, height: 4) } }.opacity(j == .on ? 0 : 1)
        }
        .frame(width: 28)
        .foregroundStyle(j == .on ? Theme.lamp : j == .off ? Theme.soft.opacity(0.5) : Theme.amber)
        .animation(.plugd, value: j)
    }
}

/// At the bottom of every page but My car: what is joined, and FORScan one click away.
struct ConnectionBar: View {
    @EnvironmentObject var engine: Engine

    var body: some View {
        VStack(spacing: 0) {
            Line()
            HStack(spacing: 14) {
                MiniCable(scene: engine.scene)
                Text(engine.headline).font(.callout.weight(.medium)).lineLimit(1).fadesWhenChanged()
                if let a = engine.adapter, a.inCar, let volts = a.volts, !engine.running {
                    Text(verbatim: "\u{2066}\(volts)\u{2069}").font(.callout.monospacedDigit()).foregroundStyle(a.lowBattery ? Theme.warn : Theme.soft)
                }
                Spacer(minLength: 8)
                if engine.running {
                    Button("Quit FORScan") { Task { await engine.quitForscan() } }.disabled(engine.busy)
                } else {
                    if engine.port != nil, engine.noAnswer, !engine.serialBusy, !engine.busy {
                        Button("Connect") { Task { await engine.probeAdapter() } }.buttonStyle(BrandButtonStyle()).disabled(!engine.canUseAdapter)
                    }
                    Button("Open FORScan") { engine.openForscanOrRemind() }.disabled(engine.busy || engine.serialBusy && engine.liveTask == nil)
                }
            }
            .padding(.horizontal, 20).frame(height: 52)
        }
        .background(Theme.side)
    }
}

/// The car at the top of the sidebar. It is the way to My car.
struct CarRow: View {
    let car: Car
    let scene: ConnectionScene
    let selected: Bool
    let glide: Namespace.ID
    let action: () -> Void
    @EnvironmentObject var engine: Engine
    @State private var removing: Car?

    var body: some View {
        let several = engine.cars.count > 1
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                CarView(shape: car.shape, paint: car.paint, lights: scene.car == .on).equatable().scaleEffect(x: Settings.rightToLeft ? -1 : 1)
                    .frame(width: 158).frame(maxWidth: .infinity)
                Text("My car").font(.callout).foregroundStyle(Theme.soft).padding(.top, 3)
                HStack(spacing: 7) {
                    Circle().fill(scene.car == .on ? Theme.lamp : scene.car == .off ? Theme.soft.opacity(0.5) : Theme.amber).frame(width: 8, height: 8)
                    Text(verbatim: car.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: several ? 24 : 0)
                }
            }
            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 11)
        }
        .buttonStyle(RowButtonStyle(selected: selected, glide: glide))
        .keyboardShortcut("1")
        .accessibilityLabel(Text("My car") + Text(verbatim: ": \(car.title)"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .overlay(alignment: .bottomTrailing) {
            if several {
                Menu {
                    Picker("Your cars", selection: $engine.carID) {
                        ForEach(engine.cars) { c in Text(verbatim: c.line(among: engine.cars)).tag(Optional(c.id)) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                    Divider()
                    if !car.id.isEmpty { Button("Remove This Car…") { removing = car } }
                } label: {
                    Image(systemName: "chevron.up.chevron.down")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .frame(width: 30, height: 30).padding(.trailing, 4).padding(.bottom, 4)
                .help("Switch car").accessibilityLabel("Switch car")
            }
        }
        .removeCar($removing)
    }
}

/// The body shapes and the paint colors to pick from.
struct CarLook: View {
    @EnvironmentObject var engine: Engine
    var columns = 4
    @Namespace private var marked

    var body: some View {
        let car = engine.car
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6) {
                ForEach(CarShape.allCases) { s in
                    Button { engine.edit { $0.picked = s } } label: {
                        VStack(spacing: 5) {
                            CarView(shape: s, paint: car.paint).equatable().scaleEffect(x: Settings.rightToLeft ? -1 : 1).frame(width: 72)
                            Text(LocalizedStringKey(s.title)).font(.caption).foregroundStyle(s == car.shape ? Theme.ink : Theme.soft)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                    }
                    .buttonStyle(RowButtonStyle(selected: s == car.shape, glide: marked))
                    .accessibilityAddTraits(s == car.shape ? .isSelected : [])
                }
            }
            HStack(spacing: 9) {
                ForEach(Paint.allCases) { p in
                    Button { engine.edit { $0.paint = p } } label: {
                        Circle().fill(p.color).overlay(Circle().strokeBorder(Theme.ink.opacity(0.25)))
                            .frame(width: 24, height: 24).padding(4)
                            .overlay { if p == car.paint { Circle().strokeBorder(Theme.ink, lineWidth: 2).matchedGeometryEffect(id: "paint", in: marked) } }
                    }
                    .buttonStyle(.plain).help(LocalizedStringKey(p.title)).accessibilityLabel(LocalizedStringKey(p.title))
                    .accessibilityAddTraits(p == car.paint ? .isSelected : [])
                }
            }
        }
        .animation(.plugd, value: car.shape).animation(.plugd, value: car.paint)
    }
}

/// Asks before a car is removed.
private struct RemoveCar: ViewModifier {
    @EnvironmentObject var engine: Engine
    @Binding var car: Car?

    func body(content: Content) -> some View {
        content.alert("Remove this car?", isPresented: Binding(get: { car != nil }, set: { if !$0 { car = nil } }), presenting: car) { c in
            Button("Remove", role: .destructive) { engine.remove(c) }
            Button("Cancel", role: .cancel) {}
        } message: { c in
            Text(verbatim: c.title + "\n\n" + L("Plugd forgets its name, color and code history. Its backup files stay. If you connect FORScan to this car again, it comes back."))
        }
    }
}

private extension View {
    func removeCar(_ car: Binding<Car?>) -> some View { modifier(RemoveCar(car: car)) }
}

/// Name, shape and color of the car, and the other cars Plugd knows.
struct CarEditor: View {
    @EnvironmentObject var engine: Engine
    @State private var removing: Car?
    @State private var name = ""

    var body: some View {
        let car = engine.car
        VStack(alignment: .leading, spacing: 14) {
            Text(car.shape == nil ? "Which car is it?" : "Your car").font(.headline)
            TextField(car.model.isEmpty ? L("Name, for example Ford Focus") : car.model, text: $name)
                .textFieldStyle(.roundedBorder)
                .onChange(of: name) { new in
                    let n = new.trimmingCharacters(in: .whitespaces)
                    if n != (engine.car.name ?? "") { engine.edit { $0.name = n.isEmpty ? nil : n } }
                }
                .accessibilityLabel("Name")
            CarLook()
            if !car.id.isEmpty { Button("Remove This Car…") { removing = car }.buttonStyle(TextButtonStyle()).font(.callout) }
            if engine.cars.count > 1 {
                Line()
                Text("Your cars").font(.callout).foregroundStyle(Theme.soft)
                ForEach(engine.cars) { c in
                    Button { engine.carID = c.id } label: {
                        HStack(spacing: 10) {
                            CarView(shape: c.shape, paint: c.paint).equatable().scaleEffect(x: Settings.rightToLeft ? -1 : 1).frame(width: 52)
                            Text(verbatim: c.title).fontWeight(c.id == car.id ? .semibold : .regular)
                            if let d = c.detail(among: engine.cars) { Text(verbatim: d).foregroundStyle(Theme.soft).fixedSize() }
                            Spacer(minLength: 0)
                            if c.id == car.id { Image(systemName: "checkmark").foregroundStyle(Theme.good) }
                        }
                        .padding(.horizontal, 8).padding(.vertical, 5)
                    }
                    .buttonStyle(RowButtonStyle())
                }
            }
        }
        .removeCar($removing)
        .padding(18).frame(width: 370)
        .themed(sheet: true)
        .onAppear { name = car.name ?? "" }
        .onChange(of: engine.carID) { _ in name = engine.car.name ?? "" }
    }
}

struct HomePage: View {
    @EnvironmentObject var engine: Engine
    @ObservedObject private var updater = Updater.shared
    @Binding var page: Page?
    @State private var showLog = false
    @AppStorage("hideHowTo") private var hideHowTo = false
    @State private var showAdapterHelp = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CarStage()
                VStack(alignment: .leading, spacing: 22) { content }
                    .padding(.horizontal, 40).padding(.top, 22).padding(.bottom, 28)
                    .frame(maxWidth: 860, alignment: .leading).frame(maxWidth: .infinity)
            }
        }
        .fadesAtBottom()
    }

    @ViewBuilder private var content: some View {
        if let latest = updater.latest {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill").font(.title2).foregroundStyle(Theme.link)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plugd \(latest) is out").fontWeight(.medium)
                    Text("You have \(Updater.current). Plugd updates itself and reopens.")
                        .font(.callout).foregroundStyle(Theme.soft)
                }
                Spacer()
                Button("Update") { updater.checkNow() }
                    .buttonStyle(BrandButtonStyle())
            }
            .panel()
        }
        ForscanCard()
        if !engine.hasConnected && !hideHowTo {
            GuideCard(title: "How to connect", icon: "car.fill", steps: connectFirstSteps + [
                "Click Open FORScan above.",
                "In the FORScan window, click Connect at the bottom.",
                "If FORScan asks about demo mode, click Yes.",
            ], onClose: { withAnimation(.plugd) { hideHowTo = true } })
            HStack(spacing: 16) {
                Button("Adapter not found?") { withAnimation(.plugd) { showAdapterHelp.toggle() } }
                Button("More help") { page = .guide }
            }
            .buttonStyle(TextButtonStyle())
            .font(.callout)
            if showAdapterHelp {
                GuideCard(title: "Adapter not found?", icon: "cable.connector", steps: adapterHelpSteps)
            }
        }
        VStack(spacing: 6) {
            Line()
            HStack(spacing: 4) {
                HomeFact(title: "Engine codes", value: codesValue, icon: OS.engineSymbol, warn: codesWarn) { page = .codes }
                FactDivider()
                HomeFact(title: "Backups", value: backups == 0 ? L("None yet") : String(format: L("%lld saved"), backups),
                         icon: "externaldrive", warn: backups == 0) { page = .files }
                FactDivider()
                HomeFact(title: "License", value: license.text, icon: "key", warn: license.warn) { page = .guide }
            }
            .padding(.horizontal, -12)
        }
        DisclosureGroup("Details", isExpanded: $showLog) {
            ScrollView {
                Text(engine.log.joined(separator: "\n"))
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(height: 120)
        }
        .font(.callout)
        .foregroundStyle(Theme.soft)
        .animation(.plugd, value: showLog)
    }

    private var backups: Int { engine.carBackups }

    private var license: (text: String, warn: Bool) {
        guard let l = engine.license else { return ("–", false) }
        guard let date = l.expires, let days = l.daysLeft else { return (L("Standard"), false) }
        return days < 0 ? (L("Expired"), true) : (String(format: L("Until %@"), date.formatted(.dateTime.day().month())), days <= 14)
    }

    private var codesValue: String {
        switch engine.codes {
        case .ok(let s, let p): s.isEmpty && p.isEmpty ? L("No codes") : String(format: L("%lld found"), s.count + p.filter { !s.contains($0) }.count)
        case .checking: L("Checking…")
        case .failed: L("Check failed")
        case nil: L("Not checked")
        }
    }

    private var codesWarn: Bool {
        if case .ok(let s, let p) = engine.codes { return !(s.isEmpty && p.isEmpty) }
        return false
    }
}

/// The top of My car: its name, and the car standing on the floor with the cable to the Mac.
struct CarStage: View {
    @EnvironmentObject var engine: Engine
    @State private var editing = ProcessInfo.processInfo.environment["PLUGD_EDITCAR"] != nil   // for screenshots

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Text(verbatim: engine.car.title).font(.system(size: 22, weight: .bold)).lineLimit(1).accessibilityAddTraits(.isHeader)
                if let year = engine.car.year { Text(verbatim: year).font(.system(size: 22)).foregroundStyle(Theme.soft) }
                Spacer(minLength: 12)
                Button { editing = true } label: { Label(engine.car.shape == nil ? "Which car is it?" : "Change", systemImage: "paintbrush") }
                    .popover(isPresented: $editing, arrowEdge: .bottom) { CarEditor().environmentObject(engine) }
            }
            .padding(.top, 22)
            engine.scene.equatable().frame(maxWidth: 760).padding(.top, 2)
        }
        .padding(.horizontal, 40).frame(maxWidth: 860).onStage()
    }
}

extension View {
    /// A page that goes on fades out, so it never looks cut off.
    func fadesAtBottom() -> some View {
        overlay(alignment: .bottom) {
            LinearGradient(colors: [Theme.canvas.opacity(0), Theme.canvas], startPoint: .top, endPoint: .bottom).frame(height: 36).allowsHitTesting(false)
        }
    }

    /// The studio behind the car, as wide as the window.
    func onStage() -> some View { frame(maxWidth: .infinity).background(Studio()).clipped() }
}

/// One wall that turns into the floor, without a line between them.
struct Studio: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Theme.stage, location: 0.35), .init(color: Theme.ground, location: 1)], startPoint: .top, endPoint: .bottom)
    }
}

/// One fact at the bottom of Home. Opens its page.
struct HomeFact: View {
    let title: String
    let value: String
    let icon: String
    let warn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon).font(.system(size: 19)).foregroundStyle(Theme.soft).frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LocalizedStringKey(title)).font(.callout).foregroundStyle(Theme.soft)
                    Text(value).font(.system(size: 14, weight: .semibold)).foregroundStyle(warn ? Theme.warn : Theme.ink).fadesWhenChanged()
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.callout.weight(.semibold)).foregroundStyle(Theme.soft.opacity(0.6))
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
        }
        .buttonStyle(RowButtonStyle())
    }
}

/// Between two Home facts, so they read as separate places to go.
struct FactDivider: View {
    var body: some View { Rectangle().fill(Theme.line).frame(width: 1, height: 30).accessibilityHidden(true) }
}

// MARK: - Welcome

/// Shown once before setup. "Show Welcome" in the Help menu brings it back.
struct WelcomeView: View {
    let done: () -> Void
    // PLUGD_WELCOME_STEP opens a page directly, for screenshots.
    @State private var step = Int(ProcessInfo.processInfo.environment["PLUGD_WELCOME_STEP"] ?? "") ?? 0
    @State private var forward = true
    @EnvironmentObject var engine: Engine
    private let last = 3

    private func go(_ by: Int) {
        forward = by > 0
        withAnimation(.plugd) { step += by }
    }

    var body: some View {
        VStack(spacing: 0) {
            // One picture tells the whole story: the cover comes off, the adapter shows up, the cable joins.
            ConnectionScene(car: step == last ? .on : .off, mac: step >= 2 ? .on : .off, adapter: step >= 2, screen: step == last ? .ready : .empty,
                            shape: engine.car.shape, paint: engine.car.paint)
                .equatable().frame(maxWidth: 600).padding(.top, 34).padding(.horizontal, 40).onStage()
            Spacer(minLength: 16)
            Group {
                switch step {
                case 0: intro
                case 1: pick
                case 2: needs
                default: how
                }
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.horizontal, 40)
            .id(step)
            .transition(.page(forward: forward))
            Spacer(minLength: 8)
            HStack {
                Button("Skip", action: done).buttonStyle(TextButtonStyle()).opacity(step < last ? 1 : 0)
                    .frame(width: 220, alignment: .leading)
                Spacer()
                HStack(spacing: 8) {
                    ForEach(0...last, id: \.self) { i in
                        Capsule().fill(i == step ? Theme.ink : Theme.soft.opacity(0.35)).frame(width: i == step ? 20 : 7, height: 7)
                    }
                }
                .accessibilityLabel("Page \(step + 1) of \(last + 1)")
                Spacer()
                HStack(spacing: 10) {
                    if step > 0 { Button("Back") { go(-1) } }
                    Button(L(step < last ? "Continue" : "Get Started")) { step < last ? go(1) : done() }
                        .buttonStyle(BrandButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
                .frame(width: 220, alignment: .trailing)
            }
            .padding(.horizontal, 24).padding(.bottom, 20)
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FORScan on your Mac").font(.system(size: 40, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text("Read codes, change car settings and keep backups, with no Windows laptop.")
                .font(.title3).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pick: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Which car do you drive?").font(.system(size: 28, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text("Pick the closest shape and your color. Plugd fills in the model after FORScan connects.")
                    .font(.system(size: 14)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            CarLook(columns: 7).padding(.horizontal, -6)
        }
    }

    private var needs: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What you need").font(.system(size: 28, weight: .bold)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 13) {
                WelcomeRow(icon: "cable.connector", title: "An OBD adapter",
                           detail: "A small plug that lets your Mac talk to the car. It can use USB, Bluetooth or Wi-Fi. USB is the simplest.")
                WelcomeRow(icon: "car.fill", title: "A Ford, Lincoln or Mazda",
                           detail: "Turn the ignition on when you connect. The engine can stay off.")
                WelcomeRow(icon: "key.fill", title: "A FORScan license",
                           detail: "Reading works without one. To change settings, get a free Extended license at forscan.org.")
            }
            Link("Which adapter do I need?", destination: Links.adapters).buttonStyle(TextButtonStyle())
        }
    }

    private var how: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How it works").font(.system(size: 28, weight: .bold)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 13) {
                WelcomeRow(icon: "1.circle.fill", title: "Set up once", detail: "Plugd downloads FORScan and what it needs. About 2 minutes.")
                WelcomeRow(icon: "2.circle.fill", title: "Plug in and open FORScan", detail: "Plugd finds your adapter and connects FORScan to it.")
                WelcomeRow(icon: "3.circle.fill", title: "Back up before you change anything", detail: "FORScan can save a copy of your car's settings. Plugd keeps it safe, so you can undo a change.")
            }
        }
    }
}

struct WelcomeRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).font(.title).foregroundStyle(Theme.soft).frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(title)).font(.headline)
                Text(LocalizedStringKey(detail)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - How to use

/// Shared by the "Adapter not found?" card on Guide and the one Home shows on request.
let adapterHelpSteps = [
    "Unplug the adapter and plug it in again. Try another USB port or a different USB-C converter.",
    "If Plugd says the adapter needs a driver, click the link on My car to get it.",
    "Bluetooth: pair it in System Settings > Bluetooth first. Wi-Fi: join its network, then pick Wi-Fi adapter under Adapter in Plugd's Settings.",
    "Still not found? Click Help > Report a Problem and write which adapter you have.",
]

/// The first three steps of connecting: Home's "How to connect" and Guide's "Connect to your car" share them.
let connectFirstSteps = [
    "Plug the adapter into the car. The socket is under the dashboard, on the driver's side.",
    "Connect the adapter to your Mac: plug in its USB cable, or pair it in System Settings > Bluetooth.",
    "Turn the ignition on: press the Start button without the brake, or turn the key to ON. If the adapter has an HS/MS switch, set it to HS.",
]

struct GuidePage: View {
    var body: some View { LazyVStack(spacing: 0) { cards } }   // only the topics on screen are drawn, so the page opens fast

    @ViewBuilder private var cards: some View {
        GuideTopic(open: true, title: "Connect to your car", icon: "car.fill", steps: connectFirstSteps + [
            "On My car, click Open FORScan. In FORScan, click Connect at the bottom.",
            "If FORScan asks about demo mode, click Yes.",
            "Only for adapters with an HS/MS switch: when FORScan asks for MS or HS, flip the switch and click OK.",
        ])
        GuideTopic(title: "Adapter not found?", icon: "cable.connector", steps: adapterHelpSteps)
        GuideTopic(title: "Read and clear engine codes", icon: OS.engineSymbol, steps: [
            "Connect the adapter and turn the ignition on. Keep FORScan closed.",
            "Open Engine codes in the sidebar and click Check.",
            "To clear codes, click Clear… on the same page. Fix the cause first, or the codes come back.",
            "For codes from other modules, like the airbag or ABS, open FORScan and connect.",
        ])
        GuideTopic(title: "Load a license key", icon: "key.fill", steps: [
            "Drop the .key file on the Plugd window.",
            "In FORScan, open About (the i button) and click Load key.",
            "Pick the key on drive O:, which is your Plugd folder on the Mac. You do this once; the key stays.",
        ])
        GuideTopic(title: "Back up before a change", icon: "externaldrive", steps: [
            "Connect, then open Configuration and programming.",
            "Pick the module you will change, for example BCM. A module is one of the car's small computers. Open its As-Built format, which is the module's saved settings.",
            "Click Save and choose the O: drive. That is your Plugd folder on the Mac. The backup shows up under Files & backups.",
        ])
        GuideTopic(title: "Change a setting", icon: "slider.horizontal.3", steps: [
            "You need FORScan's Extended license. Back up the module first.",
            "In FORScan, connect, then open Configuration and programming.",
            "Pick the module and change one setting at a time. Don't change values you don't understand.",
            "Click Write and follow FORScan's steps. Then check it in the car.",
        ])
        GuideTopic(title: "Undo a change", icon: "arrow.uturn.backward", steps: [
            "Open the same module's As-Built format.",
            "Click Load, pick your backup on drive O:, then Write.",
        ])
        GuideTopic(title: "Stay safe while writing", icon: "bolt.fill", steps: [
            "Connect a battery charger before you write settings.",
            "Do not turn the car off or unplug the adapter during a write.",
        ])
    }
}

/// One topic on How to use: its title, and its steps once it's clicked.
struct GuideTopic: View {
    @State var open = false
    let title: String
    let icon: String
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.plugd) { open.toggle() } } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon).font(.system(size: 16)).foregroundStyle(Theme.soft).frame(width: 26)
                    Text(LocalizedStringKey(title)).font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.down").font(.callout.weight(.semibold)).foregroundStyle(Theme.soft).rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.vertical, 14).padding(.horizontal, 10)
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityValue(Text(open ? "Open" : "Closed"))
            if open {
                Steps(steps: steps).padding(.leading, 48).padding(.trailing, 10).padding(.top, 4).padding(.bottom, 20)
                    .transition(.opacity)
            }
            Line()
        }
        .clipped()   // the steps are uncovered as the line below moves down, not drawn over it
    }
}

struct Steps: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: "\(i + 1)").font(.system(size: 14, weight: .bold).monospacedDigit()).foregroundStyle(Theme.link).frame(width: 16)
                    Text(LocalizedStringKey(step)).font(.system(size: 14)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct GuideCard: View {
    let title: String
    let icon: String
    let steps: [String]
    /// Shows a close button in the corner when set (Home's "How to connect" card).
    var onClose: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                // A fixed icon width, so the titles line up whatever the symbol's width.
                Image(systemName: icon).frame(width: 22, alignment: .center)
                Text(LocalizedStringKey(title)).font(.headline)
                Spacer()
                if let onClose {
                    Button(action: onClose) { Image(systemName: "xmark").font(.callout.weight(.semibold)) }
                        .buttonStyle(.plain).foregroundStyle(Theme.soft)
                        .accessibilityLabel(L("Hide"))
                }
            }
            Steps(steps: steps)
        }
        .panel(18)
    }
}

enum Links {
    static let github = URL(string: "https://github.com/lncch/Plugd")!
    static let adapters = URL(string: "https://plugd.almoayyad.dev/#adapters")!
    static var bluetoothHelp: URL {
        URL(string: "https://plugd.almoayyad.dev/\(Settings.rightToLeft ? "ar/" : "")guides/forscan-mac-adapter.html#bluetooth-no-answer")!
    }
    static let x = URL(string: "https://x.com/1lnch")!
    /// The Support items hide when this is nil.
    static let donate: URL? = URL(string: "https://github.com/sponsors/lncch")
    // PLUGD_REPORTS_URL points a test at another server.
    static let reports = URL(string: ProcessInfo.processInfo.environment["PLUGD_REPORTS_URL"] ?? "https://reports.almoayyad.dev/report")!
}

// MARK: - Setup

struct SetupPanel: View {
    @EnvironmentObject var engine: Engine

    var body: some View {
        let failure = engine.busy ? nil : Engine.setupFailure(engine.setupSteps)
        return VStack(spacing: 0) {
            if failure == nil {   // the way to fix a failure needs the room
                ConnectionScene(adapter: false, screen: engine.busy ? .working : .download, shape: engine.car.shape, paint: engine.car.paint)
                    .equatable().frame(maxWidth: 520).padding(.top, 34).onStage()
            }
            Spacer(minLength: 16)
            steps(failure).frame(maxWidth: 600, alignment: .leading).padding(.horizontal, 40)
            Spacer(minLength: 16)
        }
    }

    private func steps(_ failure: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Set up FORScan on this Mac").font(.system(size: 28, weight: .bold))
                Text("Plugd does this for you, once. It takes about 2 minutes and downloads 230 MB. You only read and accept FORScan's license. Your Mac may ask for its password; that is normal.")
                    .font(.callout).foregroundStyle(Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 12) {
                #if arch(arm64)  // Intel Macs run Wine directly; Rosetta is only for Apple Silicon.
                StepRow(title: "Rosetta", detail: "A free tool from Apple that FORScan needs on this Mac", state: engine.rosetta)
                #endif
                StepRow(title: "Wine", detail: "Lets your Mac run FORScan (190 MB download)", state: engine.wine)
                StepRow(title: "FORScan", detail: "Downloaded from forscan.org", state: engine.forscan)
            }
            .panel()
            if let failure {
                Text(LocalizedStringKey(failure.hasSuffix(Blocked.label)
                    ? "Your antivirus app needs to ignore Plugd's folder. Click Copy Folder Path. In the antivirus app, find Exceptions and add a folder. When it asks which one, press Cmd+Shift+G, paste and press Return. Then click Set Up again. Plugd only uses the exact Wine file it was tested with."
                    : failure.hasSuffix(Engine.siteLabel)
                    ? "Your network may be blocking forscan.org. Turn off any VPN, or connect to your phone's hotspot. Then click Set Up again."
                    : "Check your internet connection, then click Set Up again. If it still fails, click Report This Problem and I'll look into it."))
                    .font(.callout).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if failure.hasSuffix(Blocked.label) {
                        Button("Copy Folder Path") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(engine.base.path, forType: .string)
                        }
                    }
                    Button("Report This Problem") { engine.prompt = .report(failure) }
                }
            }
            Button {
                Task { await engine.setUp() }
            } label: {
                Text(L(engine.busy ? "Setting up…" : "Set Up"))
            }
            .buttonStyle(BrandButtonStyle(large: true))
            .disabled(engine.busy)
            Text("FORScan is made by Alexey Savin (forscan.org). Plugd is not affiliated with FORScan or Ford.")
                .font(.subheadline).foregroundStyle(Theme.soft)
        }
    }
}

struct StepRow: View {
    let title: String
    let detail: String
    let state: StepState

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            icon.frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title)).fontWeight(.medium)
                Text(LocalizedStringKey(subtitle)).font(.callout).foregroundStyle(isFailed ? Theme.bad : Theme.soft)
            }
            if state == .done {
                Spacer()
                Text("Installed").font(.callout).foregroundStyle(Theme.good)
            }
        }
    }

    private var isFailed: Bool { if case .failed = state { return true } else { return false } }

    private var subtitle: String {
        switch state {
        case .waiting, .done: return detail
        case .running(let s), .failed(let s): return s
        }
    }

    @ViewBuilder private var icon: some View {
        switch state {
        case .waiting: Circle().fill(Theme.soft.opacity(0.6)).frame(width: 7, height: 7).padding(.top, 5)   // a dot: an empty ring looks like a box to tick
        case .running: ProgressView().controlSize(.small)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
        case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.bad)
        }
    }
}

// MARK: - Main

/// The drawing, what it means, and the next step: the one thing people open the app for.
struct ForscanCard: View {
    @EnvironmentObject var engine: Engine

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Text(engine.headline).font(.system(size: 32, weight: .bold)).accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                if engine.busy || (engine.serialBusy && engine.adapter == nil) { ProgressView().controlSize(.small) }
            }
            VStack(alignment: .leading, spacing: 10) { help }
                .font(.system(size: 15)).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 580, alignment: .leading)
                .padding(.top, 8)
            HStack(spacing: 12) { actions }.padding(.top, 20)
        }
    }

    private var wireless: Bool { engine.port.map { !Engine.isUSB($0) } ?? false }
    private var waitingWiFi: Bool { engine.port == nil && Settings.adapterPort == Settings.wifiChoice }
    private var silent: Bool { engine.port != nil && engine.noAnswer && !engine.running && !engine.serialBusy }

    /// What it means and what to do, in normal-size text.
    @ViewBuilder private var help: some View {
        if engine.running {
            if !engine.hasConnected {
                Text("Now click Connect at the bottom of the FORScan window.").fontWeight(.semibold)
            }
            if engine.adapterChanged {
                Text("Adapter changed. Quit and reopen FORScan to use it.").foregroundStyle(Theme.warn)
            }
            if let port = engine.port {
                if Engine.isWiFi(port) {
                    Text("Wi-Fi adapter: in FORScan's connection settings choose WiFi.").foregroundStyle(Theme.soft)
                } else if !Engine.isUSB(port), !engine.portHeld {
                    Text("Bluetooth adapter: in FORScan's connection settings choose Auto, not Bluetooth.").foregroundStyle(Theme.soft)
                }
            }
            Text("Your Mac stays awake while FORScan is open. Keep the lid open.").foregroundStyle(Theme.soft)
        } else if engine.busy {
            Text("The first start takes about 30 seconds.").foregroundStyle(Theme.soft)
        } else if let chip = engine.driverMissing {
            Text("Your Mac needs a small free program, called a driver, to use this adapter (\(chip) chip). Install it, then unplug the adapter and plug it in again.").foregroundStyle(Theme.soft)
        } else if waitingWiFi {
            Text("Join your adapter's Wi-Fi network, with the adapter in the car and the ignition on.").foregroundStyle(Theme.soft)
        } else if engine.port == nil {
            Text("Plug in a USB OBD adapter, or pair a Bluetooth one.").foregroundStyle(Theme.soft)
        } else if silent {
            Steps(steps: [
                "Plug it into the car and turn the ignition on. Its light should come on.",
                engine.bluetoothWaiting ? "Turn Bluetooth off and on, then click Connect within a minute."
                    : "Click Connect. Still nothing? Unplug the adapter from the car and the Mac, wait 10 seconds and plug it back in.",
            ])
        } else if let adapter = engine.adapter {
            if !adapter.inCar {
                Text("The adapter works, but it gets no power from the car. The socket is under the dashboard, on the driver's side.").foregroundStyle(Theme.soft)
            } else if adapter.lowBattery {
                Text("Car battery is low. Put a charger on before you change any settings.").foregroundStyle(Theme.warn)
            }
            facts
        } else if !engine.serialBusy, engine.bluetoothWaiting {
            Text("Plug the adapter into the car first. Plugd then checks that it answers.").foregroundStyle(Theme.soft)
        } else {
            facts
        }
    }

    /// Battery and which adapter it is, on one line.
    private var facts: some View {
        HStack(spacing: 18) {
            if let adapter = engine.adapter, adapter.inCar, let volts = adapter.volts {
                Button { Task { await engine.probeAdapter() } } label: { Label("Car battery \(volts)", systemImage: "bolt.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(adapter.lowBattery ? Theme.warn : Theme.soft)
                    .disabled(!engine.canUseAdapter)
                    .help("Voltage at the OBD port. Click to read it again.")
            }
            let name = [engine.chip, engine.adapter?.version].compactMap { $0 }.joined(separator: ", ")
            if !name.isEmpty { Label { Text(verbatim: name) } icon: { Image(systemName: wireless ? "antenna.radiowaves.left.and.right" : OS.symbol("cable.connector", or: "bolt.horizontal")) }.foregroundStyle(Theme.soft) }
        }
    }

    /// The next step is the filled button; Open FORScan steps back while something else has to happen first.
    @ViewBuilder private var actions: some View {
        if engine.running {
            Button { Task { await engine.quitForscan() } } label: { Label("Quit FORScan", systemImage: "stop.fill") }
                .buttonStyle(SoftButtonStyle(large: true))
                .disabled(engine.busy)
        } else {
            let first = engine.adapter?.inCar == true || engine.busy || (engine.port != nil && engine.adapter == nil && !silent && !engine.bluetoothWaiting)
            if silent || (engine.bluetoothWaiting && !engine.serialBusy) {
                Button("Connect") { Task { await engine.probeAdapter() } }
                    .buttonStyle(BrandButtonStyle(large: true))
                    .disabled(!engine.canUseAdapter)
                    .help("Plug the adapter into the car first. Plugd then checks that it answers.")
            }
            if engine.adapter?.inCar == false {
                Button("Check Again") { Task { await engine.probeAdapter() } }
                    .buttonStyle(BrandButtonStyle(large: true))
                    .disabled(!engine.canUseAdapter)
            }
            if let chip = engine.driverMissing, let url = Engine.driverURL(chip) {
                Button("Get the \(chip) Driver") { NSWorkspace.shared.open(url) }.buttonStyle(BrandButtonStyle(large: true))
            }
            Group {
                if first { open.buttonStyle(BrandButtonStyle(large: true)) } else { open.buttonStyle(SoftButtonStyle(large: true)) }
            }
            .disabled(engine.busy || engine.serialBusy)
            if silent, engine.bluetoothWaiting { Link("More fixes", destination: Links.bluetoothHelp).buttonStyle(TextButtonStyle()) }
            if engine.port == nil, engine.driverMissing == nil, !waitingWiFi {
                // No adapter by name or by hardware: let the person pick the port that is theirs.
                if engine.otherPorts.isEmpty {
                    Link("Which one do I need?", destination: Links.adapters).buttonStyle(TextButtonStyle())
                } else {
                    Menu("Is your adapter in this list?") {
                        ForEach(engine.otherPorts, id: \.self) { name in
                            Button(String(name.dropFirst(3))) {
                                UserDefaults.standard.set(name, forKey: "adapterPort")
                                Task { await engine.pollNow() }
                            }
                        }
                    }
                    .fixedSize()
                }
            }
        }
        if engine.updateAvailable, let latest = engine.latestVersion {
            Button("Update to \(latest)") { Task { await engine.updateForscan() } }
                .buttonStyle(TextButtonStyle())
                .disabled(engine.busy || engine.running)
                .help(engine.running ? L("Quit FORScan first.") : "")
        }
    }

    private var open: some View { Button("Open FORScan") { engine.openForscanOrRemind() } }
}

extension Engine {
    /// The connection in a few words, on My car and in the bar under every other page.
    var headline: String {
        if running { return L("FORScan is open") }
        if busy { return L("Starting FORScan…") }
        if liveSupported != nil, liveTask != nil { return L("Reading your car live") }
        if driverMissing != nil { return L("Adapter needs a driver") }
        guard port != nil else { return L(Settings.adapterPort == Settings.wifiChoice ? "Wi-Fi adapter not found" : "Plug in your adapter") }
        if let adapter { return L(adapter.inCar ? "Your car is connected" : "Now plug it into the car") }
        if serialBusy { return L(bluetoothWaiting ? "Connecting to the Bluetooth adapter…" : "Checking the adapter…") }
        if noAnswer { return L("Adapter not answering") }
        return L(bluetoothWaiting ? "Bluetooth adapter paired" : "Adapter connected")
    }
}

/// Reads engine trouble codes straight from the adapter, without FORScan.
struct CodesCard: View {
    @EnvironmentObject var engine: Engine
    @State private var confirmClear = false
    @State private var confirmForget = false
    @State private var copied = false

    var body: some View {
        PageFrame(.codes) { actions } content: { VStack(alignment: .leading, spacing: 14) { content } }
        .alert("Clear the engine's codes?", isPresented: $confirmClear) {
            Button("Clear Codes", role: .destructive) { Task { await engine.clearCodes() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This turns the check engine light off and erases the saved readings. It does not fix the fault: the code comes back if the problem is still there. The car's emission self-checks start over, which can take a few days of driving. Stop the engine and leave the ignition on first.")
        }
        // PLUGD_AUTOCHECK presses Check once the adapter is free, for screenshots.
        .task(id: engine.canUseAdapter) {
            if ProcessInfo.processInfo.environment["PLUGD_AUTOCHECK"] != nil, engine.canUseAdapter, engine.codes == nil { await engine.checkCodes() }
        }
    }

    @ViewBuilder private var content: some View {

            HStack(spacing: 20) {
                Image(systemName: OS.engineSymbol).font(.system(size: 46)).foregroundStyle(lamp).frame(width: 84, height: 54)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(summary).font(.system(size: 24, weight: .bold)).fadesWhenChanged()
                    if let hint { Text(LocalizedStringKey(hint)).font(.system(size: 14)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
                    if let at = engine.codesCheckedAt, engine.codes != .checking {
                        // The time counts by itself, so it goes between the words: "5 min ago", "hace 5 min".
                        let words = L("%@ ago").components(separatedBy: "%@")
                        (Text(verbatim: words[0]) + Text(at, style: .relative) + Text(verbatim: words.last ?? "")).font(.callout).foregroundStyle(Theme.soft)
                            .environment(\.locale, OS.westernDigits)
                    }
                }
                .layoutPriority(1)   // the car gives way, so "No codes" stays on one line in every language
                Spacer(minLength: 0)
                if !hasCodes {   // nothing to list: your car, with its lights on once the check is clean
                    CarView(shape: engine.car.shape, paint: engine.car.paint, lights: isClean).equatable()
                        .scaleEffect(x: Settings.rightToLeft ? -1 : 1).frame(maxWidth: 270)
                }
            }
            .padding(hasCodes ? 0 : 20).padding(.top, hasCodes ? 0 : 14)
            .background { if !hasCodes { Studio().clipShape(RoundedRectangle(cornerRadius: 12)) } }
            switch engine.codes {
            case .checking:
                ProgressView().controlSize(.small)
            case .failed(let message):
                Text(LocalizedStringKey(message)).font(.callout).foregroundStyle(Theme.warn)
            case .ok(let stored, let pending) where !(stored.isEmpty && pending.isEmpty):
                VStack(spacing: 0) {
                    Line()
                    let found = stored.map { ($0, "Stored") } + pending.filter { !stored.contains($0) }.map { ($0, "Pending") }
                    ForEach(Array(found.enumerated()), id: \.element.0) { i, code in
                        row(code.0, code.1).transition(.rise(after: i))
                    }
                }
                // The car saves readings for one code. When that code is not in the list, they stand below it.
                if let freeze = engine.freeze, !(stored + pending).contains(freeze.code) { FreezeView(freeze: freeze) }
                // A car that does not give its VIN is taken to be the last one FORScan connected to.
                if let car = engine.codesCar {
                    Text(String(format: L("History and Ford meanings are for %@."), car))
                        .font(.subheadline).foregroundStyle(Theme.soft)
                }
            default:
                EmptyView()
            }
            if let ready = engine.readiness, case .ok = engine.codes {
                let total = ready.done.count + ready.waiting.count
                VStack(alignment: .leading, spacing: 3) {
                    Label(String(format: L("Self-checks: %lld of %lld finished"), ready.done.count, total),
                          systemImage: ready.waiting.isEmpty ? "checkmark.circle" : "clock")
                        .font(.callout.weight(.medium))
                    if !ready.waiting.isEmpty {
                        Text(L("Still waiting:") + " " + ready.waiting.map(L).joined(separator: L(", ")))
                            .font(.callout).foregroundStyle(Theme.soft)
                        Text("The car finishes these by itself over a few days of driving. An inspection can fail until then.")
                            .font(.subheadline).foregroundStyle(Theme.soft)
                    }
                }
            }
            if case .ok = engine.codes {
                Text("Other modules (ABS, body, steering) need FORScan.").font(.callout).foregroundStyle(Theme.soft)
            }
            if !engine.codeHistory.isEmpty, case .ok = engine.codes {
                Button("Forget Code History…") { confirmForget = true }
                    .buttonStyle(TextButtonStyle()).font(.subheadline)
                    .alert("Forget the code history?", isPresented: $confirmForget) {
                        Button("Forget", role: .destructive) { engine.codeHistory = [:] }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Plugd forgets which codes it read before, for every car. This does not change anything in the car.")
                    }
            }
    }

    @ViewBuilder private var actions: some View {
        Button(L(engine.codes == .checking ? "Checking…" : "Check")) { Task { await engine.checkCodes() } }
            .buttonStyle(BrandButtonStyle())
            .disabled(!engine.canUseAdapter)
        if hasCodes, let text = engine.codesText {
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                withAnimation(.plugd) { copied = true }
                // Back to "Copy" after 2 seconds.
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation(.plugd) { copied = false } }
            } label: {
                if copied { Label("Copied", systemImage: "checkmark") } else { Text("Copy") }
            }
            .buttonStyle(SoftButtonStyle())
            .help("Copy the codes, their meanings and the saved readings as text.")
        }
        if hasCodes {
            Button("Clear…", role: .destructive) { confirmClear = true }
                .buttonStyle(SoftButtonStyle())
                .disabled(!engine.canUseAdapter)
                .help("Erase the engine's codes and turn the check engine light off.")
        }
    }

    /// The engine light, as on a car's dashboard: amber with a stored code, green when the check found none.
    private var lamp: Color {
        guard case .ok(let s, let p) = engine.codes else { return Theme.soft.opacity(0.55) }
        return s.isEmpty && p.isEmpty ? Theme.lamp : Theme.amber
    }

    private var isClean: Bool {
        if case .ok = engine.codes { return !hasCodes }
        return false
    }

    private var hasCodes: Bool {
        if case .ok(let s, let p) = engine.codes { return !(s.isEmpty && p.isEmpty) }
        return false
    }

    private var summary: String {
        switch engine.codes {
        case .ok(let s, let p): s.isEmpty && p.isEmpty ? L("No codes") : String(format: L("Codes found: %lld"), s.count + p.filter { !s.contains($0) }.count)
        case .checking: L("Talking to the car…")
        case .failed: L("Check failed")
        case nil: L("Not checked")
        }
    }

    /// Why Check is greyed out, or what it does before the first check.
    private var hint: String? {
        if engine.port == nil { return "Plug in an adapter first." }
        if engine.running {
            // Only say FORScan holds the adapter when something does: a Wi-Fi port is never checked by lsof.
            if engine.portHeld || engine.port.map(Engine.isWiFi) == true { return "FORScan is using the adapter. Quit it to check here." }
            return "FORScan is open. Quit it to read codes."
        }
        if engine.portHeld { return "Another program is using the adapter. Close it to check here." }
        if engine.codes == nil { return "Reads the engine's stored and pending codes in a few seconds, with the ignition on." }
        return nil
    }

    private func row(_ code: String, _ kind: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Text(code).font(.system(size: 18, weight: .bold, design: .monospaced)).frame(width: 78, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(meaning(code)).font(.system(size: 14)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(LocalizedStringKey(kind)).foregroundStyle(kind == "Stored" ? Theme.warn : Theme.soft)
                        if let seen = seen(code) { Text(seen).foregroundStyle(Theme.soft) }
                    }
                    .font(.callout)
                }
                Spacer()
                Link("Look up", destination: URL(string: "https://www.google.com/search?q=\(code)+OBD2")!).buttonStyle(TextButtonStyle())
            }
            .padding(.vertical, 9)
            if let freeze = engine.freeze, freeze.code == code { FreezeView(freeze: freeze).padding(.bottom, 12) }
            Line()
        }
    }

    /// The standard meaning, else Ford's own (marked, since other makers use the same code for other faults), else the system.
    private func meaning(_ code: String) -> String {
        if let m = DTC.meaning(code) { return L(m) }
        if let f = DTC.fordMeaning(code, car: engine.codesCar) { return String(format: L("Ford: %@"), L(f)) }
        return L(DTC.system(code))
    }

    private func seen(_ code: String) -> String? {
        engine.codeHistory[engine.codesCar ?? ""]?[code].map { Engine.seenText($0, now: Date()) }
    }
}

/// The readings the car saved when a stored code was set.
private struct FreezeView: View {
    let freeze: ELM.Freeze

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("What the engine was doing when \(freeze.code) was set").font(.callout.weight(.medium))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), alignment: .leading)], alignment: .leading, spacing: 4) {
                ForEach(ELM.pids.filter { freeze.values[$0.id] != nil }, id: \.id) { pid in
                    HStack(spacing: 4) {
                        Text(LocalizedStringKey(pid.name)).foregroundStyle(Theme.soft)
                        // The marks keep "40 %" in that order when the page is Arabic.
                        Text(verbatim: "\u{2066}\(pid.format(freeze.values[pid.id] ?? 0)) \(L(pid.unit))\u{2069}").monospacedDigit()
                    }
                    .font(.callout)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// The folder FORScan sees as drive O:: license keys, profiles and As-Built backups in one place.
struct FilesCard: View {
    @EnvironmentObject var engine: Engine
    @State private var showBackupHelp = false
    @State private var comparing = false
    @State private var compareFirst: URL?

    var body: some View {
        PageFrame(.files) {
            if engine.backups.count > 1 { Button("Compare Backups…") { compareFirst = nil; comparing = true } }
            Button("Open Folder") { engine.openFilesFolder() }
            Button("Add Files…") { engine.pickFiles() }.buttonStyle(BrandButtonStyle())
        } content: { VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 18) {
                Image(systemName: engine.backups.isEmpty ? "externaldrive.badge.exclamationmark" : "externaldrive.badge.checkmark").font(.system(size: 40))
                    .symbolRenderingMode(.palette).foregroundStyle(engine.backups.isEmpty ? Theme.amber : Theme.lamp, Theme.ink)
                    .frame(width: 64).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(engine.backups.isEmpty ? L("No backup yet") : String(format: L("Backups: %lld"), engine.backups.count)).font(.system(size: 20, weight: .bold))
                    Text(LocalizedStringKey(engine.backups.isEmpty ? "Save one in FORScan before you change any setting, so you can undo it." : "You can undo a change with these."))
                        .font(.system(size: 14)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Button("How to Back Up") { showBackupHelp = true }
                    .popover(isPresented: $showBackupHelp, arrowEdge: .bottom) { BackupHelp().frame(width: 320).padding(16) }
            }
            .panel(18)
            if !engine.files.isEmpty {
                VStack(spacing: 0) {
                    Line()
                    ForEach(engine.files, id: \.self) { url in
                        Button { engine.reveal(url) } label: {
                            HStack(spacing: 10) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
                                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                if Engine.isBackup(url) {
                                    Text("Backup").font(.subheadline).padding(.horizontal, 6).padding(.vertical, 1)
                                        .background(Theme.good.opacity(0.18), in: Capsule())
                                }
                                if let car = engine.backupCars[url.lastPathComponent] {
                                    Text(car).font(.callout).foregroundStyle(Theme.soft).lineLimit(1)
                                }
                                Spacer()
                                Text(modified(url)).font(.callout).foregroundStyle(Theme.soft)
                            }
                            .padding(.vertical, 9).padding(.horizontal, 8)
                        }
                        .buttonStyle(RowButtonStyle())
                        .help("Show in Finder")
                        .contextMenu {
                            if Engine.isBackup(url), engine.backups.count > 1 {
                                Button("Compare with…") { compareFirst = url; comparing = true }
                            }
                        }
                        Line()
                    }
                }
            }
            if engine.files.isEmpty {
                VStack(alignment: .leading, spacing: 18) {
                    WelcomeRow(icon: "key.fill", title: "License keys", detail: "They let FORScan change your car's settings.")
                    WelcomeRow(icon: "externaldrive.fill", title: "Backups", detail: "Copies of your car's settings. With one, you can undo a change.")
                    WelcomeRow(icon: "car.fill", title: "Car profiles", detail: "What FORScan remembers about a car it connected to.")
                    Text("Drop them anywhere on this window.").font(.system(size: 14)).foregroundStyle(Theme.soft)
                }
                .padding(.top, 6)
            }
            if !engine.files.isEmpty { Text("Drop files anywhere on this window, or use Add Files.").font(.callout).foregroundStyle(Theme.soft) }
        } }
        .sheet(isPresented: $comparing) { CompareSheet(backups: engine.backups, cars: engine.backupCars, first: compareFirst).themed(sheet: true) }
    }

    private func modified(_ url: URL) -> String {
        let d = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        return d.formatted(date: .abbreviated, time: .omitted)
    }
}

struct BackupHelp: View {
    var title = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if title { Text("Save an As-Built backup").font(.headline) }
            Steps(steps: [
                "Open FORScan and connect to the car.",
                "Go to Configuration and programming, pick the module you will change (for example BCM), and start its As-Built format.",
                "In the As-Built editor, click Save and choose the O: drive.",
            ])
            Text("The backup then shows up under Files & backups. To undo a change, load it the same way and write it back.")
                .foregroundStyle(Theme.soft)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Once per launch at Open FORScan while no As-Built backup is saved. Every button but Cancel opens FORScan.
struct BackupSheet: View {
    @EnvironmentObject var engine: Engine

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("No backup of your car's settings yet. Save one before you change anything.", systemImage: "exclamationmark.triangle.fill")
                .font(.headline).foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true)
            BackupHelp(title: false)
            if engine.adapter?.lowBattery == true {
                Label("Car battery is low. Put a charger on before you change any settings.", systemImage: "bolt.fill")
                    .foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Don't Remind Me Again") {
                    UserDefaults.standard.set(false, forKey: "remindBackup")
                    open()
                }
                .buttonStyle(.plain).foregroundStyle(Theme.soft)
                Spacer()
                Button("Cancel") { engine.prompt = nil }.keyboardShortcut(.cancelAction)
                Button("Open FORScan") { open() }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private func open() {
        engine.prompt = nil
        Task { await engine.openForscan() }
    }
}

extension Engine {
    /// The state the window animates between. Download percentages and live readings are left out: they change all the time.
    struct Look: Equatable {
        var ready, busy, running, serialBusy, noAnswer, portHeld, hasConnected, live, finding, recording: Bool
        var port, chip, adapter, volts, driver, liveError, version, latest: String?
        var codes: ELM.Codes?
        var files: [URL], otherPorts: [String], steps: [String]
    }

    var look: Look {
        Look(ready: ready, busy: busy, running: running, serialBusy: serialBusy, noAnswer: noAnswer, portHeld: portHeld,
             hasConnected: hasConnected, live: liveTask != nil, finding: liveSupported == nil, recording: recordingSince != nil,
             port: port, chip: chip, adapter: adapter?.version, volts: adapter?.volts, driver: driverMissing, liveError: liveError,
             version: installedVersion, latest: latestVersion, codes: codes, files: files, otherPorts: otherPorts,
             steps: [rosetta, wine, forscan].map { if case .running = $0 { return "running" } else { return "\($0)" } })
    }
}

struct EulaSheet: View {
    @EnvironmentObject var engine: Engine
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FORScan License").font(.headline)
            Text("FORScan is free software by Alexey Savin. Read and accept its license to continue.")
                .font(.callout).foregroundStyle(Theme.soft)
            ScrollView {
                Text(text).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 260)
            .padding(8)
            .background(.background, in: RoundedRectangle(cornerRadius: 6))
            HStack {
                Spacer()
                Button("Decline") { engine.answerEula(false) }
                Button("I Accept") { engine.answerEula(true) }.buttonStyle(BrandButtonStyle())
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
