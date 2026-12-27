import SwiftUI

/// Plugd's look: black, white and grays. Green, amber and red appear only where they say how something is.
/// Text colors keep at least 4.5:1 on `canvas` and `panel`, in light and dark.
enum Theme {
    static let canvas = color(0xFFFFFF, 0x0C0C0C)
    static let side = color(0xFAFAFA, 0x0C0C0C)
    static let panel = color(0xF8F8F8, 0x141414)
    static let sheet = color(0xFFFFFF, 0x1C1C1C)
    /// The selected line in a list.
    static let marked = color(0xEDEDED, 0x1F1F1F)
    static let ink = color(0x141414, 0xF1F1F1)
    static let soft = color(0x5E5E5E, 0xA2A2A2)
    static let dim = color(0x6E6E6E, 0x8E8E8E)
    /// Thin lines between things, and the slightly stronger one around buttons and drawings.
    /// The face of an ordinary button.
    static let button = color(0xFFFFFF, 0x191919)
    static let line = color(0xE8E8E8, 0x232323), edge = color(0xD9D9D9, 0x343434)
    static let good = color(0x26803F, 0x5FC27A)
    static let warn = color(0xA85A00, 0xF0A93A)
    static let bad = color(0xB3301F, 0xFF8674)
    /// The height of the top bar, with the window's three buttons in its middle.
    static let bar: CGFloat = 52

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        func ns(_ h: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { ns($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) })
    }
}

extension Font {
    /// Every text size in the window. Arabic letters look smaller than Latin ones at the same size, so they get one point more.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size + (Settings.arabic ? 1 : 0), weight: weight) }
}

extension View {
    /// Plugd's text color, buttons and background, for the window and every sheet.
    func themed(sheet: Bool = false) -> some View {
        font(.ui(13)).foregroundStyle(Theme.ink).tint(Theme.ink).toggleStyle(SwitchStyle()).buttonStyle(SoftButtonStyle()).background((sheet ? Theme.sheet : Theme.canvas).ignoresSafeArea())
    }

    /// The box around things that belong together.
    func panel(_ padding: CGFloat = 16) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading).boxed()
    }

    /// The box's color, corners and thin outline.
    func boxed() -> some View {
        background(Theme.panel, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
    }

    /// The large line at the top of a page or a sheet.
    func headline() -> some View { font(.ui(22, .semibold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
}

struct Line: View {
    var body: some View { Rectangle().fill(Theme.line).frame(height: 1).accessibilityHidden(true) }
}

/// The one main button on a page.
struct BrandButtonStyle: ButtonStyle {
    var large = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.lineLimit(1)
            .font(.ui(13, .medium))
            .padding(.horizontal, large ? 16 : 12).frame(height: large ? 34 : 28)
            .foregroundStyle(enabled ? Theme.canvas : Theme.soft)
            .background(enabled ? Theme.ink : Theme.marked, in: RoundedRectangle(cornerRadius: large ? 8 : 7))
            .modifier(Raised(radius: large ? 8 : 7, filled: true, down: configuration.isPressed || !enabled))
            .contentShape(.focusEffect, RoundedRectangle(cornerRadius: large ? 8 : 7))
            .pressable(configuration.isPressed, enabled)
    }
}

/// Every other button: an outline.
struct SoftButtonStyle: ButtonStyle {
    var large = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: large ? 8 : 7)
        configuration.label.lineLimit(1)
            .font(.ui(13, .medium))
            .foregroundStyle(!enabled ? Theme.dim : configuration.role == .destructive ? Theme.bad : Theme.ink)
            .padding(.horizontal, large ? 16 : 12).frame(height: large ? 34 : 28)
            .contentShape(shape).contentShape(.focusEffect, shape)
            .modifier(Hover(base: 0, radius: large ? 8 : 7))
            .background(Theme.button, in: shape)
            .overlay(shape.strokeBorder(Theme.edge))
            .modifier(Raised(radius: large ? 8 : 7, filled: false, down: configuration.isPressed || !enabled))
            .pressable(configuration.isPressed, enabled)
    }
}

/// A choice from a list that looks like the other buttons. `choices` is a Picker.
struct Dropdown<Choices: View>: View {
    let now: Text
    let choices: Choices

