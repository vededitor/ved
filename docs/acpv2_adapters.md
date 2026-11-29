# ACP v2 translation and adapter contracts

`acpv2` translates rank 22, `crates/agent_servers/src/acp/v2.rs`, at commit `1ee5d079e0c70319134f3579db345be210b808bb`. The production prefix is lines 1–2118: 81,631 bytes, 84 function bodies and 30 comment entries. The inline test module at lines 2119–8606 is excluded. No tests were ported, written or run. The source hash, complete inventory, declaration map, constructor field inventory and exact comment ledger are in the adjacent `acpv2_*.json` records. Run `scripts/record_acpv2_translation.py` against that exact pinned source to regenerate those records.

## Canonical ownership and progress

`AcpV2Connection` is the single `Owned` owner of sessions, session owners, configuration cells, requests and task records. Facades such as `V2SessionConfigOptions`, `V2SessionList`, `V2SessionSubmissions` and `ConnectionFacade` refer to that same connection; their methods borrow it explicitly. `into_any` supplies a typed facade in place of Rust type erasure. It does not make a disconnected copy of live state.

Call `progress()` after supplying SDK ingress, replies, native completions, transport completions or updated observations. Progress performs bounded nonblocking continuation steps. A request requiring native code remains pending until its adapter receives an actual completion. `NativeAdapter.enabled` and `TransportAdapter.enabled` default to false. Enabling them permits requests to be queued and does not fabricate any successful result.

Task handles own their caller lifetime. Use `abandon_task` for Rust task drop, `task_result` for owned snapshots, and `take_task_thread` to transfer the task's strong thread ownership to an `Owned` `ThreadLease`. Release that lease with `release_lease`. Completed task snapshots retain errors and nested metadata without transferring the canonical result. `TaskResult.list_response` contains the converted typed session-list response; configuration tasks return the option vector in `value`. Authentication and logout trait wrappers discard their SDK response as the source does.

## Actual Entity retention

A numeric entity identity is insufficient to keep a native entity alive. Every retained native entity has a separate nonzero **native lease token**, supplied only after the host has actually retained it.

- Before passing a project to `stdio`, `new_session`, `load_session` or `resume_session`, transfer a real `ProjectCapture` to `register_project_capture`. The connection retains that capture across request suspension and abandoned-initialization waits. Native thread creation receives both the project ID and `project_native_lease`. The resulting native thread must retain its project and action log exactly as `AcpThread::new` does. Release the caller's registered project ownership with `release_project` when it is no longer needed.
- A successful `create_thread` reply must contain `ThreadCapture` with the actual thread, native lease, action-log and release-subscription identities. Caller tasks, returned leases and temporary synchronous callback captures share the canonical retained Entity. When the last local reference disappears, the adapter receives `release_entity_lease`. Weak callbacks still check the source thread generation and matching session owner before applying state.
- `start_client` returns a real elicitation-store ID and strong native lease. `request_elicitations` clones that retained entity through an owned `ElicitationLease`; its trait-facing optional wrapper returns the same lease. Release additional copies with `release_elicitation_lease`.
- Subagent registrations returned by sibling ingress include their own real native captures. Their parent owns the registration lease; external views can acquire additional `ThreadLease` handles. Releasing the parent releases its child ownership without invalidating separately retained views.

The adapter must maintain each lease until it receives the corresponding release request. A token cannot be reused for another entity generation. `shutdown` and `on_app_quit` release the connection runtime; `release_connection` represents final connection disposal. Ordinary view release detaches and does not send session close.

## SDK and foreground ordering

`take_sdk_outgoing` returns `SdkOutgoing` records with a concrete `SdkSchema` discriminator for each v2 request, notification, cancellation or response. The internal `RpcOutgoing.method` strings are dispatch labels. The native adapter selects the actual method and serialization through the named **v2** schema type. The JSON payloads are adapter records mirroring the constructor arguments and response fields read in the Rust source; they are not a claim about the SDK's serde wire shape. Construct the named v2 SDK types from these records and return lossless normalized snapshots of their typed response fields. Do not route these payloads through legacy v1 converters. `RpcRuntime` is reused solely for SDK-independent FIFO, response-gate and cancellation bookkeeping.

`receive_reply` supplies a real successful or protocol-error result. `receive_failure` additionally preserves external SDK error-chain classifications such as transport disconnection. Resource-not-found code `-32002` is recognized directly. `response_callback_dropped` and `application_callback_dropped` represent distinct source channel failures. Protocol error code, message and opaque data remain available alongside contextual failure messages.

Scoped requests prepare and publish only when their continuation is polled. Dropping an unpolled task publishes nothing. Publication precedes installation of caller-drop cancellation. Successful responses finish their request scope and drain foreground work before completing; failures cancel the scope. Authentication status probes do not create request elicitation scopes and use generations so later status notifications supersede stale probes.

