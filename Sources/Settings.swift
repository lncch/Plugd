import ServiceManagement
import SwiftUI

/// Settings stored in UserDefaults. Read here for code outside SwiftUI views.
enum Settings {
    /// A setting that was never changed reads as on (the default for all of these).
    static func on(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) == nil || UserDefaults.standard.bool(forKey: key) }
    static var showMenuBar: Bool { OS.modern && on("showMenuBar") }   // macOS 12 has no menu bar item
    static var showDock: Bool { on("showDock") || !showMenuBar }   // never hide both, or Plugd can't be reached
    static var checkUpdates: Bool { on("checkUpdates") }
    /// A /dev name like "cu.OBDLinkMXPlus"; empty means find the adapter automatically.
    static var adapterPort: String { UserDefaults.standard.string(forKey: "adapterPort") ?? "" }
    /// "wifi" in adapterPort means a Wi-Fi adapter at this address.
    static let wifiChoice = "wifi", wifiDefault = "192.168.0.10:35000"
    static var wifiAddress: String { UserDefaults.standard.string(forKey: "wifiAddress") ?? wifiDefault }

    /// The languages Plugd has, each by its own name. "pt" is Brazilian. Also in build.sh (CFBundleLocalizations).
    static let languages = [("en", "English"), ("de", "Deutsch"), ("es", "Español"), ("fr", "Français"), ("it", "Italiano"), ("nl", "Nederlands"), ("pl", "Polski"), ("pt", "Português (Brasil)"), ("tr", "Türkçe"),
                            ("ru", "Русский"), ("uk", "Українська"), ("ar", "العربية"), ("zh-Hans", "简体中文")]

    /// The language picked for Plugd alone (a code from `languages`), or "" to follow the Mac. macOS reads it when the app starts.
    static var language: String {
        get {
            let own = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }
            return (own?["AppleLanguages"] as? [String])?.first.map { own in languages.first { own.hasPrefix($0.0) }?.0 ?? String(own.prefix(2)) } ?? ""
        }
        set {
            if newValue.isEmpty { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
            else { UserDefaults.standard.set([newValue], forKey: "AppleLanguages") }
        }
    }

    /// What "Automatic" gives: the first of the Mac's languages that Plugd has, else English.
    /// Reads the Mac-wide list, so a language picked in Plugd doesn't change the answer.
    static var automaticLanguage: String {
        let mac = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String] ?? Locale.preferredLanguages
        return Bundle.preferredLocalizations(from: languages.map(\.0), forPreferences: mac).first ?? "en"
    }

    /// The language Plugd started in. Read once: the picker saves at once, but the window changes only after a reopen.
    static let languageAtStart = language

    /// True when Plugd's texts are in a right-to-left language (Arabic).
    static var rightToLeft: Bool {
        Locale.characterDirection(forLanguage: Bundle.main.preferredLocalizations.first ?? "en") == .rightToLeft
    }

    /// Asked for every text on the screen, so it is worked out once.
    static let arabic = rightToLeft

    /// Quits, then opens Plugd again a moment later, so the old copy is gone before the new one starts.
    static func reopen() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Waits for this copy to be gone (stopping Wine can take seconds), at most 15 s.
        p.arguments = ["-c", "n=0; while kill -0 $1 2>/dev/null && [ $n -lt 75 ]; do sleep 0.2; n=$((n+1)); done; /usr/bin/open \"$0\"",
                       Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier)]
        try? p.run()
        NSApp.terminate(nil)
    }

    static func applyDock() {
        NSApp.setActivationPolicy(showDock ? .regular : .accessory)
    }

    /// Open at login needs SMAppService (macOS 13).
    static var openAtLogin: Bool {
        guard #available(macOS 13, *) else { return false }
        return SMAppService.mainApp.status == .enabled
    }
    /// The last answer. macOS takes 7 to 18 ms to give one, too slow to ask each time the page is drawn.
    @MainActor static var openAtLoginKnown = false
    @MainActor static func checkOpenAtLogin() async { openAtLoginKnown = await Task.detached { openAtLogin }.value }
}

