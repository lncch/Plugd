import SwiftUI

/// How much room the page has.
struct Room: Equatable {
    /// A narrow column fits beside the main part.
    var wide = true
    /// Two full columns fit.
    var double = false
    /// Lists use less height for each line.
    var short = false
}
private struct RoomKey: EnvironmentKey { static let defaultValue = Room() }
extension EnvironmentValues {
    var room: Room { get { self[RoomKey.self] } set { self[RoomKey.self] = newValue } }
}

/// The main part of a page with a narrow column beside it, or under it in a small window.
struct Columns<Main: View, Side: View>: View {
    @Environment(\.room) private var room
    @ViewBuilder let main: Main
    @ViewBuilder let side: Side

    var body: some View {
        if room.wide {
            HStack(alignment: .top, spacing: 36) {
                VStack(alignment: .leading, spacing: 24) { main }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 24) { side }.frame(width: 264)
            }
        } else {
            VStack(alignment: .leading, spacing: 24) { main; side }
        }
    }
}

/// A small title with its lines in a box under it.
struct Card<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey(title)).font(.ui(13, .semibold)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { content }.padding(.horizontal, 14).padding(.vertical, 4).boxed()
        }
    }
}

/// My car: what is connected, what to do next, and what Plugd knows about the car.
struct HomePage: View {
    @EnvironmentObject var engine: Engine
    @ObservedObject private var updater = Updater.shared
    @Binding var page: Page?
    @AppStorage("hideHowTo") private var hideHowTo = false

    var body: some View {
        PageFrame(.home) {
            if let latest = updater.latest {
                banner(Text("Plugd \(latest) is out"), Text("You have \(Updater.current). Plugd updates itself and reopens")) {
                    Button("Update") { updater.checkNow() }
                }
            }
            if engine.updateAvailable, let latest = engine.latestVersion {
                banner(Text(verbatim: "FORScan \(latest)"), engine.installedVersion.map { Text("You have \($0)") }) {
                    Button("Update to \(latest)") { Task { await engine.updateForscan() } }
                        .disabled(engine.busy || engine.running)
                        .help(engine.running ? L("Quit FORScan first") : "")
                }
            }
            ZStack {
                switch engine.stage {
                case .ready, .live, .running, .busy: overview.transition(.rise())
                default: GuideStage(stage: engine.stage).transition(.rise())
                }
            }
        }
    }

    private func banner<B: View>(_ title: Text, _ detail: Text?, @ViewBuilder button: () -> B) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                title.font(.ui(13, .medium))
                if let detail { detail.font(.ui(12)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            button()
        }
        .panel(12)
    }

