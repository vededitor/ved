# ACP v1 translation and adapter contracts

This module translates rank 15, `crates/agent_servers/src/acp/v1.rs`, at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. All 93 production functions are mapped in [the source map](acpv1_translation_map.json). Both inline test modules are excluded; production handlers after those modules are included. The byte-exact source hash and boundaries are in [the provenance record](acpv1_upstream.json).

## Ownership and asynchronous execution

`AcpConnection` implements `Owned` and is the canonical connection owner. Its session, thread, configuration and mode registries replace `Rc<RefCell<_>>` shared cells. Public facades carry IDs and borrow their owning connection for every read or mutation. They must be used with that same connection. Snapshot accessors clone owned arrays, maps, strings and nested JSON; a snapshot is never the authoritative shared cell.

`SessionTask` and `RootTask` are owned caller handles. Session callers share an operation and its thread while retaining separate leases. An abandoned load keeps only weak thread identity while its wire operation finishes. Reopening the same session waits for the previous close and foreground drain. Late successful new-session responses still trigger abandoned-session cleanup. Explicit abandonment and thread-release functions represent the corresponding Rust task/entity drops.

Call `AcpConnection.progress()` after ingress or external completions. It runs foreground handlers, session continuations, configuration/default tasks, list tasks and authentication/prompt continuations. A source-synchronous external call pauses foreground progress until its completion is supplied. Detached requests can await their native result without blocking unrelated foreground work. Tests may drive the individual continuation methods to examine one transition precisely.

`RpcRuntime` owns outgoing request records, incoming responders, cancellation and response gates. A response becomes visible only after preceding foreground messages have completed. An ordered response then holds later messages until the caller applies its result and releases the gate. Draining under a held response gate drains already dispatched work; later background ingress cannot deadlock that drain. Cancellation does not erase late replies needed for cleanup.

Wire IDs and native object IDs are represented by adapter-local numeric handles. The host retains any mapping to SDK string IDs or native entity generations. IDs must retain identity for the lifetime of their records. `RpcOutgoing.kind == .cancel` means invoke the native SDK cancellation handle; it does not prescribe an invented cancellation wire method.

## External boundaries

The following are compile-ready placeholders for unavailable sibling modules. They expose typed requests and real completion boundaries. Enabling an adapter only allows requests to be queued; it does not manufacture successful responses.

| Boundary | V contract | Host responsibility |
| --- | --- | --- |
| Process spawn and installation lease | `ProcessHost`, `ProcessRequest`, `ProcessSpawnReply`, `SpawnedProcess` | Spawn the resolved command with project context; retain real child, pipe, runtime and installation-lease identities; supply spawn success or failure. |
| SDK I/O and process lifecycle | `ProcessState`, `RuntimeHandle`, `RpcRuntime` | Publish the connection, run SDK handlers, deliver replies and notifications in arrival order, report process status or wait failure, actual stderr and transport drain, and execute shutdown/release requests. |
| Runtime deadlines | `ProcessHost.set_monotonic_time` | Supply monotonic milliseconds for the source runtime's startup grace and bounded exit drain. Advance time while pending; no wall-clock sleeping is embedded in the model. |
| AgentServerStore terminal authentication | `RootAdapter`, `RootExternalRequest` | Resolve the weak store identity and external agent command; retain method arguments/environment; return the terminal task or the actual error. |
| SettingsStore | `SettingsSnapshot`, `DefaultsSubscription`, `update_settings` | Provide current agent settings and call the observation hook when the store changes. A missing store preserves explicitly supplied initial defaults until an observation exists. |
| Project MCP configuration | `project_mcp`, `McpConfiguration` | Supply custom, extension and HTTP configurations. Conversion of commands, environments, URLs and headers executes in V. |
| ACP thread, ActionLog and entity registration | `ThreadState`, session registries and constructor inputs | Bind canonical IDs to native entities and action logs. Consume `connection_lost_events` and `load_error_events` by calling the native thread methods. These event ledgers preserve source calls without inventing backend behavior. |
| Thread/file/permission/elicitation/terminal operations | `HandlerRuntime`, `HandlerRequest`, `HandlerReply` | Drain requests with `take_request`, perform the named external operation and call `complete_request`. Respect cancellation and dispose of native owned captures or late results as specified by each operation. |
| Sibling v1/v2 conversions | Handler conversion operations and local pure converters | Supply unavailable elicitation/subagent conversions and native application results. Source-local replay suppression, tri-state handling and continuation logic execute after the supplied conversion. |

