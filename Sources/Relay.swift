import Darwin
import Foundation

/// Stands between a serial adapter and FORScan, for adapters FORScan can't use directly on a Mac:
/// - Wine on macOS refuses speeds above 230400, and FORScan also looks for adapters at 500000 and 2000000.
/// - FORScan waits 0.3 s for an answer, and a Bluetooth adapter needs seconds to wake after its port is opened.
///   Plugd wakes it and passes on the connection it has: a second one often stays silent.
/// It runs as its own process ("Plugd --relay …"), so quitting Plugd can't cut FORScan off in the middle of a write.
/// It ends when FORScan's process ends, or when the adapter is gone.
enum Relay {
    /// Commands that change the adapter's speed. FORScan can't follow a change through the relay, so the adapter
    /// must not see them: they are answered "?" (unknown command), as adapters without them do.
    static let blocked = ["ATBRD", "STBR", "STSBR", "STWBR"]

    /// Takes the blocked commands out of what FORScan sends. Everything else passes at once, unchanged.
    struct Filter {
        private var held: [UInt8] = []
        private var lineStart = true, swallowing = false

        mutating func pass(_ bytes: some Sequence<UInt8>) -> (adapter: [UInt8], forscan: [UInt8]) {
            var out: [UInt8] = [], reply: [UInt8] = []
            let cr = UInt8(ascii: "\r")
            for b in bytes {
                if swallowing {
                    if b == cr { reply += Array("?\r\r>".utf8); swallowing = false; lineStart = true }
                    continue
                }
                // Not the start of a command. A space or return alone also stops a running one: never hold those.
                if !lineStart || (held.isEmpty && (b == cr || b == 0x20 || b == 0x0A)) {
                    out.append(b)
                    lineStart = lineStart || b == cr
                    continue
                }
                held.append(b)
                let text = String(decoding: held, as: UTF8.self).uppercased().filter { $0 != " " }
                if blocked.contains(text) { held = []; lineStart = false; swallowing = true; continue }
                if blocked.contains(where: { $0.hasPrefix(text) }) { continue }
                out += held
                held = []
                lineStart = b == cr
            }
            return (out, reply)
        }
    }

    private static var stopPipe: [Int32] = [-1, -1]
    private static func stop() { var b: UInt8 = 1; _ = write(stopPipe[1], &b, 1) }

