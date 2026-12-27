import SwiftUI

/// How far the connection reaches. The line breaks where the problem is.
struct Connection: Equatable {
    enum State: Equatable { case off, checking, broken, on }
    struct Stop: Equatable {
        let title: String
        var detail: String
        var state: State
    }

    var stops: [Stop]
}

/// Stops on one line: Your Mac, Adapter, Car. The line is solid up to where everything works. Set Up uses it too.
struct Ladder: View, Equatable {
    let stops: [Connection.Stop]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(stops.enumerated()), id: \.offset) { i, stop in
                HStack(alignment: .top, spacing: 10) {
                    Dot(state: stop.state, step: i)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(LocalizedStringKey(stop.title)).font(.ui(13, .medium))
                        Text(verbatim: stop.detail).font(.ui(12)).foregroundStyle(stop.state == .broken ? Theme.warn : Theme.dim)
                            .lineLimit(3).fixedSize(horizontal: false, vertical: true).fadesWhenChanged()
                    }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, i == stops.count - 1 ? 0 : 14)
                .background(alignment: .topLeading) {
                    if i < stops.count - 1 { Rail(on: stops[i].state == .on && stops[i + 1].state == .on, step: i) }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The connection line lying down, without words: for the top bar while the sidebar is hidden.
struct LadderDots: View, Equatable {
    let stops: [Connection.Stop]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(stops.enumerated()), id: \.offset) { i, stop in
                if i > 0 { Rectangle().fill(stop.state == .on && stops[i - 1].state == .on ? Theme.good : Theme.edge).frame(width: 8, height: 1.5) }
                Dot(state: stop.state, step: i)
            }
        }
        .help(words).accessibilityElement(children: .ignore).accessibilityLabel(words)
    }

    private var words: String { stops.map { L($0.title) + ": " + $0.detail }.joined(separator: "\n") }
}

private struct Dot: View {
    let state: Connection.State
    let step: Int

    var body: some View {
        ZStack {
            Circle().strokeBorder(Theme.dim, lineWidth: 1.5).opacity(state == .off ? 1 : 0)
            Circle().fill(state == .broken ? Theme.warn : Theme.good).opacity(state == .on || state == .broken ? 1 : 0)
                .scaleEffect(state == .on || state == .broken ? 1 : 0.4)
            if state == .checking { ProgressView().controlSize(.mini).transition(.opacity) }
        }
        .frame(width: 9, height: 9).frame(width: 16, height: 16)
        .animation(state == .on ? .join(step) : .plugd, value: state)
    }
}

/// Dots where nothing is joined; the solid line grows over them when it is.
private struct Rail: View {
    let on: Bool
    let step: Int

    var body: some View {
        ZStack {
            Stroke().stroke(Theme.dim.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [2, 4])).opacity(on ? 0 : 1)
            Stroke().trim(from: 0, to: on ? 1 : 0).stroke(Theme.good, style: StrokeStyle(lineWidth: 2))
        }
        .frame(width: 16).padding(.top, 17).padding(.bottom, 1)
        .animation(on ? .join(step) : .plugd, value: on)
        .accessibilityHidden(true)
    }

    private struct Stroke: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
    }
}

/// The car's OBD port, as you see it under the dashboard. Pins that carry something are green:
/// 4 and 5 are ground, 16 is the battery, 6 and 14 are the car talking.
struct Port: View, Equatable {
    static let power: Set = [4, 5, 16], talking: Set = [4, 5, 6, 14, 16]
    var lit: Set<Int> = []
    static let size = CGSize(width: 440, height: 202)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Shell(inset: 1, corner: 22).stroke(Theme.dim, lineWidth: 1.5)
            Shell(inset: 15, corner: 14).stroke(Theme.edge, lineWidth: 1.5)
            Capsule().fill(Theme.edge).frame(width: 123, height: 1.5).offset(x: 158.5, y: 101)
            ForEach(1...16, id: \.self) { n in
                let on = lit.contains(n), top = n <= 8, edge = top ? 66.0 : 71.3
                RoundedRectangle(cornerRadius: 2.5).fill(on ? Theme.good : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(on ? Theme.good : Theme.dim, lineWidth: 1.3))
                    .frame(width: 11, height: 27)
                    .offset(x: edge + (440 - 2 * edge) * Double((n - 1) % 8) / 7 - 5.5, y: (top ? 67 : 136) - 13.5)
                    .animation(on ? .plugd?.delay(Double(n % 8) * 0.05) : .plugd, value: on)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)   // the port is the same in every country
        .accessibilityHidden(true)   // the text under it says the same
    }

    /// Wide at the top, narrow at the bottom, with round corners.
    private struct Shell: Shape {
        let inset, corner: CGFloat

        func path(in r: CGRect) -> Path {
            let b = r.insetBy(dx: inset, dy: inset), slant: CGFloat = 25
            let p = [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.minY), CGPoint(x: b.maxX - slant, y: b.maxY), CGPoint(x: b.minX + slant, y: b.maxY)]
            var path = Path()
            path.move(to: CGPoint(x: b.midX, y: b.minY))
            for i in 1...4 { path.addArc(tangent1End: p[i % 4], tangent2End: p[(i + 1) % 4], radius: corner) }
            path.closeSubpath()
            return path
        }
    }
}