    private var overview: some View {
        Columns {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(engine.headline).headline().fadesWhenChanged()
                    if engine.stage == .busy { Wait() }
                }
                VStack(alignment: .leading, spacing: 6) { help }.foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            if engine.stage == .ready, !engine.hasConnected, !hideHowTo { firstTime }
            codes
        } side: {
            facts
        }
    }

    /// What the headline means and what to do about it.
    @ViewBuilder private var help: some View {
        switch engine.stage {
        case .running:
            if !engine.hasConnected {
                Text("Now click Connect at the bottom of the FORScan window").fontWeight(.medium).foregroundStyle(Theme.ink)
            }
            if engine.adapterChanged { Text("Adapter changed. Quit and reopen FORScan to use it").foregroundStyle(Theme.warn) }
            if let port = engine.port {
                if Engine.isWiFi(port) {
                    Text("Wi-Fi adapter: in FORScan's connection settings choose WiFi")
                } else if !Engine.isUSB(port), !engine.portHeld {
                    Text("Bluetooth adapter: in FORScan's connection settings choose Auto, not Bluetooth")
                }
            }
            Text("Your Mac stays awake while FORScan is open. Keep the lid open")
        case .busy:
            Text("The first start takes about 30 seconds")
        default:
            if engine.adapter?.lowBattery == true {
                Text("Car battery is low. Put a charger on before you change any settings").foregroundStyle(Theme.warn)
            } else if engine.carBackups == 0 {
                Text("No backup of your car's settings yet. Save one before you change anything")
            } else {
                Text("Check the engine codes here, or open FORScan for everything else")
            }
        }
    }

    private var firstTime: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("How to connect").font(.ui(13, .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { withAnimation(.plugd) { hideHowTo = true } } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).frame(width: 24, height: 24)
                }
                .buttonStyle(RowButtonStyle(quiet: Theme.dim)).accessibilityLabel("Hide").padding(-4)
            }
            Steps(steps: ["Click Open FORScan above", "In the FORScan window, click Connect at the bottom", "If FORScan asks about demo mode, click Yes"])
        }
        .panel()
    }

    // MARK: Engine codes, in short

    private var codes: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Engine codes").font(.ui(13, .semibold)).accessibilityAddTraits(.isHeader)
                if let at = engine.codesCheckedAt, engine.codes != .checking { CheckedAgo(at: at) }
                Spacer(minLength: 8)
                Button(LocalizedStringKey(engine.codes == .checking ? "Checking…" : engine.codes == nil ? "Check" : "Check Again")) { Task { await engine.checkCodes() } }
                    .disabled(!engine.canUseAdapter)
            }
            .padding(.bottom, 10)
            Line()
            switch engine.codes {
            case .ok(let stored, let pending):
                let found = CodeRow.found(stored, pending)
                if found.isEmpty {
                    Label("No codes", systemImage: "checkmark").foregroundStyle(Theme.good).frame(height: 44)
                } else {
                    ForEach(Array(found.prefix(3).enumerated()), id: \.element.code) { i, f in
                        Button { page = .codes } label: { CodeRow(code: f.code, stored: f.stored).padding(.vertical, 10).padding(.horizontal, 8) }
                            .buttonStyle(RowButtonStyle()).padding(.horizontal, -8).transition(.rise(after: i))
                        Line()
                    }
                    Button { page = .codes } label: { Text(found.count > 3 ? String(format: L("All %lld codes"), found.count) : L("Saved readings and details")) }
                        .buttonStyle(TextButtonStyle()).padding(.top, 12)
                }
            case .checking:
                HStack(spacing: 10) { Wait(); Text("Talking to the car…").foregroundStyle(Theme.soft) }.frame(height: 44)
            case .failed(let message):
                Text(LocalizedStringKey(message)).foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
            case nil:
                Text(LocalizedStringKey(engine.running ? "FORScan is open. Quit it to read codes" : "Reads the engine's stored and pending codes in a few seconds, with the ignition on"))
                    .foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
            }
        }
    }

    // MARK: Your car

    private var facts: some View {
        Card(title: "Your car") {
            if let volts = engine.adapter?.volts, engine.adapter?.inCar == true {
                Fact(title: "Battery", value: "\u{2066}\(volts)\u{2069}", warn: engine.adapter?.lowBattery == true,
                     help: "Voltage at the OBD port. Click to read it again") { Task { await engine.probeAdapter() } }
                    .disabled(!engine.canUseAdapter)
                Line()
            }
            Fact(title: "Backups", value: engine.carBackups == 0 ? L("None yet") : "\(engine.carBackups)", warn: engine.carBackups == 0) { page = .files }
            if let license = engine.licenseText {
                Line()
                Fact(title: "License", value: license.text, warn: license.warn) { page = .guide }
            }
            if let tail = engine.car.vinTail {
                Line()
                Fact(title: "VIN", value: "\u{2066}…\(tail)\u{2069}")
            }
        }
    }
}

extension Engine {
    var licenseText: (text: String, warn: Bool)? {
        guard let l = license else { return nil }
        guard let date = l.expires, let days = l.daysLeft else { return (L("Standard"), false) }
        return days < 0 ? (L("Expired"), true) : (String(format: L("Until %@"), date.formatted(.dateTime.day().month())), days <= 14)
    }
}

/// One line in a card: a name and its value. With an action the whole line can be clicked.
struct Fact: View {
    let title: String
    let value: String
    var warn = false
    var help = ""
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { line }.buttonStyle(RowButtonStyle()).padding(.horizontal, -8).help(LocalizedStringKey(help))
        } else {
            line.padding(.horizontal, -8).accessibilityElement(children: .combine)
        }
    }

    private var line: some View {
        HStack(spacing: 8) {
            Text(LocalizedStringKey(title)).foregroundStyle(Theme.soft)
            Spacer(minLength: 8)
            Text(verbatim: value).font(.ui(13, .medium).monospacedDigit()).foregroundStyle(warn ? Theme.warn : Theme.ink).fadesWhenChanged()
            if action != nil {
                Image(systemName: help.isEmpty ? "chevron.forward" : "arrow.clockwise").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.dim).frame(width: 10)
            }
        }
        .lineLimit(1).padding(.horizontal, 8).frame(height: 36)
    }
}

/// "5 min ago". The time counts by itself, so it goes between the words: "5 min ago", "hace 5 min".
struct CheckedAgo: View {
    let at: Date

    var body: some View {
        let words = L("%@ ago").components(separatedBy: "%@")
        (Text(verbatim: words[0]) + Text(at, style: .relative) + Text(verbatim: words.last ?? "")).foregroundStyle(Theme.dim).lineLimit(1)
            .environment(\.locale, OS.westernDigits)
    }
}

