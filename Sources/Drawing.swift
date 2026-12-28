import SwiftUI

/// Small line drawings for the pages that were only text, in the style of `Port`. Each one moves once when it appears, then rests.
struct Drawing: View {
    enum Kind: String, CaseIterable { case connect, missing, codes, key, backup, change, undo, safe, scan, history }

    let kind: Kind
    var width: CGFloat = 240
    var moves = true
    @State private var done = false

    var body: some View {
        let scale = width / Self.size.width
        ZStack(alignment: .topLeading) {
            ForEach(Array(Self.strokes(kind).enumerated()), id: \.offset) { _, s in
                let path = s.path.applying(CGAffineTransform(scaleX: scale, y: scale)), rest = done || !moves
                Group {
                    if s.fill { path.fill(s.tone.color) }
                    else { path.stroke(s.tone.color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: s.dots ? [1, 4] : [])) }
                }
                .offset(x: rest ? 0 : s.from.width * scale, y: rest ? 0 : s.from.height * scale)
                .opacity(rest || !s.late ? 1 : 0)
                .animation(Animation.still ? nil : .timingCurve(0.65, 0, 0.35, 1, duration: s.late ? 0.35 : 0.7).delay(s.late ? 0.85 : 0.2), value: done)
            }
        }
        .frame(width: width, height: Self.size.height * scale, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)   // the text beside it says the same
        .onAppear { done = true }
    }

    enum Tone: String {
        case line, faint, good, warn
        var color: Color {
            switch self {
            case .line: Theme.soft
            case .faint: Theme.edgeOver
            case .good: Theme.good
            case .warn: Theme.warn
            }
        }
    }

    struct Stroke {
        var path: Path
        var tone = Tone.line
        var fill = false, dots = false
        /// Where it starts, and whether it only shows once the rest has arrived.
        var from = CGSize.zero
        var late = false
    }

    static let size = CGSize(width: 220, height: 130)

    static func strokes(_ kind: Kind) -> [Stroke] {
        switch kind {
        case .connect:
            let slide = CGSize(width: -22, height: 0)
            return laptop(8, 36) + [Stroke(path: line((80, 66), (112, 66)))]
                + [Stroke(path: box(112, 52, 34, 28, 6), from: slide), Stroke(path: line((146, 60), (153, 60)), from: slide), Stroke(path: line((146, 72), (153, 72)), from: slide)]
                + socket(158, 36) + [dot(129, 66, .good, late: true)]
                + [0, 1, 2].map { Stroke(path: box(179, 50 + CGFloat($0) * 13, 12, 5, 2), tone: .good, fill: true, late: true) }
        case .missing:
            return laptop(8, 36) + [Stroke(path: line((80, 66), (98, 66))), Stroke(path: line((106, 66), (130, 66)), tone: .faint, dots: true)]
                + [Stroke(path: box(136, 50, 44, 32, 7)), Stroke(path: line((180, 59), (188, 59))), Stroke(path: line((180, 73), (188, 73))), dot(158, 66, .warn, late: true)]
        case .codes:
            return car(8, 42) + [Stroke(path: line((112, 65), (128, 65)), tone: .faint, dots: true)]
                + [36, 65, 94].enumerated().flatMap { i, y in
                    [i < 2 ? dot(142, CGFloat(y), .warn, late: true) : Stroke(path: circle(142, CGFloat(y), 4), late: true),
                     Stroke(path: line((156, CGFloat(y)), ([208, 196, 202][i], CGFloat(y))), late: true)]
                }
        case .key:
            let drop = CGSize(width: 0, height: -34)
            return folder(60, 34) + [Stroke(path: circle(90, 80, 9), from: drop), Stroke(path: circle(90, 80, 2.5), from: drop),
                                     Stroke(path: line((99, 80), (132, 80)), from: drop), Stroke(path: line((124, 80), (124, 88)), from: drop), Stroke(path: line((132, 80), (132, 86)), from: drop)]
        case .backup:
            return car(6, 42) + [Stroke(path: line((112, 65), (128, 65)), tone: .faint, dots: true)]
                + folder(136, 38, 76, 58) + page(161, 56, 22, 30, from: CGSize(width: -40, height: 0))
        case .change:
            return chip(20, 34) + [Stroke(path: line((98, 65), (120, 65)), tone: .faint, dots: true), Stroke(path: box(130, 47, 70, 36, 18))]
                + [Stroke(path: circle(182, 65, 12), tone: .good, fill: true, from: CGSize(width: -34, height: 0))]
        case .undo:
            var arc = Path(); arc.move(to: CGPoint(x: 158, y: 36)); arc.addCurve(to: CGPoint(x: 66, y: 32), control1: CGPoint(x: 142, y: 6), control2: CGPoint(x: 84, y: 4))
            return chip(20, 48) + page(138, 48, 42, 56) + [Stroke(path: arc, dots: true), Stroke(path: line((66, 21), (66, 33), (77, 31)), late: true), dot(51, 79, .good, late: true)]
        case .safe:
            return [Stroke(path: box(20, 48, 72, 48, 6)), Stroke(path: box(30, 41, 12, 7, 2)), Stroke(path: box(70, 41, 12, 7, 2)),
                    Stroke(path: line((31, 62), (41, 62))), Stroke(path: line((36, 57), (36, 67))), Stroke(path: line((71, 62), (81, 62)))]
                + [Stroke(path: line((92, 72), (118, 72)), tone: .good)]
                + [Stroke(path: box(118, 50, 32, 44, 6)), Stroke(path: line((137, 60), (129, 73), (139, 73), (131, 85)), tone: .good, late: true), Stroke(path: line((150, 72), (166, 72)))]
                + [Stroke(path: circle(184, 72, 18), tone: .faint), Stroke(path: line((176, 72), (182, 78), (193, 66)), tone: .good, late: true)]
        case .history:
            return car(8, 42) + [Stroke(path: line((146, 24), (146, 106)), tone: .faint)]
                + [24, 51, 79, 106].enumerated().flatMap { i, y in
                    [dot(146, CGFloat(y), [Tone.line, .good, .warn, .line][i], late: true), Stroke(path: line((160, CGFloat(y)), ([204, 190, 210, 196][i], CGFloat(y))), late: true)]
                }
        case .scan:
            return car(60, 76) + [dot(147, 103, .warn, late: true), Stroke(path: line((147, 94), (147, 29), (136, 29)), tone: .faint, late: true),
                                  Stroke(path: box(28, 12, 108, 34, 8), late: true), dot(42, 29, .warn, late: true), Stroke(path: line((54, 24), (120, 24)), late: true), Stroke(path: line((54, 34), (96, 34)), tone: .faint, late: true)]
        }
    }

    // MARK: Parts

    private static func line(_ points: (CGFloat, CGFloat)...) -> Path { Path { $0.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) } }
    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path { Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r) }
    private static func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
    /// A closed shape with round corners.
    private static func round(_ c: [CGPoint], _ r: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: (c[0].x + c[c.count - 1].x) / 2, y: (c[0].y + c[c.count - 1].y) / 2))
            for i in c.indices { p.addArc(tangent1End: c[i], tangent2End: c[(i + 1) % c.count], radius: r) }
            p.closeSubpath()
        }
    }
    private static func dot(_ x: CGFloat, _ y: CGFloat, _ tone: Tone, late: Bool = false) -> Stroke { Stroke(path: circle(x, y, 4), tone: tone, fill: true, late: late) }

    private static func laptop(_ x: CGFloat, _ y: CGFloat) -> [Stroke] {
        [Stroke(path: box(x + 8, y, 60, 42, 5)), Stroke(path: box(x, y + 47, 76, 6, 3)), Stroke(path: line((x + 22, y + 14), (x + 46, y + 14)), tone: .faint), Stroke(path: line((x + 22, y + 24), (x + 38, y + 24)), tone: .faint)]
    }

    /// The car's port from the side.
    private static func socket(_ x: CGFloat, _ y: CGFloat) -> [Stroke] {
        [Stroke(path: round([(12, 0), (46, 0), (46, 60), (12, 60), (0, 50), (0, 10)].map { CGPoint(x: x + $0.0, y: y + $0.1) }, 5))]
    }

    private static func car(_ x: CGFloat, _ y: CGFloat) -> [Stroke] {
        func pt(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: x + a, y: y + b) }
        var body = Path(); body.move(to: pt(13, 36)); body.addLine(to: pt(6, 36)); body.addQuadCurve(to: pt(2, 32), control: pt(2, 36)); body.addLine(to: pt(2, 25))
        body.addQuadCurve(to: pt(9, 17), control: pt(2, 18)); body.addLine(to: pt(20, 15)); body.addLine(to: pt(33, 3)); body.addQuadCurve(to: pt(39, 0), control: pt(36, 0))
        body.addLine(to: pt(58, 0)); body.addQuadCurve(to: pt(65, 3), control: pt(62, 0)); body.addLine(to: pt(77, 15)); body.addLine(to: pt(91, 18))
        body.addQuadCurve(to: pt(98, 26), control: pt(98, 20)); body.addLine(to: pt(98, 32)); body.addQuadCurve(to: pt(94, 36), control: pt(98, 36)); body.addLine(to: pt(88, 36))
        return [Stroke(path: body), Stroke(path: line((x + 33, y + 36), (x + 68, y + 36))), Stroke(path: circle(x + 23, y + 36, 9)), Stroke(path: circle(x + 78, y + 36, 9)),
                Stroke(path: line((x + 26, y + 15), (x + 71, y + 15)), tone: .faint), Stroke(path: line((x + 49, y + 4), (x + 49, y + 15)), tone: .faint)]
    }

    private static func folder(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat = 100, _ h: CGFloat = 72) -> [Stroke] {
        [Stroke(path: round([(0, 0), (w * 0.36, 0), (w * 0.46, 10), (w, 10), (w, h), (0, h)].map { CGPoint(x: x + $0.0, y: y + $0.1) }, 5))]
    }

    private static func page(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, from: CGSize = .zero) -> [Stroke] {
        [Stroke(path: box(x, y, w, h, 4), from: from)] + [0.3, 0.5, 0.7].map { Stroke(path: line((x + w * 0.25, y + h * $0), (x + w * ($0 > 0.6 ? 0.55 : 0.75), y + h * $0)), tone: .faint, from: from) }
    }

    /// One of the car's small computers.
    private static func chip(_ x: CGFloat, _ y: CGFloat) -> [Stroke] {
        let legs: [Stroke] = [14, 31, 48].flatMap { d -> [Stroke] in
            [Stroke(path: line((x, y + d), (x + 7, y + d))), Stroke(path: line((x + 55, y + d), (x + 62, y + d)))]
        }
        return [Stroke(path: box(x + 7, y + 7, 48, 48, 7)), Stroke(path: box(x + 20, y + 20, 22, 22, 4), tone: .faint)] + legs
    }
}