struct SettingsPage: View {
    @EnvironmentObject var engine: Engine
    @State private var confirmRemove = false
    @State private var confirmNative = false
    @State private var showLog = false
    @AppStorage("showMenuBar") private var showMenuBar = true
    @AppStorage("showDock") private var showDock = true
    @AppStorage("checkUpdates") private var checkUpdates = true
    @AppStorage("askWorked") private var askWorked = true
    @AppStorage("remindBackup") private var remindBackup = true
    @AppStorage("seenWelcome") private var seenWelcome = false
    @AppStorage("units") private var units = ""
    @AppStorage("adapterPort") private var adapterPort = ""
    @AppStorage("wifiAddress") private var wifiAddress = Settings.wifiDefault
    @State private var openAtLogin = Settings.openAtLoginKnown
    @State private var loginError: String?
    @State private var language = Settings.language
    private let languageAtStart = Settings.languageAtStart

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            group("Adapter") {
                row("cable.connector", "Adapter to use", "Pick yours if Plugd misses it") {
                    Dropdown(title: "Adapter", choice: $adapterPort, options: [.init(id: "", text: L("Automatic"))]
                        + portChoices.map { .init(id: $0, text: String($0.dropFirst(3))) } + [.init(id: Settings.wifiChoice, text: L("Wi-Fi adapter"), apart: true)])
                }
                if adapterPort == Settings.wifiChoice {
                    row("wifi", "Wi-Fi adapter address", ELM.tcpAddress(wifiAddress) == nil
                        ? "That is not an address. It looks like 192.168.0.10:35000"
                        : "Join the adapter's Wi-Fi network first. Most adapters use 192.168.0.10:35000. In FORScan, set the connection type to WiFi yourself") {
                        TextField(Settings.wifiDefault, text: $wifiAddress)
                            .field(bad: ELM.tcpAddress(wifiAddress) == nil).frame(width: 190).environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
            group("General") {
                row("globe", "Language", language == languageAtStart ? "Automatic follows your Mac" : engine.running || engine.busy ? "Quit FORScan first" : "Reopen Plugd to change the language") {
                    if language != languageAtStart { Button("Reopen Plugd") { Settings.reopen() }.disabled(engine.running || engine.busy) }
                    let automatic = String(format: L("Automatic (%@)"), Settings.languages.first { $0.0 == Settings.automaticLanguage }?.1 ?? "English")
                    Dropdown(title: "Language", choice: $language, options: [.init(id: "", text: automatic)] + Settings.languages.map { .init(id: $0.0, text: $0.1) })
                }
                row("ruler", "Units", "For speed, distance, temperature and pressure") {
                    Dropdown(title: "Units", choice: $units, options: [.init(id: "", text: String(format: L("Automatic (%@)"), L(Units.country.title)))] + Units.allCases.map { .init(id: $0.rawValue, text: L($0.title)) })
                }
                // The menu bar item and Open at login need macOS 13.
                if OS.modern {
                    row("power", "Open at login", "Starts in the menu bar, without a window", isOn: Binding(
                        get: { openAtLogin },
                        set: { setOpenAtLogin($0) }))
                    if let loginError {
                        Text(loginError).font(.ui(12)).foregroundStyle(Theme.warn).padding(.bottom, 10)
                    }
                    row("menubar.rectangle", "Show in menu bar", "Plugd stays there when you close the window", isOn: $showMenuBar)
                    row("dock.rectangle", "Show in Dock", showMenuBar ? "Turn off to keep Plugd only in the menu bar" : "Needed while the menu bar icon is off", isOn: $showDock)
                        .disabled(!showMenuBar)
                }
            }
            group("Reminders and updates") {
                row("externaldrive", "Remind me to back up", "Before FORScan opens for a car with no backup, and after it closes", isOn: $remindBackup)
                row("checkmark.bubble", "Ask if FORScan worked", "Asks once. Nothing is sent unless you answer Yes", isOn: $askWorked)
                row("arrow.clockwise", "Check for updates", "Looks at forscan.org and GitHub when Plugd starts", isOn: $checkUpdates)
            }
            if Engine.canSkipRosetta {
                group("FORScan") {
                    row("cpu", "Try FORScan without Rosetta", "A new way to run FORScan, still a test. Your current FORScan and its license stay as they are", isOn: Binding(
                        get: { engine.native },
                        set: { on in if on { confirmNative = true } else { Task { await engine.useNative(false) } } }))
                        .disabled(engine.busy || engine.serialBusy && engine.liveTask == nil || engine.running)
                }
            }
            group("Storage") {
                row("trash", "Remove Wine and FORScan", "Frees about 1 GB. Your files and backups stay") {
                    Button("Remove…") { confirmRemove = true }
                        .disabled(engine.busy || engine.serialBusy || engine.running || !FileManager.default.fileExists(atPath: engine.base.path))
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Button { withAnimation(.plugd) { showLog.toggle() } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.forward").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.dim).rotationEffect(.degrees(showLog ? (Settings.rightToLeft ? -90 : 90) : 0))
                        Text("Details").font(.ui(13, .semibold))
                    }
                    .padding(.horizontal, 8).frame(height: 28)
                }
                .buttonStyle(RowButtonStyle()).padding(.leading, -8).accessibilityValue(Text(showLog ? "Open" : "Closed"))
                if showLog {
                    ScrollView {
                        Text(verbatim: engine.log.joined(separator: "\n")).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.soft)
                            .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled).padding(12)
                    }
                    .frame(height: 160).boxed().environment(\.layoutDirection, .leftToRight).transition(.opacity)
                }
            }
            HStack(spacing: 16) {
                Button("Show the Welcome Again") { seenWelcome = false }
                Spacer()
                Group {
                    Button("About Plugd") { PlugdCommands.showAbout() }
                    Button("Star on GitHub") { Task { await engine.starPlugd() } }
                    Link("Follow the developer on X", destination: Links.x)
                }
                .buttonStyle(TextButtonStyle())
            }
        }
        .warning("Move Wine and FORScan to the Trash?", isPresented: $confirmRemove, message: "FORScan's license, settings and saved car profiles go with it. Your files and backups in Documents/Plugd stay. Setting up again can need a new license key from forscan.org. To undo, put the Plugd folder back from the Trash", action: "Move to Trash") { Task { await engine.removeSetup() } }
        .warning("Try FORScan without Rosetta?", isPresented: $confirmNative, message: "Apple is ending Rosetta after macOS 27, so Plugd will need this. It is a separate copy of FORScan and needs about 2 GB of free space. Your Extended License stays in your current FORScan and does not work in this copy. Use this copy to read your car, and don't change car settings with it yet. You can switch back at any time", action: "Try It", destroys: false) { Task { await engine.useNative(true) } }
        .onChange(of: showMenuBar) { on in
            if !on { showDock = true }
            Settings.applyDock()
        }
        .task { await Settings.checkOpenAtLogin(); openAtLogin = Settings.openAtLoginKnown }
        .onChange(of: checkUpdates) { on in Updater.shared.setAutomatic(on) }
        .onChange(of: language) { Settings.language = $0 }
        .onChange(of: showDock) { _ in
            Settings.applyDock()
            // Leaving the Dock moves the window behind other apps; bring it back.
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// A title and its rows. Space holds them together, without a box or lines.
    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalizedStringKey(title)).font(.ui(20, .semibold)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { rows() }
        }
        .padding(.bottom, 14)
    }

    /// Ports on this Mac now, plus the saved choice if its adapter isn't paired at the moment.
    private var portChoices: [String] {
        let ports = Engine.adapterPorts((try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? [])
        return adapterPort.isEmpty || adapterPort == Settings.wifiChoice || ports.contains(adapterPort) ? ports : ports + [adapterPort]
    }

    private func row(_ icon: String, _ title: String, _ detail: String, isOn: Binding<Bool>) -> some View {
        row(icon, title, detail) { Toggle(LocalizedStringKey(title), isOn: isOn).toggleStyle(SwitchStyle(label: false)) }
    }

    private func row<Control: View>(_ icon: String, _ title: String, _ detail: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 17)).foregroundStyle(Theme.soft).frame(width: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title)).font(.ui(15, .medium))
                Text(LocalizedStringKey(detail)).font(.ui(13)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 24)
            control()
        }
        .padding(.vertical, 11)
    }

    private func setOpenAtLogin(_ on: Bool) {
        guard #available(macOS 13, *) else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = String(format: L("macOS said no: %@. Move Plugd to Applications and try again"), error.localizedDescription)
        }
        openAtLogin = Settings.openAtLogin
        Settings.openAtLoginKnown = openAtLogin
    }
}
