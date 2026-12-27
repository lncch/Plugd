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
                guard let ids = e.supported() else { return Task.isCancelled ? nil : ELM.noCar }
                if Task.isCancelled { return nil }
                let pids = ELM.pids.filter { ids.contains($0.id) }
                guard !pids.isEmpty else { return "No supported readings found." }
                await MainActor.run {
                    self.liveSupported = pids.map(\.id)
                    if self.codes == .failed(ELM.noCar) { self.codes = nil }   // it answers now
                }
                let vin = e.vin()
                await MainActor.run { self.recognize(vin: vin) }
                var misses = 0
                while !Task.isCancelled {
                    var got = false
                    // The whole window updates with every change, so readings go to the screen at most 10 times a second.
                    var fresh: [UInt8: Double] = [:]
                    var shown = Date()
                    for pid in pids where !Task.isCancelled {
                        guard let v = e.value(of: pid) else { continue }
                        got = true
                        fresh[pid.id] = v
                        if Date().timeIntervalSince(shown) >= 0.1 {
                            let new = fresh
                            await MainActor.run { self.readings.live.merge(new) { $1 } }
                            fresh = [:]
                            shown = Date()
                        }
                    }
                    let rest = fresh
                    if got { await MainActor.run { self.readings.live.merge(rest) { $1 }; self.noteHistory(); self.recordRow() } }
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

    /// Keeps the last minute of every reading, and a little more so the line reaches the edge.
    func noteHistory(now: Double = CACurrentMediaTime()) {
        for (id, v) in readings.live { readings.history[id] = Trace.pushed(.init(t: now, v: v), onto: readings.history[id] ?? []) }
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
            if reveal { tell(L("Recording saved"), action: (L("Show in Finder"), { [weak self] in self?.reveal(url) })) }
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
        PageFrame(.dashboard, most: 1680) { actions } content: {
            if engine.liveTask == nil {
                Text(LocalizedStringKey(hint)).foregroundStyle(engine.liveError == nil ? Theme.soft : Theme.warn)
                    .fixedSize(horizontal: false, vertical: true)
            } else if engine.liveSupported == nil {
                HStack(spacing: 10) {
                    Wait()
                    Text("Finding the car… up to 15 seconds.").foregroundStyle(Theme.soft)
                }
            }
            Traces(readings: engine.readings, ids: engine.liveSupported ?? [])
            if engine.liveSupported != nil {
                Text("Only the readings your car reports are shown. Oil life and the odometer need Ford-only requests; they come later.")
                    .font(.ui(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
        }
        // Starts by itself once the adapter is free (the window reads its version first). Stop and errors stay stopped.
        .task(id: engine.canUseAdapter) {
            if engine.canUseAdapter, !stopped, engine.liveError == nil { engine.startLive() }
        }
        .onDisappear { Task { await engine.stopLive() } }
    }

    @ViewBuilder private var actions: some View {
        if engine.liveTask != nil {
            if engine.liveSupported != nil {
                if let since = engine.recordingSince {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.bad).frame(width: 7, height: 7)
                        Text(since, style: .timer).font(.ui(13).monospacedDigit()).environment(\.locale, OS.westernDigits)
                    }
                    .fixedSize()
                    Button("Stop Recording") { engine.stopRecording() }
                } else {
                    Button("Record") { engine.startRecording() }
                        .help("Saves every reading to a CSV file you can open in Numbers or Excel.")
                }
            }
            Button("Stop") { stopped = true; Task { await engine.stopLive() } }
        } else {
            Button("Start") { stopped = false; engine.startLive() }
                .buttonStyle(BrandButtonStyle())
                .disabled(!engine.canUseAdapter)
        }
    }

    private var hint: String {
        if engine.port == nil { return "Plug in an adapter first." }
        if let e = engine.liveError { return e }
        if engine.running { return "FORScan is open. Quit it to see live data." }
        if engine.portHeld { return "Another program is using the adapter." }
        return "Ignition on, adapter switch on HS. Reads live values about once a second."
    }
}

/// One line per reading: the number now, and how it moved in the last minute.
private struct Traces: View {
    @ObservedObject var readings: Readings
    let ids: [UInt8]
    @Environment(\.room) private var room

    var body: some View {
        // Before the car answers, the first five wait with a dash.
        let all = ids.isEmpty ? Array(ELM.pids.filter { $0.id != 0x42 }.prefix(5)) : ELM.pids.filter { ids.contains($0.id) }
        if room.double, all.count > 5 {
            let half = (all.count + 1) / 2
            HStack(alignment: .top, spacing: 48) { column(all.prefix(half)); column(all.dropFirst(half)) }
        } else {
            column(all[...])
        }
    }

    private func column(_ pids: ArraySlice<ELM.PID>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Last 60 seconds")
                Spacer()
                Text("Now")
            }
            .font(.ui(12)).foregroundStyle(Theme.dim).padding(.bottom, 10)
            .environment(\.layoutDirection, .leftToRight)   // time runs to the right in every language, as in the lines below
            .padding(.leading, TraceRow.label)
            ForEach(pids, id: \.id) { pid in
                TraceRow(pid: pid, value: readings.live[pid.id], history: readings.history[pid.id] ?? [])
            }
            Line()
        }
    }
}

