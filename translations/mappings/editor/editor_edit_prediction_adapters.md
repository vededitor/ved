# Editor edit prediction translation (rank 106)

This module translates all 60 production function bodies in
`crates/editor/src/edit_prediction.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The original file has 2,612
lines and 98,523 bytes. Its one `#[cfg(test)]` menu-policy helper and the
test-only policy variant/diagnostic fields are excluded under this repository's
production-translation policy. All 26 production comments are indexed verbatim
in `source_comments.v`, with V-adapted copies next to their implementations or
types. The function map also records 15 macro sites, 89 closures, two derives,
and the owning continuation for the one async closure.

## Implemented decisions and algorithms

`state.v` implements provider replacement/observation, enablement and override
rules, explicit/debounced refresh, Vim visibility, active/stale state,
modifier-preview state, scroll restoration and telemetry construction.
`keybind.v` implements reverse binding precedence, full/word/line actions,
modified preview keys, compact/expanded/inline fallback rules, menu gating and
multiline-preview preference. `visibility.v` implements IME/menu/selection/
invalidation gating, CRDT range conversion, local/external jump selection,
two-row invalidation margins, leading-indent handling, inlay allocation,
replacement highlighting and provider display reporting.

`acceptance.v` implements full, next-word and next-line acceptance, partial
insertion fallback, input events, jump/scroll preview, pre-edit right-biased
fallback anchors, post-edit predicted cursor resolution, transaction history,
provider acceptance and refresh. Word selection uses Unicode scalar values and
the native Unicode Alphabetic/White_Space properties; line selection includes
the first newline. Rust `Range::is_empty` is preserved as `start >= end` where
the source tests edit ranges. Selection emptiness and inclusive invalidation
bounds retain their distinct source rules.

`render.v` implements the complete popover dispatch and rendering decisions,
including compact/expanded cursor previews, loading/stale states, inline and
modifier key labels, external jumps, scroll/eager/end-of-line geometry,
diff placement and clipping, colors/alpha, provider icons, missing-binding
tooltips/actions and deferred drawing. It returns owned declarative render
trees; the native adapter measures and paints those trees. The small
`HighlightedText::first_line_preview` dependency is also translated, with its
source blob and the other constant/primitive dependencies recorded in the
upstream manifest.

## Ownership and lifetimes

The module is built with the actual `-ownership` option on unmodified upstream
V. `Editor` and `NativeResource` are owning values. Reading them borrows with
`&`; mutations borrow with `mut`. Native resources release through their
destructor callback exactly once. Resource ID zero denotes an empty placeholder;
a nonzero resource requires a real native release function. Numeric CRDT anchors
are identity tokens, not offsets, and production code resolves them through
the native host.

Rust `Arc<str>` becomes `sync.arc.Arc[string]`. Provider delegates, immutable
buffer/display snapshots, native fonts/styles and workspace handles retain real
`Arc` owners. Provider subscriptions contain `Weak` editor targets, which must
upgrade successfully before invoking the focused-editor continuation. A provider
accessor returns a fresh owning `?Arc[Provider]`; it does not return a reference
to editor storage. Retained render nodes own their text/children/highlight data
and retain native style owners. `RenderContext.display_snapshot` owns the exact
immutable display snapshot supplied for that frame; display-map queries do not
silently read a later live snapshot.

`OpenEditorTask` owns its workspace, native future and target point. Passing it
to `detach_task` transfers ownership to the foreground executor. Calling `wait`
consumes the task, awaits the native open operation, navigates if the result is
an editor, and ignores the same late navigation/update failure that Rust ignores.
Dropping an unpolled task releases/cancels the native future and releases the
workspace owner. Source-local task/error decisions remain in `tasks.v`.

Several source shapes are expressed in equivalent forms that the current
compiler destroys reliably: owning method bodies delegate to normal free
functions, returned provider ownership uses `?Arc`, temporary settings snapshots
are consumed by normal helpers, and a returned optional buffer position is
unwrapped with `or` before use. This avoids observed array-result cleanup gaps
and duplicate cleanup of an early-returning `if` binding. No compiler changes,
`unsafe` blocks, `manualfree` annotations, garbage-collector fallback or
ownership suppressions are used. Resource-count and destructor tests cover
these exact paths instead of relying on successful compilation alone.

## Missing native module boundaries

The following are typed integration boundaries for functions owned by other
Zed/GPUI/standard-library modules. Defaults that need native behavior report a
missing-adapter error or panic; they do not invent successful responses.

