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
    /// The language and region with 0-9 digits, like every other number in Plugd.
    static let westernDigits: Locale = {
        // Plugd's own language, which may not be the Mac's, with the Mac's region.
        var parts = Locale.components(fromIdentifier: Locale.current.identifier)
        let own = Locale.components(fromIdentifier: Bundle.main.preferredLocalizations.first ?? "en")
        for k in [NSLocale.Key.languageCode, .scriptCode] { parts[k.rawValue] = own[k.rawValue] }
        parts["numbers"] = "latn"
        return Locale(identifier: Locale.identifier(fromComponents: parts))
    }()
    static let english = Locale(identifier: "en_US_POSIX")
    /// "12.6 V" from the adapter, with the comma or point of the owner's country.
    static func volts(_ v: String) -> String { v.replacingOccurrences(of: ".", with: westernDigits.decimalSeparator ?? ".") }
    static let engineSymbol = symbol("engine.combustion", or: "wrench.and.screwdriver")
    static let gaugeSymbol = symbol("gauge.open.with.lines.needle.33percent", or: "speedometer")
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
            var fails = DTC.selfTest() + Mod.selfTest() + Units.selfTest() + Engine.redactSelfTest() + ELM.liveSelfTest() + Engine.portSelfTest() + Engine.driverSelfTest() + DTC.meaningSelfTest() + Engine.reportSelfTest() + ELM.wifiSelfTest() + ELM.wakeSelfTest() + ELM.baudOrderSelfTest() + ELM.memoSelfTest() + ELM.bluetoothSelfTest() + Relay.selfTest() + Engine.relaySelfTest() + Engine.fetchPageSelfTest() + Blocked.selfTest() + DashboardTests.selfTest() + Updater.notesSelfTest() + WhatsNew.selfTest() + Engine.wineAssetSelfTest() + Engine.carInfoSelfTest() + Engine.payloadSelfTest() + Engine.sendingSelfTest() + Engine.lastCrashSelfTest() + Engine.sessionCarSelfTest() + Engine.setupFailureSelfTest() + Engine.shownSelfTest() + Trail.selfTest() + FloatPlace.selfTest() + Engine.removeSelfTest() + Engine.historySelfTest() + Engine.eventsSelfTest() + Engine.downloadSelfTest() + Engine.portHeldSelfTest() + AsBuilt.selfTest() + Engine.carsSelfTest()
            if !Engine.remindBackup(backups: 0, on: true, reminded: false) || Engine.remindBackup(backups: 1, on: true, reminded: false)
                || Engine.remindBackup(backups: 0, on: false, reminded: false) || Engine.remindBackup(backups: 0, on: true, reminded: true) { fails.append("remindBackup") }
            if !Engine.remindCompare(backups: 1, on: true, found: false, asking: false) || Engine.remindCompare(backups: 0, on: true, found: false, asking: false)
                || Engine.remindCompare(backups: 1, on: false, found: false, asking: false) || Engine.remindCompare(backups: 1, on: true, found: true, asking: false)
                || Engine.remindCompare(backups: 1, on: true, found: false, asking: true) { fails.append("remindCompare") }
            if ELM.baudOrder(remembered: nil) != [38400, 115200, 38400, 9600, 230400, 2_000_000, 500_000] { fails.append("baudOrder default") }
            if ELM.baudOrder(remembered: 9600) != [9600, 38400, 9600, 115200, 230400, 2_000_000, 500_000] { fails.append("baudOrder remembered") }
            if ELM.baudOrder(remembered: 1234) != ELM.baudOrder(remembered: nil) { fails.append("baudOrder unknown speed") }
            if Engine.setupVersion("FORScanSetup2.3.71.release.exe") != "2.3.71" { fails.append("setupVersion") }
            if !Engine.older("2.3.9", "2.3.71") || Engine.older("2.3.71", "2.3.71") { fails.append("older") }
            let log = "2026-10-22 12:40:00.000 [Ford Vehicle] Ford Focus 1.0L 2018 ( 2018 MY ), VIN: 1FA*********11111\r\n"
                + "2026-10-22 12:42:20.677 [Ford Vehicle] Ford Mondeo EVOS EcoBoost 2.0L 2023 ( 2021 MY ), VIN: 1FA*********23456\r\n"
                + "2026-10-22 12:42:21.000 [GUI Main Window] Connected\r\n"
            if Engine.carLabel(log: log) != "Ford Mondeo · VIN …23456" { fails.append("carLabel \(Engine.carLabel(log: log) ?? "nil")") }
            if Engine.carLabel(log: "no car here\n") != nil { fails.append("carLabel without a car") }
            if Engine.csv([0x0C, 0x05], [Engine.csvRow(1.5, [1726, nil], commas: false)], commas: false) != "\u{FEFF}Seconds,\"Engine speed (rpm)\",\"Coolant (°C)\"\n1.5,1726.0,\n" { fails.append("csv") }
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
                    HomePage(page: .constant(.home))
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
                print("SENT problem=\(problem) worked=\(worked)")
                exit(problem == .ok && worked == .ok ? 0 : 1)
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
            if let n = e.notes.last { print("NOTICE=" + n.title.prefix(40)) }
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
        .defaultSize(width: 1040, height: 700)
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
        CommandGroup(before: .sidebar) {
            Button("Show or Hide Sidebar") { Go.sidebar.send() }.keyboardShortcut("s", modifiers: [.command, .control])
            Divider()
            ForEach(Array(Page.allCases.enumerated()), id: \.element) { i, p in
                Button(LocalizedStringKey(p.title)) { Go.page(p).send() }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
            }
            Divider()
            Button("Back") { Go.back.send() }.keyboardShortcut("[")
            Button("Forward") { Go.forward.send() }.keyboardShortcut("]")
            Divider()
        }
        CommandMenu("Car") { CarMenu(engine: engine) }
        CommandGroup(replacing: .help) {
            Button("How to Use Plugd") { Go.page(.guide).send() }.keyboardShortcut("?")
            Link("Which adapter do I need?", destination: Links.adapters)
            ReportButton(engine: engine)
            ReportButton(engine: engine, idea: true)
            Divider()
            Link("FORScan Website", destination: URL(string: "https://forscan.org")!)
        }
    }

    static func showAbout() {
        let text = [L("FORScan and engine codes on your Mac"), L("Open source, GPL-3.0 license"), "github.com/lncch/Plugd", "", "Wine (LGPL), innoextract (zlib)"].joined(separator: "\n")
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let credits = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: para,
        ])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct CarMenu: View {
    @ObservedObject var engine: Engine

    var body: some View {
        Button("Check Engine Codes") { Go.page(.codes).send(); Task { await engine.checkCodes() } }
            .keyboardShortcut("r").disabled(!engine.usable || !engine.canUseAdapter)
        Group {
            if engine.running { Button("Quit FORScan") { Task { await engine.quitForscan() } } } else { Button("Open FORScan") { engine.openForscanOrRemind() } }
        }
        .keyboardShortcut("o").disabled(!engine.ready || engine.busy || !engine.running && engine.serialBusy && engine.liveTask == nil)
        Divider()
        Button("Add Files…") { engine.pickFiles() }.disabled(!engine.ready)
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
        var body: some View {
            Go.openWindow = { openWindow(id: "main") }
            return SettingsButton.button { openWindow(id: "main") }
        }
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

/// The Help menu's "Report a Problem…" and "Suggest a Feature…": opens the window first, since only the window shows the form (menu-bar mode).
struct ReportButton: View {
    let engine: Engine
    var idea = false

    var body: some View {
        if #available(macOS 13, *), OS.modern {
            Reopening(engine: engine, idea: idea)
        } else {
            Self.button(engine, idea: idea) { NSApp.windows.first { $0.frame.width > 300 }?.makeKeyAndOrderFront(nil) }
        }
    }

    @available(macOS 13, *)
    private struct Reopening: View {
        let engine: Engine
        let idea: Bool
        @Environment(\.openWindow) private var openWindow
        var body: some View { ReportButton.button(engine, idea: idea) { openWindow(id: "main") } }
    }

    static func button(_ engine: Engine, idea: Bool, showWindow: @escaping () -> Void) -> some View {
        Button(idea ? "Suggest a Feature…" : "Report a Problem…") {
            showWindow()
            NSApp.activate(ignoringOtherApps: true)
            engine.prompt = idea ? .idea : .report("")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// With the menu bar item on, closing the window leaves Plugd running there.
    func applicationWillTerminate(_ notification: Notification) {
        Engine.active?.stopRecording(reveal: false)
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
    @State private var trail = Trail(Page(rawValue: ProcessInfo.processInfo.environment["PLUGD_PAGE"] ?? "") ?? .home)
    @AppStorage("sidebarHidden") private var sidebarSaved = false
    /// What is drawn; a saved setting changes without an animation.
    @State private var sidebarHidden = UserDefaults.standard.bool(forKey: "sidebarHidden")
    /// The window has no room for the sidebar: only its icons stay, and it opens over the page.
    @State private var tight = false
    @State private var peeking = false
    /// The pointer rests on the strip of icons.
    @State private var hovered = false
    @State private var hovering: Task<Void, Never>?
    @State private var editingCar = ProcessInfo.processInfo.environment["PLUGD_EDITCAR"] != nil   // for screenshots
    @State private var helping = false
    @State private var dropTargeted = false
    @Namespace private var marked

    var body: some View {
        GeometryReader { geo in
            window.frame(width: geo.size.width, height: geo.size.height)
                .onAppear { tight = geo.size.width < 860 }
                .onChange(of: geo.size.width < 860) { now in withAnimation(.plugd) { tight = now; peeking = false } }
        }
        .ignoresSafeArea(.container, edges: .top)   // no title bar: the page starts at the top
        .frame(minWidth: 720, minHeight: 580)
    }

    private var window: some View {
        Group {
            if page == .settings && !engine.usable {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        SettingsPage()
                        Button("Done") { page = .home }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
                    }
                    .frame(maxWidth: 600).padding(.horizontal, 48).padding(.vertical, Theme.bar)
                }
                .frame(maxWidth: .infinity)
            } else if !seenWelcome {
                // Someone who just installed doesn't need What's New on top of the welcome.
                WelcomeView { seenWelcome = true; whatsNewSeen = Updater.current }
            } else if !engine.usable {
                SetupPanel()
            } else {
                main
            }
        }
        .animation(.plugd, value: engine.look)
        .animation(.plugd, value: seenWelcome)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { if !engine.usable || !seenWelcome { helpMenu.fixedSize().padding(12) } }
        // Not at the top: the page's buttons are there.
        .overlay(alignment: .bottomTrailing) {
            NoteStack(star: engine.usable && seenWelcome).padding(12)
        }
        .themed()
        .background(WindowSetup())
        .onReceive(NotificationCenter.default.publisher(for: .showSettings)) { _ in page = .settings }
        .onChange(of: engine.native) { _ in if !engine.usable { page = .home } }   // Set Up is there
        // Wine warms up once the window is showing a set-up Plugd, and stops with Plugd.
        .task(id: engine.ready) { engine.warmWine() }
        .onChange(of: page) { new in
            if let new { trail.visit(new) }
            withAnimation(.plugd) { peeking = false }
            if new != .dashboard { Task { await engine.stopLive() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: Go.name)) { Go.waiting = nil; go($0.object as? Go) }
        .onAppear { if let to = Go.waiting { Go.waiting = nil; go(to) } }
        // Files can be dropped anywhere on the window once FORScan is set up.
        .onDrop(of: [.fileURL], isTargeted: Binding(get: { dropTargeted }, set: { dropTargeted = $0 && engine.ready })) { providers in
            guard engine.ready else { return false }
            Self.fileURLs(providers) { engine.addFiles($0) }
            return true
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .background(Theme.canvas.opacity(0.8))
                    .overlay(Text("Drop to give FORScan these files (drive O:)").font(.ui(13, .medium)).padding(.horizontal, 14).padding(.vertical, 10).boxed())
                    .padding(8)
                    .transition(.opacity)
            }
        }
        .animation(.plugd, value: dropTargeted)
        .sheet(isPresented: Binding(get: { engine.eulaText != nil }, set: { _ in })) {
            EulaSheet(text: engine.eulaText ?? "").themed(sheet: true)
        }
        .modifier(PromptHost(engine: engine))
    }

    private func go(_ to: Go?) {
        guard engine.usable, seenWelcome else { return }
        switch to {
        case .page(let p): page = p
        case .back: page = trail.back()
        case .forward: page = trail.forward()
        case .sidebar:
            withAnimation(.plugd) {
                if tight { peeking = !peeking && !hovered } else { sidebarHidden.toggle() }
                pointerMustLeave()
            }
            sidebarSaved = sidebarHidden
        case nil: break
        }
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
            Color.clear.frame(width: (pinned ? Self.sideOpen : Self.sideSlim) + 1)
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .leading) {
            ZStack(alignment: .leading) {
                if peeking {
                    Color.black.opacity(0.25).contentShape(Rectangle()).onTapGesture { withAnimation(.plugd) { peeking = false } }
                        .transition(.opacity).accessibilityHidden(true)
                        .background(Button("") { withAnimation(.plugd) { peeking = false } }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true))
                }
                sidebar
            }
        }
        .environment(\.sidebarHidden, !pinned)
        .onAppear {
            guard whatsNewSeen != Updater.current else { return }
            if Updater.current == WhatsNew.version, WhatsNew.pages(seen: whatsNewSeen).isEmpty { whatsNewSeen = Updater.current } else { showWhatsNew = !Updater.currentNotes.isEmpty }
        }
        .sheet(isPresented: $showWhatsNew, onDismiss: { whatsNewSeen = Updater.current }) {
            WhatsNewSheet(notes: Updater.currentNotes, seen: whatsNewSeen) { showWhatsNew = false }.themed(sheet: true)
        }
    }

    private static let sideOpen: CGFloat = 236, sideSlim: CGFloat = 58
    /// The whole sidebar stands beside the page. Otherwise a strip of its icons does, and it opens over the page.
    private var pinned: Bool { !sidebarHidden && !tight }
    private var slim: Bool { !pinned && !hovered && !peeking && !editingCar && !helping }

    /// One view, wide or slim: the icons stay where they are and the words come out beside them.
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            CarRow(editing: $editingCar).frame(width: (slim ? Self.sideSlim : Self.sideOpen) - 20, alignment: .leading).clipped().opacity(slim ? 0 : 1).overlay {
                Text(verbatim: String(engine.car.title.prefix(1))).font(.ui(12, .semibold)).frame(width: 24, height: 24)
                    .background(Theme.marked, in: RoundedRectangle(cornerRadius: 7)).opacity(slim ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
            }
            .padding(.bottom, 8)
            Button { pick(.home) } label: {
                Ladder(stops: engine.connection.stops).equatable().frame(width: Self.sideOpen - 44, alignment: .leading)
                    .frame(width: (slim ? Self.sideSlim : Self.sideOpen) - 44, alignment: .leading).clipped().padding(12).boxed()
            }
            .buttonStyle(BoxButtonStyle()).padding(.bottom, 12)
            ForEach([Page.home, .codes, .dashboard, .history, .files, .changes]) { item($0) }
            Spacer(minLength: 12)
            ForEach([Page.guide, .settings]) { item($0) }
            HStack(spacing: 2) {
                if !slim {
                    Button { showWhatsNew = true } label: { Text("Plugd \(Updater.current)").font(.ui(12)).padding(.horizontal, 6).frame(height: 28) }
                        .buttonStyle(RowButtonStyle(quiet: Theme.dim)).fixedSize().padding(.leading, -6)
                        .disabled(Updater.currentNotes.isEmpty).help("What's New")
                    Spacer(minLength: 0)
                    if let donate = Links.donate {
                        Button { NSWorkspace.shared.open(donate) } label: { small("heart") }
                            .buttonStyle(RowButtonStyle(quiet: Theme.dim)).help("Support Plugd").accessibilityLabel("Support Plugd")
                    }
                    Button { engine.prompt = .idea } label: { small("lightbulb") }
                        .buttonStyle(RowButtonStyle(quiet: Theme.dim)).help("Suggest a Feature…").accessibilityLabel("Suggest a Feature…")
                }
                helpMenu.fixedSize()
            }
            .frame(maxWidth: .infinity).padding(.leading, slim ? 0 : 10).padding(.top, 6)
        }
        .padding(.horizontal, 10).padding(.bottom, 10)
        .contentShape(Rectangle())
        .onHover { if $0 { pointerCame() } }   // not from the window's own buttons above it
        .padding(.top, Theme.bar)
        .frame(width: slim ? Self.sideSlim : Self.sideOpen, alignment: .leading).frame(maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { if !slim { SidebarButton().padding(.top, 12).padding(.trailing, 10).transition(.opacity) } }
        .animation(.plugd, value: page)
        .background(Theme.side.padding(.top, slim ? Theme.bar : 0))
        .clipped()
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.line).frame(width: 1).offset(x: Settings.arabic ? -1 : 1).padding(.top, slim ? Theme.bar : 0) }
        .background(Theme.side.shadow(color: .black.opacity(0.14), radius: 16).opacity(pinned || slim ? 0 : 1))
        .animation(.plugd, value: slim)
    }

    /// Opens after a short rest on the strip, so a pointer on its way to somewhere else changes nothing, and stays open
    /// while the pointer is on it. That is read from the window: `onHover` can say "left" while the sidebar is still growing.
    private func pointerCame() {
        guard slim, hovering == nil, let w = Self.windowUnderPointer else { return }
        hovering = Task {
            try? await Task.sleep(nanoseconds: 90_000_000)
            if !Task.isCancelled, Self.pointer(in: w, Self.sideSlim) {
                hovered = true
                await Self.pointerLeaves(w)
            }
            guard !Task.isCancelled else { return }
            (hovered, hovering) = (false, nil)
        }
    }

    /// Hide was clicked with the pointer on the sidebar: it stays hidden until the pointer has left and come back.
    private func pointerMustLeave() {
        hovering?.cancel()
        (hovered, hovering) = (false, nil)
        guard let w = Self.windowUnderPointer, Self.pointer(in: w, Self.sideOpen) else { return }
        hovering = Task {
            await Self.pointerLeaves(w)
            if !Task.isCancelled { hovering = nil }
        }
    }

    private static var windowUnderPointer: NSWindow? {
        NSApp.window(withWindowNumber: NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0))
    }

    private static func pointer(in w: NSWindow, _ width: CGFloat) -> Bool {
        let p = w.mouseLocationOutsideOfEventStream, x = Settings.arabic ? w.frame.width - p.x : p.x
        return x >= 0 && x <= width && p.y >= 0 && p.y <= w.frame.height
    }

    /// An open menu, like the one behind "?", keeps the sidebar open under it.
    private static func pointerLeaves(_ w: NSWindow) async {
        while !Task.isCancelled, w.isVisible, pointer(in: w, sideOpen) || RunLoop.main.currentMode == .eventTracking {
            try? await Task.sleep(nanoseconds: 120_000_000)
        }
    }

    /// Also when the page is already open: the sidebar over it goes away.
    private func pick(_ p: Page) {
        page = p
        withAnimation(.plugd) { peeking = false }
    }

    private func item(_ p: Page) -> some View {
        let selected = p == page
        return Button { pick(p) } label: {
            HStack(spacing: 10) {
                Image(systemName: p.icon).font(.system(size: 14)).foregroundStyle(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.foreground)).frame(width: 18)
                Text(LocalizedStringKey(p.title)).font(.ui(13, selected ? .medium : .regular)).fixedSize().opacity(slim ? 0 : 1)
                Spacer(minLength: 0)
                if !slim, p == .codes, case .ok(let s, let c) = engine.codes, case let n = CodeRow.found(s, c).count, n > 0 {
                    Text(verbatim: "\(n)").font(.ui(12).monospacedDigit()).foregroundStyle(Theme.warn).transition(.opacity)
                }
            }
            .padding(.horizontal, 10).frame(width: (slim ? Self.sideSlim : Self.sideOpen) - 20, height: 32, alignment: .leading).clipped()
            .overlay(alignment: .topTrailing) {
                if slim, p == .codes, case .ok(let s, let c) = engine.codes, !CodeRow.found(s, c).isEmpty { Circle().fill(Theme.warn).frame(width: 6, height: 6).padding(5) }
            }
        }
        .buttonStyle(RowButtonStyle(selected: selected, quiet: Theme.soft, glide: marked))
        .accessibilityLabel(LocalizedStringKey(p.title)).accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(Text(verbatim: { if p == .codes, case .ok(let s, let c) = engine.codes, !CodeRow.found(s, c).isEmpty { return "\(CodeRow.found(s, c).count)" } else { return "" } }()))
    }

    private func small(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 13)).frame(width: 28, height: 28)
    }

    private var detail: some View {
        let current = page ?? .home
        // The new page fades in and starts at its top; the old one goes at once, so a click always feels instant.
        return GeometryReader { geo in
            ZStack {
                Group {
                    switch current {
                    case .home: HomePage(page: $page)
                    case .dashboard: DashboardPage()
                    case .codes: CodesCard()
                    case .history: HistoryPage()
                    case .changes: ChangesPage()
                    case .files: FilesCard()
                    case .guide: PageFrame(.guide, most: 920) { GuidePage() }
                    case .settings: PageFrame(.settings, narrow: true) { SettingsPage() }
                    }
                }
                .id(current)
                .transition(.asymmetric(insertion: .opacity.animation(.plugd), removal: .gone))
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .environment(\.room, Room(double: geo.size.width >= 1120, beside: geo.size.width >= 860, short: geo.size.height < 720))
        }
        .animation(.plugd, value: current)
        .clipped()
        .navigationTitle(LocalizedStringKey(current.title))
    }

    @ViewBuilder private var helpMenu: some View {
        if engine.usable || !seenWelcome {   // How to use is in the sidebar, and the page itself says which adapter to get
            Button { engine.prompt = .report("") } label: { small("exclamationmark.bubble") }
                .buttonStyle(RowButtonStyle(quiet: Theme.dim)).help("Report a Problem…").accessibilityLabel("Report a Problem…")
        } else {
            Button { helping = true } label: { small("questionmark.circle") }
                .buttonStyle(RowButtonStyle(quiet: helping ? Theme.ink : Theme.dim))
                .list($helping, trailing: true, [
                    Choice(text: L("Show Welcome"), icon: Page.guide.icon) { seenWelcome = false },
                    Choice(text: L("Which adapter do I need?"), icon: "cable.connector") { NSWorkspace.shared.open(Links.adapters) },
                    Choice(text: L("Report a Problem…"), icon: "exclamationmark.bubble") { engine.prompt = .report("") },
                ])
                .help("Help").accessibilityLabel("Help")
        }
    }
}

