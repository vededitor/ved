# Rank 21: Project search adapter contracts

`projectsearch` translates the production portion of Zed's [`crates/search/src/project_search.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/search/src/project_search.rs), pinned to commit `1ee5d079e0c70319134f3579db345be210b808bb`. The exact source is 370,962 bytes and 9,727 lines. The translated scope is lines 1–3547: **127 production functions**, the action declarations, retained callbacks, rendering branches, and **63 comments**. Two test-support functions and the inline Rust test module are excluded under `top 200.txt`'s scope.

The module compiles independently with `-ownership`. Its default native adapters explicitly fail or remain pending. A project search is never reported as successfully empty merely because the native search engine, editor, regex compiler, or excerpt service is absent.

## Ownership and identity

`SearchContext implements Owned` is the canonical owner of project-search models, views, toolbars, editor snapshots, stream tasks, operations, and subscription records. `ProjectSearch`, `ProjectSearchView`, and `ProjectSearchBar` contain IDs. Their methods read and update the same live cells in that context. `IClone` snapshots independently copy owned arrays, maps, strings, and optional state.

Constructors return an initial strong lease. `retain(id)` and `release(id)` implement explicit native entity ownership. A workspace item retains its view; a toolbar retains its active view; a view retains its model and five editors. Models retain projects and multibuffers. Editors retain their project, singleton buffer, or multibuffer. Multibuffer leases retain their underlying buffers even when a native editor outlives its search view. Active search queries and native search requests retain their open-buffer restrictions. A model clone gets its own multibuffer identity, subscriptions, cursor snapshots, and query leases; it does not inherit a running task.

Workspace references, observer targets, debounce continuations, language-loading callbacks, and stream targets are weak IDs. Release removes their subscriptions and cancels pending continuations. Render callbacks check that their target is still live. Native requests retain the particular strong captures required by their source operation; draining the request queue does not release those captures. Completion, cancellation, and stream transfer have explicit release paths. Terminal stream records discard their large previous-range, chunk, and preparation captures.

`Arc<AtomicBool>` becomes the model's canonical `turning_into_text_finder` flag. The host serializes access through the owned context. A handoff waits until the entire current receiver chunk and all ordered anchor completions have been applied, then transfers the same receiver identity and its unread chunks. `hook_up_ongoing_search` reattaches that identity. A receiver already at end-of-stream finishes immediately after reattachment. `register_native_search_results` attaches a real receiver created by the external text finder; it emits an `attach_search_stream` binding request instead of starting a fabricated search.

## Synchronous native calls

Install the typed functions in `NativeHost` before invoking operations that need their results. These calls complete synchronously, preserving the source's ordering. The defaults return descriptive unavailable errors.

| NativeHost function | Rust sibling operation | Required response |
| --- | --- | --- |
| `compile_query` | `SearchOptions::build_query` / `SearchQuery` construction | Validate the complete query and return a native compiled-query ID, or its actual error. Respect regex, whole-word, case, ignored-file, full-path and open-buffer flags. |
| `compile_paths` | `PathMatcher::new` | Return the compiled matcher, original trimmed sources and native identity, or the actual glob error. |
| `apply_excerpts` | `MultiBuffer::set_excerpt_ranges_for_path` and snapshot anchor conversion | Apply the supplied prepared ranges to the indicated multibuffer and return the actual mapped anchor ranges. Ranges that cannot map into that snapshot are omitted, as in the source. |
| `compare_anchors` | `Anchor::cmp` in the current multibuffer snapshot | Return a negative, zero or positive ordering result. The out-of-order recovery branch uses this response for its insertion point. |
| `match_index` | `active_match_index` / `Editor::match_index_for_direction` | Return the native active or directional match index. `current_index` distinguishes directional navigation from selection-head lookup. |
| `editor_operation` | `Editor::replace`, `replace_all`, and `navigate` | Perform the actual transaction/navigation, then return dirty/conflict state, changed buffer snapshots, selection/head and navigation result. Regex replacement/capture expansion belongs to this native editor boundary. |
| `history` | `SearchHistory::{add,current,next,previous}` | Return updated history entries, cursor/draft and optional query text. The V caller preserves the source's focus checks, history navigation guard and draft-restoration control flow. |
| `input_width` | `SearchInputWidth::calc_width` | Compute the actual input width from the viewport width. |

Every enabled input panel is validated even when another panel fails. Query/include/exclude errors are stored separately, with the source notification behavior. The read-only `file_path_filters` API retains the source's explicit fallback to default matchers without changing the error map.

### Native coordinates and paths

`BufferRange` carries both readable offsets and opaque `native_start_id` / `native_end_id` tokens for the source's stable text anchors. `BufferState.native_snapshot_id` identifies the immutable native snapshot captured for background preparation. `Anchor.native_id` carries the native multibuffer-anchor equality identity; its buffer/excerpt identity is retained separately. These tokens allow the adapter to preserve timestamp/bias and edit-stability semantics instead of treating changing byte offsets as native anchors. Native equality identities must be stable for equal source anchors. Coordinate comparison uses the native snapshot callback, not token numeric order.

`PathKey.order` is a one-to-one lexicographic encoding of the native `PathKey` total ordering. `display` is presentation data and does not decide path identity. The host must preserve native ordering for worktrees, filesystem paths, and untitled buffers. `ProjectPath` carries both worktree ID and path. `ProjectItemRef` and `NavigationData` preserve native object identities at the workspace item interface.

`ProjectState.shared_remote_buffer_ids` is the native buffer store's per-project answer to `is_shared(remote_id)`. Staleness checks distinguish deleted files, closed untitled buffers, singleton workspace items, shared buffers, and a missing workspace. Buffer sharing is not inferred from a global flag or from a path.