/// While something is missing: the port in the car, and the steps that get the car connected.
struct GuideStage: View {
    @EnvironmentObject var engine: Engine
    let stage: Engine.Stage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Port(lit: stage == .ignition ? Port.power : []).scaleEffect(0.82).frame(width: 361, height: 166).frame(maxWidth: .infinity)
            Text("Green pins have power").font(.ui(12)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity)
                .opacity(stage == .ignition ? 1 : 0).accessibilityHidden(stage != .ignition).padding(.top, 10)
            HStack(spacing: 10) {
                Text(engine.headline).headline()
                if stage == .checking { Wait() }
            }
            .padding(.top, 12)
            if let detail { detail.foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
            if !steps.isEmpty { NumberedSteps(steps: steps).padding(.top, 16) }
            HStack(spacing: 14) { actions }.padding(.top, steps.isEmpty ? 18 : 6)
        }
        .frame(maxWidth: 440).frame(maxWidth: .infinity)
    }

    private var detail: Text? {
        switch stage {
        case .unplugged: Text("Plugd sees it by itself. Nothing happens? Try another cable or USB port")
        case .wifi: Text("Join your adapter's Wi-Fi network, with the adapter in the car and the ignition on")
        case .driver: Text("Your Mac needs a small free program, called a driver, to use this adapter (\(engine.driverMissing ?? "") chip). Install it, then unplug the adapter and plug it in again")
        case .paired: Text("Plug the adapter into the car first. Plugd then checks that it answers")
        case .bench: Text("The adapter works, but it gets no power from the car. The socket is under the dashboard, on the driver's side")
        case .ignition: Text("The adapter has power, but the car did not answer")
        default: nil
        }
    }

    private var steps: [NumberedSteps.Step] {
        switch stage {
        case .unplugged:
            [.init("Find this port in your car", "It is under the dashboard, on the driver's side"),
             .init("Push the adapter in, then connect it to your Mac", "Use its USB cable, or pair it in System Settings > Bluetooth"),
             .init("Turn the ignition on", "Press Start without the brake, or turn the key to ON")]
        case .silent:
            [.init("Plug it into the car and turn the ignition on. Its light should come on"),
             .init(engine.bluetoothWaiting ? "Turn Bluetooth off and on, then click Connect within a minute"
                : "Click Connect. Still nothing? Unplug the adapter from the car and the Mac, wait 10 seconds and plug it back in")]
        case .ignition:
            [.init("Press Start without the brake", "With a key, turn it to ON. The dashboard lights come on, and the engine can stay off"),
             .init("Look at the adapter", "If it has an HS/MS switch, set it to HS")]
        default: []
        }
    }

    @ViewBuilder private var actions: some View {
        switch stage {
        case .paired, .silent:
            Button("Connect") { Task { await engine.probeAdapter() } }.buttonStyle(BrandButtonStyle(large: true)).disabled(!engine.canUseAdapter)
            if engine.bluetoothWaiting { Link("More fixes", destination: Links.bluetoothHelp).buttonStyle(TextButtonStyle()) }
        case .bench:
            Button("Check Again") { Task { await engine.probeAdapter() } }.buttonStyle(BrandButtonStyle(large: true)).disabled(!engine.canUseAdapter)
        case .ignition:
            Button("Check Again") { Task { await engine.checkCodes() } }.buttonStyle(BrandButtonStyle(large: true)).disabled(!engine.canUseAdapter)
        case .driver:
            if let chip = engine.driverMissing, let url = Engine.driverURL(chip) {
                Button("Get the \(chip) Driver") { NSWorkspace.shared.open(url) }.buttonStyle(BrandButtonStyle(large: true))
            }
        case .unplugged:
            // No adapter by name or by hardware: let the person pick the port that is theirs.
            if engine.otherPorts.isEmpty {
                Link("Which adapter do I need?", destination: Links.adapters).buttonStyle(TextButtonStyle())
            } else {
                Menu("Is your adapter in this list?") {
                    ForEach(engine.otherPorts, id: \.self) { name in
                        Button(String(name.dropFirst(3))) {
                            UserDefaults.standard.set(name, forKey: "adapterPort")
                            Task { await engine.pollNow() }
                        }
                    }
                }
                .fixedSize()
            }
        default: EmptyView()
        }
        if [.silent, .bench, .ignition, .wifi].contains(stage) {
            Button("Report a Problem…") { engine.prompt = .report("") }.buttonStyle(TextButtonStyle())
        }
    }
}

/// Steps with thin lines between them: what to do, and under it how.
struct NumberedSteps: View {
    struct Step { let title: String, detail: String?; init(_ title: String, _ detail: String? = nil) { (self.title, self.detail) = (title, detail) } }
    let steps: [Step]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                Line()
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(verbatim: "\(i + 1)").font(.ui(13).monospacedDigit()).foregroundStyle(Theme.dim).frame(width: 26, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LocalizedStringKey(step.title)).font(.ui(13, step.detail == nil ? .regular : .medium))
                        if let d = step.detail { Text(LocalizedStringKey(d)).foregroundStyle(Theme.soft) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 11)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
