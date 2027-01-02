import Darwin
import Foundation

/// Talks to an ELM327 adapter over its serial port. Only used while FORScan is closed.
struct ELM {
    struct Info: Sendable, Equatable {
        var version: String
        var volts: String?
        /// "OBDLink EX", when the adapter says it.
        var name: String?
        /// Some copies of the ELM327 chip report 28 V in a 12 V car. A wrong number is worse than none.
        static func real(_ volts: String?) -> String? { volts.flatMap { Info(version: "", volts: $0).voltage.map { $0 <= 18 } ?? false ? $0 : nil } }
        /// Under 12.4 V, the usual line for "charge the battery before changing settings".
        var lowBattery: Bool { voltage.map { $0 < 12.4 } ?? false }
        /// A USB adapter also answers on the Mac's own power: under 7 V it isn't in the car. No reading counts as in the car.
        var inCar: Bool { voltage.map { $0 >= 7 } ?? true }
        private var voltage: Double? {
            volts.flatMap { Double($0.replacingOccurrences(of: "V", with: "").trimmingCharacters(in: .whitespaces)) }
        }
    }

    enum Codes: Sendable, Equatable {
        case checking
        case ok(stored: [String], pending: [String])
        case failed(String)
    }

    /// What the engine was doing when a stored code was set (mode 02, frame 0), by mode-01 PID.
    struct Freeze: Sendable, Equatable {
        var code: String
        var values: [UInt8: Double]
    }

    /// The car's emission self-checks (mode 01 PID 01): which ones it has, and which have finished since the last clear.
    struct Readiness: Sendable, Equatable {
        var light: Bool
        var done: [String]
        var waiting: [String]

        /// `b` is the four data bytes A B C D. A check counts when its "supported" bit is set; a set "incomplete" bit means waiting.
        init?(_ b: [UInt8]) {
            guard b.count >= 4 else { return nil }
            light = b[0] & 0x80 != 0
            let diesel = b[1] & 0x08 != 0
            let late = diesel
                ? ["NMHC catalyst", "NOx treatment", nil, "Boost pressure", nil, "Exhaust gas sensor", "Particulate filter", "EGR / VVT"]
                : ["Catalyst", "Heated catalyst", "Evaporative system", "Secondary air", nil, "Oxygen sensor", "Oxygen sensor heater", "EGR / VVT"]
            var checks: [(String, Bool)] = []
            for (i, name) in ["Misfire", "Fuel system", "Components"].enumerated() where b[1] & (1 << UInt8(i)) != 0 {
                checks.append((name, b[1] & (0x10 << UInt8(i)) == 0))
            }
            for (i, name) in late.enumerated() where b[2] & (1 << UInt8(i)) != 0 {
                if let name { checks.append((name, b[3] & (1 << UInt8(i)) == 0)) }
            }
            // A module with no self-checks (a gearbox) says nothing about an inspection.
            guard !checks.isEmpty else { return nil }
            done = checks.filter { $0.1 }.map { $0.0 }
            waiting = checks.filter { !$0.1 }.map { $0.0 }
        }

        /// Several modules can answer "0101". The engine has the most self-checks, so the longest list wins.
        static func best(_ text: String) -> Readiness? {
            text.elmLines.compactMap { line -> Readiness? in
                let b = ELM.hex(line) ?? []
                return b.count >= 6 && b.starts(with: [0x41, 0x01]) ? Readiness(Array(b.dropFirst(2))) : nil
            }.max { $0.done.count + $0.waiting.count < $1.done.count + $1.waiting.count }
        }
    }

    let fd: Int32
    /// The one connection to a Bluetooth adapter: it stays open when this check is done.
    var kept = false

    /// The speeds ELM327 adapters ship with: most clones 38400, some 115200 or 230400, the original chip 9600.
    /// The last two are speeds FORScan looks for too; Wine can't use them on a Mac, so those adapters go through Relay.
    static let bauds = [38400, 115200, 9600, 230400, 2_000_000, 500_000]
    /// The fastest speed Wine accepts on macOS.
    static let wineMax = 230400
    /// The speed the adapter at `path` answered at, once it has.
    static func speed(_ path: String) -> Int? { memo[path] }

    /// The speed that worked last time on each port, tried first so a slow guess isn't repeated.
    private final class Memo: @unchecked Sendable {
        private let lock = NSLock()
        private var bauds: [String: Int] = [:]
        subscript(path: String) -> Int? {
            get { lock.lock(); defer { lock.unlock() }; return bauds[path] }
            set { lock.lock(); defer { lock.unlock() }; bauds[path] = newValue }
        }
    }
    private static let memo = Memo()

    /// Why the last open() gave up, for Plugd's log: "no answer" and "port did not open" need different fixes.
    private final class Reason: @unchecked Sendable {
        private let lock = NSLock()
        private var text = ""
        var value: String {
            get { lock.lock(); defer { lock.unlock() }; return text }
            set { lock.lock(); defer { lock.unlock() }; text = newValue }
        }
    }
    private static let reason = Reason()
    static var failure: String { reason.value }

    /// The last read or write error: a dropped link and a silent adapter both give no bytes, but need different fixes.
    private static let link = Reason()

    private static func noteReply(_ reply: String) {
        reason.value = reply.isEmpty ? "port opened, no reply" + (link.value.isEmpty ? "" : ", \(link.value)") : "unexpected reply: \(reply.prefix(60).debugDescription)"
    }

    /// Asks a Bluetooth adapter who it is until it answers. Opening the port only starts the wireless link, and
    /// an adapter that was asleep needs seconds to wake: what is sent before that is lost, so ask again on the same link.
    func answers(within seconds: TimeInterval, each: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        var last = ""
        Self.link.value = ""
        repeat {
            let reply = send("ATI", timeout: each)
            if reply.contains("ELM") { return true }
            if !reply.isEmpty { last = reply }
            Thread.sleep(forTimeInterval: 0.2)   // a dropped link answers at once: don't spin
        } while Date() < end
        Self.noteReply(last)
        return false
    }