enum Page: String, CaseIterable, Identifiable {
    case home, codes, dashboard, history, files, changes, guide, settings   // also the order of ⌘1 to ⌘8
    var id: Self { self }

    var title: String {
        switch self {
        case .home: "My car"
        case .dashboard: "Live readings"
        case .codes: "Engine codes"
        case .history: "History"
        case .files: "Files & backups"
        case .changes: "My changes"
        case .guide: "How to use"
        case .settings: "Settings"
        }
    }

    var icon: String {
        switch self {
        case .home: "car"
        case .dashboard: OS.gaugeSymbol
        case .codes: OS.engineSymbol
        case .history: "clock.arrow.circlepath"
        case .files: "folder"
        case .changes: "checklist"
        case .guide: "book"
        case .settings: "slider.horizontal.3"
        }
    }
}

/// Every page: its name, its buttons and Open FORScan stay at the top while the rest scrolls.
struct PageFrame<Actions: View, Content: View>: View {
    @EnvironmentObject var engine: Engine
    @Environment(\.sidebarHidden) private var sidebarHidden
    let page: Page
    let narrow: Bool
    /// How wide the page may get.
    let most: CGFloat
    let actions: Actions
    let content: Content
    /// A list that stays beside the page while the page scrolls.
    private var aside: AnyView?

