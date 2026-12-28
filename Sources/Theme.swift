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
    static let line = color(0xE8E8E8, 0x232323), edge = color(0xD9D9D9, 0x343434), edgeOver = color(0xBDBDBD, 0x4C4C4C)
    /// A button's face at rest, under the pointer and while pressed. Each step goes toward the middle gray, in both modes.
    static let button = color(0xFFFFFF, 0x191919), buttonOver = color(0xF4F4F4, 0x262626), buttonDown = color(0xE6E6E6, 0x323232)
    static let mainOver = color(0x363636, 0xD8D8D8), mainDown = color(0x505050, 0xC2C2C2)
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
    func headline(page: Bool = false) -> some View { font(.ui(page ? 30 : 22, .semibold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
}

struct Line: View {
    var body: some View { Rectangle().fill(Theme.line).frame(height: 1).accessibilityHidden(true) }
}

/// The one main button on a page.
struct BrandButtonStyle: ButtonStyle {
    var large = false
    func makeBody(configuration: Configuration) -> some View { ButtonFace(configuration: configuration, main: true, large: large) }
}

/// Every other button: an outline.
struct SoftButtonStyle: ButtonStyle {
    var large = false
    func makeBody(configuration: Configuration) -> some View { ButtonFace(configuration: configuration, main: false, large: large) }
}

/// Its states are solid colors, never see-through, and nothing shrinks: that blurs the letters.
private struct ButtonFace: View {
    let configuration: ButtonStyleConfiguration
    let main: Bool, large: Bool
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: large ? 8 : 7), down = configuration.isPressed && enabled, over = over && enabled
        configuration.label.lineLimit(1)
            .font(.ui(13, .medium))
            .padding(.horizontal, large ? 16 : 12).frame(height: large ? 34 : 28)
            .foregroundStyle(!enabled ? Theme.dim : main ? Theme.canvas : configuration.role == .destructive ? Theme.bad : Theme.ink)
            .background(face(over, down), in: shape)
            .overlay(shape.strokeBorder(!enabled ? Theme.line : main ? .clear : over || down ? Theme.edgeOver : Theme.edge))
            .modifier(Raised(radius: large ? 8 : 7, filled: main, down: down || !enabled))
            .contentShape(shape).contentShape(.focusEffect, shape)
            .modifier(Feel(over: $over, down: down))
            .animation(.plugd, value: enabled)
    }

    private func face(_ over: Bool, _ down: Bool) -> Color {
        if !enabled { return main ? Theme.marked : .clear }
        if main { return down ? Theme.mainDown : over ? Theme.mainOver : Theme.ink }
        return down ? Theme.buttonDown : over ? Theme.buttonOver : Theme.button
    }
}

/// The same timing for everything that can be clicked: a press shows at once, and letting go fades.
private struct Feel: ViewModifier {
    @Binding var over: Bool
    let down: Bool

    func body(content: Content) -> some View {
        content.animation(.press, value: over).animation(down ? nil : .release, value: down).onHover { over = $0 }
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
    func makeBody(configuration: Configuration) -> some View { LinkFace(configuration: configuration) }
}

private struct LinkFace: View {
    let configuration: ButtonStyleConfiguration
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let down = configuration.isPressed && enabled, over = over && enabled
        configuration.label.foregroundStyle(!enabled || down ? Theme.dim : over ? Theme.ink : Theme.soft)
            .overlay(alignment: .bottom) { Rectangle().fill(!enabled ? .clear : over || down ? Theme.ink : Theme.edge).frame(height: 1).offset(y: 1.5) }
            .contentShape(Rectangle())
            .modifier(Feel(over: $over, down: down))
    }
}

/// A whole line, or an icon, that can be clicked: a plate behind it under the pointer, a stronger one while pressed.
/// With `quiet`, what is on it has that color until the pointer comes. With `glide`, the mark of the selected line slides
/// to the next one that is picked.
struct RowButtonStyle: ButtonStyle {
    var selected = false
    var quiet: Color?
    var glide: Namespace.ID?
    func makeBody(configuration: Configuration) -> some View { RowFace(configuration: configuration, style: self) }
}

private struct RowFace: View {
    let configuration: ButtonStyleConfiguration
    let style: RowButtonStyle
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7), down = configuration.isPressed && enabled, over = over && enabled
        configuration.label
            .foregroundStyle(!style.selected && !over && !down ? style.quiet ?? Theme.ink : Theme.ink)
            .contentShape(Rectangle()).contentShape(.focusEffect, shape)
            .background(Theme.ink.opacity(down ? 0.13 : over ? 0.07 : 0), in: shape)
            .background {
                if style.selected {
                    if let glide = style.glide { shape.fill(Theme.marked).matchedGeometryEffect(id: "selected", in: glide) }
                    else { shape.fill(Theme.marked) }
                }
            }
            .modifier(Feel(over: $over, down: down))
    }
}

/// The buttons in the bar over a page: words and an icon with no box, so the page's main button stands out.
struct BarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { BarFace(configuration: configuration) }
}

