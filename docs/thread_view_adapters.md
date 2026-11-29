# ThreadView integration and ownership contracts

This guide describes the sixth source translation, `crates/agent_ui/src/conversation_view/thread_view.rs`, at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. It extends the existing `conversation` module. The inventory has 315 production function entries and seven excluded test-only entries; the exact map is in [thread_view_translation_map.json](thread_view_translation_map.json). The 376 source-prefix comments are retained in V comment ledgers and indexed by [thread_view_comment_preservation.json](thread_view_comment_preservation.json).

The V implementation owns the thread view's decisions, transitions, rendering tree and continuations. GPUI, editor widgets, native model services, syntax highlighting, project I/O and protocol transports are external modules. Their placeholders are typed snapshots, explicit requests and completion methods. A pending external operation does not imply that I/O, authentication, model selection or rendering has succeeded.

## Entry points and module integration

Construct a view with `ThreadView.new(&options, mut window, mut cx)`, using `ThreadViewOptions` from `thread_runtime_types.v`. The constructor initializes editors and subscriptions, imports supported initial content, preserves unsupported source content in a read-only editor, initializes turn and elicitation state, and optionally submits permitted initial content. External-source prompts always disable automatic submission.

`ConversationView.new_thread_view` calls this constructor. `ConversationView.render` calls the actual `ThreadView.render`; its UI dispatcher forwards thread actions into `dispatch_thread_ui_action`. ACP event handling in `events.v` calls translated thread methods directly for activity, submission reveals, entry changes, titles, tokens, following and generation indicators.

The external renderer consumes the returned `UiElement` tree. It preserves IDs, styles, conditional children, Markdown/image references and captured action payloads. The root key context is `AcpThread`. Keyboard bindings correspond to the names listed by `thread_keyboard_action_names`; rendered controls use the `thread.*`, `thread_control.*` and `thread_entry.*` action namespaces. Deliver the complete action to `dispatch_thread_ui_action`, or to the owning conversation's `dispatch_ui_action`.

Nested subagent actions carry `view_session_id`. The dispatcher upgrades that identity through `cx.thread_entries.thread_views` and delivers the action to the owning child. Parent authentication, reset and navigation route through registered `ConversationView` instances. Authentication is deferred until the current view/event borrows have been released.

## Ownership and identity

Build with `-ownership -enable-globals -nocache`. Rust-owned strings and collections become owning V values. Immutable receivers borrow through references; mutation uses `mut`. Independent retained snapshots are explicitly cloned. No `unsafe` blocks bypass ownership checking.

Shared heap references represent GPUI entity identities. Context registries model weak upgrades: releasing an entity removes its identity, and callbacks check that the recipient still exists. Replacing a view for the same ACP session releases the previous UI observer before registering the new view. This cancels its pending draft resolution and prevents a late result from replacing the new editor's content.

`release_thread_view` drops view-owned draft and scroll callbacks and invokes `release_thread_core_observers`. UI completion records are discarded without cancelling ACP protocol settlement. Workspace operations whose Rust closures do not retain the originating view can complete after release; their captured flow moves to `thread_core.detached_host_flows` and finishes through `complete_thread_host_request`.

## Driving asynchronous work

The host reads `ViewContext.effects`, executes the requested operation in the external module, and returns the result through the corresponding completion API. Call `cx.poll_thread_runtime(mut window)` after completion delivery and when a scheduled deadline is reached. This pumps draft resolution, deferred scroll callbacks, core continuations, deferred parent authentication, feedback, Markdown opening and links. Advance `cx.now_ms` from the host clock; a pending timer is not completed by incrementing a counter in translated code.

