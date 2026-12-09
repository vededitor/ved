module sandboxhelper

// Rust line 1
//! The helper (`zed --zed-sandbox-linux-helper`), which becomes the parent of

// Rust line 2
//! the sandboxed command.

// Rust line 3
//!

// Rust line 4
//! Spawned by Zed with two inherited sockets: [`SETUP_FD`] carries the

// Rust line 5
//! [`HelperSetup`], and [`ATTACH_FD`] reaches the supervisor. It then:

// Rust line 6
//!

// Rust line 7
//! 1. creates user, mount, network and IPC namespaces. The mount namespace

// Rust line 8
//!    is a copy of the host's, made read-only: the kernel-enforced backstop

// Rust line 9
//!    for any write syscall the supervisor doesn't handle. Paths are the

// Rust line 10
//!    same inside and out. In the network namespace every address routes

// Rust line 11
//!    to loopback, and DNS sockets are created for the supervisor

// Rust line 12
//!    ([`crate::net`]).

// Rust line 13
//! 2. becomes a child subreaper, so every process the command spawns stays

// Rust line 14
//!    its descendant (that's how the supervisor tells them apart);

// Rust line 15
//! 3. forks the command, which drops all capabilities, installs the seccomp

// Rust line 16
//!    filter, hands the listener (and DNS sockets) to the supervisor and

// Rust line 17
//!    execs;

// Rust line 18
//! 4. serves the supervisor's requests for sockets in the namespace, while

// Rust line 19
//!    it waits for the command; then kills whatever it left running, and exits with

// Rust line 20
//!    its status.

// Rust line 42
/// Exit status for failures before the command runs (as with `env`/`bwrap`).

// Rust line 57
// SAFETY: Zed spawns the helper with exactly these two descriptors.

// Rust line 68
// SAFETY: getuid/getgid can't fail.

// Rust line 72
// SAFETY: plain unshare; we're single-threaded.

// Rust line 79
// Keep our own uid/gid inside. Capabilities come from having created the

// Rust line 80
// user namespace, and the command drops them.

// Rust line 88
// Nothing done here may propagate back to the host.

// Rust line 99
// SAFETY: plain prctl.

// Rust line 117
/// `SIGTERM` stops the whole execution: the command and everything it

// Rust line 118
/// spawned (which `SIGKILL`ing the helper alone would orphan). The handler

// Rust line 119
/// is installed without `SA_RESTART`, so it interrupts `waitpid`. The

// Rust line 120
/// command gets default dispositions back when it execs.

// Rust line 122
// SAFETY: plain old data.

// Rust line 126
// SAFETY: valid pointers to a sigaction we own.

// Rust line 145
// SAFETY: plain waitpid.

// Rust line 159
/// Kill everything the command left behind. As a subreaper we inherit each

// Rust line 160
/// orphan, so repeat until there are no children left.

// Rust line 162
// SAFETY: getpid can't fail.

// Rust line 167
// SAFETY: plain kill.

// Rust line 172
// SAFETY: plain waitpid.

// Rust line 188
// SAFETY: plain socket call.

// Rust line 191
// SAFETY: freshly created, owned here.

// Rust line 193
// SAFETY: `ifreq` is plain old data.

// Rust line 198
// SAFETY: SIOC[GS]IFFLAGS with a valid `ifreq`.

// Rust line 216
/// Serve the supervisor's requests for sockets in our namespace, on a thread

// Rust line 217
/// that leaves `SIGTERM` to the main one (where it interrupts `waitpid`).

// Rust line 219
// SAFETY: plain old data, initialized by sigemptyset.

// Rust line 221
// SAFETY: valid signal set pointers.

// Rust line 227
// The new thread inherits the blocked mask.

// Rust line 231
// SAFETY: as above.

// Rust line 254
// SAFETY: runs in the forked child before exec. The helper is

// Rust line 255
// single-threaded, so no lock can be held across the fork.

// Rust line 262
// From here on, opens go to the supervisor, which can't answer

// Rust line 263
// until it has the listener: send it before anything else.

// Rust line 264
// SAFETY: `attach` stays open in the child until exec (CLOEXEC).

// Rust line 276
// The supervisor has them now (they were close-on-exec in the command).

// Rust line 281
/// Clear every capability set. `exec` as a non-root uid already does this;

// Rust line 282
/// being explicit also covers a user running Zed as root.

// Rust line 299
// SAFETY: plain prctl; EINVAL past the last capability is expected.

// Rust line 302
// SAFETY: plain prctl.

// Rust line 321
// SAFETY: capset with a v3 header and two data words.
