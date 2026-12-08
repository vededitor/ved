// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxsupervisor

// Exact source comments, indexed to corresponding translated functions.
// Rust line 1
//! The supervisor process (`zed --zed-sandbox-linux-supervisor`).
// Rust line 2
//!
// Rust line 3
//! One per [`SandboxContext`](crate::SandboxContext). The main thread polls:
// Rust line 4
//! - the control socket from Zed ([`CONTROL_FD`]): requests, prompt replies;
// Rust line 5
//! - pending attach sockets, each waiting for one helper's listener fd;
// Rust line 6
//! - seccomp listeners, one per running execution, for when it ends.
// Rust line 7
//!
// Rust line 8
//! Each execution's notifications are received and handled by its own
// Rust line 9
//! [`Receivers`].
// Rust line 10
//!
// Rust line 11
//! A notification can only arrive on the listener of the filter that trapped
// Rust line 12
//! it, so the listener identifies the sandbox; nothing the sandboxed process
// Rust line 13
//! sends can claim another identity.
// Rust line 14
//!
// Rust line 15
//! The process exits when Zed shuts down the control socket. Listeners close
// Rust line 16
//! with it, after which every trapped syscall fails with `ENOSYS`.
// Rust line 41
/// Per execution.
// Rust line 43
/// Idle receivers beyond this many exit.
// Rust line 46
// From <linux/seccomp.h>.
// Rust line 78
/// One running command (and everything it spawns).
// Rust line 84
/// The root of its mount namespace, once opened.
// Rust line 89
/// The threads answering one execution's notifications, as leader and
// Rust line 90
/// followers: one thread at a time waits on the listener, and once it
// Rust line 91
/// receives a notification it leaves the waiting to another and handles the
// Rust line 92
/// notification itself. Answering on the receiving thread saves a hand-off
// Rust line 93
/// and lets the kernel wake it synchronously when the next notification
// Rust line 94
/// arrives. Handling can block (a prompt, a FIFO, a slow filesystem), so a
// Rust line 95
/// thread is added whenever none is left to wait.
// Rust line 99
/// Threads not handling a notification.
// Rust line 136
// SAFETY: one valid pollfd.
// Rust line 149
// Every task under this filter has exited.
// Rust line 164
/// What [`Shared::ask`] concluded.
// Rust line 167
/// Another prompt to the same handler finished while this one waited;
// Rust line 168
/// re-evaluate the (possibly extended) policy before asking.
// Rust line 172
/// The prompts of one handler in one sandbox, shown one at a time.
// Rust line 173
///
// Rust line 174
/// While one is open, an identical request waits for and shares its
// Rust line 175
/// decision; any other request waits for it to finish and then retries, so
// Rust line 176
/// it sees rules the first one remembered.
// Rust line 186
/// Number of prompts finished so far.
// Rust line 188
/// Recent `(prompt number, requests, decision)`, for identical requests
// Rust line 189
/// that waited on them.
// Rust line 204
/// State workers share with the main thread.
// Rust line 214
/// `/`, opened once.
// Rust line 220
// SEQPACKET sends are atomic, so workers and the main thread can
// Rust line 221
// share the socket.
// Rust line 227
/// Ask Zed's `handler` whether to allow `requests`, through the
// Rust line 228
/// handler's [`PromptQueue`]. Blocks until it answers, or the syscall is
// Rust line 229
/// abandoned (`still_valid` turns false). There is no time limit: the
// Rust line 230
/// handler may be waiting on a person.
// Rust line 231
/// Rules the handler asks to remember are added to the sandbox's policy
// Rust line 232
/// before any waiting request wakes up.
// Rust line 335
/// Whether `request` is allowed, asking its handler if the policy says
// Rust line 336
/// so. Denials are reported.
// Rust line 351
// Re-check the policy, which may now decide.
// Rust line 363
/// Tell Zed a policy rule (or a handler) denied an operation.
// Rust line 388
// Relays write to sockets whose peer may be gone: that's an error to
// Rust line 389
// handle, not a reason to die.
// Rust line 390
// SAFETY: plain signal disposition change.
// Rust line 396
// SAFETY: Zed spawns the supervisor with exactly this descriptor.
// Rust line 431
/// Attach sockets whose helper hasn't sent its listener yet.
// Rust line 433
/// Running executions. Each holds its own reference to its sandbox, so
// Rust line 434
/// destroying a sandbox doesn't strand its commands.
// Rust line 443
// Only for hang-ups: receivers take the notifications.
// Rust line 449
// SAFETY: a valid array of pollfds.
// Rust line 464
// Walk backwards so removals don't shift indices still to visit.
// Rust line 467
// Every task under this filter has exited.
// Rust line 479
// Wake the receiver that answers on the target's
// Rust line 480
// CPU right away (Linux 6.6). Older kernels refuse the
// Rust line 481
// flag, which only costs that optimization.
// Rust line 482
// SAFETY: SET_FLAGS takes the flags by value.
// Rust line 496
// From now on the helper serves socket requests
// Rust line 497
// on the attach socket.
// Rust line 506
// The helper exited (or misbehaved) before attaching. Its
// Rust line 507
// command never ran, since it attaches before exec.
// Rust line 518
/// Handle one control message. Returns `false` once Zed has gone away.
// Rust line 602
/// Files the execution's processes hold open with access `policy` no longer
// Rust line 603
/// grants.