/// The numbers change without an animation: readings never stop, so rolling digits took most of a processor core.
private struct TraceRow: View {
    static let label: CGFloat = 172
    let pid: ELM.PID
    let value: Double?
    let history: [Trace.Point]
    @Environment(\.room) private var room

    var body: some View {
        VStack(spacing: 0) {
            Line()
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(LocalizedStringKey(pid.name)).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.85)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(verbatim: value.map(pid.format) ?? "–").font(.system(size: 24, weight: .semibold).monospacedDigit())
                        Text(L(pid.unit)).foregroundStyle(Theme.dim)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    if !room.short { Text(verbatim: range).font(.ui(12).monospacedDigit()).foregroundStyle(Theme.dim) }
                }
                .padding(.trailing, 12).frame(width: Self.label, alignment: .leading)
                TraceView(points: history, least: Trace.least(pid.unit)).frame(height: room.short ? 42 : 56)
            }
            .padding(.vertical, room.short ? 8 : 13)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LocalizedStringKey(pid.name)))
        .accessibilityValue(Text(verbatim: value.map { "\(pid.format($0)) \(L(pid.unit))" } ?? "–"))
    }

    /// The lowest and highest value on the line.
    private var range: String {
        guard let lo = history.map(\.v).min(), let hi = history.map(\.v).max() else { return " " }
        return "\u{2066}\(pid.format(lo)) – \(pid.format(hi))\u{2069}"
    }
}

/// Where the points of a line go.
enum Trace {
    struct Point: Equatable { var t, v: Double }
    static let seconds = 60.0

    static func pushed(_ p: Point, onto a: [Point]) -> [Point] { a.filter { $0.t > p.t - seconds - 5 } + [p] }

    /// A steady reading must look steady: the line is never scaled to less than this.
    static func least(_ unit: String) -> Double {
        switch unit {
        case "rpm": 1000
        case "V": 1
        case "g/s", "L/h": 4
        case "°C": 10
        default: 20
        }
    }

    /// Lowest and highest value on the picture. The old scale stays while it still fits, so the line doesn't jump about.
    static func scale(_ v: [Double], least: Double, old: ClosedRange<Double>?) -> ClosedRange<Double> {
        guard let lo = v.min(), let hi = v.max() else { return old ?? 0...least }
        let span = max(hi - lo, least)
        if let old, old.contains(lo), old.contains(hi), old.upperBound - old.lowerBound < span * 2.5 { return old }
        let mid = (lo + hi) / 2, half = span * 0.6
        return (mid - half)...(mid + half)
    }

    /// The newest point sits at the right edge; y goes up.
    static func place(_ p: Point, newest: Double, in size: CGSize, _ s: ClosedRange<Double>) -> CGPoint {
        CGPoint(x: size.width * (1 - (newest - p.t) / seconds), y: size.height * (p.v - s.lowerBound) / (s.upperBound - s.lowerBound))
    }
}

private struct TraceView: NSViewRepresentable {
    let points: [Trace.Point]
    let least: Double

    func makeNSView(context: Context) -> TraceLayers { TraceLayers() }
    func updateNSView(_ v: TraceLayers, context: Context) { v.show(points, least: least) }
}

