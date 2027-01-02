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
                guard let e = ELM.open(port) else { return Task.isCancelled ? nil : "The adapter did not answer. Unplug it and plug it back in" }
                defer { e.close() }
                if Task.isCancelled { return nil }
                guard let ids = e.supported() else { return Task.isCancelled ? nil : ELM.noCar }
                if Task.isCancelled { return nil }
                let known = ELM.known(ids)
                guard !known.isEmpty else { return "No supported readings found" }
                await MainActor.run {
                    self.liveSupported = known.map(\.id)
                    if self.codes == .failed(ELM.noCar) { self.codes = nil }   // it answers now
                }
                let vin = e.vin()
                await MainActor.run { self.recognize(vin: vin) }
                var misses = 0, heard = Date(), quiet: [UInt8: Int] = [:]
                while !Task.isCancelled {
                    var got = false, answered = Set<UInt8>()
                    let pids = await MainActor.run { self.nextPass() }   // the owner can change the choice at any time
                    // The whole window updates with every change, so readings go to the screen at most 10 times a second.
                    var fresh: [UInt8: Double] = [:]
                    var shown = Date()
                    for pid in pids where !Task.isCancelled {
                        guard let v = e.value(of: pid) else {
                            // A frozen adapter: with many readings, three empty passes would take minutes.
                            if Date().timeIntervalSince(heard) > 12 { return Task.isCancelled ? nil : "The car stopped answering" }
                            continue
                        }
                        heard = Date()
                        got = true
                        answered.insert(pid.id)
                        fresh[pid.id] = v
                        if Date().timeIntervalSince(shown) >= 0.1 {
                            let new = fresh
                            await MainActor.run { self.readings.live.merge(new) { $1 } }
                            fresh = [:]
                            shown = Date()
                        }
                    }
                    let rest = fresh
                    // A sensor that went quiet must not look steady: no point on its line, nothing in the recording, and after three passes no number.
                    for pid in pids { quiet[pid.id] = answered.contains(pid.id) ? 0 : quiet[pid.id, default: 0] + 1 }
                    let gone = quiet.filter { $0.value >= 3 }.map(\.key), these = answered
                    if got { await MainActor.run {
                        self.readings.live.merge(rest) { $1 }
                        gone.forEach { self.readings.live[$0] = nil }
                        self.noteHistory(of: these); self.recordRow(of: these)
                    } }
                    // Unplugged or ignition off: stop instead of spinning.
                    misses = got ? 0 : misses + 1
                    // With one or two readings, three empty passes take under a second, so it also has to stay quiet for a while.
                    if misses >= 3, Date().timeIntervalSince(heard) > 5 { return Task.isCancelled ? nil : "The car stopped answering" }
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

    /// The readings to ask for now. One that was taken off the page keeps no old value.
    private func nextPass() -> [ELM.PID] {
        let pids = livePIDs, ids = Set(pids.map(\.id))
        if !ids.isSuperset(of: readings.live.keys) {
            readings.history = readings.history.filter { ids.contains($0.key) }
            readings.live = readings.live.filter { ids.contains($0.key) }
        }
        return pids
    }

    func stopLive() async {
        guard let task = liveTask else { return }
        task.cancel()
        await task.value
    }

    /// Keeps the last minute of every reading, and a little more so the line reaches the edge.
    func noteHistory(of ids: Set<UInt8>? = nil, now: Double = CACurrentMediaTime()) {
        for (id, v) in readings.live where ids?.contains(id) ?? true { readings.history[id] = Trace.pushed(.init(t: now, v: v), onto: readings.history[id] ?? []) }
    }

    // MARK: - Recording

    func startRecording() {
        recordPIDs = livePIDs
        recordingSince = Date()
    }

    /// One CSV row after each pass over the readings. It goes to the file at once: a crash or an empty battery loses nothing.
    func recordRow(of ids: Set<UInt8>? = nil) {
        guard let since = recordingSince else { return }
        do {
            if recordFile == nil {
                let url = filesDir.appendingPathComponent("Dashboard \(Self.isoFormatter("yyyy-MM-dd HH.mm.ss").string(from: since)).csv")
                try FileManager.default.createDirectory(at: filesDir, withIntermediateDirectories: true)
                try Self.csv(recordPIDs.map(\.id), []).write(to: url, atomically: true, encoding: .utf8)
                let handle = try FileHandle(forWritingTo: url)
                try handle.seekToEnd()
                recordFile = (url, handle)
            }
            let row = Self.csvRow(Date().timeIntervalSince(since), recordPIDs.map { ids?.contains($0.id) ?? true ? readings.live[$0.id] : nil }, digits: recordPIDs.map(\.digits))
            try recordFile?.handle.write(contentsOf: Data((row + "\n").utf8))
        } catch {
            stopRecording(reveal: false)   // what was written so far stays
            showError(String(format: L("Could not save the recording: %@"), error.localizedDescription))
        }
    }

    /// Ends the recording and offers to show it in Finder.
    func stopRecording(reveal: Bool = true) {
        recordingSince = nil
        guard let (url, handle) = recordFile else { return }
        recordFile = nil
        try? handle.close()
        if !car.id.isEmpty { backupCars[url.lastPathComponent] = car.id }
        say("Saved the readings to \(url.lastPathComponent)")
        refreshFiles()
        if reveal { tell(L("Recording saved"), action: (L("Show in Finder"), { [weak self] in self?.reveal(url) })) }
    }

    /// A byte order mark first, so Excel reads °C right.
    nonisolated static func csv(_ ids: [UInt8], _ rows: [String], commas: Bool = decimalComma) -> String {
        // A name can have a comma in it ("Coolant, sensor 1"), so the names are in quotes.
        let names = ids.compactMap { id in (ELM.pids + ELM.more).first { $0.id == id }.map { "\"\($0.name) (\($0.unit))\"" } }
        return "\u{FEFF}" + ([(["Seconds"] + names).joined(separator: commas ? ";" : ",")] + rows).joined(separator: "\n") + "\n"
    }

    /// Where 1.5 is written 1,5, Excel and Numbers expect ";" between the columns. The units stay the ones in the names.
    nonisolated static let decimalComma = Locale.current.decimalSeparator == ","

    nonisolated static func csvRow(_ seconds: Double, _ values: [Double?], digits: [Int] = [], commas: Bool = decimalComma) -> String {
        let row = ([String(format: "%.1f", seconds)] + values.enumerated().map { i, v in v.map { String(format: "%.\(i < digits.count ? max(1, digits[i]) : 1)f", $0) } ?? "" })
        return commas ? row.joined(separator: ";").replacingOccurrences(of: ".", with: ",") : row.joined(separator: ",")
    }
}