    /// An adapter that ignores the first two questions must still be found, and a silent one must be given up on.
    static func wakeSelfTest() -> [String] {
        var fails: [String] = []
        for deaf in [2, Int.max] {
            var fds: [Int32] = [0, 0]
            guard socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0 else { return ["socketpair"] }
            let far = fds[1]
            _ = fcntl(fds[0], F_SETFL, O_NONBLOCK)
            let done = DispatchSemaphore(value: 0)
            Thread.detachNewThread {
                var buf = [UInt8](repeating: 0, count: 64), asked = 0
                while read(far, &buf, 64) > 0 {
                    asked += 1
                    if asked > deaf { _ = "ELM327 v2.2\r\r>".withCString { write(far, $0, strlen($0)) } }
                }
                Darwin.close(far)
                done.signal()
            }
            let found = ELM(fd: fds[0]).answers(within: 1.5, each: 0.15)
            Darwin.close(fds[0])
            done.wait()
            if found != (deaf == 2) { fails.append("wake: adapter deaf to \(deaf) questions, found \(found)") }
        }
        if failure != "port opened, no reply" { fails.append("wake reason \(failure)") }
        // The other end hangs up: the log must say so. (A real port has no SIGPIPE; the test's socket does.)
        var gone: [Int32] = [0, 0], on: Int32 = 1
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &gone) == 0 else { return fails + ["socketpair"] }
        setsockopt(gone[0], SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        Darwin.close(gone[1])
        if ELM(fd: gone[0]).answers(within: 0.3, each: 0.1) || failure != "port opened, no reply, link dropped" { fails.append("dropped link reason: \(failure)") }
        Darwin.close(gone[0])
        // A silent timeout after a dropped link must not keep the stale "link dropped" reason.
        var quiet: [Int32] = [0, 0]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &quiet) == 0 else { return fails + ["socketpair"] }
        _ = fcntl(quiet[0], F_SETFL, O_NONBLOCK)
        if ELM(fd: quiet[0]).answers(within: 0.15, each: 0.1) || failure != "port opened, no reply" { fails.append("stale link reason: \(failure)") }
        Darwin.close(quiet[0]); Darwin.close(quiet[1])
        return fails
    }

    /// The speeds to try, the remembered one first.
    static func baudOrder(remembered: Int?) -> [Int] {
        guard let r = remembered, bauds.contains(r) else { return bauds }
        return [r] + bauds.filter { $0 != r }
    }

    // MARK: Wi-Fi adapters

    /// "192.168.0.10:35000", with or without "tcp:" in front. No port means 35000, what Wi-Fi ELM327 adapters use.
    static func tcpAddress(_ text: String) -> (host: String, port: UInt16)? {
        // A Chinese or Japanese keyboard types "：" and "。" and wide digits.
        let t = (text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text).replacingOccurrences(of: "｡", with: ".").trimmingCharacters(in: .whitespaces)
        let parts = (t.hasPrefix("tcp:") ? String(t.dropFirst(4)) : t).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2, let port = parts.count == 2 ? UInt16(parts[1]) : 35000, port > 0 else { return nil }
        var a = in_addr()
        guard inet_pton(AF_INET, String(parts[0]), &a) == 1 else { return nil }
        return (String(parts[0]), port)
    }

    /// A connected socket to a Wi-Fi adapter, or -1. Gives up after `timeout` instead of hanging on a wrong address.
    static func connectTCP(_ host: String, _ port: UInt16, timeout: TimeInterval) -> Int32 {
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &addr.sin_addr) == 1 else { return -1 }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return -1 }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        let r = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        if r == 0 { return fd }
        guard errno == EINPROGRESS else { Darwin.close(fd); return -1 }
        var p = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        var err: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        guard Darwin.poll(&p, 1, Int32(timeout * 1000)) > 0,
              getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &len) == 0, err == 0 else { Darwin.close(fd); return -1 }
        return fd
    }

    /// Something is listening at the adapter's address. Used to tell "on the adapter's Wi-Fi" from "not".
    static func reachable(_ address: String, timeout: TimeInterval = 0.5) -> Bool {
        guard let a = tcpAddress(address) else { return false }
        let fd = connectTCP(a.host, a.port, timeout: timeout)
        if fd >= 0 { Darwin.close(fd) }
        return fd >= 0
    }

    static func wifiSelfTest() -> [String] {
        var fails: [String] = []
        if tcpAddress("192.168.0.10:35000")?.port != 35000 || tcpAddress("tcp:10.0.0.5:23")?.host != "10.0.0.5" { fails.append("tcpAddress") }
        if tcpAddress(" 192.168.0.10 ")?.port != 35000 { fails.append("tcpAddress default port") }
        for bad in ["", "adapter.local:35000", "192.168.0.10:0", "192.168.0.10:x", "1.2.3.4:5:6"] where tcpAddress(bad) != nil { fails.append("tcpAddress accepted \(bad)") }
        if reachable("127.0.0.1:1", timeout: 0.3) { fails.append("reachable on a closed port") }
        return fails
    }

    /// A serial port opened raw at one speed. Returns the file descriptor, -1 when macOS will not open the port,
    /// or -2 when the port can't do that speed.
    static func openSerial(_ path: String, baud: Int) -> Int32 {
        let fd = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { return fd }
        var t = termios()
        tcgetattr(fd, &t)
        cfmakeraw(&t)
        cfsetspeed(&t, speed_t(min(baud, wineMax)))
        t.c_cflag |= tcflag_t(CLOCAL | CREAD)
        tcsetattr(fd, TCSANOW, &t)
        if baud > wineMax {
            // termios stops at 230400 on macOS; IOSSIOSPEED sets any speed. A test pty has no such call but takes the number.
            var speed = speed_t(baud)
            let IOSSIOSPEED: UInt = 0x8008_5402
            if ioctl(fd, IOSSIOSPEED, &speed) != 0 {
                cfsetspeed(&t, speed)
                if tcsetattr(fd, TCSANOW, &t) != 0 { Darwin.close(fd); return -2 }
            }
        }
        return fd
    }

    /// The open connection to a Bluetooth adapter, and when the last one was closed.
    private final class Call: @unchecked Sendable {
        let lock = NSLock()
        var path = "", fd: Int32 = -1, closed = Date.distantPast
    }
    private static let call = Call()

    /// The connection to a Bluetooth adapter, and whether the adapter answers on it. macOS often opens a Bluetooth port a second
    /// time and then never delivers a byte (report #129), so Plugd opens it once: every check uses it, and the relay is given it.
    /// shortcut: other programs can't use the adapter while Plugd is open; hang up after some idle time if someone needs that.
    static func bluetooth(_ path: String, wait: TimeInterval = 10) -> (fd: Int32, awake: Bool)? {
        call.lock.lock(); defer { call.lock.unlock() }
        if call.fd >= 0, call.path == path {
            let elm = ELM(fd: call.fd)
            _ = elm.send("AT", timeout: 0.3)
            if elm.answers(within: 4, each: 2) { return (call.fd, true) }
        }
        hangUpNow()   // the adapter was unplugged or the Mac slept: start over
        Thread.sleep(forTimeInterval: max(0, call.closed.addingTimeInterval(5).timeIntervalSinceNow))   // macOS needs a moment to end the old one
        let fd = openSerial(path, baud: 38400)   // a Bluetooth port ignores the speed
        guard fd >= 0 else { reason.value = "port did not open: \(String(cString: strerror(errno)))"; return nil }
        call.path = path; call.fd = fd
        let elm = ELM(fd: fd)
        _ = elm.send("AT", timeout: 0.3)
        return (fd, elm.answers(within: wait, each: 3))
    }

    static func hangUp() { call.lock.lock(); hangUpNow(); call.lock.unlock() }

    private static func hangUpNow() {
        guard call.fd >= 0 else { return }
        Darwin.close(call.fd)
        call.fd = -1; call.closed = Date()
    }

    /// Two checks in a row and the relay share one connection. After it was dropped, the next one is new.
    static func bluetoothSelfTest() -> [String] {
        var fails: [String] = [], m: Int32 = 0, s: Int32 = 0
        guard openpty(&m, &s, nil, nil, nil) == 0, let name = ttyname(s) else { return ["bluetooth openpty"] }
        let path = String(cString: name), master = m
        setenv("PLUGD_BLUETOOTH", path, 1); defer { unsetenv("PLUGD_BLUETOOTH") }
        var t = termios(); tcgetattr(s, &t); cfmakeraw(&t); tcsetattr(s, TCSANOW, &t)
        Thread.detachNewThread {
            var buf = [UInt8](repeating: 0, count: 64)
            while read(master, &buf, 64) > 0 { _ = "ELM327 v1.5\r\r>".withCString { write(master, $0, strlen($0)) } }
        }
        let first = open(path); first?.close()
        let again = bluetooth(path)
        if first == nil || again?.awake != true || again?.fd != first?.fd { fails.append("bluetooth: a second connection was made") }
        if let fd = first?.fd, fcntl(fd, F_GETFD) < 0 { fails.append("bluetooth: closed after a check") }
        hangUp()
        if let fd = first?.fd, fcntl(fd, F_GETFD) >= 0 { fails.append("bluetooth: still open after hanging up") }
        call.closed = .distantPast   // the wait before the next one is not for the test
        Darwin.close(s); Darwin.close(m)
        return fails
    }

    /// Opens the port and resets the adapter. Finds the adapter's speed with a quick "ATI" at each one.
    /// A "tcp:host:port" path is a Wi-Fi adapter: a socket, with no speed to find.
    static func open(_ path: String) -> ELM? {
        if path.hasPrefix("tcp:") {
            guard let a = tcpAddress(path) else { return nil }
            let fd = connectTCP(a.host, a.port, timeout: 3)
            reason.value = fd < 0 ? "could not connect" : "connected, no ELM reply"
            guard fd >= 0 else { return nil }
            let elm = ELM(fd: fd)
            _ = elm.send("AT", timeout: 0.3)
            if elm.send("ATZ", timeout: 3).contains("ELM") {
                _ = elm.send("ATE0")
                return elm
            }
            Darwin.close(fd)
            return nil
        }
        // Two tries, each with time to wake.
        if Engine.isBluetooth(path) {
            for attempt in 1...2 {
                guard let (fd, awake) = bluetooth(path, wait: attempt == 1 ? 10 : 5) else { continue }
                if awake {
                    let elm = ELM(fd: fd, kept: true), reset = elm.send("ATZ", timeout: 5)
                    if reset.contains("ELM") {
                        _ = elm.send("ATE0")
                        return elm
                    }
                    noteReply(reset)
                }
                hangUp()
            }
            return nil
        }
        // An adapter another program left at a fast speed goes back to its own speed on reset (ATZ): look for it again, once.
        var speeds = baudOrder(remembered: memo[path]), again = true
        while !speeds.isEmpty {
            let baud = speeds.removeFirst()
            let fd = openSerial(path, baud: baud)
            if fd == -2 { continue }
            guard fd >= 0 else { reason.value = "port did not open: \(String(cString: strerror(errno)))"; return nil }
            let elm = ELM(fd: fd)
            // A bare "AT" first: it ends whatever a try at the wrong speed left in the adapter, and answers "?".
            // Not an empty line: that makes the adapter repeat its last command, which after a clear is "04".
            _ = elm.send("AT", timeout: 0.3)
            if elm.send("ATI", timeout: 1.2).contains("ELM") {
                if elm.send("ATZ", timeout: 3).contains("ELM") {
                    _ = elm.send("ATE0")
                    memo[path] = baud
                    return elm
                }
                if again { again = false; speeds = baudOrder(remembered: nil) }
            }
            Darwin.close(fd)
        }
        reason.value = "port opened, no ELM reply at any speed"
        memo[path] = nil
        return nil
    }

    func close() { if !kept { Darwin.close(fd) } }

    /// Sends one command and returns the reply lines, without the echo, prompt or "SEARCHING...".
    func send(_ cmd: String, timeout: TimeInterval = 2) -> String {
        Self.link.value = ""
        var buf = [UInt8](repeating: 0, count: 256)
        // Throw away anything left from before: tcflush for serial ports, a read loop for Wi-Fi sockets.
        if tcflush(fd, TCIFLUSH) != 0 { while read(fd, &buf, buf.count) > 0 {} }
        let bytes = Array((cmd + "\r").utf8)
        if bytes.withUnsafeBufferPointer({ write(fd, $0.baseAddress, $0.count) }) < 0 { Self.link.value = "write: \(String(cString: strerror(errno)))" }
        var out = [UInt8]()
        let end = Date().addingTimeInterval(timeout)
        while Date() < end, out.last != UInt8(ascii: ">") {
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard Darwin.poll(&p, 1, 50) > 0 else { continue }
            // A Wi-Fi adapter can answer and hang up at once: read what came before giving up.
            if (p.revents & Int16(POLLIN)) == 0, (p.revents & Int16(POLLHUP | POLLERR | POLLNVAL)) != 0 { Self.link.value = "link dropped"; break }
            let n = read(fd, &buf, buf.count)
            if n > 0 { out += buf[0..<n] }
            else if n == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) { Self.link.value = "link dropped"; break }
        }
        return String(decoding: out, as: UTF8.self).elmLines
            .filter { $0 != cmd && $0 != "SEARCHING..." }
            .joined(separator: "\n")
    }

    static func probe(_ path: String) -> Info? {
        guard let e = open(path) else { return nil }
        defer { e.close() }
        let version = e.send("ATI").elmLines.first { $0.contains("ELM") } ?? "ELM327"
        let volts = e.send("ATRV").elmLines.first { $0.hasSuffix("V") }
            .map { $0.dropLast().trimmingCharacters(in: .whitespaces) + " V" }
        // OBDLink and vLinker chips know their own product name; an ELM327 answers "?".
        let name = e.send("STDI", timeout: 1).elmLines.lazy.compactMap(Engine.adapterName).first
        return Info(version: version, volts: Info.real(volts), name: name)
    }

    /// The bytes of one reply line, or nil when any of it is not two hex digits: a cut "7" must not become 07.
    /// A long reply without headers numbers its lines ("0: 49 02 …").
    static func hex<S: StringProtocol>(_ line: S) -> [UInt8]? {
        let words = line.split(separator: " "), t = words.first?.hasSuffix(":") == true ? words.dropFirst() : words[...]
        let b = t.compactMap { $0.count == 2 ? UInt8($0, radix: 16) : nil }
        return b.isEmpty || b.count != t.count ? nil : b
    }

    /// Asks again when the reply came back damaged, as cheap adapters sometimes do. A silent adapter is not asked again.
    func ask(_ cmd: String, timeout: TimeInterval = 2, until good: (String) -> Bool) -> String {
        var reply = ""
        for _ in 0..<3 {
            let start = Date()
            reply = send(cmd, timeout: timeout)
            if good(reply) || Task.isCancelled || reply.isEmpty && Date().timeIntervalSince(start) > timeout * 0.9 { break }
        }
        return reply
    }

    /// Which readings of one block the car has. The adapter's clear "no" is an answer; anything damaged is asked again.
    private func mask(_ base: UInt8, timeout: TimeInterval) -> [UInt8]? {
        Self.joinedMask(ask(String(format: "01%02X", base), timeout: timeout) { r in
            Self.joinedMask(r, pid: base) != nil || r.contains("UNABLE TO CONNECT") || r.contains("NO DATA")
        }, pid: base)
    }

    /// Finds the car. The first request makes the adapter search for the car's protocol; that can take 10 s.
    private func connect() -> [UInt8]? {
        _ = send("ATSP0")
        _ = send("ATS1")   // spaces between the bytes, which some copies leave out
        return mask(0, timeout: 15)
    }

    /// The protocol connect() found is a CAN one.
    private func isCAN() -> Bool {
        let proto = ask("ATDPN") { $0.range(of: "^A?[0-9A-C]$", options: .regularExpression) != nil }.elmLines.first ?? ""
        return "6789ABC".contains(proto.uppercased().last ?? "0")
    }

    /// Reads stored (mode 03) and pending (mode 07) OBD-II codes. Only emission-related modules answer these.
    /// With a stored code, also reads its freeze frame. Always reads the self-checks.
    static func readCodes(_ path: String) -> (codes: Codes, freeze: Freeze?, readiness: Readiness?, permanent: [String], vin: String?) {
        guard let e = open(path) else { return (.failed("The adapter did not answer. Unplug it and plug it back in"), nil, nil, [], nil) }
        defer { e.close() }
        guard e.connect() != nil else { return (.failed(noCar), nil, nil, [], nil) }
        let can = e.isCAN()
        _ = e.send(can ? "ATH1" : "ATH0")
        let storedRaw = e.ask("03", timeout: 5) { DTC.whole($0, mode: 0x43, can: can) || $0.elmLines.allSatisfy(DTC.rejected) && !$0.isEmpty }
        let pendingRaw = e.ask("07", timeout: 5) { DTC.whole($0, mode: 0x47, can: can) || $0.elmLines.allSatisfy(DTC.rejected) && !$0.isEmpty }
        // Cars since about 2010 also keep codes that clearing does not remove. Older ones don't know the question.
        let keptRaw = can ? e.ask("0A", timeout: 3) { DTC.whole($0, mode: 0x4A, can: can) || $0.elmLines.allSatisfy(DTC.rejected) && !$0.isEmpty } : ""
        _ = e.send("ATH0")
        if let err = DTC.errorMessage(storedRaw) { return (.failed(err), nil, nil, [], nil) }
        // Part of a long reply never arrived: showing the codes that did would hide the others.
        if can, DTC.cutShort(storedRaw) { return (.failed("The adapter cut the reply short. Try again"), nil, nil, [], nil) }
        let stored = DTC.parse(storedRaw, mode: 0x43, can: can)
        // "No codes" needs a reply that says so. Damaged three times over is not one.
        if stored.isEmpty, !DTC.answered(storedRaw, mode: 0x43, can: can) { return (.failed("The adapter cut the reply short. Try again"), nil, nil, [], nil) }
        // A car that rejects the pending request still has its stored codes: show those, with no pending ones.
        let pending = DTC.errorMessage(pendingRaw) == nil && !(can && DTC.cutShort(pendingRaw)) ? DTC.parse(pendingRaw, mode: 0x47, can: can) : []
        let kept = can && DTC.errorMessage(keptRaw) == nil && !DTC.cutShort(keptRaw) ? DTC.parse(keptRaw, mode: 0x4A, can: can).filter { !(stored + pending).contains($0) } : []
        let ready = e.ask("0101", timeout: 3) { Readiness.best($0) != nil || $0.contains("NO DATA") || $0.contains("7F") || Self.mode01Data($0, pid: 1)?.count == 4 }
        return (.ok(stored: stored, pending: pending), stored.isEmpty ? nil : e.freezeFrame(), Readiness.best(ready), kept, e.vin())
    }

    /// Clears the engine's stored codes and freeze frame (mode 04). Returns what went wrong, or nil.
    static func clearCodes(_ path: String) -> String? {
        guard let e = open(path) else { return "The adapter did not answer. Unplug it and plug it back in" }
        defer { e.close() }
        guard e.connect() != nil else { return noCar }
        let done = { (r: String) in r.elmLines.contains { $0.split(separator: " ").contains("44") } }
        let cleared = done(e.ask("04", timeout: 5) { done($0) || $0.contains("7F") || $0.contains("NO DATA") })   // clearing twice does no harm
        return cleared ? nil : "The car did not clear the codes. Stop the engine, leave the ignition on, and try again"
    }

    /// Asks for each Dashboard reading in freeze frame 0; unsupported ones answer NO DATA. Headers must be off.
    func freezeFrame() -> Freeze? {
        guard let dtc = Self.data(send("020200"), after: [0x42, 0x02, 0x00]), dtc.count >= 2, dtc[0] | dtc[1] != 0 else { return nil }
        var values: [UInt8: Double] = [:]
        for pid in Self.pids {
            if let b = Self.data(send(String(format: "02%02X00", pid.id)), after: [0x42, pid.id, 0x00]), b.count >= pid.bytes {
                values[pid.id] = pid.value(b.map(Double.init))
            }
        }
        return values.isEmpty ? nil : Freeze(code: DTC.name(dtc[0], dtc[1]), values: values)
    }
}

