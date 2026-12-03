# Message editor translation

The `messageeditor` module translates the production sections of Zed's
`crates/agent_ui/src/message_editor.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`. The file has 85 production
functions, two excluded test-only helpers, and 74 production comment entries.
The trailing inline tests are excluded under `top 200.txt`'s scope policy.
The function map also records all 24 macro sites, 117 closures, two separate
async blocks and three derives. Original comments are indexed in
`source_comments.v`; adapted explanations accompany the implementing logic.

## Ownership and execution

Build with **`v -ownership`**. Owned strings, arrays, snapshots, message payloads
and task captures move between owners. Synchronous inspection borrows through
`&` parameters and mutation uses `mut` receivers. `SharedSessionCapabilities`
and `SharedLocalCommands` wrap actual `sync.arc.Arc` allocations containing
locked shared storage. Cloning them preserves shared identity and changes are
visible through another clone. `NativeHandle` likewise owns a shared native
lease; its clone increments the Arc count rather than fabricating an unrelated
numeric alias. `WeakHandle` upgrades fail once the final strong entity owner is
gone.

Every native resource also owns a `Runtime` lease obtained from `Host.runtime()`.
Its destructor releases the native entity, future or subscription before
releasing that runtime lease. An exported entity or pending task therefore
keeps the native implementation alive after the `Host` wrapper leaves scope.
A host adapter must construct handles with its own runtime lease; independently
retained native handles must be represented by separate tokens whose release
callbacks release precisely those retained leases.

The pinned V checker accepts a returned array-field reference across a later
move of its source, even with a named lifetime. The production capability
getters consequently return independent owned immutable command/skill catalog
snapshots. Scalar prompt capabilities return by value. This avoids exposing the
untracked loan while preserving each inspection's values. The rejected API
design is reproduced in `ownership_fixtures/returned_array_borrow_gap.v.txt`;
it is a documented compiler probe, not a passing ownership check. The actual
snapshot's use after move is rejected by the ownership checker.

Generated-C and resource-count checks also found missing automatic cleanup for
temporary weak upgrades in several methods, an owned request returned through
an indirect native callback, and cloned foreach handles in native-owner loops.
Those paths now explicitly release their temporary owners and use indexed
borrows when cloning an existing lease. Filtered readiness senders are dropped
at the source's specified point. Constructor subscriptions move through a
destructive pop helper because the pinned compiler otherwise frees the moved
reply array before returning the editor. The example checks that subscriptions
stay alive until editor destruction and release exactly once.
`Host.call` consumes the complete `NativeRequest` with `drop_owned`, including
nested delegate, capability, image, event and handle fields, on success and
error. Native-handle `drop()` is idempotent through its Arc. The optional-return
`insert_project_path_as_context` helper already emitted the required cleanup
and retains its original implementation. The lifecycle example covers repeated
completion callbacks, early-return and successful insertion paths, nested
request owners, readiness sender ordering, and weak expiration after
editor/workspace destruction.

`BackgroundTask` and `ContentTask` are unique owning continuation records. The
native foreground executor takes ownership of detached tasks through the host
scheduler callback and repeatedly calls `poll()` after relevant wakeups. It
must keep a detached task alive independently of the `MessageEditor` instance
that created it. A completed task, or one abandoned after an error, is dropped
by the executor. Dropping native future leases cancels/releases the matching
native future according to that primitive's semantics. No borrowed stack
reference is retained across an await.

The clipboard resolver first resolves entries in their original order, then
inserts images sequentially and starts path-mention futures. It waits for all
path futures before releasing added worktrees. A bitmap suppresses duplicate
image-file insertion; a recognized image file does not become a project-file
mention when image insertion is unsupported. Content tasks snapshot command
validation inputs when created but obtain the editor's text and crease snapshot
after pending mention resolution completes, as the Rust implementation does.

## Native dependency contract

`NativeRequest`, `NativeOp` and `NativeReply` are typed boundaries for missing
sibling modules. `Host.call` borrows each request only during the call. An adapter
that retains data asynchronously must clone owning data and native leases
before returning; request cleanup does not release a clone the adapter owns.
The lifecycle example queues such a clone and verifies that it remains alive
until the deferred callback is consumed. The default `missing_host()` returns explicit errors for
operational calls and rejects task scheduling.

The request tags are primitives from Editor/MultiBuffer, MentionSet,
PromptCompletionProvider, Project/Workspace, GPUI, protocol URI conversion,
clipboard and image loading. Slash validation, prefix suppression, paste
precedence, message reconstruction, selection serialization, command hints,
image deduplication, source-content filtering, task ordering and render/action
decisions remain implemented in this module.

