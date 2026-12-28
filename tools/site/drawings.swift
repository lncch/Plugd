// The app's drawings as data for the website. After a change in Sources/Drawing.swift:
// swiftc -parse-as-library -target arm64-apple-macos14.0 tools/site/drawings.swift Sources/Drawing.swift -o /tmp/drawings && /tmp/drawings tools/site/drawings.json /tmp/drawings.png
import SwiftUI
import AppKit
extension Animation { static var still: Bool { true } }
enum Theme { static let soft = Color(white: 0.64), edgeOver = Color(white: 0.32), good = Color(red: 0.37, green: 0.76, blue: 0.48), warn = Color(red: 0.94, green: 0.66, blue: 0.23) }
extension Path { var svg: String { var o = ""; func f(_ p: CGPoint) -> String { String(format: "%g %g", (p.x * 10).rounded() / 10, (p.y * 10).rounded() / 10) }
  forEach { e in switch e { case .move(let p): o += "M" + f(p); case .line(let p): o += "L" + f(p); case .quadCurve(let p, let c): o += "Q" + f(c) + " " + f(p); case .curve(let p, let a, let b): o += "C" + f(a) + " " + f(b) + " " + f(p); case .closeSubpath: o += "Z" } }; return o } }
@main struct M { @MainActor static func main() throws {
  var all: [String: [[String: Any]]] = [:]
  for k in Drawing.Kind.allCases { all[k.rawValue] = Drawing.strokes(k).map { ["d": $0.path.svg, "tone": $0.tone.rawValue, "fill": $0.fill, "dots": $0.dots, "x": $0.from.width, "y": $0.from.height, "late": $0.late] } }
  try JSONSerialization.data(withJSONObject: all, options: [.sortedKeys]).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
  let v = LazyVGrid(columns: Array(repeating: GridItem(.fixed(330)), count: 3), spacing: 20) { ForEach(Drawing.Kind.allCases, id: \.self) { k in VStack { Drawing(kind: k, width: 300, moves: false); Text(k.rawValue).foregroundColor(.gray) } } }.padding(20).background(Color(white: 0.04))
  let r = ImageRenderer(content: v); r.scale = 1.6
  try NSBitmapImageRep(cgImage: r.cgImage!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
} }