| Operation | Completion and continuation |
| --- | --- |
| Editor contents used by send/queue/save | `cx.complete_thread_contents(id, result, failure)` followed by the runtime pump |
| Workspace/editor operations started by core flows | `cx.complete_thread_host_request(id, result, failure)`; retained flows resume on the pump, detached flows finish directly |
| ACP cancellation or rewind | Complete the ACP module's operation first, then deliver its terminal `Task` with `cx.complete_thread_acp_task(task)` |
| Submission observation | Settle the actual ACP operation first, then call `cx.complete_thread_submission(session_id, id, completion)` |
| Main editor draft resolution | `cx.complete_thread_draft_contents(session_id, request_id, generation, blocks, failure)` |
| Generic feedback, Markdown or link request | `cx.complete_thread_request(id, result, failure)` followed by the runtime pump |
| Sandbox status refresh | `view.complete_sandbox_status(request_id, key, status, mut cx)` |
| Consent persistence or model fallback | `view.complete_thread_control_action(id, failure, mut cx)` |
| Open a tool-call location | `view.complete_open_tool_call_location(id, result, mut window, mut cx)` |
| Markdown parsing | `complete_thread_markdown_parse(markdown, original_source, language, mut cx)` |
| Unicode/IDNA confusable scan | `complete_thread_confusable_scan(kind, value, scan, mut cx)` with the captured input and the actual scanner result |

Pending, successful, failed, cancelled and stale operations remain distinct. `ThreadPending[T]` represents a continuation with no result yet. The main draft callback includes a generation, rejects replaced or duplicate completions, checks read-only state again before writing, and preserves whitespace-only editor content. A read-only source draft stays intact until an explicit discard.

Queue entries retain their ID, original content, tracked buffers, editor identity and steer flag. Failed cancellation restores the removed entry in its original order and pauses automatic processing. Reported activity and legacy completion paths keep their different generation/settlement behavior. Already in-flight submissions are visible at construction; newly unsettled submissions use the source's one-second reveal delay.

## Editor and subscription contracts

`MessageEditor` exposes the buffer text, draft blocks, read-only state, version, cursor, tracked buffers and focus handle used by translated logic. `buffer_id` and `singleton_buffer` preserve title-editor version checks. Real editor widgets update these snapshots before delivering their event.

The constructor requests subscriptions for the ACP thread, conversation, editor, title editor, entry view, config options, project and native agent where applicable. Deliver editor events to `handle_message_editor_event`; deliver the separate editor observation to `observe_thread_message_editor`. The latter represents the Rust observer that resolves a new saved draft after editor changes. Title and entry-view events have their corresponding typed handlers.

Project worktree events call `handle_thread_project_event`, which invalidates the code-span cache. The host also updates the project/worktree snapshots used by path resolution. Native skill issues arrive as a complete replacement list, scoped by `project_id`; `handle_thread_skill_loading_issues` retains dismissals only for issues that still exist. Native model changes clear a stale no-model error and request selector refresh.

The list scroll handler calls `defer_thread_scroll`. `flush_deferred_thread_scroll` reads the current offset after the ListState mutation has released its borrow, updates a native thread's scroll position when present, and schedules persistence. The host must not invoke the flush from inside its mutable list callback.

## Rendering and external snapshots

`EntryViewState` describes external editor, diff and terminal children. Missing widgets remain absent until the host materializes them. The translated entry functions retain source ordering, grouping, collapse rules, thought auto-expansion, subagent state and permission gates. Search-bar operations are external sibling-module calls; opening, closing, focus routing, entry expansion and refreshing search after expansion are retained locally.

`ThreadControlsContext` supplies native model/provider/settings, project rules, sandbox and diff snapshots. `ThreadEntryContext` supplies terminal output, patch previews, model labels, telemetry availability, organization feedback settings and Unicode scan results. Per-view project/workspace availability is held in `ThreadCoreState`. These are external facts, not synthesized successful results.

Native controls require the actual native-thread identity as well as the controls snapshot. Config options take precedence over legacy model/mode selectors. Retention consent retries only after settings persistence and the in-memory change complete; fallback model retries only after model selection succeeds.

Unicode confusable detection and IDNA conversion belong to external modules. ASCII input can use the source's fast path. Unresolved non-ASCII or encoded hostname checks are explicitly pending and request a scanner result. Acknowledging a pending check cannot turn it into a clean scan. Supplied findings use the original warning, acknowledgment and setting behavior.

