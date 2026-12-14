// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxprotocol

//! Messages between Zed, the supervisor and the helper.
//!
//! Every channel is an anonymous `SOCK_SEQPACKET` socketpair, so each message
//! is one packet: a JSON body plus any descriptors as `SCM_RIGHTS`. Packets
//! are capped by the socket buffer (~200 KiB by default), so larger bodies
//! (e.g. a big environment) travel in a memfd passed as the first fd.
//!
//! ```text
//! Zed    <--control-->  supervisor  ZedMessage / SupervisorMessage
//! Zed    --setup----->  helper      HelperSetup (once)
//! helper --attach---->  supervisor  AttachInfo + the seccomp listener (once)
//! helper <-attach---->  supervisor  FactoryRequest / FactoryResponse (then)
//! ```
/// Appended to the sandbox's policy before the syscall is answered.
/// `sandbox` is chosen by Zed, so it can register the policy's handlers
/// under it before the supervisor can ask any of them.
/// Descriptors: the supervisor's end of a fresh attach socketpair, whose
/// other end goes to the helper of one execution in `sandbox`.
/// The syscall behind a prompt was abandoned or timed out; a reply is no
/// longer needed.
/// The handler (in Zed's table) that decides.
/// An operation the policy, or a handler answering an [`Access::Ask`],
/// denied.
///
/// [`Access::Ask`]: crate::Access::Ask
/// What the denied syscall needed that wasn't granted.
/// The thread that made the syscall.
/// A file a sandboxed process still has open with access the current policy
/// no longer grants. Revoking a grant never affects open descriptors.
/// Sent by the helper's command (before it execs) with its seccomp listener,
/// followed by the sandbox's DNS sockets.
/// Every process of the execution descends from the helper, which is a
/// child subreaper.
/// Asks the helper for a socket in the sandbox's network namespace, where
/// only it can create them, or for a duplicate of a descriptor of one of its
/// processes. Answered with a [`FactoryResponse`], carrying the socket if
/// there was one.
/// Fetching a descriptor is `pidfd_getfd(2)`, which the kernel gates on
/// ptrace access. The supervisor may be denied that as a mere sibling of
/// the command (by Yama's `ptrace_scope`, or AppArmor's restriction of
/// unprivileged user namespaces), so it asks the helper, every command's
/// parent, instead.
/// Everything the helper needs to set up the sandbox and run the command.
/// Receive one message. `Ok(None)` means the peer closed the channel.
// SAFETY: the kernel installed each received descriptor
// fresh in our table; we take sole ownership here.
// SAFETY: valid NUL-terminated name.
// SAFETY: a freshly returned descriptor that nothing else owns.