## Asynchronous request/completion protocol

Call `take_requests()` to obtain owned native request values. Reply using `complete_request(request.id, NativeReply{...})`. A reply is consumed at most once; canceled, unknown and already-completed requests are rejected. Reply arrival alone does not advance the source continuation. Call `advance(now_ms)` on a foreground scheduling turn.

| Request kind | Native responsibility | Continuation |
| --- | --- | --- |
| `search_stream` | Start a real project search using `query`. | Deliver actual `SearchResult` records with `push_search_results(stream_id, records, closed)`. An empty ready set differs from a closed receiver. |
| `attach_search_stream` | Bind `native_receiver_id` from an existing text-finder search to `stream_id`. | Deliver its unread results and actual closure indication. |
| `prepare_excerpt_chunk` | Use the supplied immutable snapshots and text-anchor ranges to compute context excerpts in the background. | Reply with one `PreparedBuffer` per nonempty input result, in the original order. The V code validates count, buffer identity and original ranges. |
| `anchored_excerpts` | Perform `set_anchored_excerpts_for_path` for one result in the non-reuse path. | Reply with the resulting actual multibuffer anchors. Replies may arrive in any order; application remains in request order. |
| `load_regex_language` | Load the language named `regex`. | Supply `language`, or an actual failure. Success installs it only when regex mode is enabled. |
| `prompt` | Show the source warning and its three choices. | Supply `choice`: 0 for Save, 1 for Don't Save, 2 for Cancel. |
| `save` / `reload` | Perform the real editor task with the supplied options/project. | Complete with failure/cancellation or an optional updated `EditorReply`. Save-before-search waits for this completion. As in the source, a save error is logged and the outer search continuation still succeeds and searches. |
| `open_text_finder` | Open the real modal and coordinate receiver handoff if needed. | Complete the external modal-opening task. |
| `next_frame` | Schedule a callback on the next window frame. | Complete it; the view forwards focus only if its focus handle is still focused. |

Results are accepted in ready chunks of at most **1024** records. Reuse preparation is followed by foreground batches of at most **64** buffers. Each `advance` returns after the corresponding foreground yield. Non-reuse anchoring also yields after each applied buffer. The local algorithm preserves previous suffix matches, reuses unchanged files, prunes paths that no longer match, updates highlights per changed batch, records scan/search activity, reports limits, and repairs out-of-order/duplicate paths with a single warning.

The search generation and pending task identity are checked before application. A replacement query cancels the old stream and its native requests. A partially invalid incoming batch is rejected before acquiring any buffer leases. Native preparation failures preserve previous results and expose failure; they do not create a completed No Results verdict.

## Events, view state, and rendering

The host supplies current native editor/project/workspace snapshots and routes events through `editor_event`, `editor_observed`, `search_event`, `excerpts_file_handle_changed`, and `workspace_item_removed`. `editor_event` forwards the native editor event and its ordinary editor observation notification; `editor_observed` handles notifications without an editor event. Search events have their own notification path. `flush_observers()` or `advance()` runs model-to-view and view-to-toolbar observers. `focus(id)` runs the source focus callbacks.

The V code executes query smartcase, the 250 ms debounce, empty-query clearing, input signatures, manual confirmation, old-result/selection preservation, pending replacement commands, no-wrap navigation guards, editor focus cycling, remembered settings, history drafts, deployment/reuse/new-tab behavior, modal propagation, and all toolbar/landing callbacks. `WorkspaceItem.pane_id` and `WorkspaceState.active_pane_id` preserve active-pane deployment while open-buffer collection visits the whole workspace.

`ProjectSearchView.render` and `ProjectSearchBar.render` return owned `Element` trees. They preserve source text, conditional children, key contexts, action capture, callback targets, focus IDs, toggle/disabled state, error precedence, match counts, limit tooltip, loading spinner, folding controls and layout/style tokens. `activate_element` checks disabled state, upgrades the weak target, applies the source focus target and dispatches the real V action. A native GUI adapter maps those tokens to GPUI or another toolkit; this module does not implement GPUI's pixel layout or GPU renderer.

The imported source constants are pinned exactly: `MAX_TAB_TITLE_LEN = 24`, replacement placeholder `Replace in project…`, include placeholder `Include: e.g. src/**/*.rs`, and exclude placeholder `Exclude: e.g. vendor/*, *.lock`. Tab titles remove newlines and keep 24 Unicode scalar values before appending an ellipsis when needed.

## Unicode and attribution

The pinned Zed toolchain specifies Rust **1.100.0**, whose generated Unicode tables use **Unicode 18.0.0**. `unicode_uppercase.v` expands that exact Rust Uppercase table into 678 inclusive ranges covering 2026 code points. It handles Other_Uppercase characters that cannot be recognized by ASCII tests or by lowercasing. `unicode_whitespace.v` implements Rust's Unicode White_Space trimming for path patterns. Rust's full MIT notice is retained at [docs/licenses/rust_unicode_MIT.txt](licenses/rust_unicode_MIT.txt); the Unicode table is also available under Rust's Apache-2.0 alternative. The translated Zed source remains GPL-3.0-or-later.

The machine-readable [function map](project_search_translation_map.json), [comment ledger](project_search_comment_preservation.json), [constructor/action audit](project_search_action_constructor_audit.json), and [provenance record](project_search_upstream.json) identify the exact scope and V entry points. Native fixtures in `project_search_test.v` are test-only implementations; they are not installed as production fallbacks.