Numbered read-file output parses a single fenced block, validates contiguous `u32` line numbers, strips only the source line endings and renders a right-aligned gutter with the original code text. Markdown parsing is requested once per source revision; stale parsing completions are rejected. The host supplies the first fenced block's language and code highlight spans. Syntax styles overlay the base code style, while code-block styles refine the container. Retained spinner IDs keep animation state across parent rerenders.

## Recovery JSON

`ThreadRecovery.to_json` is implemented locally and is used by the conversation's Copy Saved Input action. It preserves the original ACP content blocks, queued inputs, submission state, receipt metadata, echoed state and failure string. Saved submissions precede recovered submissions. Queue tracking buffers are UI state and are intentionally not included in this source-defined export.

Content serialization uses ACP field names, including `mimeType`, `messageId` on v2 receipts, and `_meta`. Image URIs preserve absence versus an explicitly empty string. Resource links use `icons_present` to distinguish omitted icons from an explicitly empty list. Submission variants retain serde's external tags (`Pending`, `Accepted`, `Disconnected`, `Completed`, `Failed`, `Cancelled`).

Opaque JSON values are encoded through `json2.Any`'s native JSON representation. They are not decoded and re-encoded through floating-point numbers, and the V alias is not serialized as a tagged sum type. Pretty formatting operates on the encoded JSON text. A missing receipt in an accepted submission returns an error instead of inventing receipt evidence.

## Feedback and Markdown opening

Feedback requires a telemetry session. Repeating the same rating does nothing; positive feedback removes the comments editor and negative feedback creates and focuses one. Comments must contain a non-whitespace character, while their original whitespace is preserved in the payload. Operations capture the organization, agent and session identities before waiting for telemetry data. The host returns the thread-data JSON document, which is inserted as JSON into the cloud request. Errors are logged once.

`open_markdown_in_workspace` captures the workspace, project and window identities before language lookup. It then requests a Markdown language, creates a buffer with `project_searchable: false`, sets its text and read/write capability, and opens a singleton editor in the active pane. The title, breadcrumb, focus and disabled mouse-wheel zoom are retained. The project/window are the captured identities, even if the host changes its active workspace while the language lookup waits.

## Link resolution

`register_thread_link_workspace` initializes a workspace/project snapshot from the code-span worktrees. The host can supply richer `ThreadLinkWorkspace` data directly and refresh it after worktree changes. `project_entries` contains real project entry IDs; `existing_paths` is only an existence projection used to disambiguate decoded versus literal mentions. Directory-reveal actions require a real entry ID.

File links retain candidate order, explicit fragment precedence, percent-decoded/literal fallback, Windows normalization, visible non-single-file roots, root-name stripping and direct absolute/tilde paths. External `project_path_for_file_link` and `resolve_abs_file_link` helpers complete with a typed `ThreadResolvedPath` JSON result or `null`. Failed absolute candidates are accumulated before trying the next path. A released or replaced project stops the file continuation.

Opening a resolved path completes with `ThreadOpenedItem`. The translated continuation jumps only when a position exists and the item is a singleton editor; the host buffer converts external coordinates and clips them according to its own snapshot.

For non-file links, the external `MentionUri` parser supplies decoded/literal variants and an optional parse error. A literal interpretation wins only when the decoded path is absent from the project and the literal path exists. File, directory, symbol, selection, thread, fetch, rule and skill branches retain their source actions. Unsupported mention categories intentionally perform no action. Missing mention parsing falls back to the workspace's URL/file opener.

`thread_path_compat.v` implements the required `PathWithPosition` compatibility locally, including ordered regex branches, malformed suffix behavior and Rust unsigned-number parsing. Its Unicode decimal ranges are pinned to the same `regex-syntax 0.8.11` table used by the source dependency; provenance is recorded in the file.

## Validation limits

The source-map and comment checker verifies inventory coverage and retained comment text. The shared-library build checks functions beyond those called by the example. Compilation and the example do not establish complete behavioral equivalence or provide a native graphical Zed application. The required external services remain explicit adapters. Tests were skipped for this translation; see [validation.md](validation.md) for the actual compile and example results.