struct DashboardPage: View {
    @EnvironmentObject var engine: Engine
    @State private var stopped = false
    @State private var choosing = false
    @StateObject private var board = Board()

    var body: some View {
        PageFrame(.dashboard, most: 1680) { actions } content: {
            if engine.liveTask == nil {
                Text(LocalizedStringKey(hint)).foregroundStyle(engine.liveError == nil ? Theme.soft : Theme.warn)
                    .fixedSize(horizontal: false, vertical: true)
            } else if engine.liveSupported == nil {
                HStack(spacing: 10) {
                    Wait()
                    Text("Finding the car… up to 15 seconds").foregroundStyle(Theme.soft)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(String(format: L("%lld of %lld readings"), engine.livePIDs.count, ELM.known(engine.liveSupported).count)).foregroundStyle(Theme.dim).lineLimit(1)
                Button(choosing ? "Done" : "Choose readings") { withAnimation(.plugd) { choosing.toggle() } }.buttonStyle(TextButtonStyle())
                    .disabled(engine.recordingSince != nil).help("Fewer readings update faster")
                Spacer(minLength: 0)
                if engine.livePIDs.count > 1, !choosing { Text("Drag a reading to move it").foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.8) }
            }
            .padding(.bottom, -8)
            Traces(readings: engine.readings, board: board, pids: engine.livePIDs, narrow: choosing)
            if engine.liveSupported != nil {
                Text("Only the readings your car reports are shown")
                    .font(.ui(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
        }
        .beside(choosing ? AnyView(ReadingPicker(board: board).background(ClickOutside { withAnimation(.plugd) { choosing = false } }).transition(.move(edge: .trailing).combined(with: .opacity))) : nil)
        .background(GeometryReader { g in Color.clear.onAppear { board.area = g.size }.onChange(of: g.size) { board.area = $0 } })
        .overlay(alignment: .topLeading) { Lifted(lift: board.lift, readings: engine.readings) }
        .coordinateSpace(name: Board.space)
        .onChange(of: engine.recordingSince) { if $0 != nil { withAnimation(.plugd) { choosing = false } } }   // the file has fixed columns
        // Starts by itself once the adapter is free (the window reads its version first). Stop and errors stay stopped.
        .task(id: engine.canUseAdapter) {
            if engine.canUseAdapter, !stopped, engine.liveError == nil { engine.startLive() }
        }
        .onDisappear { board.letGo(); Task { await engine.stopLive() } }
    }

    @ViewBuilder private var actions: some View {
        if engine.liveTask != nil {
            if engine.liveSupported != nil {
                if let since = engine.recordingSince {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.bad).frame(width: 7, height: 7)
                        Text(since, style: .timer).font(.ui(15).monospacedDigit()).environment(\.locale, OS.westernDigits)
                    }
                    .fixedSize()
                    Button { engine.stopRecording() } label: { BarLabel("Stop Recording", icon: "stop.fill", color: Theme.bad) }
                } else {
                    Button { engine.startRecording() } label: { BarLabel("Record", icon: "circle.fill", color: Theme.bad) }
                        .help("Saves every reading to a CSV file you can open in Numbers or Excel")
                }
            }
            Button { stopped = true; Task { await engine.stopLive() } } label: { BarLabel("Stop", icon: "stop.fill") }
        } else {
            Button("Start") { stopped = false; engine.startLive() }
                .buttonStyle(BrandButtonStyle())
                .disabled(!engine.canUseAdapter)
        }
    }

    private var hint: String {
        if engine.port == nil { return "Plug in an adapter first" }
        if let e = engine.liveError { return e }
        if engine.running { return "FORScan is open. Quit it to see live data" }
        if engine.portHeld { return "Another program is using the adapter" }
        return "Ignition on, adapter switch on HS. Reads live values about once a second"
    }
}

/// The parts of the list to choose from.
struct PIDGroup {
    let title: String
    let ids: Set<UInt8>
    static let all = [
        PIDGroup(title: "Engine", ids: [0x0C, 0x05, 0x04, 0x5C, 0x1F, 0x43, 0x0E, 0x5D, 0x62, 0x61, 0x8E, 0x63, 0x67]),
        PIDGroup(title: "Fuel", ids: [0x2F, 0x5E, 0x06, 0x07, 0x0A, 0x23, 0x22, 0x59, 0x08, 0x09, 0x44, 0x52, 0x2E, 0x32, 0x53, 0x54]),
        PIDGroup(title: "Air", ids: [0x11, 0x0F, 0x0B, 0x10, 0x33, 0x66, 0x68, 0x49, 0x4A, 0x4B, 0x5A, 0x4C, 0x45, 0x47, 0x48]),
        PIDGroup(title: "Exhaust", ids: Set(0x14...0x1B).union(0x24...0x2B).union(0x34...0x3F).union(0x55...0x58).union([0x2C, 0x2D])),
        PIDGroup(title: "Car", ids: [0x0D, 0x42, 0x46, 0x31, 0xA6, 0x5B, 0x30, 0x4E, 0x21, 0x4D]),
    ]
}

/// The reading that is being dragged, and where everything is. A reading goes from the list to the page, back, or to another place on it.
@MainActor private final class Board: ObservableObject {
    nonisolated static let space = "board"
    struct Held { let pid: ELM.PID; let from: CGRect; let listed: Bool, was: Bool; var by = CGSize.zero }
    /// Apart from the board, so that moving the pointer draws only the lifted reading again, not the page.
    final class Lift: ObservableObject { @Published var held: Held? }