enum DTC {
    /// Non-nil when the adapter returned a bus/transport error or empty timeout instead of valid OBD-II data.
    static func errorMessage(_ text: String) -> String? {
        let lines = text.elmLines
        if lines.isEmpty { return "No answer from the car while reading codes. Check the connection and try again" }
        let upper = lines.map { $0.uppercased() }
        if upper.contains(where: { $0 == "NO DATA" }) { return nil }
        let markers = ["CAN ERROR", "BUS ERROR", "BUS INIT", "FB ERROR", "DATA ERROR", "UNABLE TO CONNECT", "STOPPED",
                       "BUFFER FULL", "LV RESET", "ACT ALERT", "LP ALERT", "ERROR", "?"]
        if upper.contains(where: { line in markers.contains { line == $0 || line.contains($0) } }) {
            return "The adapter reported a bus error while reading codes. Check the ignition and adapter switch, then try again"
        }
        // UDS negative response (7F <service> <nrc>) with no positive data.
        if upper.allSatisfy(rejected) {
            return "The car rejected the code request. Leave the ignition on and try again"
        }
        return nil
    }

    /// True when a CAN first frame ("7E8 10 0A …") promised more bytes than its "21", "22" … frames brought.
    /// Also when one module's line is damaged: the others may say "no codes" while this one had some.
    static func cutShort(_ text: String) -> Bool {
        var want: [String: Int] = [:], have: [String: Int] = [:]
        for line in text.elmLines {
            guard let (module, body) = frame(line) else { continue }
            guard let b = ELM.hex(body.joined(separator: " ")), b.count > 1 else { return true }
            switch b[0] >> 4 {
            case 0: if b.count <= Int(b[0]) { return true }
            case 1: want[module] = Int(b[0] & 0x0F) << 8 | Int(b[1]); have[module] = b.count - 2
            case 2: have[module, default: 0] += b.count - 1
            default: break
            }
        }
        return want.contains { have[$0.key, default: 0] < $0.value }
    }

