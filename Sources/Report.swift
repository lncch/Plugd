import AppKit
import SwiftUI
import Foundation

/// What a problem report or a "Did it work?" answer sends. The server checks the same fields: server/reports/worker.js.
struct ReportPayload: Encodable {
    struct App: Encodable { let version, build, macos, arch: String }
    struct Adapter: Encodable { let chip, version, link: String? }
    let kind: String          // "problem" or "worked"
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
                                    chip: String? = nil, adapterVersion: String? = nil, port: String? = nil, secrets: [String] = [],
                                    names: [String] = []) -> ReportPayload {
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
            app: .init(version: info?["CFBundleShortVersionString"] as? String ?? "?", build: info?["CFBundleVersion"] as? String ?? "?",
                       macos: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)", arch: arch),
            car: car,
            adapter: port == nil ? nil : .init(chip: chip, version: adapterVersion.map { cut($0, 60) }?.nonEmpty, link: link),
            log: log.map { String($0.suffix(1_500_000)) })   // the server takes 2 MB at most
    }

    /// The first `n` Unicode code points: the server counts text the same way.
    nonisolated static func cut(_ s: String, _ n: Int) -> String { String(String.UnicodeScalarView(s.unicodeScalars.prefix(n))) }

    /// A payload with this Mac's adapter. `log` is the redacted report text from `reportText()`.
    /// The user's text loses the license key, the hardware ids and the computer names too: people paste FORScan's screens.
    /// `ids` and `names` come from `loggedIdentifiers()`, read off the main thread by the caller.
    func payload(kind: String, text: String? = nil, email: String? = nil, log: String? = nil, car: CarInfo? = nil,
                 ids: [String] = [], names: [String] = []) -> ReportPayload {
        Self.payload(kind: kind, text: text, email: email, log: log, car: car, chip: chip, adapterVersion: adapter?.version, port: port,
                     secrets: text == nil ? [] : Self.secrets(prefix.appendingPathComponent("user.reg")) + ids,
                     names: text == nil ? [] : names)
    }

    /// Posts to the report server. True only when it answers 2xx with "ok": true.
    func send(_ p: ReportPayload) async -> Bool {
        guard let body = try? JSONEncoder().encode(p) else { return false }
        var req = URLRequest(url: Links.reports, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let ok = (200..<300).contains(status) && (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["ok"] as? Bool == true
            say(ok ? "Sent: \(p.kind)" : "Not sent: \(p.kind), HTTP \(status)")
            return ok
        } catch {
            say("Not sent: \(p.kind), \(error.localizedDescription)")
            return false
        }
    }

    static func payloadSelfTest() -> [String] {
        var fails: [String] = []
        let json = { (p: ReportPayload) in String(decoding: (try? JSONEncoder().encode(p)) ?? Data(), as: UTF8.self) }
        let worked = json(payload(kind: "worked", car: CarInfo(model: "Ford Focus", year: "2018"),
                                  chip: "FTDI", adapterVersion: "ELM327 v1.5", port: "/dev/cu.usbserial-120"))
        for want in [#""model":"Ford Focus""#, #""year":"2018""#, #""link":"usb""#, #""kind":"worked""#] where !worked.contains(want) {
            fails.append("worked payload lacks \(want)")
        }
        for bad in [#""log""#, #""text""#, #""email""#, "1FA"] where worked.contains(bad) { fails.append("worked payload has \(bad)") }
        let problem = json(payload(kind: "problem", text: "  It froze  ", email: " ", port: "tcp:192.168.0.10:35000"))
        if !problem.contains(#""text":"It froze""#) || problem.contains(#""email""#) || !problem.contains(#""link":"wifi""#) {
            fails.append("problem payload \(problem)")
        }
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
    case worked(CarInfo, Date) // asked at that time; dropped after 24 hours
    case backup                // no As-Built backup yet, at Open FORScan
    var id: String {
        switch self {
        case .report: "report"
        case .worked: "worked"
        case .backup: "backup"
        }
    }
}

extension Engine {
    /// After FORScan closes: if this session's part of FORScan's log shows a car, ask once whether it worked.
    func askIfItWorked() {
        guard let start = forscanLogStart else { return }
        forscanLogStart = nil
        if case .report? = prompt { return }   // never replace a report being written
        guard Settings.on("askWorked"), !UserDefaults.standard.bool(forKey: "askedWorked"),
              let url = forscanLog() else { return }
        Task {
            guard let car = await Task.detached(operation: { Self.sessionCar(url, from: start) }).value else { return }
            if case .report? = prompt { return }   // started while the log was read
            prompt = .worked(car, Date())
        }
    }

    /// The car in the part of FORScan's log written after byte `start`.
    nonisolated static func sessionCar(_ url: URL, from start: UInt64) -> CarInfo? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        // A log that shrank was started over: this session's start is unknown, so don't guess.
        guard let end = try? h.seekToEnd(), end > start, (try? h.seek(toOffset: start)) != nil,
              let data = try? h.readToEnd() else { return nil }
        return carInfo(log: String(decoding: data, as: UTF8.self))
    }

    /// The report text for the first failed Set Up step, in English like the logs, or nil when none failed.
    nonisolated static func setupFailure(_ steps: [(name: String, state: StepState)]) -> String? {
        for step in steps { if case .failed(let message) = step.state { return "Set Up failed at \(step.name): \(message)" } }
        return nil
    }

    /// Plugd's own Set Up steps, as the Set Up panel shows them.
    var setupSteps: [(name: String, state: StepState)] {
        #if arch(arm64)
        return [("Rosetta", rosetta), ("Wine", wine), ("FORScan", forscan)]
        #else
        return [("Wine", wine), ("FORScan", forscan)]
        #endif
    }

    /// An error alert that gets a Report This Problem button.
    func showError(_ message: String) {
        notice = message
        noticeReportable = true
    }

    static func setupFailureSelfTest() -> [String] {
        var fails: [String] = []
        if setupFailure([("Rosetta", .done), ("Wine", .failed("Download failed (error 404)")), ("FORScan", .failed("later"))])
            != "Set Up failed at Wine: Download failed (error 404)" { fails.append("setupFailure picks the first failed step") }
        if setupFailure([("Wine", .done), ("FORScan", .running("Downloading"))]) != nil { fails.append("setupFailure with nothing failed") }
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
        case .worked(let car, _): WorkedSheet(car: car)
        case .backup: BackupSheet()
        }
    }
}

