import SwiftUI

extension Engine {
    /// Opens the adapter and keeps reading the supported PIDs until stopLive().
    func startLive() {
        guard liveTask == nil, let port, canUseAdapter else { return }
        serialBusy = true
        liveError = nil
        liveSupported = nil   // back to "Finding the car…" until this session's car answers
        readings.live = [:]
        readings.history = [:]
        liveTask = Task {
            // The loop runs off the main thread; pass Stop (cancel) through to it.
            let loop = Task.detached { [self] () -> String? in
                guard let e = ELM.open(port) else { return Task.isCancelled ? nil : "The adapter did not answer. Unplug it and plug it back in." }
                defer { e.close() }
                if Task.isCancelled { return nil }
                guard let ids = e.supported() else { return Task.isCancelled ? nil : "No answer from the car. Turn the ignition on and set the adapter switch to HS." }
                if Task.isCancelled { return nil }
                let pids = ELM.pids.filter { ids.contains($0.id) }
                guard !pids.isEmpty else { return "No supported readings found." }
                await MainActor.run { self.liveSupported = pids.map(\.id) }
                var misses = 0
                while !Task.isCancelled {
                    var got = false
                    for pid in pids where !Task.isCancelled {
                        guard let v = e.value(of: pid) else { continue }
                        got = true
                        await MainActor.run { self.readings.live[pid.id] = v }
                    }
                    if got { await MainActor.run { self.noteHistory(); self.recordRow() } }
                    // Unplugged or ignition off: stop instead of spinning.
                    misses = got ? 0 : misses + 1
                    if misses >= 3 { return Task.isCancelled ? nil : "The car stopped answering." }
                }
                return nil
            }
            let error = await withTaskCancellationHandler { await loop.value } onCancel: { loop.cancel() }
            liveError = error
            liveTask = nil
            serialBusy = false
            stopRecording()   // Stop, an error or opening FORScan all save what was recorded
            if let error { say("Dashboard: \(error)") }
        }
    }

    func stopLive() async {
        guard let task = liveTask else { return }
        task.cancel()
        await task.value
    }

    /// Keeps the newest 120 passes of every reading.
    func noteHistory() {
        for (id, v) in readings.live { readings.history[id] = Self.pushed(v, onto: readings.history[id] ?? [], keep: 120) }
    }

    nonisolated static func pushed(_ v: Double, onto a: [Double], keep: Int) -> [Double] {
        Array((a + [v]).suffix(keep))
    }

    // MARK: - Recording

    func startRecording() {
        recordRows = []
        recordingSince = Date()
    }

    /// One CSV row after each pass over the readings.
    func recordRow() {
        guard let since = recordingSince, let ids = liveSupported else { return }
        recordRows.append(Self.csvRow(Date().timeIntervalSince(since), ids.map { readings.live[$0] }))
    }

    /// Saves the recording into the files folder and shows it in Finder.
    func stopRecording(reveal: Bool = true) {
        guard let since = recordingSince else { return }
        recordingSince = nil
        guard let ids = liveSupported, !recordRows.isEmpty else { return }
        let url = filesDir.appendingPathComponent("Dashboard \(Self.isoFormatter("yyyy-MM-dd HH.mm.ss").string(from: since)).csv")
        do {
            try FileManager.default.createDirectory(at: filesDir, withIntermediateDirectories: true)
            try Self.csv(ids, recordRows).write(to: url, atomically: true, encoding: .utf8)
            say("Saved \(recordRows.count) readings to \(url.lastPathComponent)")
            refreshFiles()
            if reveal { self.reveal(url) }
            recordRows = []
        } catch {
            // Stop Recording can try again while its button is on screen; otherwise the recording ends here.
            if liveTask != nil { recordingSince = since } else { recordRows = [] }
            showError(String(format: L("Could not save the recording: %@"), error.localizedDescription))
        }
    }

    /// A byte order mark first, so Excel reads °C right.
    nonisolated static func csv(_ ids: [UInt8], _ rows: [String]) -> String {
        let names = ids.compactMap { id in ELM.pids.first { $0.id == id }.map { "\($0.name) (\($0.unit))" } }
        return "\u{FEFF}" + ([(["Seconds"] + names).joined(separator: ",")] + rows).joined(separator: "\n") + "\n"
    }

    nonisolated static func csvRow(_ seconds: Double, _ values: [Double?]) -> String {
        ([String(format: "%.1f", seconds)] + values.map { $0.map { String(format: "%.1f", $0) } ?? "" }).joined(separator: ",")
    }
}

struct DashboardPage: View {
    @EnvironmentObject var engine: Engine
    @State private var stopped = false

