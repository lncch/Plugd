import AppKit
import Foundation
import IOKit

/// FORScan's Extended license, read from the Wine registry. `expires == nil` means the free standard license.
/// The car FORScan connected to, as sent with a "Did it work?" answer.
struct CarInfo: Equatable, Codable {
    let model: String
    let year: String?
}

/// One code on one car in the code history. `count` is the number of days the code showed up on.
struct CodeSeen: Codable, Equatable {
    var first: Date
    var last: Date
    var count: Int
}

struct License: Equatable {
    let expires: Date?

    var daysLeft: Int? {
        expires.map { Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: $0).day ?? 0 }
    }
}

extension Engine {
    // MARK: - Adapter

    /// Called after every poll. Reads the adapter when it appears or when FORScan lets go of it.
    func pollChanged(oldPort: String?, wasRunning: Bool) {
        if port != oldPort {
            if let oldPort { unplugged = (oldPort, chip, adapter) }
            adapter = nil
            noAnswer = false
            // Unplugged: the codes that were read stay on screen, to look up indoors. The next adapter may be in another car.
            if case .ok = codes, port == nil {} else {
                codes = nil
                codesCheckedAt = nil
                freeze = nil
                readiness = nil
                permanent = []
            }
            chip = nil
            usbName = nil
            liveError = nil   // live readings start again by themselves with the next adapter
            if let port {
                Task {
                    let usb = await Task.detached { Self.isUSB(port) ? Self.usbDevices() : [] }.value
                    if self.port == port { chip = Self.usbChip(in: usb); usbName = Self.usbName(in: usb) }
                }
            }
            if port != nil { Task { await probeAdapter() } }
            if port != nil, warmed || warmTaskRunning { warmWine() }   // a new adapter: map COM1 now, not at Open
        }
        if wasRunning && !running {
            readLicense()
            remindToCompare()
            showIfCarSilent()   // both before askIfItWorked(), which clears where this session's log starts
            askIfItWorked()
            checkConnected()
            Task { await probeAdapter(waitForRelease: true) }
        }
    }

    /// Waits briefly for a dying relay (up to its 300 ms watcher window) to release the port.
    /// Returns true once `isHeld()` is false, or false if still held after all attempts or cancelled.
    nonisolated static func waitPortFree(attempts: Int = 5, delayNs: UInt64 = 150_000_000, isHeld: @Sendable () -> Bool) async -> Bool {
        for attempt in 0..<max(1, attempts) {
            if Task.isCancelled { return false }
            if !isHeld() { return true }
            if attempt + 1 < attempts { try? await Task.sleep(nanoseconds: delayNs) }
        }
        return false
    }

    /// Reads the adapter's ELM version and the car's battery voltage.
    func probeAdapter(waitForRelease: Bool = false) async {
        // Plugd's own use of the port would look like another program: no in-use check then.
        guard let port, !running, !serialBusy, !busy else { return }
        let held = await Task.detached {
            waitForRelease ? !(await Self.waitPortFree { Self.portHeld(port) }) : Self.portHeld(port)
        }.value
        guard self.port == port, !running, !serialBusy, !busy else { return }
        portHeld = held
        guard canUseAdapter else { return }
        serialBusy = true
        defer { serialBusy = false }
        let info = await Task.detached { ELM.probe(port) }.value
        guard self.port == port else { return }   // the adapter changed while it answered
        adapter = info
        noAnswer = info == nil && !Self.isWiFi(port)
        if let info, info.lowBattery, info.inCar { note(Event.battery, car: carID, volts: info.volts) }
        say(info.map { "Adapter: \($0.version), battery \($0.volts ?? "?")\(ELM.speed(port).map { ", speed \($0)" } ?? "")" } ?? "Adapter at \(port) did not answer (\(ELM.failure))")
    }

    func checkCodes() async {
        guard let port, !running, !serialBusy, !busy else { return }   // Plugd's own use of the port: no in-use check
        let held = await Task.detached { Self.portHeld(port) }.value
        guard self.port == port, !running, !serialBusy, !busy else { return }
        portHeld = held
        guard canUseAdapter else { return }
        serialBusy = true
        defer { serialBusy = false }
        codes = .checking
        freeze = nil
        readiness = nil
        permanent = []
        let log = forscanLog()
        let (result, frame, ready, kept, last, vin) = await Task.detached {
            let r = ELM.readCodes(port)
            let last = log.flatMap { try? Data(contentsOf: $0) }.flatMap { Engine.carLabel(log: Engine.logLines($0, with: " Vehicle] ")) }
            return (r.codes, r.freeze, r.readiness, r.permanent, last, r.vin)
        }.value
        // The adapter was unplugged or changed meanwhile: drop the answer, and don't leave "checking" up.
        guard self.port == port else { if codes == .checking { codes = nil }; return }
        codes = result
        freeze = frame
        readiness = ready
        permanent = kept
        let car = Self.carRead(vin: vin, chosen: self.car, last: last, in: cars)
        codesCar = car
        recognize(vin: vin)
        codesCheckedAt = Date()
        if result != .failed(ELM.noCar), liveError == ELM.noCar { liveError = nil }   // the car answers now
        switch result {
        case .ok(let s, let p):
            let all = s + p.filter { !s.contains($0) }
            if !all.isEmpty { codeHistory[car ?? ""] = Self.mergeHistory(codeHistory[car ?? ""] ?? [:], codes: all, now: Date()) }
            note(all.isEmpty ? Event.clean : Event.codes, car: car, codes: all, volts: adapter?.volts)
            say("Engine codes: \(s.isEmpty ? "none stored" : s.joined(separator: ", "))\(p.isEmpty ? "" : ", pending \(p.joined(separator: ", "))")")
        case .failed(let m): say("Code check: \(m)")
        case .checking: break
        }
    }

