import AppKit
import SwiftUI
import Foundation

/// What a problem report, an idea or a "Did it work?" answer sends. The server checks the same fields: server/reports/worker.js.
struct ReportPayload: Encodable {
    struct App: Encodable { let version, build, macos, arch: String }
    struct Adapter: Encodable { let name, chip, version, link: String? }
    let kind: String          // "problem", "idea" or "worked"
    var text: String?
    var email: String?
    let app: App
    var car: CarInfo?
    var adapter: Adapter?
    var log: String?
}

extension Engine {
    // MARK: - Sending reports

    nonisolated static func payload(kind: String, text: String? = nil, email: String? = nil, log: String? = nil, car: CarInfo? = nil,
                                    adapterName: String? = nil, chip: String? = nil, adapterVersion: String? = nil, port: String? = nil, secrets: [String] = [],
                                    names: [String] = [], native: Bool = false) -> ReportPayload {
        let info = Bundle.main.infoDictionary
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        let link = port.map { isWiFi($0) ? "wifi" : isUSB($0) ? "usb" : "bluetooth" }
        let trimmed = { (s: String?) in s?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty }
        return ReportPayload(
            kind: kind, text: trimmed(text).map { cut(redact($0, secrets: secrets, names: names), 5000) }, email: trimmed(email),
            app: .init(version: info?["CFBundleShortVersionString"] as? String ?? "?", build: (info?["CFBundleVersion"] as? String ?? "?") + (native ? " no Rosetta" : ""),   // the server takes 20 characters
                      
                       macos: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)", arch: arch),
            car: car,
            adapter: port == nil ? nil : .init(name: trimmed(adapterName).map { cut(redact($0, secrets: secrets, names: names), 60) }, chip: chip, version: adapterVersion.map { cut($0, 60) }?.nonEmpty, link: link),
            log: log.map { String($0.suffix(1_500_000)) })   // the server takes 2 MB at most
    }

    /// The first `n` Unicode code points: the server counts text the same way.
    nonisolated static func cut(_ s: String, _ n: Int) -> String { String(String.UnicodeScalarView(s.unicodeScalars.prefix(n))) }

    /// A payload with this Mac's adapter. `log` is the redacted report text from `reportText()`.
    /// The user's text loses the license key, the hardware ids and the computer names too: people paste FORScan's screens.
    /// `ids` and `names` come from `loggedIdentifiers()`, read off the main thread by the caller.
    func payload(kind: String, text: String? = nil, email: String? = nil, log: String? = nil, car: CarInfo? = nil,
                 ids: [String] = [], names: [String] = [], adapterName: String? = nil) -> ReportPayload {
        // A problem with no adapter plugged in must say so.
        let used = port == nil && kind == "worked" ? unplugged : nil
        return Self.payload(kind: kind, text: text, email: email, log: log, car: car, adapterName: adapterName ?? foundAdapterName,
                     chip: used?.chip ?? chip, adapterVersion: (used?.info ?? adapter)?.version, port: kind == "idea" ? nil : used?.port ?? port,   // an idea says nothing about the adapter
                     secrets: text == nil ? [] : Self.secrets(prefix.appendingPathComponent("user.reg")) + ids,
                     names: text == nil ? [] : names, native: native && kind != "idea")
    }

    /// What the adapter calls itself: "OBDLink EX". Nil for the many that say nothing.
    var foundAdapterName: String? {
        let (at, info) = port == nil ? (unplugged?.port, unplugged?.info) : (port, adapter)
        return info?.name ?? (port == nil ? nil : usbName) ?? at.flatMap(Self.adapterName)
    }

    /// How sending went. `offline`: the server was never reached. `busy`: too many reports in one minute.
    enum Sending { case ok, offline, busy, failed }

