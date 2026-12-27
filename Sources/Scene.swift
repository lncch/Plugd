import SwiftUI

/// The car, the adapter and the Mac, joined by a cable. The cable breaks where the problem is.
struct ConnectionScene: View, Equatable {
    enum Join: Equatable { case off, checking, broken, on }
    enum Screen: Equatable { case empty, working, ready, download, forscan }

    var car = Join.off
    var mac = Join.off
    var wireless = false
    /// False draws the adapter as an outline: none is plugged in.
    var adapter = true
    var lowBattery = false
    var screen = Screen.empty

    static let size = CGSize(width: 700, height: 244)
    private let socket = CGPoint(x: 246, y: 118), plug = CGPoint(x: 420, y: 214), port = CGPoint(x: 522, y: 176)

    var body: some View {
        GeometryReader { geo in
            drawing
                .environment(\.layoutDirection, .leftToRight)   // drawn once, left to right; Arabic gets its mirror image
                .scaleEffect(x: Settings.rightToLeft ? -1 : 1)
                .scaleEffect(geo.size.width / Self.size.width, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .aspectRatio(Self.size, contentMode: .fit)
        .accessibilityHidden(true)   // the headline says the same
    }

    private var drawing: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Theme.line).frame(width: Self.size.width, height: 1.5).offset(y: 181)
            Beam().fill(LinearGradient(colors: [Theme.amber.opacity(0.42), Theme.amber.opacity(0)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 128, height: 60).offset(x: 372, y: 96)
                .opacity(car == .on ? 1 : 0).animation(.lights, value: car)
            Truck(lights: car == .on).frame(width: 370, height: 150).offset(x: 6, y: 32)
            Cable(curve: Curve(from: socket, to: CGPoint(x: plug.x - 34, y: plug.y), c1: CGPoint(x: 246, y: 214), c2: CGPoint(x: 290, y: 214)), join: car)
            if wireless {
                Image(systemName: "wave.3.right").font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(color(mac)).frame(width: 50, height: 40).offset(x: 456, y: 176)
            } else {
                Cable(curve: Curve(from: CGPoint(x: plug.x + 32, y: plug.y), to: port, c1: CGPoint(x: 494, y: 214), c2: CGPoint(x: 476, y: 176)), join: mac, delay: car == .on ? 0.35 : 0)
            }
            Circle().fill(color(car)).frame(width: 15, height: 15)
                .overlay(Circle().strokeBorder(Theme.canvas, lineWidth: 3).padding(-3))
                .offset(x: socket.x - 7.5, y: socket.y - 7.5)
            AdapterPlug(shown: adapter, lamp: adapterLamp).frame(width: 74, height: 38).offset(x: plug.x - 40, y: plug.y - 19)
            Laptop(screen: screen).frame(width: 190, height: 122).offset(x: 506, y: 60)
            if lowBattery {
                Image(systemName: "minus.plus.batteryblock.fill").font(.system(size: 26)).foregroundStyle(Theme.amber)
                    .scaleEffect(x: Settings.rightToLeft ? -1 : 1)
                    .offset(x: 306, y: 52).transition(.opacity)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    private var adapterLamp: Color {
        guard adapter else { return .clear }
        if car == .broken || mac == .broken { return Theme.amber }
        return car == .on ? Theme.lamp : Theme.soft
    }

    private func color(_ j: Join) -> Color {
        switch j {
        case .off: Theme.soft.opacity(0.55)
        case .checking: Theme.amber
        case .broken: Theme.amber
        case .on: Theme.lamp
        }
    }
}

private struct Curve: Shape {
    let from, to, c1, c2: CGPoint
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: from)
        p.addCurve(to: to, control1: c1, control2: c2)
        return p
    }
}

/// Dots where nothing is joined; the solid cable grows over them when it is.
private struct Cable: View {
    let curve: Curve
    let join: ConnectionScene.Join
    /// The Mac's half follows the car's half, so the cable runs from one end to the other.
    var delay = 0.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            if join == .checking {
                Marching(curve: curve)
            } else {
                curve.stroke(join == .broken ? Theme.amber : Theme.soft.opacity(0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [0.1, 10]))
                    .opacity(join == .on ? 0 : 1)
                    .animation(.plugd?.delay(join == .on ? delay + 0.35 : 0), value: join)
            }
            curve.trim(from: 0, to: join == .on ? 1 : 0)
                .stroke(Theme.lamp, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .opacity(join == .on ? 1 : 0)
                .animation(.join?.delay(join == .on ? delay : 0), value: join)
        }
    }
}

/// Dots that walk along the cable while Plugd asks the adapter. On screen only for those seconds.
private struct Marching: View {
    let curve: Curve
    @State private var phase: CGFloat = 0