    init(_ now: Text, @ViewBuilder choices: () -> Choices) { (self.now, self.choices) = (now, choices()) }
    init(_ now: String, @ViewBuilder choices: () -> Choices) { self.init(Text(verbatim: now), choices: choices) }

    var body: some View {
        if #available(macOS 13, *) {
            Menu { choices.pickerStyle(.inline).labelsHidden() } label: {
                HStack(spacing: 8) { now; Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.dim) }
            }
            .menuStyle(.button).buttonStyle(SoftButtonStyle()).menuIndicator(.hidden).fixedSize()
        } else {
            choices.labelsHidden().frame(maxWidth: 200, alignment: .trailing)
        }
    }
}

/// A button that reads as a link: gray, and the text's own color under the pointer.
struct TextButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(LinkText()).contentShape(Rectangle()).pressable(configuration.isPressed, enabled)
    }
}

private struct LinkText: ViewModifier {
    @State private var over = false

    func body(content: Content) -> some View {
        content.foregroundStyle(over ? Theme.ink : Theme.soft)
            .overlay(alignment: .bottom) { Rectangle().fill(over ? Theme.ink : Theme.edge).frame(height: 1).offset(y: 1.5) }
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
            .contentShape(Rectangle()).contentShape(.focusEffect, RoundedRectangle(cornerRadius: 7))
            .modifier(Hover(base: 0, radius: 7))
            .background {
                if selected {
                    if let glide { RoundedRectangle(cornerRadius: 7).fill(Theme.marked).matchedGeometryEffect(id: "selected", in: glide) }
                    else { RoundedRectangle(cornerRadius: 7).fill(Theme.marked) }
                }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.press, value: configuration.isPressed)
    }
}

/// A light upper edge and a hair of shadow, gone while the button is pressed: it goes down under the click.
private struct Raised: ViewModifier {
    let radius: CGFloat
    /// The main button is dark in light mode and light in dark mode, so its edge is the other way around.
    let filled: Bool, down: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let light = filled == (scheme == .light) ? (filled ? 0.22 : 0.07) : 0
        content
            .overlay {
                RoundedRectangle(cornerRadius: radius - 1).strokeBorder(LinearGradient(colors: [.white.opacity(light), .clear], startPoint: .top, endPoint: .center))
                    .padding(1).opacity(down ? 0 : 1).allowsHitTesting(false)
            }
            .compositingGroup()   // the shadow is the button's, not each letter's
            .shadow(color: .black.opacity(down ? 0 : scheme == .light ? 0.09 : 0.35), radius: 1, y: 1)
            .animation(.press, value: down)
    }
}

private struct Hover: ViewModifier {
    let base: Double
    let radius: CGFloat
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        content.background(Theme.ink.opacity(max(base, over && enabled ? 0.05 : 0)), in: RoundedRectangle(cornerRadius: radius))
            .animation(.press, value: over).onHover { over = $0 }
    }
}

private extension View {
    /// The same press for every button.
    func pressable(_ pressed: Bool, _ enabled: Bool) -> some View { modifier(Press(pressed: pressed, enabled: enabled)) }
}

private struct Press: ViewModifier {
    let pressed: Bool
    let enabled: Bool

    func body(content: Content) -> some View {
        content.opacity(pressed ? 0.8 : 1).scaleEffect(pressed ? 0.98 : 1)
            .animation(.press, value: pressed).animation(.plugd, value: enabled)
    }
}

/// Every movement in the window uses these, so it all feels like one app. With Reduce Motion on, changes are instant.
extension Animation {
    static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Things that appear, go away or change: fast at first, then settles.
    static var plugd: Animation? { still ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.25) }
    /// A switch's knob going across.
    static var slide: Animation? { still ? nil : .spring(response: 0.32, dampingFraction: 0.82) }
    /// A press or a hover.
    static var press: Animation? { still ? nil : .easeOut(duration: 0.12) }
    /// The connection line growing to the next stop, the one slow movement in the app. `step` puts the stops one behind the other.
    static func join(_ step: Int) -> Animation? { still ? nil : .timingCurve(0.65, 0, 0.35, 1, duration: 0.35).delay(Double(step) * 0.25) }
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
        .asymmetric(insertion: .offset(y: 6).combined(with: .opacity).animation(.plugd?.delay(Double(min(i, 8)) * 0.03)), removal: .identity)
    }

    /// Welcome and What's New: pages slide the way you go.
    static func page(forward: Bool) -> AnyTransition {
        .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }
}

