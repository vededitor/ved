# AgentPanel integration contracts

This module translates `crates/agent_ui/src/agent_panel.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`, the eighth entry in `top 200.txt`. The complete source is 582,478 bytes and 15,254 lines. Its 7,113-line prefix contains 238 production function entries and 14 test-only entries. The production functions and their callback bodies are implemented in V. The test-only functions and trailing test module are excluded.

`docs/agent_panel_translation_map.json` maps every inventory entry to V declarations. `docs/agent_panel_comment_preservation.json` indexes all 233 source-prefix comments, including comments associated with omitted test helpers. The comments retain their exact source text in four V ledgers. These inventories check coverage and preservation; they do not establish behavioral equivalence.

## Shared state and ownership

`AgentPanel` and `PanelProject` are heap entities. A panel shares existing `conversation.ConversationView`, `conversation.ThreadView`, `acpthread.AcpThread`, native profile, and connection-store handles. New conversations call `conversation.new_conversation_view`; selections, draft content, rendering, cancellation, and native access use the existing implementations.

`PanelContext.conv` contains the existing conversation context. The panel adds `threads`, `terminal_host`, `ui`, and `root` state. `PanelWorkspace` and `PanelProject` carry the external GPUI workspace/project snapshots needed by this source. They are explicit integration contracts for the application host. The separately translated workspace module can supply those snapshots through an adapter; this module does not introduce an import cycle into `conversation`.

Build with `-ownership -enable-globals -nocache -no-parallel`. The last flag serializes compiler code generation; it does not disable ownership checking. Borrowed getters and explicit clones preserve Rust's shared reads and retained callback inputs. No `unsafe` block or ownership exemption is used. External service requests remain pending until the corresponding completion function is called.

The host registers a workspace with `on_new_workspace` after `init`, or creates/loads a panel directly with `new_agent_panel` or `load_agent_panel`. `cx.threads.workspace_panel_ids` resolves a workspace to its panel entity ID; `cx.panels` stores those live entities. Keep workspace availability and project snapshots current before delivering callbacks.

## Workspace actions and events

`init`, `on_new_workspace`, and `dispatch_workspace_action` implement the source action-registration closure and its 28 actions. They directly call the translated panel methods. The action payload retains agent and session IDs, branch diffs, conflict descriptions, and conflicted paths.

`on_project_event`, `on_extension_uninstalled`, `on_thread_archived`, `on_settings_changed`, and `on_onboarding_dismissed` implement the constructor's subscriptions. Deliver project changes after refreshing the project's worktrees and server snapshots. The callback updates thread working directories, terminal metadata, native connection availability, and notifications in source order.

For conversation subscriptions, use either the aggregate callbacks (`on_panel_thread_conversation_changed`, `on_panel_acp_thread_event`, and related callbacks) or `deliver_thread_observation` with individual live observation tokens. Do not deliver the same notification through both routes. `on_panel_root_thread_updated` applies native-only setup after a native thread exists. A created native connection entry is pending; it does not indicate that the external connection has succeeded.

`release` dismisses terminal notifications, cancels owned observation and persistence handles, releases UI resources, and removes the live panel registration. Detached host tasks retain their captured data where the Rust future outlives the panel. Weak callbacks re-resolve live workspace/panel/view identities before applying their result.

## Persistence and restoration

The KVP adapter exposes read snapshots and pending writes. `read_global_last_used_agent`, `read_global_last_created_entry_kind`, `read_serialized_panel`, and `read_legacy_serialized_panel` preserve the source precedence and error logging. `save_serialized_panel` and the global writers enqueue `PanelWriteRequest` records. Call `complete_panel_write` with the actual database result; only successful completion updates the KVP snapshot. Replacing an owned serialization or selected-agent task cancels the prior pending request.

The JSON codec preserves the Rust wire representation:

- Native agents serialize as `"native_agent"`; the old `"NativeAgent"` and `"TextThread"` aliases are accepted. Custom agents use `{"custom":{"name":"..."}}`, with the legacy `"Custom"` alias accepted.
- Entry kinds are `"Thread"` and `"Terminal"`. Missing newer fields retain the source defaults.
- Thread and terminal IDs validate and normalize UUID input.
- `SerializedPathList` retains its newline-separated sorted paths and comma-separated original-order indices. Order indices are unsigned 64-bit values, and the legacy invalid-order fallback is preserved.

`load_agent_panel` returns a task ID. It waits when a required metadata store has not reloaded; the host supplies refreshed snapshots and calls `complete_panel_metadata_reload`. The finished entity appears in `cx.root.loaded_panels[task_id]`. Terminal restoration precedes thread restoration. A primary thread ID wins over a session lookup, and an archived primary record does not fall through to a different session record. Session-bound agent choices survive missing agent installations; collaborative workspaces clamp to the native agent. Draft restoration runs after active-entry restoration.

