import AppKit
import Foundation
import IOKit

enum StepState: Equatable {
    case waiting, running(String), done, failed(String)
}

/// The Dashboard's numbers. Apart from Engine: they change many times a second, and a change in Engine redraws the whole window.
@MainActor
final class Readings: ObservableObject {
    /// Latest value per mode-01 PID. Not @Published: drawing costs far more than reading, so nothing is drawn that cannot be seen.
    var live: [UInt8: Double] = [:] {
        willSet { if Self.seen((NSApp?.windows ?? []).map { ($0.styleMask, $0.occlusionState) }) { objectWillChange.send() } }
    }
    /// The last minute of each reading, for the line beside it. Redrawn with `live`.
    var history: [UInt8: [Trace.Point]] = [:]

    /// Whether any window of Plugd is on screen: not hidden, minimized or fully covered. The menu bar item's window has no title bar.
    nonisolated static func seen(_ windows: [(NSWindow.StyleMask, NSWindow.OcclusionState)]) -> Bool {
        windows.contains { $0.0.contains(.titled) && $0.1.contains(.visible) }
    }
}

/// Everything Plugd does outside its window: Rosetta, Wine, FORScan, the adapter.
@MainActor
final class Engine: ObservableObject {
    // Wine build verified with FORScan and a real car on 2026-10-18.
    // Gcenx renamed the file (osx64 -> macos-x64) on 2026-11-30 without changing it, which broke 0.3.7 setups.
    static let wineURL = URL(string: "https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.18/wine-staging-11.18-macos-x64.tar.xz")!
    /// Asked only when wineURL fails, to find the same file under a new name.
    static let wineRelease = URL(string: "https://api.github.com/repos/Gcenx/macOS_Wine_builds/releases/tags/11.18")!
    /// SHA-256 that GitHub publishes for that file; a download that doesn't match is never unpacked.
    nonisolated static let wineSHA256 = "b63704b91af269bc026a87f12bd297c4a50caaf570c322e600b6621ef918f127"

