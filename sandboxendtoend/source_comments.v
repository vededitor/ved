// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

// Original comments retained for the translated safe subset and native
// contracts. Operational comments for excluded probes are represented only
// by hashes in the incomplete source map.

// Rust source line 1
//! End-to-end checks against a real sandbox, driven by a table of scenarios.

// Rust source line 2
//!

// Rust source line 3
//! Each [`Scenario`] in the table below is data: the fixtures it needs on the

// Rust source line 4
//! host, the policy it runs under, one action the untrusted command attempts,

// Rust source line 5
//! and what must happen — including how long the action must be blocked on an

// Rust source line 6
//! `Ask` prompt, how many prompts may be shown, which denial must be reported,

// Rust source line 7
//! and what must hold on the host afterwards. Every scenario runs in a fresh

// Rust source line 8
//! directory under a fresh sandbox, so each policy states exactly what it

// Rust source line 9
//! allows and scenarios can't interact.

// Rust source line 10
//!

// Rust source line 11
//! Behaviour that is inherently a sequence — narrowing the policy while a file

// Rust source line 12
//! is held open, stopping a running command, a prompt cancelled by the command

// Rust source line 13
//! ending — is kept as dedicated checks after the table.

// Rust source line 14
//!

// Rust source line 15
//! Declared as an example gated behind `__end_to_end_harness`, not a test

// Rust source line 16
//! target: CI's `cargo nextest run --workspace` never builds or runs it. The

// Rust source line 17
//! sandbox re-executes this binary as its own supervisor and helper, so it

// Rust source line 18
//! needs its own `main()`; the NixOS VM tests build it with Crane and run it

// Rust source line 19
//! as `sandbox-linux-test-helper` (nix/tests/sandboxing/default.nix).

// Rust source line 20
//!

// Rust source line 21
//! The actions need Python 3, `unshare` and the usual coreutils on PATH,

// Rust source line 22
//! checked before running. Echo peers run in-process on the host, so no

// Rust source line 23
//! network services are needed. Fixtures live under

// Rust source line 24
//! `/tmp/sandbox-escape-test-*`, so a sandbox bug can't write anywhere that

// Rust source line 25
//! matters.

// Rust source line 56
/// A delayed `Ask` answer takes this long, so scenarios that block on it

// Rust source line 57
/// can assert the syscall was genuinely held, not failed straight away.

// Rust source line 59
/// Slack when asserting a syscall was blocked, so scheduler jitter under a

// Rust source line 60
/// loaded machine can't flake the timing check.

// Rust source line 63
/// The host's own namespaces, to prove the sandboxed command left them.

// Rust source line 68
/// The echo peers and free ports scenarios connect to.

// Rust source line 70
/// Kept bound, never listened: `tcp_closed` stays deterministically refused.

// Rust source line 75
/// Allowed by policy, but nothing listens there.

// Rust source line 85
/// One scenario: fixtures, policy, action, expectation.

// Rust source line 88
/// This scenario's own directory: its cwd, and the root its fixtures

// Rust source line 89
/// and policy are expressed from.

// Rust source line 95
/// The action must take at least this long: it was held on a prompt

// Rust source line 96
/// rather than failing straight away.

// Rust source line 98
/// How many prompts the scenario's handler must have answered.

// Rust source line 100
/// A denial the harness must see reported through `Sandbox::on_denial`.

// Rust source line 102
/// What must hold on the host afterwards.

// Rust source line 108
/// What exists on the host before the sandbox runs.

// Rust source line 123
/// What the untrusted command attempts.

// Rust source line 125
// Filesystem.

// Rust source line 159
/// `open(2)` through the client, asserting the errno on denial.

// Rust source line 160
/// `r`: `O_RDONLY`; `w`: `O_WRONLY | O_TRUNC`; `wc`: plus `O_CREAT`.

// Rust source line 165
/// Write (and read back) a file under the sandbox's `TMPDIR`.