private struct BarFace: View {
    let configuration: ButtonStyleConfiguration
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7), down = configuration.isPressed && enabled, over = over && enabled
        configuration.label.lineLimit(1).font(.ui(13, .medium)).padding(.horizontal, 10).frame(height: 28)
            .foregroundStyle(!enabled ? Theme.dim : over || down ? Theme.ink : Theme.soft)
            .background(Theme.ink.opacity(down ? 0.13 : over ? 0.07 : 0), in: shape)
            .contentShape(shape).contentShape(.focusEffect, shape)
            .modifier(Feel(over: $over, down: down))
    }
}

struct BarLabel: View {
    let text: LocalizedStringKey, icon: String
    var color: Color?
    @Environment(\.isEnabled) private var enabled
    init(_ text: LocalizedStringKey, icon: String, color: Color? = nil) { (self.text, self.icon, self.color) = (text, icon, color) }

    var body: some View {
        HStack(spacing: 7) {
            if let color, enabled { mark.foregroundStyle(color) } else { mark }
            Text(text)
        }
    }

    private var mark: some View { Image(systemName: icon).font(.system(size: 9, weight: .bold)).accessibilityHidden(true) }
}

/// A box that can be clicked as a whole.
struct BoxButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { BoxFace(configuration: configuration) }
}

private struct BoxFace: View {
    let configuration: ButtonStyleConfiguration
    @State private var over = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10), down = configuration.isPressed
        configuration.label
            .overlay(shape.fill(Theme.ink.opacity(down ? 0.09 : over ? 0.04 : 0)).allowsHitTesting(false))
            .overlay(shape.strokeBorder(over || down ? Theme.edgeOver : .clear).allowsHitTesting(false))
            .contentShape(shape).contentShape(.focusEffect, shape)
            .modifier(Feel(over: $over, down: down))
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
                RoundedRectangle(cornerRadius: filled ? radius : radius - 1).strokeBorder(LinearGradient(colors: [.white.opacity(light), .clear], startPoint: .top, endPoint: .center))
                    .padding(filled ? 0 : 1).opacity(down ? 0 : 1).allowsHitTesting(false)
            }
            .compositingGroup()   // the shadow is the button's, not each letter's
            .shadow(color: .black.opacity(down ? 0 : scheme == .light ? 0.09 : 0.35), radius: 1, y: 1)
    }
}

/// Every movement in the window uses these, so it all feels like one app. With Reduce Motion on, changes are instant.
extension Animation {
    static var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Things that appear, go away or change: fast at first, then settles.
    static var plugd: Animation? { still ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.25) }
    /// A switch's knob going across.
    static var slide: Animation? { still ? nil : .spring(response: 0.32, dampingFraction: 0.82) }
    /// A hover.
    static var press: Animation? { still ? nil : .easeOut(duration: 0.12) }
    /// Letting go of a button.
    static var release: Animation? { still ? nil : .easeOut(duration: 0.18) }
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
    /// What goes away is gone at once. `.identity` kept it in full view under the new page until that had come in.
    static var gone: AnyTransition { .opacity.animation(.linear(duration: 0.01)) }

    /// A page or a result coming in: fades and settles a few points upward. `after` puts lines of a list one behind the other.
    static func rise(after i: Int = 0) -> AnyTransition {
        .asymmetric(insertion: .offset(y: 6).combined(with: .opacity).animation(.plugd?.delay(Double(min(i, 8)) * 0.03)), removal: .gone)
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
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: gap) {
            SwitchTrack(on: on, pressed: configuration.isPressed, over: over && enabled)
            configuration.label
        }
        .contentShape(Rectangle()).contentShape(.focusEffect, RoundedRectangle(cornerRadius: 10))
        .opacity(enabled ? 1 : 0.45)
        .animation(.press, value: over).onHover { over = $0 }
    }
}

private struct SwitchTrack: View {
    let on: Bool, pressed: Bool, over: Bool
    /// What is drawn. A saved setting changes without an animation, so the switch follows it with its own.
    @State private var shown: Bool
    @State private var held = false

    init(on: Bool, pressed: Bool, over: Bool) { (self.on, self.pressed, self.over, _shown) = (on, pressed, over, State(initialValue: on)) }

    var body: some View {
        SwitchFace(place: shown ? 1 : 0, knob: held ? 20 : 16, over: over)
            .onChange(of: on) { v in withAnimation(.slide) { shown = v } }
            .onChange(of: pressed) { v in withAnimation(.slide) { held = v } }
    }
}

/// One moment of the slide: `place` goes from 0 (off) to 1 (on). The track fades from gray to ink, and the knob changes
/// color at the halfway point: fading both would leave gray on gray, with no knob to see.
private struct SwitchFace: View, Animatable {
    var place: CGFloat, knob: CGFloat
    let over: Bool
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(place, knob) }
        set { (place, knob) = (newValue.first, newValue.second) }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(over ? Theme.edgeOver : Theme.edge)
            Capsule().fill(over ? Theme.mainOver : Theme.ink).opacity(min(max(place, 0), 1))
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
