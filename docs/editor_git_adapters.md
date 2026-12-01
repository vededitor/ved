# Editor Git adapter contract

`editorgit` preserves the selected source's algorithms in ordinary V functions. Missing sibling modules are represented by typed queries, commands, factories, owned callbacks and resumable tasks. Every default host callback returns an explicit missing-adapter error; synchronous wrappers panic on that missing boundary. A missing dependency never pretends that staging, saving, rendering or navigation succeeded.

## Native and editor ownership

`Native` owns an actual `sync.arc.Arc[NativeCore]`. `clone_native` retains the same allocation; `WeakNative` owns a real `sync.arc.Weak[NativeCore]`. `retain_parent` stores service parents inside that original allocation, preserving weak identity when a returned native value outlives its factory. Its final destructor invokes the native release callback first, then releases retained parents outside the parent-storage lock. The host must not introduce a parent cycle.

`EditorHandle` and `WeakEditor` use the same real Arc/Weak model around shared editor storage. `Editor` contains weak self identity, native editor/buffer/focus owners, optional project/workspace owners, source state and cancellation tickets. `update_editor` exposes a scoped mutable borrow under the storage lock. Native synchronous leaves must respect the source GPUI borrowing rule and must not reenter that same editor while its borrow is active. An explicit self action target reports an entity-borrow error; an expired target logs and returns without falling back to the source editor.

Optional owning values use zero-or-one arrays. Copy-only options, such as bounds and block height, remain actual V options. Collection results use owning aggregate wrappers. Native IDs in synchronous requests identify resources whose owners remain borrowed by the caller or are explicitly retained in the request. They are not substituted for ownership.

All host-produced native values retain `Host.owner`. Complete sibling values such as `BlameEntry` and `ParsedCommitMessage` have owning native payloads. The adapter must preserve their full metadata, not just visible text; local code only accesses the fields needed by the selected source. Renderer global values and revision repositories retain real native owners, while workspace arguments to blame rendering actions use real weak owners.

## Host operations

| Entry point | Ownership and meaning |
|---|---|
| `query(context, &Query) !Reply` | Synchronously borrows a typed request; returns independent values and retained native owners. Queries are nonmutating sibling operations, except source-defined cache/snapshot work in their native implementation. |
| `command(context, &Command) !` | Synchronously performs one native leaf operation. Retained callback/native payloads must be cloned or consumed into native registration before the borrow ends. |
| `create(context, &CreateRequest) !Reply` | Constructs source-required native objects or receivers. It does not implement local selection, staging, review or task algorithms. |
| `subscribe(context, Callback) !Native` | Consumes the callback, owns its captures and returns an owning subscription ticket. Final ticket release unregisters and destroys its callback. |
| `spawn(context, Task) !Native` | Consumes an unpolled local task and schedules a later executor turn. Returns a cancellation ticket. It must never eagerly poll while the originating editor borrow is held. |
| `poll(context, &Native) !PollReply` | Polls one native timer/save/permalink/display-diff receiver. Pending remains pending. Success, failure and owning result payloads remain distinct. |
| `render(context, Node) !Native` | Consumes a complete local render tree, owns all children/callbacks/captures and materializes a native element. |

Factory failures that belong to asynchronous source operations must become failed receiver results. The fallible adapter signature also distinguishes missing/invalid host implementations from valid source operations. Synchronous APIs that the Rust source treats as nonfallible must satisfy their native contract rather than returning a fabricated result.

## Snapshot and query boundaries

`Snapshot.owner` retains the complete native immutable editor/multibuffer snapshot. Its typed fields expose the selections, explicit newest selection, settings, theme and buffer information needed by local branches. The newest selection is independent of the document order of `selections`. For restore, `Command.selections_snapshot` owns the exact snapshot from which `all::<usize>` must be reconstructed, preserving selection IDs, direction, goals and every native selection field. The auxiliary offset list is not a replacement for this complete selection payload.

