import Darwin

/// Which processes there are and what they have open, asked from the kernel. Starting a program to ask every 2 s costs far more.
enum Proc {
    /// Every process id, lowest first. nil when the kernel gives no list.
    static func all() -> [Int32]? {
        var pids = [Int32](repeating: 0, count: Int(max(0, proc_listallpids(nil, 0))) + 256)
        let n = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        return n > 0 ? pids.prefix(Int(n)).sorted() : nil
    }

    /// How many processes have this file or device open, not counting Plugd itself: it keeps a Bluetooth adapter's port open.
    /// Like Activity Monitor without an administrator password, it sees only this user's processes.
    /// nil, never 0, when no other process could be read at all: the caller then asks lsof. `room` and `pids` are for the self-test.
    static func holders(_ path: String, room: Int = 1024, among pids: [Int32]? = all()) -> Int? {
        var st = stat()
        guard stat(path, &st) == 0 else { return 0 }
        guard let pids else { return nil }
        let one = MemoryLayout<proc_fdinfo>.stride, size = Int32(MemoryLayout<vnode_fdinfo>.size), me = getpid()
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: room)
        // One process that can't be read is normal (it ended, or belongs to someone else). Not one of them is a failure.
        var read = false
        let count = pids.filter { pid in
            guard pid != me else { return false }
            var got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * one))
            while Int(got) >= fds.count * one {   // full: there may be more
                fds = Array(repeating: proc_fdinfo(), count: fds.count * 2)
                got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * one))
            }
            return fds.prefix(Int(max(0, got)) / one).contains { fd in
                var v = vnode_fdinfo()
                // Device and inode, not rdev: every pty master is a clone of /dev/ptmx with the same rdev.
                guard fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE),
                      proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEINFO, &v, size) == size else { return false }
                read = true
                return v.pvi.vi_stat.vst_ino == st.st_ino && v.pvi.vi_stat.vst_dev == UInt32(bitPattern: st.st_dev)
            }
        }.count
        return count > 0 || read ? count : nil
    }
}
