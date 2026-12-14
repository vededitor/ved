# Rank 17 agent thread: ownership and adapter contracts

`agentthread` translates the production section of `crates/agent/src/thread.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The [function map](agent_thread_translation_map.json) covers 271 function bodies and 20 interface declarations. The [comment ledger](agent_thread_comment_preservation.json) preserves all 569 source comments. Eighteen test/test-support helpers and the final inline Rust test module are excluded under `top 200.txt`'s scope policy.

The module compiles with `-ownership -enable-globals -nocache -no-parallel`. Missing native services have typed boundaries. Creating or draining a request does not complete that request.

## State and ownership

`Thread` and `ThreadRuntime` implement `Owned`. A thread owns its messages, pending message, model settings, turn continuations, tool operations and persistence captures. `ThreadRuntime` owns the canonical event queues, input channels, permission runtime, title tasks, save results and native effect queue. Retained values implement `IClone` and explicitly clone owning collections. Snapshot accessors borrow through immutable receivers before a caller updates an owned option or registry entry; reading a pending message must not consume it.

One `ThreadRuntime` is scoped to one `ProjectState`. The host supplies current project identity, restrictions, context, sandbox availability, user-store and context-server identities, model catalogue, settings, clock, date, platform and shell. Parent and subagent threads use that same project runtime. Native identities such as project, action-log, template and user-store IDs refer to actual host objects, not synthetic successful service results.

The [constructor audit](agent_thread_constructor_audit.json) enumerates all 43 actual Rust `Thread` fields across `new_internal`, `from_db` and `new_subagent`. Omitted V initializer fields intentionally use the corresponding empty, zero or `none` default. `inherits_parent_model_settings` explicitly defaults to `true`. Restoring a thread resolves a saved model when possible, retains unresolved selections, and only falls back to profile/default models when there is no saved selection.

Strong native owners call `retain_thread` and `release_thread`. Weak callbacks carry a thread ID and generation and must pass the runtime's liveness check before mutation. Subagent settings propagation retains the source's distinction between inherited and explicitly selected models. Final release invalidates weak thread updates and drops pending title/summary streams and callbacks. A native host must cancel/drain an active turn before releasing its final owner; cancellation continuations remain live until stream and tool teardown completes.

## Host event loop

The host drives asynchronous work through explicit completion methods:

1. Call a translated entry point such as `send`, `resume`, `compact`, `summary` or `generate_title`.
2. Drain `ThreadRuntime.take_effects()` and dispatch each `HostEffect` to the corresponding real service. Retain its effect ID, thread generation and prompt identity.
3. Supply the actual typed completion. Never substitute an empty successful result for an unavailable provider, filesystem, tool or renderer.
4. Drain the thread event stream, permission events/effects and any new host effects in source order. Continue until the relevant task is terminal.

| External work | Completion contract |
| --- | --- |
| Language-model completion or compaction | Feed actual `CompletionEvent` batches into `Thread.feed_completion`, using the original effect ID. `finished` denotes real stream termination. Provider errors retain their typed `CompletionError` classification. |
| Provider stream disposal | Execute `cancel_stream` and call `acknowledge_stream_release` when the native stream is actually released. An old canceled turn may still be waiting for its tools; its original prompt identity remains attached. |
| Tool execution | Execute `run_tool` using its tool specification, input-channel ID, permission-stream ID and captured message identity; return the real `AgentToolOutput` through `complete_tool`. |
| Retry delay | Schedule the actual requested timer, then call `complete_retry_timer` with its effect ID. Advancing a clock snapshot alone does not complete a timer. |
| Title or detailed summary | Feed real text/error/EOF data through `feed_title`. Standalone `stream_thread_title` callers use `feed_title_task`. |
| Initial project snapshot | Supply `complete_project_telemetry_snapshot` with the real worktree snapshots; it stamps the completion time locally. An already constructed snapshot can enter through `complete_project_snapshot`, or `ThreadRuntime.complete_snapshot_saves` for a captured save that outlives its original thread owner. |
| Database persistence | `to_db` returns a `SaveTask`; poll its real readiness, then persist the captured `DbThread` using the sibling database service. Enqueuing `persist_thread` is a notification to that service. |
| Settings mutation | Apply ordered `SettingsPatch` and `PermissionSetting` values to the current settings document. Compose patches at dispatch time so two queued writes do not overwrite one another's changes. |
| Action logs, terminals, subagents and sibling threads | Resolve the typed host operation against the corresponding native registry. Thread creation, linking, cancellation and settings propagation retain explicit native identities. |

The host executes telemetry, notification and model/title-change effects at their actual dispatch points. These are observable events, not proof that another native operation completed. The prompt-capability watch channel is represented by canonical `PromptCapabilities` plus model-change observation; the host publishes the current value to native subscribers.

## Cancellation, tools and streaming

Cancellation emits the source's canceled stop event, signals permission cancellation and closes streaming tool-input senders. It retains a detached turn while real provider/tool teardown remains outstanding. Results keep their original prompt and owning-message identity, so a late result cannot be mistaken for a successor's current result. A canceled provider must be released before its buffered tool results are applied. Completion ordering and compaction/error precedence are covered by the native execution regression suite.

`ToolInput` and `ToolInputSender` use one canonical channel. Partial input remains partial; a final payload is deserialized through the typed input adapter. Closed channels without a final input report the source error. Invalid JSON retains the original payload/error path instead of producing a default tool input. Input-channel, event-queue and terminal polling records remain owned by the runtime; a host should retire the project runtime when no owners or pending operations remain.

`ToolDependencies` supplies sibling behavior for input/output deserialization, initial titles, schema normalization, replay and `heck::ToSnakeCase` conversion of context-server IDs. `MissingToolDependencies` returns explicit errors. `JsonToolDependencies` is an opt-in raw-JSON fixture: it validates lossless encoded JSON and rejects non-ASCII server IDs that need the real Unicode case-conversion implementation. It is not the default production adapter and does not claim to implement an arbitrary typed tool schema or replay handler.

Tool factories are supplied as `ToolSpec` values. Source-local ordering, uniqueness checks, profile/provider/restricted-mode filters, terminal/sandbox selection, feature gates, disabled names, MCP name conversion and dispatch execute in V. Missing default-tool constructors report an error.

The sandboxed-terminal temporary-directory helper uses V's real `os` filesystem operations. It preserves its cached directory identity across repeated calls and recreates that same directory if it was removed; the path is read through a borrowed snapshot so checking it cannot consume the cache.

## Permission and sandbox adapters

`PermissionRuntime` owns canonical grant cells, event streams, weak thread generations and permission operations. A `ToolCallEventStream` is a handle into that runtime. `PermissionStreamConfig` distinguishes the raw provider tool-use ID from the scoped ACP tool-call ID; requests, progress events and persisted grants retain the corresponding identity.

`PermissionDependencies` is borrowed and supplies the external shell, settings, pattern extraction, host-pattern parsing and sandbox-coverage algorithms. Its default missing implementation fails explicitly. The translated permission-option construction, response dispatch, settings-observer loop, follow-up denial, escalation choices, shared-grant mutation and persistence dispatch execute locally.

For each decision, deliver `respond`/`respond_elicitation`, settings-change or cancellation signals and then call `advance`. A ready response takes precedence over a simultaneous settings notification, preserving the Rust `select_biased!` order. Explicit cancellation terminates the request; merely dropping an unset watch sender does not fabricate a cancellation. Closing a response channel reports its error. `abandon` releases receiver/subscription captures while retaining a lightweight terminal polling result.

Sandbox grants use a shared canonical cell, so later tools see earlier thread grants. The host provides already vetted requested/resolved path pairs and the real persistent-policy/coverage calculations. Thread and persistent grants, unsandboxed fallback choices, network patterns and protected Git paths remain distinct. Permission effects carry weak generations; reloading the same persisted session ID cannot revive a stale weak owner.

Use `bridge_permission_events` to translate permission events and ordered persistence/settings effects into thread events and host effects. A native diff ID in a permission update belongs to the host's entity registry and must be retained and released by that native owner.

## Requests, titles and persistence

Message conversion, history construction, tool results, cache placement, token accounting, compaction thresholds, retained history, retry classification, model/refusal fallback, and request settings run in V. `PromptDependencies.render` is the typed boundary for the sibling `SystemPromptTemplate`. `MissingPromptDependencies` returns an error. `RenderedPromptDependencies` accepts an explicitly rendered fixture or host result. The exact pinned title, detailed-summary and compaction prompt text is embedded from the upstream sibling files.

`prompts.v` performs the three embed-file conversions inside their defining module. Thread runtime defaults call these helpers, avoiding the pinned compiler's unqualified embed-method expansion when another module constructs `ThreadRuntime`. The prompt files and their contents are unchanged.

Title generation uses the first line of the provider stream and drops the stream when that line completes. Detailed-summary chunks retain the source's per-chunk first-line behavior, including CRLF handling. Model-specific temperature overrides are resolved from settings. A successful callback is invoked once; guarded, canceled, failed or dead-owner paths release it without invocation. Manual title changes and clearing an unfinished summary release their native tasks. Completed shared summary results remain pollable until explicitly released with `release_title_task`.

JSON crosses the boundary as lossless encoded strings. Shape-sensitive code uses the existing ACP decoder so large unsigned integers are not silently rounded. Database captures own their message and grant snapshots and wait for the initial project snapshot when required. Runtime save results can finish after release of the originating thread. The source comment saying thread grants are never persisted is retained verbatim, while executable persistence follows the pinned `to_db`/`from_db` implementations, which include grant snapshots.

## Validation limits

The [validation record](agent_thread_validation.md) lists native ownership builds and focused regressions. Fixtures exercise actual translated continuations and race ordering; they do not run a live language-model provider, native GPUI application, sandbox process, database or external tool. A complete application must implement and drive the boundaries above.