    var body: some View {
        curve.stroke(Theme.amber, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [0.1, 10.1], dashPhase: phase))
            .onAppear { if !Animation.still { withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: false)) { phase = 10.2 } } }
    }
}

private struct Beam: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in p.addLines([CGPoint(x: r.minX, y: r.minY + 6), CGPoint(x: r.maxX, y: r.minY - 6), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.minY + 16)]) }
    }
}

/// A pickup from the side, in a 370 × 150 box. Its lights come on with the connection.
private struct Truck: View {
    let lights: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            shape { p in
                p.move(to: pt(10, 104)); p.addLine(to: pt(8, 66)); p.addQuadCurve(to: pt(14, 60), control: pt(8, 60))
                p.addLine(to: pt(140, 58)); p.addLine(to: pt(150, 22)); p.addQuadCurve(to: pt(166, 9), control: pt(154, 9))
                p.addLine(to: pt(224, 8)); p.addQuadCurve(to: pt(249, 18), control: pt(240, 8)); p.addLine(to: pt(280, 54))
                p.addLine(to: pt(334, 60)); p.addQuadCurve(to: pt(361, 78), control: pt(358, 62)); p.addLine(to: pt(364, 102))
                p.addQuadCurve(to: pt(356, 112), control: pt(364, 112)); p.addLine(to: pt(332, 112))
                p.addArc(center: pt(294, 114), radius: 38, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
                p.addLine(to: pt(116, 112))
                p.addArc(center: pt(78, 114), radius: 38, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
                p.addLine(to: pt(18, 112)); p.addQuadCurve(to: pt(10, 104), control: pt(10, 112)); p.closeSubpath()
            }.fill(Theme.ink)
            shape { p in   // windows
                p.addLines([pt(163, 20), pt(196, 19), pt(196, 53), pt(154, 54)]); p.closeSubpath()
                p.move(to: pt(204, 19)); p.addLine(to: pt(224, 18)); p.addQuadCurve(to: pt(241, 25), control: pt(235, 18))
                p.addLine(to: pt(265, 53)); p.addLine(to: pt(204, 53)); p.closeSubpath()
            }.fill(Theme.canvas)
            shape { p in   // panel gaps
                p.move(to: pt(145, 60)); p.addLine(to: pt(145, 106)); p.move(to: pt(200, 58)); p.addLine(to: pt(200, 108))
                p.move(to: pt(270, 57)); p.addQuadCurve(to: pt(258, 84), control: pt(262, 66)); p.move(to: pt(18, 70)); p.addLine(to: pt(138, 68))
                p.move(to: pt(172, 70)); p.addLine(to: pt(188, 70)); p.move(to: pt(210, 70)); p.addLine(to: pt(226, 70))
            }.stroke(Theme.canvas.opacity(0.45), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            Capsule().fill(lights ? Theme.amber : Theme.canvas.opacity(0.5)).frame(width: 15, height: 9).offset(x: 344, y: 70)
                .animation(.lights, value: lights)
            RoundedRectangle(cornerRadius: 2).fill(lights ? Theme.bad : Theme.canvas.opacity(0.5)).frame(width: 5, height: 18).offset(x: 9, y: 68)
                .animation(.lights, value: lights)
            wheel.offset(x: 78 - 32, y: 118 - 32)
            wheel.offset(x: 294 - 32, y: 118 - 32)
        }
    }

    private var wheel: some View {
        ZStack {
            Circle().fill(Theme.ink)
            Circle().strokeBorder(Theme.canvas, lineWidth: 2.5).padding(9)
            ForEach(0..<5, id: \.self) { i in
                Capsule().fill(Theme.canvas).frame(width: 3.5, height: 11).offset(y: -11).rotationEffect(.degrees(Double(i) * 72))
            }
        }
        .frame(width: 64, height: 64)
    }

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    private func shape(_ draw: (inout Path) -> Void) -> Path { var p = Path(); draw(&p); return p }
}

/// The adapter: a plug with its pins toward the car and one lamp.
private struct AdapterPlug: View {
    let shown: Bool
    let lamp: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 5) { ForEach(0..<3, id: \.self) { _ in Capsule().fill(Theme.ink).frame(width: 12, height: 3.5) } }
                .offset(x: 0, y: 9.5).opacity(shown ? 1 : 0)
            RoundedRectangle(cornerRadius: 9).fill(shown ? Theme.ink : Theme.canvas).frame(width: 64, height: 38).offset(x: 8)
            RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.soft, style: StrokeStyle(lineWidth: 2, dash: [5, 4])).frame(width: 64, height: 38).offset(x: 8)
                .opacity(shown ? 0 : 1)
            Circle().fill(lamp).animation(.plugd?.delay(0.35), value: lamp).frame(width: 9, height: 9).offset(x: 50, y: 14.5)
        }
    }
}

