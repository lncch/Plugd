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
            var fails = DTC.selfTest() + Engine.redactSelfTest() + ELM.liveSelfTest() + Engine.portSelfTest() + Engine.driverSelfTest() + DTC.meaningSelfTest() + Engine.reportSelfTest() + ELM.wifiSelfTest() + ELM.wakeSelfTest() + Relay.selfTest() + Engine.relaySelfTest() + Engine.fetchPageSelfTest() + Blocked.selfTest() + DashboardTests.selfTest() + Updater.notesSelfTest() + Engine.wineAssetSelfTest() + Engine.carInfoSelfTest() + Engine.payloadSelfTest() + Engine.sessionCarSelfTest() + Engine.setupFailureSelfTest() + Engine.shownSelfTest() + Engine.removeSelfTest() + Engine.historySelfTest() + Engine.downloadSelfTest() + Engine.portHeldSelfTest() + AsBuilt.selfTest()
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
                print("LANG=\(Bundle.main.preferredLocalizations.first ?? "?") HOME=\(L("Home")) rendered \(out.path)")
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
        .defaultSize(width: 880, height: 600)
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

    var body: some View {
        Group {
            if page == .settings && !engine.ready {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        SettingsPage()
                        Button("Done") { page = .home }.keyboardShortcut(.defaultAction)
                    }
                    .frame(maxWidth: 560).padding(40)
                }
                .frame(maxWidth: .infinity)
            } else if !seenWelcome {
                // Someone who just installed doesn't need What's New on top of the welcome.
                WelcomeView { seenWelcome = true; whatsNewSeen = Updater.current }
            } else if !engine.ready {
                SetupPanel().frame(maxWidth: 520).padding(40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                main
            }
        }
        .animation(.plugd, value: engine.look)
        .animation(.plugd, value: seenWelcome)
        .frame(minWidth: 780, minHeight: 540)
        .onReceive(NotificationCenter.default.publisher(for: .showSettings)) { _ in page = .settings }
        // Wine warms up once the window is showing a set-up Plugd, and stops with Plugd.
        .task(id: engine.ready) { engine.warmWine() }
        .onChange(of: page) { new in if new != .dashboard { Task { await engine.stopLive() } } }
        .toolbar {
            ToolbarItem(placement: .primaryAction) { helpMenu }
        }
        // Files can be dropped anywhere on the window once FORScan is set up.
        .onDrop(of: [.fileURL], isTargeted: Binding(get: { dropTargeted }, set: { dropTargeted = $0 && engine.ready })) { providers in
            guard engine.ready else { return false }
            Self.fileURLs(providers) { engine.addFiles($0) }
            return true
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 5]))
                    .overlay(Text("Drop to give FORScan these files (drive O:)").font(.headline)
                        .padding(10).background(.regularMaterial, in: Capsule()))
                    .padding(6)
                    .transition(.opacity)
            }
        }
        .animation(.plugd, value: dropTargeted)
        .sheet(isPresented: Binding(get: { engine.eulaText != nil }, set: { _ in })) {
            EulaSheet(text: engine.eulaText ?? "")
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
        Group {
            if #available(macOS 13, *), OS.modern {
                NavigationSplitView {
                    sidebar.navigationSplitViewColumnWidth(200)
                } detail: {
                    detail
                }
            } else {
                NavigationView {
                    sidebar.listStyle(.sidebar).frame(minWidth: 200)
                    detail
                }
            }
        }
        .onAppear {
            if whatsNewSeen != Updater.current { showWhatsNew = !Updater.currentNotes.isEmpty }
        }
        .sheet(isPresented: $showWhatsNew, onDismiss: { whatsNewSeen = Updater.current }) {
            WhatsNewSheet(notes: Updater.currentNotes) { showWhatsNew = false }
        }
    }

    private var sidebar: some View {
        List(Page.allCases, selection: $page) { p in
            Label(LocalizedStringKey(p.title), systemImage: p.icon).tag(p)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                if let donate = Links.donate {
                    Link(destination: donate) { Label("Support Plugd", systemImage: "heart.fill") }
                        .font(.callout)
                }
                Button("Plugd \(Updater.current) · What's New") { showWhatsNew = true }
                    .buttonStyle(.plain)
                    .font(.caption).foregroundStyle(.tertiary)
                    .disabled(Updater.currentNotes.isEmpty)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }

    private var detail: some View {
        let current = page ?? .home
        // The new page fades in and starts at its top; the old one goes at once, so a click always feels instant.
        return ZStack { ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(LocalizedStringKey(current.title)).font(.largeTitle.weight(.bold))
                    Text(LocalizedStringKey(current.subtitle)).foregroundStyle(.secondary)
                }
                switch current {
                case .home: HomePage(page: $page)
                case .dashboard: DashboardPage()
                case .codes: CodesCard()
                case .files: FilesCard()
                case .guide: GuidePage()
                case .settings: SettingsPage()
                }
            }
            .padding(32)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(current)
        .transition(.asymmetric(insertion: .opacity, removal: .identity)) }
        .animation(.plugd, value: current)
        .navigationTitle(LocalizedStringKey(current.title))
    }

    private var helpMenu: some View {
        Menu {
            // Before Set Up there is no Guide or Settings page yet, so the welcome is the help.
            if engine.ready { Button("How to Use Plugd") { seenWelcome = true; page = .guide } } else { Button("Show Welcome") { seenWelcome = false } }
            Link("Which adapter do I need?", destination: Links.adapters)
            Divider()
            Button("Report a Problem…") { engine.prompt = .report("") }
        } label: {
            Label("Help", systemImage: "questionmark.circle")
        }
        .help("Help")
    }
}