    func beside(_ view: AnyView?) -> PageFrame { var p = self; p.aside = view; return p }

    init(_ page: Page, narrow: Bool = false, most: CGFloat = 1040, @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content) {
        (self.page, self.narrow, self.most, self.actions, self.content) = (page, narrow, most, actions(), content())
    }

    /// These pages need the adapter, which FORScan has while it is open.
    private var paused: Bool { engine.running && engine.liveTask == nil && (page == .codes || page == .dashboard) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if sidebarHidden { SidebarButton().padding(.trailing, 6) }
                Text(LocalizedStringKey(page.title)).font(.ui(13, .semibold)).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 16)
                HStack(spacing: 4) { actions }.fixedSize()
                ForscanButton(main: page == .home && (engine.stage == .ready || engine.stage == .busy)).fixedSize()
            }
            .buttonStyle(BarButtonStyle())
            .padding(.leading, 36).padding(.trailing, 12).frame(height: Theme.bar)
            Line()
            if paused {
                HStack(spacing: 8) {
                    Image(systemName: "pause.fill").font(.system(size: 10)).foregroundStyle(Theme.dim)
                    Text("Paused while FORScan is open").foregroundStyle(Theme.soft)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 28).frame(height: 36).background(Theme.panel, ignoresSafeAreaEdges: [])
                .overlay(alignment: .bottom) { Line() }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            HStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) { content }
                        .font(.ui(15))   // pages read larger than the sidebar, the buttons and the sheets
                        .padding(.horizontal, 36).padding(.top, 34).padding(.bottom, 32)
                        .frame(maxWidth: narrow ? 760 : most, alignment: .leading).frame(maxWidth: .infinity)
                }
                aside
            }
        }
        .animation(.plugd, value: paused)
    }
}

