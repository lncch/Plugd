import AppKit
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
                                    chip: String? = nil, adapterVersion: String? = nil, port: String? = nil) -> ReportPayload {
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
            kind: kind, text: trimmed(text), email: trimmed(email),
            app: .init(version: info?["CFBundleShortVersionString"] as? String ?? "?", build: info?["CFBundleVersion"] as? String ?? "?",
                       macos: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)", arch: arch),
            car: car,
            adapter: port == nil ? nil : .init(chip: chip, version: adapterVersion?.nonEmpty, link: link),
            log: log.map { String($0.suffix(1_500_000)) })   // the server takes 2 MB at most
    }

    /// A payload with this Mac's adapter. `includeLog` adds the redacted report text.
    func payload(kind: String, text: String? = nil, email: String? = nil, includeLog: Bool = false, car: CarInfo? = nil) -> ReportPayload {
        Self.payload(kind: kind, text: text, email: email, log: includeLog ? reportText() : nil, car: car,
                     chip: chip, adapterVersion: adapter?.version, port: port)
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
        return fails
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