enum Page: String, CaseIterable, Identifiable {
    case home, dashboard, codes, files, guide, settings
    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Home"
        case .dashboard: "Dashboard"
        case .codes: "Engine codes"
        case .files: "Files & backups"
        case .guide: "How to use"
        case .settings: "Settings"
        }
    }

    var subtitle: String {
        switch self {
        case .home: "Plug in your adapter and open FORScan."
        case .dashboard: "Live readings from your car, while FORScan is closed."
        case .codes: "A quick look at the engine's trouble codes, without FORScan."
        case .files: "License keys, profiles and As-Built backups. FORScan sees them as drive O:."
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

struct HomePage: View {
    @EnvironmentObject var engine: Engine
    @ObservedObject private var updater = Updater.shared
    @Binding var page: Page?
    @State private var showLog = false
    @AppStorage("hideHowTo") private var hideHowTo = false
    @State private var showAdapterHelp = false

    var body: some View {
        if let latest = updater.latest {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill").font(.title2).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plugd \(latest) is out").fontWeight(.medium)
                    Text("You have \(Updater.current). Plugd updates itself and reopens.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Update") { updater.checkNow() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(14)
            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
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
            .buttonStyle(.link)
            .font(.callout)
            if showAdapterHelp {
                GuideCard(title: "Adapter not found?", icon: "cable.connector", steps: adapterHelpSteps)
            }
        }
        HStack(spacing: 12) {
            SummaryTile(title: "Engine codes", value: codesValue, icon: OS.engineSymbol, warn: codesWarn) { page = .codes }
            SummaryTile(title: "Backups", value: engine.backups.isEmpty ? L("None yet") : String(format: L("%lld saved"), engine.backups.count),
                        icon: "externaldrive", warn: engine.backups.isEmpty) { page = .files }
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
        .font(.caption)
        .foregroundStyle(.secondary)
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

/// A small card on Home that opens another page.
struct SummaryTile: View {
    let title: String
    let value: String
    let icon: String
    let warn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.title2).foregroundStyle(.secondary).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(title)).font(.caption).foregroundStyle(.secondary)
                    Text(value).font(.headline).foregroundStyle(warn ? .orange : .primary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(TileButtonStyle())
    }
}

// MARK: - Welcome

/// Shown once before setup. "Show Welcome" in the Help menu brings it back.
struct WelcomeView: View {
    let done: () -> Void
    // PLUGD_WELCOME_STEP opens a page directly, for screenshots.
    @State private var step = Int(ProcessInfo.processInfo.environment["PLUGD_WELCOME_STEP"] ?? "") ?? 0
    @State private var forward = true
    private let last = 2

    private func go(_ by: Int) {
        forward = by > 0
        withAnimation(.plugd) { step += by }
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Group {
                switch step {
                case 0: intro
                case 1: needs
                default: how
                }
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 40)
            .id(step)
            .transition(.page(forward: forward))
            Spacer()
            HStack {
                Button("Skip", action: done).buttonStyle(.link).opacity(step < last ? 1 : 0)
                    .frame(width: 220, alignment: .leading)
                Spacer()
                HStack(spacing: 8) {
                    ForEach(0...last, id: \.self) { i in
                        Circle().fill(i == step ? Color.primary : Color.secondary.opacity(0.35)).frame(width: 7, height: 7)
                    }
                }
                .accessibilityLabel("Page \(step + 1) of \(last + 1)")
                Spacer()
                HStack(spacing: 10) {
                    if step > 0 { Button("Back") { go(-1) }.controlSize(.large) }
                    Button(L(step < last ? "Continue" : "Get Started")) { step < last ? go(1) : done() }
                        .buttonStyle(BrandButtonStyle())
                        .frame(width: 130)
                        .keyboardShortcut(.defaultAction)
                }
                .frame(width: 220, alignment: .trailing)
            }
            .padding(24)
        }
    }

    private var intro: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text("Welcome to Plugd").font(.largeTitle.weight(.bold))
            Text("FORScan on your Mac. Read codes, change car settings and keep backups, with no Windows laptop.")
                .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var needs: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("What you need").font(.largeTitle.weight(.bold))
            WelcomeRow(icon: "cable.connector", title: "An OBD adapter",
                       detail: "A small plug that lets your Mac talk to the car. It can use USB, Bluetooth or Wi-Fi. USB is the simplest.")
            WelcomeRow(icon: "car.fill", title: "A Ford, Lincoln or Mazda",
                       detail: "Turn the ignition on when you connect. The engine can stay off.")
            WelcomeRow(icon: "key.fill", title: "A FORScan license",
                       detail: "Reading works without one. To change settings, get a free Extended license at forscan.org.")
            Link("Which adapter do I need?", destination: Links.adapters).font(.callout)
        }
    }

    private var how: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("How it works").font(.largeTitle.weight(.bold))
            WelcomeRow(icon: "1.circle.fill", title: "Set up once", detail: "Plugd downloads FORScan and what it needs. About 2 minutes.")
            WelcomeRow(icon: "2.circle.fill", title: "Plug in and open FORScan", detail: "Plugd finds your adapter and connects FORScan to it.")
            WelcomeRow(icon: "3.circle.fill", title: "Back up before you change anything", detail: "FORScan can save a copy of your car's settings. Plugd keeps it safe, so you can undo a change.")
        }
    }
}