extension Engine {
    /// What My car is about right now: each one has its own words and next step.
    enum Stage: Equatable { case ready, live, running, busy, driver, wifi, unplugged, checking, paired, silent, bench, ignition }

    var stage: Stage {
        if running { return .running }
        if busy { return .busy }
        if liveSupported != nil, liveTask != nil { return .live }
        if driverMissing != nil { return .driver }
        guard port != nil else { return Settings.adapterPort == Settings.wifiChoice ? .wifi : .unplugged }
        if let adapter { return !adapter.inCar ? .bench : carSilent ? .ignition : .ready }
        if serialBusy { return .checking }
        if noAnswer { return .silent }
        return bluetoothWaiting ? .paired : .ready
    }

    /// The adapter has power, but the car did not answer the last time Plugd asked.
    var carSilent: Bool { codes == .failed(ELM.noCar) || liveError == ELM.noCar }

    /// The connection line in the sidebar.
    var connection: Connection {
        let name = [chip, adapter?.version].compactMap { $0 }.joined(separator: ", ")
        var mac = Connection.Stop(title: "Your Mac", detail: installedVersion.map { "FORScan \($0)" } ?? "FORScan", state: .on)
        var plug = Connection.Stop(title: "Adapter", detail: name.isEmpty ? L("Connected") : "\u{2066}\(name)\u{2069}", state: .on)
        var car = Connection.Stop(title: "Car", detail: L("Waiting for the adapter"), state: .off)
        switch stage {
        case .ready, .live, .ignition:
            car.state = .on
            car.detail = [L("Connected"), adapter?.volts.map { "\u{2066}\($0)\u{2069}" }].compactMap { $0 }.joined(separator: " · ")
            if adapter?.lowBattery == true { car.detail = L("Battery is low") + " · \u{2066}\(adapter?.volts ?? "")\u{2069}"; car.state = .broken }
            if stage == .ignition { car.detail = L("Not answering"); car.state = .broken }
            if adapter == nil, stage != .live { car.state = .off; car.detail = "–" }   // a port Plugd has not asked yet
        case .running:
            mac.detail = L("FORScan is open")
            if portHeld || port.map(Self.isWiFi) == true { plug.detail = L("In use by FORScan"); car.detail = L("See FORScan"); car.state = adapter?.inCar == true ? .on : .off }
            else if port == nil { plug.detail = L("Not plugged in"); plug.state = .off }
            else { car.detail = L("See FORScan") }
        case .busy: mac.detail = L("Starting FORScan…"); mac.state = .checking
            if port == nil { plug.detail = L("Not plugged in"); plug.state = .off } else if adapter?.inCar == true { car.detail = L("Connected"); car.state = .on }
        case .driver: plug.detail = L("Needs a driver"); plug.state = .broken
        case .wifi: plug.detail = L("Wi-Fi adapter not found"); plug.state = .broken
        case .unplugged: plug.detail = L("Not plugged in"); plug.state = .off
        case .checking: plug.detail = L("Checking…"); plug.state = .checking
        case .paired: plug.detail = L("Bluetooth adapter paired"); plug.state = .off
        case .silent: plug.detail = L("Not answering"); plug.state = .broken
        case .bench: car.detail = L("No power from the car"); car.state = .broken
        }
        return Connection(stops: [mac, plug, car])
    }
}
