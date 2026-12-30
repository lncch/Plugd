import SwiftUI

/// What opens on top of a page: lists to pick from, the car's panel, warnings and the fields to type in. One look for all of them.

// MARK: - The panel

/// What a button wants open beside it. The window, or the sheet, draws it above everything else.
private struct FloatItem {
    let id: Namespace.ID
    let button: Anchor<CGRect>
    /// Lines up with the button's far end instead of its start.
    let trailing: Bool
    /// Nil fits below its button anywhere.
    let height: CGFloat?
    let content: (_ button: CGFloat, _ height: CGFloat) -> AnyView
    let close: () -> Void
}

private struct FloatKey: PreferenceKey {
    static var defaultValue: FloatItem? { nil }
    static func reduce(value: inout FloatItem?, nextValue: () -> FloatItem?) { value = nextValue() ?? value }
}

private struct Floats<Pane: View>: ViewModifier {
    @Binding var open: Bool
    let trailing: Bool, height: CGFloat?
    let pane: (CGFloat, CGFloat) -> Pane
    @Namespace private var id

    func body(content: Content) -> some View {
        content.anchorPreference(key: FloatKey.self, value: .bounds) { at in
            open ? FloatItem(id: id, button: at, trailing: trailing, height: height, content: { AnyView(pane($0, $1)) }, close: { open = false }) : nil
        }
    }
}

/// Where a panel goes: under its button, above it when only that side has room, and always inside the window.
struct FloatPlace: Equatable {
    static let gap: CGFloat = 6, margin: CGFloat = 10
    let up: Bool, room: CGFloat

    init(button: CGRect, height: CGFloat?, window: CGSize) {
        let below = window.height - button.maxY - Self.gap - Self.margin, above = button.minY - Self.gap - Self.margin
        up = height.map { $0 > below && above > below } ?? false
        room = max(0, up ? above : below)
    }

    static func x(_ button: CGRect, width: CGFloat, right: Bool, window: CGFloat) -> CGFloat {
        max(margin, min(right ? button.maxX - width : button.minX, window - width - margin))
    }

    static func selfTest() -> [String] {
        var fails: [String] = []
        let w = CGSize(width: 720, height: 580)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGRect { CGRect(x: x, y: y, width: 100, height: 28) }
        if FloatPlace(button: at(0, 100), height: 200, window: w) != FloatPlace(button: at(0, 100), height: nil, window: w) { fails.append("FloatPlace: opens down when there is room") }
        if !FloatPlace(button: at(0, 500), height: 200, window: w).up { fails.append("FloatPlace: opens up at the bottom") }
        if FloatPlace(button: at(0, 200), height: 900, window: w).room != 336 { fails.append("FloatPlace: a long list gets the larger side") }
        if x(at(600, 0), width: 200, right: false, window: 720) != 510 || x(at(20, 0), width: 200, right: true, window: 720) != 10 { fails.append("FloatPlace: stays inside the window") }
        if Choice.next(nil, by: 1, of: 3) != 0 || Choice.next(nil, by: -1, of: 3) != 2 || Choice.next(2, by: 1, of: 3) != 2 || Choice.next(0, by: -1, of: 3) != 0 { fails.append("Choice: arrow keys") }
        let names = ["Automatic", "Español", "English"]
        if Choice.typed("en", in: names) != 2 || Choice.typed("ESP", in: names) != 1 || Choice.typed("x", in: names) != nil { fails.append("Choice: typing a name") }
        return fails
    }
}

private struct FloatHost: ViewModifier {
    func body(content: Content) -> some View {
        content.overlayPreferenceValue(FloatKey.self) { item in
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    if let item {
                        // A click anywhere else only closes it, like a menu.
                        Color.clear.contentShape(Rectangle()).onTapGesture(perform: item.close).accessibilityHidden(true).transition(.gone)
                        pane(item, geo).id(item.id)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .animation(.press, value: item?.id)
            }
            .environment(\.layoutDirection, .leftToRight)   // places are counted from the left; the panel itself turns back below
        }
    }

    private func pane(_ item: FloatItem, _ geo: GeometryProxy) -> some View {
        let button = geo[item.button], place = FloatPlace(button: button, height: item.height, window: geo.size), right = item.trailing != Settings.rightToLeft
        let shape = RoundedRectangle(cornerRadius: 10)
        return item.content(button.width, place.room)
            .environment(\.layoutDirection, Settings.rightToLeft ? .rightToLeft : .leftToRight)
            .background(Theme.sheet, in: shape).clipShape(shape)
            .overlay(shape.strokeBorder(Theme.edge))
            .compositingGroup()
            .shadow(color: .black.opacity(0.08), radius: 3, y: 2).shadow(color: .black.opacity(0.2), radius: 18, y: 10)
            .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
            .modifier(Keys(close: item.close))
            .transition(.asymmetric(insertion: .scale(scale: 0.96, anchor: UnitPoint(x: right ? 1 : 0, y: place.up ? 1 : 0)).combined(with: .opacity), removal: .opacity))
            .alignmentGuide(.leading) { -FloatPlace.x(button, width: $0.width, right: right, window: geo.size.width) }
            .alignmentGuide(.top) { place.up ? $0.height - button.minY + FloatPlace.gap : -button.maxY - FloatPlace.gap }
    }
}

