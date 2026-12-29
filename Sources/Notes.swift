import SwiftUI

/// A message in the window's corner. Nothing in Plugd stops the person with a box just to tell them something.
struct Note: Identifiable {
    let id = UUID()
    let title: String
    var detail: String?
    var warn = false
    /// A question, not something that is done: no green tick.
    var asks = false
    /// Stays until it is closed: an error, or steps to follow.
    var stays = false
    var action: (label: String, run: () -> Void)?
}

extension Engine {
    func tell(_ note: Note) {
        // The same message twice is one message.
        notes.removeAll { $0.title == note.title && $0.detail == note.detail }
        notes = notes.suffix(2) + [note]
        NSAccessibility.post(element: NSApplication.shared.mainWindow ?? NSApplication.shared as Any, notification: .announcementRequested, userInfo: [
            .announcement: [note.title, note.detail].compactMap { $0 }.joined(separator: ". "), .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    /// `text` may have a first line and, after an empty line, the rest.
    func tell(_ text: String, stays: Bool = false, warn: Bool = false, action: (label: String, run: () -> Void)? = nil) {
        let parts = text.components(separatedBy: "\n\n")
        tell(Note(title: parts[0], detail: parts.count > 1 ? parts.dropFirst().joined(separator: "\n") : nil, warn: warn, stays: stays, action: action))
    }

    /// An error, with a button to report it.
    func showError(_ message: String) {
        say("Error shown: \(message)")
        tell(message, stays: true, warn: true, action: (L("Report This Problem"), { [weak self] in self?.prompt = .report(message) }))
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// The messages, newest at the bottom, with the star card above them.
struct NoteStack: View {
    @EnvironmentObject var engine: Engine
    let star: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            if star, let note = engine.starNote { StarCard(note: note).transition(.note) }
            ForEach(engine.notes) { NoteCard(note: $0).transition(.note) }
        }
        .animation(.plugd, value: engine.notes.map(\.id))
        .animation(.plugd, value: engine.starNote)
    }
}

private extension AnyTransition {
    static var note: AnyTransition { .asymmetric(insertion: .offset(y: -12).combined(with: .opacity), removal: .scale(scale: 0.97).combined(with: .opacity)) }
}

private struct NoteCard: View {
    @EnvironmentObject var engine: Engine
    let note: Note
    @State private var over = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: note.warn ? "exclamationmark.triangle" : note.asks ? "questionmark.circle" : "checkmark").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(note.warn ? Theme.warn : note.asks ? Theme.soft : Theme.good).frame(width: 20, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: note.title).font(.ui(13, .medium)).fixedSize(horizontal: false, vertical: true)
                if let detail = note.detail { Text(verbatim: detail).font(.ui(12)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
                if let action = note.action { Button(action.label) { close(); action.run() }.padding(.top, 6) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CloseButton(action: close)
        }
        .noteCard()
        .onHover { over = $0 }
        // Goes away by itself, but never while the pointer is on it. With a button, there is more time to use it.
        .task(id: over) {
            guard !note.stays, !over else { return }
            try? await Task.sleep(nanoseconds: note.action == nil ? 3_500_000_000 : 9_000_000_000)
            if !Task.isCancelled { close() }
        }
    }

    private func close() { engine.notes.removeAll { $0.id == note.id } }
}

struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 20, height: 20) }
            .buttonStyle(RowButtonStyle(quiet: Theme.dim)).help("Close").accessibilityLabel("Close")
    }
}

extension View {
    func noteCard() -> some View {
        padding(14).frame(width: 320)
            .background(Theme.sheet, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.edge))
            .compositingGroup()
            .shadow(color: .black.opacity(0.16), radius: 14, y: 5)
            .accessibilityElement(children: .contain)
    }
}

/// A spinner that only shows when something takes longer than a moment, so quick work never flickers.
struct Wait: View {
    var size = ControlSize.small
    @State private var slow = false

    var body: some View {
        ProgressView().controlSize(size).opacity(slow ? 1 : 0)
            .task {
                try? await Task.sleep(nanoseconds: 250_000_000)
                withAnimation(.press) { slow = true }
            }
    }
}

// MARK: - Sidebar

private struct SidebarHiddenKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var sidebarHidden: Bool { get { self[SidebarHiddenKey.self] } set { self[SidebarHiddenKey.self] = newValue } }
}

/// Hides or shows the sidebar. Beside the window's own buttons.
struct SidebarButton: View {
    @Environment(\.sidebarHidden) private var hidden

    var body: some View {
        Button { Go.sidebar.send() } label: { Image(systemName: "sidebar.leading").font(.system(size: 14)).frame(width: 28, height: 28) }
            .buttonStyle(RowButtonStyle(quiet: Theme.soft))
            .help(hidden ? "Show Sidebar" : "Hide Sidebar").accessibilityLabel(hidden ? "Show Sidebar" : "Hide Sidebar")
    }
}

/// What the menus ask the window to do.
enum Go {
    case page(Page), back, forward, sidebar

    static let name = Notification.Name("plugdGo")
    /// Chosen while the window was closed. The window goes there when it opens.
    @MainActor static var waiting: Go?
    /// SwiftUI only gives this to a view, so the Settings… menu item hands it over (macOS 13; before that the window never closes alone).
    @MainActor static var openWindow: () -> Void = {}

    @MainActor func send() {
        if case .page = self, !NSApp.windows.contains(where: { ($0.isVisible || $0.isMiniaturized) && $0.frame.width > 300 }) {
            Self.waiting = self
            Self.openWindow()
            NSApp.activate(ignoringOtherApps: true)
        }
        NotificationCenter.default.post(name: Self.name, object: self)
    }
}

/// The pages someone went through, for Back and Forward.
struct Trail {
    private(set) var now: Page
    private var past: [Page] = [], ahead: [Page] = []

    init(_ page: Page) { now = page }

    mutating func visit(_ p: Page) {
        guard p != now else { return }
        past = past.suffix(49) + [now]
        (now, ahead) = (p, [])
    }

    mutating func back() -> Page { if let p = past.popLast() { ahead.append(now); now = p }; return now }
    mutating func forward() -> Page { if let p = ahead.popLast() { past.append(now); now = p }; return now }

    static func selfTest() -> [String] {
        var t = Trail(.home), fails: [String] = []
        t.visit(.codes); t.visit(.codes); t.visit(.files)
        if t.back() != .codes || t.back() != .home || t.back() != .home { fails.append("Trail back") }
        if t.forward() != .codes { fails.append("Trail forward") }
        t.visit(.settings)
        if t.forward() != .settings || t.back() != .codes { fails.append("Trail: a new page drops what was ahead") }
        return fails
    }
}