    /// Which module sent a CAN line, and the rest of it: "7E8 …" (11-bit id) or "18 DA F1 10 …" (29-bit id, many Hondas and Volvos).
    static func frame(_ line: String) -> (module: String, body: ArraySlice<Substring>)? {
        let t = line.split(separator: " ")
        if t.count > 1, t[0].count == 3, UInt16(t[0], radix: 16) != nil { return (String(t[0]), t.dropFirst()) }
        if t.count > 4, t[0].count == 2, t[0].hasPrefix("1"), t[..<4].allSatisfy({ UInt8($0, radix: 16) != nil }) { return (t[..<4].joined(), t.dropFirst(4)) }
        return nil
    }

    /// Every module's part of the reply arrived in full. An adapter's plain "NO DATA" counts: older cars say it when there are no codes.
    static func whole(_ text: String, mode: UInt8, can: Bool) -> Bool {
        if text.elmLines.contains("NO DATA") { return true }
        guard answered(text, mode: mode, can: can), errorMessage(text) == nil else { return false }
        if can {
            // The count byte says how many codes there are; three at most fit in one frame.
            return !cutShort(text) && text.elmLines.allSatisfy { line in
                guard let body = frame(line)?.body, let b = ELM.hex(body.joined(separator: " ")), b.count > 2, b[0] >> 4 == 0, b[1] == mode else { return true }
                return b.count > Int(b[0]) && Int(b[0]) >= 2 + 2 * Int(b[2])
            }
        }
        return text.elmLines.allSatisfy { line in ELM.hex(line).map { $0.first != mode || $0.count == 7 } ?? false }
    }

    /// At least one module answered this request with a line that can be read.
    static func answered(_ text: String, mode: UInt8, can: Bool) -> Bool {
        text.elmLines.contains { line in
            if line == "NO DATA" { return true }
            if !can { return ELM.hex(line)?.first == mode && ELM.hex(line)!.count > 1 }
            let t = line.split(separator: " "), body = t.first?.count == 3 ? t.dropFirst() : t.dropFirst(4)
            guard let b = ELM.hex(body.joined(separator: " ")), b.count > 2 else { return false }
            return b[0] >> 4 == 0 ? b[1] == mode && b.count > Int(b[0]) : b[0] >> 4 == 1 && b[2] == mode
        }
    }

    /// True for "7F 03 <reason>" or "7F 07 <reason>", with or without a header in front.
    /// A code that ends in 7F (P207F is "43 01 20 7F") is not a rejection: there "43" or "47" comes first.
    static func rejected(_ line: String) -> Bool {
        let t = line.split(separator: " ")
        guard let i = t.firstIndex(of: "7F"), i + 1 < t.count, ["03", "07", "0A"].contains(t[i + 1]) else { return false }
        return !t[..<i].contains { ["43", "47", "4A"].contains($0) }
    }