    @Published var id: UInt8?
    let lift = Lift()
    // Not published: only read while a reading is dragged.
    var rows: [UInt8: CGRect] = [:], listed: [UInt8: CGRect] = [:]
    var list: CGRect?
    var area = CGSize.zero

    func drag(_ g: DragGesture.Value, listed fromList: Bool, _ engine: Engine) {
        let shown = engine.livePIDs.map(\.id), known = ELM.known(engine.liveSupported)
        if lift.held == nil {
            let places = fromList ? listed : rows
            guard let pid = known.first(where: { places[$0.id]?.contains(g.startLocation) == true && (fromList || shown.contains($0.id)) }), let from = places[pid.id] else { return }
            lift.held = Held(pid: pid, from: from, listed: fromList, was: shown.contains(pid.id))
            id = pid.id
        }
        lift.held?.by = g.translation
        guard let held = lift.held else { return }
        let id = held.pid.id, p = g.location, on = shown.contains(id)
        if list?.contains(p) == true || !CGRect(x: 0, y: Theme.bar, width: area.width, height: max(0, area.height - Theme.bar)).contains(p) {
            let stays = list?.contains(p) == true ? held.listed && held.was : held.was
            if on != stays { withAnimation(.plugd) { engine.toggleReading(id) } }
        } else if let over = shown.first(where: { rows[$0]?.contains(p) == true }) {
            if over != id { withAnimation(.plugd) { engine.moveReading(id, to: shown.firstIndex(of: over)!) } }
        } else if !on {
            withAnimation(.plugd) { engine.moveReading(id, to: shown.count) }
        }
    }

