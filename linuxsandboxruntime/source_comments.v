// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxruntime

// Exact source comments, indexed to corresponding translated functions.
// Rust line 1
//! Linux sandboxing by syscall interception.
// Rust line 2
//!
// Rust line 3
//! - [`SandboxContext`] owns a supervisor process (this binary, re-executed
// Rust line 4
//!   with a hidden flag).
// Rust line 5
//! - [`SandboxContext::create_sandbox`] registers a [`SandboxPolicy`] with
// Rust line 6
//!   the supervisor. [`Sandbox::update_policy`] replaces it while commands
// Rust line 7
//!   run.
// Rust line 8
//! - [`Sandbox::execute`] spawns the helper (also this binary), which sets up
// Rust line 9
//!   namespaces, installs a seccomp filter whose notifications go to the
// Rust line 10
//!   supervisor, and runs the command.
// Rust line 11
//!
// Rust line 12
//! The sandbox sees the host filesystem at the same paths, mounted read-only.
// Rust line 13
//! Every open and every write-intent syscall goes to the supervisor, which
// Rust line 14
//! checks the policy and performs the operation itself.
// Rust line 15
//!
// Rust line 16
//! Each command gets a network namespace from which nothing outside is
// Rust line 17
//! reachable; the supervisor answers its DNS queries and relays the TCP
// Rust line 18
//! connections and UDP flows the policy allows (see `net.rs`).
// Rust line 19
//!
// Rust line 20
//! The binary must call [`run_hidden_entrypoint_if_invoked`] first thing in
// Rust line 21
//! `main`.
// Rust line 62
/// A command to run inside a sandbox.
// Rust line 71
/// Answers one [`AccessRequest`] passed to a [`Handler`]. Answer from any
// Rust line 72
/// thread, at any time.
// Rust line 73
///
// Rust line 74
/// Every request must be answered with [`Responder::respond`]: a decision
// Rust line 75
/// usually also remembers a rule, and silently dropping the responder would
// Rust line 76
/// lose that. Dropping it unanswered is treated as a bug: it panics in debug
// Rust line 77
/// builds, and logs a warning and denies in release builds. Dropping is fine
// Rust line 78
/// once [`Responder::is_cancelled`] is true, or while unwinding from a panic
// Rust line 79
/// (both deny).
// Rust line 94
/// Whether the blocked syscall was abandoned (e.g. the process was
// Rust line 95
/// killed) or timed out, so an answer would no longer have any effect.
// Rust line 128
// Deny before panicking, so the syscall isn't left blocked: prompts
// Rust line 129
// have no time limit.
// Rust line 140
/// Every sandbox's handlers, by the id the supervisor refers to them with.
// Rust line 152
/// Unanswered prompts, so a cancellation can reach their responders.
// Rust line 165
/// The id of `handler` for `sandbox`, reusing the existing one if it was
// Rust line 166
/// registered before.
// Rust line 186
/// Drop `sandbox`'s handlers except those in `keep`.
// Rust line 213
/// The supervisor is gone: no answer can have an effect any more.
// Rust line 221
/// Run the supervisor or helper if this process was started as one; never
// Rust line 222
/// returns in that case. Call before anything else in `main`: the helper's
// Rust line 223
/// command line must not be interpreted as the host program's own.
// Rust line 236
/// The supervisor process's main loop. Expects its control socket at fd 3.
// Rust line 241
/// Owns the supervisor process. Dropping it stops the supervisor; commands
// Rust line 242
/// still running then fail every trapped syscall with `ENOSYS`.
// Rust line 259
/// Start a supervisor by re-executing the current binary.
// Rust line 265
/// Start a supervisor using `executable`, which must call
// Rust line 266
/// [`run_hidden_entrypoint_if_invoked`].
// Rust line 310
// Dropping `sandbox` on an error below cleans up its directory and
// Rust line 311
// handlers without asking the supervisor to destroy it.
// Rust line 356
// An unknown (or another sandbox's) handler, e.g. one a policy
// Rust line 357
// update just removed: deny.
// Rust line 385
// A panicking handler drops the responder while unwinding,
// Rust line 386
// which denies; keep this thread alive for everyone else.
// Rust line 406
// Fail anyone still waiting for a response.
// Rust line 435
// The supervisor exits on EOF. Shut down rather than close: the
// Rust line 436
// control thread (and any unanswered prompt) shares the socket.
// Rust line 437
// SAFETY: shutdown on a socket we own.
// Rust line 450
/// A policy registered with the supervisor. Commands run in it share the
// Rust line 451
/// policy (and its updates), but each gets its own namespaces.
// Rust line 452
///
// Rust line 453
/// Each sandbox has a private temporary directory, passed to commands as
// Rust line 454
/// `TMPDIR` and usable (read, write, connect) regardless of the policy.
// Rust line 455
/// Device files commands commonly need (`/dev/null`, terminals, ...) are readable and writable
// Rust line 456
/// unless the policy says otherwise.
// Rust line 461
/// Whether the supervisor knows about this sandbox.
// Rust line 465
/// Device files a sandbox may use unless its policy overrides them.
// Rust line 482
/// Call `handler` whenever the policy, or an [`Access::Ask`] handler,
// Rust line 483
/// denies an operation in this sandbox (after the syscall has failed).
// Rust line 484
/// Like handlers, it runs on a background thread shared by every
// Rust line 485
/// sandbox in the context and must return promptly. Replaces any
// Rust line 486
/// previous one.
// Rust line 495
/// Replace the policy, including any rules handlers asked to remember.
// Rust line 496
/// Applies to every operation from now on, including in commands already
// Rust line 497
/// running; descriptors they already hold keep working, and are returned
// Rust line 498
/// if the new policy wouldn't grant them.
// Rust line 512
/// The policy as the supervisor enforces it, registering its handlers:
// Rust line 513
/// default devices first (so the policy can override them), the
// Rust line 514
/// temporary directory last (so it can't).
// Rust line 515
///
// Rust line 516
/// Handlers no longer referenced are dropped, which denies any prompt
// Rust line 517
/// still waiting on them.
// Rust line 547
/// Spawn `command` in this sandbox with inherited stdio.
// Rust line 552
/// Prepare `command` without spawning it. The supervisor is told about
// Rust line 553
/// the execution now; if it's never spawned, the supervisor forgets it
// Rust line 554
/// once the returned value is dropped.
// Rust line 556
// The helper hands its seccomp listener to the supervisor over this
// Rust line 557
// pair; the supervisor learns which sandbox it belongs to from the
// Rust line 558
// request that delivered the other end.
// Rust line 571
// The setup message sits in the socket buffer until the helper reads
// Rust line 572
// it, so it can be sent before spawning.
// Rust line 603
// Only now: the destroy round trip went through the control thread
// Rust line 604
// after every denial the supervisor sent before it, so all of them
// Rust line 605
// have been delivered.
// Rust line 620
/// A sandboxed command that hasn't been spawned yet. Configure stdio through
// Rust line 621
/// [`SandboxedCommand::command_mut`]; don't change its program or arguments.
// Rust line 680
/// Arrange for each `(fd, number)` to be inherited by `command` at `number`.
// Rust line 681
/// Returns the descriptors the caller must keep open until spawning.
// Rust line 683
// Move every source above the target range first, so one `dup2` can't
// Rust line 684
// clobber another source.
// Rust line 692
// SAFETY: only async-signal-safe `dup2` calls between fork and exec.
// Rust line 696
// `dup2` leaves the new descriptor without CLOEXEC.