Serialization retains a loading or failed restored conversation's root session ID and metadata. This prevents a save triggered during agent registration from erasing the session. Native agent identity is the upstream value `Zed Agent`.

## Thread metadata and retention

`PanelThreadContext` contains snapshots of external thread metadata, draft prompts, installed agents, native titles/defaults, and observation state. Source-local draft promotion, reuse, retention, cleanup, title-request selection, and model-override decisions execute in V. Metadata writes and native services are explicit host effects.

Metadata worktree updates retain folder paths, main worktree paths, delta clones, and the optional original debug representation together. Archived records are not rewritten. The debug JSON action preserves the original worktree debug string when supplied, or builds the corresponding structured representation from the typed fields. Timestamp snapshots use Unix seconds; UI clock snapshots use the same unit. Terminal startup deadlines and conversation task clocks use milliseconds and are named accordingly.

## Terminals and notifications

The source's terminal logic is implemented in `terminal_types.v`, `terminal_lifecycle.v`, `terminal_startup.v`, `terminal_title.v`, and `terminal_notifications.v`.

| External operation | Host input or completion |
| --- | --- |
| Create a shell and terminal view | `TerminalShellRequest` and `complete_terminal_spawn` |
| Write the optional startup command | `TerminalWriteRequest`; deliver startup completion or timeout through `complete_terminal_init_command` |
| Save/delete terminal metadata | `TerminalMetadataRequest` with complete path, title, remote-connection, and timestamp data |
| Open a notification window | `TerminalPopupRequest` and `complete_terminal_popup` |
| Activate the notification's workspace | `complete_terminal_notification_activation`, followed by current live-panel lookup |
| Deferred terminal-title update | `complete_terminal_title`, using the captured terminal view rather than the current active terminal |
| Terminal item, title editor, bell, and visibility events | The corresponding `handle_terminal_*` methods |

The pending-spawn marker prevents duplicate initialization while the old base view remains visible. Shell completion handles success, failure, released panels, stale selection, title setup, metadata, subscriptions, activation, and the optional startup command. The five-second startup handshake deadline is retained. Program telemetry is emitted only for the source's known command names and only when the recognized foreground program changes.

Terminal mentions use component-aware Unix/Windows path prefixes, including drive letters, UNC and verbatim paths, and inclusive one-based line suffixes. The source's trailing space after editor mentions and newline joining of terminal selections are preserved.

## Rendering, clipboard, and UI continuations

Rendering returns `conversation.UiElement` trees with conditional children, styles, captured action payloads, and IDs. The host renders them and invokes `AgentPanel.dispatch_ui_action`. It supplies provider/account/theme/plan/display/clipboard snapshots through `PanelUiContext` and the existing conversation UI context.

Clipboard export waits for the external native thread database/SharedThread encoding and writes its returned bytes as standard base64. Import validates standard base64, waits for SharedThread parsing, then waits for the database save before opening the imported thread. The source's success and error toasts are preserved. No substitute SharedThread wire format is invented.

`complete_json_buffer_language` and `complete_json_buffer_creation` implement the metadata editor's language/load/create/open sequence. `complete_external_paths_drop` preserves each path's result and added worktree before passing dragged files into the existing conversation implementation. Font persistence, skill refresh, initial-terminal deferral, deferred toasts, and account-status watches also expose typed requests and continuations.

## Sibling threads and rules

`AgentPanelSiblingHost.create_sibling_thread` validates an explicitly requested external agent against the project server list. For a new worktree, it queues the source workspace, window, worktree name, and branch target. Call `complete_sibling_worktree` only after the new workspace has completed its panel registration. The completion uses the new panel in the original OS window, carries the consolidation warning, and returns the resolved agent/model/title without waiting for a session ID. Results and errors are stored by task ID in `PanelRootContext`.

`apply_native_model_override` parses the first slash in `provider/model-id`, resolves the host's model registry snapshot, updates the actual native profile snapshot, and emits the model-selection operation. Parse and lookup failures leave the default model in place and log the source warning.

Local global/project rules use external workspace file-opening requests. Remote global rules use a local file read and a read-only Markdown buffer; a missing file produces the source toast. Conflict-resolution and branch-review prompts, resource blocks, links, and submission flags are constructed in V.

## External boundaries

The remaining host services are GPUI rendering and scheduling, native workspace/project operations, KVP and metadata databases, extension/server discovery, shell/PTY and notification-window APIs, filesystem access, clipboard and SharedThread encoding, native model/tool services, linked Git worktree creation, and editor/Markdown buffer creation. Requests expose their required inputs rather than reporting fabricated successful results. The standalone example demonstrates local models and pending effects; it does not launch Zed's native UI or external services.