    /// The last check as plain text, to send to a garage, in the owner's language.
    nonisolated static func codesReport(stored: [String], pending: [String], freeze: ELM.Freeze?, readiness: ELM.Readiness?, volts: String?, car: String? = nil, units: Units = .now, permanent: [String] = [], at: Date? = nil) -> String {
        var lines = [L("Engine codes, read by Plugd")]
        // The model without the end of the VIN: this text goes to other people.
        let about = [car?.components(separatedBy: " · ").first { !$0.isEmpty && !$0.hasPrefix("added ") }, at?.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: OS.westernDigits))].compactMap { $0 }
        if !about.isEmpty { lines += [about.joined(separator: ", "), ""] }
        let line = { (code: String, kind: String) in "\(code) (\(L(kind))): \(CodeRow.meaning(code, car: car))" }
        lines += stored.map { line($0, "Stored") } + pending.filter { !stored.contains($0) }.map { line($0, "Pending") } + permanent.map { line($0, "Permanent") }
        if stored.isEmpty && pending.isEmpty && permanent.isEmpty { lines.append(L("No codes")) }
        if let freeze {
            lines.append("")
            lines.append(String(format: L("What the engine was doing when %@ was set"), freeze.code) + ":")
            lines += ELM.pids.compactMap { pid in freeze.values[pid.id].map { "  \(pid.title): \(pid.format($0, units)) \(L(pid.shownUnit(units)))" } }
        }
        if let readiness {
            lines.append("")
            lines.append(L(readiness.light ? "Check engine light is on" : "Check engine light is off"))
            lines.append(String(format: L("Self-checks: %lld of %lld finished"), readiness.done.count, readiness.done.count + readiness.waiting.count))
            if !readiness.waiting.isEmpty { lines.append(L("Waiting") + ": " + readiness.waiting.map { L($0) }.joined(separator: ", ")) }
        }
        if let volts { lines += ["", L("Battery") + ": " + OS.volts(volts)] }
        return lines.joined(separator: "\n")
    }

    /// The text for the Copy button, once a check has worked.
    var codesText: String? {
        guard case .ok(let s, let p) = codes else { return nil }
        return Self.codesReport(stored: s, pending: p, freeze: freeze, readiness: readiness, volts: adapter?.volts, car: codesCar, permanent: permanent, at: codesCheckedAt)
    }

    /// Adds one check's codes to one car's history. A code counts once per day, so pressing Check again adds nothing.
    nonisolated static func mergeHistory(_ old: [String: CodeSeen], codes: [String], now: Date, calendar: Calendar = .current) -> [String: CodeSeen] {
        var history = old
        for code in codes {
            guard var seen = history[code] else { history[code] = CodeSeen(first: now, last: now, count: 1); continue }
            if !calendar.isDate(seen.last, inSameDayAs: now) { seen.count += 1 }
            seen.last = now
            history[code] = seen
        }
        return history
    }

    /// "New" the first day Plugd reads a code on this car, then "Seen on 3 days since 12 Nov".
    /// The text is picked by count (1, 2, more), like "file"/"files", so English and Arabic both read right.
    nonisolated static func seenText(_ seen: CodeSeen, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(seen.first, inSameDayAs: now) { return L("New") }
        let since = seen.first.formatted(.dateTime.day().month().locale(OS.westernDigits))
        switch seen.count {
        case ...1: return String(format: L("First seen %@"), since)
        case 2: return String(format: L("Seen on 2 days since %@"), since)
        default: return String(format: L("Seen on %lld days since %@"), seen.count, since)
        }
    }

    static func historySelfTest() -> [String] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let day1 = Date(timeIntervalSince1970: 1_762_939_200), later = day1.addingTimeInterval(3600), day2 = day1.addingTimeInterval(86_400)
        var fails: [String] = []
        var h = mergeHistory([:], codes: ["P0133", "P1450"], now: day1, calendar: cal)
        if h["P0133"] != CodeSeen(first: day1, last: day1, count: 1) { fails.append("history new code") }
        h = mergeHistory(h, codes: ["P0133"], now: later, calendar: cal)
        if h["P0133"] != CodeSeen(first: day1, last: later, count: 1) { fails.append("history same day counted twice") }
        h = mergeHistory(h, codes: ["P0133", "P0300"], now: day2, calendar: cal)
        if h["P0133"] != CodeSeen(first: day1, last: day2, count: 2) { fails.append("history next day") }
        if h["P1450"] != CodeSeen(first: day1, last: day1, count: 1) { fails.append("history changed a code that was not read") }
        if h["P0300"]?.count != 1 || h.count != 3 { fails.append("history second code") }
        if mergeHistory(h, codes: [], now: day2, calendar: cal) != h { fails.append("history with no codes") }
        let back = try? JSONDecoder().decode([String: [String: CodeSeen]].self, from: JSONEncoder().encode(["Ford Focus · VIN …12345": h]))
        if back?["Ford Focus · VIN …12345"] != h { fails.append("history JSON round trip") }
        if !codesReport(stored: ["P1450"], pending: [], freeze: nil, readiness: nil, volts: nil, car: "Ford Focus · VIN …12345").contains(L("Fuel vapour (EVAP) system cannot release the fuel tank vacuum")) {
            fails.append("report lacks the Ford meaning")
        }
        if !codesReport(stored: ["P1450"], pending: [], freeze: nil, readiness: nil, volts: nil, car: "Mazda 3 · VIN …12345").contains("P1450 (\(L("Stored"))): " + L(DTC.system("P1450"))) {
            fails.append("report shows a Ford meaning on a Mazda")
        }
        // The seen text: compared with L(), so the test passes in Arabic too.
        let since = day1.formatted(.dateTime.day().month().locale(OS.westernDigits))
        if seenText(CodeSeen(first: day1, last: later, count: 1), now: later, calendar: cal) != L("New") { fails.append("seenText new") }
        if seenText(CodeSeen(first: day1, last: day1, count: 1), now: day2, calendar: cal) != String(format: L("First seen %@"), since) { fails.append("seenText 1 day") }
        if seenText(CodeSeen(first: day1, last: day2, count: 2), now: day2, calendar: cal) != String(format: L("Seen on 2 days since %@"), since) { fails.append("seenText 2 days") }
        if seenText(CodeSeen(first: day1, last: day2, count: 5), now: day2, calendar: cal) != String(format: L("Seen on %lld days since %@"), 5, since) { fails.append("seenText 5 days") }
        // A Mazda in FORScan's log: the label names it, and Ford meanings stay hidden.
        let mazda = carLabel(log: "2026-10-22 12:40:00.000 [Mazda Vehicle] MAZDA 3 Skyactiv ( 2019 MY ), VIN: JM1*********12345\r\n")
        if mazda != "MAZDA 3 · VIN …12345" { fails.append("carLabel Mazda \(mazda ?? "nil")") }
        if DTC.fordMeaning("P1450", car: mazda) != nil { fails.append("Ford meaning for a Mazda in the log") }
        let ford = carLabel(log: "[Ford Vehicle] Ford Focus 1.0L ( 2018 MY ), VIN: 1FA*********11111\r\n")
        if DTC.fordMeaning("P1450", car: ford) == nil { fails.append("no Ford meaning for a Ford in the log") }
        return fails
    }

    static func reportSelfTest() -> [String] {
        let text = codesReport(stored: ["P0133"], pending: ["P0133", "P0300"], freeze: ELM.Freeze(code: "P0133", values: [0x0D: 80]),
                               readiness: ELM.Readiness([0x81, 0x07, 0x65, 0x04]), volts: "12.6 V", car: "Ford Focus · VIN …12345", units: .metric, permanent: ["P0420"])
        let want = ["P0133 (\(L("Stored"))): ", "P0300 (\(L("Pending"))): ", "P0420 (\(L("Permanent"))): ", L("Speed") + ": 80 " + L("km/h"), L("Check engine light is on"),
                    String(format: L("Self-checks: %lld of %lld finished"), 6, 7), L("Waiting") + ": " + L("Evaporative system"), L("Battery") + ": " + OS.volts("12.6 V"), "\nFord Focus"]
        var fails = want.filter { !text.contains($0) }.map { "report lacks \($0.debugDescription)" }
        if text.contains("12345") { fails.append("report shows the end of the VIN") }
        if text.components(separatedBy: "P0133 (").count != 2 { fails.append("report lists P0133 twice") }
        if !codesReport(stored: [], pending: [], freeze: nil, readiness: nil, volts: nil).contains(L("No codes")) { fails.append("empty report") }
        return fails
    }

    /// Clears the engine's codes, then reads them again so the page shows what the car says now.
    func clearCodes() async {
        guard let port, !running, !serialBusy, !busy else { return }   // Plugd's own use of the port: no in-use check
        let held = await Task.detached { Self.portHeld(port) }.value
        guard self.port == port, !running, !serialBusy, !busy else { return }
        portHeld = held
        guard canUseAdapter else { return }
        serialBusy = true
        var had: [String] = []
        if case .ok(let s, let p) = codes { had = s + p.filter { !s.contains($0) } }
        codes = .checking
        let error = await Task.detached { ELM.clearCodes(port) }.value
        serialBusy = false
        // The adapter changed meanwhile: drop the answer, and don't leave "checking" up.
        guard self.port == port else { if codes == .checking { codes = nil }; return }
        say(error.map { "Clear codes: \($0)" } ?? "Engine codes cleared")
        if let error {
            codes = .failed(error)
        } else {
            note(Event.cleared, car: codesCar, codes: had)
            await checkCodes()
            // The re-read didn't start (another program took the port): don't leave "Talking to the car…" up.
            if codes == .checking { codes = nil }
        }
    }

    /// FORScan, or any other program, must not be holding the port.
    var canUseAdapter: Bool {
        port != nil && !portHeld && !running && !serialBusy && !busy
    }

    /// Another program has the port open. Checked in poll(), not on every redraw.
    /// `link` is the relay's: while it exists and points to a live pty, the relay holds the adapter,
    /// and only Wine next to it on the link counts. A broken symlink falls through to checking `port`.
    /// When the kernel can't say, lsof is asked: "free" is never a guess. `pids` is for the self-test.
    nonisolated static func portHeld(_ port: String?, link: String = "", among pids: [Int32]? = Proc.all()) -> Bool {
        // The test emulator (PLUGD_PORT) always holds its own pty open, so skip the check there.
        guard let port, port.hasPrefix("/dev/"), ProcessInfo.processInfo.environment["PLUGD_PORT"] == nil else { return false }
        if !link.isEmpty, let tty = try? FileManager.default.destinationOfSymbolicLink(atPath: link),
           FileManager.default.fileExists(atPath: tty) {
            if let n = Proc.holders(tty, among: pids) { return n > 1 }
            let r = shell("/usr/sbin/lsof", ["-w", "-t", "--", tty])
            return lsofPIDCount(code: r.code, out: r.out) > 1
        }
        if let n = Proc.holders(port, among: pids) { return n > 0 }
        let r = shell("/usr/sbin/lsof", ["-w", "-t", "--", port])
        return lsofHeld(code: r.code, out: r.out)
    }

    /// Number of processes in a successful `lsof -w -t` call, without Plugd itself: it keeps a Bluetooth adapter's port open.
    nonisolated static func lsofPIDCount(code: Int32, out: String) -> Int {
        guard code == 0 else { return 0 }
        return out.split(whereSeparator: \.isNewline).compactMap { Int32($0) }.filter { $0 != getpid() }.count
    }

    /// lsof exits 0 when a process has the port open, 1 when none does. Its warnings go to the same output,
    /// so only lines that are process ids count.
    nonisolated static func lsofHeld(code: Int32, out: String) -> Bool {
        lsofPIDCount(code: code, out: out) > 0
    }

    static func portHeldSelfTest() -> [String] {
        var fails: [String] = []
        if lsofHeld(code: 1, out: "lsof: usage: lsof [-?hlnNOPRstUvVX] [-A A] [-c c] [-d s] [-F f] [-g [s]] [-i [i]] [-k k] [-m m]") { fails.append("lsof usage text counted as held") }
        if lsofHeld(code: 1, out: "") { fails.append("empty lsof answer counted as held") }
        if !lsofHeld(code: 0, out: "1234\n") { fails.append("lsof pid not counted as held") }
        if lsofPIDCount(code: 1, out: "1234\n5678\n") != 0 { fails.append("lsofPIDCount counted pids on non-zero exit") }
        if lsofPIDCount(code: 0, out: "lsof: warning\n1234\n5678\n") != 2 { fails.append("lsofPIDCount missed pids") }
        if lsofHeld(code: 0, out: "\(getpid())\n") { fails.append("Plugd's own port counted as held") }
        var master: Int32 = 0, slave: Int32 = 0
        var name = [CChar](repeating: 0, count: 128)
        if openpty(&master, &slave, &name, nil, nil) == 0 {
            let tty = String(cString: name)
            let link = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-held-\(getpid())").path
            unlink(link)
            _ = symlink(tty, link)
            var others: [Process] = []
            defer {
                others.forEach { $0.terminate(); $0.waitUntilExit() }
                unlink(link)
                close(master); close(slave)
            }
            // The PLUGD_PORT test emulator switches the check off.
            let checks = ProcessInfo.processInfo.environment["PLUGD_PORT"] == nil
            func holder() {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/sleep")
                p.arguments = ["10"]
                p.standardInput = FileHandle(fileDescriptor: slave, closeOnDealloc: false)
                do { try p.run(); others.append(p) } catch { fails.append("port holder did not start") }
            }
            if Proc.holders(tty) != 0 || portHeld(tty) { fails.append("Plugd's own port counted as held") }
            holder()
            if Proc.holders(tty) != 1 || checks && !portHeld(tty) { fails.append("another program's port not counted as held") }
            if checks && portHeld(tty, link: link) { fails.append("the relay alone counted as held") }
            for pids in [nil, [], [1, getpid()]] as [[Int32]?] where Proc.holders(tty, among: pids) != nil {
                fails.append("an unreadable process list answered \(pids ?? [-1])")
            }
            if checks && (!portHeld(tty, among: []) || portHeld(tty, link: link, among: [])) { fails.append("lsof fallback") }
            holder()
            if Proc.holders(tty, room: 1) != 2 { fails.append("two holders, small file list") }
            if checks && !portHeld(tty, link: link) { fails.append("Wine beside the relay not counted as held") }
        } else { fails.append("openpty") }
        // A broken com1 symlink must not mask a held port or crash.
        let broken = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-broken-\(getpid())").path
        unlink(broken)
        _ = symlink("/dev/ttys_does_not_exist_99999", broken)
        defer { unlink(broken) }
        if portHeld("/dev/null_does_not_exist_99999", link: broken) { fails.append("portHeld true for missing port and broken link") }
        // waitPortFree: immediately free, frees on 3rd try, stays held, cancellation.
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var waitFails: [String] = []
        Task.detached {
            if !(await waitPortFree(attempts: 3, delayNs: 5_000_000) { false }) { waitFails.append("waitPortFree immediate") }
            let lock = NSLock()
            nonisolated(unsafe) var tries = 0
            let freed = await waitPortFree(attempts: 5, delayNs: 5_000_000) {
                lock.lock(); defer { lock.unlock() }
                tries += 1
                return tries < 3
            }
            if !freed || tries != 3 { waitFails.append("waitPortFree 3rd try: freed=\(freed) tries=\(tries)") }
            if await waitPortFree(attempts: 2, delayNs: 5_000_000, isHeld: { true }) { waitFails.append("waitPortFree stayed held") }
            let t = Task.detached { await waitPortFree(attempts: 10, delayNs: 500_000_000) { true } }
            t.cancel()
            if await t.value { waitFails.append("waitPortFree cancelled") }
            sem.signal()
        }
        if sem.wait(timeout: .now() + 3) == .timedOut { fails.append("waitPortFree timed out") } else { fails += waitFails }
        return fails
    }

    /// The USB-serial chip inside the adapter, from its USB vendor id.
    nonisolated static func usbChip() -> String? {
        usbChip(in: usbDevices())
    }

    /// What Plugd reads from one USB device's registry entry.
    struct USBDevice: Sendable {
        let vendor: Int?
        let name: String?

        init(_ property: (String) -> Any?) {
            vendor = (property("idVendor") as? NSNumber)?.intValue
            name = property("USB Product Name") as? String
        }
    }

    /// Every entry of the registry's USB plane, in the order `ioreg -p IOUSB` lists them.
    nonisolated static func usbDevices() -> [USBDevice] {
        var iter: io_iterator_t = 0
        guard IORegistryCreateIterator(kIOMainPortDefault, "IOUSB", IOOptionBits(kIORegistryIterateRecursively), &iter) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iter) }
        var found: [USBDevice] = []
        while case let entry = IOIteratorNext(iter), entry != 0 {
            defer { IOObjectRelease(entry) }
            found.append(USBDevice { IORegistryEntryCreateCFProperty(entry, $0 as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() })
        }
        return found
    }

    /// "OBDLink EX", when the adapter's USB plug says it. Most say only "USB Serial".
    nonisolated static func usbName(in devices: [USBDevice]) -> String? {
        devices.lazy.compactMap { $0.name.flatMap { adapterName($0.trimmingCharacters(in: CharacterSet(charactersIn: " \""))) } }.first
    }

    /// An adapter's own name, or nil when it has no brand in it. Without the port's "cu.", "-Android" and a serial number at the end.
    nonisolated static func adapterName(_ s: String) -> String? {
        let name = s.replacingOccurrences(of: #"^(/dev/)?cu\.|-Android$|[ _-]*\d{4,}$"#, with: "", options: .regularExpression)
        let plain = name.lowercased().filter { $0.isLetter || $0.isNumber }
        return bluetoothWords.contains { plain.contains($0) && plain != "elm327" } ? cut(name, 60) : nil
    }

    nonisolated static func usbChip(in devices: [USBDevice]) -> String? {
        let chips = [0x1A86: "CH340", 0x0403: "FTDI", 0x10C4: "CP210x", 0x067B: "PL2303"]
        return devices.lazy.compactMap { $0.vendor.flatMap { chips[$0] } }.first
    }

    /// Where the chip's maker publishes its macOS driver.
    nonisolated static func driverURL(_ chip: String) -> URL? {
        let pages = [
            "CH340": "https://www.wch-ic.com/downloads/CH34XSER_MAC_ZIP.html",
            "FTDI": "https://ftdichip.com/drivers/vcp-drivers/",
            "CP210x": "https://www.silabs.com/developers/usb-to-uart-bridge-vcp-drivers",
            "PL2303": "https://apps.apple.com/app/pl2303-serial/id1624835354",
        ]
        return pages[chip].flatMap(URL.init(string:))
    }

    /// An adapter chip is on USB but macOS made no serial port for it: its driver is missing.
    /// The chip has to be seen on two polls in a row, because the port shows up a moment after the plug goes in.
    func checkDriver() {
        // A Wi-Fi choice has no USB adapter to look for: never show a driver warning for it.
        guard port == nil, Settings.adapterPort != Settings.wifiChoice else {
            if driverMissing != nil { driverMissing = nil }
            chipWithoutPort = nil
            return
        }
        Task {
            let fake = ProcessInfo.processInfo.environment["PLUGD_USB_CHIP"]   // test hook
            let seen = fake != nil ? fake : await Task.detached { Self.usbChip() }.value
            guard port == nil, Settings.adapterPort != Settings.wifiChoice else { return }
            let missing = seen != nil && seen == chipWithoutPort ? seen : nil
            if driverMissing != missing { driverMissing = missing }
            chipWithoutPort = seen
        }
    }

    nonisolated static func driverSelfTest() -> [String] {
        var fails: [String] = []
        // Records with the registry's own keys and types.
        func dev(_ vendor: Int?, _ name: String? = nil) -> USBDevice {
            var entry: [String: Any] = [:]
            if let vendor { entry["idVendor"] = NSNumber(value: vendor) }
            if let name { entry["USB Product Name"] = name as NSString }
            return USBDevice { entry[$0] }
        }
        let usb = dev(6790, "USB Serial"), apple = dev(1452, "Apple Internal Keyboard"), hub = dev(1507, "USB2.0 Hub")
        for (devices, want) in [([usb], "CH340"), ([apple], nil), ([apple, dev(1659)], "PL2303"), ([dev(1027)], "FTDI"), ([dev(4292)], "CP210x"),
                                ([apple, hub, dev(1027), usb], "FTDI"), ([usb, dev(1027)], "CH340"), ([dev(nil, "USB Serial"), dev(nil)], nil),
                                ([dev(nil), usb], "CH340"), ([], nil)] as [([USBDevice], String?)]
        where usbChip(in: devices) != want { fails.append("usbChip \(devices.map { $0.vendor ?? -1 }): \(usbChip(in: devices) ?? "nil")") }
        for (devices, want) in [([usb], nil), ([usb, dev(nil, "OBDLink EX")], "OBDLink EX"), ([apple, hub, dev(1027), dev(1027, "OBDLink EX")], "OBDLink EX"),
                                ([dev(6790)], nil), ([apple], nil), ([dev(nil, "vLinker FS"), dev(1027, "OBDLink EX")], "vLinker FS"), ([], nil)] as [([USBDevice], String?)]
        where usbName(in: devices) != want { fails.append("usbName \(devices.map { $0.name ?? "-" }): \(usbName(in: devices) ?? "nil")") }
        for (s, want) in [("/dev/cu.OBDLinkMX95783", "OBDLinkMX"), ("cu.vLinkerMC-Android", "vLinkerMC"), ("OBDLink EX r2.0", "OBDLink EX r2.0"), ("?", nil), ("cu.usbserial-120", nil), ("ELM327", nil), ("cu.AirPodsPro", nil)]
        where adapterName(s) != want { fails.append("adapterName \(s): \(adapterName(s) ?? "nil")") }
        for chip in ["CH340", "FTDI", "CP210x", "PL2303"] where driverURL(chip) == nil { fails.append("driverURL \(chip)") }
        if driverURL("Nope") != nil { fails.append("driverURL for an unknown chip") }
        return fails
    }

    // MARK: - License

    func readLicense() {
        guard let reg = try? String(contentsOf: prefix.appendingPathComponent("user.reg"), encoding: .utf8) else {
            license = nil
            return
        }
        let f = Self.isoFormatter("yyyy-MM-dd")
        license = License(expires: Self.forscanRegistry(reg)["ExpirationDate"].flatMap(f.date))
    }

    /// FORScan writes Gregorian dates; the Mac may use another calendar (e.g. Hijri).
    nonisolated static func isoFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    /// Values under one key of a Wine .reg file; by default HKCU\Software\Astech\FORScan in user.reg.
    nonisolated static func forscanRegistry(_ reg: String, key: String = #"Software\\Astech\\FORScan"#) -> [String: String] {
        var values: [String: String] = [:]
        // system.reg is over 3 MB: go straight to the key instead of splitting all of it.
        guard let start = reg.hasPrefix("[\(key)]") ? reg.startIndex : reg.range(of: "\n[\(key)]", options: .literal).map({ reg.index(after: $0.lowerBound) }) else { return [:] }
        let end = reg.range(of: "\n[", options: .literal, range: start..<reg.endIndex)?.lowerBound ?? reg.endIndex
        for line in reg[start..<end].split(separator: "\n") {
            guard line.hasPrefix("\""), line.hasSuffix("\""), let eq = line.range(of: "\"=\"") else { continue }
            values[String(line[line.index(after: line.startIndex)..<eq.lowerBound])] = String(line[eq.upperBound...].dropLast())
        }
        return values
    }

    // MARK: - FORScan updates

    nonisolated static func installerLink(_ page: String) -> URL? {
        page.range(of: #"download/FORScanSetup[0-9.]+\.release\.exe"#, options: .regularExpression)
            .map { URL(string: String(page[$0]), relativeTo: forscanPage)!.absoluteURL }
    }

    nonisolated static func setupVersion(_ name: String) -> String? {
        name.range(of: #"(?<=FORScanSetup)[0-9.]+(?=\.release\.exe)"#, options: .regularExpression).map { String(name[$0]) }
    }

    nonisolated static func older(_ a: String, _ b: String) -> Bool { a.compare(b, options: .numeric) == .orderedAscending }

    /// Deletes the installers in `folder` that are older than the newest one. `.part` downloads and other files stay.
    nonisolated static func removeOldInstallers(in folder: URL) {
        let installers = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasSuffix(".release.exe") }
            .compactMap { name in Self.setupVersion(name).map { (name, $0) } }
        guard let newest = installers.map(\.1).max(by: Self.older) else { return }
        for (name, version) in installers where Self.older(version, newest) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    static func oldInstallersSelfTest() -> [String] {
        var fails: [String] = []
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("plugd-old-installers-\(getpid())")
        defer { try? fm.removeItem(at: root) }
        let dir = root.appendingPathComponent("downloads"), empty = root.appendingPathComponent("empty")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: empty, withIntermediateDirectories: true)
        let kept = ["FORScanSetup2.3.10.release.exe", "FORScanSetup2.3.9.release.exe.part", "notes.txt"]
        for name in kept + ["FORScanSetup2.3.9.release.exe"] { try? Data().write(to: dir.appendingPathComponent(name)) }
        removeOldInstallers(in: dir)
        if ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).sorted() != kept.sorted() { fails.append("old installers not removed") }
        removeOldInstallers(in: empty)   // an empty folder is fine
        if !((try? fm.contentsOfDirectory(atPath: empty.path)) ?? []).isEmpty { fails.append("empty folder") }
        return fails
    }

    func readInstalledVersion() {
        guard forscan == .done else { installedVersion = nil; return }
        if let v = try? String(contentsOf: home.appendingPathComponent("forscan-version.txt"), encoding: .utf8) {
            installedVersion = v.trimmingCharacters(in: .whitespacesAndNewlines)
            return
        }
        // 0.2.x did not write that file, but the installer it used is still in downloads.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: downloads.path)) ?? []
        installedVersion = names.compactMap(Self.setupVersion).max(by: Self.older)
    }

    func checkForscanUpdate() async {
        guard let html = await Self.fetchOnce(Self.forscanPage),
              let link = Self.installerLink(String(decoding: html, as: UTF8.self)) else { return }
        latestVersion = Self.setupVersion(link.lastPathComponent)
    }

    var updateAvailable: Bool {
        guard let installedVersion, let latestVersion else { return false }
        return Self.older(installedVersion, latestVersion)
    }

    @discardableResult func updateForscan() async -> Bool {
        // Never with FORScan open: stopping it in the middle of a write can leave a module unusable.
        guard !busy, !running else { say("Update skipped: FORScan is open or Plugd is busy"); return false }
        busy = true
        defer { busy = false; refreshSteps(); readInstalledVersion() }
        await warmTask?.value   // a warm-up in flight would start Wine beside the installer
        do {
            try await installForscan()
            say("FORScan updated to \(latestVersion ?? "the latest version")")
            return true
        } catch {
            say("Update stopped: \(error.localizedDescription)")
            // A declined license leaves the step at waiting: that is a choice, not an error to show.
            if forscan != .waiting { showError(String(format: L("FORScan was not updated: %@"), error.localizedDescription)) }
            return false
        }
    }

    // MARK: - Backups

    var backups: [URL] { files.filter(Self.isBackup) }

    nonisolated static func isBackup(_ url: URL) -> Bool { ["abt", "ab"].contains(url.pathExtension.lowercased()) }

    /// The current car's backups, and those Plugd can't tell the car of.
    var carBackups: Int { Self.carBackups(backups.map(\.lastPathComponent), of: car.id, cars: backupCars) }

    nonisolated static func carBackups(_ names: [String], of id: String, cars: [String: String]) -> Int {
        names.filter { id.isEmpty || cars[$0].map { $0 == id } ?? true }.count
    }

    /// The backup reminder is due: no backup of this car yet, not turned off, not shown since Plugd started.
    nonisolated static func remindBackup(backups: Int, on: Bool, reminded: Bool) -> Bool { backups == 0 && on && !reminded }

    /// After FORScan closed: a new backup would show what was changed. Not without an older backup to compare with, not when this
    /// session's changes were already found, and not together with "Did it work?". A backup saved in the session doesn't count:
    /// people save one before they change something.
    nonisolated static func remindCompare(backups: Int, on: Bool, found: Bool, asking: Bool) -> Bool { backups > 0 && on && !found && !asking }

    func remindToCompare() {
        let asking = Settings.on("askWorked") && !UserDefaults.standard.bool(forKey: askedWorkedKey)
        guard let start = forscanLogStart, let url = forscanLog() else { return }
        Task {
            guard await Task.detached(operation: { Self.sessionCar(url, from: start) }).value != nil, !running,
                  Self.remindCompare(backups: carBackups, on: Settings.on("remindBackup"), found: changesFound, asking: asking) else { return }
            tell(Note(title: L("Did you change any settings?"), detail: L("Save a backup in FORScan, and Plugd will show what is different"), asks: true, stays: true,
                      action: (L("Open FORScan"), { [weak self] in Task { await self?.openForscan() } })))
        }
    }

    /// The answer came, or FORScan is open again.
    func dropCompareReminder() { notes.removeAll { $0.title == L("Did you change any settings?") } }

    /// Open FORScan from the window: the backup reminder first when it is due. It never stops FORScan from opening.
    func openForscanOrRemind() {
        if prompt == nil, Self.remindBackup(backups: carBackups, on: Settings.on("remindBackup"), reminded: backupReminded.contains(car.id)) {
            backupReminded.insert(car.id)
            prompt = .backup
        } else {
            Task { await openForscan() }
        }
    }

    /// "Ford Mondeo · VIN …23456" from the last car in FORScan's log. FORScan logs it on connect as
    /// "[Ford Vehicle] Ford Mondeo EVOS … ( 2021 MY ), VIN: 1FA*********23456", with the VIN already masked.
    nonisolated static func carLabel(log: String) -> String? {
        for line in log.split(whereSeparator: \.isNewline).reversed() {
            guard !isDemoCar(line), let v = line.range(of: " Vehicle] "), let vin = line.range(of: ", VIN: ", options: .backwards),
                  v.upperBound <= vin.lowerBound else { continue }
            let model = line[v.upperBound..<vin.lowerBound].split(separator: " ").prefix(2).joined(separator: " ")
            let tail = line[vin.upperBound...].trimmingCharacters(in: .whitespaces).suffix(5)
            if !model.isEmpty, tail.count == 5 { return "\(model) · VIN …\(tail)" }
        }
        return nil
    }

    /// FORScan's demo car has a VIN ending in "*" ("FOR*********"). A real masked VIN ends in digits or letters.
    nonisolated static func isDemoCar(_ line: Substring) -> Bool {
        guard let vin = line.range(of: ", VIN: ", options: .backwards) else { return false }
        return line[vin.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("*")
    }

    /// Model (first 2 words, as in `carLabel`) and model year of the last car in FORScan's log. Never the VIN.
    nonisolated static func carInfo(log: String) -> CarInfo? {
        for line in log.split(whereSeparator: \.isNewline).reversed() {
            guard !isDemoCar(line), let v = line.range(of: " Vehicle] "), let vin = line.range(of: ", VIN: ", options: .backwards),
                  v.upperBound <= vin.lowerBound else { continue }
            let car = line[v.upperBound..<vin.lowerBound]
            let model = car.split(separator: " ").prefix(2).joined(separator: " ")
            guard !model.isEmpty else { continue }
            let year = car.range(of: #"\(\s*(19|20)\d\d MY\s*\)"#, options: .regularExpression)
                .map { String(car[$0].filter(\.isNumber)) }
            return CarInfo(model: model, year: year)
        }
        return nil
    }

    static func carInfoSelfTest() -> [String] {
        let log = "2026-10-22 12:40:00.000 [Ford Vehicle] Ford Focus 1.0L 2018 ( 2018 MY ), VIN: 1FA*********11111\r\n"
            + "2026-10-22 12:42:20.677 [Ford Vehicle] Ford Mondeo EVOS EcoBoost 2.0L 2023 ( 2021 MY ), VIN: 1FA*********23456\r\n"
        var fails: [String] = []
        if carInfo(log: log) != CarInfo(model: "Ford Mondeo", year: "2021") { fails.append("carInfo \(String(describing: carInfo(log: log)))") }
        if carInfo(log: "no car here\n") != nil { fails.append("carInfo without a car") }
        if carInfo(log: "[Mazda Vehicle] Mazda 3 Skyactiv, VIN: JM1*********12345\n") != CarInfo(model: "Mazda 3", year: nil) { fails.append("carInfo without a year") }
        // FORScan's demo car (VIN "FOR*********") is never a real car: it is skipped, and an earlier real car is still found.
        let real = "[Ford Vehicle] Ford Mondeo EVOS EcoBoost 2.0L 2023 ( 2021 MY ), VIN: 1FA*********23456\r\n"
        let demo = "[Ford Vehicle] Ford Focus Zetec 1.8L 2002 MY, VIN: FOR*********\r\n"
        let want = CarInfo(model: "Ford Mondeo", year: "2021")
        if carInfo(log: demo) != nil || carLabel(log: demo) != nil { fails.append("demo car counted") }
        if carInfo(log: real + demo) != want || carLabel(log: real + demo) != "Ford Mondeo · VIN …23456" { fails.append("real car before the demo not found") }
        if carInfo(log: demo + real) != want || carLabel(log: demo + real) != "Ford Mondeo · VIN …23456" { fails.append("real car after the demo not found") }
        return fails
    }

    // MARK: - Remove

    /// Moves Wine, FORScan and FORScan's settings to the Trash, where they can be put back. Files and backups stay.
    func removeSetup() async {
        guard !busy, !running else { return }
        busy = true
        defer { busy = false }
        await stopLive()
        await warmTask?.value                      // a warm-up in flight would start Wine again from the folder
        _ = await wineRun("wineserver", ["-k"])   // nothing may run from the folder while it moves
        warmed = false
        do {
            for url in Self.removeTargets(base: base, filesDir: filesDir) { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }
            say("Moved Wine and FORScan to the Trash")
        } catch {
            showError(String(format: L("Could not move Wine and FORScan to the Trash: %@"), error.localizedDescription))
        }
        mappedPort = nil
        license = nil
        installedVersion = nil
        wine = .waiting; forscan = .waiting   // an old red "failed" text means nothing once the folder is gone
        refreshSteps()
        await pollNow()
    }

    /// What Remove moves to the Trash: the base folder, or what is in it when the files folder is inside it (tests, PLUGD_HOME).
    /// Never the files folder, a folder that holds it, or anything in it, after following symbolic links.
    nonisolated static func removeTargets(base: URL, filesDir: URL) -> [URL] {
        // Lower case: the Mac's disk ignores case, so "plugd" and "Plugd" are the same folder.
        let real = { (u: URL) in u.standardizedFileURL.resolvingSymlinksInPath().pathComponents.map { $0.lowercased() } }
        let files = real(filesDir), home = real(base)
        let candidates = files.starts(with: home) && files != home
            ? ((try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [])
            : [base].filter { FileManager.default.fileExists(atPath: $0.path) }
        return candidates.filter { let p = real($0); return !p.starts(with: files) && !files.starts(with: p) }
    }

    static func removeSelfTest() -> [String] {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("plugd-remove-\(getpid())")
        defer { try? fm.removeItem(at: root) }
        let base = root.appendingPathComponent("Support/Plugd"), docs = root.appendingPathComponent("Documents/Plugd")
        for d in ["prefix/Files", "wine", "Files"].map(base.appendingPathComponent) + [docs] {
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        }
        try? fm.createSymbolicLink(at: base.appendingPathComponent("o"), withDestinationURL: base.appendingPathComponent("Files"))
        try? fm.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: base)
        let names = { (files: URL) in Set(removeTargets(base: base, filesDir: files).map(\.lastPathComponent)) }
        var fails: [String] = []
        if removeTargets(base: base, filesDir: docs).map(\.path) != [base.path] { fails.append("removeTargets real layout") }
        if names(base.appendingPathComponent("Files")) != ["prefix", "wine"] { fails.append("removeTargets test layout \(names(base.appendingPathComponent("Files")))") }
        if names(base.appendingPathComponent("files")) != ["prefix", "wine"] { fails.append("removeTargets files folder in other case") }
        if names(root.appendingPathComponent("link/Files")) != ["prefix", "wine"] { fails.append("removeTargets files folder through a link") }
        if names(base.appendingPathComponent("prefix/Files")) != ["wine", "Files", "o"] { fails.append("removeTargets files folder two levels deep") }
        if !names(base).isEmpty { fails.append("removeTargets files folder is the base folder") }
        if !names(root).isEmpty { fails.append("removeTargets base folder inside the files folder") }
        return fails
    }

    // MARK: - Problem report

    /// Writes a report with Plugd's and FORScan's logs, with the license key and hardware id removed.
    /// Plugd's and FORScan's logs with the license key, hardware id, VINs and user name removed.
    /// The files are read and redacted off the main thread: a big FORScan log takes seconds, and the window would hang.
    func reportText() async -> String {
        await reportWithIdentifiers().report
    }

    /// Reads FORScan's log once off the main thread, returning both the redacted report and the extracted identifiers.
    func reportWithIdentifiers() async -> (report: String, ids: [String], names: [String]) {
        let info = Bundle.main.infoDictionary
        let head = """
        Plugd \(info?["CFBundleShortVersionString"] ?? "?") (\(info?["CFBundleVersion"] ?? "?")) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
        Rosetta \(native ? "not used" : rosetta == .done ? "yes" : "no") · Wine \(wine == .done ? "yes" : "no") · FORScan \(installedVersion ?? "not installed")
        Adapter: \(port ?? "none") \(driverMissing.map { "(no driver for \($0))" } ?? "")\(chip ?? "") \(adapter?.version ?? "") \(adapter?.volts ?? "")
        Other ports: \(otherPorts.count) · COM1: \(mappedPort ?? "none")
        License: \(license?.expires == nil ? "standard" : "extended")
        My car shows: \(stage) · Language: \(Bundle.main.preferredLocalizations.first ?? "?")

        --- Plugd log ---
        \(log.joined(separator: "\n"))
        """
        let regFile = prefix.appendingPathComponent("user.reg"), flog = forscanLog(), before = logBefore
        return await Task.detached {
            // After a crash or a freeze, the log that matters is the one from before Plugd was opened again.
            let old = (try? String(contentsOf: before, encoding: .utf8)).map { "\n\n--- Plugd log, the time before ---\n" + Self.lastLines($0, 300) } ?? ""
            var r = Self.reportWithIdentifiers(head + old, regFile: regFile, flog: flog)
            if let crash = Self.lastCrash() { r.report += "\n\n--- Last Plugd crash ---\n" + crash }
            return r
        }.value
    }

    /// Where Plugd last crashed, from the file macOS keeps about it: the reason and the steps in the code. Nil when it did not
    /// crash in the last 7 days. The code steps are not passed through `redact`, which would take their long names for keys.
    nonisolated static func lastCrash(in dir: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports"),
                                      id: String? = Bundle.main.bundleIdentifier, now: Date = Date()) -> String? {
        let day = { (u: URL) in (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("Plugd") && $0.pathExtension == "ips" && now.timeIntervalSince(day($0)) < 7 * 86_400 }
            .sorted { day($0) > day($1) }
        for file in files {
            // One line of JSON about the file, then the crash itself as JSON.
            guard let parts = (try? String(contentsOf: file, encoding: .utf8))?.split(separator: "\n", maxSplits: 1), parts.count == 2,
                  let about = try? JSONSerialization.jsonObject(with: Data(parts[0].utf8)) as? [String: Any], about["bundleID"] as? String == id,
                  let crash = try? JSONSerialization.jsonObject(with: Data(parts[1].utf8)) as? [String: Any] else { continue }
            let images = crash["usedImages"] as? [[String: Any]] ?? [], threads = crash["threads"] as? [[String: Any]] ?? []
            let thread = (crash["faultingThread"] as? Int).flatMap { threads.indices.contains($0) ? threads[$0] : nil }
            let frames = crash["lastExceptionBacktrace"] as? [[String: Any]] ?? thread?["frames"] as? [[String: Any]] ?? []
            let steps = frames.prefix(40).map { f -> String in
                let image = (f["imageIndex"] as? Int).flatMap { images.indices.contains($0) ? images[$0]["name"] as? String : nil } ?? "?"
                return "\(image) \(f["symbol"] as? String ?? "") +\(f["symbolLocation"] as? Int ?? f["imageOffset"] as? Int ?? 0)"
            }
            let exception = crash["exception"] as? [String: Any] ?? [:]
            let said = (crash["asi"] as? [String: [String]] ?? [:]).values.flatMap { $0 }.joined(separator: "\n")
            return (["\(about["timestamp"] ?? "?") · Plugd \(about["app_version"] ?? "?") (\(about["build_version"] ?? "?")) · \(about["slice_uuid"] ?? "?")",
                     "\(exception["type"] ?? "?") \(exception["signal"] ?? "")", redact(String(said.prefix(2000)), secrets: [])] + steps)
                .filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return nil
    }

    nonisolated static func lastCrashSelfTest() -> [String] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-crash-\(getpid())")
        defer { try? FileManager.default.removeItem(at: dir) }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let long = "$s7SwiftUI" + String(repeating: "a", count: 50)
        try? (#"{"bundleID":"x.plugd","timestamp":"today","app_version":"1.2","build_version":"3","slice_uuid":"u"}"# + "\n"
            + #"{"exception":{"type":"EXC_CRASH","signal":"SIGABRT"},"asi":{"lib":["Fatal error: \#(NSUserName())"]},"faultingThread":0,"#
            + #""threads":[{"frames":[{"imageIndex":0,"imageOffset":42},{"imageIndex":1,"symbol":"\#(long)","symbolLocation":7},{"imageIndex":9}]}],"#
            + #""usedImages":[{"name":"Plugd"},{"name":"SwiftUI"}]}"#).write(to: dir.appendingPathComponent("Plugd-1.ips"), atomically: true, encoding: .utf8)
        try? "not a crash".write(to: dir.appendingPathComponent("Plugd-2.ips"), atomically: true, encoding: .utf8)
        var fails: [String] = []
        let want = "today · Plugd 1.2 (3) · u\nEXC_CRASH SIGABRT\nFatal error: [user]\nPlugd  +42\nSwiftUI \(long) +7\n?  +0"
        if lastCrash(in: dir, id: "x.plugd") != want { fails.append("lastCrash \(lastCrash(in: dir, id: "x.plugd") ?? "nil")") }
        if lastCrash(in: dir, id: "other") != nil { fails.append("lastCrash of another app") }
        if lastCrash(in: dir, id: "x.plugd", now: Date() + 8 * 86_400) != nil { fails.append("lastCrash older than 7 days") }
        return fails
    }

    /// `head` plus the end of FORScan's log, redacted. Slow on a big log: never call it on the main thread.
    nonisolated static func reportText(_ head: String, regFile: URL, flog: URL?) -> String {
        reportWithIdentifiers(head, regFile: regFile, flog: flog).report
    }

    nonisolated static func reportWithIdentifiers(_ head: String, regFile: URL, flog: URL?) -> (report: String, ids: [String], names: [String]) {
        var r = head
        var logged: (ids: [String], names: [String]) = ([], [])
        if let flog, let data = try? Data(contentsOf: flog) {
            // The ids and names come from the whole log: the lines that carry them may be cut below.
            logged = loggedIdentifiers(data)
            r += "\n\n--- FORScan log, last 1500 lines ---\n" + lastLines(data, 1500)
        }
        return (redact(r, secrets: secrets(regFile) + logged.ids, names: logged.names), logged.ids, logged.names)
    }

    /// The hardware ids (8+ characters) and computer names (6+) that FORScan logged in `log`, from every line.
    nonisolated static func loggedIdentifiers(_ log: String) -> (ids: [String], names: [String]) {
        var ids: [String] = [], names: [String] = []
        for line in log.components(separatedBy: "\n") {
            if let r = line.range(of: "hardware id:", options: .caseInsensitive) {
                let id = String(line[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if id.count >= 8 { ids.append(id) }
            }
            // "Windows info: …, <COMPUTERNAME>" ends with the computer name.
            if line.range(of: "windows info:", options: .caseInsensitive) != nil, let c = line.range(of: ",", options: .backwards) {
                let name = String(line[c.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if name.count >= 6 { names.append(name) }
            }
        }
        return (ids, names)
    }

    /// The same for the log as bytes. Each id and name comes once: FORScan logs them at every start, and `redact` makes a pass for each.
    /// A safety net: the parser also reads every one of the last 1500 lines, the ones a report sends, so a miss of `search` can't leak those.
    nonisolated static func loggedIdentifiers(_ log: Data, search: (Data, String) -> String = { Engine.logLines($0, with: $1) }) -> (ids: [String], names: [String]) {
        let idLines = loggedIdentifiers(search(log, "hardware id:")), nameLines = loggedIdentifiers(search(log, " info:"))
        let sent = loggedIdentifiers(lastLines(log, 1500))
        // Found first, then what only the net saw: the order the parser met them, which is the order `redact` always had.
        // Same bytes, not ==: a String treats two spellings of "é" as equal, and the name search in `redact` does not.
        let union = { (found: [String], extra: [String]) -> [String] in
            var seen = Set<[UInt8]>()
            return (found + extra).filter { seen.insert(Array($0.utf8)).inserted }
        }
        return (union(idLines.ids, sent.ids), union(nameLines.names, sent.names))
    }

    /// The ids and names in FORScan's whole log, read off the main thread.
    func loggedIdentifiers() async -> (ids: [String], names: [String]) {
        guard let log = forscanLog() else { return ([], []) }
        return await Task.detached { Self.loggedIdentifiers((try? Data(contentsOf: log)) ?? Data()) }.value
    }

    /// FORScan's license key and hardware id from user.reg, for `redact`.
    nonisolated static func secrets(_ regFile: URL) -> [String] {
        let reg = (try? String(contentsOf: regFile, encoding: .utf8)).map { forscanRegistry($0) } ?? [:]
        return [reg["Key"], reg["Id"]].compactMap { $0 }
    }

    /// Saves the report on the Desktop. With `open`, for "Send by Email" after sending failed: shows the file and opens
    /// a mail draft to attach it to. `text` is what the user wrote, put at the top of the file and the draft;
    /// `log` is `reportText()`, or nil without logs.
    @discardableResult
    func saveReport(open: Bool = true, text: String = "", log: String? = nil) -> URL? {
        let r = [text, log ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
        let f = Self.isoFormatter("yyyy-MM-dd HHmm")
        let dir = ProcessInfo.processInfo.environment["PLUGD_HOME"] != nil
            ? base : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        let out = dir.appendingPathComponent("Plugd report \(f.string(from: Date())).txt")
        do { try r.write(to: out, atomically: true, encoding: .utf8) } catch {
            tell(String(format: L("Could not save the report: %@"), error.localizedDescription), stays: true, warn: true)
            return nil
        }
        say("Report saved: \(out.path)")
        if open {
            reveal(out)
            var mail = URLComponents(string: "mailto:plugd@almoayyad.dev")!
            mail.queryItems = [URLQueryItem(name: "subject", value: "Plugd problem"), URLQueryItem(name: "body", value: text)]
            if let url = mail.url { NSWorkspace.shared.open(url) }
            tell(L("The report is saved on your Desktop\n\nAttach it to the email that just opened, or send it to plugd@almoayyad.dev"), stays: true, warn: true)
        }
        return out
    }

    /// The last `n` lines. FORScan writes CRLF, and Swift sees "\r\n" as one Character that never equals "\n",
    /// so this splits with Foundation, which matches the "\n" alone; each "\r" stays on its line.
    nonisolated static func lastLines(_ text: String, _ n: Int) -> String {
        text.components(separatedBy: "\n").suffix(n).joined(separator: "\n")
    }

    /// `lastLines` of a log still in bytes, decoding only those lines: a big log takes seconds to split.
    nonisolated static func lastLines(_ log: Data, _ n: Int) -> String {
        var i = log.endIndex, left = n
        while i > log.startIndex {
            if log[i - 1] == 10 { left -= 1; if left == 0 { break } }
            i -= 1
        }
        return String(decoding: log[i...], as: UTF8.self)
    }

    /// Only the lines of FORScan's log that hold `needle`, in any case: a byte search, as splitting all of a big log takes seconds.
    /// The caller then parses these lines. `needle` is ASCII with at least one byte that is not a letter.
    /// Foundation also takes "ſ" (U+017F) for "s": a needle for its caseInsensitive search must leave "s" out.
    nonisolated static func logLines(_ log: Data, with needle: String) -> String {
        let lower = { (b: UInt8) in b &- 65 < 26 ? b | 32 : b }
        let n = needle.utf8.map(lower), a = n.lastIndex { $0 &- 97 >= 26 }!   // search for a byte that has no case
        var out = Data()
        log.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let p = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            var from = 0
            while from < raw.count, let hit = memchr(p + from, Int32(n[a]), raw.count - from) {
                let at = p.distance(to: hit.assumingMemoryBound(to: UInt8.self)), start = at - a
                from = at + 1
                guard start >= 0, start + n.count <= raw.count, n.indices.allSatisfy({ lower(p[start + $0]) == n[$0] }) else { continue }
                var first = start, end = start
                while first > 0, p[first - 1] != 10 { first -= 1 }
                while end < raw.count, p[end] != 10 { end += 1 }
                out.append(p + first, count: end - first)
                out.append(10)
                from = end + 1
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    func forscanLog() -> URL? {
        let users = driveC.appendingPathComponent("users")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: users.path)) ?? []
        return names.map { users.appendingPathComponent("\($0)/AppData/Roaming/FORScan/log/FORScan.log") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    nonisolated static func redact(_ text: String, secrets: [String], user: String = NSUserName(), names: [String] = []) -> String {
        var t = text
        // Computer names: whole words in any case, and the rest of the word too, as FORScan cuts the name at 15 characters.
        for n in names where n.count >= 6 {
            t = t.replacingOccurrences(of: #"\b"# + NSRegularExpression.escapedPattern(for: n) + #"[\w-]*"#, with: "[removed]",
                                       options: [.regularExpression, .caseInsensitive])
        }
        // The Mac user name shows up in paths and in FORScan's "User name:" line.
        if user.count >= 2 {
            t = t.replacingOccurrences(of: #"\b"# + NSRegularExpression.escapedPattern(for: user) + #"\b"#,
                                       with: "[user]", options: [.regularExpression, .caseInsensitive])
        }
        // VINs: 17 letters and digits (no I, O or Q), with at least one of each.
        // Edges are "not a letter or digit" rather than \b, so "1FA…456_PCM.abt" is caught too.
        t = t.replacingOccurrences(of: #"(?<![A-Za-z0-9])(?=[A-HJ-NPR-Z0-9]*[A-HJ-NPR-Z])(?=[A-HJ-NPR-Z0-9]*[0-9])[A-HJ-NPR-Z0-9]{17}(?![A-Za-z0-9])"#,
                                   with: "[VIN]", options: [.regularExpression, .caseInsensitive])
        // A VIN stuck to other letters, as in a file named "mustang1fa….ab": the whole word goes. It ends in 4 digits and has a
        // letter after F, so the long hex lines in FORScan's log stay. Backup lines ("726G1G1…") stay too.
        t = t.replacingOccurrences(of: #"(?<![A-Za-z0-9])(?![0-9A-F]{3}G[0-9]+G[0-9]+)[A-Za-z0-9]{0,40}?(?=[A-HJ-NPR-Z0-9]{0,12}[GHJ-NPR-Z])[A-HJ-NPR-Z0-9]{13}[0-9]{4}[A-Za-z0-9]*"#,
                                   with: "[VIN]", options: [.regularExpression, .caseInsensitive])
        // The car's answer with its VIN, as hex bytes: "62F190" or "490201" and 17 times two digits.
        t = t.replacingOccurrences(of: #"(62\s*F1\s*90|49\s*02\s*01)(?:\s*[0-9A-F]{2}){8,17}"#, with: "$1[VIN]", options: [.regularExpression, .caseInsensitive])
        // FORScan's own masked form, "1FA*********23456": the last digits still point at one car.
        t = t.replacingOccurrences(of: #"(?<![A-Za-z0-9])[A-HJ-NPR-Z0-9]{3}\*{6,}[A-HJ-NPR-Z0-9]{3,8}(?![A-Za-z0-9])"#, with: "[VIN]",
                                   options: [.regularExpression, .caseInsensitive])
        // FORScan logs "[GUI Main Window] Hardware Id: <id>" and repeats the id later: remove it wherever it shows up.
        let hardwareIds = text.components(separatedBy: "\n").compactMap { line -> String? in
            guard let r = line.range(of: "hardware id:", options: .caseInsensitive) else { return nil }
            return line[r.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        for s in secrets + hardwareIds where s.count >= 8 { t = t.replacingOccurrences(of: s, with: "[removed]") }
        // FORScan logs the key as "Registry Key: …" and "Extended License key: …".
        // Split with Foundation: a CRLF log would be one giant "line" for Swift's split (see lastLines).
        t = t.components(separatedBy: "\n").map { (line: String) -> String in
            let cr = line.hasSuffix("\r") ? "\r" : ""
            for label in ["key:", "hardware id:", "user name:"] {   // the license holder's real name, not the Mac user name
                if let r = line.range(of: label, options: .caseInsensitive) { return String(line[..<r.upperBound]) + " [removed]" + cr }
            }
            // "Windows info: …, <COMPUTERNAME>" ends with the computer name, after the last comma.
            if line.range(of: "windows info:", options: .caseInsensitive) != nil, let c = line.range(of: ",", options: .backwards) {
                return String(line[...c.lowerBound]) + " [removed]" + cr
            }
            return line
        }.joined(separator: "\n")
        return t.replacingOccurrences(of: #"[A-Za-z0-9+/=]{40,}"#, with: "[removed]", options: .regularExpression)
    }

    nonisolated static func redactSelfTest() -> [String] {
        let key = String(repeating: "Ab3+", count: 20), id = "KLZwFAKEid123456"
        let log = "12:00 [GUI] Registry Key: \(key)\n12:01 [GUI] Extended License key: \(key)\nId=\(id) adapter ok\nother \(key)"
            + "\nUser name: jdoe\nC:\\users\\jdoe\\AppData /Users/jdoe/Documents\nVIN: 1FAHP2E89DG123456 module 7E0"
            + "\n[Ford Vehicle] Ford Focus ( 2018 MY ), VIN: 1FA*********23456"
            + "\nAdded O:\\1FADP3K2XJL654321_PCM.abt and 1fadp3k2xjl777777"
        let out = redact(log, secrets: [key, id], user: "jdoe")
        var fails: [String] = []
        if out.contains(key) || out.contains("Ab3+Ab3+") { fails.append("key left in report") }
        if out.contains(id) { fails.append("hardware id left in report") }
        if !out.contains("adapter ok") { fails.append("normal text removed") }
        if out.contains("jdoe") { fails.append("user name left in report") }
        if out.contains("1FAHP2E89DG123456") { fails.append("VIN left in report") }
        if out.contains("23456") || !out.contains("Ford Focus") { fails.append("masked VIN left in report") }
        if out.contains("654321") || out.contains("777777") || !out.contains("_PCM.abt") { fails.append("VIN in a file name or in lower case left in report") }
        if !out.contains("module 7E0") || !out.contains("/Users/[user]/Documents") { fails.append("normal text removed") }
        let hex = "7E8 62F19031464148503245383944473132333435", glued = redact("Added O:\\mustang1fadp3k2xjl654321.ab, O:\\1FADP3K2XJL654321copy.abt\n\(hex)", secrets: [], user: "jdoe")
        if glued != "Added O:\\[VIN].ab, O:\\[VIN].abt\n7E8 62F190[VIN]" { fails.append("VIN stuck to other letters: \(glued)") }
        // FORScan's log uses CRLF: lines after a key line must stay, and only the last lines are kept.
        let crlf = redact("12:00 [GUI] Started\r\n12:01 [GUI] Registry Key: \(key)\r\n12:02 [GUI] Connected ok\r\nlast", secrets: [], user: "jdoe")
        if crlf.contains("Ab3+") { fails.append("key left in a CRLF log") }
        if crlf != "12:00 [GUI] Started\r\n12:01 [GUI] Registry Key: [removed]\r\n12:02 [GUI] Connected ok\r\nlast" { fails.append("CRLF log \(crlf.debugDescription)") }
        // No secrets from user.reg: the hardware id and the computer name must still go, found in the log itself.
        let logIds = redact("[GUI Main Window] Windows info: Windows 10 Pro, Professional, Client, 6.3, 19045, JANES-MACBOOK-\r\n"
            + "[GUI Main Window] Hardware Id: KLZwFAKEid999999\r\n12:05 [GUI] Repeated KLZwFAKEid999999 here\r\nlast", secrets: [], user: "jdoe")
        if logIds != "[GUI Main Window] Windows info: Windows 10 Pro, Professional, Client, 6.3, 19045, [removed]\r\n"
            + "[GUI Main Window] Hardware Id: [removed]\r\n12:05 [GUI] Repeated [removed] here\r\nlast" { fails.append("hardware id or computer name in a CRLF log \(logIds.debugDescription)") }
        let named = redact("[GUI Main Window] User name: Jane Q Owner\r\nnext", secrets: [], user: "jdoe")
        if named != "[GUI Main Window] User name: [removed]\r\nnext" { fails.append("license holder's name left in report \(named.debugDescription)") }
        if lastLines("a\r\nb\r\nc\r\nd", 2) != "c\r\nd" || lastLines("a\nb", 5) != "a\nb" { fails.append("lastLines \(lastLines("a\r\nb\r\nc\r\nd", 2).debugDescription)") }
        // The byte search finds every line the parser of the whole log finds.
        let odd = Data(("[GUI] HARDWARE ID: KLZwFAKEid000001\r\n[GUI] Windows Info: 6.3, FAKE-PC-ONE\nwindow\u{17F} info: 6.3, FAKE-PC-TWO\r\n"
            + "x\rHardware Id:KLZwFAKEid000002\u{2028}Windows info: a, Jose\u{301}-PC\nWindows info: a, Jos\u{E9}-PC\nhardware id: KLZwFAKEid000001\n").utf8)
            + Data([0xFF, 0, 0xC3]) + Data("hardware id: KLZwFAKEid000003".utf8)
        let found = loggedIdentifiers(odd), slow = loggedIdentifiers(String(decoding: odd, as: UTF8.self))
        let bytes = { (a: [String]) in Set(a.map { Array($0.utf8) }) }
        if bytes(found.ids) != bytes(slow.ids) || bytes(found.names) != bytes(slow.names)
            || found.ids.count != 3 || found.names.count != 4 || redact(String(decoding: odd, as: UTF8.self), secrets: found.ids, user: "jdoe", names: found.names)
            != redact(String(decoding: odd, as: UTF8.self), secrets: slow.ids, user: "jdoe", names: slow.names) {
            fails.append("ids or names from the log's bytes \(found)")
        }
        for text in ["", "\n", "a", "a\r\nb\r\nc", "a\nb\nc\n", "a\rb\n\n"] {
            for n in 1...4 where lastLines(Data(text.utf8), n) != lastLines(text, n) { fails.append("lastLines of bytes \(text.debugDescription) \(n)") }
        }
        // A byte search that finds nothing: the ids and names in the lines a report sends still go.
        let sentLog = Data((["Hardware Id: KLZwFAKEidOLD001"] + (1...1600).map { "line \($0)" }
            + ["Windows info: 6.3, FAKE-PC-NET", "Hardware Id: KLZwFAKEid777777", "again KLZwFAKEid777777 on FAKE-PC-NET"]).joined(separator: "\r\n").utf8)
        let net = loggedIdentifiers(sentLog, search: { _, _ in "" })
        let clean = redact(lastLines(sentLog, 1500), secrets: net.ids, user: "jdoe", names: net.names)
        if net.ids != ["KLZwFAKEid777777"] || net.names != ["FAKE-PC-NET"] || clean.contains("777777") || clean.contains("FAKE-PC-NET") {
            fails.append("safety net for the lines a report sends \(net)")
        }
        // The whole report from files, as Send builds it: a CRLF log, the hardware id from user.reg, the last 1500 lines.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-report-\(getpid())")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let regFile = dir.appendingPathComponent("user.reg"), flog = dir.appendingPathComponent("FORScan.log")
        try? "[Software\\\\Astech\\\\FORScan] 1\n\"Id\"=\"\(id)\"\n".write(to: regFile, atomically: true, encoding: .utf8)
        try? ((1...1600).map { "line \($0)" } + ["Hardware id \(id)", "Registry Key: \(key)", "end"]).joined(separator: "\r\n")
            .write(to: flog, atomically: true, encoding: .utf8)
        let report = reportText("head", regFile: regFile, flog: flog)
        if report.contains(id) || report.contains("Ab3+") { fails.append("secret left in the report from files") }
        if !report.hasPrefix("head") || !report.hasSuffix("Registry Key: [removed]\r\nend") || report.contains("line 103\r\n")
            || !report.contains("line 104\r\n") { fails.append("report from files keeps the wrong lines") }
        // Over 1500 lines: the id and computer name are only at the top, cut from the report. Only the whole log finds them.
        let noReg = dir.appendingPathComponent("none.reg")
        let longLines = ["[GUI Main Window] Windows info: Windows 10 Pro, Professional, Client, 6.3, 19045, JANES-MACBOOK-A",
                         "[GUI Main Window] Hardware Id: \(id)"] + (1...1600).map { "line \($0)" }
            + ["Again \(id) and jAnes-macbook-air-pro", "end"]
        try? longLines.joined(separator: "\r\n").write(to: flog, atomically: true, encoding: .utf8)
        let longReport = reportText("head", regFile: noReg, flog: flog)
        if longReport.contains(id) || longReport.lowercased().contains("macbook") || longReport.contains("air-pro") || !longReport.contains("line 1600") {
            fails.append("id or computer name left in a log over 1500 lines: \(longReport.suffix(200).debugDescription)")
        }
        let reg = "[Software\\\\Astech\\\\FORScan] 1\n\"ExpirationDate\"=\"2026-12-18\"\n[Next]\n\"ExpirationDate\"=\"1999-01-01\"\n"
        let date = forscanRegistry(reg)["ExpirationDate"].flatMap(isoFormatter("yyyy-MM-dd").date)
        if date.map({ Calendar(identifier: .gregorian).component(.year, from: $0) }) != 2026 { fails.append("license date \(String(describing: date))") }
        let ports = "[Software\\\\Wine\\\\Ports] 1\n#time=1\n\"COM1\"=\"/dev/cu.usbserial-120\"\n"
        if forscanRegistry(ports, key: #"Software\\Wine\\Ports"#)["COM1"] != "/dev/cu.usbserial-120" { fails.append("COM1 not read") }
        if forscanRegistry("REGEDIT4\n\n" + reg + ports, key: #"Software\\Wine\\Ports"#) != ["COM1": "/dev/cu.usbserial-120"] { fails.append("COM1 not read after other keys") }
        if !forscanRegistry(reg, key: "Nope").isEmpty { fails.append("values for a missing key") }
        return fails
    }
}
