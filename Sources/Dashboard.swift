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
        PageFrame(.dashboard) { actions } content: {
            if engine.liveTask == nil {
                Text(LocalizedStringKey(hint)).font(.system(size: 14)).foregroundStyle(engine.liveError == nil ? Theme.soft : Theme.warn)
                    .fixedSize(horizontal: false, vertical: true)
            } else if engine.liveSupported == nil {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Finding the car… up to 15 seconds.").foregroundStyle(Theme.soft)
                }
            }
            Gauges(readings: engine.readings, ids: engine.liveSupported ?? [])
            if engine.liveSupported != nil {
                Text("Only the readings your car reports are shown. Oil life and the odometer need Ford-only requests; they come later.")
                    .font(.callout).foregroundStyle(Theme.soft)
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
                    Text(since, style: .timer).font(.body.monospacedDigit()).foregroundStyle(Theme.bad)
                    Button { engine.stopRecording() } label: { Label("Stop Recording", systemImage: "stop.circle") }
                } else {
                    Button { engine.startRecording() } label: { Label("Record", systemImage: "record.circle") }
                        .help("Saves every reading to a CSV file you can open in Numbers or Excel.")
                }
            }
            Button { stopped = true; Task { await engine.stopLive() } } label: { Label("Stop", systemImage: "stop.fill") }
        } else {
            Button { stopped = false; engine.startLive() } label: { Label("Start", systemImage: "play.fill") }
                .buttonStyle(BrandButtonStyle())
                .disabled(!engine.canUseAdapter)
        }
    }

    private var hint: String {
        if engine.port == nil { return "Plug in an adapter first." }
        if let e = engine.liveError { return e }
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
    /// Engine speed and speed are the two big dials, as in a car. They are there before the first reading too.
    private static let dials: [(id: UInt8, top: Double, step: Double, scale: Double)] = [(0x0C, 8000, 1000, 1000), (0x0D, 240, 40, 1)]
    private let columns = [GridItem(.adaptive(minimum: 200), spacing: 28)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 28) {
                ForEach(Self.dials, id: \.id) { d in
                    if let pid = ELM.pids.first(where: { $0.id == d.id }) {
                        Dial(pid: pid, value: readings.live[pid.id], top: d.top, step: d.step, scale: d.scale)
                    }
                }
            }
            .environment(\.layoutDirection, .leftToRight)   // dials turn the same way in every language
            // Before the car answers, the first six wait with a dash.
            let small = ELM.pids.filter { p in !Self.dials.contains { $0.id == p.id } }
            let rest = ids.isEmpty ? Array(small.prefix(6)) : small.filter { ids.contains($0.id) }
            if !rest.isEmpty {
                LazyVGrid(columns: columns, spacing: 0) {
                    ForEach(rest, id: \.id) { pid in
                        Gauge(pid: pid, value: readings.live[pid.id], history: readings.history[pid.id] ?? [])
                    }
                }
            }
        }
    }
}

/// A round dial with a needle. Without a reading the needle rests at zero and the number is a dash.
private struct Dial: View {
    let pid: ELM.PID
    let value: Double?
    let top, step, scale: Double

    var body: some View {
        ZStack {
            Face(top: top, step: step, scale: scale).equatable()
            Needle(part: value.map { min(max($0 / top, 0), 1) })
            if scale > 1 {
                Text(verbatim: "\u{2066}× \(Int(scale))\u{2069}").font(.callout).foregroundStyle(Theme.soft).offset(y: 34)
            }
            VStack(spacing: 0) {
                Text(verbatim: value.map { "\u{2066}\(pid.format($0))\u{2069}" } ?? "–").font(.system(size: 32, weight: .bold).monospacedDigit())
                Text(L(pid.unit)).font(.callout).foregroundStyle(Theme.soft)
            }
            .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 4)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 236).frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LocalizedStringKey(pid.name)))
        .accessibilityValue(Text(verbatim: value.map { "\(pid.format($0)) \(L(pid.unit))" } ?? "–"))
    }
}

/// The needle and the amber arc behind it. They glide to each new reading. Core Animation moves them outside Plugd,
/// so it costs almost no processor time; a SwiftUI animation here would draw the dial 60 times a second.
private struct Needle: NSViewRepresentable {
    /// 0…1 along the dial, or nil before the first reading.
    let part: Double?

    func makeNSView(context: Context) -> NeedleView { NeedleView() }
    func updateNSView(_ v: NeedleView, context: Context) { v.show(part) }
}