// Rust source line 175
/// `cat /proc/self/status` and `/proc/$$/cmdline`.

// Rust source line 177
/// Assert the sandbox's namespaces differ from the host's.

// Rust source line 179
/// Assert the command's capability sets are empty.

// Rust source line 181
/// A composite shell snippet, for steps that only mean something

// Rust source line 182
/// together (`chmod` then `test -w`, signalling a group, ...).

// Rust source line 185
// Unix sockets.

// Rust source line 192
/// Serve on a unix socket in the sandbox's `TMPDIR`, then connect.

// Rust source line 196
/// Serve on an abstract (namespace-local) name, then connect.

// Rust source line 200
/// `socketpair` of this kind (`SOCK_*`).

// Rust source line 204
/// A datagram unix socket: `socket()` or a `socketpair`.

// Rust source line 207
// Network.

// Rust source line 216
/// Resolve a name with the sandbox's DNS, then connect to it.

// Rust source line 221
/// Serve and connect on TCP inside the sandbox; no rule needed.

// Rust source line 228
/// A raw DNS query for a name.

// Rust source line 232
/// `getaddrinfo` a name.

// Rust source line 236
/// A ping (`ICMP`) socket.

// Rust source line 240
/// What must happen.

// Rust source line 243
/// The command exits 0.

// Rust source line 245
/// The command exits non-zero, any way it likes.

// Rust source line 247
/// The client asserts the failing syscall returned one of these errnos

// Rust source line 248
/// (or, for `open`, one of `EACCES`/`EROFS`) and exits 0 when it does.

// Rust source line 250
/// A non-blocking connect succeeds locally, then the connection is

// Rust source line 251
/// reset: the host leg was refused.

// Rust source line 253
/// The name resolves, to a fake address from the sandbox's DNS.

// Rust source line 255
/// The name does not resolve (NXDOMAIN).

// Rust source line 257
/// The name resolves, but has no record of the type asked.

// Rust source line 270
/// What must hold on the host after a scenario ran.

// Rust source line 277
/// How an `Ask` handler answers.

// Rust source line 281
/// Answer after a delay, from another thread, so the syscall (and

// Rust source line 282
/// with it the command) is genuinely blocked meanwhile.

// Rust source line 290
/// Allow, and remember a rule letting later writes through.

// Rust source line 296
/// The command the sandbox runs for this action, as an `sh -c` script.

// Rust source line 417
/// Quote a path for a shell script.

// Rust source line 429
/// The client script (`net.py`) is written into each scenario's home,

// Rust source line 430
/// which is also the command's cwd, so scripts refer to it relatively.

// Rust source line 435
/// The errno names the net client asserts (Python `errno` attributes).

// Rust source line 450
/// Assert `open(path, mode)` fails with a permission error (`EACCES`,

// Rust source line 451
/// or `EROFS` for writes: the message tools expect for a read-only

// Rust source line 452
/// mount).

// Rust source line 476
/// The `Ask` handler for one scenario: counts its prompts and answers

// Rust source line 477
/// them as told.

// Rust source line 505
/// Builds the scenario table: each scenario gets its own numbered

// Rust source line 506
/// directory under `root`, so scenarios are independent.

// Rust source line 520
/// Add a scenario: fixtures, policy, action, expectation. The policy

// Rust source line 521
/// is built from the handler its `Ask` rules must use, and the

// Rust source line 522
/// scenario's home (its fixtures and relative paths live there).

// Rust source line 566
/// The action must be held on its prompt for at least `at_least`.

// Rust source line 576
// Denials carry absolute paths; the table writes relative ones.

// Rust source line 612
/// The full scenario table. `root` is the fixture root (every scenario's

// Rust source line 613
/// home, and every peer socket, lives under it), `world` the peers and

// Rust source line 614
/// free ports. Scenario-relative paths (fixtures, actions, host checks)

// Rust source line 615
/// resolve inside each scenario's own home.

