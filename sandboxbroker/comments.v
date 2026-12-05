module sandboxbroker

// Original Rust comments, kept verbatim with their source line numbers.
// source:1
//! Handling of one trapped syscall.
// source:2
//!
// source:3
//! - Filesystem syscalls are never continued: the supervisor resolves the
// source:4
//!   path itself ([`crate::resolve`]), checks the rules against the object it
// source:5
//!   ends up holding, and performs the operation on that object.
// source:6
//!   - Reads resolve in the sandbox's own root, so the fd we hand back lives
// source:7
//!     on its read-only mounts (a read fd can't be used to `fchmod`).
// source:8
//!   - Writes resolve from the host's root, on its writable mounts.
// source:9
//! - Syscalls acting on another process by pid are checked (the pid is a
// source:10
//!   register, so it can't change under us) and then continued. A pid reused
// source:11
//!   between the check and the call is a remaining race.
// source:12
//! - `connect` on IP sockets is decided by [`crate::net`]. Continuing it is
// source:13
//!   always safe: nothing outside the sandbox's network namespace can be
// source:14
//!   reached by address from inside it.
// source:15
//! - `connect` and `bind` on unix sockets are checked against the
// source:16
//!   filesystem rules (sockets are found by path) and performed by us.
// source:35
// From <linux/seccomp.h> (generic ioctl encoding, shared by x86_64/aarch64).
// source:67
/// Run the original syscall in the kernel.
// source:71
/// Install `fd` in the target and return its number.
// source:78
/// Receive one pending notification (main thread).
// source:80
// SAFETY: plain old data; the kernel requires it zeroed before RECV.
// source:82
// SAFETY: RECV fills in the struct above.
// source:90
// ENOENT: the target was interrupted before we picked it up.
// source:94
/// Handle and answer one notification (worker thread).
// source:103
// The UAPI field is named `pid`, but it is the trapping thread's id.
// source:125
/// A trapped syscall, plus access to the target thread.
// source:132
/// The thread's `/proc/<tid>/status` fields, read at most once.
// source:147
/// Copy up to `buffer.len()` bytes out of the target, stopping early at
// source:148
/// an unmapped page. The copy is ours; the target can't touch it
// source:149
/// afterwards (it may race the copy itself, yielding torn bytes, which
// source:150
/// are still just bytes).
// source:160
// SAFETY: `local` describes our buffer; the kernel checks `remote`.
// source:176
/// Copy the NUL-terminated string at argument `index` out of the target.
// source:185
// Never read across a page boundary in one go, so an unmapped page
// source:186
// after the string doesn't fail the read.
// source:223
/// Whether the target is still blocked in this syscall. Checked after
// source:224
/// reading from `/proc/<tid>` and before acting, so a recycled tid can't
// source:225
/// feed us another process's data.
// source:228
// SAFETY: ioctl with a pointer to a live u64.
// source:241
/// The sandbox's mount namespace (read-only mounts).
// source:243
/// The supervisor's own (the host's writable mounts).
// source:331
/// The target's socket `fd` and its address family, or `None` if `fd`
// source:332
/// isn't an open socket (the kernel reports that itself).
// source:334
// Through the helper, which can fetch the descriptor where we, the
// source:335
// command's uncle, may be denied the ptrace access it takes.
// source:356
// Addresses of other families only mean something inside the
// source:357
// sandbox's network namespace.
// source:371
// Netlink: within the namespace.
// source:381
// `AF_UNSPEC` (dissolving a UDP association), or nonsense the
// source:382
// kernel rejects.
// source:407
/// `connect` or `bind` of a unix socket. Never continued: the kernel
// source:408
/// would read the address again, after the target had a chance to
// source:409
/// change it. We make the call on our copy of the socket instead.
// source:410
///
// source:411
/// - Abstract and unnamed addresses are looked up in the socket's own
// source:412
///   network namespace (the sandbox's), so they're used as they are.
// source:413
/// - A path is resolved like any other: `connect` needs `Connect` on the
// source:414
///   socket it finds, `bind` needs `Write` on the entry it creates. The
// source:415
///   call then goes through `/proc/self/fd`, reaching exactly what was
// source:416
///   checked. (So `getsockname` on a bound socket shows that path.)
// source:492
// SAFETY: a sockaddr_un we built, with its length.
// source:502
/// The root of the execution's mount namespace. Every process in it has
// source:503
/// the same one: none can `chroot` or `pivot_root` without capabilities.
// source:512
// The tid could have been recycled since the notification; don't
// source:513
// keep another process's root.
// source:527
/// The absolute path (in the sandbox's view) the target means by
// source:528
/// `(dirfd, path argument)`.
// source:542
// Read from outside, these render in the sandbox's view.
// source:583
/// The path of an object we hold, for checking the rules. `None` for
// source:584
/// objects without one (pipes and sockets reached through the target's
// source:585
/// own `/proc/<pid>/fd`).
// source:608
/// Until process rules exist, `/proc/<pid>` of anything outside this
// source:609
/// execution is off limits (it would expose e.g. Zed's environment).
// source:620
// Tools treat `EACCES` as "write-protected" and may prompt (e.g.
// source:621
// `rm`), but give up on `EROFS`.
// source:625
// Granted once, for this syscall only.
// source:627
// Re-evaluated after every prompt, against the live policy: a handler
// source:628
// may have remembered rules that now decide the rest.
// source:631
// Requests that need asking, grouped by handler; each handler
// source:632
// that's involved decides everything it covers in one go.
// source:685
// `O_CREAT | O_EXCL` never follows a final symlink.
// source:709
// Listing a directory isn't reading contents.
// source:732
// O_EXCL | O_NOFOLLOW: create exactly the entry we checked.
// source:740
// Our own umask applied too; restore the target's intent.
// source:741
// SAFETY: fchmod on an fd we own.
// source:745
// Someone created it since we looked (e.g. a concurrent
// source:746
// create that shared our prompt). Without O_EXCL the kernel
// source:747
// would open it, so open it too: the same entry we checked,
// source:748
// never through a symlink.
// source:764
/// `/dev/tty` means "my controlling terminal": opened by us it would be
// source:765
/// ours, so open the target's instead.
// source:785
/// A directory entry to create or remove, as `(parent, name, path)`.
// source:786
/// Fails with `exists` if `raw` names an existing object.
// source:802
/// Fails with `EEXIST`, before asking, when the entry a call would create
// source:803
/// is already there. The kernel checks this before write access too, and
// source:804
/// `mkdir -p` relies on it for every directory above the one it creates.
// source:805
///
// source:806
/// This reveals nothing new: read rules protect contents, not names, and
// source:807
/// `stat` and directory listings already show what exists.
// source:820
// SAFETY: *at calls on a directory fd we own with a single name.
// source:831
// SAFETY: unlinkat on a directory fd we own with a single name.
// source:836
/// Whether moving the entry at `from` to `to` keeps every rule's verdict
// source:837
/// for the moved contents from widening.
// source:873
// SAFETY: renameat2 on directory fds we own with single names.
// source:894
// A new name must not reach the file with access its old one lacked.
// source:916
// SAFETY: linkat through our own fd's magic link.
// source:929
// SAFETY: linkat on directory fds we own with single names.
// source:945
// The link's content is never resolved by us.
// source:950
// SAFETY: symlinkat on a directory fd we own with a single name.
// source:955
/// Shared shape of chmod/truncate/access/utimens: act on an existing
// source:956
/// object through its `/proc/self/fd` magic link.
// source:978
// SAFETY: fchmodat on a NUL-terminated path.
// source:985
// SAFETY: truncate on a NUL-terminated path.
// source:993
// SAFETY: faccessat on a NUL-terminated path.
// source:1010
// Decode field by field; never transmute target bytes.
// source:1033
// SAFETY: NUL-terminated path; null or two valid timespecs.
// source:1046
/// `kill`. Process groups and `-1` may include processes outside the
// source:1047
/// sandbox (e.g. Zed itself, if the sandbox inherited its group), so
// source:1048
/// those are emulated by signalling only the members.
// source:1087
// SAFETY: plain kill.
// source:1094
/// `setpriority` / `ioprio_set`: a process, a process group (all of whose
// source:1095
/// members must be ours), or a user (never: it covers every process of
// source:1096
/// the user).
// source:1143
// SAFETY: plain old data, filled in by the kernel.
// source:1145
// SAFETY: valid directory fd, NUL-terminated name and stat pointer.
// source:1161
// SAFETY: plain old data, filled in by the kernel.
// source:1163
// SAFETY: valid directory fd, NUL-terminated name and stat pointer.
// source:1175
/// Open the object `object` refers to with the target's flags. Through the
// source:1176
/// magic link, the new fd uses the mount `object` was found on.
// source:1202
// SAFETY: ADDFD with a correctly laid out struct. With
// source:1203
// ADDFD_FLAG_SEND (5.14) it also answers the syscall atomically.
// source:1212
// Done, or the target is gone (ENOENT) and needs no answer.
// source:1215
// Pre-5.14: install, then answer separately.
// source:1217
// SAFETY: as above.
// source:1234
// SAFETY: SEND with a correctly laid out struct. Failure means the target
// source:1235
// was interrupted or died, which needs no handling.