    var body: some View {
        HStack(spacing: 10) {
            if engine.liveTask != nil {
                Button { stopped = true; Task { await engine.stopLive() } } label: { Label("Stop", systemImage: "stop.fill") }
                if engine.liveSupported == nil {
                    ProgressView().controlSize(.small)
                    Text("Finding the car… up to 15 seconds.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Circle().fill(.green).frame(width: 8, height: 8)
                    Text("Live").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if let since = engine.recordingSince {
                        Text(since, style: .timer).font(.caption.monospacedDigit()).foregroundStyle(.red)
                        Button { engine.stopRecording() } label: { Label("Stop Recording", systemImage: "stop.circle") }
                    } else {
                        Button { engine.startRecording() } label: { Label("Record", systemImage: "record.circle") }
                            .help("Saves every reading to a CSV file you can open in Numbers or Excel.")
                    }
                }
            } else {
                Button { stopped = false; engine.startLive() } label: { Label("Start", systemImage: "play.fill") }
                    .disabled(!engine.canUseAdapter)
                Text(LocalizedStringKey(hint)).font(.caption).foregroundStyle(engine.liveError == nil ? Color.secondary : .orange)
            }
        }
        if let ids = engine.liveSupported {
            Gauges(readings: engine.readings, ids: ids)
            Text("Only the readings your car reports are shown. Oil life and the odometer need Ford-only requests; they come later.")
                .font(.caption).foregroundStyle(.secondary)
        }
        // Starts by itself once the adapter is free (the window reads its version first). Stop and errors stay stopped.
        Color.clear.frame(height: 0).task(id: engine.canUseAdapter) {
            if engine.canUseAdapter, !stopped, engine.liveError == nil { engine.startLive() }
        }
        .onDisappear { Task { await engine.stopLive() } }
    }

    private var hint: String {
        if let e = engine.liveError { return e }
        if engine.port == nil { return "Plug in an adapter first." }
        if engine.running {
            // Only say FORScan holds the adapter when something does: a Wi-Fi port is never checked by lsof.
            if engine.portHeld || engine.port.map(Engine.isWiFi) == true { return "FORScan is using the adapter. Quit it to see live data." }
            return "FORScan is open. Quit it to see live data."
        }
        if engine.portHeld { return "Another program is using the adapter." }
        return "Ignition on, adapter switch on HS. Reads live values about once a second."
    }
}

/// The numbers change without an animation: readings never stop, so rolling digits took most of a processor core.
private struct Gauges: View {
    @ObservedObject var readings: Readings
    let ids: [UInt8]
    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(ELM.pids.filter { ids.contains($0.id) }, id: \.id) { pid in
                Gauge(pid: pid, value: readings.live[pid.id], history: readings.history[pid.id] ?? [])
            }
        }
    }
}

private struct Gauge: View {
    let pid: ELM.PID
    let value: Double?
    let history: [Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizedStringKey(pid.name)).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value.map(pid.format) ?? "–").font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                Text(pid.unit).font(.callout).foregroundStyle(.secondary)
            }
            Sparkline(values: history).frame(height: 20).accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

/// A plain line of the recent values, scaled to its own lowest and highest.
struct Sparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            Path { path in
                for (i, p) in Self.points(values, in: geo.size).enumerated() {
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
            }
            .stroke(Color.accentColor.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }

    /// A flat series sits in the middle; fewer than two values draw nothing.
    static func points(_ v: [Double], in size: CGSize) -> [CGPoint] {
        guard v.count > 1, let lo = v.min(), let hi = v.max() else { return [] }
        let span = hi - lo
        return v.enumerated().map { i, x in
            CGPoint(x: size.width * CGFloat(i) / CGFloat(v.count - 1),
                    y: span == 0 ? size.height / 2 : size.height * (1 - CGFloat((x - lo) / span)))
        }
    }

    static func selfTest() -> [String] {
        var fails: [String] = []
        let p = points([0, 5, 10], in: CGSize(width: 100, height: 20))
        if p != [CGPoint(x: 0, y: 20), CGPoint(x: 50, y: 10), CGPoint(x: 100, y: 0)] { fails.append("sparkline points \(p)") }
        if points([3, 3], in: CGSize(width: 10, height: 20)).map(\.y) != [10, 10] { fails.append("sparkline flat") }
        if !points([1], in: CGSize(width: 10, height: 10)).isEmpty { fails.append("sparkline one value") }
        if Engine.pushed(4, onto: [1, 2, 3], keep: 3) != [2, 3, 4] { fails.append("history keep") }
        return fails
    }
}

enum DashboardTests {
    static func selfTest() -> [String] { Sparkline.selfTest() }
}

extension ELM.PID {
    func format(_ v: Double) -> String {
        unit == "V" ? String(format: "%.1f", v) : String(format: "%.0f", v)
    }
}
