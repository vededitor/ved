// Source comments retained from the pinned Rust translation.
module linuxseccomp

//! The seccomp filter installed on the untrusted command.
//!
//! It sends to the supervisor (`SECCOMP_RET_USER_NOTIF`):
//! - every open except `O_PATH` (read rules need the supervisor to decide);
//! - write-intent filesystem syscalls, decided from register arguments;
//! - syscalls that act on another process by pid;
//! - `connect` and `bind`.
//!
//! It denies syscalls the sandbox never needs (non-IP sockets, new user
//! namespaces, io_uring, ptrace, ...) and returns `ENOSYS` for every syscall
//! newer than the ones listed here, so a future kernel's additions are
//! unavailable rather than unreviewed.
// Syscalls added after the per-arch tables were unified share one number.
/// The first syscall number this filter hasn't been reviewed against
/// (`setxattrat`, Linux 6.13).
/// The syscalls the supervisor handles. Anything else that writes (e.g.
/// `fchownat`, `setxattr`, `mknodat`) isn't trapped yet and fails against the
/// read-only mounts. TODO: broker every write-capable path syscall.
// Argument 0 is a pid, with 0 meaning the caller.
/// What the filter does with one syscall number.
/// Do `matched` if argument `arg`, masked with `mask`, equals one of
/// `values`, else do `otherwise`.
/// Return `set` if argument `arg` has any bit of `mask` set.
/// Return `non_null` if the 64-bit argument `arg` is non-zero.
/// `O_PATH` opens grant no access to contents; every other open is brokered.
/// Syscalls the supervisor handles, with when to send them to it.
// `utimensat(fd, NULL, ...)` is `futimens` on an already-open fd.
/// The pre-`*at` path syscalls that only x86_64 still has.
/// Syscalls the sandbox never needs, with how they're refused.
/// The type argument without `SOCK_NONBLOCK` / `SOCK_CLOEXEC`.
// A datagram unix socket can send to any socket by path with
// `sendmsg`, whose address sits behind a pointer; trapping every
// `sendmsg` would slow all UDP. Stream and seqpacket sockets only reach
// a path through `connect`, which is brokered.
// Ping sockets: every address is local in the sandbox, so
// every ping would get an answer.
// A nested user namespace could mount, creating new names for files
// the read rules deny.
// Flags live behind a pointer; libc falls back to `clone`.
// Flags/modes live behind pointers; libc falls back to `openat` /
// `fchmodat`, which we can inspect.
// Classic BPF opcodes. The filter is a tiny program over one register (the
// accumulator); each opcode ORs together an instruction class, an operand
// size and an addressing mode.
/// `A = *(u32 *)(seccomp_data + k)`: load a 32-bit field of the syscall.
/// `if A == k` jump `jt` instructions forward, else `jf`.
/// `if A >= k` (unsigned) jump `jt`, else `jf`.
/// `if A & k != 0` jump `jt`, else `jf`.
/// `A &= k`.
/// Stop and return `k`: the seccomp verdict (allow, errno, notify, kill).
// Field offsets in `struct seccomp_data` (the program's input).
/// Offset of the low 32 bits of argument `index` in `seccomp_data` (both
/// supported architectures are little-endian).
// Comparisons, then `otherwise` (reached by falling through
// them all), then `matched`. Both end in a return.
// Jump over the remaining comparisons and `otherwise`.
// Every compiled action ends in a return, so the accumulator (the
// syscall number) is intact on the fall-through path.
/// Install `filter` on the calling thread and return the listener fd. Called
/// after `fork`, before `exec`.
// SAFETY: plain prctl.
// SAFETY: `program` points at `filter`, which outlives the call.
// WAIT_KILLABLE_RECV (5.19): once the supervisor has picked up a
// notification, only a fatal signal can interrupt it. Otherwise a signal
// (e.g. Go's SIGURG preemption) arriving while we perform a mkdir or
// rename, or while a prompt is open, makes the target retry it.
// SAFETY: a freshly returned descriptor that nothing else owns.
