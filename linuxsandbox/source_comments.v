// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

// Original production Rust comments, retained verbatim with source positions.
// Rust source line 1
//! Linux sandbox integration built on Bubblewrap (`bwrap`) for filesystem and
// Rust source line 2
//! network confinement.
// Rust source line 3
//!
// Rust source line 4
//! We can use `--bind` and `--ro-bind` (read-only) to bind host filesystem
// Rust source line 5
//! paths to paths in the sandbox. If networking is restricted, we also set
// Rust source line 6
//! `--unshare-net` to disable *all* network access.
// Rust source line 7
//!
// Rust source line 8
//! When restricting network access, we:
// Rust source line 9
//! - set `--unshare-net` - any requests to `example.com` will fail
// Rust source line 10
//!   - requests to `localhost` will succeed, but it will be an isolated localhost
// Rust source line 11
//!     from the host system.
// Rust source line 12
//! - create a unix socket, and mount it in the sandbox with `--bind`
// Rust source line 13
//! - run a bridge process inside the sandbox that:
// Rust source line 14
//!   - listens on `localhost:<port>` and forwards reads/writes to the socket
// Rust source line 15
//!   - then, runs the untrusted command
// Rust source line 16
//! - on the zed side, we listen to the socket and forward reads/writes to the
// Rust source line 17
//!   internal HTTP proxy
// Rust source line 18
//!
// Rust source line 19
//! If networking is fully blocked or fully allowed, we don't bother with the
// Rust source line 20
//! proxy/socket at all (and simply set/unset `--unshare-net`).
// Rust source line 21
//!
// Rust source line 22
//! This design for networking avoids needing seccomp, a fork/exec dance, and
// Rust source line 23
//! eliminates a race condition involving BPF user notifications.
// Rust source line 39
/// Re-exec marker for the in-sandbox launcher: it runs inside the sandbox before
// Rust source line 40
/// the real command to (a) validate that bwrap bound the writable grants to the
// Rust source line 41
/// inodes we captured (the bind-source TOCTOU backstop) and (b) run the
// Rust source line 42
/// restricted-network HTTP bridge. See `README.md` for the design.
// Rust source line 44
/// Sentinel argv token meaning "this optional field is absent".
// Rust source line 50
/// Upper bound on writable binds validated in a single `SCM_RIGHTS` message,
// Rust source line 51
/// kept comfortably below the kernel's per-message fd limit (`SCM_MAX_FD`, 253).
// Rust source line 52
/// Exceeding it fails closed rather than silently validating a subset.
// Rust source line 55
/// Network-access setting for a sandboxed command.
// Rust source line 56
///
// Rust source line 57
/// Mirrors [`crate::macos_seatbelt::NetworkAccess`] so Linux and macOS expose
// Rust source line 58
/// the same public shape.
// Rust source line 61
/// All outbound network blocked (own network namespace).
// Rust source line 64
/// Outbound HTTP(S) is available through a loopback proxy port inside the
// Rust source line 65
/// sandbox. The port is bridged to a host-side Unix socket proxy that
// Rust source line 66
/// enforces the hostname allowlist.
// Rust source line 68
/// All outbound network allowed.
// Rust source line 72
/// Per-command relaxations of the default Bubblewrap (Linux) sandbox.
// Rust source line 73
///
// Rust source line 74
/// Mirrors [`crate::macos_seatbelt::SandboxPermissions`].
// Rust source line 77
/// Network access policy for the command.
// Rust source line 79
/// Allow unrestricted filesystem writes.
// Rust source line 83
/// The outcome of preparing a Linux sandbox.
// Rust source line 86
/// No usable `bwrap` binary was found on `PATH` (or bundled).
// Rust source line 88
/// The only `bwrap` found is setuid-root, which we refuse to execute.
// Rust source line 90
/// `bwrap` is present but failed to set up the sandbox with our arguments.
// Rust source line 95
/// A human-readable explanation suitable for diagnostics.
// Rust source line 110
/// Where a `bwrap` lookup ended up.
// Rust source line 112
/// A usable, non-setuid `bwrap` binary.
// Rust source line 114
/// `bwrap` exists but every candidate is setuid-root (which we won't run).
// Rust source line 116
/// No `bwrap` binary was found at all.
// Rust source line 173
// Capture stderr (rather than discarding it) so a failed probe can report
// Rust source line 174
// *why* bwrap refused — the difference between "user namespaces disabled",
// Rust source line 175
// "chdir target missing", "no permission", etc. — instead of a bare
// Rust source line 176
// `SandboxProbeFailed`.
// Rust source line 209
/// Build the `bwrap` argument list (everything after the `bwrap` program and
// Rust source line 210
/// before the trailing `-- <command>`) for the given policy.
// Rust source line 211
///
// Rust source line 212
/// `proxy_socket_path` is the host pathname Unix socket used for
// Rust source line 213
/// [`NetworkAccess::LocalhostPort`]. It is bind-mounted to a unique path inside
// Rust source line 214
/// the sandbox where the bridge connects to it.
// Rust source line 270
// Bind each writable directory at its *exact* path, **verbatim** —
// Rust source line 271
// never re-`canonicalize`d here. The path was already resolved once,
// Rust source line 272
// at capture time, to the pinned inode's current path (`readlink` of
// Rust source line 273
// the `O_PATH` fd); re-resolving it now would reopen the
// Rust source line 274
// time-of-check-to-time-of-use gap a malicious swap exploits. We must
// Rust source line 275
// also never widen to an existing ancestor, so a path that doesn't
// Rust source line 276
// exist is skipped rather than falling back to a parent. Whatever
// Rust source line 277
// inode bwrap actually binds is verified after the mounts by the
// Rust source line 278
// in-sandbox launcher (see `validate_binds`), which fails closed on a
// Rust source line 279
// mismatch.
// Rust source line 288
// Protect requested paths by re-binding them read-only *over* any broader rw
// Rust source line 289
// bind (order matters: later binds win). Unlike Seatbelt, bwrap can't deny
// Rust source line 290
// writes while allowing content reads with a policy rule, so a protected path
// Rust source line 291
// is read-only — its contents stay readable but can't be written. A
// Rust source line 292
// not-yet-existing path can't be bound, so it's skipped.
// Rust source line 327
// The validation socket is filesystem-based, so it works regardless of the
// Rust source line 328
// network policy (an `--unshare-net`'d sandbox can't reach an abstract
// Rust source line 329
// socket, but a bind-mounted one is fine). Bind it after the `/tmp` tmpfs so
// Rust source line 330
// it isn't shadowed by the overlay.
// Rust source line 346
/// A unique destination path for the proxy socket bind mount *inside* the
// Rust source line 347
/// sandbox. Each sandboxed command runs in its own mount namespace, so the path
// Rust source line 348
/// only needs to be unique enough to avoid colliding with anything a previous
// Rust source line 349
/// command in the same namespace lineage may have created; combining the pid
// Rust source line 350
/// with a monotonic counter is sufficient and keeps the path predictable for
// Rust source line 351
/// diagnostics.
// Rust source line 361
/// In-sandbox bind destination for the validation socket. Each sandboxed command
// Rust source line 362
/// runs in its own mount namespace, so this only needs to avoid colliding with
// Rust source line 363
/// other binds in the same namespace.
// Rust source line 373
/// Create a private, owner-only directory for the validation listener socket and
// Rust source line 374
/// return `(directory, socket path)`. The socket is a host path (it lives
// Rust source line 375
/// outside the sandbox's `/tmp` tmpfs) and is bind-mounted in at
// Rust source line 376
/// [`unique_validation_socket_sandbox_path`].
// Rust source line 377
///
// Rust source line 378
/// The socket carries the captured `O_PATH` descriptors over `SCM_RIGHTS`, so
// Rust source line 379
/// connect access must be confined to us. Rather than bind in shared `/tmp` and
// Rust source line 380
/// `chmod` after (which leaves a window where another user could connect before
// Rust source line 381
/// the `chmod` lands), we create a `0700` directory up front: `create` is atomic
// Rust source line 382
/// and fails if the path already exists, and `mode(0o700)` makes it
// Rust source line 383
/// owner-only from creation, so no other user can even traverse to the socket.
// Rust source line 392
// Clear a stale directory left by a previous run that reused this pid; this
// Rust source line 393
// only succeeds for a directory we own, so it can't be used to displace
// Rust source line 394
// another user's squatted path (in which case `create` below fails closed).
// Rust source line 401
/// Host endpoint that hands the in-sandbox validator the captured `O_PATH`
// Rust source line 402
/// descriptors for the writable binds.
// Rust source line 403
///
// Rust source line 404
/// Runs in-process: `spawn` starts a short-lived background **thread** (never a
// Rust source line 405
/// separate process) that listens on an owner-only `AF_UNIX` socket and serves
// Rust source line 406
/// the descriptors to **exactly one** client (the in-sandbox validator) via
// Rust source line 407
/// `SCM_RIGHTS`, then closes and removes the socket. The validator connects
// Rust source line 408
/// once, after bwrap has mounted the binds; `SCM_RIGHTS` keeps the descriptors
// Rust source line 409
/// alive in flight, so once the single send completes there is nothing left to
// Rust source line 410
/// serve. Holding the descriptors until that send keeps the captured inodes
// Rust source line 411
/// pinned (so they can't be recycled) up to the moment they're handed off.
// Rust source line 412
///
// Rust source line 413
/// It is owned by the per-command [`Sandbox`](crate::Sandbox); `Drop` wakes a
// Rust source line 414
/// still-blocked accept and removes the socket and its private directory (a
// Rust source line 415
/// no-op if the thread already tore them down). The socket is bind-mounted into
// Rust source line 416
/// the sandbox at [`Self::sandbox_socket_path`].
// Rust source line 425
/// Start serving `fds` (one per writable bind, in bind order). The caller
// Rust source line 426
/// must pass the same order to the launcher so each fd lines up with its
// Rust source line 427
/// bind-destination path.
// Rust source line 439
// The enclosing directory is already `0700`, so this is defense in depth:
// Rust source line 440
// connect permission on an `AF_UNIX` socket is governed by write
// Rust source line 441
// permission on the socket file, so keep it owner-only too.
// Rust source line 452
// `fds` is held until the single send below, keeping the
// Rust source line 453
// pinned inodes alive until they're handed to the validator.
// Rust source line 455
// Serve exactly one client: the in-sandbox validator connects
// Rust source line 456
// once. A second connection (e.g. the wake from `Drop`) is
// Rust source line 457
// distinguished by the `shutdown` flag and never served.
// Rust source line 473
// Close the listener and remove the socket so it can't be
// Rust source line 474
// connected to again. The directory is removed by `Drop`.
// Rust source line 499
// If the validator never connected (e.g. bwrap failed before the
// Rust source line 500
// launcher ran), the thread is still blocked in `accept`. Flag shutdown
// Rust source line 501
// and poke the socket so the accept returns and the thread exits without
// Rust source line 502
// serving the descriptors, then remove the socket and its private
// Rust source line 503
// directory (a no-op if the thread already removed the socket after its
// Rust source line 504
// single send).
// Rust source line 536
// The probe only answers "can a sandbox be created on this host at all", so
// Rust source line 537
// it runs a bare, representative sandbox: no writable grants, no protected
// Rust source line 538
// Git dirs, no proxy socket, and no `--chdir` into a command's working
// Rust source line 539
// directory. None of those affect createability, and binding them would make
// Rust source line 540
// the probe depend on per-command layout (e.g. a worktree under the `/tmp`
// Rust source line 541
// tmpfs that `--chdir` then can't reach).
// Rust source line 549
/// Check whether an OS sandbox can be created on this host for this policy.
// Rust source line 556
/// The host (Zed-side) socket paths for the in-sandbox bind validator.
// Rust source line 559
/// Host pathname of the listener the validator connects back to.
// Rust source line 561
/// In-sandbox path the host socket is bind-mounted to (where the validator
// Rust source line 562
/// actually connects).
// Rust source line 566
/// Build the final command line that runs `program` inside Bubblewrap.
// Rust source line 567
///
// Rust source line 568
/// `bridge_program` should be the current Zed executable; it is re-exec'd inside
// Rust source line 569
/// the sandbox as the launcher whenever bind validation and/or the
// Rust source line 570
/// restricted-network bridge are needed, running before the real command.
// Rust source line 571
///
// Rust source line 572
/// The host `proxy_socket_path` and `validation_socket` are each bind-mounted to
// Rust source line 573
/// a per-invocation path inside the sandbox, and those in-sandbox paths are
// Rust source line 574
/// handed to the launcher.
// Rust source line 601
// Every writable path must already exist: `bwrap` can't bind a nonexistent
// Rust source line 602
// source, and the command can't create it either (its parent is read-only
// Rust source line 603
// inside the sandbox). Callers hand us captured canonical paths whose
// Rust source line 604
// inodes were pinned at policy-construction time, so a missing path here
// Rust source line 605
// means the location vanished since capture. Never create it with the
// Rust source line 606
// agent's ambient permissions — recreating from path text would bind a
// Rust source line 607
// fresh, unapproved object in place of the pinned one (and historically
// Rust source line 608
// this materialized bogus paths, e.g. a granted *file* path springing into
// Rust source line 609
// existence as a directory). Running anyway would give the command silently
// Rust source line 610
// less access than it believes it has — so fail closed with a clear error.
// Rust source line 649
// Always route through the in-sandbox launcher, even when there are no
// Rust source line 650
// writable binds to validate and no restricted-network bridge: the launcher
// Rust source line 651
// is where the seccomp filter is installed on the untrusted command (see
// Rust source line 652
// `exec_command` / `run_bridge`). Absent fields are passed as the `-`
// Rust source line 653
// sentinel, and `run_launcher` then just installs the filter and `exec`s.
// Rust source line 656
// Field 1: validation socket (in-sandbox path) or sentinel.
// Rust source line 661
// Fields 2-3: bridge socket (in-sandbox path) + port, or sentinels.
// Rust source line 672
// Field 4: the writable bind-destination paths to validate (count, then
// Rust source line 673
// the paths), in the same order the host sends their fds.
// Rust source line 694
/// Handle a possible re-exec of this binary as the in-sandbox launcher (bind
// Rust source line 695
/// validator + network bridge). Does not return if it was invoked as one.
// Rust source line 710
/// A decoded in-sandbox launcher invocation (the `--zed-linux-sandbox-launcher`
// Rust source line 711
/// re-exec). All fields are produced by the trusted host side and parsed before
// Rust source line 712
/// any untrusted command runs.
// Rust source line 714
/// In-sandbox path of the validation socket, if bind validation is required.
// Rust source line 716
/// Writable bind-destination paths to validate, in the order the host sends
// Rust source line 717
/// their fds. Empty when validation isn't required.
// Rust source line 719
/// `(in-sandbox proxy socket path, loopback port)` if the restricted-network
// Rust source line 720
/// bridge is required.
// Rust source line 737
/// Parse an optional field encoded as either a real value or the `-` sentinel.
// Rust source line 798
/// The in-sandbox launcher entry point. Runs after bwrap's mounts and before the
// Rust source line 799
/// real command: it verifies the writable binds weren't redirected, optionally
// Rust source line 800
/// starts the restricted-network bridge, then runs the command. Never returns.
// Rust source line 804
// Fail closed: a redirected (or unverifiable) writable bind means the
// Rust source line 805
// command must not run at all.
// Rust source line 815
// No bridge to keep alive, so `exec` the command directly rather than
// Rust source line 816
// lingering as a parent process.
// Rust source line 821
/// Verify each writable bind resolves, inside the sandbox, to the exact inode the
// Rust source line 822
/// host captured. Receives the captured `O_PATH` fds over `socket_path` via
// Rust source line 823
/// `SCM_RIGHTS` (in the same order as `paths`), then compares `fstat(received
// Rust source line 824
/// fd)` against `lstat(mounted path)`. Both stats run in this process inside the
// Rust source line 825
/// sandbox, so the comparison needs no cross-namespace assumption about device
// Rust source line 826
/// numbers. Any mismatch — or any failure to obtain the expected number of fds —
// Rust source line 827
/// is an error (the caller fails closed).
// Rust source line 856
/// Build the seccomp-BPF program installed on the untrusted command before it
// Rust source line 857
/// runs. This is the syscall-level half of preventing session-IPC-socket
// Rust source line 858
/// sandbox escapes: a read-only bind mount does not stop `connect()` to a unix
// Rust source line 859
/// socket, so instead we stop the command from ever *obtaining* a non-IP socket.
// Rust source line 860
///
// Rust source line 861
/// The program (default action: allow):
// Rust source line 862
/// - `socket()` is denied (`EPERM`) unless the family is `AF_INET`/`AF_INET6`/
// Rust source line 863
///   `AF_NETLINK` — so no `AF_UNIX` (session IPC) or `AF_VSOCK` (VM host) sockets.
// Rust source line 864
/// - `socketpair()` is allowed only for `AF_UNIX` (a process-local pair that
// Rust source line 865
///   cannot reach anything outside the sandbox).
// Rust source line 866
/// - `io_uring_*` is denied, so its ring ops can't create/connect sockets
// Rust source line 867
///   without going through the filtered syscalls.
// Rust source line 868
/// - `ptrace`/`process_vm_*` are denied.
// Rust source line 869
///
// Rust source line 870
/// `connect`/`recvmsg`/`sendmsg`/`bind`/`listen`/`accept` stay allowed: with no
// Rust source line 871
/// way to create a forbidden socket (and — by fd hygiene — no forbidden fd
// Rust source line 872
/// inherited), there is nothing dangerous for them to act on, and blocking
// Rust source line 873
/// `connect` would break legitimate loopback/proxy use. Foreign-architecture
// Rust source line 874
/// syscalls are killed by seccompiler's arch check, closing the 32-bit-ABI
// Rust source line 875
/// (`socketcall`) bypass.
// Rust source line 876
///
// Rust source line 877
/// Returns `None` on an architecture seccompiler can't target (we ship on
// Rust source line 878
/// x86_64/aarch64, so that is not a configuration we run in practice).
// Rust source line 890
// `socket(domain, ...)`: deny unless `domain` (arg0, an `int` — compare the
// Rust source line 891
// low 32 bits) is an allowed IP/netlink family. The rule matches when the
// Rust source line 892
// family is none of the allowed ones, and a matched rule takes the deny
// Rust source line 893
// action; an allowed family matches no rule and falls through to `Allow`.
// Rust source line 914
// `socketpair(domain, ...)`: allow only `AF_UNIX`.
// Rust source line 925
// Unconditional denials (an empty rule chain always takes the match action).
// Rust source line 949
/// Install [`build_command_seccomp_program`] on the calling thread, which is
// Rust source line 950
/// about to become (or `exec` into) the untrusted command; the filter survives
// Rust source line 951
/// `exec`. `apply_filter` also sets `PR_SET_NO_NEW_PRIVS`. On an unsupported
// Rust source line 952
/// architecture there is no filter to install — log and proceed rather than
// Rust source line 953
/// break the sandbox on a platform we don't ship.
// Rust source line 967
/// Replace this process with the sandboxed command. Only returns (after logging)
// Rust source line 968
/// if `exec` itself fails.
// Rust source line 970
// Lock down socket/io_uring/ptrace syscalls right before handing control to
// Rust source line 971
// the untrusted command; the filter survives `exec`.
// Rust source line 1003
// The command runs under the syscall filter, installed in the child via
// Rust source line 1004
// `pre_exec` — *this* bridge process must NOT be filtered, since it keeps
// Rust source line 1005
// using `AF_UNIX` to reach the host proxy for every request the command
// Rust source line 1006
// makes. Build the program before the fork; the child only applies it.
// Rust source line 1016
// SAFETY: the closure runs in the forked child after `fork` and before
// Rust source line 1017
// `exec`. It only calls `seccompiler::apply_filter` (a `prctl` on a program
// Rust source line 1018
// built before the fork) — async-signal-safe and allocation-free.
// Rust source line 1051
/// Send `fds` over `stream` in a single message carrying one byte of payload and
// Rust source line 1052
/// the descriptors as `SCM_RIGHTS` ancillary data.
// Rust source line 1069
/// Receive the descriptors sent via `SCM_RIGHTS` on `stream`. They arrive with
// Rust source line 1070
/// `O_CLOEXEC` (via `MSG_CMSG_CLOEXEC`) so they don't leak into the command
// Rust source line 1071
/// that's `exec`'d after validation. The ancillary buffer is sized for the
// Rust source line 1072
/// protocol maximum ([`MAX_VALIDATED_BINDS`]); a sender exceeding it trips
// Rust source line 1073
/// `MSG_CTRUNC` and a mismatched count is rejected by the caller.
// Rust source line 1096
// SAFETY: the kernel installs each `SCM_RIGHTS` descriptor as a
// Rust source line 1097
// freshly-allocated, open fd in *our* table for this message
// Rust source line 1098
// (with `O_CLOEXEC` via `MSG_CMSG_CLOEXEC`), so it's valid and
// Rust source line 1099
// can't alias an fd we already hold. `nix`'s `ScmRights` does not
// Rust source line 1100
// take ownership of received fds (closing them is the caller's
// Rust source line 1101
// responsibility), so wrapping each exactly once here makes us
// Rust source line 1102
// their sole owner. Both hold for any peer, which is why this
// Rust source line 1103
// (and `recv_fds`) is sound as a safe fn rather than needing an
// Rust source line 1104
// `unsafe fn` precondition on the caller.
// Rust source line 1112
/// `(device, inode)` of the object an already-open descriptor refers to.
// Rust source line 1118
/// `(device, inode)` of `path` without following a final symlink.
// Rust source line 1120
// `symlink_metadata` is `lstat(2)` (it does not follow a final symlink).