| Query family | Exact native operation |
|---|---|
| `snapshot`, `theme` | Capture immutable editor/buffer/display state or current app theme. |
| Anchor/point/display conversions | Preserve the exact CRDT anchors, excerpt path index, optional diff-base anchor, biases and native point conversion. Both queried display-range endpoints use BiasLeft; output hunk endpoints retain their source Left/Right choices. |
| `line_len`, `anchor_valid`, `anchor_compare` | Source buffer length/validity/order primitives. No approximate numeric anchor ordering is used in production. |
| `excerpt_containing`, `excerpt_anchor` | Preserve absence and excerpt context. End excerpt projection is attempted before hunk excerpt projection, matching short-circuit order. |
| `hunks_range`, `diff_hunk_before` | Native diff iterator results in their original order, including deleted/empty and excerpt-edge behavior. Local selection filtering and wrapping remain in V. |
| `diff_for`, `diff_for_buffer`, `diff_main_buffer`, `diff_hunks_base_range` | Owning diff lookup and exact sibling snapshot operations. Local grouping is consecutive; local matching picks the first exact base-byte range. |
| `buffer_for_id`, `range_for_buffer`, `buffer_ids_for_range`, `range_to_buffers`, `buffer_offsets`, `base_point` | Native multibuffer/editor/project position primitives. `range_to_buffers` retains each full buffer snapshot and returns exact offsets/points in source order. Its `file_path_at` selector is the source path-at-position leaf. |
| `buffer_project_file` | Checks the supplied native buffer's current file with the sibling `project::File::from_dyn` discriminator. It returns only the boolean; supplied-buffer iteration, filtering and task creation remain in V. |
| `operations`, `base_text_slice`, `has_expanded` | Read diff capabilities, exact base rope text and expansion state. Local capability decisions, sentinel exclusions and restore edits stay in V. |
| `editor_addons`, `git_status_override`, `project_git_status` | `editor_addons` returns owning native addon handles in the editor's source iteration order. V queries each addon in that order and stops at the first present override. `git_status_override` invokes only the targeted addon's method for the supplied buffer ID; it performs no collection search. Only absence from every addon reaches the distinct project fallback. |
| `is_focused`, `contains_focused`, `text`, `avatar_uri` | Prompt focus uses exact focus equality. Blame creation uses contains-focused. Text remains valid UTF-8; avatars preserve optional presence. |
| Blame/entry/revision/details queries | Exact generated/static status, row lookup, repository, highlighted SHA and sibling revision-target parsing. Entire entry/detail objects retain their native data. |
| `hash_order` | Exact external HashSet/HashMap iteration primitive over locally deduplicated keys. Local filtering/grouping remains in V; the adapter supplies the source collection's unspecified hash iteration order. |
| `debug_value` | Exact standard-library/sibling Debug for anchors, DisplayRow, DiffHunkStatus, MultiBufferOffset ranges, range/vector containers and Arc<RelPath>. The alternate-pretty flag is forwarded to these leaves; local DebugStruct formatting preserves nested indentation and trailing commas. Local type names, variants, field names and field order are composed in V. |

`TextAnchor` includes the pinned u16 replica ID, u32 Lamport value, offset, bias and buffer ID. Min/max checks use the verified Lamport extrema. Multibuffer anchors preserve Min/Excerpt/Max, full text anchor, path-key index and optional diff-base anchor. Equality of flattened sums ignores inactive payload storage.

## Mutation and factory boundaries

Expand, collapse, set-all-expanded and set-all-collapsed are distinct operations. `toggle_single_hunk` maps the distinct multibuffer single-hunk primitive, including its excerpt-end behavior and events; it is not reduced to toggling a range. Unfold receives the original two false flags, selection navigation requests center autoscroll and restore reselect requests no-scroll.

Stage/unstage commands carry owning diff, optional buffer and complete text-anchor ranges. Buffer edit carries all precollected range/text edits and `autoindent:none`. Merge-into-base carries native buffer owners and byte ranges. Transaction begin/end bracket the same local edits and selection updates as the source.

`save_editor` is Editor::save with editor/project owners and `{format:true, force_format:false, autosave:false}`. It saves the editor, including other relevant dirty buffers. `save_buffers` is the distinct Project::save_buffers operation used for range staging. Its native owners are the project followed by exactly the locally selected existing dirty buffers in hash order. The two save operations must not be conflated.

Prompt and inline-editor factories construct source single-line editors. `clear_editor` maps Editor::clear, preserving its native selection/undo behavior; it is distinct from set-text. Block creation carries sticky style, below placement, height and priority 0. Native editor storage owns block render callbacks. Remove-blocks releases those registrations; resize and replace update the existing block without removing and reinserting it. Replace must release the old renderer when replacing it.

`markdown`, `scroll_handle`, `blame`, `timer`, `get_permalink` and `open_display_diff` construct only the named sibling/native object or receiver. The permalink receiver is given the locally chosen underlying buffer and base row range. The display-diff factory is called for every eligible project file before polling the join.

An `open_display_diff` receiver must retain the supplied buffer and every project/GitStore dependency it needs after `create` returns. The factory borrows its request, and the consumed input `Buffers` collection is released when task construction returns. The generic adapter retains `Host.owner` automatically; the native factory remains responsible for retaining its other input dependencies for the receiver's lifetime.