/// A switch in the app's own black and white: the system one draws a white knob on our near white "on" color.
struct SwitchStyle: ToggleStyle {
    /// Settings shows the label itself, next to its explanation.
    var label = true

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { if label { configuration.label } }
            .buttonStyle(SwitchButtonStyle(on: configuration.isOn, gap: label ? 10 : 0))
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}

/// The knob slides over, and stretches a little while it is pressed.
private struct SwitchButtonStyle: ButtonStyle {
    let on: Bool
    let gap: CGFloat
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: gap) {
            SwitchTrack(on: on, pressed: configuration.isPressed)
            configuration.label
        }
        .contentShape(Rectangle()).contentShape(.focusEffect, RoundedRectangle(cornerRadius: 10))
        .opacity(enabled ? 1 : 0.45)
    }
}

private struct SwitchTrack: View {
    let on: Bool, pressed: Bool
    /// What is drawn. A saved setting changes without an animation, so the switch follows it with its own.
    @State private var shown: Bool
    @State private var held = false

    init(on: Bool, pressed: Bool) { (self.on, self.pressed, _shown) = (on, pressed, State(initialValue: on)) }

    var body: some View {
        SwitchFace(place: shown ? 1 : 0, knob: held ? 20 : 16)
            .onChange(of: on) { v in withAnimation(.slide) { shown = v } }
            .onChange(of: pressed) { v in withAnimation(.slide) { held = v } }
    }
}

/// One moment of the slide: `place` goes from 0 (off) to 1 (on). The track fades from gray to ink, and the knob changes
/// color at the halfway point: fading both would leave gray on gray, with no knob to see.
private struct SwitchFace: View, Animatable {
    var place: CGFloat, knob: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(place, knob) }
        set { (place, knob) = (newValue.first, newValue.second) }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Theme.edge)
            Capsule().fill(Theme.ink).opacity(min(max(place, 0), 1))
            Capsule().fill(place > 0.5 ? Theme.canvas : Color.white).frame(width: knob, height: 16).padding(.leading, 2 + max(place, 0) * (30 - knob))
        }
        .frame(width: 34, height: 20)
    }
}

/// Puts the window's three buttons in the middle of the top bar: macOS centers them in a toolbar, and this one is empty.
/// Full screen would show it as a gray strip, so it goes away there.
struct WindowSetup: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Finder() }
    func updateNSView(_ v: NSView, context: Context) {}

    private final class Finder: NSView {
        private var watches: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            watches.forEach(NotificationCenter.default.removeObserver)
            watches = []
            guard let w = window else { return }
            func bar(_ on: Bool) {
                w.toolbar = on ? NSToolbar() : nil
                w.toolbarStyle = .unified
                w.titlebarSeparatorStyle = .none
                // Plugd draws its own top bar there. With a title bar to go under, macOS stretches every page's scroll view
                // up over that bar, and the scroll view takes the clicks meant for its buttons (seen on macOS 27).
                DispatchQueue.main.async {
                    guard let v = w.contentView else { return }
                    v.additionalSafeAreaInsets.top = 0
                    v.additionalSafeAreaInsets.top = -v.safeAreaInsets.top
                }
            }
            bar(!w.styleMask.contains(.fullScreen))
            for (name, on) in [(NSWindow.willEnterFullScreenNotification, false), (NSWindow.didExitFullScreenNotification, true)] {
                watches.append(NotificationCenter.default.addObserver(forName: name, object: w, queue: .main) { _ in bar(on) })
            }
            // No focus ring on the car's name when the window opens; Tab still starts there.
            DispatchQueue.main.async {
                w.makeFirstResponder(nil)
                // After every layout SwiftUI may animate the window's own size. When the window is resized during any other
                // animation, that feeds on itself: the window grew to 10,000 points and macOS stopped Plugd (seen on macOS 27).
                // Plugd never animates its window, so SwiftUI's view stops listening. Without this name nothing happens here.
                if let v = w.contentView { NotificationCenter.default.removeObserver(v, name: Notification.Name("NSWindowDidLayoutNotification"), object: nil) }
            }
        }
    }
}