/// Esc closes it, and so does going to another app. `press` gets every other key first and says if it used it.
private struct Keys: ViewModifier {
    let close: () -> Void
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                    // Esc first belongs to a word that is still being typed, in Chinese or Japanese for example.
                    guard e.keyCode == 53, e.window?.isKeyWindow == true, (e.window?.firstResponder as? NSTextView)?.hasMarkedText() != true else { return e }
                    close()
                    return nil
                }
            }
            .onDisappear { monitor.map(NSEvent.removeMonitor); monitor = nil }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in close() }
    }
}

extension View {
    /// Lets the buttons inside open panels over this window or sheet.
    func holdsFloats() -> some View { modifier(FloatHost()) }

    /// Opens a panel beside this button.
    func float<Pane: View>(_ open: Binding<Bool>, @ViewBuilder _ pane: @escaping () -> Pane) -> some View {
        modifier(Floats(open: open, trailing: false, height: nil) { _, _ in pane() })
    }

    /// Opens a list beside this button.
    func list(_ open: Binding<Bool>, trailing: Bool = false, _ choices: [Choice]) -> some View {
        modifier(Floats(open: open, trailing: trailing, height: ChoiceList.height(choices)) { ChoiceList(choices: choices, least: $0, room: $1) { open.wrappedValue = false } })
    }
}

// MARK: - A list to pick from

struct Choice {
    let text: String
    var icon: String?
    /// The one in use, with a check mark.
    var on = false
    /// A little space above it, for something of another kind.
    var apart = false
    let run: () -> Void