    func drop(_ g: DragGesture.Value, _ engine: Engine) {
        guard let held = lift.held else { return }
        let id = held.pid.id
        // A click with a shaky hand is still a click.
        if held.listed, held.from.contains(g.location) { withAnimation(.plugd) { engine.toggleReading(id) }; return letGo() }
        guard let to = engine.livePIDs.contains(where: { $0.id == id }) ? rows[id] : listed[id], !Animation.still else { return letGo() }
        withAnimation(.plugd) { lift.held?.by = CGSize(width: to.minX - held.from.minX, height: to.minY - held.from.minY) }
        Task { try? await Task.sleep(nanoseconds: 220_000_000); if lift.held?.pid.id == id { letGo() } }
    }

    func letGo() { lift.held = nil; id = nil }
}

/// The dragged reading under the pointer.
private struct Lifted: View {
    @ObservedObject var lift: Board.Lift
    let readings: Readings
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        if let held = lift.held {
            Group {
                if held.listed { ReadingLine(pid: held.pid, on: false).foregroundStyle(Theme.ink) }
                else { TraceRow(pid: held.pid, value: readings.live[held.pid.id], history: readings.history[held.pid.id] ?? []).padding(.horizontal, 10) }
            }
            .font(.ui(held.listed ? 13 : 15)).frame(width: held.from.width + (held.listed ? 0 : 20)).environment(\.layoutDirection, direction)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.sheet).shadow(color: .black.opacity(0.28), radius: 14, y: 5))
            .offset(x: held.from.minX + held.by.width - (held.listed ? 0 : 10), y: held.from.minY + held.by.height)
            // The places are measured from the left, so it starts at the left in Arabic too.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Calls back after a click anywhere in the window but on this view. A drag is not a click: readings are dragged from the page to the list.
private struct ClickOutside: NSViewRepresentable {
    let act: () -> Void

    final class Spot: NSView {
        var act: () -> Void = {}
        private var monitor: Any?, down: NSPoint?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            monitor.map(NSEvent.removeMonitor); monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] e in
                guard let self, let window = self.window, e.window === window else { return e }
                let at = e.locationInWindow
                if e.type == .leftMouseDown { self.down = at; return e }
                guard let down = self.down else { return e }
                self.down = nil
                // After the click itself, so that Done does not open the list again.
                if hypot(at.x - down.x, at.y - down.y) < 4, !self.bounds.contains(self.convert(at, from: nil)) { DispatchQueue.main.async { self.act() } }
                return e
            }
        }
    }

    func makeNSView(context: Context) -> Spot { Spot() }
    func updateNSView(_ view: Spot, context: Context) { view.act = act }
}

/// Which readings are on the page, beside it: drag one onto the page, or click it. Once the car has answered, only what it reports is listed.
private struct ReadingPicker: View {
    @EnvironmentObject var engine: Engine
    let board: Board
    @State private var find = ""