    /// Turns an ELM327 reply into codes like "P0133".
    /// CAN replies come with headers on, so frames from several modules and multi-frame replies can be put back together.
    static func parse(_ text: String, mode: UInt8, can: Bool) -> [String] {
        var payloads: [[UInt8]] = []
        if can {
            var frames: [String: (len: Int, data: [UInt8])] = [:]
            var order: [String] = []
            for line in text.elmLines {
                var tok = line.split(separator: " ").map(String.init)
                let header: String
                if tok.first?.count == 3 { header = tok.removeFirst() }           // 11-bit id, e.g. 7E8
                else if tok.count > 5 { header = tok[0..<4].joined(); tok.removeFirst(4) }  // 29-bit id, e.g. 18 DA F1 10
                else { continue }
                let b = tok.compactMap { $0.count == 2 ? UInt8($0, radix: 16) : nil }
                guard b.count == tok.count, let pci = b.first else { continue }
                switch pci >> 4 {
                case 0:
                    frames[header] = (Int(pci & 0x0F), Array(b.dropFirst()))
                    if !order.contains(header) { order.append(header) }
                case 1 where b.count > 1:
                    frames[header] = ((Int(pci & 0x0F) << 8) | Int(b[1]), Array(b.dropFirst(2)))
                    if !order.contains(header) { order.append(header) }
                case 2: frames[header]?.data += b.dropFirst()
                default: break
                }
            }
            // On CAN the mode byte is followed by a count byte.
            payloads = order.compactMap { h in frames[h].map { Array($0.data.prefix($0.len)) } }
                .filter { $0.first == mode }.map { Array($0.dropFirst(2)) }
        } else {
            for line in text.elmLines {
                let b = ELM.hex(line) ?? []
                if b.first == mode { payloads.append(Array(b.dropFirst())) }
            }
        }
        var codes: [String] = []
        for p in payloads {
            for i in stride(from: 0, to: p.count - 1, by: 2) where p[i] != 0 || p[i + 1] != 0 {
                let c = name(p[i], p[i + 1])
                if !codes.contains(c) { codes.append(c) }
            }
        }
        return codes
    }

    static func name(_ a: UInt8, _ b: UInt8) -> String {
        ["P", "C", "B", "U"][Int(a >> 6)] + String(format: "%d%X%02X", (a >> 4) & 3, a & 0x0F, b)
    }

    static func system(_ code: String) -> String {
        ["P": "Engine and transmission", "C": "Chassis", "B": "Body", "U": "Network"][String(code.prefix(1))] ?? ""
    }

    /// Returns the cases that failed (empty when all pass). Run with --self-test.
    static func selfTest() -> [String] {
        let cases: [(String, Bool, [String])] = [
            ("7E8 06 43 02 01 33 02 44", true, ["P0133", "P0244"]),
            ("7E8 10 0A 43 04 01 33 02 44\n7E8 21 C1 23 D4 56 00 00 00", true, ["P0133", "P0244", "U0123", "U1456"]),
            ("7E8 04 43 01 01 33\n7E9 04 43 01 07 00", true, ["P0133", "P0700"]),
            ("7E8 02 43 00", true, []),
            ("18 DA F1 10 04 43 01 01 33", true, ["P0133"]),
            ("NO DATA", true, []),
            ("43 01 33 00 00 00 00", false, ["P0133"]),
            ("43 01 33 81 22 00 00\n43 C1 23 00 00 00 00", false, ["P0133", "B0122", "U0123"]),
        ]
        var fails = cases.compactMap { text, can, want -> String? in
            let got = parse(text, mode: 0x43, can: can)
            return got == want ? nil : "parse(\(text.debugDescription)) = \(got), want \(want)"
        }
        if errorMessage("CAN ERROR") == nil { fails.append("errorMessage missed CAN ERROR") }
        if errorMessage("") == nil { fails.append("errorMessage missed empty timeout") }
        if errorMessage("NO DATA") != nil { fails.append("errorMessage flagged NO DATA") }
        if errorMessage("7E8 03 7F 03 11") == nil || errorMessage("7F 07 11") == nil { fails.append("errorMessage missed a rejection") }
        if errorMessage("7E8 04 43 01 20 7F") != nil { fails.append("errorMessage took P207F for a rejection") }
        if errorMessage("BUFFER FULL") == nil { fails.append("errorMessage missed BUFFER FULL") }
        if !cutShort("7E8 10 0A 43 04 01 33 02 44") { fails.append("cutShort missed a lost second frame") }
        if cutShort("7E8 10 0A 43 04 01 33 02 44\n7E8 21 C1 23 D4 56 00 00 00") { fails.append("cutShort flagged a full reply") }
        if cutShort("7E8 06 43 02 01 33 02 44") { fails.append("cutShort flagged a single frame") }
        for (text, can, isWhole, isAnswer) in [
            ("7E8 04 43 01 01 71 00 00 00", true, true, true), ("7E8 02 43 00", true, true, true), ("7E8 02 43 0", true, false, false), ("7E8 04 43 01 01 7", true, false, false),
            ("7E8 04 43 01 01", true, false, false), ("7E8 04 43 02 01 71", true, false, true), ("7E8 10 0A 43 04 01 33 02 34", true, false, true), ("18 DA F1 10 02 43 00", true, true, true),
            ("NO DATA", true, true, true), ("x\u{1}", true, false, false), ("7E8 02 43 00\nBUFFER FULL", true, false, true),
            ("7E8 02 43 00\n7E9 04 43 01 07 0", true, false, true), ("18 DA F1 10 04 43 01 07", true, false, false), ("18 DA F1 10 02 43 00\n18 DA F1 18 10 0A 43 04 01 33 02 34", true, false, true),
            ("43 00 00 00 00 00 00", false, true, true), ("43 01 71 00 00", false, false, true), ("43 01 7", false, false, false), ("43 00 00 00 00 00 00\n4", false, false, true)] as [(String, Bool, Bool, Bool)]
            where whole(text, mode: 0x43, can: can) != isWhole || answered(text, mode: 0x43, can: can) != isAnswer { fails.append("damaged reply \(text.debugDescription)") }
        if !parse("7E8 04 43 01 01 7", mode: 0x43, can: true).isEmpty { fails.append("a cut reply became a code") }
        if errorMessage("43 7F 03 00 00 00 00") != nil { fails.append("errorMessage took code bytes 7F 03 for a rejection") }
        if parse("7E8 04 43 01 20 7F", mode: 0x43, can: true) != ["P207F"] { fails.append("parse P207F") }
        if ELM.Info.real("28.3 V") != nil || ELM.Info.real("14.4 V") != "14.4 V" || ELM.Info.real("0.2 V") == nil || ELM.Info.real("? V") != nil || ELM.Info.real(nil) != nil { fails.append("impossible voltage") }
        if !ELM.Info(version: "ELM327", volts: "11.8  V").lowBattery { fails.append("lowBattery missed spaced ATRV") }
        if ELM.Info(version: "ELM327", volts: "12.6 V").lowBattery { fails.append("lowBattery flagged 12.6 V") }
        if ELM.Info(version: "ELM327", volts: "13.6 V").lowBattery { fails.append("lowBattery flagged a running engine or charger") }
        if ELM.Info(version: "ELM327", volts: "0.4V").inCar { fails.append("inCar took 0.4 V for a car") }
        if !ELM.Info(version: "ELM327", volts: "9.8V").inCar { fails.append("inCar missed a weak battery") }
        if !ELM.Info(version: "ELM327", volts: nil).inCar { fails.append("inCar without a reading") }
        if ELM.tcpAddress("１９２。168.0.10：35000 ")?.host != "192.168.0.10" { fails.append("address from a Chinese keyboard") }
        if parse("7E8 04 4A 01 04 20", mode: 0x4A, can: true) != ["P0420"] || !rejected("7E8 03 7F 0A 11") { fails.append("permanent codes") }
        if !ELM.Info(version: "ELM327", volts: "12.39 V").lowBattery { fails.append("lowBattery missed just under 12.4 V") }
        return fails
    }
}

extension String {
    var elmLines: [String] {
        replacingOccurrences(of: "\r", with: "\n").split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ">", with: "") }
            .filter { !$0.isEmpty }
    }
}

// MARK: - Live readings (mode 01)

extension ELM {
    /// One standard OBD-II reading and how to turn its data bytes into a number.
    struct PID: Sendable {
        let id: UInt8
        let name: String
        let unit: String
        var bytes = 1
        let value: @Sendable ([Double]) -> Double
        /// How many bytes the standard gives it: some have more than the number here needs.
        var length: Int {
            switch id {
            case 0x14...0x1B, 0x55...0x58: 2
            case 0x24...0x2B, 0x34...0x3B: 4
            case 0x66: 5
            case 0x67: 3
            case 0x68: 7
            default: bytes
            }
        }
    }

    /// The adapter works, but the car stays quiet. My car then shows how to turn the ignition on.
    static let noCar = "No answer from the car. Turn the ignition on and set the adapter switch to HS"