/// The line slides left as time passes, and its dot rides on the newest value. Core Animation moves both outside Plugd,
/// so it costs almost no processor time; a SwiftUI animation here would draw every line 60 times a second.
private final class TraceLayers: NSView {
    private let grid = CAShapeLayer(), pane = CALayer(), line = CAShapeLayer(), dot = CALayer()
    private var points: [Trace.Point] = []
    private var scale: ClosedRange<Double>?
    private var least = 1.0
    /// Room for the dot at the right edge.
    private var plot: CGSize { CGSize(width: max(bounds.width - 4, 1), height: max(bounds.height - 6, 1)) }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        pane.masksToBounds = true
        pane.addSublayer(line)
        for l in [grid, pane, dot] { layer?.addSublayer(l) }
        for l in [grid, line] { l.fillColor = nil; l.anchorPoint = .zero }
        line.lineWidth = 1.5
        line.lineJoin = .round
        line.lineCap = .round
        grid.lineWidth = 1
        dot.bounds = CGRect(x: 0, y: 0, width: 7, height: 7)
        dot.cornerRadius = 3.5
        dot.isHidden = true
    }
    required init?(coder: NSCoder) { nil }

    func show(_ new: [Trace.Point], least: Double) {
        self.least = least
        guard new.last != points.last else { return }
        let old = points.last, before = scale
        points = new
        scale = new.isEmpty ? nil : Trace.scale(new.map(\.v), least: least, old: before)
        // Where things are on screen right now, also in the middle of the last move.
        let slid = line.presentation()?.position.x ?? line.position.x, y = dot.presentation()?.position.y ?? dot.position.y
        draw()
        guard let old, let now = new.last, !Animation.still, pane.bounds.width > 0, window != nil else { return }
        let step = min(max(now.t - old.t, 0.05), 2)
        func move(_ l: CALayer, _ key: String, from: Any, _ time: Double) {
            let a = CABasicAnimation(keyPath: key)
            a.fromValue = from
            a.duration = time
            l.add(a, forKey: key)
        }
        move(line, "position.x", from: slid + plot.width * (now.t - old.t) / Trace.seconds, step)
        move(dot, "position.y", from: y, step)
        if let before, before != scale { move(line, "path", from: path(before), 0.3) }
    }

    private func path(_ s: ClosedRange<Double>) -> CGPath {
        let p = CGMutablePath(), newest = points.last?.t ?? 0
        if points.count > 1 { p.addLines(between: points.map { Trace.place($0, newest: newest, in: plot, s) }) }
        return p
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pane.frame = CGRect(x: 0, y: 0, width: plot.width, height: bounds.height)
        line.position = CGPoint(x: 0, y: 3)
        let rows = CGMutablePath()
        for y in [3, bounds.height / 2, bounds.height - 3] { rows.move(to: CGPoint(x: 0, y: y.rounded() + 0.5)); rows.addLine(to: CGPoint(x: bounds.width, y: y.rounded() + 0.5)) }
        grid.path = rows
        if let scale, let last = points.last {
            line.path = path(scale)
            dot.position = CGPoint(x: plot.width, y: Trace.place(last, newest: last.t, in: plot, scale).y + 3)
        } else {
            line.path = nil
        }
        dot.isHidden = points.isEmpty
        CATransaction.commit()
    }

    override func layout() { super.layout(); draw(); color() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); color() }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        for l in [grid, line, dot] { l.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    private func color() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            grid.strokeColor = NSColor(Theme.line).cgColor
            line.strokeColor = NSColor(Theme.ink).cgColor
            dot.backgroundColor = NSColor(Theme.ink).cgColor
            CATransaction.commit()
        }
    }
}

enum DashboardTests {
    static func selfTest() -> [String] {
        var fails: [String] = []
        let size = CGSize(width: 60, height: 20)
        let at = { (t: Double, v: Double) in Trace.place(.init(t: t, v: v), newest: 100, in: size, 0...10) }
        if at(100, 10) != CGPoint(x: 60, y: 20) || at(70, 5) != CGPoint(x: 30, y: 10) || at(40, 0) != .zero { fails.append("trace points") }
        let flat = Trace.scale([90, 90], least: 10, old: nil)
        if flat != 84...96 { fails.append("trace flat line \(flat)") }
        if Trace.scale([88, 92], least: 10, old: flat) != flat { fails.append("trace scale moved without need") }
        if !Trace.scale([88, 120], least: 10, old: flat).contains(120) { fails.append("trace scale too small") }
        if Trace.scale([90, 91], least: 10, old: 0...200) == 0...200 { fails.append("trace scale stayed too large") }
        let kept = Trace.pushed(.init(t: 100, v: 4), onto: [.init(t: 10, v: 1), .init(t: 50, v: 2)])
        if kept != [.init(t: 50, v: 2), .init(t: 100, v: 4)] { fails.append("trace history keep") }
        return fails
    }
}

extension ELM.PID {
    func format(_ v: Double) -> String {
        unit == "V" ? String(format: "%.1f", v) : String(format: "%.0f", v)
    }
}