| Boundary | Required behavior |
| --- | --- |
| `Host.snapshot`, `map_position`, range mappings, point/offset/bias functions | Return owning immutable snapshots; resolve native CRDT identity and excerpt membership. `map_position` includes the buffer lookup and returns `none` when it fails. `anchor_offset` resolves anchors rather than casting their IDs. |
| `Host.scope_settings`, `ai_disabled`, provider enablement | Query current project, language, file and language-scope settings. A returned `ScopeSettings` owns its strings, arrays and optional native owners. |
| Provider refresh/accept/discard/suggest/did_show | Execute the corresponding delegate operation. Suggestion results own their data. Dynamic menu/jump/tab-marker queries can override the model metadata defaults. |
| `Host.observe` | Consume a weak editor target and return an owning native subscription. Dropping the subscription unregisters the callback. Dispatch `provider_changed` only while that subscription remains registered. |
| `Host.bindings` | Return bindings for the specified action in `key_context_internal(true, window, cx)` order. The translated code performs reverse precedence and key selection itself. |
| `Host.highlight_edits` | Call the missing `EditPreview::highlight_edits` primitive with the already-filtered buffer-coordinate edit list and `include_deletions` flag. |
| Unicode callbacks | Supply the same Unicode Alphabetic and White_Space properties used by Rust's `char` methods. The V module performs the prefix-selection algorithm itself. |
| `Host.file_name` | Supply native `file.file_name(cx)`; this is distinct from parsing an absolute path. The module applies the source extension rules to that basename, including dotfiles and trailing dots. |
| `Host.debug_path` | Supply Rust-compatible `Debug` text for the native `Some(Path)` value, including quote/backslash/control/non-Unicode handling. The module formats the surrounding error and handles `None` itself. |
| `Host.find_project_path`, `open_path`, `await_open`, `navigate`, `detach_task` | Find the project path; open with `None` position and focus `true`; await an item; downcast to editor; call `go_to_singleton_buffer_point`; schedule the consuming task with native error logging. |
| `RenderHost` | Resolve the supplied immutable display snapshot; measure native lines/elements/fonts; supply current icons/refresh state/theme blending/key capitalization; prepaint, consume deferred nodes, and dispatch typed actions. |

## Synchronous editor-effect contract

`Host.effect(mut Editor, Effect)` consumes an owning command and executes it in
call order. It must update the model's snapshot, selection, menu visibility and
last transaction ID before returning when the corresponding native operation
changes them. The next translated step can therefore resolve post-edit anchors
against a fresh snapshot. Retaining an `Effect` for asynchronous processing is
only appropriate after satisfying the immediate mutation contract.

| Effect | Native operation and fixed arguments |
| --- | --- |
| `notify`, `hide_context_menu` | `cx.notify()` and the existing editor menu-hide operation. |
| `unfold` | `unfold_ranges(ranges, inclusive=true, auto_scroll=false, cx)`. |
| `select` | Select the singleton target range; `.newest` requests newest-selection scrolling and `.none` uses no-scroll selection effects. |
| `clear_row_highlights`, `highlight_rows`, `autoscroll_fit` | Operate on the edit-prediction-preview row-highlight key; requested highlight scrolling is explicit in `autoscroll`. |
| `edit` | `buffer.edit(edits.iter().cloned(), None, cx)`, applying the translated owning edit list. |
| `input_handled` | Emit `EditorEvent::InputHandled { utf16_range_to_replace: None, text }`. |
| `replace_selections` | `replace_selections(text, autoindent_mode=None, window, cx, apply_linked_edits=false)`. |
| `selection_history` | For the supplied newly observed transaction ID, snapshot the current native `selections.disjoint_anchors_arc()` and clone the current `add_selections_state`, then call `insert_transaction`. The scalar model selection is descriptive; the native disjoint-selection snapshot remains authoritative. |
| `splice_inlays`, `clear_highlights`, `highlight_text` | Add/remove the explicit inlay IDs or use the edit-prediction text-highlight key and the supplied ranges/style. |
| `set_scroll_position` | Restore the native position resolved from the saved shared scroll anchor and current position map. |

Telemetry uses its separate borrowed-native-target callback because the source
method only borrows the editor. Its owning payload contains the event name,
provider, optional prediction ID, accepted flag and optional native filename
extension. Rendered UI callbacks retain owned action descriptors rather than
references to the editor or borrowed strings.

## Validation

Run `bash scripts/update_v.sh` first, as required by `AGENTS.md`, and use the
absolute refreshed compiler path as `V_COMPILER`. The focused entry points are:

```sh
V_COMPILER=/absolute/path/to/v bash scripts/test_editor_edit_prediction.sh
V_COMPILER=/absolute/path/to/v bash scripts/sanitize_editor_edit_prediction.sh
python3 scripts/audit_ranks_102_106.py /absolute/path/to/zed-source --module editoreditprediction
```

The build gate includes every declaration with
`-nocache -ownership -W -gc none -cc gcc -cflags -pipe -no-parallel -no-skip-unused -shared`.
The focused suites compile directly, avoiding a separate ownership rebuild of
the `vtest` utility. Their module-specific temporary directory keeps parallel translation outputs
separate. The supported `-nocache` flag reparses original module sources: a warm
stock cache serialized `Arc.get`'s named-lifetime signature with a missing
closing brace in `arc.vh`. Fresh-source compilation avoids that parser failure
without weakening ownership checks or altering the compiler.

There are 16 core and eight renderer behavior groups, seven negative ownership
fixtures that require the intended source line and diagnostic, and two positive
controls that compile and execute. Tests exercise Unicode and key precedence,
settings/refresh/menu/IME rules, local/distant/external predictions, inlays and
replacement highlights, inclusive invalidation boundaries, full/partial cursor
placement and transaction capture, preview scroll restoration, native filename
and debug formatting, native snapshot/settings lifetime, provider subscription
cleanup, pending-task cancellation/completion, render geometry/masks/colors,
first-line UTF-8 highlight clipping and delayed native-style ownership.

AddressSanitizer runs both behavior suites with `detect_leaks=0`; this checks
invalid access/double release rather than claiming whole-process leak freedom.
Independent Arc counts and exact native destructor markers verify the resources
that this translation owns. The sanitizer script also fails on the runtime's
`double string.free` diagnostic. The JSON validation report records the actual
compiler version/revision, commands and successful checks.