    /// Shown in this order when the car supports them.
    static let pids: [PID] = [
        PID(id: 0x0C, name: "Engine speed", unit: "rpm", bytes: 2) { ($0[0] * 256 + $0[1]) / 4 },
        PID(id: 0x0D, name: "Speed", unit: "km/h") { $0[0] },
        PID(id: 0x05, name: "Coolant", unit: "°C") { $0[0] - 40 },
        PID(id: 0x42, name: "Battery", unit: "V", bytes: 2) { ($0[0] * 256 + $0[1]) / 1000 },
        PID(id: 0x04, name: "Engine load", unit: "%") { $0[0] * 100 / 255 },
        PID(id: 0x11, name: "Throttle", unit: "%") { $0[0] * 100 / 255 },
        PID(id: 0x2F, name: "Fuel level", unit: "%") { $0[0] * 100 / 255 },
        PID(id: 0x5C, name: "Oil temp", unit: "°C") { $0[0] - 40 },
        PID(id: 0x0F, name: "Intake air", unit: "°C") { $0[0] - 40 },
        PID(id: 0x46, name: "Outside air", unit: "°C") { $0[0] - 40 },
        PID(id: 0x0B, name: "Intake pressure", unit: "kPa") { $0[0] },
        PID(id: 0x10, name: "Air flow", unit: "g/s", bytes: 2) { ($0[0] * 256 + $0[1]) / 100 },
        PID(id: 0x5E, name: "Fuel rate", unit: "L/h", bytes: 2) { ($0[0] * 256 + $0[1]) / 20 },
        PID(id: 0x06, name: "Short fuel trim", unit: "%") { ($0[0] - 128) * 100 / 128 },
        PID(id: 0x07, name: "Long fuel trim", unit: "%") { ($0[0] - 128) * 100 / 128 },
        PID(id: 0x1F, name: "Engine running", unit: "min", bytes: 2) { ($0[0] * 256 + $0[1]) / 60 },
        PID(id: 0x31, name: "Since codes cleared", unit: "km", bytes: 2) { $0[0] * 256 + $0[1] },
    ]

    /// Everything else in the standard that is one number. Formulas: en.wikipedia.org/wiki/OBD-II_PIDs.
    static let more: [PID] = {
        let percent = { @Sendable (b: [Double]) in b[0] * 100 / 255 }, trim = { @Sendable (b: [Double]) in (b[0] - 128) * 100 / 128 }
        let word = { @Sendable (b: [Double]) in b[0] * 256 + b[1] }, torque = { @Sendable (b: [Double]) in b[0] - 125 }
        let signed = { @Sendable (b: [Double]) in Double(Int16(truncatingIfNeeded: Int(b[0] * 256 + b[1]))) }
        let lambda = { @Sendable (b: [Double]) in (b[0] * 256 + b[1]) * 2 / 65536 }, hot = { @Sendable (b: [Double]) in (b[0] * 256 + b[1]) / 10 - 40 }
        // Newer cars: the first byte says which sensors there are.
        let first = { @Sendable (b: [Double]) in Int(b[0]) & 1 == 1 ? b[1] - 40 : .nan }
        return [
            PID(id: 0x43, name: "Absolute load", unit: "%", bytes: 2) { word($0) * 100 / 255 },
            PID(id: 0x0E, name: "Ignition timing", unit: "°") { $0[0] / 2 - 64 },
            PID(id: 0x5D, name: "Injection timing", unit: "°", bytes: 2) { word($0) / 128 - 210 },
            PID(id: 0x62, name: "Torque now", unit: "%", value: torque),
            PID(id: 0x61, name: "Torque asked for", unit: "%", value: torque),
            PID(id: 0x8E, name: "Friction torque", unit: "%", value: torque),
            PID(id: 0x63, name: "Reference torque", unit: "N·m", bytes: 2, value: word),
            PID(id: 0x67, name: "Coolant, sensor 1", unit: "°C", bytes: 2, value: first),
            PID(id: 0x0A, name: "Fuel pressure", unit: "kPa") { $0[0] * 3 },
            PID(id: 0x23, name: "Fuel rail pressure", unit: "kPa", bytes: 2) { word($0) * 10 },
            PID(id: 0x22, name: "Fuel rail pressure, relative", unit: "kPa", bytes: 2) { word($0) * 0.079 },
            PID(id: 0x59, name: "Fuel rail pressure, absolute", unit: "kPa", bytes: 2) { word($0) * 10 },
            PID(id: 0x08, name: "Short fuel trim, bank 2", unit: "%", value: trim),
            PID(id: 0x09, name: "Long fuel trim, bank 2", unit: "%", value: trim),
            PID(id: 0x44, name: "Target mixture", unit: "λ", bytes: 2, value: lambda),
            PID(id: 0x52, name: "Ethanol in fuel", unit: "%", value: percent),
            PID(id: 0x2E, name: "Fuel vapor valve", unit: "%", value: percent),
            PID(id: 0x32, name: "Fuel vapor pressure", unit: "Pa", bytes: 2) { signed($0) / 4 },
            PID(id: 0x53, name: "Vapor pressure, absolute", unit: "kPa", bytes: 2) { word($0) / 200 },
            PID(id: 0x54, name: "Vapor pressure, wide range", unit: "Pa", bytes: 2, value: signed),
            PID(id: 0x33, name: "Air pressure outside", unit: "kPa") { $0[0] },
            PID(id: 0x66, name: "Air flow, sensor 1", unit: "g/s", bytes: 3) { Int($0[0]) & 1 == 1 ? ($0[1] * 256 + $0[2]) / 32 : .nan },
            PID(id: 0x68, name: "Intake air, sensor 1", unit: "°C", bytes: 2, value: first),
            PID(id: 0x49, name: "Accelerator pedal", unit: "%", value: percent),
            PID(id: 0x4A, name: "Second pedal sensor", unit: "%", value: percent),
            PID(id: 0x4B, name: "Third pedal sensor", unit: "%", value: percent),
            PID(id: 0x5A, name: "Relative pedal", unit: "%", value: percent),
            PID(id: 0x4C, name: "Throttle target", unit: "%", value: percent),
            PID(id: 0x45, name: "Relative throttle", unit: "%", value: percent),
            PID(id: 0x47, name: "Second throttle sensor", unit: "%", value: percent),
            PID(id: 0x48, name: "Third throttle sensor", unit: "%", value: percent),
        ] + (0..<8).map { n in PID(id: 0x24 + n, name: "Mixture, sensor \(n + 1)", unit: "λ", bytes: 2, value: lambda) }
          + (0..<8).map { n in PID(id: 0x34 + n, name: "Mixture, sensor \(n + 1)", unit: "λ", bytes: 2, value: lambda) }
          + (0..<8).map { n in PID(id: 0x14 + n, name: "Oxygen sensor \(n + 1)", unit: "V") { $0[0] / 200 } } + [
            PID(id: 0x55, name: "Rear short trim, bank 1", unit: "%", value: trim),
            PID(id: 0x56, name: "Rear long trim, bank 1", unit: "%", value: trim),
            PID(id: 0x57, name: "Rear short trim, bank 2", unit: "%", value: trim),
            PID(id: 0x58, name: "Rear long trim, bank 2", unit: "%", value: trim),
            PID(id: 0x3C, name: "Catalyst temp, bank 1", unit: "°C", bytes: 2, value: hot),
            PID(id: 0x3D, name: "Catalyst temp, bank 2", unit: "°C", bytes: 2, value: hot),
            PID(id: 0x3E, name: "Rear catalyst temp, bank 1", unit: "°C", bytes: 2, value: hot),
            PID(id: 0x3F, name: "Rear catalyst temp, bank 2", unit: "°C", bytes: 2, value: hot),
            PID(id: 0x2C, name: "EGR valve", unit: "%", value: percent),
            PID(id: 0x2D, name: "EGR error", unit: "%", value: trim),
            PID(id: 0xA6, name: "Odometer", unit: "km", bytes: 4) { ($0[0] * 16_777_216 + $0[1] * 65536 + $0[2] * 256 + $0[3]) / 10 },
            PID(id: 0x5B, name: "Hybrid battery", unit: "%", value: percent),
            PID(id: 0x30, name: "Warm-ups since cleared", unit: "") { $0[0] },
            PID(id: 0x4E, name: "Time since cleared", unit: "min", bytes: 2, value: word),
            PID(id: 0x21, name: "Distance with warning light", unit: "km", bytes: 2, value: word),
            PID(id: 0x4D, name: "Time with warning light", unit: "min", bytes: 2, value: word),
        ]
    }()