    /// Sent only when the server answers 2xx with "ok": true.
    nonisolated static func sending(status: Int, body: Data) -> Sending {
        if status == 429 { return .busy }
        let ok = (200..<300).contains(status) && (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["ok"] as? Bool == true
        return ok ? .ok : .failed
    }

    /// Posts to the report server.
    func send(_ p: ReportPayload) async -> Sending {
        guard let body = try? JSONEncoder().encode(p) else { return .failed }
        var req = URLRequest(url: Links.reports, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let result = Self.sending(status: status, body: data)
            say(result == .ok ? "Sent: \(p.kind)" : "Not sent: \(p.kind), HTTP \(status)")
            return result
        } catch {
            say("Not sent: \(p.kind), \(error.localizedDescription)")
            return .offline
        }
    }

    /// Empty, or an address a reply can reach. The server takes any text, so this is the only check.
    nonisolated static func goodEmail(_ s: String) -> Bool {
        let e = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return e.isEmpty || e.unicodeScalars.count <= 200
            && e.range(of: #"^[^\s@<>()\[\]`]+@[^\s@<>()\[\]`]+\.[^\s@<>()\[\]`.]+$"#, options: .regularExpression) != nil
    }

    /// What the form starts with: the text kept from last time, and the problem it was opened for.
    nonisolated static func startText(_ problem: String, draft: String) -> String {
        if draft.isEmpty { return problem }
        return problem.isEmpty || draft.contains(problem) ? draft : draft + "\n\n" + problem
    }

    /// Everything a report sends, to read before sending it.
    nonisolated static func readable(_ p: ReportPayload) -> String {
        let adapter = p.adapter.map { [$0.link, $0.name, $0.chip, $0.version].compactMap { $0 }.joined(separator: " ") }
        let facts = [p.email.map { "Email: \($0)" }, "Plugd \(p.app.version) (\(p.app.build)), macOS \(p.app.macos), \(p.app.arch)",
                     adapter.map { "Adapter: \($0)" }].compactMap { $0 }.joined(separator: "\n")
        return [p.text, facts, p.log].compactMap { $0 }.joined(separator: "\n\n")
    }

    static func sendingSelfTest() -> [String] {
        var fails: [String] = []
        for (status, body, want) in [(200, #"{"ok":true}"#, Sending.ok), (200, "<html>", .failed), (429, #"{"ok":false}"#, .busy), (400, #"{"ok":false}"#, .failed)]
        where sending(status: status, body: Data(body.utf8)) != want { fails.append("sending \(status) \(body)") }
        for e in ["", " ", "a@b.co", " jane.doe+x@mail.example.com "] where !goodEmail(e) { fails.append("goodEmail refuses \(e.debugDescription)") }
        for e in ["jane", "jane@gmail", "jane@gmail.", "a b@c.de", "a@b@c.de", "<a@b.co>", String(repeating: "a", count: 200) + "@b.co"] where goodEmail(e) { fails.append("goodEmail takes \(e)") }
        if startText("It failed", draft: "") != "It failed" || startText("", draft: "Mine") != "Mine" || startText("Mine", draft: "Mine too") != "Mine too"
            || startText("It failed", draft: "Mine") != "Mine\n\nIt failed" { fails.append("startText") }
        let all = readable(payload(kind: "problem", text: "It froze", email: "a@b.co", log: "the log", adapterName: "vLinker FS", chip: "FTDI", port: "/dev/cu.usbserial-120"))
        for want in ["It froze", "a@b.co", "macOS", "usb vLinker FS FTDI", "the log"] where !all.contains(want) { fails.append("readable lacks \(want)") }
        return fails
    }

    static func payloadSelfTest() -> [String] {
        var fails: [String] = []
        let json = { (p: ReportPayload) in String(decoding: (try? JSONEncoder().encode(p)) ?? Data(), as: UTF8.self) }
        let worked = json(payload(kind: "worked", car: CarInfo(model: "Ford Focus", year: "2018"),
                                  adapterName: " OBDLink EX ", chip: "FTDI", adapterVersion: "ELM327 v1.5", port: "/dev/cu.usbserial-120"))
        for want in [#""model":"Ford Focus""#, #""year":"2018""#, #""link":"usb""#, #""name":"OBDLink EX""#, #""kind":"worked""#] where !worked.contains(want) {
            fails.append("worked payload lacks \(want)")
        }
        let tried = json(payload(kind: "worked", native: true))
        if !tried.contains(" no Rosetta\"") || worked.contains("no Rosetta") { fails.append("payload does not say which setup it was") }
        for bad in [#""log""#, #""text""#, #""email""#, "1FA"] where worked.contains(bad) { fails.append("worked payload has \(bad)") }
        let problem = json(payload(kind: "problem", text: "  It froze  ", email: " ", port: "tcp:192.168.0.10:35000"))
        if !problem.contains(#""text":"It froze""#) || problem.contains(#""email""#) || !problem.contains(#""link":"wifi""#) {
            fails.append("problem payload \(problem)")
        }
        let e = Engine(), wish = json({ e.port = "/dev/cu.usbserial-120"; return e.payload(kind: "idea", text: "A dark icon for 1FAHP2E89DG123456", email: "a@b.co", ids: ["KLZwFAKEid123456"]) }())
        if !wish.contains(#""kind":"idea""#) || !wish.contains("A dark icon for [VIN]") || !wish.contains("a@b.co") || wish.contains("123456") || wish.contains(#""adapter""#) || wish.contains(#""log""#) || wish.contains("no Rosetta") { fails.append("idea payload \(wish)") }
        if json(payload(kind: "problem", text: "x")).contains(#""adapter""#) { fails.append("adapter sent with no port") }
        if json(payload(kind: "problem", text: "FORScan says VIN: 1FA*********23456")).contains("23456") { fails.append("VIN left in the user's text") }
        if json(payload(kind: "problem", text: "My hardware id is KLZwFAKEid123456", secrets: ["KLZwFAKEid123456"])).contains("FAKEid") {
            fails.append("hardware id left in the user's text")
        }
        // The server refuses the whole report when the adapter's reply is over 60 characters.
        let long = payload(kind: "problem", text: "x", adapterVersion: String(repeating: "ELM327 v1.5 ", count: 10), port: "/dev/cu.usbserial-120")
        if long.adapter?.version?.unicodeScalars.count != 60 { fails.append("adapter version not cut to 60") }
        if cut(String(repeating: "\u{0645}\u{064E}", count: 3000), 5000).unicodeScalars.count != 5000 { fails.append("cut by code points") }
        return fails
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Sheets

/// The sheet the window shows next. It waits while no Plugd window is open.
enum Prompt: Identifiable {
    case report(String)        // the text to start with
    case idea                  // a feature someone wants
    case worked(CarInfo, Date) // asked at that time; dropped after 24 hours
    case backup                // no As-Built backup yet, at Open FORScan
    case change(Mod)           // a line of My changes to add or edit
    case whichCar(String)      // the car FORScan found; the owner added one that can be the same
    var id: String {
        switch self {
        case .report: "report"
        case .idea: "idea"
        case .worked: "worked"
        case .backup: "backup"
        case .whichCar: "whichCar"
        case .change: "change"
        }
    }
}

extension Engine {
    /// Asked once for each of the two setups, so someone who said yes before is asked again without Rosetta.
    var askedWorkedKey: String { native ? "askedWorkedNoRosetta" : "askedWorked" }

    /// After FORScan closes: if this session's part of FORScan's log shows a car, ask once whether it worked.
    func askIfItWorked() {
        guard let start = forscanLogStart else { return }
        forscanLogStart = nil
        switch prompt { case .report, .idea, .whichCar, .change: return; default: break }   // never replace a report being written, or the question which car it was
        guard Settings.on("askWorked"), !UserDefaults.standard.bool(forKey: askedWorkedKey),
              let url = forscanLog() else { return }
        Task {
            guard let car = await Task.detached(operation: { Self.sessionCar(url, from: start) }).value else { return }
            switch prompt { case .report, .idea, .whichCar, .change: return; default: break }   // started while the log was read
            prompt = .worked(car, Date())
        }
    }

    /// FORScan found the adapter but no car (report #114): My car then shows what to check.
    func showIfCarSilent() {
        guard let start = forscanLogStart, let url = forscanLog(), let port else { return }
        Task {
            let silent = await Task.detached { Self.sessionLog(url, from: start).map(Self.carWasSilent) ?? false }.value
            if silent, self.port == port, codes == nil { codes = .failed(ELM.noCar) }
        }
    }

    nonisolated static func carWasSilent(_ log: String) -> Bool { log.contains("Unable to find PCM") && carInfo(log: log) == nil }

    /// The car in the part of FORScan's log written after byte `start`.
    nonisolated static func sessionCar(_ url: URL, from start: UInt64) -> CarInfo? { sessionLog(url, from: start).flatMap { carInfo(log: $0) } }

    nonisolated static func sessionLog(_ url: URL, from start: UInt64) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        // A log that shrank was started over: this session's start is unknown, so don't guess.
        guard let end = try? h.seekToEnd(), end > start, (try? h.seek(toOffset: start)) != nil,
              let data = try? h.readToEnd() else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// The report text for the first failed Set Up step, in English like the logs, or nil when none failed.
    nonisolated static func setupFailure(_ steps: [(name: String, state: StepState)]) -> String? {
        for step in steps { if case .failed(let message) = step.state { return "Set Up failed at \(step.name): \(message)" } }
        return nil
    }

    /// Plugd's own Set Up steps, as the Set Up panel shows them.
    var setupSteps: [(name: String, state: StepState)] {
        #if arch(arm64)
        return (native ? [] : [("Rosetta", rosetta)]) + [("Wine", wine), ("FORScan", forscan)]
        #else
        return [("Wine", wine), ("FORScan", forscan)]
        #endif
    }

    static func setupFailureSelfTest() -> [String] {
        var fails: [String] = []
        if setupFailure([("Rosetta", .done), ("Wine", .failed("Download failed (error 404)")), ("FORScan", .failed("later"))])
            != "Set Up failed at Wine: Download failed (error 404)" { fails.append("setupFailure picks the first failed step") }
        if setupFailure([("Wine", .done), ("FORScan", .running("Downloading"))]) != nil { fails.append("setupFailure with nothing failed") }
        let silent = "[Ford Vehicle] Unable to find PCM\r\n"
        if !carWasSilent(silent) || carWasSilent("[Ford Vehicle] Unable to connect to ELM\r\n")
            || carWasSilent(silent + "[Ford Vehicle] Ford Focus 1.0L ( 2018 MY ), VIN: 1FA*********11111\r\n") { fails.append("carWasSilent") }
        if wineSaid("[mvk-info] a\n\tVK_x\nerr: b\n") != "err: b" || wineSaid("") != "nothing" { fails.append("wineSaid") }
        return fails
    }

    static func sessionCarSelfTest() -> [String] {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("plugd-selftest-\(getpid()).log")
        defer { try? FileManager.default.removeItem(at: url) }
        let old = "[Ford Vehicle] Ford Focus 1.0L ( 2018 MY ), VIN: 1FA*********11111\r\n"
        let new = "[Ford Vehicle] Ford Mondeo EVOS ( 2021 MY ), VIN: 1FA*********23456\r\n"
        var fails: [String] = []
        try? (old + "[GUI] Disconnected\r\n").write(to: url, atomically: true, encoding: .utf8)
        let start = UInt64((try? Data(contentsOf: url))?.count ?? 0)
        if sessionCar(url, from: start) != nil { fails.append("sessionCar with nothing new") }
        try? (old + "[GUI] Disconnected\r\n" + new).write(to: url, atomically: true, encoding: .utf8)
        if sessionCar(url, from: start)?.model != "Ford Mondeo" { fails.append("sessionCar missed the new car") }
        try? "[GUI] started over\r\n".write(to: url, atomically: true, encoding: .utf8)
        if sessionCar(url, from: start) != nil { fails.append("sessionCar on a log that shrank") }
        if sessionCar(url.appendingPathExtension("none"), from: 0) != nil { fails.append("sessionCar with no log") }
        return fails
    }

    /// `prompt`, except a "Did it work?" question more than 24 hours old, or one asked before the user
    /// turned "Ask if FORScan worked" off: those are dropped.
    nonisolated static func shown(_ prompt: Prompt?, askWorked: Bool, now: Date = Date()) -> Prompt? {
        if case .worked(_, let at)? = prompt, !askWorked || now.timeIntervalSince(at) > 86_400 { return nil }
        return prompt
    }

    static func shownSelfTest() -> [String] {
        let car = CarInfo(model: "Ford Focus", year: "2018"), now = Date()
        var fails: [String] = []
        if shown(.worked(car, now), askWorked: true, now: now)?.id != "worked" { fails.append("shown hides a new question") }
        if shown(.worked(car, now), askWorked: false, now: now) != nil { fails.append("shown keeps a question after Ask if FORScan worked was turned off") }
        if shown(.worked(car, now - 90_000), askWorked: true, now: now) != nil { fails.append("shown keeps a question older than 24 hours") }
        if shown(.report("x"), askWorked: false, now: now)?.id != "report" { fails.append("shown hides a report") }
        return fails
    }

    func fileSize(_ url: URL?) -> UInt64 {
        url.flatMap { (try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? NSNumber)?.uint64Value } ?? 0
    }
}

struct PromptSheet: View {
    @EnvironmentObject var engine: Engine
    let prompt: Prompt

    var body: some View {
        switch prompt {
        case .report(let text): ReportSheet(text: text)
        case .idea: ReportSheet(text: "", idea: true)
        case .worked(let car, _): WorkedSheet(car: car)
        case .backup: BackupSheet()
        case .change(let mod): ChangeSheet(mod: mod)
        case .whichCar(let id): WhichCarSheet(id: id)
        }
    }
}

/// The form for a problem, or for an idea: the same without the logs.
struct ReportSheet: View {
    @EnvironmentObject var engine: Engine
    @State var text: String
    var idea = false
    @State private var start = ""      // the text the form opened with
    @State private var email = ""
    @State private var includeLog = true
    @State private var sending = false
    @State private var result: Engine.Sending?
    @State private var checkEmail = false
    @FocusState private var inEmail: Bool

    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var question: LocalizedStringKey { idea ? "What would you like Plugd to do?" : "What went wrong?" }
    private var draft: (text: String, email: String) {
        get { idea ? engine.ideaDraft : engine.reportDraft }
        nonmutating set { if idea { engine.ideaDraft = newValue } else { engine.reportDraft = newValue } }
    }
    private var problem: LocalizedStringKey? {
        switch result {
        case .offline: "Could not send. Check your internet connection. If your Mac is on the adapter's Wi-Fi, join your normal Wi-Fi first. Then click Try Again"
        case .busy: "Too many reports came in at once. Wait a minute, then click Try Again"
        case .failed: idea ? "Could not send. Try again in a few minutes" : "Could not send. Try again in a few minutes, or send it by email"
        default: nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(idea ? "Suggest a Feature" : "Report a Problem").headline()
            if result == .ok {
                Label("Sent. Thank you", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.good).font(.ui(13, .semibold))
                Text(idea ? "I read every idea. If you gave your email, I may write back" : "I read every report. If you gave your email, I will write back").foregroundStyle(Theme.soft)
                HStack {
                    Spacer()
                    Button("Done") { engine.prompt = nil }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
                }
            } else {
                Text(question).font(.ui(13, .semibold))
                TextEditor(text: $text)
                    .field(lines: 110)
                    .accessibilityLabel(Text(question))
                    .disabled(sending)
                if !idea { small("For example: what you clicked, what happened, and which car and adapter you have") }
                Text("Your email, if you want a reply").font(.ui(13, .semibold)).padding(.top, 4)
                TextField("Optional", text: $email).focused($inEmail).field(bad: checkEmail && !Engine.goodEmail(email)).disabled(sending)
                if checkEmail, !Engine.goodEmail(email) { small("This email doesn't look right. Fix it, or leave it empty", Theme.warn) }
                if idea {
                    small("This sends only what you write here, your Plugd and macOS versions, and if your Mac has Apple Silicon or Intel").padding(.top, 4)
                } else {
                    Toggle("Include logs", isOn: $includeLog).padding(.top, 4).disabled(sending)
                    small("The logs help me find the cause, and so do the details of a recent Plugd crash. The license key, hardware id, VIN, your Mac user name and your computer name are removed first")
                }
                Button("See what is sent") { Task { await show() } }.buttonStyle(TextButtonStyle()).font(.ui(12)).disabled(sending || empty)
                if let problem, !sending {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.warn).accessibilityHidden(true)
                        Text(problem).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 4)
                }
                HStack {
                    if problem != nil, !idea { Button("Send by Email") { Task { await sendByEmail() } }.disabled(sending || empty) }
                    Spacer()
                    if sending { Wait() }
                    Button("Cancel") { keep(); engine.prompt = nil }.keyboardShortcut(.cancelAction).disabled(sending)
                    Button(problem == nil ? "Send" : "Try Again") { Task { await send() } }
                        .buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction).disabled(sending || empty)
                }
                .padding(.top, 6)
            }
        }
        .padding(24)
        .frame(width: 460)
        .onAppear {
            guard start.isEmpty else { return }
            text = Engine.startText(text, draft: draft.text)
            start = text
            email = draft.email
        }
    }

    private func small(_ words: LocalizedStringKey, _ color: Color = Theme.soft) -> some View {
        Text(words).font(.ui(12)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }

    /// Cancel keeps what was typed until Plugd quits: it comes back the next time the form opens.
    private func keep() { draft = (text == start ? draft.text : text, email) }

    /// The report as it is sent, saved or shown: always the cleaned text, never what the person typed.
    private func report() async -> ReportPayload {
        let log: String?
        let ids: (ids: [String], names: [String])
        if includeLog, !idea {
            let r = await engine.reportWithIdentifiers()
            log = r.report
            ids = (r.ids, r.names)
        } else {
            log = nil
            ids = await engine.loggedIdentifiers()
        }
        return engine.payload(kind: idea ? "idea" : "problem", text: text, email: email, log: log, ids: ids.ids, names: ids.names)
    }

    private func send() async {
        guard Engine.goodEmail(email) else { checkEmail = true; inEmail = true; return }
        sending = true
        result = await engine.send(await report())
        sending = false
        if result == .ok { draft = ("", "") }
    }

    private func sendByEmail() async {
        sending = true
        let p = await report()
        sending = false
        keep()
        engine.prompt = nil
        if engine.saveReport(text: p.text ?? "", log: p.log) != nil { engine.reportDraft = ("", "") }
    }

    private func show() async {
        sending = true
        let p = await report()
        sending = false
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Plugd report.txt")
        do {
            try Engine.readable(p).write(to: file, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(file)
        } catch { engine.say("Could not show the report: \(error.localizedDescription)") }
    }
}

struct WorkedSheet: View {
    @EnvironmentObject var engine: Engine
    let car: CarInfo
    @State private var adapter = ""
    private var name: String { car.year.map { "\(car.model) (\($0))" } ?? car.model }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Did it work?").headline()
            Text("Did FORScan connect to your \(name)?")
            VStack(alignment: .leading, spacing: 6) {
                Text("Which adapter is it? (optional)").font(.ui(12)).foregroundStyle(Theme.soft).accessibilityHidden(true)
                TextField("OBDLink EX", text: $adapter).field().accessibilityLabel("Which adapter is it? (optional)")
            }
            .padding(.vertical, 6)
            .onAppear { adapter = engine.foundAdapterName ?? "" }
            Text(engine.native ? "Yes sends only the car's model and year, your adapter, Plugd's version and that FORScan ran without Rosetta. It shows if everyone can switch"
                 : "Yes sends only the car's model and year, your adapter and Plugd's version. It helps make Plugd work with more cars")
                .font(.ui(12)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Don't Ask Again") { answer(nil) }
                Spacer()
                Button("No") { answer(false) }
                Button("Yes, It Worked") { answer(true) }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .padding(24)
        .frame(width: 440)
    }

    private func answer(_ yes: Bool?) {
        UserDefaults.standard.set(true, forKey: engine.askedWorkedKey)
        switch yes {
        case true?:
            let p = engine.payload(kind: "worked", car: car, adapterName: adapter)
            engine.prompt = nil
            engine.starNote = .ask
            Task { _ = await engine.send(p) }   // a failure here is not worth bothering the user about
        case false?:
            engine.prompt = .report(String(format: L("FORScan did not connect to my %@"), name))
        case nil:
            engine.prompt = nil
        }
    }
}

/// FORScan found a car Plugd does not know, and the owner added one or more that it can be.
struct WhichCarSheet: View {
    @EnvironmentObject var engine: Engine
    let id: String

    var body: some View {
        let found = engine.cars.first { $0.id == id } ?? Car(id: id)
        VStack(alignment: .leading, spacing: 10) {
            Text("Which car is this?").headline()
            Text(String(format: L("FORScan connected to this car: %@. If you added it to Plugd before, pick it here, and its name and history stay together"), [found.model, found.year].compactMap { $0 }.joined(separator: " ")))
                .foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                ForEach(engine.unmatched) { c in
                    Button { engine.answerWhichCar(c, for: id) } label: {
                        Text(verbatim: [c.title, c.year].compactMap { $0 }.joined(separator: "  ")).lineLimit(1).frame(maxWidth: .infinity)
                    }
                }
                Button { engine.answerWhichCar(nil, for: id) } label: { Text("It's a New Car").frame(maxWidth: .infinity) }
            }
            .padding(.top, 10)
        }
        .padding(24).frame(width: 440)
        .interactiveDismissDisabled()   // the question needs one of the answers
    }
}

/// The small card in the window's corner that asks for a star.
enum StarNote { case ask, sending, done }

extension Engine {
    /// GitHub's own command line tool, when it is installed and signed in: the only way to star without opening the website.
    /// Nothing is sent to find out. PLUGD_GH points a test at a stand-in.
    nonisolated static func signedInGitHub() async -> String? {
        let places = ProcessInfo.processInfo.environment["PLUGD_GH"].map { [$0] } ?? ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/opt/local/bin/gh"]
        guard let gh = places.first(where: FileManager.default.isExecutableFile) else { return nil }
        return await run(gh, ["auth", "token", "--hostname", "github.com"], timeout: 5).code == 0 ? gh : nil
    }

    /// Stars Plugd right here when it can, else opens its GitHub page, where a star is one click.
    func starPlugd() async {
        guard starNote != .sending else { return }
        starNote = .sending
        let star = "user/starred" + Links.github.path
        if let gh = await Self.signedInGitHub(), await Self.run(gh, ["api", "--hostname", "github.com", "-X", "PUT", star], timeout: 15).code == 0 {
            starNote = .done
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if starNote == .done { starNote = nil }
        } else {
            starNote = nil
            NSWorkspace.shared.open(Links.github)
        }
    }
}

struct StarCard: View {
    @EnvironmentObject var engine: Engine
    let note: StarNote
    /// The click opens the website, so the button shows an arrow.
    @State private var opensPage = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: note == .done ? "star.fill" : "star").font(.system(size: 16, weight: .medium))
                .scaleEffect(note == .done ? 1.15 : 1).frame(width: 20, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(note == .done ? "Starred. Thank you!" : "Thank you!").font(.ui(13, .semibold))
                if note != .done {
                    Text("Plugd is free and made by one person. If it helped you, a star on GitHub helps other owners find it")
                        .font(.ui(12)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    Button { Task { await engine.starPlugd() } } label: {
                        HStack(spacing: 6) {
                            Text("Star on GitHub")
                            if note == .sending { Wait(size: .mini) } else if opensPage { Image(systemName: "arrow.up.forward").font(.system(size: 10, weight: .semibold)) }
                        }
                    }
                    .buttonStyle(BrandButtonStyle()).disabled(note == .sending).padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CloseButton { engine.starNote = nil }
        }
        .noteCard()
        .task { opensPage = await Engine.signedInGitHub() == nil }
    }
}

/// Shows `engine.prompt` as a sheet.
struct PromptHost: ViewModifier {
    @ObservedObject var engine: Engine

    func body(content: Content) -> some View {
        content
            // On its own view: two .sheet modifiers on one view can clash on macOS 12.
            .background(Color.clear.sheet(item: shown) { PromptSheet(prompt: $0).environmentObject(engine).themed(sheet: true) })
            .onAppear {
                // PLUGD_PROMPT=report|idea|worked|thanks|backup opens that sheet; setupfail, avfail, sitefail and error show a failure. For screenshots.
                switch ProcessInfo.processInfo.environment["PLUGD_PROMPT"] {
                case "report": engine.prompt = .report("")
                case "idea": engine.prompt = .idea
                case "worked": engine.prompt = .worked(CarInfo(model: "Ford Focus", year: "2018"), Date())
                case "thanks": engine.starNote = .ask
                case "backup": engine.prompt = .backup
                case "setupfail": engine.wine = .failed("Download failed (error 404)")
                case "avfail": engine.wine = .failed(Blocked.label)
                case "sitefail": engine.wine = .done; engine.forscan = .failed(Engine.siteLabel)
                case "error": engine.showError(String(format: L("Could not save the recording: %@"), "The disk is full"))
                default: break
                }
            }
    }

    private var shown: Binding<Prompt?> {
        Binding(get: { Engine.shown(engine.prompt, askWorked: Settings.on("askWorked")) }, set: { engine.prompt = $0 })
    }
}