## Task and callback protocol

The executor owns a `Task` and invokes `poll_task` on later turns. Its cancellation ticket owns the registration, not an invented numeric identifier. Releasing an attached ticket drops the pending task and receivers. `detach_task` changes that native cancellation policy before the caller releases its ticket; `flag` selects detach-and-log-error versus detach. A running poll must keep its own task storage alive while editor code removes the stored cancellation ticket.

`poll_task` preserves pending, ready and failed results. Stage/toggle tasks await save and then acquire a fresh snapshot. “Stage and next” navigates immediately after scheduling; a nonempty selection suppresses navigation. Blame timers are created when their task is first polled. Ignore-timeout popover display still waits for an executor turn. Existing popovers only cancel hide, leaving entry/position/grace untouched.

`update_uncommitted_diff_for_buffer` borrows the caller's explicit project and consumes a `Buffers` aggregate, translating the source's `&Entity<Project>` and `IntoIterator<Item = Entity<Buffer>>` inputs. Each element owns a native buffer entity. The function iterates exactly those supplied buffers in order, checks each buffer's current project-file discriminator, skips non-project files, and starts their display-diff requests through the supplied project. The caller may provide a subset, duplicates, or a project distinct from the editor's stored optional project. Removing a custom renderer explicitly supplies the current editor project and all current buffers, matching that source call site.

Uncommitted-diff tasks hold a strong editor and multibuffer. Each child is polled independently; completed values are stored by original index, so out-of-order readiness cannot reorder results. All children complete before the renderer guard. Errors are flattened away and the native buffer update is invoked even for an empty successful list. Completion explicitly releases receivers, ranges, entries, weak/strong editor captures and host ownership; a retained completed/shared ticket therefore does not keep the editor alive. Cloning a pending Task is an owning representation operation, not permission to schedule the same future twice; the executor runs one stored task identity.

Callback kinds preserve the source captures. Review block callbacks own prompt/key and a WeakEditor. Newline callbacks own native registration context and weak editor. Hunk action callbacks hold strong EditorHandle; their tooltip nodes own the focus handle. Stage/unstage uses the zero-length start-anchor range, restore converts start to a zero-length point range, next converts the end and previous the start, then navigation expands the current selection. Mouse-down registration for `start_drag` is specifically left button. Review action callbacks dispatch the window action without inventing a direct editor action path.

The host must release callback registrations and render trees when their native owner dies. Callback and task destructors release descendants before their service context. Original native Arc identity is retained when attaching service parents; no intermediate wrapping control block is used.

## UI representation

`Node` is a typed owning tree. Node kind, ordered attributes, children, native elements and callbacks preserve the source layout and branching. Pixel/rem scale values and semantic icon/label color values are distinguished by attribute kind; native materialization must interpret those kinds as the corresponding GPUI/UI builder method. Tuple element IDs preserve their row component. Tooltip action text and focus owners remain retained until the tooltip registration is destroyed. UI event callbacks must also honor native disabled behavior.

Review display text uses `raw_text`, not a Label widget. Edit mode is selected by actual inline-editor presence rather than `StoredReviewComment.is_editing`. Display mode intentionally has an Empty action child. Editable action rows contain gap1 without an extra shrink constraint. Review overlay/header/action labels, avatar sizes, hover alpha multiplication and all original button decisions are local.

The renderer interface has its actual required method plus concrete default/hidden/hidden-unstaged implementations. Its default staged predicate is `!has_secondary_hunk`; hidden-unstaged overrides it with false. A custom renderer retains its native owner and receives the full owning render request.

## Representation costs and limits

The implementation uses owning snapshots and independent string/array clones where the measured compiler cannot safely return a nested borrow or partially transfer a field. Immutable Arc<RelPath> path content is copied into an owned normalized UTF-8 string; its source content equality is preserved. Hash collection storage and native UI materialization remain adapters. Source linear searches are preserved; extra clones and wrapper allocation change cost, not the source selection/order/state rules. This validation targets 64-bit usize-compatible values and makes no 32-bit ABI claim.

No real repository mutation, network request or editor window is needed by the deterministic tests. Passing them validates this module's behavior and ownership boundaries; actual editor integration still needs these native adapters.

## Source comments

All 140 comments attached to production declarations or logic are translated beside their V counterparts. Comments about the two excluded test helpers remain in the complete 146-entry verbatim source ledger. `scripts/check_editor_git_comments.py` checks the precise translated comment locations against `docs/editor_git_inline_comments.json`; the ordinary source audit also checks the full original ledger.