extension PageFrame where Actions == EmptyView {
    init(_ page: Page, narrow: Bool = false, most: CGFloat = 1040, @ViewBuilder content: () -> Content) { self.init(page, narrow: narrow, most: most, actions: { EmptyView() }, content: content) }
}

/// Always in the same place: opens FORScan, or quits it.
struct ForscanButton: View {
    @EnvironmentObject var engine: Engine
    /// The filled button: FORScan is the next step on this page.
    let main: Bool

    var body: some View {
        if engine.running {
            Button { Task { await engine.quitForscan() } } label: { BarLabel("Quit FORScan", icon: "xmark") }.disabled(engine.busy)
        } else {
            Group {
                if !engine.ready { Button { withAnimation(.plugd) { engine.withoutForscan = false } } label: { BarLabel("Set Up FORScan", icon: "arrow.down.circle") } }
                else if main { Button("Open FORScan") { open() }.buttonStyle(BrandButtonStyle()) }
                else { Button { open() } label: { BarLabel("Open FORScan", icon: "arrow.up.right") } }
            }
            .disabled(engine.busy || engine.serialBusy && engine.liveTask == nil)
        }
    }

    private func open() { engine.openForscanOrRemind() }
}

/// The car at the top of the sidebar. A click shows the other cars, and the name to change.
struct CarRow: View {
    @EnvironmentObject var engine: Engine
    @Binding var editing: Bool

    var body: some View {
        Button { editing = true } label: {
            HStack(spacing: 6) {
                Text(verbatim: engine.car.title).font(.ui(14, .semibold)).lineLimit(1)
                if let year = engine.car.year { Text(verbatim: year).foregroundStyle(Theme.dim).fixedSize() }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, 10).frame(height: 32)
        }
        .buttonStyle(RowButtonStyle())
        .float($editing) { CarEditor { editing = false }.environmentObject(engine) }
        .help("Switch car").accessibilityLabel(Text("Switch car") + Text(verbatim: ": \(engine.car.title)"))
    }
}

/// The cars Plugd knows, and the name of the current one.
struct CarEditor: View {
    @EnvironmentObject var engine: Engine
    let close: () -> Void
    @State private var name = ""
    @State private var adding = false

    var body: some View {
        if adding { AddCar(close: close) { adding = false } } else { editor }
    }

    private var editor: some View {
        let car = engine.car
        return VStack(alignment: .leading, spacing: 12) {
            if engine.cars.count > 1 {
                VStack(spacing: 2) {
                    ForEach(engine.cars) { c in
                        Button { engine.carID = c.id } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: c.title).font(.ui(13, c.id == car.id ? .medium : .regular)).lineLimit(1)
                                if let d = c.detail(among: engine.cars) { Text(verbatim: d).foregroundStyle(Theme.dim).fixedSize() }
                                Spacer(minLength: 8)
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).opacity(c.id == car.id ? 1 : 0)
                            }
                            .padding(.horizontal, 8).frame(height: 32)
                        }
                        .buttonStyle(RowButtonStyle())
                        .contextMenu { Button("Remove This Car") { close(); engine.remove(c) } }
                        .accessibilityAddTraits(c.id == car.id ? .isSelected : [])
                    }
                }
                .padding(.horizontal, -8)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(.ui(12)).foregroundStyle(Theme.soft)
                TextField(car.model.isEmpty ? L("Name, for example Ford Focus") : car.model, text: $name)
                    .field().onSubmit(close)
                    .onChange(of: name) { new in
                        let n = new.trimmingCharacters(in: .whitespaces)
                        if n != (engine.car.name ?? "") { engine.edit { $0.name = n.isEmpty ? nil : n } }
                    }
                    .accessibilityLabel("Name")
            }
            if car.id.isEmpty {
                Text("Plugd fills in the model after FORScan connects").font(.ui(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 18) {
                Button("Add a Car") { adding = true }
                if !car.id.isEmpty { Button("Remove This Car") { close(); engine.remove(car) } }
            }
            .buttonStyle(TextButtonStyle()).font(.ui(12))
        }
        .padding(12).frame(width: 216)   // as wide as the sidebar's own rows, so the page beside it stays readable
        .onAppear { name = car.name ?? "" }
        .onChange(of: engine.carID) { _ in name = engine.car.name ?? "" }
    }
}

/// A car FORScan has not connected to.
private struct AddCar: View {
    @EnvironmentObject var engine: Engine
    let close: () -> Void, back: () -> Void
    @State private var name = ""
    @State private var model = ""
    @State private var year = ""
    @FocusState private var inName: Bool

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ready: Bool { !trimmed(name).isEmpty || !trimmed(model).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field("Name", "", $name).focused($inName)
            field("Model", "Ford F-150", $model)
            field("Year", "2018", $year).onChange(of: year) { new in
                let digits = new.compactMap(\.wholeNumberValue).prefix(4).map(String.init).joined()   // Arabic digits too
                if digits != new { year = digits }
            }
            HStack(spacing: 8) {
                Button("Cancel", action: back).buttonStyle(TextButtonStyle()).font(.ui(13))
                Spacer(minLength: 0)
                Button("Add", action: add).buttonStyle(BrandButtonStyle()).disabled(!ready)
            }
        }
        .padding(12).frame(width: 216)   // as wide as the sidebar's own rows, so the page beside it stays readable
        .onAppear { DispatchQueue.main.async { inName = true } }
    }

    private func field(_ title: LocalizedStringKey, _ example: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.ui(12)).foregroundStyle(Theme.soft)
            TextField(example, text: text).field().onSubmit(add).accessibilityLabel(title)
        }
    }

    private func add() {
        guard ready else { return }
        engine.addCar(name: trimmed(name), model: trimmed(model), year: year.count == 4 ? year : nil)
        close()
    }
}

// MARK: - Welcome

/// Shown once before setup. "Show Welcome" in the Help menu brings it back.
struct WelcomeView: View {
    let done: () -> Void
    // PLUGD_WELCOME_STEP opens a page directly, for screenshots.
    @State private var step = Int(ProcessInfo.processInfo.environment["PLUGD_WELCOME_STEP"] ?? "") ?? 0
    @State private var forward = true
    @EnvironmentObject var engine: Engine
    private let last = 2

    private func go(_ by: Int) {
        forward = by > 0
        withAnimation(.plugd) { step += by }
    }