    /// What Plugd can read of what the car supports. A car that gives a sensor twice (volts, current) shows it once.
    static func known(_ ids: [UInt8]?) -> [PID] {
        var names = Set<String>()
        return (pids + more).filter { (ids?.contains($0.id) ?? true) && names.insert($0.name).inserted }
    }

    /// The readings on the page: the owner's choice, else the usual ones, else whatever this car has.
    static func shown(_ ids: [UInt8]?, picked: [UInt8]?) -> [PID] {
        let all = known(ids)
        for want in [picked, pids.map(\.id)] {
            if let want, case let p = want.compactMap({ id in all.first { $0.id == id } }), !p.isEmpty { return p }
        }
        return all
    }

    /// The new order after one reading moved to another place. Chosen readings this car does not have stay in the list.
    static func moved(_ id: UInt8, to place: Int, shown: [UInt8], picked: [UInt8]?) -> [UInt8] {
        var ids = shown.filter { $0 != id }
        ids.insert(id, at: min(max(place, 0), ids.count))
        return ids + (picked ?? []).filter { !ids.contains($0) }
    }

    /// The data bytes of a "41 <pid> …" reply, or nil. The first module that answers wins.
    static func mode01Data(_ text: String, pid: UInt8) -> [UInt8]? { data(text, after: [0x41, pid]) }

    /// The bytes after `prefix` (41 0C for a live reading, 42 0C 00 for freeze frame 0), or nil. The first module that answers wins.
    static func data(_ text: String, after prefix: [UInt8]) -> [UInt8]? {
        for line in text.elmLines {
            if let b = hex(line), b.count > prefix.count, b.starts(with: prefix) { return Array(b.dropFirst(prefix.count)) }
        }
        return nil
    }

    /// Every module's 0100/0120… mask, joined: the gearbox can answer before the engine and supports far fewer readings.
    static func joinedMask(_ text: String, pid: UInt8) -> [UInt8]? {
        let masks = text.elmLines.compactMap { data($0, after: [0x41, pid]) }.filter { $0.count >= 4 }
        guard !masks.isEmpty else { return nil }
        return (0..<4).map { i in masks.reduce(UInt8(0)) { $0 | $1[i] } }
    }

    /// PIDs listed in a 0100/0120/0140… bit mask: the top bit is base+1.
    static func supportedPIDs(_ mask: [UInt8], base: UInt8) -> [UInt8] {
        var ids: [UInt8] = []
        for (i, byte) in mask.prefix(4).enumerated() {
            for bit in 0..<8 where byte & (0x80 >> UInt8(bit)) != 0 {
                ids.append(base + UInt8(i * 8 + bit + 1))
            }
        }
        return ids
    }

    /// Asks which mode-01 PIDs the car supports. The first request also finds the car's protocol.
    func supported() -> [UInt8]? {
        _ = send("ATH0")
        var all: [UInt8] = []
        var base: UInt8 = 0
        while true {
            guard let mask = base == 0 ? connect() : mask(base, timeout: 3) else { return base == 0 ? nil : all }
            let found = Self.supportedPIDs(mask, base: base)
            all += found.filter { $0 % 0x20 != 0 }
            // The last PID of each block says whether the next block exists.
            guard found.contains(base + 0x20), base < 0xC0 else { return all }
            base += 0x20
        }
    }

    /// Asks for the live readings in few questions: on CAN one question can name six of them (SAE J1979).
    /// A reading joins the others after it answered alone with the length the standard gives it. Whatever a joined answer does not bring in full is asked again alone.
    struct Live {
        let elm: ELM
        private var joins: [UInt8: Bool] = [:]   // false: only ask it alone; nil: not known yet
        private var lines: [String: Int] = [:]   // how many lines answered each joined question last time
        private var strikes = 0                  // three bad joined answers in a row: this adapter or car can't do it
        private var headers: Bool? = false       // supported() turned them off; nil: the adapter did not confirm the change
        private lazy var can = elm.isCAN()

        init(_ elm: ELM) { self.elm = elm }

        /// Asks one question and takes the readings it settled out of `left`.
        mutating func next(_ left: inout [PID]) -> [UInt8: Double] {
            let group = strikes < 3 ? Array(left.filter { joins[$0.id] == true }.prefix(6)) : []
            guard !group.isEmpty, can else {
                let pid = left.removeFirst()
                guard show(headers: false) else { return [:] }
                guard let b = ELM.mode01Data(elm.send(String(format: "01%02X", pid.id)), pid: pid.id), b.count >= pid.bytes else { return [:] }
                if joins[pid.id] == nil, b.count == pid.length { joins[pid.id] = true }
                let v = pid.value(b.map(Double.init))
                return v.isNaN ? [:] : [pid.id: v]
            }
            // Headers say which module sent which part of a long answer, and how long it is.
            show(headers: true)
            let size = Dictionary(uniqueKeysWithValues: group.map { ($0.id, $0.length) })
            let cmd = "01" + group.map { String(format: "%02X", $0.id) }.joined(), reply = headers == true ? elm.send(cmd) : ""
            // With a line fewer than last time, the rest can be one line made of two modules' halves.
            guard let got = ELM.joined(reply, size: size), case let n = reply.elmLines.count, n >= lines.updateValue(n, forKey: cmd) ?? 0 else {
                strikes += 1
                group.forEach { joins[$0.id] = nil }
                return [:]
            }
            strikes = 0
            group.forEach { if got[$0.id] == nil { joins[$0.id] = false } }
            left.removeAll { got[$0.id] != nil }
            return group.reduce(into: [:]) { out, pid in
                if let v = got[pid.id].map({ pid.value($0.map(Double.init)) }), !v.isNaN { out[pid.id] = v }
            }
        }

        /// False when the adapter said nothing at all: waiting for the next question too would only take longer.
        @discardableResult private mutating func show(headers on: Bool) -> Bool {
            guard headers != on else { return true }
            let reply = elm.send(on ? "ATH1" : "ATH0")
            headers = reply.contains("OK") ? on : nil
            return !reply.isEmpty
        }
    }

    /// The data bytes of several readings in one answer with headers, or nil when any line is damaged, missing or not what was asked.
    /// The first module that answers wins. Every frame must have eight bytes, as OBD asks for: in a shorter one the rest may have moved up.
    static func joined(_ text: String, size: [UInt8: Int]) -> [UInt8: [UInt8]]? {
        var parts: [(module: String, want: Int, data: [UInt8])] = []
        for line in text.elmLines {
            guard let (module, body) = DTC.frame(line), let b = hex(body.joined(separator: " ")), b.count == 8 else { return nil }
            let i = parts.firstIndex { $0.module == module }
            switch b[0] >> 4 {
            case 0 where b[1] == 0x7F: continue   // "no", or "wait"
            case 0 where i == nil && b[0] < 8: parts.append((module, Int(b[0]), Array(b[1...])))
            case 1 where i == nil && (b[0] > 0x10 || b[1] > 7): parts.append((module, Int(b[0] & 15) << 8 | Int(b[1]), Array(b[2...])))
            case 2:
                // 6 bytes came in the first line, 7 in each later one.
                guard let i, parts[i].data.count < parts[i].want, Int(b[0] & 15) == (parts[i].data.count + 1) / 7 else { return nil }
                parts[i].data += b[1...]
            default: return nil
            }
        }
        var out: [UInt8: [UInt8]] = [:]
        for p in parts {
            guard p.want > 1, p.data.count >= p.want, p.data[0] == 0x41 else { return nil }
            var rest = p.data[1..<p.want], mine: [UInt8: [UInt8]] = [:]
            while let id = rest.popFirst() {
                guard let n = size[id], rest.count >= n, mine[id] == nil else { return nil }
                mine[id] = Array(rest.prefix(n))
                rest = rest.dropFirst(n)
            }
            out.merge(mine) { old, _ in old }
        }
        return out.isEmpty ? nil : out
    }