private final class NeedleView: NSView {
    private let arc = CAShapeLayer(), needle = CAShapeLayer(), hub = CAShapeLayer()
    private var part: Double?
    override var isFlipped: Bool { true }   // y goes down, as in Face

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        for l in [arc, needle, hub] { l.fillColor = nil; l.lineCap = .round; layer?.addSublayer(l) }
        arc.lineWidth = 7
        needle.lineWidth = 4
    }
    required init?(coder: NSCoder) { nil }

    func show(_ new: Double?) {
        guard new != part else { return }
        let first = part == nil
        part = new
        if first || new == nil { color() }
        // The needle points up in its own picture, so the dial is -130° to 130° and never passes the half turn where angles jump.
        move(needle, "transform.rotation.z", to: ((new ?? 0) * 260 - 130) * .pi / 180)
        move(arc, "strokeEnd", to: new ?? 0)
    }

    /// From where it is on screen right now, also in the middle of the last move.
    private func move(_ l: CALayer, _ key: String, to end: Double) {
        let from = l.presentation()?.value(forKeyPath: key) ?? l.value(forKeyPath: key)
        still { l.setValue(end, forKeyPath: key) }
        guard !Animation.still, window != nil else { return }
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = from
        a.toValue = end
        a.duration = 0.5
        a.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
        l.add(a, forKey: key)
    }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        let o = CGPoint(x: bounds.midX, y: bounds.midY), r = bounds.width / 2
        still {
            for l in [arc, needle, hub] { l.bounds = bounds; l.position = o }
            let ring = CGMutablePath()
            ring.addArc(center: o, radius: max(r - 5, 0), startAngle: Face.angle(0) * .pi / 180, endAngle: Face.angle(1) * .pi / 180, clockwise: false)
            arc.path = ring
            arc.strokeEnd = part ?? 0
            let line = CGMutablePath()
            line.move(to: Face.point(o, 90, r * 0.12))
            line.addLine(to: Face.point(o, -90, r * 0.5))
            needle.path = line
            needle.setValue(((part ?? 0) * 260 - 130) * .pi / 180, forKeyPath: "transform.rotation.z")
            hub.path = CGPath(ellipseIn: CGRect(x: o.x - 9, y: o.y - 9, width: 18, height: 18), transform: nil)
        }
        color()
    }

    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); color() }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        for l in [arc, needle, hub] { l.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    private func color() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            still {
                arc.strokeColor = part == nil ? nil : NSColor(Theme.amber).cgColor
                needle.strokeColor = NSColor(part == nil ? Theme.soft : Theme.amber).cgColor
                hub.fillColor = NSColor(Theme.ink).cgColor
            }
        }
    }
}

/// The part of a dial that never changes, so a new reading doesn't draw it again.
private struct Face: View, Equatable {
    let top, step, scale: Double

    /// 0…1 along the dial, in degrees: from lower left, over the top, to lower right.
    static func angle(_ part: Double) -> Double { 140 + part * 260 }
    static func point(_ o: CGPoint, _ degrees: Double, _ r: Double) -> CGPoint {
        CGPoint(x: o.x + cos(degrees * .pi / 180) * r, y: o.y + sin(degrees * .pi / 180) * r)
    }

    var body: some View {
        Canvas { c, size in
            let o = CGPoint(x: size.width / 2, y: size.height / 2), r = size.width / 2
            var arc = Path()
            arc.addArc(center: o, radius: r - 5, startAngle: .degrees(Self.angle(0)), endAngle: .degrees(Self.angle(1)), clockwise: false)
            c.stroke(arc, with: .color(Theme.line), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            let big = Int(top / step)
            for i in 0...(big * 4) {
                let main = i % 4 == 0, a = Self.angle(Double(i) / Double(big * 4))
                var tick = Path()
                tick.move(to: Self.point(o, a, r - 15)); tick.addLine(to: Self.point(o, a, r - (main ? 27 : 20)))
                c.stroke(tick, with: .color(main ? Theme.ink : Theme.soft.opacity(0.6)), style: StrokeStyle(lineWidth: main ? 2.5 : 1.5, lineCap: .round))
                if main {
                    c.draw(Text(verbatim: String(Int(Double(i / 4) * step / scale))).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.ink), at: Self.point(o, a, r - (top / scale >= 100 ? 47 : 42)))
                }
            }
        }
    }
}

private struct Gauge: View {
    let pid: ELM.PID
    let value: Double?
    let history: [Double]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(LocalizedStringKey(pid.name)).font(.callout).foregroundStyle(Theme.soft).lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: value.map { "\u{2066}\(pid.format($0))\u{2069}" } ?? "–").font(.system(size: 22, weight: .bold).monospacedDigit())
                        Text(L(pid.unit)).font(.callout).foregroundStyle(Theme.soft)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                Spacer(minLength: 0)
                Sparkline(values: history).frame(width: 64, height: 26).accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            Line()
        }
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
            .stroke(Theme.amber, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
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