    var body: some View {
        VStack(spacing: 0) {
            // The port wakes up as the pages go by: nothing, then power, then the car talking.
            Port(lit: step == 0 ? [] : step == last ? Port.talking : Port.power).padding(.top, 76).padding(.bottom, 36)
            Group {
                switch step {
                case 0: intro
                case 1: needs
                default: how
                }
            }
            .frame(maxWidth: 440, alignment: .leading)
            .padding(.horizontal, 40)
            .id(step)
            .transition(.page(forward: forward))
            Spacer(minLength: 8)
            HStack {
                Button("Skip", action: done).buttonStyle(TextButtonStyle()).opacity(step < last ? 1 : 0).disabled(step == last).accessibilityHidden(step == last)
                    .frame(width: 220, alignment: .leading)
                Spacer()
                HStack(spacing: 8) {
                    ForEach(0...last, id: \.self) { i in
                        Capsule().fill(i == step ? Theme.accent : Theme.edge).frame(width: i == step ? 18 : 6, height: 6)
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
            Text("FORScan on your Mac").font(.ui(30, .semibold)).accessibilityAddTraits(.isHeader)
            Text("Read codes, change car settings and keep backups, with no Windows laptop")
                .font(.ui(15)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var needs: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What you need").headline()
            VStack(alignment: .leading, spacing: 13) {
                WelcomeRow(icon: "cable.connector", title: "An OBD adapter",
                           detail: "A small plug that lets your Mac talk to the car. It can use USB, Bluetooth or Wi-Fi. USB is the simplest")
                WelcomeRow(icon: "car", title: "A Ford, Lincoln or Mazda",
                           detail: "Turn the ignition on when you connect. The engine can stay off")
                WelcomeRow(icon: "key", title: "A FORScan license",
                           detail: "Reading works without one. To change settings, get a free Extended license at forscan.org")
            }
            Link("Which adapter do I need?", destination: Links.adapters).buttonStyle(TextButtonStyle())
        }
    }

    private var how: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How it works").headline()
            RingPath(stops: [
                ("Set up once", "Plugd downloads FORScan and what it needs. About 2 minutes"),
                ("Plug in and open FORScan", "Plugd finds your adapter and connects FORScan to it"),
                ("Back up before you change anything", "FORScan can save a copy of your car's settings. Plugd keeps it safe, so you can undo a change")])
        }
    }
}

struct WelcomeRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 14)).foregroundStyle(Theme.soft).frame(width: 20, height: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title)).fontWeight(.medium)
                Text(LocalizedStringKey(detail)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - How to use

let adapterHelpSteps = [
    "Unplug the adapter and plug it in again. Try another USB port or a different USB-C converter",
    "If Plugd says the adapter needs a driver, click the link on My car to get it",
    "Bluetooth: pair it in System Settings > Bluetooth first. Wi-Fi: join its network, then pick Wi-Fi adapter under Adapter in Plugd's Settings",
    "Still not found? Click Help > Report a Problem and write which adapter you have",
]

let connectFirstSteps = [
    "Plug the adapter into the car. The socket is under the dashboard, on the driver's side",
    "Connect the adapter to your Mac: plug in its USB cable, or pair it in System Settings > Bluetooth",
    "Turn the ignition on: press the Start button without the brake, or turn the key to ON. If the adapter has an HS/MS switch, set it to HS",
]

struct GuidePage: View {
    @EnvironmentObject var engine: Engine
    @State private var pick = 0

    private struct Topic {
        let title: String, kind: Drawing.Kind, steps: [String]
    }

    private static let topics = [
        Topic(title: "Connect to your car", kind: .connect, steps: connectFirstSteps + [
            "On My car, click Open FORScan. In FORScan, click Connect at the bottom",
            "If FORScan asks about demo mode, click Yes",
            "Only for adapters with an HS/MS switch: when FORScan asks for MS or HS, flip the switch and click OK",
        ]),
        Topic(title: "Adapter not found?", kind: .missing, steps: adapterHelpSteps),
        Topic(title: "Read and clear engine codes", kind: .codes, steps: [
            "Connect the adapter and turn the ignition on. Keep FORScan closed",
            "Open Engine codes in the sidebar and click Check",
            "To clear codes, click Clear… on the same page. Fix the cause first, or the codes come back",
            "For codes from other modules, like the airbag or ABS, open FORScan and connect",
        ]),
        Topic(title: "Load a license key", kind: .key, steps: [
            "Drop the .key file on the Plugd window",
            "In FORScan, open About (the i button) and click Load key",
            "Pick the key on drive O:, which is your Plugd folder on the Mac. You do this once; the key stays",
        ]),
        Topic(title: "Back up before a change", kind: .backup, steps: [
            "Connect, then open Configuration and programming",
            "Pick the module you will change, for example BCM. A module is one of the car's small computers. Open its As-Built format, which is the module's saved settings",
            "Click Save and choose the O: drive. That is your Plugd folder on the Mac. The backup shows up under Files & backups",
        ]),
        Topic(title: "Change a setting", kind: .change, steps: [
            "You need FORScan's Extended license. Back up the module first",
            "In FORScan, connect, then open Configuration and programming",
            "Pick the module and change one setting at a time. Don't change values you don't understand",
            "Click Write and follow FORScan's steps. Then check it in the car",
        ]),
        Topic(title: "Undo a change", kind: .undo, steps: [
            "Open the same module's As-Built format",
            "Click Load, pick your backup on drive O:, then Write",
        ]),
        Topic(title: "Stay safe while writing", kind: .safe, steps: [
            "Connect a battery charger before you write settings",
            "Do not turn the car off or unplug the adapter during a write",
        ])
    ]

    var body: some View {
        let topic = Self.topics[pick]
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4), spacing: 8) {
            ForEach(Self.topics.indices, id: \.self) { i in
                Button { withAnimation(.plugd) { pick = i } } label: {
                    VStack(spacing: 6) {
                        Drawing(kind: Self.topics[i].kind, width: 108, moves: false)
                        Text(LocalizedStringKey(Self.topics[i].title)).font(.ui(13, .medium)).multilineTextAlignment(.center).lineLimit(2).frame(height: 34, alignment: .top)
                    }
                    .padding(.top, 10).padding(.bottom, 4).padding(.horizontal, 6).frame(maxWidth: .infinity)
                }
                .buttonStyle(RowButtonStyle(selected: i == pick, quiet: Theme.soft))
                .accessibilityAddTraits(i == pick ? .isSelected : [])
            }
        }
        .padding(.horizontal, -8)
        HStack(alignment: .top, spacing: 28) {
            Drawing(kind: topic.kind, width: 220)
            VStack(alignment: .leading, spacing: 14) {
                Text(LocalizedStringKey(topic.title)).font(.ui(20, .semibold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Steps(steps: topic.steps)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(pick).transition(.opacity)   // a new topic draws itself again
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Still stuck?").font(.ui(15, .medium))
                Text("Write what happens and I will look into it").foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Report a Problem…") { engine.prompt = .report("") }.fixedSize()
        }
    }
}

struct Steps: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "\(i + 1)").monospacedDigit().foregroundStyle(Theme.dim).frame(width: 12, alignment: .leading)
                    Text(LocalizedStringKey(step)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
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
            if failure == nil { Port().padding(.top, 64) }   // the way to fix a failure needs the room
            Spacer(minLength: 16)
            steps(failure).frame(maxWidth: 440, alignment: .leading).padding(.horizontal, 40)
            Spacer(minLength: 16)
        }
    }

    private var stops: [Connection.Stop] {
        var all = [stop("Wine", engine.native ? "Lets your Mac run FORScan (130 MB download)" : "Lets your Mac run FORScan (190 MB download)", engine.wine), stop("FORScan", "Downloaded from forscan.org", engine.forscan)]
        #if arch(arm64)  // Intel Macs run Wine directly; Rosetta is only for Apple Silicon.
        if !engine.native { all.insert(stop("Rosetta", "A free tool from Apple that FORScan needs on this Mac", engine.rosetta), at: 0) }
        #endif
        return all
    }

    private func stop(_ title: String, _ detail: String, _ state: StepState) -> Connection.Stop {
        switch state {
        case .waiting: .init(title: title, detail: L(detail), state: .off)
        case .running(let s): .init(title: title, detail: L(s), state: .checking)
        case .done: .init(title: title, detail: L("Installed"), state: .on)
        case .failed(let s): .init(title: title, detail: L(s), state: .broken)
        }
    }

    private func steps(_ failure: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(engine.native ? "Set up FORScan without Rosetta" : "Set up FORScan on this Mac").headline(page: true)
                Text(engine.native ? "This is a separate copy, and your current FORScan stays as it is. It takes about 2 minutes and downloads 190 MB. You only read and accept FORScan's license"
                     : "Plugd does this for you, once. It takes about 2 minutes and downloads 230 MB. You only read and accept FORScan's license. Your Mac may ask for its password; that is normal")
                    .foregroundStyle(Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Ladder(stops: stops).equatable().panel()
            if let failure {
                Text(LocalizedStringKey(failure.hasSuffix(Blocked.label)
                    ? "Your antivirus app needs to ignore Plugd's folder. Click Copy Folder Path. In the antivirus app, find Exceptions and add a folder. When it asks which one, press Cmd+Shift+G, paste and press Return. Then click Set Up again. Plugd only uses the exact Wine file it was tested with"
                    : failure.hasSuffix(Engine.siteLabel)
                    ? "Your network may be blocking forscan.org. Turn off any VPN, or connect to your phone's hotspot. Then click Set Up again"
                    : "Check your internet connection, then click Set Up again. If it still fails, click Report This Problem and I'll look into it"))
                    .foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if failure.hasSuffix(Blocked.label) {
                        Button("Copy Folder Path") {
                            engine.copy(engine.base.path)
                            engine.tell(L("Copied"))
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
            if !engine.busy, engine.native {
                Button("Use Rosetta Again") { Task { await engine.useNative(false) } }.buttonStyle(TextButtonStyle())
            } else if !engine.busy {
                Button("Not now, only read engine codes") { withAnimation(.plugd) { engine.withoutForscan = true } }.buttonStyle(TextButtonStyle())
            }
        }
    }
}

// MARK: - Main

extension Engine {
    /// The connection in a few words, at the top of My car.
    var headline: String {
        if running { return L("FORScan is open") }
        if busy { return L("Starting FORScan…") }
        if liveSupported != nil, liveTask != nil { return L("Reading your car live") }
        if driverMissing != nil { return L("Adapter needs a driver") }
        guard port != nil else { return L(Settings.adapterPort == Settings.wifiChoice ? "Wi-Fi adapter not found" : "Plug in your adapter") }
        if let adapter { return L(!adapter.inCar ? "Now plug it into the car" : carSilent ? "Turn the ignition on" : "Your car is connected") }
        if serialBusy { return L(bluetoothWaiting ? "Connecting to the Bluetooth adapter…" : "Checking the adapter…") }
        if noAnswer { return L("Adapter not answering") }
        return L(bluetoothWaiting ? "Bluetooth adapter paired" : "Adapter connected")
    }
}

/// Reads engine trouble codes straight from the adapter, without FORScan.
struct CodesCard: View {
    @EnvironmentObject var engine: Engine
    @State private var confirmClear = false
    @State private var copied = false
    /// The code that is open: nil is the first one, "" is none.
    @State private var open: String?

    var body: some View {
        PageFrame(.codes, most: 920) { check } content: { content }
        .onChange(of: engine.codes) { _ in open = nil }
        .warning("Clear the engine's codes?", isPresented: $confirmClear, message: "This turns the check engine light off and erases the saved readings. It does not fix the fault: the code comes back if the problem is still there. The car's emission self-checks start over, which can take a few days of driving. Stop the engine and leave the ignition on first", action: "Clear Codes") { Task { await engine.clearCodes() } }
        // PLUGD_AUTOCHECK presses Check once the adapter is free, for screenshots.
        .task(id: engine.canUseAdapter) {
            if ProcessInfo.processInfo.environment["PLUGD_AUTOCHECK"] != nil, engine.canUseAdapter, engine.codes == nil { await engine.checkCodes() }
        }
    }

    @ViewBuilder private var content: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(summary).headline(page: true).fadesWhenChanged()
                    if engine.codes == .checking { Wait() }
                }
                if let hint { Text(LocalizedStringKey(hint)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
                if case .failed(let message) = engine.codes { Text(LocalizedStringKey(message)).foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true) }
                if let at = engine.codesCheckedAt, engine.codes != .checking {
                    HStack(spacing: 6) {
                        if case .ok = engine.codes, let ready = engine.readiness {
                            Text(LocalizedStringKey(ready.light ? "Check engine light is on" : "Check engine light is off"))
                            Text(verbatim: "·").accessibilityHidden(true)
                        }
                        CheckedAgo(at: at)
                    }
                    .foregroundStyle(Theme.dim)
                }
            }
            Spacer(minLength: 12)
            if hasCodes { copy.fixedSize() }
        }
        switch engine.codes {
        case .ok(let stored, let pending) where hasCodes:
            let found = CodeRow.found(stored, pending), shown = open ?? found.first?.code
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(found.enumerated()), id: \.element.code) { i, f in
                    CodeEntry(code: f.code, stored: f.stored, open: shown == f.code) {
                        withAnimation(.plugd) { open = shown == f.code ? "" : f.code }
                    }
                    .transition(.rise(after: i))
                }
                HStack(spacing: 12) {
                    Text("Fixed the fault? Then clear the codes").foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Clear…", role: .destructive) { confirmClear = true }
                        .disabled(!engine.canUseAdapter).fixedSize()
                        .help("Erase the engine's codes and turn the check engine light off")
                }
                .padding(.top, 14)
            }
            // The car saves readings for one code. When that code is not in the list, they stand below it.
            if let freeze = engine.freeze, !(stored + pending).contains(freeze.code) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("What the engine was doing when \(freeze.code) was set").font(.ui(15, .semibold)).fixedSize(horizontal: false, vertical: true)
                    FreezeView(freeze: freeze)
                }
            }
        case .ok:
            EmptyView()
        default:
            HStack(alignment: .top, spacing: 28) {
                RingPath(stops: [
                    ("What is wrong", "Each code in plain words, and whether the car is sure about it"),
                    ("What the engine was doing", "Its speed, heat and load at the moment of the fault"),
                    ("The car's self-checks", "How many are finished, good to know before an inspection")]).frame(maxWidth: .infinity, alignment: .leading)
                Drawing(kind: .scan)
            }
            .padding(.top, 4)
        }
        if case .ok = engine.codes {
            if !engine.permanent.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("The car still remembers").font(.ui(15, .semibold)).accessibilityAddTraits(.isHeader)
                    ForEach(engine.permanent, id: \.self) { code in
                        Text(verbatim: "\u{2066}\(code)\u{2069} · \(CodeRow.meaning(code, car: engine.codesCar))").fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Clearing does not remove these. They go by themselves when the car sees the fault is gone, after a few days of driving. An inspection can fail until then")
                        .font(.ui(13)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let ready = engine.readiness { SelfChecks(ready: ready).padding(.top, 8) }
            VStack(alignment: .leading, spacing: 4) {
                Text("Other modules (ABS, body, steering) need FORScan")
                // A car that does not give its VIN is taken to be the last one FORScan connected to.
                if hasCodes, let car = engine.codesCar { Text(String(format: L("History and Ford meanings are for %@"), engine.shownLabel(car))) }
                if !engine.codeHistory.isEmpty { forget.padding(.top, 4) }
            }
            .font(.ui(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var forget: some View {
        Button("Forget Code History") {
            let old = engine.codeHistory
            let past = engine.events
            engine.codeHistory = [:]
            engine.events.removeAll { $0.kind != Event.battery }
            engine.tell(Note(title: L("Code history forgotten"), detail: L("Plugd forgets which codes it read before, for every car. This does not change anything in the car"),
                             action: (L("Undo"), { engine.codeHistory = old; engine.events = past })))
        }
        .buttonStyle(TextButtonStyle())
    }

    private var check: some View {
        Button(LocalizedStringKey(engine.codes == .checking ? "Checking…" : engine.codes == nil ? "Check" : "Check Again")) { Task { await engine.checkCodes() } }
            .buttonStyle(BrandButtonStyle())
            .disabled(!engine.canUseAdapter)
    }

    @ViewBuilder private var copy: some View {
        if let text = engine.codesText {
            Button {
                engine.copy(text)
                withAnimation(.plugd) { copied = true }
                // Back to "Copy" after 2 seconds.
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation(.plugd) { copied = false } }
            } label: {
                if copied { Label("Copied", systemImage: "checkmark") } else { Text("Copy") }
            }
            .help("Copy the codes, their meanings and the saved readings as text")
        }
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
        if engine.port == nil { return "Plug in an adapter first" }
        if engine.running { return "FORScan is open. Quit it to read codes" }
        if engine.portHeld { return "Another program is using the adapter. Close it to check here" }
        if engine.codes == nil { return "Reads the engine's stored and pending codes in a few seconds, with the ignition on" }
        return nil
    }

}

/// One code in short, on My car: what it means, and whether the car saved it or is still watching.
struct CodeRow: View {
    @EnvironmentObject var engine: Engine
    let code: String
    let stored: Bool

    static func found(_ stored: [String], _ pending: [String]) -> [(code: String, stored: Bool)] {
        stored.map { ($0, true) } + pending.filter { !stored.contains($0) }.map { ($0, false) }
    }

    /// The standard meaning, else Ford's own (marked, since other makers use the same code for other faults), else the system.
    nonisolated static func meaning(_ code: String, car: String?) -> String {
        if let m = DTC.meaning(code) { return L(m) }
        if let f = DTC.fordMeaning(code, car: car) { return String(format: L("Ford: %@"), L(f)) }
        return L(DTC.system(code))
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            FaultDot(stored: stored).alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            Text(Self.meaning(code, car: engine.codesCar)).font(.ui(15, .medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(verbatim: code).font(.system(size: 14, design: .monospaced)).foregroundStyle(Theme.soft).fixedSize()
        }
        .contentShape(Rectangle())
        .codeMenu(code, engine: engine)
    }
}

/// The sidebar's dots: filled is a fault the car saved, a ring is still waiting.
struct FaultDot: View {
    let stored: Bool

    var body: some View {
        Circle().strokeBorder(stored ? Theme.warn : Theme.dim, lineWidth: 1.5).background(Circle().fill(stored ? Theme.warn : .clear))
            .frame(width: 9, height: 9).accessibilityLabel(stored ? "Stored" : "Pending")
    }
}

private extension View {
    func codeMenu(_ code: String, engine: Engine) -> some View {
        contextMenu {
            Button("Copy") { engine.copy("\(code): \(CodeRow.meaning(code, car: engine.codesCar))"); engine.tell(L("Copied") + ": " + code) }
            Link("Look up", destination: CodeEntry.lookUp(code, car: engine.codesCar))
        }
    }
}

/// One code on Engine codes. The fault in words first, the code under it. It opens in place, and the line from its dot
/// holds what belongs to it. The dots are the sidebar's: filled is a fault, a ring is still waiting.
private struct CodeEntry: View {
    @EnvironmentObject var engine: Engine
    let code: String
    let stored: Bool
    let open: Bool
    let toggle: () -> Void
    private static let dot: CGFloat = 9, gap: CGFloat = 14

    /// A web search with the car's model, never the end of its VIN. Google does not open in China, Bing does.
    static func lookUp(_ code: String, car: String?) -> URL {
        var url = URLComponents(string: Locale.current.regionCode == "CN" ? "https://www.bing.com/search" : "https://www.google.com/search")!
        url.queryItems = [URLQueryItem(name: "q", value: [code, car?.components(separatedBy: " · ").first ?? "OBD2"].joined(separator: " "))]
        return url.url!
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(alignment: .top, spacing: Self.gap) {
                    FaultDot(stored: stored).accessibilityHidden(true).padding(.top, 8)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(CodeRow.meaning(code, car: engine.codesCar)).font(.ui(19, .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            Text(verbatim: code).font(.system(size: 14, weight: .medium, design: .monospaced)).foregroundStyle(Theme.soft)
                            Text(verbatim: "·").accessibilityHidden(true)
                            Text(stored ? "Stored" : "Pending").foregroundStyle(stored ? Theme.warn : Theme.dim)
                            if let seen { Text(verbatim: "·").accessibilityHidden(true); Text(seen) }
                        }
                        .font(.ui(13)).foregroundStyle(Theme.dim)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.dim)
                        .rotationEffect(.degrees(open ? 180 : 0)).padding(.top, 5)
                }
                .padding(.horizontal, 8).padding(.vertical, 12)
            }
            .buttonStyle(RowButtonStyle()).padding(.horizontal, -8).padding(.vertical, 2)
            .accessibilityValue(Text(open ? "Open" : "Closed"))
            .codeMenu(code, engine: engine)
            if open {
                VStack(alignment: .leading, spacing: 18) {
                    Text(stored ? "The car is sure about this fault and saved it" : "The car noticed this and is still watching. It goes away by itself if the fault does not come back")
                        .foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    if let freeze = engine.freeze, freeze.code == code {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("When it happened").font(.ui(13)).foregroundStyle(Theme.dim)
                            FreezeView(freeze: freeze)
                        }
                    }
                    Link("Look up", destination: Self.lookUp(code, car: engine.codesCar)).buttonStyle(SoftButtonStyle())
                }
                .padding(.leading, Self.dot + Self.gap).padding(.bottom, 20)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Theme.edge).frame(width: 1.5).padding(.leading, (Self.dot - 1.5) / 2).padding(.top, -34).padding(.bottom, 20).accessibilityHidden(true)
                }
                .transition(.rise())
            }
        }
    }

    private var seen: String? {
        engine.codeHistory[engine.codesCar ?? ""]?[code].map { Engine.seenText($0, now: Date()) }
    }
}