    var body: some View {
        let all = ELM.known(engine.liveSupported), shown = Set(engine.livePIDs.map(\.id)), long = all.count > 15, find = long ? find.trimmingCharacters(in: .whitespaces) : ""
        let found = find.isEmpty ? all : all.filter { $0.title.localizedStandardContains(find) }
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                if long { TextField("Find a reading", text: $find).field().accessibilityLabel("Find a reading") }
                HStack(spacing: 18) {
                    Button("Usual") { engine.livePicked = nil }.disabled(engine.livePicked == nil)
                    Button("All") { engine.livePicked = engine.livePIDs.map(\.id) + all.map(\.id).filter { !shown.contains($0) } }.disabled(shown.count == all.count)
                }
                .buttonStyle(TextButtonStyle())
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4)
            if found.isEmpty { Text("Nothing with this name").foregroundStyle(Theme.soft).padding(.horizontal, 16).padding(.top, 14) }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(PIDGroup.all, id: \.title) { group in
                        let mine = found.filter { group.ids.contains($0.id) }
                        if !mine.isEmpty {
                            Text(LocalizedStringKey(group.title)).font(.ui(13, .semibold)).foregroundStyle(Theme.ink).padding(.horizontal, 8).padding(.top, 14).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                            ForEach(mine, id: \.id) { row($0, on: shown.contains($0.id), only: shown.count == 1) }
                        }
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 12)
                .highPriorityGesture(DragGesture(minimumDistance: 4, coordinateSpace: .named(Board.space)).onChanged { board.drag($0, listed: true, engine) }.onEnded { board.drop($0, engine) })
            }
            Text("Drag a reading onto the page, or back here to take it off").font(.ui(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .font(.ui(13)).frame(width: 236).frame(maxHeight: .infinity, alignment: .top).background(Theme.panel, ignoresSafeAreaEdges: [])
        .background(GeometryReader { g in
            let at = g.frame(in: .named(Board.space))
            Color.clear.onAppear { board.list = at }.onChange(of: at) { board.list = $0 }.onDisappear { board.list = nil }
        })
    }

    private func row(_ pid: ELM.PID, on: Bool, only: Bool) -> some View {
        Button { withAnimation(.plugd) { engine.toggleReading(pid.id) } } label: { ReadingLine(pid: pid, on: on) }
            .buttonStyle(RowButtonStyle(quiet: on ? Theme.ink : Theme.soft)).disabled(on && only).accessibilityAddTraits(on ? .isSelected : []).help(Text(verbatim: pid.title))
            .background(GeometryReader { g in
                let at = g.frame(in: .named(Board.space))
                Color.clear.onAppear { board.listed[pid.id] = at }.onChange(of: at) { board.listed[pid.id] = $0 }.onDisappear { board.listed[pid.id] = nil }
            })
    }
}

private struct ReadingLine: View {
    let pid: ELM.PID
    let on: Bool
    @State private var over = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 14).opacity(on ? 1 : over ? 0.35 : 0)
            Text(verbatim: pid.title).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).frame(height: 30).contentShape(Rectangle()).onHover { over = $0 }
    }
}

/// One line per reading: the number now, and how it moved in the last minute. A reading can be dragged to another place.
private struct Traces: View {
    @EnvironmentObject var engine: Engine
    let readings: Readings
    @ObservedObject var board: Board
    let pids: [ELM.PID]
    /// The list is open beside the page.
    let narrow: Bool
    @Environment(\.room) private var room

    var body: some View {
        VStack(spacing: 0) {   // one container in both cases: adding a sixth reading must not end the drag that adds it
            if pids.count > 5, !narrow || room.beside {   // two columns, so most cars' readings fit on one screen
                let half = (pids.count + 1) / 2
                HStack(alignment: .top, spacing: room.double ? 48 : 28) { column(pids.prefix(half)); column(pids.dropFirst(half)) }
            } else {   // before the car answers, the rows wait with a dash
                column(pids[...])
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named(Board.space)).onChanged { board.drag($0, listed: false, engine) }.onEnded { board.drop($0, engine) })
        // Back on screen: draw what was read meanwhile at once, also when the adapter has stopped answering since.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { _ in readings.objectWillChange.send() }
    }

    private func column(_ part: ArraySlice<ELM.PID>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Last 60 seconds")
                Spacer()
                Text("Now")
            }
            .font(.ui(13)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7).padding(.bottom, 10)
            .environment(\.layoutDirection, .leftToRight)   // time runs to the right in every language, as in the lines below
            .padding(.leading, TraceRow.label(room))
            ForEach(part, id: \.id) { pid in
                LiveRow(readings: readings, pid: pid).opacity(board.id == pid.id ? 0 : 1)
                    .modifier(Movable(id: pid.id, title: pid.title, place: pids.firstIndex { $0.id == pid.id } ?? 0, count: pids.count, held: board.id, board: board))
                    .transition(.opacity)
            }
        }
    }
}