    /// Plugd --relay <adapter port, or "-": the open connection is standard input> <speed> <link FORScan opens as COM1> <FORScan's folder>
    /// Prints one line when FORScan may open the link: READY, or SILENT when the adapter hasn't answered yet.
    static func main(_ args: [String]) -> Never {
        guard args.count == 4, let baud = Int(args[1]) else { print("FAILED usage"); exit(2) }
        let port = args[0], link = args[2], dir = URL(fileURLWithPath: args[3])
        signal(SIGPIPE, SIG_IGN)
        signal(SIGHUP, SIG_IGN)
        _ = setsid()
        guard pipe(&stopPipe) == 0 else { print("FAILED pipe"); exit(1) }
        signal(SIGTERM) { _ in Relay.stop() }
        let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled, .latencyCritical], reason: "FORScan is using the adapter")
        defer { ProcessInfo.processInfo.endActivity(awake) }

        let given = port == "-", device = given ? STDIN_FILENO : ELM.openSerial(port, baud: baud)
        guard device >= 0 else { print("FAILED \(String(cString: strerror(errno)))"); exit(1) }
        var m: Int32 = 0, s: Int32 = 0
        guard openpty(&m, &s, nil, nil, nil) == 0, let name = ttyname(s) else { print("FAILED openpty"); exit(1) }
        // `s` stays open: FORScan opens and closes the port once per speed it tries.
        let tty = String(cString: name)
        var t = termios()
        tcgetattr(s, &t)
        cfmakeraw(&t)
        tcsetattr(s, TCSANOW, &t)
        _ = fcntl(m, F_SETFL, fcntl(m, F_GETFL) | O_NONBLOCK)

        let answered = given || ELM(fd: device).answers(within: 10, each: 1.5)
        // If SIGTERM arrived while waiting for the adapter to wake, exit without clobbering `link`.
        var sig = pollfd(fd: stopPipe[0], events: Int16(POLLIN), revents: 0)
        if poll(&sig, 1, 0) > 0 { exit(0) }
        _ = tcflush(device, TCIFLUSH)
        unlink(link)
        guard symlink(tty, link) == 0 else { print("FAILED link: \(String(cString: strerror(errno)))"); exit(1) }
        print(answered ? "READY" : "SILENT")
        fflush(stdout)

        // Ends with FORScan. Its process id is found once; after that only the process itself counts, so a failed
        // check can't end the relay while FORScan is writing.
        Thread.detachNewThread {
            var pid: Int32?
            for _ in 0..<120 {
                pid = Engine.forscanPid(in: dir)
                if pid != nil { break }
                sleep(1)
            }
            if let pid { while kill(pid, 0) == 0 || errno == EPERM { usleep(300_000) } }
            stop()
        }
        let lost = pump(device: device, pty: m, stop: stopPipe[0])
        // macOS gives the pty's name to the next Terminal window: FORScan must not find that behind COM1.
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) == tty { unlink(link) }
        exit(lost ? 1 : 0)
    }

    /// Moves bytes both ways until `stop` has something to read (false) or the adapter is gone (true).
    static func pump(device: Int32, pty: Int32, stop: Int32) -> Bool {
        var filter = Filter(), toDevice: [UInt8] = [], toPty: [UInt8] = []
        var buf = [UInt8](repeating: 0, count: 4096)
        let limit = 65536   // a side that doesn't read makes the other wait; nothing is dropped
        func retry() -> Bool { errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR }
        /// Writes what fits. False when that side is gone.
        func flush(_ fd: Int32, _ data: inout [UInt8]) -> Bool {
            while !data.isEmpty {
                let n = Darwin.write(fd, data, data.count)
                if n > 0 { data.removeFirst(n) } else if n == 0 { return true } else { return retry() }
            }
            return true
        }
        /// The adapter is gone: FORScan still gets what came before that, for up to a second.
        func deliverRest() -> Bool {
            let end = Date().addingTimeInterval(1)
            while !toPty.isEmpty, Date() < end, flush(pty, &toPty) {
                var w = pollfd(fd: pty, events: Int16(POLLOUT), revents: 0)
                _ = poll(&w, 1, 50)
            }
            return true
        }
        while true {
            var fds = [pollfd(fd: device, events: Int16(toPty.count < limit ? POLLIN : 0) | Int16(toDevice.isEmpty ? 0 : POLLOUT), revents: 0),
                       pollfd(fd: pty, events: Int16(toDevice.count < limit ? POLLIN : 0) | Int16(toPty.isEmpty ? 0 : POLLOUT), revents: 0),
                       pollfd(fd: stop, events: Int16(POLLIN), revents: 0)]
            guard poll(&fds, 3, -1) >= 0 || errno == EINTR else { return true }
            if fds[2].revents != 0 { return false }
            if fds[0].revents & Int16(POLLIN) != 0 {
                let n = read(device, &buf, buf.count)
                if n > 0 { toPty += buf[0..<n] } else if n == 0 || !retry() { return deliverRest() }
            } else if fds[0].revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { return deliverRest() }
            if fds[1].revents & Int16(POLLIN) != 0 {
                let n = read(pty, &buf, buf.count)
                if n > 0 {
                    let r = filter.pass(buf[0..<n])
                    toDevice += r.adapter
                    toPty += r.forscan
                } else if n == 0 || !retry() { return true }
            } else if fds[1].revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { return true }
            guard flush(device, &toDevice) else { return deliverRest() }
            guard flush(pty, &toPty) else { return true }
        }
    }

    static func selfTest() -> [String] {
        var fails: [String] = []
        func check(_ parts: [String], _ adapter: String, _ forscan: String) {
            var f = Filter(), a: [UInt8] = [], r: [UInt8] = []
            for p in parts { let x = f.pass(Array(p.utf8)); a += x.adapter; r += x.forscan }
            if a != Array(adapter.utf8) || r != Array(forscan.utf8) { fails.append("relay \(parts): \(String(decoding: a, as: UTF8.self).debugDescription)") }
        }
        check(["ATI\r", "010C\r"], "ATI\r010C\r", "")
        check(["ATBRD 10\r", "ATI\r"], "ATI\r", "?\r\r>")
        check(["at b", "rd 23\r0100\r"], "0100\r", "?\r\r>")          // split, lower case, with a space
        check(["STSBR 2000000\r", "STBR 500000\r"], "", "?\r\r>?\r\r>")
        check(["ATBRT 00\r", "ATB\r", "STI\r", "AT\r"], "ATBRT 00\rATB\rSTI\rAT\r", "")
        check([" ", "\r", "2EDE01STBR\r"], " \r2EDE01STBR\r", "")        // data is never touched
        check(["STWBR\r", "ATI\r"], "ATI\r", "?\r\r>")                   // blocked command with no argument
        check(["S", "T", "B", "R", " ", "5", "0", "0", "\r"], "", "?\r\r>")   // 1-byte chunks
        check(["ATI\rSTBR 500000\r0100\r"], "ATI\r0100\r", "?\r\r>")     // blocked command in the middle of one write
        check(["AT I\r", "AT", "B", "R", "T 00\r"], "AT I\rATBRT 00\r", "")   // spaced/split non-blocked prefixes
        var f = Filter()
        if f.pass([0x20]).adapter != [0x20] { fails.append("relay held a stop byte") }

        // Bidirectional pump: blocked command answered locally, normal command forwarded, clean stop via stop pipe.
        var bd: [Int32] = [0, 0], bp: [Int32] = [0, 0], bs: [Int32] = [0, 0]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &bd) == 0, socketpair(AF_UNIX, SOCK_STREAM, 0, &bp) == 0, pipe(&bs) == 0 else { return fails + ["relay bidi sockets"] }
        for fd in [bd[0], bp[0]] { _ = fcntl(fd, F_SETFL, O_NONBLOCK) }
        let bdDone = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var bdLost = true
        let (bd0, bp0, bs0) = (bd[0], bp[0], bs[0])
        Thread.detachNewThread { bdLost = pump(device: bd0, pty: bp0, stop: bs0); bdDone.signal() }
        func readAll(_ fd: Int32, until suffix: [UInt8]) -> [UInt8] {
            var acc: [UInt8] = [], b = [UInt8](repeating: 0, count: 256)
            let deadline = Date().addingTimeInterval(2)
            while Date() < deadline, !acc.suffix(suffix.count).elementsEqual(suffix) {
                var w = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                if poll(&w, 1, 50) > 0 {
                    let n = read(fd, &b, b.count)
                    if n > 0 { acc += b[0..<n] } else { break }
                }
            }
            return acc
        }
        _ = "STBR 500000\rATI\r".withCString { Darwin.write(bp[1], $0, strlen($0)) }
        let devGot = readAll(bd[1], until: Array("ATI\r".utf8))
        if devGot != Array("ATI\r".utf8) { fails.append("relay bidi device got \(String(decoding: devGot, as: UTF8.self).debugDescription)") }
        _ = "ELM327\r>".withCString { Darwin.write(bd[1], $0, strlen($0)) }
        let appGot = readAll(bp[1], until: Array("ELM327\r>".utf8))
        if appGot != Array("?\r\r>ELM327\r>".utf8) { fails.append("relay bidi app got \(String(decoding: appGot, as: UTF8.self).debugDescription)") }
        var sb: UInt8 = 1
        _ = Darwin.write(bs[1], &sb, 1)
        if bdDone.wait(timeout: .now() + 2) == .timedOut { fails.append("relay did not stop on stop pipe") }
        else if bdLost { fails.append("relay reported lost on clean stop") }
        for fd in [bd[0], bd[1], bp[0], bp[1], bs[0], bs[1]] { Darwin.close(fd) }

        // PTY hangup must exit cleanly instead of busy-spinning.
        var hd: [Int32] = [0, 0], hp: [Int32] = [0, 0], hs: [Int32] = [0, 0]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &hd) == 0, socketpair(AF_UNIX, SOCK_STREAM, 0, &hp) == 0, pipe(&hs) == 0 else { return fails + ["relay hup sockets"] }
        for fd in [hd[0], hp[0]] { _ = fcntl(fd, F_SETFL, O_NONBLOCK) }
        let hDone = DispatchSemaphore(value: 0)
        let (hd0, hp0, hs0) = (hd[0], hp[0], hs[0])
        Thread.detachNewThread { _ = pump(device: hd0, pty: hp0, stop: hs0); hDone.signal() }
        Darwin.close(hp[1])
        if hDone.wait(timeout: .now() + 2) == .timedOut {
            fails.append("relay spun after pty hangup")
            _ = Darwin.write(hs[1], &sb, 1)
            _ = hDone.wait(timeout: .now() + 1)
        }
        for fd in [hd[0], hd[1], hp[0], hs[0], hs[1]] { Darwin.close(fd) }

        // Real bytes both ways: 200 KB from the adapter while FORScan reads slowly, then the adapter is unplugged.
        var dev: [Int32] = [0, 0], app: [Int32] = [0, 0], end: [Int32] = [0, 0]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &dev) == 0, socketpair(AF_UNIX, SOCK_STREAM, 0, &app) == 0, pipe(&end) == 0 else { return fails + ["relay sockets"] }
        for fd in [dev[0], app[0]] { _ = fcntl(fd, F_SETFL, O_NONBLOCK) }
        let far = dev[1], done = DispatchSemaphore(value: 0), sent = (0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 7) }
        nonisolated(unsafe) var lost = false
        let (d, p, e) = (dev[0], app[0], end[0])
        Thread.detachNewThread { lost = pump(device: d, pty: p, stop: e); done.signal() }
        Thread.detachNewThread {
            var i = 0
            while i < sent.count { let n = sent[i...].withUnsafeBytes { Darwin.write(far, $0.baseAddress, $0.count) }; if n <= 0 { break }; i += n }
            Darwin.close(far)
        }
        var got: [UInt8] = [], buf = [UInt8](repeating: 0, count: 3000)
        while got.count < sent.count {
            var w = pollfd(fd: app[1], events: Int16(POLLIN), revents: 0)
            guard poll(&w, 1, 3000) > 0 else { break }
            let n = read(app[1], &buf, buf.count)
            if n <= 0 { break }
            got += buf[0..<n]
            if got.count < 30_000 { usleep(2000) }
        }
        if got != sent { fails.append("relay lost bytes: \(got.count) of \(sent.count)") }
        if done.wait(timeout: .now() + 3) == .timedOut { fails.append("relay did not see the adapter go") } else if !lost { fails.append("relay said stopped, not lost") }
        for fd in [dev[0], app[0], app[1], end[0], end[1]] { Darwin.close(fd) }
        return fails
    }
}
