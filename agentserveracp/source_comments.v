// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comment tokens from the pinned Rust source.
module agentserveracp

// Rust source line 100.
// // Descendants can keep stdout or stderr open after the direct child exits.

// Rust source line 133.
// // The final attempt's typed error must remain authoritative for UI error classification.

// Rust source line 206.
// // Decode the recorded result even if process exit won the race with the SDK.

// Rust source line 207.
// // An unreadable protocolVersion yields Invalid params; other decode failures yield Parse error.

// Rust source line 242.
// /// Helper for flattening the nested `Result` shapes that come out of

// Rust source line 243.
// /// `entity.update(cx, |_, cx| fallible_op(cx))` into a single `Result<T,

// Rust source line 244.
// /// agent_client_protocol::Error>`.

// Rust source line 245.
// ///

// Rust source line 246.
// /// `anyhow::Error` values get converted via `agent_client_protocol::Error::from`, which

// Rust source line 247.
// /// downcasts an `agent_client_protocol::Error` back out of `anyhow` when present, so typed

// Rust source line 248.
// /// errors like auth-required survive the trip.

// Rust source line 266.
// /// Holds state needed by foreground work dispatched from background handler closures.

// Rust source line 273.
// // Legacy and ingress-only contexts do not track caller ownership of outgoing RPCs.

// Rust source line 275.
// /// A v1 agent may only send `subagent_update` after Zed advertises the `subagents`

// Rust source line 276.
// /// client capability. v2 includes subagents in every session.

// Rust source line 284.
// /// Work items sent from `Send` handler closures to the `!Send` foreground thread.

// Rust source line 364.
// // The SDK response can precede application of the old session's queued replay.

// Rust source line 521.
// /// The root of an announced child session controls when the child is addressable.

// Rust source line 533.
// /// In v2 each session, including each child, has its own replay_complete marker.

// Rust source line 534.
// /// In v1 only the load response separates history from current updates.

// Rust source line 548.
// /// Builds a v2 terminal-notification handler without selecting it for application connections.

// Rust source line 549.
// /// Other session updates remain unclaimed so later inbound handlers can process them.

// Rust source line 759.
// // The login runs in a terminal that outlives this task, so nothing here can hold

// Rust source line 760.
// // the installation lease for it.

// Rust source line 792.
// /// Agents report `-32002` for a session that is already gone, which `session/close` and

// Rust source line 793.
// /// `session/delete` treat as success.

// Rust source line 859.
// /// Applies a `subagent_update` received on `parent`'s stream. The first update for a

// Rust source line 860.
// /// session announces it: Zed creates its thread, routes the session's traffic on this

// Rust source line 861.
// /// connection, and hands the thread to the parent. Later updates patch the association.

// Rust source line 862.
// /// The update's `state` is left to the caller because v2 separates history from live

// Rust source line 863.
// /// state per session, whereas v1 uses the response as the boundary.

// Rust source line 881.
// // Announcing any other session this connection routes, including the parent itself,

// Rust source line 882.
// // would reparent it, so this also rules out cycles.

// Rust source line 934.
// // Unlike a session Zed opened, releasing a subagent must not close it: the agent

// Rust source line 935.
// // releases subagents when their parent closes.

// Rust source line 1008.
// // This is on the parent's stream. Historical grants and work state are

// Rust source line 1009.
// // never effective, even if the child has already finished its own replay.

// Rust source line 1025.
// // A child only sends current state after its own marker. Older agents

// Rust source line 1026.
// // may send historical snapshots instead, without a marker.

// Rust source line 1080.
// // Log the actual error we're returning — otherwise agents that hit an

// Rust source line 1081.
// // error path (e.g. unknown session) would see only the generic internal

// Rust source line 1082.
// // error returned over the wire with no trace of why on the client side.

// Rust source line 1301.
// // Complete accepted notifications in queue order before disconnect cleanup can run.