Ordered requests hold later SDK ingress while preceding notifications drain, the caller applies its response, and the application acknowledgement is processed. Success and failure send the appropriate finish/cancel scope operation. Abandonment waits for cancellation and, for an undelivered new session, registration of the sibling's detached close. It then drains foreground work before releasing the response gate. A `close_undelivered_session` native completion means the detached close task was registered; it must **not** wait for that task's eventual RPC, which would deadlock the held gate.

Native foreground requests must be executed in queue order. A completion for a source-synchronous operation means all of that operation's synchronous updates have occurred. Asynchronous work started by that operation may continue separately. `dispatch_ingress` delegates the out-of-file `with_v2_client_ingress` implementation and returns typed `SessionMutation`, subagent registrations, foreground-state and auth-status effects; incoming responders are completed through `complete_ingress_response`. Native foreground completion releases the same FIFO barrier used by the SDK response gate.

## Session and configuration behavior

Session contexts validate absolute paths according to the supplied project path style, gate additional directories and MCP transports by advertised capabilities, and retain command arguments, environment, URLs and headers. `update_project_configuration` refreshes the project inputs that a recursive reopen must reread after an abandoned initialization settles.

Opening an existing session shares its thread and initialization when project, context and replay mode permit it. A different project/context fails, and history cannot be replayed into an already resumed session. Abandoned initialization retains only its weak owner and cancellation record until the response and prior replay settle. Reopening then rechecks current ownership and project configuration. The resume response certifies replay, marks it finished and clears completed replay IDs while preserving current child state received after a replay marker.

New-session creation brackets the sibling `PendingSessionUpdates` store with begin/finish requests. `take_pending_updates` delegates that sibling's correlation/overflow behavior and returns the ordered notifications. V creates the root thread, resolves every notification target after preceding subagent announcements, applies each notification, then publishes initial commands and configuration. Initial configuration options are sorted by ID and sent only with both the ACP beta flag and session-options capability. After the creation acknowledgement, the defaults pass rereads current offers and settings, attempts each option at most once, tolerates ordinary rejection/normalization with a warning notice, and fails on disconnection or dropped response callbacks.

Close observers share one operation and retain their strong thread captures while waiting. The close preflight rejects superseded ownership. Final updates pass the ordered response barrier before the native thread receives `handle_session_closed`. Resource-not-found becomes successful close after the error drain. Other failures clear the matching owner's closing state and remove it only when its thread has been released.

Configuration facades revalidate both at API entry and immediately before request publication. The response must still match the same live thread. It updates the canonical options, increments the watch revision, reports a closed watcher, and emits the native configuration event in source order. Subagent configuration is read-only. Session-list metadata is a snapshot, so null-valued metadata keys remain data rather than deletions.

## Receipts and cancellation

`request_prompt_receipt` validates session support, rejects live subagent sessions, validates nonempty supported content and returns the acceptance response. It does not register a session or track accepted submissions for the caller.

`receipt_submissions` returns the owner-checked submission facade used by a native thread. `request`/`submit` hold the ordered application sender through `ReceiptSubmission`. Poll the task result, apply the receipt through the external thread's submission tracking, and call `acknowledge_receipt`. Dropping the receipt uses `abandon_receipt`. These operations affect acceptance RPC cancellation and elicitation scopes; they never invent a cancellation of already accepted session work. Disconnection-class failures carry the submission-disconnected classification.

Session cancellation first verifies the active root owner, then emits the native v2 cancel-session notification. Tool-call and terminal cancellation use scoped request lifetimes. The source explicitly does not answer all permission requests on cancel, because background work may still own some requests.

## Startup and missing sibling services

`TransportAdapter` covers native process creation, SDK runtime creation/publication, app-quit subscription, process watching, and the imported sibling functions in `runtime.rs`. `start_client` receives `ClientContextDescriptor`, preserving the `zed-v2` builder, v2 ingress, optional weak auth status, pending-session support, active scopes, empty session-list slot and baseline subagent support.

The source-local startup continuation executes in V: spawn stdio, retain the child while arbitration is pending, start the client, validate handle publication, construct v2 capabilities, send initialization, distinguish initialized/lower-version/unexpected/error outcomes, filter auth-status support, and start the process watcher. `complete_initialize` supplies the actual SDK `InitializeOutcome`. Terminal authentication is advertised only after the native weak store lookup confirms an external agent exists.

The imported `runtime::race_startup`, `runtime::watch_process`, `runtime::drain_transport` and associated status/stderr futures remain typed sibling adapter operations. Their arbitration timing and actual OS results must come from that implementation; this module never invents a process exit or successful initialization. The race receives an explicit `publish_initialization` event after V has applied its own initialization checks. Successful arbitration must return a completed initialized connection while the runtime is still present. Runtime and child/installation-lease release requests are idempotent.

Use `acpv1.decode_protocol` when materializing JSON text, so the pinned `json2` decoder's ordinary floating-point path does not lose 64-bit integer tokens. All retained protocol values use recursive owned clones.

The public integration example is `acpv2.example_summary()`. It reports only local production state and performs no native work or simulated completion.