private struct Laptop: View {
    let screen: ConnectionScene.Screen

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 11).fill(Theme.ink).frame(width: 156, height: 108)
            RoundedRectangle(cornerRadius: 6).fill(Theme.canvas).frame(width: 142, height: 92).offset(y: 7)
            ZStack {
                // Both stay in place and only fade, so the check mark can wait for the cable.
                Capsule().fill(Theme.line).frame(width: 44, height: 5).opacity(screen == .empty ? 1 : 0)
                Image(systemName: "checkmark").font(.system(size: 34, weight: .bold)).foregroundStyle(Theme.lamp).opacity(screen == .ready ? 1 : 0)
                content
            }
            .animation(screen == .ready ? .lights : .plugd, value: screen)
            .frame(width: 142, height: 92).offset(y: 7).scaleEffect(x: Settings.rightToLeft ? -1 : 1)
            UnevenBase().fill(Theme.ink).frame(width: 190, height: 11).offset(y: 110)
        }
    }

    @ViewBuilder private var content: some View {
        switch screen {
        case .empty, .ready: EmptyView()
        case .working: ProgressView().controlSize(.small).transition(.opacity)
        case .download: Image(systemName: "arrow.down.circle.fill").font(.system(size: 36)).foregroundStyle(Theme.amber).transition(.opacity)
        case .forscan:
            VStack(alignment: .leading, spacing: 7) {
                Text(verbatim: "FORScan").font(.system(size: 14, weight: .bold))
                ForEach([92.0, 70, 82], id: \.self) { w in Capsule().fill(Theme.lamp.opacity(0.75)).frame(width: w, height: 5) }
            }
            .transition(.opacity)
        }
    }
}

private struct UnevenBase: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX - 16, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + 16, y: r.maxY)); p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.minX, y: r.maxY))
        }
    }
}

extension Engine {
    /// What the drawing on Home shows.
    var scene: ConnectionScene {
        let wireless = port.map { !Self.isUSB($0) || Self.isWiFi($0) } ?? (Settings.adapterPort == Settings.wifiChoice)
        var s = ConnectionScene(wireless: wireless)
        if running {
            s.car = portHeld || port.map(Self.isWiFi) == true ? .on : .off
            s.mac = s.car
            s.adapter = port != nil
            s.screen = .forscan
            return s
        }
        s.screen = busy ? .working : .empty
        if driverMissing != nil { s.mac = .broken; s.screen = .download; return s }
        guard port != nil else { s.adapter = false; return s }
        if let adapter {
            s.mac = .on
            s.car = adapter.inCar ? .on : .broken
            s.lowBattery = adapter.inCar && adapter.lowBattery
            if !busy, adapter.inCar { s.screen = .ready }
        } else if serialBusy {
            s.mac = .checking; s.car = .checking
        } else if noAnswer {
            // A USB adapter is seen by the Mac even without the car; a wireless one that is silent can be missing on either side.
            s.mac = wireless ? .broken : .on
            s.car = .broken
        } else {
            s.mac = wireless ? .off : .on
        }
        return s
    }
}