/// A plate under the pointer shows that a row can be taken. The menu does the same without a drag.
private struct Movable: ViewModifier {
    @EnvironmentObject var engine: Engine
    let id: UInt8, title: String, place: Int, count: Int, held: UInt8?
    let board: Board
    @State private var over = false

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.ink.opacity(held == id || held == nil && over ? 0.06 : 0)).padding(.horizontal, -10))
            .background(GeometryReader { g in
                let at = g.frame(in: .named(Board.space))
                Color.clear.onAppear { board.rows[id] = at }.onChange(of: at) { board.rows[id] = $0 }
            })
            .contentShape(Rectangle()).onHover { over = $0 }.animation(.press, value: over)
            .contextMenu {
                Button("Move to Top") { move(0) }.disabled(place == 0)
                Button("Move Up") { move(place - 1) }.disabled(place == 0)
                Button("Move Down") { move(place + 1) }.disabled(place == count - 1)
                Divider()
                Button("Take Off the Page") { withAnimation(.plugd) { engine.toggleReading(id) } }.disabled(count == 1 || engine.recordingSince != nil)
            }
            .accessibilityAction(named: Text("Move Up")) { move(place - 1) }
            .accessibilityAction(named: Text("Move Down")) { move(place + 1) }
    }

    private func move(_ to: Int) { withAnimation(.plugd) { engine.moveReading(id, to: to) } }
}

/// Only the rows listen to the readings: new numbers draw them again, not the page around them.
private struct LiveRow: View {
    @ObservedObject var readings: Readings
    let pid: ELM.PID
    var body: some View { TraceRow(pid: pid, value: readings.live[pid.id], history: readings.history[pid.id] ?? []) }
}

/// The numbers change without an animation: readings never stop, so rolling digits took most of a processor core.
private struct TraceRow: View {
    static func label(_ room: Room) -> CGFloat { room.double ? 172 : 150 }
    let pid: ELM.PID
    let value: Double?
    let history: [Trace.Point]
    @Environment(\.room) private var room

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: pid.title).foregroundStyle(Theme.soft).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                    let now = value.map { "\u{2066}\(pid.format($0))\u{2069}" } ?? "–", range = range
                    // Longer text may shrink or take a second line, so it gets no box. The counts include the two direction marks.
                    Steady(number("0"), when: now.count <= 9) { number(now) }
                    if !room.short { Steady(extent("0"), when: range.count <= 19) { extent(range) } }
                }
                .padding(.trailing, 12).frame(width: Self.label(room), alignment: .leading)
                Steady(Color.clear) { TraceView(points: history, least: Trace.least(pid.unit)) }.frame(height: room.short ? 42 : 48)
            }
            .padding(.vertical, room.short ? 7 : 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: pid.title))
        .accessibilityValue(Text(verbatim: value.map { "\(pid.format($0)) \(L(pid.shownUnit()))" } ?? "–"))
    }

    private func number(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(verbatim: text).font(.system(size: 24, weight: .semibold).monospacedDigit())
            if !pid.unit.isEmpty { Text(L(pid.shownUnit())).foregroundStyle(Theme.dim) }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func extent(_ text: String) -> Text { Text(verbatim: text).font(.ui(13).monospacedDigit()).foregroundColor(Theme.dim) }

    /// The lowest and highest value on the line.
    private var range: String {
        guard let lo = history.map(\.v).min(), let hi = history.map(\.v).max() else { return " " }
        return "\u{2066}\(pid.format(lo)) – \(pid.format(hi))\u{2069}"
    }
}