    /// Wine for Apple Silicon that needs no Rosetta (Mach9, macOS 27 or later). FORScan's license key belongs to one Wine build,
    /// so another version here can cost people their key.
    static let nativeURL = URL(string: "https://github.com/athei/mach9/releases/download/v0.7.0/wine-v0.7.0-macos-arm64.tar.xz")!
    static let nativeRelease = URL(string: "https://api.github.com/repos/athei/mach9/releases/tags/v0.7.0")!
    nonisolated static let nativeSHA256 = "b161147e6e01605fc6245657f7b8875d249e3a03c0676191186a72c6a51a5fe9"
    nonisolated static var canSkipRosetta: Bool {
        #if arch(arm64)
        return ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: 27, minorVersion: 0, patchVersion: 0))
        #else
        return false
        #endif
    }

    /// The download link of the release file whose GitHub digest is our pinned SHA-256, whatever it's called now.
    nonisolated static func wineAsset(inRelease json: Data, sha: String = wineSHA256) -> URL? {
        struct Release: Decodable { struct Asset: Decodable { let digest: String?; let browser_download_url: URL }; let assets: [Asset] }
        return (try? JSONDecoder().decode(Release.self, from: json))?.assets
            .first { $0.digest == "sha256:" + sha }?.browser_download_url
    }

    nonisolated static func wineAssetSelfTest() -> [String] {
        let json = """
        {"assets":[{"name":"wine-devel.tar.xz","digest":"sha256:aa00","browser_download_url":"https://x/devel"},
        {"name":"wine-staging-new-name.tar.xz","digest":"sha256:\(wineSHA256)","browser_download_url":"https://x/staging"},
        {"name":"old.tar.xz","digest":null,"browser_download_url":"https://x/old"}]}
        """
        var fails: [String] = []
        if wineAsset(inRelease: Data(json.utf8))?.absoluteString != "https://x/staging" { fails.append("wineAsset by digest") }
        if wineAsset(inRelease: Data(json.utf8), sha: nativeSHA256) != nil { fails.append("wineAsset takes the other Wine") }
        if wineAsset(inRelease: Data(#"{"assets":[]}"#.utf8)) != nil { fails.append("wineAsset with no match") }
        if wineAsset(inRelease: Data("not json".utf8)) != nil { fails.append("wineAsset bad json") }
        return fails
    }
    nonisolated static let forscanPage = URL(string: "https://forscan.org/download.html")!
    nonisolated static let usbPrefixes = ["cu.usbserial", "cu.wchusbserial", "cu.usbmodem", "cu.SLAB_USBtoUART", "cu.PL2303"]
    /// A paired Bluetooth device gets a /dev/cu.<its name> port (AirPods too), so Bluetooth adapters are found by name.
    /// Matched after dropping case and punctuation: "OBDLink MX+", "V-LINK", "vLinker MC+", "Vgate iCar".
    nonisolated static let bluetoothWords = ["obd", "elm327", "vlink", "vgate", "veepeak", "konnwei", "viecar", "bafx"]

    let base: URL
    /// FORScan runs without Rosetta: its own Wine and its own Windows folder, so the usual setup and its license stay untouched.
    @Published private(set) var native = Engine.canSkipRosetta && UserDefaults.standard.bool(forKey: "withoutRosetta")
    var home: URL { native ? base.appendingPathComponent("without-rosetta") : base }
    var wineApp: URL { home.appendingPathComponent(native ? "wine/wine" : "wine/Wine Staging.app") }
    var wineBin: URL { wineApp.appendingPathComponent(native ? "bin" : "Contents/Resources/wine/bin") }
    var prefix: URL { home.appendingPathComponent("prefix") }
    var driveC: URL { prefix.appendingPathComponent("drive_c") }
    var forscanDir: URL { driveC.appendingPathComponent("Program Files (x86)/FORScan") }
    var forscanExe: URL { forscanDir.appendingPathComponent("FORScan.exe") }
    var downloads: URL { base.appendingPathComponent("downloads") }
    /// Shared with FORScan as drive O: (license keys, As-Built backups, profiles).
    let filesDir: URL
    static let filesDrive = "o:"

    @Published var rosetta: StepState = .waiting
    @Published var wine: StepState = .waiting
    @Published var forscan: StepState = .waiting
    @Published var busy = false
    @Published var port: String?
    /// Serial ports listed when no adapter was found, as "cu.…" names, for the menu on My car.
    @Published var otherPorts: [String] = []
    @Published var running = false { didSet { keepAwake(running) } }
    @Published var mappedPort: String?
    @Published var eulaText: String?
    /// The messages in the window's corner.
    @Published var notes: [Note] = []
    @Published var log: [String] = []
    @Published var files: [URL] = []
    @Published var adapter: ELM.Info?    // read while FORScan is closed
    @Published var chip: String?
    var usbName: String?
    /// The adapter that was plugged in last. People answer "Did it work?" after they unplug it.
    var unplugged: (port: String, chip: String?, info: ELM.Info?)?
    @Published var driverMissing: String?   // chip name: on USB, but macOS made no port
    var chipWithoutPort: String?
    private var polling = false
    var warmTask: Task<Void, Never>?
    var warmed = false
    var warmTaskRunning: Bool { warmTask != nil }
    @Published var serialBusy = false
    /// The last check got no answer from a USB or Bluetooth adapter: Home shows what to try.
    @Published var noAnswer = false
    @Published var portHeld = false
    @Published var codes: ELM.Codes?
    @Published var codesCheckedAt: Date?
    @Published var freeze: ELM.Freeze?
    @Published var readiness: ELM.Readiness?
    /// Codes the car keeps after clearing, until its own checks pass (mode 0A), without those already in `codes`.
    @Published var permanent: [String] = []
    /// The last car in FORScan's log at the last code check (`carLabel`), or nil when FORScan never connected.
    @Published var codesCar: String?
    /// Car label ("" when unknown) → code → when Plugd read it. Kept on this Mac only, never sent.
    @Published var codeHistory = UserDefaults.standard.data(forKey: "codeHistory")
        .flatMap { try? JSONDecoder().decode([String: [String: CodeSeen]].self, from: $0) } ?? [:] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(codeHistory), forKey: "codeHistory") }
    }
    /// The owner's own list of changed settings.
    @Published var mods = UserDefaults.standard.data(forKey: "mods").flatMap { try? JSONDecoder().decode([Mod].self, from: $0) } ?? [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(mods), forKey: "mods") }
    }
    /// What the History page shows beside the backups and recordings.
    @Published var events = Engine.savedEvents(UserDefaults.standard.data(forKey: "events")) {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(events), forKey: "events") }
    }
    /// When the recording started. The rows go to `recordFile`.
    @Published var recordingSince: Date?
    @Published var recordFile: (url: URL, handle: FileHandle)?
    var recordPIDs: [ELM.PID] = []
    /// Backup or recording file name → the car it is from, e.g. "Ford Mondeo · VIN …23456".
    @Published var backupCars = UserDefaults.standard.dictionary(forKey: "backupCars") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(backupCars, forKey: "backupCars") }
    }
    /// The cars FORScan has connected to, and the one shown on My car.
    @Published var cars = UserDefaults.standard.data(forKey: "cars").flatMap { try? JSONDecoder().decode([Car].self, from: $0) } ?? [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(cars), forKey: "cars") }
    }
    @Published var carID = UserDefaults.standard.string(forKey: "carID") {
        didSet { UserDefaults.standard.set(carID, forKey: "carID") }
    }
    /// Cars the owner removed. FORScan's log still has them, so Plugd must remember not to add them back at the next start.
    var removedCars = Set(UserDefaults.standard.stringArray(forKey: "removedCars") ?? []) {
        didSet { UserDefaults.standard.set(removedCars.sorted(), forKey: "removedCars") }
    }
    /// A car FORScan found that can be one the owner added: the question is still open.
    var askCar = UserDefaults.standard.string(forKey: "askCar") {
        didSet { UserDefaults.standard.set(askCar, forKey: "askCar") }
    }
    /// How far findCars() has read FORScan's log.
    var carLogRead: UInt64 = 0
    var findingCars = false
    /// A real car has been connected once: Home then hides the "How to connect" card.
    @Published var hasConnected = UserDefaults.standard.bool(forKey: "hasConnected") {
        didSet { UserDefaults.standard.set(hasConnected, forKey: "hasConnected") }
    }
    /// FORScan's log size at the last checkConnected() that read it.
    private var logSizeChecked: UInt64?
    private var filesLoaded = false
    private var keepsLog = false
    /// Dashboard: the readings, the PIDs the car supports, and the reading loop.
    let readings = Readings()
    @Published var liveSupported: [UInt8]?
    /// The readings the owner chose for Live readings, in their order; nil means the usual ones.
    @Published var livePicked = (UserDefaults.standard.array(forKey: "livePicked") as? [Int])?.compactMap(UInt8.init(exactly:)) {
        didSet { UserDefaults.standard.set(livePicked?.map(Int.init), forKey: "livePicked") }
    }
    var livePIDs: [ELM.PID] { ELM.shown(liveSupported, picked: livePicked) }
    func moveReading(_ id: UInt8, to place: Int) { livePicked = ELM.moved(id, to: place, shown: livePIDs.map(\.id), picked: livePicked) }
    /// Adds a reading at the end, or takes it off the page. The last one stays.
    func toggleReading(_ id: UInt8) {
        let shown = livePIDs.map(\.id), rest = (livePicked ?? []).filter { !shown.contains($0) && $0 != id }
        if !shown.contains(id) { livePicked = shown + [id] + rest } else if shown.count > 1 { livePicked = shown.filter { $0 != id } + rest }
    }
    @Published var liveError: String?
    @Published var starNote: StarNote?
    var liveTask: Task<Void, Never>?
    @Published var license: License?
    @Published var installedVersion: String?
    @Published var latestVersion: String?
    /// The sheet the window shows next (report, "Did it work?", thank-you). Waits while no window is open.
    @Published var prompt: Prompt?
    /// What was typed in a report that was not sent.
    var reportDraft = (text: "", email: "")
    /// The same for an idea.
    var ideaDraft = (text: "", email: "")
    /// FORScan's log size when FORScan opened, so "Did it work?" reads only this session's part.
    var forscanLogStart: UInt64?
    /// A backup of this FORScan session differed from the one before it.
    var changesFound = false
    /// FORScan was installed again after it crashed at the start: the next crash asks for a report instead.
    private var reinstalled = false
    /// The backup reminder showed since Plugd started: once per launch is enough.
    var backupReminded: Set<String> = []   // by car: a second car gets its own reminder

    private var eulaAnswer: CheckedContinuation<Bool, Never>?
    /// The installer download that runs while Wine is unpacked.
    private var installerFetch: Task<URL, Error>?
    private var timer: Timer?
    private var sleepLock: NSObjectProtocol?

    var ready: Bool { (native || rosetta == .done) && wine == .done && forscan == .done }
    /// Engine codes and live readings need only the adapter, so someone can go on without FORScan.
    @Published var withoutForscan = UserDefaults.standard.bool(forKey: "withoutForscan") {
        didSet { UserDefaults.standard.set(withoutForscan, forKey: "withoutForscan") }
    }
    var usable: Bool { ready || withoutForscan }

    /// `window`: started by the app, so Rosetta is checked after the window shows. The test hooks need the answer on the next line.
    init(window: Bool = false) {
        // PLUGD_HOME lets a test run start from an empty folder.
        if let home = ProcessInfo.processInfo.environment["PLUGD_HOME"] {
            base = URL(fileURLWithPath: home)
            filesDir = base.appendingPathComponent("Files")
        } else {
            filesDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/Plugd")
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            base = support.appendingPathComponent("Plugd")
            // The app was called ScanBridge (0.1) and OBDock (0.2); keep that setup and those files.
            let fm = FileManager.default
            for (old, new) in [(support.appendingPathComponent("OBDock"), base), (support.appendingPathComponent("ScanBridge"), base),
                               (filesDir.deletingLastPathComponent().appendingPathComponent("OBDock"), filesDir)]
            where !fm.fileExists(atPath: new.path) && fm.fileExists(atPath: old.path) {
                try? fm.moveItem(at: old, to: new)
            }
        }
        Self.active = self
        if window {
            keepsLog = true
            try? FileManager.default.removeItem(at: logBefore)
            try? FileManager.default.moveItem(at: logNow, to: logBefore)
        }
        // FORScan is installed, so Rosetta was there: show the window now and check it right after.
        if window, !native, FileManager.default.fileExists(atPath: forscanExe.path) {
            rosetta = .done
            Task { if !(await Task.detached { Self.rosettaInstalled() }.value) { rosetta = .waiting } }
        }
        refreshSteps()
        readMappedPort()
        readLicense()
        readInstalledVersion()
        poll()   // not in the background: nothing may touch Wine before Plugd knows whether FORScan is open
        if Settings.checkUpdates { Task { await checkForscanUpdate() } }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollInBackground() }
        }
        checkConnected()
    }

    /// COM1 stays in the registry between launches; re-mapping it costs a full Wine start.
    private func readMappedPort() {
        let system = try? String(contentsOf: prefix.appendingPathComponent("system.reg"), encoding: .utf8)
        mappedPort = system.flatMap { Self.forscanRegistry($0, key: #"Software\\Wine\\Ports"#)["COM1"] }
    }

    /// Switches between the two setups. Nothing is deleted, so switching back finds everything as it was.
    func useNative(_ on: Bool) async {
        guard on != native, !on || Self.canSkipRosetta, !busy, !running else { return }
        busy = true
        await stopLive()
        await warmTask?.value
        if FileManager.default.fileExists(atPath: driveC.path) { _ = await wineRun("wineserver", ["-k"], timeout: 10) }
        warmed = false
        await stopRelay()
        native = on
        UserDefaults.standard.set(on, forKey: "withoutRosetta")
        pollCount += 1   // discard any background poll started for the other setup
        forscanLogStart = nil
        reinstalled = false
        carLogRead = 0; logSizeChecked = nil   // each setup has its own FORScan log
        if case .failed = rosetta { rosetta = .waiting }
        wine = .waiting; forscan = .waiting   // a red "failed" belongs to the other setup
        refreshSteps()
        readMappedPort()
        readLicense()
        readInstalledVersion()
        checkConnected()
        if on, !ready { withoutForscan = false }   // shows Set Up
        say(on ? "Switched to FORScan without Rosetta" : "Switched to FORScan with Rosetta")
        busy = false
        warmWine()
    }

    // MARK: - State

    func refreshSteps() {
        let fm = FileManager.default
        // A failed step keeps its red text until it is done; setUp() calls this right after a failure.
        func state(_ old: StepState, _ ok: Bool) -> StepState {
            if ok { return .done }
            if case .failed = old { return old }
            return .waiting
        }
        // Asking about Rosetta starts a program (70 ms), so a yes is kept while Plugd runs.
        if !native, rosetta != .done { rosetta = state(rosetta, Self.rosettaInstalled()) }
        wine = state(wine, fm.fileExists(atPath: wineBin.appendingPathComponent("wine").path) && fm.fileExists(atPath: driveC.path))
        forscan = state(forscan, fm.fileExists(atPath: forscanExe.path))
    }

    /// What one poll finds out. Gathering it looks through every process, so the timer does it off the main thread.
    struct Snapshot: Sendable {
        var port: String?
        var running: Bool
        var portHeld: Bool
        var otherPorts: [String] = []
    }

    /// `wifi` is the Wi-Fi adapter's address. `keep` is the Wi-Fi port to keep without asking the adapter again:
    /// Wi-Fi adapters take one connection at a time, so Plugd must not knock while it or FORScan is talking to one.
    nonisolated static func snapshot(chosen: String, wifi: String, keep: String?, forscanDir: URL, link: String = "") -> Snapshot {
        let running = forscanRunning(in: forscanDir)
        let port: String?
        var others: [String] = []
        // PLUGD_PORT lets a test use a fake adapter (e.g. ELM327-emulator's pty).
        if let fake = ProcessInfo.processInfo.environment["PLUGD_PORT"] {
            port = fake
        } else if chosen == Settings.wifiChoice {
            let path = ELM.tcpAddress(wifi).map { "tcp:\($0.host):\($0.port)" }
            port = path.flatMap { $0 == keep || running || ELM.reachable($0) ? $0 : nil }
        } else {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? []
            let usb = usbPorts()
            port = pickPort(names, chosen: chosen, usb: usb)
            others = otherPorts(names, chosen: chosen, usb: usb)
        }
        return Snapshot(port: port, running: running, portHeld: portHeld(port, link: link), otherPorts: others)
    }

    nonisolated static func isWiFi(_ port: String) -> Bool { port.hasPrefix("tcp:") }

    /// The Wi-Fi port Plugd itself is using right now, if any.
    /// Also while FORScan is starting (busy): it needs the adapter's one connection.
    private var wifiInUse: String? { serialBusy || busy ? port.flatMap { Self.isWiFi($0) ? $0 : nil } : nil }

    /// Publishes only what changed: setting a @Published value redraws every view, even with the same value.
    private func apply(_ s: Snapshot, serialWasBusy: Bool) {
        let oldPort = port, wasRunning = running
        let wifiMidRead = serialBusy && port.map(Self.isWiFi) == true
        if port != s.port, !wifiMidRead { port = s.port }
        if running != s.running { running = s.running }
        // While Plugd itself is using the port, keep the last answer.
        if !serialWasBusy, !serialBusy, portHeld != s.portHeld { portHeld = s.portHeld }
        if otherPorts != s.otherPorts { otherPorts = s.otherPorts }
        checkDriver()
        refreshFiles()
        pollChanged(oldPort: oldPort, wasRunning: wasRunning)
        // While FORScan runs, a real car may show up in its log: checkConnected() reads it only when the size changed.
        if running { checkConnected() }
    }

    private var pollCount = 0

    /// Polls now and waits for the answer. For code that needs the new state on the next line.
    func poll() {
        pollCount += 1
        apply(Self.snapshot(chosen: Settings.adapterPort, wifi: Settings.wifiAddress, keep: wifiInUse, forscanDir: forscanDir, link: comLink.path), serialWasBusy: serialBusy)
    }

    /// poll() without blocking the window, for buttons.
    func pollNow() async {
        let chosen = Settings.adapterPort, wifi = Settings.wifiAddress, keep = wifiInUse, dir = forscanDir, link = comLink.path
        pollCount += 1   // an older background poll still in flight must not overwrite this one
        let count = pollCount
        let s = await Task.detached { Self.snapshot(chosen: chosen, wifi: wifi, keep: keep, forscanDir: dir, link: link) }.value
        if count == pollCount { apply(s, serialWasBusy: serialBusy) }
    }

    /// The timer's poll: the slow part runs off the main thread, so the window never stutters.
    func pollInBackground() {
        guard !polling else { return }
        polling = true
        let chosen = Settings.adapterPort, wifi = Settings.wifiAddress, keep = wifiInUse, dir = forscanDir, link = comLink.path, busy = serialBusy
        let count = pollCount
        Task {
            let s = await Task.detached { Self.snapshot(chosen: chosen, wifi: wifi, keep: keep, forscanDir: dir, link: link) }.value
            polling = false
            guard count == pollCount else { return }   // poll() ran meanwhile and saw newer state
            apply(s, serialWasBusy: busy)
        }
    }

    /// No idle sleep while FORScan is open: sleep cuts the adapter off, even in the middle of a write.
    /// Closing a MacBook's lid still sleeps it; the card says so.
    private func keepAwake(_ on: Bool) {
        if on, sleepLock == nil {
            sleepLock = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "FORScan is open")
        } else if !on, let lock = sleepLock {
            ProcessInfo.processInfo.endActivity(lock)
            sleepLock = nil
        }
    }

    /// Serial ports a person can pick in Settings: every cu.* port except the Mac's own.
    /// cu.BLTH is the Mac's own Bluetooth chip, always busy (report #97 picked it).
    nonisolated static func serialPorts(_ names: [String]) -> [String] {
        names.filter { $0.hasPrefix("cu.") && $0 != "cu.BLTH" && !$0.contains("Bluetooth-Incoming-Port") && !$0.contains("debug") }.sorted()
    }

    /// A port with a known USB chip's name. Matched by name only, so no IOKit call.
    nonisolated static func hasUSBPrefix(_ port: String) -> Bool {
        let name = (port as NSString).lastPathComponent
        return usbPrefixes.contains { name.hasPrefix($0) }
    }

    /// Serial ports macOS made for a USB device, by name ("cu.usbserial-120"), whatever its chip. Asks IOKit.
    nonisolated static func usbPorts() -> Set<String> {
        var ports = Set<String>()
        guard let matching = IOServiceMatching("IOSerialBSDClient") else { return ports }
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else { return ports }
        defer { IOObjectRelease(iter) }
        while true {
            let entry = IOIteratorNext(iter)
            if entry == 0 { break }
            defer { IOObjectRelease(entry) }
            guard let callout = IORegistryEntryCreateCFProperty(entry, "IOCalloutDevice" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String else { continue }
            // A USB device has idVendor on it or on a parent: the chip is USB, whatever its name.
            // The value comes back owned (ARC releases it), so only its presence matters.
            if IORegistryEntrySearchCFProperty(entry, kIOServicePlane, "idVendor" as CFString, kCFAllocatorDefault,
                                               IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) != nil {
                ports.insert((callout as NSString).lastPathComponent)
            }
        }
        return ports
    }

    /// A USB adapter by name or by hardware. A Wi-Fi "tcp:" path is never USB, and IOKit is asked only when no name matches.
    nonisolated static func isUSB(_ port: String) -> Bool {
        if isWiFi(port) { return false }
        return hasUSBPrefix(port) || usbPorts().contains((port as NSString).lastPathComponent)
    }

    /// A paired Bluetooth device's port.
    nonisolated static func isBluetooth(_ port: String) -> Bool {
        // PLUGD_BLUETOOTH lets a test's fake adapter stand in for one.
        port.hasPrefix("/dev/cu.") && !isUSB(port) || ProcessInfo.processInfo.environment["PLUGD_BLUETOOTH"] == port
    }

    /// The port picked in Settings if it's there, else a USB adapter, else a Bluetooth one with an adapter-like name,
    /// else any other USB port. `usb` comes from `usbPorts()`.
    nonisolated static func pickPort(_ names: [String], chosen: String, usb: Set<String> = []) -> String? {
        let ports = serialPorts(names)
        if ports.contains(chosen) { return "/dev/" + chosen }
        let bluetooth = ports.first { n in
            let s = n.lowercased().filter { $0.isLetter || $0.isNumber }
            return bluetoothWords.contains { s.contains($0) }
        }
        return (ports.first(where: hasUSBPrefix) ?? bluetooth ?? ports.first { usb.contains($0) }).map { "/dev/" + $0 }
    }

    /// The ports to list for a person to pick, when no adapter is found: every serial port. Empty when one is found.
    nonisolated static func otherPorts(_ names: [String], chosen: String = "", usb: Set<String> = []) -> [String] {
        guard pickPort(names, chosen: chosen, usb: usb) == nil else { return [] }
        return adapterPorts(names)
    }

    /// Without headphones and speakers: a pair of AirPods is not an adapter. One picked before stays picked.
    nonisolated static func adapterPorts(_ names: [String]) -> [String] {
        serialPorts(names).filter { n in
            let s = n.lowercased()
            return !["airpods", "beats", "headphone", "speaker"].contains { s.contains($0) }
        }
    }

    nonisolated static func portSelfTest() -> [String] {
        let mac = ["cu.BLTH", "cu.Bluetooth-Incoming-Port", "cu.debug-console", "cu.wlan-debug", "cu.AlmoayadsAirPodsPro", "tty.OBDLinkMXPlus"]
        var fails: [String] = []
        func check(_ names: [String], _ chosen: String, _ want: String?, usb: Set<String> = []) {
            let got = pickPort(names, chosen: chosen, usb: usb)
            if got != want { fails.append("pickPort(\(names), \"\(chosen)\") = \(got ?? "nil"), want \(want ?? "nil")") }
        }
        check(mac, "", nil)                                                      // AirPods and the Mac's own ports are not adapters
        check(mac + ["cu.OBDLinkMXPlus"], "", "/dev/cu.OBDLinkMXPlus")
        check(mac + ["cu.V-LINK", "cu.usbserial-120"], "", "/dev/cu.usbserial-120") // USB wins: a paired adapter's port stays when it's off
        check(mac + ["cu.vLinkerMC-Android"], "", "/dev/cu.vLinkerMC-Android")
        check(mac + ["cu.usbserial-120"], "cu.AlmoayadsAirPodsPro", "/dev/cu.AlmoayadsAirPodsPro") // a pick in Settings wins
        check(mac + ["cu.OBDLinkMX95783"], "cu.BLTH", "/dev/cu.OBDLinkMX95783")     // the Mac's own port, picked before Plugd hid it
        check(mac + ["cu.usbserial-120"], "cu.Gone", "/dev/cu.usbserial-120")       // a pick that's gone falls back to automatic
        check(mac + ["cu.FTDI-Unknown"], "", "/dev/cu.FTDI-Unknown", usb: ["cu.FTDI-Unknown"])   // an unknown USB chip, found by hardware
        check(mac + ["cu.OBDLinkMXPlus", "cu.FTDI-Unknown"], "", "/dev/cu.OBDLinkMXPlus", usb: ["cu.FTDI-Unknown"]) // Bluetooth by name beats an unknown USB port
        check(mac + ["cu.OBDLinkMXPlus", "cu.usbserial-120"], "", "/dev/cu.usbserial-120") // a known USB prefix beats Bluetooth
        check(mac + ["cu.Konnwei-BT"], "", "/dev/cu.Konnwei-BT")                     // a new Bluetooth word
        if serialPorts(mac) != ["cu.AlmoayadsAirPodsPro"] { fails.append("serialPorts \(serialPorts(mac))") }
        if otherPorts(mac) != [] || otherPorts(mac + ["cu.usbserial-120"]) != [] { fails.append("otherPorts \(otherPorts(mac))") }   // AirPods not offered
        if otherPorts(mac + ["cu.BeatsStudio", "cu.MySpeaker", "cu.Headphones"]) != [] { fails.append("otherPorts offered audio device") }
        if otherPorts(mac + ["cu.CarThing"]) != ["cu.CarThing"] { fails.append("otherPorts drops an unknown port") }
        if !isUSB("/dev/cu.wchusbserial-10") || isUSB("/dev/cu.OBDLinkMXPlus") || !isUSB("/dev/cu.PL2303G-USBtoUART110") || isUSB("tcp:192.168.0.10:35000") { fails.append("isUSB") }
        return fails
    }

    /// A paired Bluetooth adapter keeps its port while it's off or out of range, so it only counts as connected once it answers.
    var bluetoothWaiting: Bool { port.map { !Self.isUSB($0) && !Self.isWiFi($0) } == true && adapter == nil }

    /// Newest first. Each date is read once. Equal dates keep the folder's order, so the list does not reshuffle between polls.
    nonisolated static func newestFirst(_ urls: [URL]) -> [URL] {
        let dated = urls.map { u in ((try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast, u) }
        return dated.enumerated().sorted { $0.element.0 != $1.element.0 ? $0.element.0 > $1.element.0 : $0.offset < $1.offset }.map { $0.element.1 }
    }

    func refreshFiles(copiedIn: Set<String> = []) {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        let all = (try? FileManager.default.contentsOfDirectory(at: filesDir, includingPropertiesForKeys: keys,
                                                                 options: [.skipsHiddenFiles])) ?? []
        let sorted = Self.newestFirst(all)
        // A backup that shows up while FORScan is open was just saved from the car FORScan is connected to.
        let known = Set(files)
        let new = sorted.filter { Self.isBackup($0) && !known.contains($0) }
        let saved = new.map(\.lastPathComponent).filter { !copiedIn.contains($0) }
        if filesLoaded, running, !saved.isEmpty, let log = forscanLog() {
            Task {   // the log can be big: read it off the main thread
                let car = await Task.detached { (try? Data(contentsOf: log)).flatMap { Self.carLabel(log: Self.logLines($0, with: " Vehicle] ")) } }.value
                guard let car else { return }
                for name in saved { backupCars[name] = car }
                checkConnected()
                for name in saved { await offerToNote(name, car: car) }
            }
        }
        filesLoaded = true
        if sorted != files { files = sorted }
    }

    /// Sets `hasConnected` once FORScan's log shows a real car, or a backup was saved from one. Reads the log off the main thread.
    func checkConnected() {
        findCars()
        if hasConnected { return }
        // A label ending in "*" is FORScan's demo car (0.4.0 saved it): it does not count.
        if backupCars.values.contains(where: { !$0.hasSuffix("*") }) { hasConnected = true; return }
        guard let log = forscanLog() else { return }
        // Read the log only when its size changed since the last look: it can be big, and polling calls this.
        let size = fileSize(log)
        guard size != logSizeChecked else { return }
        logSizeChecked = size
        Task {
            let found = await Task.detached {
                (try? Data(contentsOf: log)).map { Engine.carInfo(log: Engine.logLines($0, with: " Vehicle] ")) != nil } ?? false
            }.value
            if found { hasConnected = true }
        }
    }

    nonisolated static func rosettaInstalled() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/arch")
        p.arguments = ["-x86_64", "/usr/bin/true"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    /// True only for a FORScan started from this folder, not one from another Wine setup.
    nonisolated static func forscanRunning(in dir: URL) -> Bool { forscanPid(in: dir) != nil }

    /// The process whose name starts with `named` and whose current folder is `dir`. "Not running" is only
    /// believed when the kernel answered: otherwise lsof is asked. `named` and `pids` are for the self-test.
    nonisolated static func forscanPid(in dir: URL, named: String = "FORScan", among pids: [Int32]? = Proc.all()) -> Int32? {
        // realpath, not resolvingSymlinksInPath: the latter turns /private/tmp into /tmp, the kernel does not.
        guard let real = realpath(dir.path, nil) else { return nil }
        defer { free(real) }
        var name = [CChar](repeating: 0, count: 64), answered = false
        for pid in pids ?? [] where proc_name(pid, &name, 64) > 0 {
            if pid != getpid() { answered = true }
            guard strncmp(name, named, named.utf8.count) == 0 else { continue }
            var info = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            if proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) != size {
                if kill(pid, 0) != 0 { continue }   // it ended, or it is someone else's
                answered = false
                break
            }
            if withUnsafeBytes(of: &info.pvi_cdir.vip_path, { strcmp($0.baseAddress!.assumingMemoryBound(to: CChar.self), real) == 0 }) { return pid }
        }
        if answered { return nil }
        let out = shell("/usr/sbin/lsof", ["-a", "-d", "cwd", "-c", named, "-Fpn"], env: ["LANG": "en_US.UTF-8"]).out
        return pid(inLsof: out, cwd: "n" + String(cString: real))
    }

    /// lsof -Fpn prints "p<pid>" and then that process's "n<folder>".
    nonisolated static func pid(inLsof out: String, cwd: String) -> Int32? {
        var pid: Int32?
        for line in out.split(separator: "\n") {
            if line.first == "p" { pid = Int32(line.dropFirst()) } else if line == cwd { return pid }
        }
        return nil
    }

    // MARK: - Setup

    func setUp() async {
        busy = true
        defer { busy = false; refreshSteps(); readInstalledVersion(); readLicense() }
        do {
            if !native, rosetta != .done { try await installRosetta() }
            if wine != .done { try await installWine() }
            if forscan != .done { try await installForscan() }
        } catch {
            await stopInstallerFetch()
            say("Stopped: \(error.localizedDescription)")
            if error is Blocked {
                if wine != .done { wine = .failed(Blocked.label) } else { forscan = .failed(Blocked.label) }
            }
            // A step still running when the error came (a file error, say) fails with a reason, not back to waiting.
            // A declined license already set its step to waiting, so it is not touched here.
            if case .running = rosetta { rosetta = .failed("Set Up stopped") }
            if case .running = wine { wine = .failed("Set Up stopped") }
            if case .running = forscan { forscan = .failed("Set Up stopped") }
        }
    }

    private func installRosetta() async throws {
        rosetta = .running("Installing Rosetta…")
        var r = await Self.run("/usr/sbin/softwareupdate", ["--install-rosetta", "--agree-to-license"])
        if !Self.rosettaInstalled() {
            // Needs an admin password on some Macs.
            r = await Self.run("/usr/bin/osascript", ["-e",
                "do shell script \"/usr/sbin/softwareupdate --install-rosetta --agree-to-license\" with administrator privileges"])
        }
        guard Self.rosettaInstalled() else {
            rosetta = .failed("Rosetta did not install")
            throw Fail("Rosetta: \(r.out.suffix(300))")
        }
        rosetta = .done
        say("Rosetta ready")
    }

    private func installWine() async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: downloads, withIntermediateDirectories: true)
        let (url, release, sha) = native ? (Self.nativeURL, Self.nativeRelease, Self.nativeSHA256) : (Self.wineURL, Self.wineRelease, Self.wineSHA256)
        let tarball = downloads.appendingPathComponent(native ? "wine-without-rosetta.tar.xz" : "wine.tar.xz")
        if !fm.fileExists(atPath: wineBin.appendingPathComponent("wine").path) {
            // True when the file holds bytes from an earlier try, so a wrong checksum is worth one more download.
            func get(_ from: URL) async throws -> Bool {
                try await download(from, to: tarball, label: "Downloading Wine", sha: sha) { self.wine = .running($0) }
            }
            var from = url
            var reused = fm.isReadableFile(atPath: tarball.path)   // finished before Plugd closed; checked below. One an antivirus app locked is downloaded again
            if !reused {
                do {
                    reused = try await get(url)
                } catch {
                    if error is Blocked { throw error }
                    // The file may have been renamed again; the SHA-256 check below still guards whatever comes back.
                    guard let json = await Self.fetchOnce(release),
                          let moved = Self.wineAsset(inRelease: json, sha: sha), moved != url else { wine = .failed("Download failed"); throw error }
                    say("Wine moved to \(moved.lastPathComponent)")
                    from = moved
                    do {
                        reused = try await get(moved)
                    } catch {
                        if error is Blocked { throw error }
                        wine = .failed("Download failed"); throw error   // red text and "Report This Problem", not back to waiting
                    }
                }
            }
            wine = .running("Checking Wine…")
            var sum = await Self.run("/usr/bin/shasum", ["-a", "256", tarball.path])
            try Blocked.check(tarball)
            if reused, !sum.out.hasPrefix(sha + " ") {
                say("Wine download didn't match, downloading it again")
                try? fm.removeItem(at: tarball)
                do {
                    _ = try await get(from)
                } catch {
                    wine = .failed("Download failed"); throw error
                }
                wine = .running("Checking Wine…")
                sum = await Self.run("/usr/bin/shasum", ["-a", "256", tarball.path])
                try Blocked.check(tarball)
            }
            guard sum.out.hasPrefix(sha + " ") else {
                try? fm.removeItem(at: tarball)
                wine = .failed("Wine download didn't match")
                throw Fail("Wine SHA-256 mismatch: \(sum.out.prefix(64))")
            }
            // FORScan's server is slow, so its installer comes while Wine is unpacked.
            if forscan != .done { installerFetch = Task { try await fetchInstaller() } }
            wine = .running("Unpacking Wine…")
            // Unpack beside the final folder and move it in one step: a full disk must not leave half a Wine that looks installed.
            let wineDir = home.appendingPathComponent("wine"), unpacking = home.appendingPathComponent("wine.unpacking")
            try? fm.removeItem(at: unpacking)
            defer { try? fm.removeItem(at: unpacking) }
            try fm.createDirectory(at: unpacking, withIntermediateDirectories: true)
            let r = await Self.run("/usr/bin/tar", ["-xf", tarball.path, "-C", unpacking.path])
            guard r.code == 0 else {
                try Blocked.check(tarball)
                // The download stays: its checksum was right, so the next try (after a full disk, say) can use it.
                wine = .failed("Unpack failed"); throw Fail("tar: \(r.out.suffix(300))")
            }
            try? fm.removeItem(at: wineDir)
            try fm.moveItem(at: unpacking, to: wineDir)
            _ = await Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", wineApp.path])
            try? fm.removeItem(at: tarball)
            try Blocked.check(wineBin.appendingPathComponent("wine"))
        }
        wine = .running("Creating Windows folder…")
        let r = await wineRun("wineboot", ["--init"])
        guard fm.fileExists(atPath: driveC.path) else { wine = .failed("Wine did not start"); throw Fail("wineboot: \(r.out.suffix(300))") }
        linkFilesDrive()
        // No crash dialogs if a Windows program dies.
        _ = await wineRun("wine", ["reg", "add", "HKCU\\Software\\Wine\\WineDbg", "/v", "ShowCrashDialog", "/t", "REG_DWORD", "/d", "0", "/f"])
        wine = .done
        say("Wine ready")
    }

    nonisolated static let noLink = "No installer link on forscan.org"

    /// Looks up the latest FORScan and downloads its installer, unless it is here already.
    private func fetchInstaller() async throws -> URL {
        let html = try await Self.fetchPage(Self.forscanPage)
        try Task.checkCancellation()
        guard let url = Self.installerLink(String(decoding: html, as: UTF8.self)) else { throw Fail(Self.noLink) }
        let installer = downloads.appendingPathComponent(url.lastPathComponent)
        if !FileManager.default.fileExists(atPath: installer.path) {
            // While Wine is still being set up, FORScan's row stays waiting.
            try await download(url, to: installer, label: "Downloading FORScan") { if self.wine == .done { self.forscan = .running($0) } }
        }
        return installer
    }

    /// Set Up failed: the background download and its curl end before Set Up does.
    private func stopInstallerFetch() async {
        guard let fetch = installerFetch else { return }
        installerFetch = nil
        fetch.cancel()
        let pattern = "curl .*-o " + NSRegularExpression.escapedPattern(for: downloads.appendingPathComponent("FORScanSetup").path)
        // Cancelling a task does not stop curl, and curl may start just after one pkill: repeat until the task has ended.
        let stopper = Task {
            while !Task.isCancelled {
                _ = await Self.run("/usr/bin/pkill", ["-9", "-f", pattern])
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        _ = await fetch.result
        stopper.cancel()
    }

    func installForscan() async throws {
        let fm = FileManager.default
        forscan = .running("Finding the latest FORScan…")
        let fetch = installerFetch
        installerFetch = nil
        let installer: URL
        do {
            if let fetch { installer = try await fetch.value } else { installer = try await fetchInstaller() }
        } catch {
            // An update keeps the installed FORScan: refreshSteps() puts it back to done.
            forscan = .failed(error is Blocked ? Blocked.label : (error as? Fail)?.msg == Self.noLink ? "Download link not found" : Self.siteLabel)
            throw error
        }
        say("Installer: \(installer.lastPathComponent)")

        // Unpack locally to read the license, and as a fallback for the install itself.
        forscan = .running("Reading the license…")
        let unpacked = base.appendingPathComponent("unpacked")
        try? fm.removeItem(at: unpacked)
        defer { try? fm.removeItem(at: unpacked) }
        let ie = await Self.run(Self.innoextract, ["-s", "--language", "eng", "-d", unpacked.path, installer.path])
        guard ie.code == 0 else {
            try Blocked.check(installer)
            try? fm.removeItem(at: installer)   // the next try downloads it again
            forscan = .failed("Could not open the installer"); throw Fail("innoextract: \(ie.out.suffix(300))")
        }
        let eula = (try? String(contentsOf: unpacked.appendingPathComponent("app/FORScan.EndUser.License.txt"), encoding: .utf8))
            ?? "FORScan license file not found in the installer"

        guard await askEula(eula) else {
            forscan = .waiting
            throw Fail("License not accepted")
        }

        // 1. The official installer. Wine 11 crashes inside it today, but try first in case a later Wine fixes it.
        forscan = .running("Running the official installer…")
        // On an update FORScan.exe already exists, so "worked" means the installer wrote a new one.
        let mtime = { (try? fm.attributesOfItem(atPath: self.forscanExe.path)[.modificationDate]) as? Date }
        let before = mtime()
        let official = await wineRun("wine", [installer.path, "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-"], timeout: 120)
        // When it crashes, its helper process hangs on; stop everything in this Wine folder.
        _ = await wineRun("wineserver", ["-k"])
        // A new FORScan.exe is not enough: a crash half way leaves a mixed set of files, and the copy below repairs that.
        if official.code == 0, let after = mtime(), after != before {
            say("Official installer worked")
        } else {
            // 2. Fallback: place the installer's own files, unchanged. Copy over, never delete, so an update keeps anything else in the folder.
            say("Official installer failed under Wine, copying its files instead")
            forscan = .running("Copying FORScan files…")
            let from = unpacked.appendingPathComponent("app"), to = forscanDir
            try await Task.detached { try Self.copyOver(from, to: to) }.value
        }
        if let v = Self.setupVersion(installer.lastPathComponent) {
            try? v.write(to: home.appendingPathComponent("forscan-version.txt"), atomically: true, encoding: .utf8)
        }
        try? fm.removeItem(at: unpacked)
        guard fm.fileExists(atPath: forscanExe.path) else { forscan = .failed("FORScan.exe missing"); throw Fail("FORScan.exe missing") }
        forscan = .done
        say("FORScan ready")
    }

    /// Copies a folder tree over another, replacing files with the same name.
    /// innoextract keeps a trailing space in "FORScan.exe ", which Wine cannot open, so names are trimmed.
    private nonisolated static func copyOver(_ src: URL, to dst: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dst, withIntermediateDirectories: true)
        for name in try fm.contentsOfDirectory(atPath: src.path) {
            let from = src.appendingPathComponent(name), to = dst.appendingPathComponent(name.trimmingCharacters(in: .whitespaces))
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: from.path, isDirectory: &isDir), isDir.boolValue {
                try copyOver(from, to: to)
            } else {
                try? fm.removeItem(at: to)
                try fm.copyItem(at: from, to: to)
            }
        }
    }

    /// Test runs only (--headless-setup).
    var autoAcceptEula = false

    private func askEula(_ text: String) async -> Bool {
        if autoAcceptEula {
            say("License shown to tester: \(text.prefix(60))…")
            return true
        }
        return await withCheckedContinuation { c in
            eulaAnswer = c
            eulaText = text
        }
    }

    func answerEula(_ accepted: Bool) {
        eulaText = nil
        eulaAnswer?.resume(returning: accepted)
        eulaAnswer = nil
    }

    // MARK: - FORScan

    /// Starts Wine's background services ahead of time, and maps COM1 if the adapter changed.
    /// Measured on an M-series Mac: FORScan's process then starts in 0.3 s instead of 2.0 s.
    /// The services use about 95 MB and show no Dock icon. coolWine() stops them when Plugd quits.
    func warmWine() {
        // Not in tests (PLUGD_HOME, PLUGD_PORT): they must not leave Wine running.
        let env = ProcessInfo.processInfo.environment
        guard ready, !running, !busy, warmTask == nil, env["PLUGD_HOME"] == nil, env["PLUGD_PORT"] == nil else { return }
        warmed = true   // set before Wine starts, so quitting in the middle of a warm-up still stops it
        warmTask = Task {
            await mapPort()
            _ = await wineRun("wineserver", ["-p"], timeout: 10)
            _ = await wineRun("wine", ["cmd", "/c", "exit"], timeout: 60)
            warmTask = nil
        }
    }

    /// The newest engine, for AppDelegate: it has to stop Wine even when the window is closed.
    static weak var active: Engine?

    /// Called when Plugd quits: Wine's services go too, unless FORScan is still open.
    func coolWine() {
        guard warmed, !Self.forscanRunning(in: forscanDir) else { return }
        _ = Self.shell(wineBin.appendingPathComponent("wineserver").path, ["-k"], env: wineEnv(), timeout: 5)
    }

    // MARK: - Relay

    /// What COM1 points at when the adapter goes through Relay: a link with a fixed name, so Wine needs no new mapping each time.
    var comLink: URL { base.appendingPathComponent("com1") }
    private var relay: Process?
    /// The adapter the relay was started for. Nil after Plugd was restarted under an open FORScan.
    private var relayPort: String?

    /// Bluetooth adapters (slow to wake) and speeds Wine can't set. Every other adapter keeps its direct port.
    nonisolated static func needsRelay(_ port: String, speed: Int?, bluetooth: Bool) -> Bool {
        if isWiFi(port) { return false }
        return (speed ?? 0) > ELM.wineMax || bluetooth
    }

    /// FORScan is open on another adapter than the one plugged in now.
    var adapterChanged: Bool {
        if let port, Self.isWiFi(port) { return false }   // FORScan talks to it without a COM port
        return mappedPort == comLink.path ? relayPort != nil && relayPort != port : mappedPort != port
    }

    /// Stops any relay we started and waits briefly for it to release the serial port and link.
    private func stopRelay() async {
        guard let old = relay else { relayPort = nil; return }
        relay = nil
        relayPort = nil
        old.terminate()
        if old.isRunning {
            await Task.detached {
                let end = Date().addingTimeInterval(1)
                while old.isRunning, Date() < end { usleep(20_000) }
                if old.isRunning { kill(old.processIdentifier, SIGKILL) }
            }.value
        }
    }

    /// Reads one newline-terminated line from `fd` within `timeout`, returning nil on timeout.
    nonisolated static func readLine(fd: Int32, timeout: TimeInterval, maxBytes: Int = 4096) -> String? {
        var out: [UInt8] = [], buf = [UInt8](repeating: 0, count: 256)
        let end = Date().addingTimeInterval(timeout)
        while Date() < end, out.count < maxBytes {
            let rem = max(1, Int32(end.timeIntervalSinceNow * 1000))
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let r = Darwin.poll(&p, 1, min(rem, 200))
            if r < 0 { if errno == EINTR { continue }; break }
            if r == 0 { continue }
            if (p.revents & Int16(POLLIN)) == 0 { break }
            let want = min(buf.count, maxBytes - out.count)
            let n = read(fd, &buf, want)
            if n < 0 { if errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK { continue }; break }
            if n == 0 { break }
            out += buf[0..<n]
            if let nl = out.firstIndex(of: UInt8(ascii: "\n")) {
                return String(decoding: out[...nl], as: UTF8.self)
            }
        }
        return out.isEmpty ? nil : String(decoding: out, as: UTF8.self)
    }

    /// Starts the relay and waits until FORScan may open it. False: use the direct port.
    private func startRelay(_ port: String) async -> Bool {
        await stopRelay()
        guard Self.needsRelay(port, speed: ELM.speed(port), bluetooth: Self.isBluetooth(port)), let me = Bundle.main.executablePath else { return false }
        let speed = ELM.speed(port) ?? 38400
        let line = Self.isBluetooth(port) ? await Task.detached { ELM.bluetooth(port) }.value : nil
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: me)
        if let line { p.standardInput = FileHandle(fileDescriptor: line.fd, closeOnDealloc: false) }
        p.arguments = ["--relay", line == nil ? port : "-", String(speed), comLink.path, forscanDir.path]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { say("Relay did not start: \(error.localizedDescription)"); return false }
        // One line, or nothing when it ended. It gives up on a silent adapter after 10 s by itself; bound at 20 s.
        let fd = out.fileHandleForReading.fileDescriptor
        let raw = await Task.detached { Self.readLine(fd: fd, timeout: 20) }.value
        let word = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard word == "READY" || word == "SILENT" else {
            say("Relay: \(raw == nil ? "timed out" : word.isEmpty ? "ended" : word)")
            p.terminate()
            if p.isRunning { kill(p.processIdentifier, SIGKILL) }
            return false
        }
        relay = p
        relayPort = port
        say("Relay for \(port) at \(speed): \(word == "READY" && line?.awake != false ? "adapter is awake" : "no answer yet")")
        return true
    }

    nonisolated static func relaySelfTest() -> [String] {
        var fails: [String] = []
        if needsRelay("/dev/cu.usbserial-120", speed: 115200, bluetooth: false) || needsRelay("/dev/cu.usbserial-120", speed: ELM.wineMax, bluetooth: false)
            || needsRelay("/dev/cu.usbserial-120", speed: nil, bluetooth: false) { fails.append("relay for a normal USB adapter") }
        if !needsRelay("/dev/cu.usbserial-120", speed: ELM.wineMax + 1, bluetooth: false)
            || !needsRelay("/dev/cu.usbserial-120", speed: 500_000, bluetooth: false)
            || !needsRelay("/dev/cu.usbserial-120", speed: 2_000_000, bluetooth: false)
            || !needsRelay("/dev/cu.OBDLinkMXPlus", speed: nil, bluetooth: true)
            || !needsRelay("/dev/cu.OBDLinkMXPlus", speed: 38400, bluetooth: true) { fails.append("no relay") }
        if needsRelay("tcp:192.168.0.10:35000", speed: nil, bluetooth: false) { fails.append("relay for Wi-Fi") }
        let out = "p12\nfcwd\nn/other\np34\nfcwd\nn/a b/FORScan\n"
        if pid(inLsof: out, cwd: "n/a b/FORScan") != 34 || pid(inLsof: out, cwd: "n/none") != nil { fails.append("pid(inLsof:)") }
        // forscanPid: a real child, found by its folder (with a space, behind the /var symlink) and its name.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("plugd a \(getpid())")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["10"]
        child.currentDirectoryURL = folder
        do {
            try child.run()
            if forscanPid(in: folder, named: "sleep") != child.processIdentifier { fails.append("forscanPid by folder") }
            if forscanPid(in: folder.deletingLastPathComponent().appendingPathComponent("none"), named: "sleep") != nil { fails.append("forscanPid for a missing folder") }
            if forscanPid(in: folder) != nil { fails.append("forscanPid took a program with another name") }
            // The kernel gives no list, an empty one, or only a process that can't be read: lsof still finds it.
            for pids in [nil, [], [1]] as [[Int32]?] where forscanPid(in: folder, named: "sleep", among: pids) != child.processIdentifier {
                fails.append("forscanPid without the kernel's list \(pids ?? [-1])")
            }
            child.terminate()
            child.waitUntilExit()
        } catch { fails.append("forscanPid child") }
        // readLine: immediate line, multi-line write returns first line only, maxBytes cap, EOF, and timeout.
        var p: [Int32] = [0, 0]
        if pipe(&p) == 0 {
            _ = "READY\n".withCString { Darwin.write(p[1], $0, strlen($0)) }
            if readLine(fd: p[0], timeout: 1)?.trimmingCharacters(in: .whitespacesAndNewlines) != "READY" { fails.append("readLine READY") }
            _ = "SILENT\nextra\n".withCString { Darwin.write(p[1], $0, strlen($0)) }
            if readLine(fd: p[0], timeout: 1)?.trimmingCharacters(in: .whitespacesAndNewlines) != "SILENT" { fails.append("readLine first line") }
            let big = String(repeating: "x", count: 128)
            _ = big.withCString { Darwin.write(p[1], $0, strlen($0)) }
            if readLine(fd: p[0], timeout: 1, maxBytes: 32)?.count != 32 { fails.append("readLine maxBytes") }
            // Drain remaining bytes before testing timeout and EOF.
            _ = readLine(fd: p[0], timeout: 0.1, maxBytes: 128)
            if readLine(fd: p[0], timeout: 0.15) != nil { fails.append("readLine timeout") }
            Darwin.close(p[1])
            if readLine(fd: p[0], timeout: 1) != nil { fails.append("readLine EOF") }
            Darwin.close(p[0])
        } else { fails.append("readLine pipe") }
        return fails
    }

    /// Points COM1 at the adapter, or at the relay's link. Wine reads the port list when it starts, so a change restarts it.
    private func mapPort(relayed: Bool? = nil) async {
        guard let adapter = port, !Self.isWiFi(adapter) else { return }
        let port = relayed ?? Self.needsRelay(adapter, speed: ELM.speed(adapter), bluetooth: Self.isBluetooth(adapter)) ? comLink.path : adapter
        guard port != mappedPort else { return }
        let r = await wineRun("wine", ["reg", "add", "HKLM\\Software\\Wine\\Ports", "/v", "COM1", "/t", "REG_SZ", "/d", port, "/f"])
        _ = await wineRun("wineserver", ["-k"])
        guard r.code == 0 else { say("Could not point COM1 at \(port): \(r.out.suffix(200))"); return }
        mappedPort = port
        say("COM1 → \(port)")
    }

    func openForscan() async {
        guard !running, !busy else { return }   // busy: FORScan is starting or Set Up runs; a second click must not start another Wine
        await stopLive()   // FORScan needs the adapter to itself
        busy = true
        defer { busy = false }
        // A check of the adapter that is still under way has the port, and finds out whether it needs the relay. It ends by itself.
        for _ in 0..<350 where serialBusy { try? await Task.sleep(nanoseconds: 100_000_000) }
        await warmTask?.value   // a warm-up in flight finishes first, so two Wine starts never overlap
        if await launchForscan() { return }
        await pollNow()
        guard !running else { return }   // open after all: stopping Wine now could cut a write short
        say("Starting Wine again and trying once more")
        _ = await wineRun("wineserver", ["-k"], timeout: 10)
        warmed = false
        if await launchForscan() { return }
        await stopRelay()
        if reinstalled {
            showError(L("FORScan still closes right after it opens\n\nSend a report, and we will look into it"))
        } else {
            tell(L("FORScan closed right after it opened\n\nInstall it again to replace its files. Your settings and backups stay"), stays: true, warn: true,
                 action: (L("Install FORScan Again"), { [weak self] in Task { await self?.reinstallForscan() } }))
        }
    }

    /// One start of FORScan. False when it crashed, or did not appear within 60 s.
    private func launchForscan() async -> Bool {
        try? FileManager.default.removeItem(at: comLink)   // left by a crash, it could lead COM1 to a Terminal window
        if let port, Self.isWiFi(port) {
            // FORScan talks to a Wi-Fi adapter itself; there is no COM port to map.
            say("Wi-Fi adapter: in FORScan, set Settings > Connection > Connection type to WiFi")
        } else if port == nil {
            say("No adapter plugged in. FORScan opens but cannot connect")
        } else if let port {
            await mapPort(relayed: await startRelay(port))
        }
        linkFilesDrive()
        forscanLogStart = fileSize(forscanLog())
        changesFound = false
        dropCompareReminder()
        let p = Process()
        p.executableURL = wineBin.appendingPathComponent("wine")
        p.arguments = ["FORScan.exe"]
        p.currentDirectoryURL = forscanDir
        p.environment = wineEnv().merging(["WINEDEBUG": "err+all,fixme-all"]) { $1 }   // why it crashed, for the report
        p.standardOutput = FileHandle.nullDevice
        let said = base.appendingPathComponent("wine-start.txt")
        FileManager.default.createFile(atPath: said.path, contents: nil)
        p.standardError = (try? FileHandle(forWritingTo: said)) ?? FileHandle.nullDevice
        do { try p.run(); say("FORScan starting…") } catch {
            say("Could not start FORScan: \(error.localizedDescription)")
            return false
        }
        var opened: Date?
        // The first start under Rosetta can take 20 s or more.
        for _ in 0..<240 {
            try? await Task.sleep(nanoseconds: 250_000_000)
            let ended = !p.isRunning   // before the poll: `wine` ends together with FORScan, 0 after a normal close
            await pollNow()
            if running {
                if opened == nil { opened = Date(); say("FORScan is open") }
                if Date().timeIntervalSince(opened!) > 5 { return true }   // a crash at the start comes sooner
            } else if ended {
                if opened != nil, p.terminationReason == .exit, p.terminationStatus == 0 { return true }
                say("FORScan ended at the start, code \(p.terminationStatus)")
                break
            }
        }
        if p.isRunning { say("FORScan has not appeared after 60 s") }
        let size = (try? forscanExe.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        say("FORScan.exe has \(size) bytes. Wine said: \(Self.wineSaid((try? String(contentsOf: said, encoding: .utf8)) ?? ""))")
        return false
    }

    /// The part of Wine's output worth a report: no graphics driver notes, at most 40 lines.
    nonisolated static func wineSaid(_ text: String) -> String {
        let lines = text.split(whereSeparator: \.isNewline).filter { !$0.contains("mvk-") && !$0.hasPrefix("\t") }
        return lines.isEmpty ? "nothing" : lines.prefix(40).map { String($0.prefix(200)) }.joined(separator: "\n")
    }

    /// FORScan crashes at every start: fetch the installer again and replace its files, then open it.
    func reinstallForscan() async {
        guard !busy, !running else { return }
        for old in (try? FileManager.default.contentsOfDirectory(at: downloads, includingPropertiesForKeys: nil)) ?? []
        where old.lastPathComponent.hasPrefix("FORScanSetup") { try? FileManager.default.removeItem(at: old) }
        guard await updateForscan() else { return }
        reinstalled = true
        await openForscan()
    }

    func quitForscan() async {
        _ = await wineRun("wineserver", ["-k"])
        warmed = false
        await pollNow()
        say("FORScan closed")
        warmWine()
    }

    // MARK: - Files (drive O:)

    /// Makes the files folder appear in FORScan as drive O:.
    func linkFilesDrive() {
        let fm = FileManager.default
        try? fm.createDirectory(at: filesDir, withIntermediateDirectories: true)
        let dosdevices = prefix.appendingPathComponent("dosdevices")
        guard fm.fileExists(atPath: dosdevices.path) else { return }
        let link = dosdevices.appendingPathComponent(Self.filesDrive).path
        if (try? fm.destinationOfSymbolicLink(atPath: link)) == filesDir.path { return }
        try? fm.removeItem(atPath: link)
        do {
            try fm.createSymbolicLink(atPath: link, withDestinationPath: filesDir.path)
            say("Drive O: → \(filesDir.path)")
        } catch {
            say("Could not create drive O: \(error.localizedDescription)")
        }
    }

    /// Copies files into the shared folder. Never overwrites: a clash gets " 2", " 3"…
    func addFiles(_ urls: [URL]) {
        let fm = FileManager.default
        try? fm.createDirectory(at: filesDir, withIntermediateDirectories: true)
        var added: [String] = []
        for src in urls where (try? src.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            if src.deletingLastPathComponent().standardizedFileURL == filesDir.standardizedFileURL { continue }
            var dst = filesDir.appendingPathComponent(src.lastPathComponent)
            var n = 2
            while fm.fileExists(atPath: dst.path) {
                let stem = src.deletingPathExtension().lastPathComponent, ext = src.pathExtension
                dst = filesDir.appendingPathComponent(ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)")
                n += 1
            }
            do {
                try fm.copyItem(at: src, to: dst)
                added.append(dst.lastPathComponent)
                say("Added O:\\\(dst.lastPathComponent)")
            } catch {
                say("Could not add \(src.lastPathComponent): \(error.localizedDescription)")
                showError(String(format: L("Could not add %@: %@"), src.lastPathComponent, error.localizedDescription))
            }
        }
        refreshFiles(copiedIn: Set(added))
        if let key = added.first(where: { $0.lowercased().hasSuffix(".key") }) {
            tell(String(format: L("License key added as O:\\%@\n\nIn FORScan: click the last icon on the left (About), then Load key, and pick it from the O: drive"), key), stays: true)
        } else if let first = added.first {
            let url = filesDir.appendingPathComponent(first)
            tell(added.count == 1 ? String(format: L("Added: %@"), first) : String(format: L("Files added: %lld"), added.count),
                 action: (L("Show in Finder"), { [weak self] in self?.reveal(url) }))
        }
    }

    func trash(_ url: URL) {
        var there: NSURL?
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: &there)
        } catch {
            return showError(String(format: L("Could not move %@ to the Trash: %@"), url.lastPathComponent, error.localizedDescription))
        }
        let car = backupCars[url.lastPathComponent]
        refreshFiles()
        tell(String(format: L("Moved to the Trash: %@"), url.lastPathComponent), action: there.map { from in
            (L("Undo"), { [weak self] in
                guard let self else { return }
                do { try FileManager.default.moveItem(at: from as URL, to: url) } catch { return self.showError(error.localizedDescription) }
                self.refreshFiles(copiedIn: [url.lastPathComponent])
                self.backupCars[url.lastPathComponent] = car
            })
        })
    }

    func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = L("Choose files for FORScan: license keys, As-Built backups, profiles")
        guard panel.runModal() == .OK else { return }
        addFiles(panel.urls)
    }

    func openFilesFolder() {
        try? FileManager.default.createDirectory(at: filesDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(filesDir)
    }

    func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    // MARK: - Helpers

    /// Each line starts with the time, so a report can be lined up with FORScan's own log.
    /// The app also keeps the lines in Plugd's folder, for a report after a crash. Never makes that folder: Remove took it away.
    func say(_ s: String) {
        let line = "\(Self.clock.string(from: Date())) \(s)"
        log.append(line)
        guard keepsLog else { return }
        let data = Data((line + "\n").utf8)
        guard let h = try? FileHandle(forWritingTo: logNow) else { try? data.write(to: logNow); return }
        _ = try? h.seekToEnd()
        try? h.write(contentsOf: data)
        try? h.close()
    }
    private var logNow: URL { base.appendingPathComponent("plugd-log.txt") }
    var logBefore: URL { base.appendingPathComponent("plugd-log-before.txt") }
    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    func wineEnv() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["WINEPREFIX"] = prefix.path
        env["WINEDEBUG"] = "-all"
        env["MVK_CONFIG_LOG_LEVEL"] = "0"
        if native { env["WINEDLLOVERRIDES"] = "winemenubuilder.exe=d;mscoree=;mshtml=" }   // no offers to install Mono and Gecko, no menu shortcuts
        return env
    }

    func wineRun(_ tool: String, _ args: [String], timeout: TimeInterval = 300) async -> (code: Int32, out: String) {
        await Self.run(wineBin.appendingPathComponent(tool).path, args, env: wineEnv(), timeout: timeout)
    }

    nonisolated static let siteLabel = "Could not reach forscan.org"

    /// One bounded, cache-ignoring HTTP GET. Returns non-empty body only on HTTP 200.
    nonisolated static func fetchOnce(_ url: URL, timeout: TimeInterval = 15) async -> Data? {
        let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return nil }
        return data
    }

    /// A small web page. One dropped connection must not end Set Up (report #98, a TLS error), so: 3 tries, then curl.
    nonisolated static func fetchPage(_ url: URL, wait: UInt64 = 2_000_000_000) async throws -> Data {
        var last: Error = Fail("No answer from \(url.host ?? "")")
        for attempt in 1...3 {
            try Task.checkCancellation()
            do {
                let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                let (data, resp) = try await URLSession.shared.data(for: req)
                if (resp as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty { return data }
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                last = Fail(code == 200 ? "\(url.host ?? "") sent an empty reply" : "\(url.host ?? "") answered \(code)")
            } catch {
                if Task.isCancelled { throw CancellationError() }
                last = error
            }
            if attempt < 3 { try await Task.sleep(nanoseconds: wait) }
        }
        try Task.checkCancellation()
        let r = await run("/usr/bin/curl", ["-fsSL", "--proto", "=https", "--proto-redir", "=https", "--max-time", "30", url.absoluteString] + proxyArgs(url), timeout: 40)
        if r.code == 0, !r.out.isEmpty { return Data(r.out.utf8) }
        let e = last as NSError
        throw Fail("\(last.localizedDescription) (\(e.domain) \(e.code), curl \(r.code))")
    }

    /// Tests fetchPage's retries (503 -> empty 200 -> 200 OK), failure reporting after 3 tries + curl, and cancellation.
    nonisolated static func fetchPageSelfTest() -> [String] {
        func serve(_ replies: [String]) -> (port: UInt16, close: () -> Void)? {
            let s = socket(AF_INET, SOCK_STREAM, 0)
            guard s >= 0 else { return nil }
            var addr = sockaddr_in()
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_addr.s_addr = inet_addr("127.0.0.1")
            addr.sin_port = 0
            let bound = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
            }
            guard bound == 0, listen(s, 8) == 0 else { Darwin.close(s); return nil }
            var len = socklen_t(MemoryLayout<sockaddr_in>.size)
            _ = withUnsafeMutablePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(s, $0, &len) }
            }
            let port = UInt16(bigEndian: addr.sin_port)
            let lock = NSLock()
            nonisolated(unsafe) var closed = false
            let closeOnce: @Sendable () -> Void = {
                lock.lock(); defer { lock.unlock() }
                if !closed { closed = true; Darwin.close(s) }
            }
            Thread.detachNewThread {
                var buf = [UInt8](repeating: 0, count: 1024)
                for reply in replies {
                    let c = accept(s, nil, nil)
                    if c < 0 { break }
                    _ = read(c, &buf, buf.count)
                    _ = reply.withCString { Darwin.write(c, $0, strlen($0)) }
                    Darwin.close(c)
                }
                closeOnce()
            }
            return (port, closeOnce)
        }
        var fails: [String] = []
        // 1. Retries past 503 and empty 200, succeeds on attempt 3.
        if let srv = serve([
            "HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
            "HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
            "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok",
        ]) {
            let url = URL(string: "http://127.0.0.1:\(srv.port)/")!
            let done = DispatchSemaphore(value: 0)
            nonisolated(unsafe) var got: String?
            Task.detached { got = (try? await fetchPage(url, wait: 10_000_000)).map { String(decoding: $0, as: UTF8.self) }; done.signal() }
            if done.wait(timeout: .now() + 5) == .timedOut || got != "ok" { fails.append("fetchPage retry got \(got ?? "nil")") }
            srv.close()
        } else { fails.append("fetchPage test server 1") }
        // 2. Three 500s fall through to curl (which rejects http:// via --proto =https) and report both errors.
        if let srv = serve(Array(repeating: "HTTP/1.1 500 Error\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", count: 3)) {
            let url = URL(string: "http://127.0.0.1:\(srv.port)/")!
            let done = DispatchSemaphore(value: 0)
            nonisolated(unsafe) var errMsg = ""
            Task.detached {
                do { _ = try await fetchPage(url, wait: 10_000_000) } catch { errMsg = error.localizedDescription }
                done.signal()
            }
            if done.wait(timeout: .now() + 5) == .timedOut || !errMsg.contains("answered 500") || !errMsg.contains("curl ") {
                fails.append("fetchPage failure message: \(errMsg)")
            }
            srv.close()
        } else { fails.append("fetchPage test server 2") }
        // 3. Cancellation stops immediately without running curl.
        let cancelDone = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var wasCancelled = false
        let t = Task.detached {
            do { _ = try await fetchPage(URL(string: "http://127.0.0.1:1/")!, wait: 10_000_000) }
            catch is CancellationError { wasCancelled = true }
            catch {}
            cancelDone.signal()
        }
        t.cancel()
        if cancelDone.wait(timeout: .now() + 3) == .timedOut || !wasCancelled { fails.append("fetchPage did not respect cancellation") }
        // 4. fetchOnce: returns body on 200, nil on 404 or empty 200.
        if let srv = serve([
            "HTTP/1.1 200 OK\r\nContent-Length: 4\r\nConnection: close\r\n\r\nbody",
            "HTTP/1.1 404 Not Found\r\nContent-Length: 3\r\nConnection: close\r\n\r\nerr",
            "HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
        ]) {
            let url = URL(string: "http://127.0.0.1:\(srv.port)/")!
            let done = DispatchSemaphore(value: 0)
            nonisolated(unsafe) var results: [String?] = []
            Task.detached {
                for _ in 0..<3 { results.append((await fetchOnce(url, timeout: 3)).map { String(decoding: $0, as: UTF8.self) }) }
                done.signal()
            }
            if done.wait(timeout: .now() + 5) == .timedOut || results != ["body", nil, nil] { fails.append("fetchOnce got \(results)") }
            srv.close()
        } else { fails.append("fetchOnce test server") }
        return fails
    }

    /// `sha`: the caller checks the finished file against it, so a part may be kept for the next try.
    /// Returns true when curl continued an earlier part.
    @discardableResult
    private func download(_ url: URL, to file: URL, label: String, sha: String? = nil, progress: @escaping (String) -> Void) async throws -> Bool {
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = "HEAD"
        let total = (try? await URLSession.shared.data(for: req).1.expectedContentLength) ?? -1
        // The SHA in the name keeps a part of another Wine version out.
        let tmp = file.appendingPathExtension(sha.map { "\($0.prefix(8)).part" } ?? "part")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // The curl of a Plugd that quit keeps running: stop it, so two never write one file.
        _ = await Self.run("/usr/bin/pkill", ["-9", "-f", Self.curlWriting(tmp.path)])
        // A part an antivirus app locked would fail every later try.
        if sha == nil || !FileManager.default.isReadableFile(atPath: tmp.path) { try? FileManager.default.removeItem(at: tmp) }
        var resumed = false
        let watcher = Task { @MainActor in
            while !Task.isCancelled {
                let size = (try? FileManager.default.attributesOfItem(atPath: tmp.path)[.size] as? Int64) ?? 0
                if total > 0 {
                    progress(String(format: L("Downloading… %lld%% of %lld MB"), min(99, Int(Double(size) / Double(total) * 100)), Int(total / 1_000_000)))
                } else {
                    progress(String(format: L("Downloading… %lld MB"), Int(size / 1_000_000)))
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        defer { watcher.cancel() }
        // curl often dies part way (exit 56, "Connection reset by peer"): try again, resuming the partial file.
        var r = (code: Int32(0), out: "")
        for attempt in 1...6 {
            let resuming = ((try? FileManager.default.attributesOfItem(atPath: tmp.path)[.size] as? Int64) ?? 0) > 0
            var args = ["-fsSL", "--proto", "=https", "--proto-redir", "=https", "--connect-timeout", "30",
                        "--speed-limit", "1024", "--speed-time", "30", "-o", tmp.path, url.absoluteString]
            if resuming { args += ["-C", "-"]; resumed = true }
            args += Self.proxyArgs(url)
            r = await Self.run("/usr/bin/curl", args, timeout: 3600)
            if r.code == 0 { break }
            let next = Self.retryDownload(code: r.code, resuming: resuming)
            if next.restart { try? FileManager.default.removeItem(at: tmp) }
            guard next.retry, attempt < 6 else { break }
            say("\(label): connection lost, trying again")
            try await Task.sleep(nanoseconds: UInt64(2 * attempt) * 1_000_000_000)
        }
        guard r.code == 0 else {
            if !Self.keepPart(code: r.code, checked: sha != nil) { try? FileManager.default.removeItem(at: tmp) }
            throw Fail("\(label) failed: \(r.out.suffix(200))")
        }
        try Blocked.check(tmp)
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: tmp, to: file)
        return resumed
    }

    /// `pkill -f` pattern for a curl that writes to `path`.
    nonisolated static func curlWriting(_ path: String) -> String {
        "curl .*-o " + NSRegularExpression.escapedPattern(for: path) + " "
    }

    /// After a failed download: keep the part only after network trouble, and only when a checksum will prove the result.
    nonisolated static func keepPart(code: Int32, checked: Bool) -> Bool {
        checked && retryDownload(code: code, resuming: false).retry
    }

    /// The proxy from System Settings, which curl does not look at by itself.
    /// shortcut: a proxy script (PAC) is not run, only a fixed HTTP or SOCKS proxy works; use URLSession for the download if someone needs it.
    nonisolated static func proxyArgs(_ url: URL, settings: CFDictionary? = CFNetworkCopySystemProxySettings()?.takeRetainedValue()) -> [String] {
        guard let settings, let list = CFNetworkCopyProxiesForURL(url as CFURL, settings).takeRetainedValue() as? [[String: Any]], let p = list.first,
              let type = p[kCFProxyTypeKey as String] as? String, let host = p[kCFProxyHostNameKey as String] as? String,
              let port = p[kCFProxyPortNumberKey as String] as? Int else { return [] }
        return ["--proxy", (type == kCFProxyTypeSOCKS as String ? "socks5h" : "http") + "://\(host):\(port)"]
    }

    /// Whether to try curl again after exit `code`, and whether to delete the partial file first.
    /// 33, or 22 (HTTP error) while resuming, means the server cannot resume: start over. Other codes fail at once.
    nonisolated static func retryDownload(code: Int32, resuming: Bool) -> (retry: Bool, restart: Bool) {
        if code == 33 || (code == 22 && resuming) { return (true, true) }
        // Network trouble and timeouts. A 404 is exit 22 and is not retried, so installWine's fallback link check still runs at once.
        return ([5, 6, 7, 16, 18, 28, 35, 52, 55, 56, 92] as [Int32]).contains(code) ? (true, false) : (false, false)
    }

    static func downloadSelfTest() -> [String] {
        let cases: [(code: Int32, resuming: Bool, retry: Bool, restart: Bool)] = [
            (56, true, true, false), (28, false, true, false), (6, false, true, false), (33, false, true, true),
            (22, true, true, true), (22, false, false, false), (1, false, false, false)]
        var fails: [String] = []
        // Files folder order: newest first, equal dates keep their order, a missing file (no date) goes last.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-newest-\(getpid())")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let (old, newer) = (Date(timeIntervalSince1970: 1_000), Date(timeIntervalSince1970: 2_000))
        var urls: [URL] = []
        for (name, date) in [("a.abt", old), ("b.abt", newer), ("c.abt", old), ("d.abt", newer)] {
            let u = dir.appendingPathComponent(name)
            try? Data().write(to: u)
            try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: u.path)
            urls.append(u)
        }
        urls.append(dir.appendingPathComponent("gone.abt"))
        if Engine.newestFirst(urls).map(\.lastPathComponent) != ["b.abt", "d.abt", "a.abt", "c.abt", "gone.abt"] { fails.append("newestFirst order") }
        for c in cases {
            let d = retryDownload(code: c.code, resuming: c.resuming)
            if d.retry != c.retry || d.restart != c.restart { fails.append("retryDownload(\(c.code), resuming \(c.resuming)) \(d)") }
        }
        if !keepPart(code: 56, checked: true) || keepPart(code: 56, checked: false) || keepPart(code: 23, checked: true) { fails.append("keepPart") }
        let path = "/Users/a (1)/Application Support/Plugd/x.part"
        let line = "/usr/bin/curl -fsSL -o \(path) https://x"
        if line.range(of: curlWriting(path), options: .regularExpression) == nil
            || line.range(of: curlWriting(path + ".other"), options: .regularExpression) != nil { fails.append("curlWriting") }
        let web = URL(string: "https://forscan.org")!
        if proxyArgs(web, settings: ["HTTPSEnable": 1, "HTTPSProxy": "10.0.0.1", "HTTPSPort": 7890] as CFDictionary) != ["--proxy", "http://10.0.0.1:7890"] { fails.append("https proxy") }
        if proxyArgs(web, settings: ["SOCKSEnable": 1, "SOCKSProxy": "127.0.0.1", "SOCKSPort": 1080] as CFDictionary) != ["--proxy", "socks5h://127.0.0.1:1080"] { fails.append("socks proxy") }
        if !proxyArgs(web, settings: [:] as CFDictionary).isEmpty { fails.append("proxy without one") }
        return fails
    }

    nonisolated static var innoextract: String {
        Bundle.main.resourceURL!.appendingPathComponent("bin/innoextract").path
    }

    nonisolated static func shell(_ exe: String, _ args: [String], env: [String: String]? = nil,
                                  timeout: TimeInterval = 300) -> (code: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        if let env { p.environment = env }
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        do { try p.run() } catch { return (-1, error.localizedDescription) }
        var stop: [Int32] = [-1, -1]
        let hasStop = Darwin.pipe(&stop) == 0
        defer {
            if hasStop { Darwin.close(stop[0]); Darwin.close(stop[1]) }
        }
        nonisolated(unsafe) var data = Data()
        let readDone = DispatchSemaphore(value: 0)
        let readFd = pipe.fileHandleForReading.fileDescriptor
        let stopReadFd = stop[0]
        DispatchQueue.global(qos: .utility).async {
            var buf = [UInt8](repeating: 0, count: 4096)
            while true {
                if hasStop {
                    var fds = [pollfd(fd: readFd, events: Int16(POLLIN), revents: 0),
                               pollfd(fd: stopReadFd, events: Int16(POLLIN), revents: 0)]
                    let r = Darwin.poll(&fds, 2, -1)
                    if r < 0 { if errno == EINTR { continue }; break }
                    if fds[1].revents != 0 { break }
                    if (fds[0].revents & Int16(POLLIN)) == 0 { break }
                }
                let n = Darwin.read(readFd, &buf, buf.count)
                if n > 0 { data.append(contentsOf: buf[0..<n]) }
                else if n < 0 && errno == EINTR { continue }
                else { break }
            }
            _ = pipe
            readDone.signal()
        }
        if done.wait(timeout: .now() + timeout) == .timedOut {
            p.terminate()
            if done.wait(timeout: .now() + 2) == .timedOut, p.isRunning, p.processIdentifier > 0 {
                kill(p.processIdentifier, SIGKILL)
            }
        }
        p.waitUntilExit()
        // Programs it started (Wine's helpers) can keep the pipe open after it exits; don't wait on them forever.
        guard readDone.wait(timeout: .now() + 5) == .success else {
            if hasStop {
                var b: UInt8 = 1
                _ = Darwin.write(stop[1], &b, 1)
                _ = readDone.wait(timeout: .now() + 2)
            }
            return (p.terminationStatus, "(output still open after exit)")
        }
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    nonisolated static func run(_ exe: String, _ args: [String], env: [String: String]? = nil,
                                timeout: TimeInterval = 300) async -> (code: Int32, out: String) {
        await Task.detached { shell(exe, args, env: env, timeout: timeout) }.value
    }
}

/// A file Plugd just downloaded is gone or can't be read. An antivirus app does that to Wine (AVG, reports #83 and #84).
struct Blocked: LocalizedError {
    static let label = "An antivirus app blocked the download"
    let file: String
    var errorDescription: String? { "\(file) was removed or locked right after the download, by an antivirus app?" }
    /// Throws when the file is gone or can't be opened for reading.
    static func check(_ url: URL) throws {
        guard let h = try? FileHandle(forReadingFrom: url) else { throw Blocked(file: url.lastPathComponent) }
        try? h.close()
    }

    static func selfTest() -> [String] {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-blocked-\(getpid())")
        defer { try? FileManager.default.removeItem(at: f) }
        var fails: [String] = []
        if (try? check(f)) != nil { fails.append("Blocked: a missing file passed") }
        try? Data("x".utf8).write(to: f)
        if (try? check(f)) == nil { fails.append("Blocked: a normal file failed") }
        chmod(f.path, 0)
        if (try? check(f)) != nil { fails.append("Blocked: a locked file passed") }
        return fails
    }
}

struct Fail: LocalizedError {
    let msg: String
    init(_ m: String) { msg = m }
    var errorDescription: String? { msg }
}