struct ReportSheet: View {
    @EnvironmentObject var engine: Engine
    @State var text: String
    @State private var email = ""
    @State private var includeLog = true
    @State private var sending = false
    @State private var sent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Report a Problem").headline()
            if sent {
                Label("Sent. Thank you.", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.good).font(.ui(13, .semibold))
                Text("I read every report. If you gave your email, I will write back.").foregroundStyle(Theme.soft)
                HStack {
                    Spacer()
                    Button("Done") { engine.prompt = nil }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
                }
            } else {
                Text("What went wrong?").font(.ui(13, .semibold))
                TextEditor(text: $text)
                    .frame(height: 110)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.soft.opacity(0.3)))
                    .accessibilityLabel(Text("What went wrong?"))
                Text("Your email, if you want a reply").font(.ui(13, .semibold)).padding(.top, 4)
                TextField("Optional", text: $email).textFieldStyle(.roundedBorder)
                Toggle("Include logs", isOn: $includeLog).padding(.top, 4)
                Text("Plugd's and FORScan's logs help me find the cause. The license key, hardware id, VIN, your Mac user name and your computer name are removed first.")
                    .font(.ui(12)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    if sending { ProgressView().controlSize(.small) }
                    Button("Cancel") { engine.prompt = nil }.keyboardShortcut(.cancelAction).disabled(sending)
                    Button("Send") { Task { await send() } }
                        .buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction)
                        .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.top, 6)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private func send() async {
        sending = true
        let log: String?
        let ids: (ids: [String], names: [String])
        if includeLog {
            let r = await engine.reportWithIdentifiers()
            log = r.report
            ids = (r.ids, r.names)
        } else {
            log = nil
            ids = await engine.loggedIdentifiers()
        }
        // Built once: the fallback saves this same redacted text, never what the person typed.
        let p = engine.payload(kind: "problem", text: text, email: email, log: log, ids: ids.ids, names: ids.names)
        let ok = await engine.send(p)
        sending = false
        if ok { sent = true; return }
        engine.prompt = nil
        let saved = p.text ?? ""
        // The fallback shows an alert: wait for the sheet to finish closing first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { engine.saveReport(text: saved, log: log) }
    }
}

struct WorkedSheet: View {
    @EnvironmentObject var engine: Engine
    let car: CarInfo
    private var name: String { car.year.map { "\(car.model) (\($0))" } ?? car.model }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Did it work?").headline()
            Text("Did FORScan connect to your \(name)?")
            Text("Yes sends only the car's model and year, your adapter type and Plugd's version. It helps make Plugd work with more cars.")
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
        UserDefaults.standard.set(true, forKey: "askedWorked")
        switch yes {
        case true?:
            let p = engine.payload(kind: "worked", car: car)
            engine.prompt = nil
            engine.starNote = .ask
            Task { _ = await engine.send(p) }   // a failure here is not worth bothering the user about
        case false?:
            engine.prompt = .report(String(format: L("FORScan did not connect to my %@."), name))
        case nil:
            engine.prompt = nil
        }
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
                    Text("Plugd is free and made by one person. If it helped you, a star on GitHub helps other owners find it.")
                        .font(.ui(12)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    Button { Task { await engine.starPlugd() } } label: {
                        HStack(spacing: 6) {
                            Text("Star on GitHub")
                            if note == .sending { ProgressView().controlSize(.mini) } else if opensPage { Image(systemName: "arrow.up.forward").font(.system(size: 10, weight: .semibold)) }
                        }
                    }
                    .buttonStyle(BrandButtonStyle()).disabled(note == .sending).padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { engine.starNote = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.dim).frame(width: 20, height: 20).contentShape(Rectangle()) }
                .buttonStyle(.plain).help("Close").accessibilityLabel("Close")
        }
        .padding(14).frame(width: 320)
        .background(Theme.sheet, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.edge))
        .shadow(color: .black.opacity(0.16), radius: 14, y: 5)
        .task { opensPage = await Engine.signedInGitHub() == nil }
        .accessibilityElement(children: .contain)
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
                // PLUGD_PROMPT=report|worked|thanks|backup opens that sheet; setupfail, avfail, sitefail and error show a failure. For screenshots.
                switch ProcessInfo.processInfo.environment["PLUGD_PROMPT"] {
                case "report": engine.prompt = .report("")
                case "worked": engine.prompt = .worked(CarInfo(model: "Ford Focus", year: "2018"), Date())
                case "thanks": engine.starNote = .ask
                case "backup": engine.prompt = .backup
                case "setupfail": engine.wine = .failed("Download failed (error 404)")
                case "avfail": engine.wine = .failed(Blocked.label)
                case "sitefail": engine.wine = .done; engine.forscan = .failed(Engine.siteLabel)
                case "error": engine.showError(String(format: L("Could not save the recording: %@"), "The disk is full."))
                default: break
                }
            }
    }

    private var shown: Binding<Prompt?> {
        Binding(get: { Engine.shown(engine.prompt, askWorked: Settings.on("askWorked")) }, set: { engine.prompt = $0 })
    }
}