    static func next(_ now: Int?, by step: Int, of count: Int) -> Int { now.map { min(max($0 + step, 0), count - 1) } ?? (step > 0 ? 0 : count - 1) }
    static func typed(_ letters: String, in names: [String]) -> Int? {
        names.firstIndex { $0.range(of: letters, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

/// One line is marked at a time, by the pointer or by the arrow keys.
private struct ChoiceList: View {
    let choices: [Choice]
    /// Never narrower than its button.
    let least: CGFloat, room: CGFloat
    let close: () -> Void
    @State private var marked: Int?
    @State private var monitor: Any?
    @State private var typed = ("", Date.distantPast)
    /// The arrow keys moved the mark, so the list follows it. It must not move under a pointer.
    @State private var follow: Int?
    private static let row: CGFloat = 30, pad: CGFloat = 5, space: CGFloat = 8

    static func height(_ c: [Choice]) -> CGFloat { CGFloat(c.count) * row + CGFloat(c.filter(\.apart).count) * space + 2 * pad }

    private var width: CGFloat {
        let font = NSFont.systemFont(ofSize: Settings.arabic ? 14 : 13)
        let text = choices.map { ($0.text as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return min(420, max(least, ceil(text) + 2 * Self.pad + 30 + (choices.contains(where: \.on) ? 24 : 0) + (choices.contains { $0.icon != nil } ? 26 : 0)))
    }

    var body: some View {
        let height = Self.height(choices)
        Group {
            if height > room {
                ScrollViewReader { to in
                    ScrollView { rows }.onAppear { to.scrollTo(choices.firstIndex(where: \.on), anchor: .center) }.onChange(of: follow) { to.scrollTo($0) }
                }
            } else { rows }
        }
        .frame(width: width, height: min(height, room))
        .onAppear { monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { $0.window?.isKeyWindow == true && press($0) ? nil : $0 } }
        .onDisappear { monitor.map(NSEvent.removeMonitor); monitor = nil }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(choices.indices, id: \.self) { i in
                let c = choices[i]
                Button { pick(i) } label: {
                    HStack(spacing: 8) {
                        if let icon = c.icon { Image(systemName: icon).font(.system(size: 12)).foregroundStyle(Theme.soft).frame(width: 18).accessibilityHidden(true) }
                        Text(verbatim: c.text).font(.ui(13)).lineLimit(1)
                        Spacer(minLength: 0)
                        if c.on { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent).accessibilityHidden(true) }
                    }
                    .foregroundStyle(Theme.ink).padding(.horizontal, 10).frame(height: Self.row).contentShape(Rectangle())
                }
                .buttonStyle(ChoiceStyle(marked: marked == i))
                .onHover { if $0 { marked = i } else if marked == i { marked = nil } }
                .accessibilityAddTraits(c.on ? .isSelected : [])
                .padding(.top, c.apart ? Self.space : 0).id(i)
            }
        }
        .padding(Self.pad)
    }

    private func pick(_ i: Int) { close(); choices[i].run() }

    /// True when the key was for the list. While it is open nothing behind it gets a key, except shortcuts, which also close it.
    private func press(_ e: NSEvent) -> Bool {
        func go(_ i: Int) { marked = i; follow = i }
        if e.modifierFlags.contains(.command) { close(); return false }
        switch e.keyCode {
        case 53: return false
        case 125: go(Choice.next(marked ?? choices.firstIndex(where: \.on), by: 1, of: choices.count))
        case 126: go(Choice.next(marked ?? choices.firstIndex(where: \.on), by: -1, of: choices.count))
        case 115: go(0)
        case 119: go(choices.count - 1)
        case 36, 76, 49: if let marked { pick(marked) }
        case 48: close()
        default:
            let letters = (Date().timeIntervalSince(typed.1) < 1 ? typed.0 : "") + (e.characters ?? "")
            typed = (letters, Date())
            if let i = Choice.typed(letters, in: choices.map(\.text)) { go(i) }
        }
        return true
    }
}

/// The mark jumps from line to line at once. A fade would leave two lines half marked.
private struct ChoiceStyle: ButtonStyle {
    let marked: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(Theme.ink.opacity(configuration.isPressed ? 0.13 : marked ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// A button with the current choice on it, that opens the list of all of them.
struct Dropdown<ID: Hashable>: View {
    struct Option { let id: ID; let text: String; var apart = false }
    let title: LocalizedStringKey
    @Binding var choice: ID
    /// Takes all the width it gets.
    var wide = false
    let options: [Option]
    @State private var open = false

    var body: some View {
        let now = options.first { $0.id == choice }?.text ?? ""
        Button { open = true } label: { OpensList(text: Text(verbatim: now), wide: wide) }
            .buttonStyle(SoftButtonStyle(held: open)).fixedSize(horizontal: !wide, vertical: true)
            .list($open, trailing: true, options.map { o in Choice(text: o.text, on: o.id == choice, apart: o.apart) { choice = o.id } })
            .accessibilityLabel(title).accessibilityValue(Text(verbatim: now))
    }
}

/// What is on a button that opens a list.
struct OpensList: View {
    let text: Text
    var wide = false

    var body: some View {
        HStack(spacing: 8) {
            text
            if wide { Spacer(minLength: 0) }
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.dim).accessibilityHidden(true)
        }
    }
}

// MARK: - A warning

/// Asks before something that can't simply be undone. Return does nothing here: it takes a click.
private struct Warning: View {
    let title: LocalizedStringKey, message: String, action: LocalizedStringKey, destroys: Bool
    let run: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.ui(17, .semibold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            // One sentence per line: a block of four gets skipped.
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(L(message).components(separatedBy: ". ").enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 12)
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(action, role: destroys ? .destructive : nil) { dismiss(); run() }.buttonStyle(BrandButtonStyle())
            }
            .padding(.top, 24)
        }
        .padding(24).frame(width: 420)
    }
}

extension View {
    func warning(_ title: LocalizedStringKey, isPresented: Binding<Bool>, message: String, action: LocalizedStringKey, destroys: Bool = true, run: @escaping () -> Void) -> some View {
        sheet(isPresented: isPresented) { Warning(title: title, message: message, action: action, destroys: destroys, run: run).themed(sheet: true) }
    }

    /// The look of every field to type in. `lines` is for a text of more than one line.
    func field(bad: Bool = false, lines: CGFloat? = nil) -> some View { modifier(FieldFace(bad: bad, lines: lines)) }
}

/// A sheet opens with its first button in a blue ring. This takes that away, unless the first thing is a field to type in.
/// Tab still goes through the buttons, and shows where it is.
struct NoFirstRing: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Finder() }
    func updateNSView(_ v: NSView, context: Context) {}

    private final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Else a gray strip lies over the sheet's top.
            window?.titlebarAppearsTransparent = true
            window?.styleMask.insert(.fullSizeContentView)
            DispatchQueue.main.async { [weak self] in
                guard let w = self?.window, !(w.firstResponder is NSText) else { return }
                w.makeFirstResponder(nil)
            }
        }
    }
}

// MARK: - A field to type in

private struct FieldFace: ViewModifier {
    let bad: Bool, lines: CGFloat?
    @FocusState private var typing: Bool
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7), typing = typing && enabled
        clear(content).textFieldStyle(.plain).font(.ui(13)).focused($typing)
            .padding(.horizontal, lines == nil ? 10 : 5).padding(.vertical, lines == nil ? 0 : 8).frame(height: lines ?? 32)
            .background(Theme.button, in: shape)
            .overlay(shape.strokeBorder(bad ? Theme.warn : typing ? Theme.soft : over && enabled ? Theme.edgeOver : Theme.edge).allowsHitTesting(false))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke((bad ? Theme.warn : Theme.accent).opacity(typing ? 0.25 : 0), lineWidth: 3).padding(-1.5).allowsHitTesting(false))
            .opacity(enabled ? 1 : 0.5)
            .contentShape(shape).onTapGesture { self.typing = true }
            .onHover { over = $0 }.animation(.press, value: typing).animation(.press, value: over)
    }

    /// Before macOS 13 a text of several lines keeps the system's own background.
    @ViewBuilder private func clear(_ content: Content) -> some View {
        if #available(macOS 13, *) { content.scrollContentBackground(.hidden) } else { content }
    }
}