/// Things to come, as rings on a dotted line: the sidebar's sign for "not there yet". A line with a second text is a title.
struct RingPath: View {
    let stops: [(text: String, detail: String?)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(stops.indices, id: \.self) { i in
                let stop = stops[i], last = i == stops.count - 1
                HStack(alignment: .top, spacing: 14) {
                    Circle().strokeBorder(Theme.dim, lineWidth: 1.5).frame(width: 9, height: 9).padding(.top, stop.detail == nil ? 5 : 7).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(LocalizedStringKey(stop.text)).font(stop.detail == nil ? .ui(15) : .ui(18, .semibold))
                        if let detail = stop.detail { Text(LocalizedStringKey(detail)).foregroundStyle(Theme.soft) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, last ? 0 : stop.detail == nil ? 22 : 30)
                .overlay(alignment: .topLeading) {
                    if !last {
                        Dots().stroke(Theme.edgeOver, style: StrokeStyle(lineWidth: 1.5, dash: [1.5, 4])).frame(width: 1.5)
                            .padding(.leading, 3.75).padding(.top, 20).accessibilityHidden(true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private struct Dots: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
    }
}

/// A title that opens what is under it.
private struct Fold<Content: View>: View {
    let title: String
    @State private var open = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.plugd) { open.toggle() } } label: {
                HStack(spacing: 8) {
                    Text(LocalizedStringKey(title)).font(.ui(18, .semibold))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.dim).rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(8)
            }
            .buttonStyle(RowButtonStyle()).padding(-8).accessibilityValue(Text(open ? "Open" : "Closed"))
            if open { content.transition(.rise()) }
        }
    }
}

/// The car's own checks after its codes were cleared, as one strip: a piece for each. It opens to their names.
private struct SelfChecks: View {
    let ready: ELM.Readiness
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.plugd) { open.toggle() } } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(String(format: L("Self-checks: %lld of %lld finished"), ready.done.count, ready.done.count + ready.waiting.count)).font(.ui(18, .semibold))
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.dim).rotationEffect(.degrees(open ? 180 : 0))
                    }
                    HStack(spacing: 4) {
                        ForEach(0..<(ready.done.count + ready.waiting.count), id: \.self) { i in
                            Capsule().fill(i < ready.done.count ? Theme.good : Theme.edge).frame(height: 6)
                        }
                    }
                    .accessibilityHidden(true)
                }
                .padding(8)
            }
            .buttonStyle(RowButtonStyle()).padding(-8).accessibilityValue(Text(open ? "Open" : "Closed"))
            if open {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 215), spacing: 24, alignment: .leading)], alignment: .leading, spacing: 10) {
                    ForEach(Array((ready.waiting + ready.done).enumerated()), id: \.offset) { i, name in
                        HStack(spacing: 8) {
                            Group {
                                if i < ready.waiting.count { Circle().strokeBorder(Theme.dim, lineWidth: 1.5).frame(width: 9, height: 9).accessibilityLabel("Waiting") }
                                else { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.good).accessibilityLabel("Done") }
                            }
                            .frame(width: 12)
                            Text(L(name)).foregroundStyle(i < ready.waiting.count ? Theme.ink : Theme.soft).lineLimit(1).minimumScaleFactor(0.85)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .transition(.rise())
            }
            if !ready.waiting.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    if !open { Text(verbatim: L("Waiting") + ": " + ready.waiting.map { L($0) }.joined(separator: Settings.arabic ? "، " : ", ")).foregroundStyle(Theme.soft) }
                    Text("The car finishes these by itself over a few days of driving. An inspection can fail until then").foregroundStyle(Theme.dim)
                }
                .font(.ui(13)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The readings the car saved when a stored code was set.
private struct FreezeView: View {
    let freeze: ELM.Freeze

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .topLeading)], alignment: .leading, spacing: 16) {
            ForEach(ELM.pids.filter { freeze.values[$0.id] != nil }, id: \.id) { pid in
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: "\u{2066}\(pid.format(freeze.values[pid.id] ?? 0))\u{2069}").font(.system(size: 28, weight: .semibold).monospacedDigit())
                        Text(L(pid.shownUnit())).font(.ui(13)).foregroundStyle(Theme.dim)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    Text(verbatim: pid.title).font(.ui(13)).foregroundStyle(Theme.soft).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The folder FORScan sees as drive O:: license keys, profiles and As-Built backups in one place.
struct FilesCard: View {
    @EnvironmentObject var engine: Engine
    @State private var comparing = false
    @State private var compareFirst: URL?
    @State private var showAll = false
    private static let few = 5

    var body: some View {
        PageFrame(.files, most: 920) {
            Button("Add Files…") { engine.pickFiles() }.buttonStyle(BrandButtonStyle())
        } content: {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(engine.backups.isEmpty ? L("No backup yet") : String(format: L("Backups: %lld"), engine.backups.count)).headline(page: true)
                    Text(LocalizedStringKey(engine.backups.isEmpty ? "Save one in FORScan before you change any setting, so you can undo it" : "You can undo a change with these"))
                        .foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                if engine.backups.count > 1 { Button("Compare Backups…") { compareFirst = nil; comparing = true }.fixedSize() }
                Button("Open Folder") { engine.openFilesFolder() }.fixedSize()
            }
            if engine.backups.isEmpty {
                HStack(alignment: .top, spacing: 28) {
                    how.frame(maxWidth: .infinity, alignment: .leading)
                    Drawing(kind: .backup)
                }
                .padding(.top, 4)
            } else { history }
            let others = engine.files.filter { !Engine.isBackup($0) }
            if !others.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Other files").font(.ui(18, .semibold)).accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) { ForEach(others, id: \.self) { other($0) } }
                }
                .padding(.top, 8)
            } else if engine.backups.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("What else you can keep here").font(.ui(18, .semibold)).accessibilityAddTraits(.isHeader)
                    WelcomeRow(icon: "key", title: "License keys", detail: "They let FORScan change your car's settings")
                    WelcomeRow(icon: "car", title: "Car profiles", detail: "What FORScan remembers about a car it connected to")
                }
                .padding(.top, 8)
            }
            if !engine.backups.isEmpty { Fold(title: "Save an As-Built backup") { how }.padding(.top, 8) }
            Text("Drop files anywhere on this window, or use Add Files").font(.ui(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
        .sheet(isPresented: $comparing) { CompareSheet(backups: engine.backups, cars: engine.backupCars.mapValues(engine.shownLabel), first: compareFirst).environmentObject(engine).themed(sheet: true) }
    }

    private var how: some View {
        VStack(alignment: .leading, spacing: 16) {
            RingPath(stops: BackupHelp.steps.map { ($0, nil) })
            Text("It then shows up here. To undo a change, load it the same way and write it back").foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The backups through time, the newest first, on one line.
    private var history: some View {
        let shown = showAll ? engine.backups : Array(engine.backups.prefix(Self.few))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element) { i, url in
                file(url) {
                    HStack(alignment: .top, spacing: 14) {
                        Circle().fill(Theme.ink).frame(width: 9, height: 9).padding(.top, 6.5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: url.lastPathComponent).font(.ui(17, .semibold)).lineLimit(1).truncationMode(.middle)
                            HStack(spacing: 6) {
                                Text(modified(url))
                                if let car = engine.backupCars[url.lastPathComponent] { Text(verbatim: "·").accessibilityHidden(true); Text(verbatim: "\u{2066}\(engine.shownLabel(car))\u{2069}").lineLimit(1) }
                            }
                            .font(.ui(13)).foregroundStyle(Theme.dim)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 11)
                }
                .overlay(alignment: .topLeading) {
                    if i < shown.count - 1 {
                        GeometryReader { g in Rectangle().fill(Theme.edgeOver).frame(width: 1.5, height: max(0, g.size.height - 15)).offset(x: 11.75, y: 29.5) }.allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            }
            if engine.backups.count > Self.few {
                Button { withAnimation(.plugd) { showAll.toggle() } } label: { Text(showAll ? L("Show fewer") : String(format: L("All %lld backups"), engine.backups.count)) }
                    .buttonStyle(TextButtonStyle()).padding(.leading, 31).padding(.top, 8)
            }
        }
        .padding(.horizontal, -8)
    }

    private func other(_ url: URL) -> some View {
        file(url) {
            HStack(spacing: 10) {
                Image(systemName: icon(url)).font(.system(size: 13)).foregroundStyle(Theme.soft).frame(width: 18)
                Text(verbatim: url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Text(modified(url)).font(.ui(13)).foregroundStyle(Theme.dim).fixedSize()
            }
            .padding(.horizontal, 8).frame(height: 42)
        }
        .padding(.horizontal, -8)
    }

    /// What every file here can do.
    private func file<Label: View>(_ url: URL, @ViewBuilder label: () -> Label) -> some View {
        Button { engine.reveal(url) } label: { label() }
        .buttonStyle(RowButtonStyle())
        .help("Show in Finder")
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Show in Finder") { engine.reveal(url) }
            if Engine.isBackup(url), engine.backups.count > 1 {
                Button("Compare with…") { compareFirst = url; comparing = true }
            }
            Divider()
            Button("Move to Trash") { engine.trash(url) }
        }
    }

    private func icon(_ url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "key": return "key"
        case "csv": return OS.gaugeSymbol
        default: return "doc"
        }
    }

    private func modified(_ url: URL) -> String {
        let d = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        return d.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: OS.westernDigits))
    }
}