/// What changes many times a second, over a box that keeps its size. Without the box every new number made SwiftUI measure the whole page again.
private struct Steady<Box: View, Content: View>: View {
    let box: Box, fits: Bool, content: Content
    init(_ box: Box, when fits: Bool = true, @ViewBuilder _ content: () -> Content) { (self.box, self.fits, self.content) = (box, fits, content()) }
    var body: some View {
        if fits { box.frame(maxWidth: .infinity, alignment: .leading).hidden().overlay(alignment: .leading) { content } } else { content }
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
        case "λ": 0.2
        case "Pa": 200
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
    private let pane = CALayer(), line = CAShapeLayer(), dot = CALayer()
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
        for l in [pane, dot] { layer?.addSublayer(l) }
        line.fillColor = nil
        line.anchorPoint = .zero
        line.lineWidth = 1.5
        line.lineJoin = .round
        line.lineCap = .round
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
        for l in [line, dot] { l.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    private func color() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            line.strokeColor = NSColor(Theme.accent).cgColor
            dot.backgroundColor = NSColor(Theme.accent).cgColor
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
        if !Readings.seen([(.borderless, []), (.titled, .visible)]) || Readings.seen([(.borderless, .visible), (.titled, [])]) || Readings.seen([]) { fails.append("readings drawn only when a window is seen") }
        return fails
    }
}

/// Miles or kilometers, °F or °C. The car and the recordings always use the standard's own units; only what is shown changes.
enum Units: String, CaseIterable {
    case metric, us, uk

    /// The owner's choice, else what their country uses. Asked for every number, so the country is looked up once.
    static var now: Units { UserDefaults.standard.string(forKey: "units").flatMap(Units.init) ?? country }
    static let country = of(region: Locale.current.regionCode)
    static func of(region: String?) -> Units { ["US", "LR", "PR", "GU", "VI", "AS", "MP"].contains(region) ? .us : region == "GB" ? .uk : .metric }

    var title: String { self == .metric ? "Kilometers and °C" : self == .us ? "Miles and °F" : "Miles and °C" }

    func of(_ unit: String) -> (unit: String, times: Double, plus: Double, digits: Int)? {
        switch (self, unit) {
        case (.us, "km/h"), (.uk, "km/h"): ("mph", 0.621371, 0, 0)
        case (.us, "km"), (.uk, "km"): ("mi", 0.621371, 0, 0)
        case (.us, "°C"): ("°F", 1.8, 32, 0)
        case (.us, "kPa"): ("psi", 0.145038, 0, 1)
        case (.us, "L/h"): ("gal/h", 0.264172, 0, 1)
        case (.us, "N·m"): ("lb·ft", 0.737562, 0, 0)
        default: nil
        }
    }

    static func selfTest() -> [String] {
        var fails: [String] = []
        let us = Locale(identifier: "en_US"), pid = { (id: UInt8) in ELM.known(nil).first { $0.id == id }! }
        for (id, v, units, want) in [(0x0D, 100, Units.us, "62 mph"), (0x05, 90, .us, "194 °F"), (0x05, 90, .uk, "90 °C"), (0x0D, 80, .uk, "50 mph"), (0x0B, 101, .us, "14.6 psi"),
                                     (0x31, 1000, .us, "621 mi"), (0x0D, 80, .metric, "80 km/h"), (0x5E, 10, .us, "2.6 gal/h"), (0x42, 12.6, .us, "12.6 V")] as [(UInt8, Double, Units, String)]
            where pid(id).format(v, units, us) + " " + pid(id).shownUnit(units) != want { fails.append("units \(want): \(pid(id).format(v, units, us))") }
        if pid(0x42).format(12.6, .metric, Locale(identifier: "de_DE")) != "12,6" { fails.append("units decimal comma") }
        if of(region: "US") != .us || of(region: "GB") != .uk || of(region: "CA") != .metric || of(region: nil) != .metric { fails.append("units by country") }
        return fails
    }
}

extension ELM.PID {
    var digits: Int { unit == "λ" || name.hasPrefix("Oxygen") ? 2 : unit == "V" ? 1 : 0 }

    /// A value as the owner reads it: in miles or °F when they use those, with the comma or point of their country.
    func format(_ v: Double, _ units: Units = .now, _ locale: Locale = OS.westernDigits) -> String {
        let own = units.of(unit)
        return String(format: "%.\(own?.digits ?? digits)f", locale: locale, own.map { v * $0.times + $0.plus } ?? v)
    }
    func shownUnit(_ units: Units = .now) -> String { units.of(unit)?.unit ?? unit }

    /// The name in the owner's language. A number at the end is left out of the text to translate.
    var title: String {
        guard let gap = name.lastIndex(of: " "), let n = Int(name[name.index(after: gap)...]) else { return L(name) }
        return String(format: L(name[..<gap] + " %lld"), n)
    }
}