| Native operations | Required results and behavior |
| --- | --- |
| `new_editor`, `new_mention_set`, `workspace_project`, `focus_handle` | Return one owned `NativeHandle`. Editor construction must honor `EditorConfig`, register the translated add-on, and use `custom_context_menu` for context-menu decisions. |
| `install_completion_provider` | Retain the supplied delegate and entity/weak leases. Delegate methods execute the translated capability and event behavior. |
| `subscribe_editor`, `subscribe_focus_in`, `subscribe_focus_out` | Dispatch native events to `MessageEditor.handle_editor_event` and `focus_event`. Focus subscriptions with `boolean=true` are detached natively; the editor-event subscription returns an owning lease. |
| `snapshot` | Return one owned `Snapshot`, with UTF-8 byte ranges, resolved crease URIs/payloads, biased selection anchors and the index of the newest selection. A URI with no payload denotes a known unresolved mention. |
| `anchor_before`, `anchor_after`, `anchor_to_buffer`, `bias_left`, `bias_right` | Return an optional scalar `Anchor` in `anchors`. Preserve native CRDT identity and bias. `resolve_anchor` returns the current byte offset in `number`. |
| `parse_slash_command` | Use the sibling completion parser; return zero or one `ParsedCommand` with the source range, parsed name and argument-presence flag. |
| `parse_uri`, `make_uri` | Use the sibling `MentionUri` implementation and path style; return a canonical `Uri` including its URI string, Markdown link, display name, icon and tooltip. |
| `project_entry` | Set `ready` when both the entry and its worktree exist. Return `boolean=is_directory`, the extracted file name in `text`, and the absolute path in `secondary`. |
| `insert_crease` | Set `boolean=true` on successful crease insertion and return its ID in `number`, its entity lease and a readiness-sender lease. Dropping the sender signals readiness at the point selected by the V caller. |
| `confirm_mention_completion`, `confirm_mention_uri`, `confirm_mention_git_diff` | Return native future leases with the same resolution/error behavior as the corresponding MentionSet primitives. `insert_mention` retains those future and crease leases. |
| `mention_contents` | Return exactly one future. Its ready `poll_task` result supplies resolved URI/payload pairs in `mentions`, keyed by crease ID. The V continuation removes each resolution at most once. |
| `load_external_image`, `resolve_project_path`, `open_buffer`, `language_for_name`, `default_branch`, `prompt_for_images`, `insert_images` | Start the corresponding native future; return one task lease. `poll_task.ready=false` means pending. A ready reply supplies `images`, `paths`, buffer/worktree/language `handles`, or path `strings` as appropriate. Native failure is a V error. |
| `default_branch` poll | Set `boolean=true` and `text=base_ref` when a default branch was found. Missing or failed nested results become the translated “Could not determine default branch” error. |
| `prompt_for_images` poll | Set `boolean=true` for a successful selected-path result. Cancellation and errors end the task without inserting anything. The request selects files, multiple entries, and no directories. |
| `new_mention_task`, `complete_mention_task` | Create an owning sender and shareable future for the translated pasted-selection continuation. Completion with `boolean=true` supplies `mention`; `boolean=false` supplies its error string. |
| `clipboard_read`, `clipboard_write`, `paste_item`, `paste` | Preserve entry order, decoded editor clipboard-selection metadata, standard editor paste behavior, and the V caller's event-propagation decisions. Set `ClipboardEntry.has_selection_metadata` on a successful selection-metadata decode, including an empty list; leave it false for absent or invalid metadata. |
| `completion_for_selections` | Return `boolean=true`, insertion text, and an optional confirmation callback lease. `apply_completion`, `autoscroll` and `confirm_completion` perform the source's ordered primitive effects. |
| `theme`, `image_mime`, `use_modifier_to_send` | Supply external theme/font settings, GPUI MIME support plus its canonical MIME spelling in `text`, and agent send-modifier settings. The V renderer assembles the final action and editor-style specification. |

IDs inside requests identify retained resources; the accompanying handles own
those resources. Handles passed into requests are clones of existing leases.
The adapter must not use an ID after its last lease has been released.

`ContentBlock.can_convert_to_v1` is the result of the protocol dependency's
`can_convert_to_v1` primitive, and `text_resource` distinguishes embedded text
resources from other resource variants. Imported payloads must set these fields
from the actual protocol variant. Line-ending normalization is implemented
locally with the pinned `text::LineEnding` behavior: CRLF and lone CR become LF.

## Verification

Run:

```sh
python3 scripts/record_message_editor_translation.py /path/to/pinned/zed
V_COMPILER=/path/to/v_ownership python3 scripts/check_message_editor_ownership.py
```

The ownership runner compiles every module declaration with
`-ownership -gc none -no-skip-unused -shared`, runs six expected compile-time
move failures, records the returned-array-reference compiler probe, and executes
the behavior example. Its report is
`docs/message_editor_ownership_validation.json`. Native dependencies in that
example are explicit test adapters; these checks do not claim that the live
GPUI/project/editor integrations are already implemented.