struct BackupHelp: View {
    static let steps = ["Open FORScan and connect to the car",
                        "Go to Configuration and programming, pick the module you will change (for example BCM), and start its As-Built format",
                        "In the As-Built editor, click Save and choose the O: drive"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Steps(steps: Self.steps)
            Text("The backup then shows up under Files & backups. To undo a change, load it the same way and write it back")
                .foregroundStyle(Theme.soft)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Once per launch at Open FORScan while no As-Built backup is saved. Every button but Cancel opens FORScan.
struct BackupSheet: View {
    @EnvironmentObject var engine: Engine

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("No backup of your car's settings yet. Save one before you change anything", systemImage: "exclamationmark.triangle.fill")
                .font(.ui(13, .semibold)).foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true)
            BackupHelp()
            if engine.adapter?.lowBattery == true {
                Label("Car battery is low. Put a charger on before you change any settings", systemImage: "bolt.fill")
                    .foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Don't Remind Me Again") {
                    UserDefaults.standard.set(false, forKey: "remindBackup")
                    open()
                }
                .buttonStyle(TextButtonStyle())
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
            Text("FORScan License").headline()
            Text("Read and accept FORScan's license to continue")
                .foregroundStyle(Theme.soft)
            ScrollView {
                Text(text).font(.ui(12)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 260)
            .padding(12).boxed()
            HStack {
                Spacer()
                Button("Decline") { engine.answerEula(false) }
                Button("I Accept") { engine.answerEula(true) }.buttonStyle(BrandButtonStyle())
            }
        }
        .padding(24)
        .frame(width: 460)
    }
}
