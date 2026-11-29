# Native agent: ownership and host adapters

This module translates rank 14, `crates/agent/src/agent.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source inventory includes both
production sections around the large inline test module. The leading external
`mod tests;` declaration, the inline tests, and the one test-only jitter helper
are excluded. No tests were added or run for this port.

## Responsibilities

The V module performs the source file's local decisions and continuations:

| Area | Local V behavior | External contract |
| --- | --- | --- |
| Project context | Refresh coalescing, rules selection, skill collection, trust filtering, issue publication, context replacement | Project/worktree snapshots, buffer opening, filesystem and frontmatter parsing |
| Skill catalogs | Built-in/global/project precedence, stable replacement, duplicate conflict reporting, description budgets, scoped commands | Built-in skill definitions and global/remote loaders |
| Skill materialization | Lazy body reads, worktree expansion, remote routing, trust recheck after the buffer await | File reads, remote file transport, skill-body parser, envelope renderer |
| Sessions | Registration, draft retention, title/usage callbacks, open/load sharing, release identity checks | Native Thread/ACP operations, database access and replay |
| Execution | Receipt fencing, queued follow-up interruption, retry history preparation, cancellation draining, state/error completion | Model/tool event streams and native Thread work |
| Persistence | Streaming-save suppression, owned snapshots, latest-save coalescing, serial worker, quit flush | Serialization/database write completion |
| Protocol | Model grouping, selection/favorites, session listing, truncate/title behavior, telemetry conversion | Provider/settings snapshots, durable settings, thread-store notifications |
| Subagents | Model override, depth limit, prompt lifecycle, context-limit cancellation, final verdict and partial output | Native Thread behavior and token-usage events |
| Terminals | Platform-specific temp-directory/environment setup, sandbox writable paths, wait/output/kill, final-owner release | Shell/platform metadata, process creation and terminal output |
| Sibling threads | Host availability, request routing, error propagation | Workspace UI's sibling-thread host |

`ThreadState`, `AcpThreadState`, `Project`, and the provider/database/terminal
records are explicit snapshots of types defined outside `agent.rs`. Their host
requests are integration points. The source-local callback bodies execute in V
before and after those requests. An awaited external operation without a
completion stays pending or returns a specific unavailable-adapter error.
Subscription, notification, and other side-effect requests are delivered
without an awaited response where the source does the same.

The other translated modules are included in the combined build. This module's
ACP snapshot is a concrete adapter contract; connecting it to the existing
`acpthread.AcpThread` implementation requires a host that forwards the operations
and events. It is not a complete running Zed application or an LLM backend.

## Entity ownership and task identity

Construct an agent with `NativeAgent.new_agent` and a mutable `NativeContext`.
The context owns the host snapshots, request queues, observable events, and the
canonical `tasks` registry. Agent references resolve through stable IDs in
`cx.agents`. The release callback removes the ID, so late weak-handle lookups
fail, and removes remote-project skill entries from the application skill index.

Strings, arrays, maps, retry actions, captured messages, and database snapshots
are owning V values. Retained independent values explicitly clone. Query helpers
borrow their receivers; state mutation uses `mut`. Map updates clone the stored
entry, mutate that owned copy, and write it back. The port uses no `unsafe`
ownership bypasses.

`TaskHandle` is a snapshot, not a mutable future. Read its current state through
`cx.task(handle.id)`. Completion methods update the canonical registry; a copy
returned at submission time does not change in place. Pending, succeeded,
failed, and cancelled states are distinct. A successful receipt means that a
submission was accepted, while its execution completion remains independent.

The host serializes event delivery as GPUI does. It must honor subscription
records, stop their delivery after release, and deliver app-quit before final
destruction so `flush_threads_on_quit` can complete. Handle IDs are scoped to a
`NativeContext`; a host must not mix registries or terminal ownership queues from
independent contexts.

## Project and skill completions

Populate `cx.catalog_host.projects` and `registries` with current owned snapshots.
The registry map is keyed by context-server-store ID; each value also carries
the stable registry ID used by live lookups and events.
Worktrees retain entry kind, byte size, scan/expansion state, trust, path style,
and stable identity. Set `trusted_worktrees_available` when the host's trust
registry exists; the Rust source permits operation without that global registry.

Drain `cx.catalog_host.requests` by request ID. The corresponding
`CatalogCompletion` carries an error or the result required by the operation:
a worktree snapshot, opened buffer, parsed skill, global skill results, or body
text. Prefer `dispatch_catalog_completion(agent_id, completion, mut cx)` so a
late completion first checks the weak-handle registry. Direct
`agent.complete_catalog_request` calls assume a still-live agent. A parser
success must supply the parsed skill; missing required payloads are failures.

Project context builders retain their in-flight work and coalesce refresh
notifications. A completed context is applied before the next requested refresh,
matching the source's watch loop. `handle_project_event`,
`handle_trusted_worktrees_changed`, `handle_context_server_store_updated`, and
`handle_context_server_registry_event` are the translated subscription callbacks.

Global skill discovery starts through `ensure_skills_scan_started`, with at most
one scan or watch active at a time. A missing or deleted root returns to Idle,
allowing a later interaction to retry.
Directory existence and watch installation are external operations. Deliver
watch changes through `dispatch_catalog_watch_change`/`skills_watch_changed` and
watch termination through `run_skills_watch`. Hosts execute requested timers and
filesystem watches; the V code chooses the next scan/watch state.

Skill body resolution returns an ID from `SkillBodyResolver.start`. Completion
is available through `take_skill_body`. The project-local path is expanded,
opened through the project buffer API, and checked for current trust after the
await. Remote global files use the remote project service; local global and
built-in files use the filesystem body loader. Model-facing `SkillSummary`
entries exclude bodies; built-in `Skill` records may retain `embedded_body`.
Qualified slash commands preserve the source's empty global
scope (`/:name`) and worktree scope (`/root:name`).

## Execution and persistence completions

`NativeAgentConnection.submit_native` returns separate receipt and completion
handles. Call `agent.poll_execution` when scheduled receipt work is ready. The
captured cancellation generation fences queued receipts before acceptance.
Later prompts interrupt an earlier execution and wait for its bridge completion;
the live session is checked again after each wait.

`send_and_wait_for_completion` also retains the ACP `submit_receipt` delivery
gate. Complete that typed request with `ExecutionResponse.receipt_outcome`
(`accepted` or `cancelled`) or an independent delivery error. Only accepted ACP
settlement proceeds to native execution completion. The optional
`ExecutionHost.auto_submit_receipts` enables a thin in-memory ACP adapter and is
off by default.

Drain the typed requests in `cx.execution_host.requests` and deliver results
through `agent.complete_execution_request(ExecutionResponse, mut cx)`. For a
stream request, pass batches of `ThreadEvent` values and the channel-closed flag
to `agent.handle_thread_events`. Stop, error, and channel close retain their
different outcomes. Deliver permission and elicitation answers through their
translated completion methods, preserving request and tool-call IDs.
Cancelled permission responses explicitly close their sender. Session release
closes or cancels retained permission and elicitation responders before removing
their IDs, so a waiting tool is not left on an abandoned channel.

`poll_execution` advances ready continuations to a fixed point and also polls
protocol continuations. Missing responses do not busy-wait. Cancellation of
native cleanup is detached, while model cancellation events are drained before
publishing Idle or accepting the next prompt. Preparation failures keep the
retry action; successfully prepared non-compact history clears it so a retry
does not duplicate injected messages.

The database adapter is disconnected by default. The host can supply explicit
connection/load/save responses, or deliberately enable the in-memory database
adapter and its snapshots. Serialization can operate on the owned `DbThread`
snapshot; an actual database save still requires its configured completion.
Save workers preserve the currently serialized snapshot while replacing the
waiting payload with the newest one. Quit flushes capture drafts and write the
remaining sessions without depending on detached workers to survive shutdown.

## Model, session, and subagent protocol

`cx.protocol_host` supplies model providers, authentication/visibility, model
defaults, selection conversion details, favorites, and per-provider metadata.
`LanguageModels.refresh_list` and selector methods execute local grouping,
selection, and watch changes. Persistence requests tell the host what settings
must be written. Thread-only and subagent model selections keep their source
scope rather than changing the application default.

`poll_protocol` advances session loading/title and cancellation-before-truncate
continuations. Use `complete_truncation` for the native thread mutation,
`complete_thread_data` for the database-thread telemetry input,
`complete_protocol_request` for protocol request completion, and
`complete_sibling_thread` for the UI sibling-host result.

Subagent handles retain their ACP thread until the final owner is dropped.
`subagent_token_usage_changed` is the token-usage callback. Completion wins a tie
with the context-limit signal. If the limit wins, cancellation and model
completion are drained before the result is returned. The current turn's tail
is used for partial output, and the last matching outcome is replaced as in the
native Thread contract.

Content adapters retain embedded text/blob variants, annotations, MIME data,
source metadata, and unresolved mention context. A host supplies MentionUri
parse results where needed. Unsupported protocol variants fail validation;
missing parsing is distinguished from an explicitly invalid URI.

## Terminal lifetime

`NativeThreadEnvironment.create_terminal` retains a typed
`TerminalCreateRequest` in `cx.protocol_host.terminal_requests`. Supply platform,
shell, temp-directory and sandbox snapshots before calling it. Complete native
creation with `agent.complete_terminal_creation`, then move the result out with
`take_terminal_handle`.

An `AcpTerminalHandle` is an owning value. Use `share()` for an additional Rust
`Rc`-equivalent owner. Its ownership destructor queues release only after the
last owner is dropped. Call `cx.drain_terminal_releases()` from the host event
loop and before shutting that loop down; `poll_protocol` also drains the queue.
The host executes `release_terminal`. `update_terminal` supplies new output and
exit state and completes registered waiters. A kill request is distinct from an
observed process exit.

## Reproduction and limits

Use the pinned ownership compiler and bootstrap patch documented in the README.
Build both the whole `nativeagent` shared library and the combined executable
with `-ownership -enable-globals -nocache -no-parallel`. The shared build includes
functions that the example does not call. Source inventories and comment
ledgers check declaration coverage; they do not establish behavior equivalence
with Rust. The validation record reports the commands actually completed.