    static func liveSelfTest() -> [String] {
        var fails: [String] = []
        let s = supportedPIDs([0xBE, 0x1F, 0xA8, 0x13], base: 0)
        if !(s.contains(0x0C) && s.contains(0x20) && !s.contains(0x02) && s.contains(0x1F)) { fails.append("supportedPIDs \(s)") }
        if supportedPIDs([0x80, 0, 0, 0], base: 0x20) != [0x21] { fails.append("supportedPIDs base 0x20") }
        if joinedMask("41 00 00 18 00 00\n41 00 BE 3F A8 13", pid: 0) ?? [] != [0xBE, 0x3F, 0xA8, 0x13] { fails.append("joinedMask two modules") }
        if joinedMask("NO DATA", pid: 0) != nil { fails.append("joinedMask NO DATA") }
        let rpm = pids.first { $0.id == 0x0C }!
        if let b = mode01Data("SEARCHING...\n41 0C 1A F8\n41 0C 00 00", pid: 0x0C), rpm.value(b.map(Double.init)) != 1726 { fails.append("rpm") }
        let all = pids + more, value = { (id: UInt8, b: [Double]) in all.first { $0.id == id }!.value(b) }
        if Set(all.map(\.id)).count != all.count || Set(known(nil).map { $0.name + $0.unit }).count != known(nil).count { fails.append("a reading is listed twice") }
        for p in all where !p.value(Array(repeating: 1, count: p.bytes)).isFinite { fails.append("reading \(p.name) needs more bytes than it says") }
        for (id, b, want) in [(0x0E, [148], 10), (0x3C, [0x11, 0x94], 410), (0x32, [0xFF, 0xFC], -1), (0x44, [0x80, 0], 1), (0x62, [165], 40), (0x23, [0x0D, 0xAC], 35000),
                              (0xA6, [0, 0x12, 0xD6, 0x87], 123456.7), (0x67, [1, 130], 90), (0x14, [90], 0.45)] as [(UInt8, [Double], Double)] where abs(value(id, b) - want) > 0.001 { fails.append("reading \(id): \(value(id, b))") }
        if !value(0x67, [2, 130]).isNaN { fails.append("a sensor the car does not have") }
        if shown(nil, picked: nil).count != 17 || shown([0x0C, 0x0E], picked: [0x0E]).map(\.id) != [0x0E] || shown([0x0C, 0x0E], picked: [0x44]).map(\.id) != [0x0C] || shown([0x0C, 0x0D, 0x0E], picked: [0x0E, 0x44, 0x0C]).map(\.id) != [0x0E, 0x0C]
            || moved(3, to: 0, shown: [1, 2, 3], picked: [1, 9, 2, 3]) != [3, 1, 2, 9] || moved(1, to: 99, shown: [1, 2], picked: nil) != [2, 1] || shown([0x0E], picked: nil).map(\.id) != [0x0E]
            || known([0x34, 0x24]).map(\.id) != [0x24] { fails.append("shown readings") }
        let grouped = PIDGroup.all.flatMap { g in all.filter { g.ids.contains($0.id) } }
        if grouped.count != all.count { fails.append("reading groups: \(all.filter { p in !grouped.contains { $0.id == p.id } }.map(\.name))") }
        if mode01Data("NO DATA", pid: 0x0C) != nil { fails.append("NO DATA parsed") }
        // Several readings in one answer. The first is the example in the ELM327 datasheet, with headers on.
        let size: [UInt8: Int] = [0x04: 1, 0x05: 1, 0x0B: 1, 0x0C: 2], some: [UInt8: [UInt8]] = [0x04: [0x3F], 0x05: [0x44]]
        let full = some.merging([0x0B: [0x21], 0x0C: [0x17, 0xB8]]) { $1 }
        let one = "7E8 10 0A 41 04 3F 05 44 0B\n", two = "7E8 21 21 0C 17 B8 00 00 00\n", short = "7E8 05 41 04 3F 05 44 00 00\n", gearbox = "7E9 04 41 0C 17 B9 00 00 00\n", wait = "7E8 03 7F 01 78 00 00 00 00\n"
        for (text, want) in [
            (one + two, full), (wait + one + two, full), ("18 DA F1 10 10 0A 41 04 3F 05 44 0B\n18 DA F1 10 21 21 0C 17 B8 00 00 00", full),
            (one + gearbox + two, full), (one + "7E9 10 0A 41 04 3E 05 43 0B\n" + two + "7E9 21 20 0C 17 B7 00 00 00", full), (short + gearbox, some.merging([0x0C: [0x17, 0xB9]]) { $1 }),
            ("7E8 10 0A 41 0C 17 B8 0B 21\n7E8 21 04 3F 05 44 00 00 00", full), (short, some),                                   // another order, one missing
            ("7E8 06 41 0C 05 04 05 44 00", [0x0C: [0x05, 0x04], 0x05: [0x44]]),                                                    // data that looks like a reading
            (one, nil), (two, nil), (two + one, nil), (one + one + two, nil), (one + two + two, nil), (short + short, nil),         // lost, swapped, doubled
            (one + "7E8 22 21 0C 17 B8 00 00 00", nil), (one + "7E8 21 21 0C 17 B8", nil), (one + "7E8 21 21 0C 17 B", nil),        // wrong number, not filled up, cut
            ("7E8 05 41 04 3F 04 3F 00 00", nil), ("7E8 03 41 0D 40 00 00 00 00", nil), ("7E8 04 41 04 3F 05 00 00 00", nil),       // twice, not asked, no data
            ("00A\n0: 41 04 3F 05 44 0B\n1: 21 0C 17 B8 00 00 00", nil), ("7E8100A41043F05440B\n7E821210C17B8000000", nil),         // headers off, no spaces
            (wait, nil), ("NO DATA", nil), ("?", nil), ("", nil), (one + "STOPPED", nil), ("7E8 10 03 41 04 3F 05 44 0B", nil), (one + "BUFFER FULL", nil), ("0104050B0C\n" + one + two, nil),
        ] as [(String, [UInt8: [UInt8]]?)] where joined(text, size: size) != want { fails.append("joined readings \(text.debugDescription)") }
        if let b = data("42 0C 00 1A F8", after: [0x42, 0x0C, 0x00]), rpm.value(b.map(Double.init)) != 1726 { fails.append("freeze rpm") }
        if data("42 0C 00 1A F8", after: [0x42, 0x0C, 0x00]) == nil { fails.append("freeze rpm missing") }
        if data("42 0C 01 1A F8", after: [0x42, 0x0C, 0x00]) != nil { fails.append("freeze frame 1 read as frame 0") }
        // Light on, 3 steady checks done; catalyst, evap, both oxygen checks supported, evap still waiting.
        let r = Readiness([0x81, 0x07, 0x65, 0x04])
        if r?.light != true || r?.waiting != ["Evaporative system"] || r?.done.count != 6 { fails.append("readiness petrol: \(String(describing: r))") }
        let d = Readiness([0x00, 0x48, 0x42, 0x40])
        if d?.light != false || d?.waiting != ["Particulate filter"] || d?.done != ["NOx treatment"] { fails.append("readiness diesel: \(String(describing: d))") }
        if Readiness([0x00, 0x07]) != nil { fails.append("readiness accepted a short reply") }
        if Readiness([0x00, 0x00, 0x00, 0x00]) != nil { fails.append("readiness with no checks") }
        // The gearbox answers first with one check; the engine's seven must win. Your own car's reply is the second line.
        if Readiness.best("41 01 00 04 00 00\n41 01 00 07 E1 00")?.done.count != 7 { fails.append("readiness best module") }
        if Readiness.best("NO DATA") != nil { fails.append("readiness best without data") }
        return fails
    }
}
