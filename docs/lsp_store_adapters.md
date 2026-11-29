# LSP store integration

The `lspstore` module translates the production prefix of `crates/project/src/lsp_store.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers 383 production function bodies; eight helpers behind test or test-support configuration and the trailing test module are excluded. Every source-prefix comment is retained in one of four indexed comment ledgers.

This module supplies the store's logic. Zed's protocol transport, GPUI runtime, Buffer/Worktree entities, language registry, filesystem, process launcher, collaboration transport, feature-specific cache implementations, and Prettier service live in other Rust modules. Their interfaces are represented by typed snapshots, request records, and completion methods here.

## Ownership and identity

Build with `v -ownership -enable-globals -nocache`. Read-only receivers borrow values; mutations use `mut`. Asynchronous operations retain owned clones rather than Rust `Arc`, weak-entity captures, or references that outlive a callback. Numeric handles retain entity and request identity. The prompt, fetch and wire-refresh counters remain atomic.

`LspContext` owns buffers, worktrees, languages, language-server snapshots, pending host requests, emitted effects, and formatting/path/label continuations. `LspStore` owns local/remote state, language-server status, capability snapshots, diagnostic summaries, feature caches, and request continuations. `LocalLspStore` owns process startup, buffer registration and LSP snapshots, watched paths, workspace edits, and per-buffer formatting exclusion.

A `Buffer.version` is a host snapshot generation. `version_vector` represents the causal clock used for observation and wait decisions. Hosts must supply accurate vectors and ordered edit histories when replacing buffer snapshots. UTF-16 positions are converted against UTF-8 strings without splitting surrogate pairs. Snapshot anchors are rebased through edits in generation order; edits within one transaction share old coordinates and are composed in descending range order.

## Pending work and completion

V does not accept a combined `!?T` return type. `!Pending[T]` expresses the source's result/optional/task layers:

- An error result is a failed operation.
- `Pending[T]{}` means the operation is still waiting.
- `Pending[T]{value: result}` is a completed operation.

When the source's completed value is itself optional, a separate result record retains that inner absence. For example, a completed `PathResolutionResult` may have no path, and `OptionalTransaction` may have no transaction. Neither means that the outer operation is still waiting.

`begin_request(server_id, method, payload)` records a request and emits a host effect. It does not send protocol traffic, run a process, change a filesystem, or claim success. An adapter performs the named operation, updates any relevant snapshots, and calls `complete_request` with `RequestResult`. A request can complete only once. Cancellation is recorded explicitly and emits a cancellation effect. A completion sequence preserves the source's arrival ordering when several servers answer a fanout request.

`request_result` returns the pending/result wrapper. The caller then resumes the corresponding operation: server startup, workspace editing, formatting, request resolution, path lookup, symbol labeling, or diagnostics. `LspStore.poll` drives store-owned background work; public request finalizers still need to be called by their consumers. External adapters must deliver completions and callbacks to the original operation identity.

Protocol errors retain their numeric code, message and optional data. Content-modified and server-cancelled errors retain the source's quiet-denial behavior. Diagnostic cancellation retries use the server-cancelled code and `retriggerRequest` field; absent or malformed cancellation data defaults to retrying.

## Main external interfaces

| Boundary | Input and completion contract |
| --- | --- |
| Language-server process | Startup stages request trust, environment, binary selection/download, process creation, configuration, initialization options and initialization. A running server is inserted only after those stages complete. |
| Protocol transport | `HostRequest.method` identifies LSP or routed protocol work. LSP conversion helpers retain protocol field names and nested values. The host supplies response JSON or a structured error. |
| Buffer and worktree entities | Supply file identity, path style, text, versions, edit history, diagnostics, language and settings snapshots. Filesystem or collaboration completions must update those snapshots before their continuations resume. |
| Filesystem and watcher service | Canonicalization, scan completion, create/rename/delete/save and watches remain requests. Ordered workspace-edit operations await each dependent action. Watch updates are filtered by registered globs before the translated notification method runs. |
| Language registry and adapters | Language loading, workspace configuration, initialization options, syntax labels and diagnostic preprocessing are explicit adapter requests. Local conversions, fallback selection and label cleanup remain V logic. |
| External formatter | `process.format_buffer` carries command, arguments, environment, working directory and stdin. Return `ProcessOutput` with success/status/stdout/stderr. The V continuation checks status and protects nonempty buffers from empty stdout before computing edits. |
| Prettier | `prettier.format` carries buffer identity, snapshot text/version and an optional encompassing UTF-16 range. Return `null` for no diff or `BufferDiff` containing byte ranges and replacement text. Selection formatting retains only edits overlapping the original selected byte ranges. |
| Collaboration transport | Remote requests retain project, buffer, server, request and version identities. Serialization/deserialization and version readiness are awaited before a response is exposed as complete. |
| GPUI and channels | Notifications, prompts, show-document requests, subscriptions and timers are typed effects or request handles. Prompt response channels and show-document response channels must be supplied by the host. |

The adapters are deliberately visible in code and in the request stream. Unsupported external operations must remain pending or return an error. Supplying a default empty response would change the source behavior.

## Formatting and edits

Formatting and code-action-kind execution share per-buffer exclusion. Formatting creates an empty undo transaction, performs whitespace and line-ending rules, then runs configured code actions and formatters in order. Automatic formatter failures remain quiet; explicit formatter failures retain the first error while the remaining buffers are processed.

Selection coordinates follow edits while environment lookup is pending and between formatter stages. A selection ending at column zero does not select the following row's content. External command formatters skip range formatting. Prettier receives the encompassing UTF-16 range and its resulting diff is filtered against the original byte selections. LSP range requests run in order: covered ranges are skipped, conflicting later responses are dropped as a whole, and overlapping edits within one response are filtered using the source's distinct overlap/conflict rules.

Before applying formatting edits, the most recent undo transaction must still be the formatting transaction. An intervening edit aborts application. Changes from commands are captured and merged into the transaction for the active buffer; unexpected changes to other buffers retain the source's warning behavior. Completion or explicit cancellation releases formatting exclusion.

Workspace edits are a separate ordered continuation. Resource changes and buffer opening are awaited, and edits are decoded against the corresponding LSP snapshot before application. Same-file formatting actions reject resource operations, edits for other files and snippet edits according to the source rules.

## Capabilities, diagnostics and caches

Static capabilities and dynamic registrations remain separate. Document selectors match language, scheme and host path style. Registrations without selectors and unknown/pathless document contexts preserve their different source meanings. Later save/change registrations take precedence. Selector globs have bounded brace expansion and Unicode-aware matching; filesystem watcher globs use their separate globset semantics.

Capability sharing sends original selector filter arrays with LSP string/relative-pattern shapes. It does not send compiled matchers. The receiving store recompiles each filter and drops invalid patterns without discarding the other capabilities. The capability codec accepts canonical LSP field names and retains the original JSON alongside the typed `ServerCapabilities` snapshot. Encoding overlays the current typed values while preserving provider options and capability fields that this source does not inspect. The adapter-only `methods` override map is accepted from normalized snapshots but is not emitted as a standard LSP field.

Diagnostic state retains registration/result identities, server grouping, disk-based coordinate adjustment, related information, summaries, retry limits, throttling, backoff and workspace-pull waiters. Cache invalidation is per server and buffer generation. Empty remote server sets do not prematurely prune caches before status synchronization. Semantic-token caches survive version resets so delta requests can use the previous tokens.

## Verification scope

The checked-in inventory and maps verify that every production function has translated declarations and that every source comment is preserved. Ownership compilation checks the V module and imported integration build. These checks do not establish behavioral equivalence with Zed's complete runtime. No tests are ported or run, as requested.
