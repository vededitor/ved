// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed ACP v1; see docs/acpv1_upstream.json.
module acpv1

// Every source comment outside the excluded inline test modules is
// retained here. Adapted comments also accompany the executable logic.

// acp/v1.rs:L87:C001
// /// Whether Zed advertised the subagents capability on this connection.

// acp/v1.rs:L197:C002
// /// Sends `request` and returns its response. Once the response arrives, the agent's later

// acp/v1.rs:L198:C003
// /// messages wait until `applied` resolves, so none of them is applied before the caller has

// acp/v1.rs:L199:C004
// /// applied the response. The subagents RFD makes a replaying load's response a boundary:

// acp/v1.rs:L200:C005
// /// replayed subagent state before it is history, and current state after it is not.

// acp/v1.rs:L212:C006
// // The caller releases by sending or by dropping its sender.

// acp/v1.rs:L218:C007
// // As with `block_task`, dropping the caller cancels the request.

// acp/v1.rs:L443:C008
// // Each handler forwards its inputs onto the foreground dispatch queue.

// acp/v1.rs:L444:C009
// // The SDK requires the closure to be `Send`, so we move a clone of

// acp/v1.rs:L445:C010
// // `dispatch_tx` into each one.

// acp/v1.rs:L468:C011
// // --- Request handlers (agent→client) ---

// acp/v1.rs:L505:C012
// // --- Notification handlers (agent→client) ---

// acp/v1.rs:L556:C013
// /// Binds supported v2 client handlers to the existing foreground owners.

// acp/v1.rs:L557:C014
// /// This does not change the protocol used by the connection's transport.

// acp/v1.rs:L702:C015
// // Use the one the agent provides if we have one

// acp/v1.rs:L704:C016
// // Otherwise, just use the name

// acp/v1.rs:L731:C017
// // TODO: Remove this override once Google team releases their official auth methods

// acp/v1.rs:L968:C018
// /// `session/options` is still a draft, so Zed only uses it with the ACP beta flag.

// acp/v1.rs:L978:C019
// /// `rpc_call` gets a receiver that resolves once its response has been applied, and

// acp/v1.rs:L979:C020
// /// holds the agent's later messages until then (see `ordered_response`). With

// acp/v1.rs:L980:C021
// /// `replays_history`, the response ends a history replay.

// acp/v1.rs:L998:C022
// // Active callers share the thread; an abandoned operation must finish

// acp/v1.rs:L999:C023
// // before a replacement can receive notifications under the same ID.

// acp/v1.rs:L1048:C024
// // Entity-release effects may not have run yet when a view reopens.

// acp/v1.rs:L1092:C025
// // The connection owns this task, so retaining the thread (which owns the

// acp/v1.rs:L1093:C026
// // connection) here would keep both alive after all callers abandon the load.

// acp/v1.rs:L1116:C027
// // Do not let replay from a failed load reach its replacement.

// acp/v1.rs:L1157:C028
// // Closing needs the agent's response, so its later messages must flow.

// acp/v1.rs:L1206:C029
// // Retry deferred or reset defaults after dependent changes, but

// acp/v1.rs:L1207:C030
// // do not repeat an attempt in the same state if defaults conflict.

// acp/v1.rs:L1355:C031
// /// Used to support the _meta method prior to stabilization

// acp/v1.rs:L1416:C032
// // The default-application pass below still runs, so defaults the agent ignored

// acp/v1.rs:L1417:C033
// // here (for example, ones that depend on another option) get another chance.

// acp/v1.rs:L1462:C034
// // Early SDK cancellation is not latched, so arm caller-drop cleanup

// acp/v1.rs:L1463:C035
// // only after the prepared request's publishing call returns.

// acp/v1.rs:L1540:C036
// // ACP doesn't currently support per-session prompt capabilities or changing capabilities dynamically.

// acp/v1.rs:L1800:C037
// // Temporary workaround until the following PR is generally available:

// acp/v1.rs:L1801:C038
// // https://github.com/google-gemini/gemini-cli/pull/6656

// acp/v1.rs:L10335:C039
// // ---------------------------------------------------------------------------

// acp/v1.rs:L10336:C040
// // Handler functions dispatched from background handler closures to the

// acp/v1.rs:L10337:C041
// // foreground thread via the ForegroundWork channel.

// acp/v1.rs:L10338:C042
// // ---------------------------------------------------------------------------

// acp/v1.rs:L10556:C043
// // A v1 subagent has no stream or prompt response of its own that reports its

// acp/v1.rs:L10557:C044
// // activity, so the parent's snapshot is the only source.

// acp/v1.rs:L10571:C045
// // Extract everything we need from the session while briefly borrowing.

// acp/v1.rs:L10599:C046
// // Borrow is dropped here.

// acp/v1.rs:L10601:C047
// // Apply mode/config/session_list updates without holding the borrow.

// acp/v1.rs:L10632:C048
// // Abandoned loads can keep replaying until their wire operation settles.

// acp/v1.rs:L10659:C049
// // Pre-handle: if a ToolCall carries terminal_info, create/register a display-only terminal.

// acp/v1.rs:L10697:C050
// // Forward the update to the acp_thread as usual.

// acp/v1.rs:L10710:C051
// // Post-handle: stream terminal output/exit if present on ToolCallUpdate meta.

// acp/v1.rs:L10763:C052
// /// The subagents RFD runs a subagent's terminal that has no `cwd` in the subagent's own

// acp/v1.rs:L10764:C053
// /// working directory.

// acp/v1.rs:L10926:C054
// // v1 exit codes are unsigned, so a negative platform code (such as a Windows NTSTATUS)

// acp/v1.rs:L10927:C055
// // keeps the 32-bit pattern that v1 Agents have always received.