`ProcessHost.enabled`, `RootAdapter.enabled` and `HandlerRuntime.enabled` default to false. Calls requiring an unavailable service return an explicit error. Tests enable fixture adapters and supply concrete results; production integration must provide native results.

## Session and protocol behavior

New-session creation can include sorted initial configuration values only when both the ACP beta flag and the agent's options capability permit it. The subsequent defaults pass still runs. It retries a default after dependent option changes, tracks the full option state to avoid conflicting-default loops, and validates grouped, ungrouped and boolean choices. Session mode updates are optimistic and revert on request failure. Configurations and watch revisions remain shared through canonical cells.

Load and resume share active callers. Failed replay drains before replacement, and successful replay flips its boundary before later live subagent state is accepted. Subagents cannot be independently loaded, prompted or deleted. Their configuration facade is read-only. Child removal emits connection-lost events; subagent cancellation checks whether its root is active.

Authentication retains the full SDK error code, message and data. Status probes use generations, so notifications supersede stale queries, including identical notifications. Probe failure publishes unknown status. Gemini's temporary terminal-auth override preserves the resolved command and environment while removing the ACP launch flags. Prompt conversion rejects v2-only content, resource icons and unsupported annotation roles. Legacy Gemini abort suppression applies only to an internal error with exactly the expected `details` field after cancellation.

Notification processing performs mode, configuration and list updates before upgrading a weak thread. Subagent replay strips state and capabilities to undefined rather than null. Display-only terminal registration precedes tool-call forwarding; terminal output and exit follow forwarding. Output effects include owned UTF-8 bytes, including embedded NUL. Terminal exit conversion retains the 32-bit pattern of signed platform codes that fit an `i32` and omits out-of-range codes.

Native calls that are synchronous in the Rust foreground handler retain a temporary strong thread lease and a foreground barrier. Asynchronous handlers retain weak thread identity across suspension. A terminal created after its thread dies is explicitly disposed instead of being registered into a replacement session. `release_client_handlers` cancels native requests, abandons responders, releases temporary leases and prevents late owned native results from leaking. `release_connection` also requests runtime shutdown and releases the child and installation lease once.

## JSON and error preservation

Use `decode_protocol` when turning JSON text into adapter payloads. The pinned `json2.Any` decoder chooses floating-point values for ordinary numbers; this module's `NumberDecoder` hook preserves signed and unsigned integer tokens before conversion. This retains the complete 64-bit range in protocol IDs, sizes, exit statuses and opaque metadata. Fractional/exponent values follow JSON floating-point semantics.

`clone_protocol` recursively clones retained values. JSON null, an absent member, an empty string, false and zero remain distinct. Config/list/session/root tasks retain full `RpcFailure` records separately from contextual error messages. The focused tests exercise repeated snapshot reads and metadata containing the maximum `u64`.

## Build and scope

Use the pinned ownership compiler described in the repository README. `scripts/build.sh` checks and builds the `acpv1` shared library and includes the module in the combined example. `scripts/test_acpv1.sh` compiles each test executable directly with ownership checking enabled.

The V code compiles as a standalone translation of this source. Connecting it to a running Zed/ACP environment requires the native adapters above. The source's inline Rust tests are not translated; the V regression tests verify the translated logic and adapter continuations independently.