struct WelcomeRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).font(.title).foregroundStyle(.secondary).frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(title)).font(.headline)
                Text(LocalizedStringKey(detail)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - How to use

/// Shared by the "Adapter not found?" card on Guide and the one Home shows on request.
let adapterHelpSteps = [
    "Unplug the adapter and plug it in again. Try another USB port or a different USB-C converter.",
    "If Plugd says the adapter needs a driver, click the link on Home to get it.",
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
    var body: some View { LazyVStack(spacing: 18) { cards } }   // only the cards on screen are drawn, so the page opens fast

    @ViewBuilder private var cards: some View {
        GuideCard(title: "Connect to your car", icon: "car.fill", steps: connectFirstSteps + [
            "On Home, click Open FORScan. In FORScan, click Connect at the bottom.",
            "If FORScan asks about demo mode, click Yes.",
            "Only for adapters with an HS/MS switch: when FORScan asks for MS or HS, flip the switch and click OK.",
        ])
        GuideCard(title: "Adapter not found?", icon: "cable.connector", steps: adapterHelpSteps)
        GuideCard(title: "Read and clear engine codes", icon: OS.engineSymbol, steps: [
            "Connect the adapter and turn the ignition on. Keep FORScan closed.",
            "Open Engine codes in the sidebar and click Check.",
            "To clear codes, click Clear… on the same page. Fix the cause first, or the codes come back.",
            "For codes from other modules, like the airbag or ABS, open FORScan and connect.",
        ])
        GuideCard(title: "Load a license key", icon: "key.fill", steps: [
            "Drop the .key file on the Plugd window.",
            "In FORScan, open About (the i button) and click Load key.",
            "Pick the key on drive O:, which is your Plugd folder on the Mac. You do this once; the key stays.",
        ])
        GuideCard(title: "Back up before a change", icon: "externaldrive", steps: [
            "Connect, then open Configuration and programming.",
            "Pick the module you will change, for example BCM. A module is one of the car's small computers. Open its As-Built format, which is the module's saved settings.",
            "Click Save and choose drive O:. That is your Plugd folder on the Mac. The backup shows up under Files & backups.",
        ])
        GuideCard(title: "Change a setting", icon: "slider.horizontal.3", steps: [
            "You need FORScan's Extended license. Back up the module first.",
            "In FORScan, connect, then open Configuration and programming.",
            "Pick the module and change one setting at a time. Don't change values you don't understand.",
            "Click Write and follow FORScan's steps. Then check it in the car.",
        ])
        GuideCard(title: "Undo a change", icon: "arrow.uturn.backward", steps: [
            "Open the same module's As-Built format.",
            "Click Load, pick your backup on drive O:, then Write.",
        ])
        GuideCard(title: "Stay safe while writing", icon: "bolt.fill", steps: [
            "Connect a battery charger before you write settings.",
            "Do not turn the car off or unplug the adapter during a write.",
        ])
    }
}

struct GuideCard: View {
    let title: String
    let icon: String
    let steps: [String]
    /// Shows a close button in the corner when set (Home's "How to connect" card).
    var onClose: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                // A fixed icon width, so the titles line up whatever the symbol's width.
                Image(systemName: icon).frame(width: 22, alignment: .center)
                Text(LocalizedStringKey(title)).font(.headline)
                Spacer()
                if let onClose {
                    Button(action: onClose) { Image(systemName: "xmark").font(.caption.weight(.semibold)) }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel(L("Hide"))
                }
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(i + 1)").font(.callout.monospacedDigit().weight(.semibold)).foregroundStyle(.secondary).frame(width: 14)
                    Text(LocalizedStringKey(step)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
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
        VStack(alignment: .leading, spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Set up FORScan on this Mac").font(.title3.weight(.semibold))
                Text("Plugd does this for you, once. It takes about 2 minutes and downloads 230 MB. You only read and accept FORScan's license. Your Mac may ask for its password; that is normal.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 12) {
                #if arch(arm64)  // Intel Macs run Wine directly; Rosetta is only for Apple Silicon.
                StepRow(title: "Rosetta", detail: "A free tool from Apple that FORScan needs on this Mac", state: engine.rosetta)
                #endif
                StepRow(title: "Wine", detail: "Lets your Mac run FORScan (190 MB download)", state: engine.wine)
                StepRow(title: "FORScan", detail: "Downloaded from forscan.org", state: engine.forscan)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            if !engine.busy, let failure = Engine.setupFailure(engine.setupSteps) {
                Text(LocalizedStringKey(failure.hasSuffix(Blocked.label)
                    ? "Your antivirus app needs to ignore Plugd's folder. Click Copy Folder Path. In the antivirus app, find Exceptions and add a folder. When it asks which one, press Cmd+Shift+G, paste and press Return. Then click Set Up again. Plugd only uses the exact Wine file it was tested with."
                    : failure.hasSuffix(Engine.siteLabel)
                    ? "Your network may be blocking forscan.org. Turn off any VPN, or connect to your phone's hotspot. Then click Set Up again."
                    : "Check your internet connection, then click Set Up again. If it still fails, click Report This Problem and I'll look into it."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
            .buttonStyle(BrandButtonStyle())
            .disabled(engine.busy)
            Text("FORScan is made by Alexey Savin (forscan.org). Plugd is not affiliated with FORScan or Ford.")
                .font(.caption2).foregroundStyle(.secondary)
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
                Text(LocalizedStringKey(subtitle)).font(.caption).foregroundStyle(isFailed ? .red : .secondary)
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
        case .waiting: Image(systemName: "circle").foregroundStyle(.secondary)
        case .running: ProgressView().controlSize(.small)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        }
    }
}

// MARK: - Main

/// Adapter, Open FORScan, then license and version: the one thing people open the app for.
struct ForscanCard: View {
    @EnvironmentObject var engine: Engine

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(engine.port == nil || engine.bluetoothWaiting || engine.noAnswer ? Color.secondary.opacity(0.5) : .green).frame(width: 9, height: 9)
                Text(adapterTitle).fontWeight(.medium)
                Spacer()
                if (engine.bluetoothWaiting || engine.noAnswer) && !engine.running {
                    Button("Connect") { Task { await engine.probeAdapter() } }
                        .controlSize(.small)
                        .disabled(!engine.canUseAdapter)
                        .help("Plug the adapter into the car first. Plugd then checks that it answers.")
                }
                if let volts = engine.adapter?.volts {
                    Button { Task { await engine.probeAdapter() } } label: {
                        Label("Car battery \(volts)", systemImage: "bolt.fill").font(.caption.monospacedDigit())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(engine.adapter?.lowBattery == true ? Color.orange : Color.secondary)
                    .disabled(!engine.canUseAdapter)
                    .help("Voltage at the OBD port. Click to read it again.")
                }
            }
            .accessibilityElement(children: .combine)
            if engine.adapter?.lowBattery == true {
                Label("Car battery is low. Put a charger on before you change any settings.", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if engine.port != nil && engine.noAnswer && !engine.running && !engine.serialBusy {
                VStack(alignment: .leading, spacing: 3) {
                    Text("The adapter didn't answer. Try this:").fontWeight(.semibold)
                    Text("1. Plug it into the car and turn the ignition on. Its light should come on.")
                    if engine.bluetoothWaiting {
                        Text("2. Turn Bluetooth off and on, then click Connect within a minute.")
                        Link("More fixes", destination: Links.bluetoothHelp)
                    } else {
                        Text("2. Click Connect. Still nothing? Unplug the adapter from the car and the Mac, wait 10 seconds and plug it back in.")
                    }
                }
                .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if let chip = engine.driverMissing {
                Text("Your Mac needs a small free program, called a driver, to use this adapter (\(chip) chip). Install it, then unplug the adapter and plug it in again.")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                if let url = Engine.driverURL(chip) { Link("Get the \(chip) driver", destination: url).font(.caption) }
            } else if engine.port == nil, Settings.adapterPort == Settings.wifiChoice {
                Text("Join your adapter's Wi-Fi network, with the adapter in the car and the ignition on.").font(.caption).foregroundStyle(.secondary)
            } else if engine.port == nil {
                HStack(spacing: 4) {
                    Text("Plug in a USB OBD adapter, or pair a Bluetooth one.").foregroundStyle(.secondary)
                    Link("Which one do I need?", destination: Links.adapters)
                }
                .font(.caption)
                // No adapter by name or by hardware: let the person pick the port that is theirs.
                if !engine.otherPorts.isEmpty {
                    Menu("Is your adapter in this list?") {
                        ForEach(engine.otherPorts, id: \.self) { name in
                            Button(String(name.dropFirst(3))) {
                                UserDefaults.standard.set(name, forKey: "adapterPort")
                                Task { await engine.pollNow() }
                            }
                        }
                    }
                    .controlSize(.small)
                }
            }
            if engine.running, let port = engine.port, !Engine.isWiFi(port), engine.adapterChanged {
                Text("Adapter changed. Quit and reopen FORScan to use it.").font(.caption).foregroundStyle(.orange)
            }
            if engine.running, let port = engine.port, !Engine.isWiFi(port), !Engine.isUSB(port), !engine.portHeld {
                Text("Bluetooth adapter: in FORScan's connection settings choose Auto, not Bluetooth.").font(.caption).foregroundStyle(.secondary)
            }
            if engine.running, let port = engine.port, Engine.isWiFi(port) {
                Text("Wi-Fi adapter: in FORScan's connection settings choose WiFi.").font(.caption).foregroundStyle(.secondary)
            }

            if engine.running {
                Button { Task { await engine.quitForscan() } } label: {
                    Label("Quit FORScan", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .disabled(engine.busy)
                if !engine.hasConnected {
                    Text("Now click Connect at the bottom of the FORScan window.").font(.callout.weight(.semibold))
                }
                Text("Your Mac stays awake while FORScan is open. Keep the lid open.").font(.caption).foregroundStyle(.secondary)
            } else {
                Button { engine.openForscanOrRemind() } label: {
                    Label(L(engine.busy ? "Starting FORScan…" : "Open FORScan"), systemImage: "play.fill")
                }
                .buttonStyle(BrandButtonStyle())
                .disabled(engine.busy || engine.serialBusy)
                if engine.busy {
                    Text("The first start takes about 30 seconds.").font(.caption).foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 4) {
                licenseText
                if let v = engine.installedVersion {
                    Text("·").foregroundStyle(.secondary)   // its own Text: in Arabic the dot must stay next to the license text
                    Text("FORScan \(v)").foregroundStyle(.secondary)
                }
                Spacer()
                if engine.updateAvailable, let latest = engine.latestVersion {
                    Button("Update to \(latest)") { Task { await engine.updateForscan() } }
                        .controlSize(.small)
                        .disabled(engine.busy || engine.running)
                        .help(engine.running ? L("Quit FORScan first.") : "")
                }
            }
            .font(.caption)
        }
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private var adapterTitle: String {
        if engine.driverMissing != nil { return L("Adapter needs a driver") }
        guard engine.port != nil else { return L(Settings.adapterPort == Settings.wifiChoice ? "Wi-Fi adapter not found" : "No adapter plugged in") }
        // FORScan being open doesn't mean it found the adapter: only say so when something holds the port (Wi-Fi has none to check).
        if engine.running { return L(engine.portHeld || engine.port.map(Engine.isWiFi) == true ? "Adapter in use by FORScan" : "FORScan is open") }
        if engine.bluetoothWaiting { return L(engine.serialBusy ? "Connecting to the Bluetooth adapter…" : "Bluetooth adapter paired") }
        if engine.noAnswer { return L("Adapter not answering") }
        let wifi = engine.port.map(Engine.isWiFi) == true ? "Wi-Fi" : nil
        let name = [engine.chip ?? wifi, engine.adapter?.version].compactMap { $0 }.joined(separator: " · ")
        return name.isEmpty ? L("Adapter connected") : String(format: L("%@ connected"), name)
    }

    @ViewBuilder private var licenseText: some View {
        if let l = engine.license {
            if let date = l.expires, let days = l.daysLeft {
                if days < 0 {
                    Label("Extended license expired", systemImage: "key.fill").foregroundStyle(.red)
                } else {
                    Label("Extended license until \(date.formatted(.dateTime.day().month()))", systemImage: "key.fill")
                        .foregroundStyle(days <= 14 ? .orange : .secondary)
                }
            } else {
                Label("Standard license", systemImage: "key").foregroundStyle(.secondary)
            }
        }
    }
}

/// Reads engine trouble codes straight from the adapter, without FORScan.
struct CodesCard: View {
    @EnvironmentObject var engine: Engine
    @State private var confirmClear = false
    @State private var confirmForget = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label("Engine codes", systemImage: OS.engineSymbol).font(.body.weight(.medium))
                if let summary {
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                }
                if let at = engine.codesCheckedAt, engine.codes != .checking {
                    (Text("· ") + Text(at, style: .relative) + Text(" ago")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let text = engine.codesText {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                        withAnimation(.plugd) { copied = true }
                        // Back to "Copy" after 2 seconds.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation(.plugd) { copied = false } }
                    } label: {
                        if copied { Label("Copied", systemImage: "checkmark") } else { Text("Copy") }
                    }
                    .help("Copy the codes, their meanings and the saved readings as text.")
                }
                if hasCodes {
                    Button("Clear…") { confirmClear = true }
                        .disabled(!engine.canUseAdapter)
                        .help("Erase the engine's codes and turn the check engine light off.")
                }
                Button(L(engine.codes == .checking ? "Checking…" : "Check")) { Task { await engine.checkCodes() } }
                    .disabled(!engine.canUseAdapter)
            }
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
            if let hint {
                Text(LocalizedStringKey(hint)).font(.caption).foregroundStyle(.secondary)
            }
            switch engine.codes {
            case .checking:
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Talking to the car…").font(.caption) }
            case .failed(let message):
                Text(LocalizedStringKey(message)).font(.caption).foregroundStyle(.orange)
            case .ok(let stored, let pending) where !(stored.isEmpty && pending.isEmpty):
                VStack(spacing: 6) {
                    ForEach(stored, id: \.self) { row($0, "Stored") }
                    ForEach(pending.filter { !stored.contains($0) }, id: \.self) { row($0, "Pending") }
                }
                if let freeze = engine.freeze { FreezeView(freeze: freeze) }
                // History and Ford meanings follow FORScan's last car, which may not be the car plugged in now.
                if let car = engine.codesCar {
                    Text(String(format: L("History and Ford meanings are for %@, the last car FORScan connected to."), car))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Text("Other modules (ABS, body, steering) need FORScan.").font(.caption2).foregroundStyle(.secondary)
            default:
                EmptyView()
            }
            if !engine.codeHistory.isEmpty, case .ok = engine.codes {
                Button("Forget Code History…") { confirmForget = true }
                    .buttonStyle(.link).font(.caption2)
                    .alert("Forget the code history?", isPresented: $confirmForget) {
                        Button("Forget", role: .destructive) { engine.codeHistory = [:] }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Plugd forgets which codes it read before, for every car. This does not change anything in the car.")
                    }
            }
            if let ready = engine.readiness, case .ok = engine.codes {
                let total = ready.done.count + ready.waiting.count
                VStack(alignment: .leading, spacing: 3) {
                    Label(String(format: L("Self-checks: %lld of %lld finished"), ready.done.count, total),
                          systemImage: ready.waiting.isEmpty ? "checkmark.circle" : "clock")
                        .font(.caption.weight(.medium))
                    if !ready.waiting.isEmpty {
                        Text(L("Still waiting:") + " " + ready.waiting.map(L).joined(separator: L(", ")))
                            .font(.caption).foregroundStyle(.secondary)
                        Text("The car finishes these by itself over a few days of driving. An inspection can fail until then.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private var hasCodes: Bool {
        if case .ok(let s, let p) = engine.codes { return !(s.isEmpty && p.isEmpty) }
        return false
    }

    private var summary: String? {
        if case .ok(let s, let p) = engine.codes { return s.isEmpty && p.isEmpty ? L("No codes") : String(format: L("%lld found"), s.count + p.filter { !s.contains($0) }.count) }
        return nil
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
        HStack(spacing: 10) {
            Text(code).font(.system(.body, design: .monospaced).weight(.semibold))
            Text(LocalizedStringKey(kind)).font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                .background((kind == "Stored" ? Color.orange : Color.secondary).opacity(0.18), in: Capsule())
            VStack(alignment: .leading, spacing: 1) {
                Text(meaning(code)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if let seen = seen(code) { Text(seen).font(.caption2).foregroundStyle(.secondary) }
            }
            Spacer()
            Link("Look up", destination: URL(string: "https://www.google.com/search?q=\(code)+OBD2")!).font(.caption)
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
            Text("What the engine was doing when \(freeze.code) was set").font(.caption.weight(.medium))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), alignment: .leading)], alignment: .leading, spacing: 4) {
                ForEach(ELM.pids.filter { freeze.values[$0.id] != nil }, id: \.id) { pid in
                    HStack(spacing: 4) {
                        Text(LocalizedStringKey(pid.name)).foregroundStyle(.secondary)
                        // The marks keep "40 %" in that order when the page is Arabic.
                        Text(verbatim: "\u{200E}\(pid.format(freeze.values[pid.id] ?? 0)) \(pid.unit)\u{200E}").monospacedDigit()
                    }
                    .font(.caption)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}

/// The folder FORScan sees as drive O:: license keys, profiles and As-Built backups in one place.
struct FilesCard: View {
    @EnvironmentObject var engine: Engine
    @State private var showBackupHelp = false
    @State private var comparing = false
    @State private var compareFirst: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label("Files for FORScan", systemImage: "folder").font(.body.weight(.medium))
                Spacer()
                Text(String(format: L("Files: %lld"), engine.files.count) + " · " + String(format: L("Backups: %lld"), engine.backups.count))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text("Drop files anywhere on this window, or use Add Files.")
                .font(.caption).foregroundStyle(.secondary)
            if !engine.files.isEmpty {
                VStack(spacing: 2) {
                    ForEach(engine.files, id: \.self) { url in
                        Button { engine.reveal(url) } label: {
                            HStack(spacing: 8) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 16, height: 16)
                                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                if Engine.isBackup(url) {
                                    Text("Backup").font(.caption2).padding(.horizontal, 6).padding(.vertical, 1)
                                        .background(Color.green.opacity(0.18), in: Capsule())
                                }
                                if let car = engine.backupCars[url.lastPathComponent] {
                                    Text(car).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text(modified(url)).font(.caption).foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                        .help("Show in Finder")
                        .contextMenu {
                            if Engine.isBackup(url), engine.backups.count > 1 {
                                Button("Compare with…") { compareFirst = url; comparing = true }
                            }
                        }
                    }
                }
            }
            if engine.backups.isEmpty {
                Label("No As-Built backup yet. Save one before you change any setting.", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Button("Add Files…") { engine.pickFiles() }
                Button("Open Folder") { engine.openFilesFolder() }
                if engine.backups.count > 1 {
                    Button("Compare Backups…") { compareFirst = nil; comparing = true }
                }
                Spacer()
                Button("How to back up") { showBackupHelp = true }
                    .buttonStyle(.link)
                    .popover(isPresented: $showBackupHelp, arrowEdge: .bottom) { BackupHelp().frame(width: 320).padding(16) }
            }
            .controlSize(.small)
        }
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        .sheet(isPresented: $comparing) { CompareSheet(backups: engine.backups, cars: engine.backupCars, first: compareFirst) }
    }

    private func modified(_ url: URL) -> String {
        let d = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        return d.formatted(date: .abbreviated, time: .omitted)
    }
}

struct BackupHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Save an As-Built backup").font(.headline)
            Text("1. Open FORScan and connect to the car.")
            Text("2. Go to Configuration and programming, pick the module you will change (for example BCM), and start its As-Built format.")
            Text("3. In the As-Built editor, click Save and choose drive O:.")
            Text("The backup then shows up here. To undo a change, load it the same way and write it back.")
                .foregroundStyle(.secondary)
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
            Label("No As-Built backup yet. Save one before you change any setting.", systemImage: "exclamationmark.triangle.fill")
                .font(.headline).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            BackupHelp()
            if engine.adapter?.lowBattery == true {
                Label("Car battery is low. Put a charger on before you change any settings.", systemImage: "bolt.fill")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Don't Remind Me Again") {
                    UserDefaults.standard.set(false, forKey: "remindBackup")
                    open()
                }
                Spacer()
                Button("Cancel") { engine.prompt = nil }.keyboardShortcut(.cancelAction)
                Button("Open FORScan") { open() }.keyboardShortcut(.defaultAction)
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

/// Bone on dark, espresso on light: the brand colors from the icon.
struct BrandButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let bone = Color(red: 0.929, green: 0.910, blue: 0.863), espresso = Color(red: 0.227, green: 0.149, blue: 0.094)
        return configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .foregroundStyle(scheme == .dark ? espresso : bone)
            .background(scheme == .dark ? bone : espresso, in: RoundedRectangle(cornerRadius: 9))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.press, value: configuration.isPressed)
            .animation(.plugd, value: enabled)
    }
}

/// Home's tiles: a small dip while pressed, a little brighter under the pointer.
struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Tile(configuration: configuration) }

    private struct Tile: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .brightness(hovering ? 0.04 : 0)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.press, value: configuration.isPressed)
                .animation(.press, value: hovering)
                .onHover { hovering = $0 }
        }
    }
}

/// Every movement in the window uses these, so it all feels like one app. With Reduce Motion on, changes are instant.
extension Animation {
    private static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Things that appear, go away or change: fast at first, then settles.
    static var plugd: Animation? { still ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.25) }
    /// A press or a hover.
    static var press: Animation? { still ? nil : .easeOut(duration: 0.12) }
}

extension AnyTransition {
    /// Welcome and What's New: pages slide the way you go.
    static func page(forward: Bool) -> AnyTransition {
        .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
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
                .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                Text(text).font(.caption).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 260)
            .padding(8)
            .background(.background, in: RoundedRectangle(cornerRadius: 6))
            HStack {
                Spacer()
                Button("Decline") { engine.answerEula(false) }
                Button("I Accept") { engine.answerEula(true) }.buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
