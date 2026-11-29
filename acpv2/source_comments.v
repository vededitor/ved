// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed ACP v2; see docs/acpv2_upstream.json.
module acpv2

// Every production source comment is retained verbatim in this ledger.
// Adapted comments also accompany the executable continuations.

// acp/v2.rs:L45:C001
// /// The SDK reports JSON-RPC IDs with the v1 type, which allows `null`. It never assigns

// acp/v2.rs:L46:C002
// /// `null` to a request it sends and rejects incoming v2 requests that use it.

// acp/v2.rs:L196:C003
// /// An ACP v2 backend with auth, initial sessions/config and receipt-driven prompts.

// acp/v2.rs:L261:C004
// // Keep cleanup from killing the child before startup error arbitration can

// acp/v2.rs:L262:C005
// // distinguish a protocol rejection from a natural process exit.

// acp/v2.rs:L571:C006
// /// Dropping this acceptance RPC only requests RPC cancellation, not cancellation of

// acp/v2.rs:L572:C007
// /// accepted session work. Callers still own session registration and submission tracking.

// acp/v2.rs:L606:C008
// // An eagerly spawned child can publish before cancellation drops an unpolled caller.

// acp/v2.rs:L613:C009
// // Publication must precede caller-drop cancellation; early SDK cancellation is inert.

// acp/v2.rs:L849:C010
// /// `session/options` is still a draft, so Zed only uses it with the ACP beta flag.

// acp/v2.rs:L930:C011
// // Re-read dependent offers after each reply, but never fight the agent

// acp/v2.rs:L931:C012
// // by retrying a rejected or normalized default for the same option.

// acp/v2.rs:L1134:C013
// // For older agents that omit a marker, the response still

// acp/v2.rs:L1135:C014
// // certifies their replay. Don't clear current child state that

// acp/v2.rs:L1136:C015
// // arrived after a marker but before the response.

// acp/v2.rs:L1156:C016
// // RPC cancellation preserves its response. Keep the weak owner reserved until

// acp/v2.rs:L1157:C017
// // that response and preceding replay settle, without retaining an abandoned view.

// acp/v2.rs:L1395:C018
// // `apply_new_session_defaults` still runs after creation, so defaults the agent

// acp/v2.rs:L1396:C019
// // ignored here (for example, ones that depend on another option) get another chance.

// acp/v2.rs:L1453:C020
// // Traffic for the new session's subagents goes to their own threads,

// acp/v2.rs:L1454:C021
// // which the announcements before it created.

// acp/v2.rs:L1518:C022
// // Further requests must follow the creation acknowledgement, not await

// acp/v2.rs:L1519:C023
// // later SDK traffic inside its ordered response callback.

// acp/v2.rs:L1561:C024
// // Subagents are part of v2's baseline session model.

// acp/v2.rs:L1574:C025
// // The agent releases a subagent when its parent closes.

// acp/v2.rs:L1629:C026
// // Stop must not wake before the response's foreground barrier applies final updates.

// acp/v2.rs:L1711:C027
// // Only the agent knows which requests belong to the cancelled foreground work:

// acp/v2.rs:L1712:C028
// // requests for background work stay open, and the rest get `$/cancel_request`.

// acp/v2.rs:L1717:C029
// // V2 close cancels agent-owned work; disposing a view must only detach.

// acp/v2.rs:L1908:C030
// // List metadata is a snapshot, so null-valued keys are data.
