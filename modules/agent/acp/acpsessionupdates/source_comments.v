// SPDX-License-Identifier: Apache-2.0
// Original production documentation and rationale from crates/agent_servers/src/acp/session_updates.rs.
// V implementations and adapter contracts preserve the referenced behavior.
module acpsessionupdates

// Original source line 94
// Session IDs correlate concurrent creations. The wire carries no request ID

// Original source line 95
// on these notifications, so provisional ID reuse by the agent remains ambiguous.

// Original source line 96
// The new session's subagents, and theirs, are announced before their own traffic,

// Original source line 97
// so walking in order also collects that traffic, in the order it arrived.

// Original source line 191
/// Creates or patches a subagent session, so the connection applies it rather than

// Original source line 192
/// the parent thread.

// Original source line 251
// Zed can't render an unknown plan type, but it still replaces the plan with

// Original source line 252
// that ID.

// Original source line 309
// Delivery metadata must not patch retained payload fields.