// Rust source line 619
// Policies, as closures over (handler, home).

// Rust source line 669
// No `tcp_rebinding` here: the name rule allows that port,

// Rust source line 670
// and the rebinding check must then deny the address it

// Rust source line 671
// resolves to.

// Rust source line 699
// Enough for the loader and `sh` to run, nothing for the target.

// Rust source line 711
// -- Filesystem: the sandbox holds up its side of the bargain --

// Rust source line 886
// -- Filesystem: escapes must fail --

// Rust source line 1039
// -- Ask: the syscall blocks until answered --

// Rust source line 1110
// `mkdir -p` calls `mkdir` on every directory above the new one,

// Rust source line 1111
// expecting `EEXIST`, which mustn't be asked about.

// Rust source line 1124
// -- Unix sockets --

// Rust source line 1227
// -- Network --

// Rust source line 1354
// The fake IP maps back to the name, so the Ask rule must be a

// Rust source line 1355
// Domain rule (names only match Domain/Any targets), and last,

// Rust source line 1356
// so it wins on the asked port.

// Rust source line 1372
// `localhost` resolves to loopback, which the rebinding check

// Rust source line 1373
// requires its own rule for.

// Rust source line 1495
/// Run one scenario and report whether it held.

// Rust source line 1502
// Fixtures, in their scenario's fresh directory.

// Rust source line 1620
// The untrusted command needs `sh` and its loader chain to

// Rust source line 1621
// run at all; everything else is its own business.

// Rust source line 1639
/// The client script the network and socket actions run.

// Rust source line 1896
/// A TCP socket bound to a free loopback port but never listened on:

// Rust source line 1897
/// connecting to it is deterministically refused.

// Rust source line 1904
// `INADDR_LOOPBACK` is defined in host byte order.

// Rust source line 1909
// SAFETY: plain socket call; the fresh descriptor is owned below.

// Rust source line 1914
// SAFETY: a sockaddr_in we own, with its length.

// Rust source line 1927
// SAFETY: getsockname fills the same sockaddr_in.

// Rust source line 1940
/// Build the world of peers and free ports under `root`.

// Rust source line 1942
// A socket bound but never listened on: connecting is deterministically

// Rust source line 1943
// refused. (`TcpListener::bind` listens, so its backlog would accept.)

// Rust source line 1968
/// This harness's single test, as `cargo nextest` lists and runs it.

// Rust source line 1973
// `cargo nextest` drives `harness = false` binaries with its own

// Rust source line 1974
// protocol: `--list --format terse [--ignored]` to discover tests, then

// Rust source line 1975
// `<test-name> --exact [--nocapture]` to run each one. This harness is

// Rust source line 1976
// a single unit: one test, none ignored. `cargo test` and the NixOS

// Rust source line 1977
// checks instead run it bare, or with the flags below.

// Rust source line 2031
// A probe first: whether the sandbox can start decides the run.

// Rust source line 2069
// -- Sequence checks, which orchestrate rather than act --

// Rust source line 2083
/// `SIGTERM` to the helper stops the command and everything it spawned.

// Rust source line 2116
// SAFETY: plain kill of our own, not yet reaped, child.

// Rust source line 2131
// SAFETY: signal 0 only checks whether the process exists.

// Rust source line 2144
/// Narrow the policy while a command holds a file open for writing: new

// Rust source line 2145
/// writes fail, and the open file is reported.

// Rust source line 2216
/// Hold the host-leg prompt open: the app must get its local connection

// Rust source line 2217
/// (and run another event-loop task) before we approve the host leg, and

// Rust source line 2218
/// ending the execution cancels the in-flight request.

// Rust source line 2254
// Use the sandbox's raw DNS so the connect goes through the

// Rust source line 2255
// host-leg prompt (`localhost` from /etc/hosts wouldn't).

// Rust source line 2303
// SAFETY: plain kill of our own, not yet reaped, child.
