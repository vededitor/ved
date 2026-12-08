// SPDX-License-Identifier: GPL-3.0-or-later
module acpthreadsubagents

// Exact production comments from crates/acp_thread/src/subagents.rs.

// Rust line 7
/// What a parent ACP session has reported about a subagent session it owns.

// Rust line 10
/// The parent's label for the subagent, which can differ from the subagent's own title.

// Rust line 13
/// Whether Zed may cancel the subagent's current work.

// Rust line 15
/// The subagent's working directory, if the parent reported one. Otherwise the

// Rust line 16
/// subagent inherits its parent's.

// Rust line 18
/// The subagent's additional directories, if the parent reported them. Otherwise the

// Rust line 19
/// subagent inherits its parent's.

// Rust line 24
/// Omitted fields stay unchanged and `null` clears them. `state` is not stored here:

// Rust line 25
/// it is the subagent's activity, which lives on the subagent's own thread.

// Rust line 50
/// The subagent's working directories, with the cwd first. Each field the parent

// Rust line 51
/// hasn't reported is inherited from the parent's own working directories.

// Rust line 72
/// Association metadata is not carried over: Zed does not use it, and v1 replaces it

// Rust line 73
/// where v2 patches it by key.

// Rust line 111
/// v1 types these paths as plain paths, but the subagents RFD requires them to be absolute.

// Rust line 112
/// Like a malformed v2 field, a relative one is ignored.

// Rust line 122
/// The subagents RFD gives the v1 snapshot the same wire shape as the v2 `state_update`,

// Rust line 123
/// so converting through JSON keeps unknown states and stop reasons intact.
