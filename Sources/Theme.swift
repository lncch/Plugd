import SwiftUI

/// Plugd's colors: soft white and dark gray, so the only colors are the car's paint and the green and amber of its dashboard lights.
/// Text colors keep at least 4.5:1 on `canvas` and `panel`, in light and dark.
enum Theme {
    static let canvas = color(0xFCFCFC, 0x141414)
    static let side = color(0xF4F4F4, 0x1B1B1B)
    static let panel = color(0xF3F3F3, 0x202020)
    static let sheet = color(0xFCFCFC, 0x1E1E1E)
    /// Where the car stands on Home, and the floor under it.
    static let stage = color(0xECECEC, 0x1F1F1F), ground = color(0xE0E0E0, 0x191919)
    static let headlight = Color(red: 1, green: 0.8, blue: 0.42)
    static let ink = color(0x161616, 0xF2F2F2)
    static let soft = color(0x616161, 0xA6A6A6)
    static let line = color(0xE3E3E3, 0x303030)
    static let link = color(0x161616, 0xF2F2F2)
    static let good = color(0x2E7D43, 0x6CC47B)
    static let warn = color(0xA85A00, 0xF2A93B)
    static let bad = color(0xB3301F, 0xFF8674)
    /// For drawings: brighter than `good` and `warn`, which are for text.
    static let lamp = color(0x3FA057, 0x6CC47B), amber = color(0xE08A12, 0xF2A93B)

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        func ns(_ h: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { ns($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) })
    }
}

extension View {
    /// Plugd's text color, buttons and background, for the window and every sheet.
    func themed(sheet: Bool = false) -> some View {
        foregroundStyle(Theme.ink).tint(Theme.link).buttonStyle(SoftButtonStyle()).background((sheet ? Theme.sheet : Theme.canvas).ignoresSafeArea())
    }

    /// The box around things that belong together.
    func panel(_ padding: CGFloat = 16) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading).background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct Line: View {
    var body: some View { Rectangle().fill(Theme.line).frame(height: 1).accessibilityHidden(true) }
}

/// The one main button on a page.
struct BrandButtonStyle: ButtonStyle {
    var large = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(large ? .title3.weight(.semibold) : .body.weight(.semibold))
            .padding(.horizontal, large ? 30 : 18).padding(.vertical, large ? 13 : 7)
            .foregroundStyle(enabled ? Theme.canvas : Theme.ink)
            .background(Theme.ink.opacity(enabled ? 1 : 0.2), in: RoundedRectangle(cornerRadius: large ? 12 : 8))
            .pressable(configuration.isPressed, enabled)
    }
}

/// Every other button.
struct SoftButtonStyle: ButtonStyle {
    var large = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(large ? .title3.weight(.medium) : .body.weight(.medium))
            .foregroundStyle(configuration.role == .destructive ? Theme.bad : Theme.ink)
            .padding(.horizontal, large ? 22 : 13).padding(.vertical, large ? 13 : 6)
            .background(Theme.ink.opacity(0.09), in: RoundedRectangle(cornerRadius: large ? 12 : 8))
            .pressable(configuration.isPressed, enabled)
    }
}

/// A button that reads as a link.
struct TextButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(Theme.link).modifier(Underline()).contentShape(Rectangle()).pressable(configuration.isPressed, enabled)
    }
}

/// Links have the text's color, so a thin line sets them apart. It gets darker under the pointer.
private struct Underline: ViewModifier {
    @State private var over = false

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) { Rectangle().fill(Theme.link.opacity(over ? 0.75 : 0.28)).frame(height: 1).offset(y: 1.5) }
            .animation(.press, value: over).onHover { over = $0 }
    }
}

/// A whole line that can be clicked: a little brighter under the pointer.
/// With `glide`, the mark of the selected line slides to the next one that is picked.
struct RowButtonStyle: ButtonStyle {
    var selected = false
    var glide: Namespace.ID?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .modifier(Hover(base: selected && glide == nil ? 0.10 : 0))
            .background {
                if selected, let glide { RoundedRectangle(cornerRadius: 8).fill(Theme.ink.opacity(0.10)).matchedGeometryEffect(id: "selected", in: glide) }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.press, value: configuration.isPressed)
    }
}

private struct Hover: ViewModifier {
    let base: Double
    @State private var over = false

    func body(content: Content) -> some View {
        content.background(Theme.ink.opacity(max(base, over ? 0.05 : 0)), in: RoundedRectangle(cornerRadius: 8))
            .animation(.press, value: over).onHover { over = $0 }
    }
}

private extension View {
    /// The same press and hover for every button.
    func pressable(_ pressed: Bool, _ enabled: Bool) -> some View { modifier(Press(pressed: pressed, enabled: enabled)) }
}

private struct Press: ViewModifier {
    let pressed: Bool
    let enabled: Bool
    @State private var over = false

    func body(content: Content) -> some View {
        content.brightness(over && enabled ? 0.05 : 0).opacity(enabled ? 1 : 0.45).scaleEffect(pressed ? 0.97 : 1)
            .animation(.press, value: pressed).animation(.press, value: over).animation(.plugd, value: enabled)
            .onHover { over = $0 }
    }
}

/// Every movement in the window uses these, so it all feels like one app. With Reduce Motion on, changes are instant.
extension Animation {
    static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Things that appear, go away or change: fast at first, then settles.
    static var plugd: Animation? { still ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.25) }
    /// A press or a hover.
    static var press: Animation? { still ? nil : .easeOut(duration: 0.12) }
    /// The cable joining up, the one slow movement in the app.
    static var join: Animation? { still ? nil : .timingCurve(0.65, 0, 0.35, 1, duration: 0.55) }
    /// The dust cover coming off, once Plugd knows the car.
    static var uncover: Animation? { still ? nil : .timingCurve(0.65, 0, 0.35, 1, duration: 0.7) }
    /// The headlights and the check mark, once the cable has reached the Mac.
    static var lights: Animation? { plugd?.delay(0.8) }
}

extension View {
    /// A text that changes in place fades from the old words to the new ones (macOS 13).
    @ViewBuilder func fadesWhenChanged() -> some View {
        if #available(macOS 13, *) { contentTransition(.opacity) } else { self }
    }
}

extension AnyTransition {
    /// A page or a result coming in: fades and settles a few points upward. `after` puts lines of a list one behind the other.
    static func rise(after i: Int = 0) -> AnyTransition {
        .asymmetric(insertion: .offset(y: 8).combined(with: .opacity).animation(.plugd?.delay(Double(min(i, 8)) * 0.04)), removal: .identity)
    }

    /// Welcome and What's New: pages slide the way you go.
    static func page(forward: Bool) -> AnyTransition {
        .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }
}
