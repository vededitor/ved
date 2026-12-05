# Toolchain selector translation

Source: `crates/toolchain_selector/src/toolchain_selector.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 321 in `top400.txt`.
The source map accounts for all 30 production functions, their callbacks and
continuations, and all nine production comment tokens. There are no inline test
modules to exclude.

## Ownership and native integration

`Entity` owns a real `sync.arc.Arc[NativeLease]`. A native lease has an idempotent
`Drop` release callback. `WeakEntity` wraps `arc.Weak[NativeLease]` explicitly;
upgrading returns an owning `Entity`. The concrete wrapper also prevents an
upstream generic alias instantiation collision when several translated modules
are compiled together. `Entity.borrowed_resource` and `get` use explicit V
apostrophe lifetimes, so a native borrow cannot outlive the owning entity.

`SharedText` represents Rust shared strings with reference-counted storage.
`AbsPath` and imported JSON values retain native owning entities. Toolchain
equality compares its name, path and language, matching `language_core`'s
implementation, which deliberately excludes its JSON payload. Scope values
retain native worktree roots and shared relative paths.

The source's shared search factory is an `Arc[SearchFactory]`; it captures the
original active toolchain, project, language, relative path, root and weak
workspace. Rebuilding the search after adding or canceling uses that original
active toolchain snapshot. Candidate arrays are real `Arc[[]Candidate]` values
inside `CandidateSnapshot`.
Each matching task retains its exact snapshot while later candidate updates
replace the delegate's array. Rendered callback environments also use real Arc
ownership and capture either a weak view or the exact owning toolchain/scope
values from the source closure. Concrete `SearchFactoryRef`, `CandidateSnapshot`
and `CallbackRef` wrappers implement `Drop` explicitly for their underlying Arc.
Shared string storage explicitly drops each Arc before releasing its container.
These source-level cleanup methods retain native lifetime behavior despite
upstream omissions for nested generic Arc fields and arrays. Native result and
scope temporaries also use explicit deferred cleanup, without disabling checks.

`Host` is a required typed boundary for imports from GPUI, workspace, project,
editor, picker, open-path prompt, language registry, fuzzy matching, the database,
native paths, platform information and logging. It has no default fake results.
Native constructors store the fully constructed local selector, add view and
picker delegate. A real adapter retires these values when their native entity
dies, and destroys owned subscriptions, channel ends, pending requests and render
captures. The fixture models the same ownership table explicitly.

`SelectorUpdate.apply` and `PickerUpdate.apply` contain the local closures passed
to GPUI updates. The adapter resolves the live native target and invokes those
typed local methods with its stored model; it does not implement selector logic.
`register_workspace_action` routes to `registered_action`, and the detached
new-workspace observation routes to `register`. The path picker dismiss
subscription routes to `path_picker_dismissed`.

## Asynchronous continuations

The source futures are explicit owning, pollable state machines. Native begin
and poll methods represent the imported await points. The scheduler retains
detached `ToggleTask` and `PersistTask` values until completion. The add view
owns its waiting/resolving continuation; the picker owns its candidate fetch
task and whichever matching task its native picker schedules. Dropping those
values cancels and releases native pending operations. Scheduling an add or
picker poll registers that live weak target with the native scheduler; pending
native operations must arrange the next wake. Poll methods return whether the
operation is complete, so a host must not busy poll them.

The local control flow preserves the source's ordering:

- Toggle obtains the active editor, buffer, language, file, parent and worktree
  before waiting for the active toolchain, then weakly updates the workspace.
- Path selection consumes only the first returned path. Empty or canceled input
  leaves the path state in place; cancellation logs its channel error. A path
  clears the previous error and starts resolution without adding a notification.
- A failed resolution recreates the native picker in place, restores the failed
  query, stores the error and focuses the picker. Success chooses global,
  project or subproject scope locally and creates the name editor and three
  stable navigation entries. The source's missing-worktree contextual failure
  leaves a completed resolving variant without publishing a form error.
- Candidate loading first awaits metadata, updates the Add label and reads the
  delegate's current relative path, then queries available toolchains. It
  refreshes the returned root and placeholder before replacing candidates and
  asking the picker to match its current query. User toolchains appear first,
  in the imported BTreeMap/IndexSet iteration order, followed by detected tools.
- Empty matching builds source-order matches locally. Nonempty matching builds
  candidate strings locally and calls imported `match_strings` with smart case
  false, length penalty true, maximum 100, a fresh false atomic cancellation flag
  and the captured executor. Applying matches clamps selection to the last
  match, or zero when no matches remain.
- Confirmation starts persistence and dismisses immediately. A database write
  error is logged and still proceeds to activation. Activation obtains the
  project through the weak workspace after the database await, and stops if the
  workspace has closed.

No source task is replaced with a success flag or synchronous stub. Native
pending requests are owned values and can outlive the rendering frame that
started them.

## Exact imported primitives

Native absolute paths are opaque rather than assumed to be UTF-8 strings.
`path_parent`, `path_lossy`, `native_strip_prefix_utf8`, `rel_parent`,
`rel_display`, `path_equal` and `project_path_starts_with` must preserve the
corresponding Rust `Path`, `PathStyle`, `RelPath` and `ProjectPath` semantics.
In particular, `relativize_path` uses native `Path::strip_prefix` semantics and
requires a UTF-8 suffix before adding `.` and the requested platform separator.
It preserves the original shared string when that operation fails. It does not
normalize a Unix backslash as a Windows separator.

`to_title_case` is the imported `convert_case::Case::Title` operation, and
`unicode_lowercase` is the full Rust string lowercase operation. These required
primitives preserve multi-codepoint Unicode expansion and contextual mappings;
V's single-rune case conversion is not used as a replacement. The fixture
supplies explicit expected Unicode outputs for the cases under test.

The only native fuzzy operation is `fuzzy::match_strings`; candidate flattening,
string composition, selection, highlights and deletion remain local. Fuzzy
positions and label lengths are byte offsets, as in the source.

## Rendering and callbacks

The complete typed element tree retains platform default key context plus
`ToolchainSelector`, width 34 rem, native child views, scope navigation, focus,
IDs, labels, padding, spacing, borders, colors, toggled/disabled states,
keybindings and the two-second path-resolution animation. The native renderer
must translate these properties to GPUI primitives and register the local typed
callbacks. Footer callbacks dispatch actions through the native window.

The name form treats only an empty string as empty; whitespace names are accepted
as in the source. Scope selection notifies, while resolving and path selection
do not add notifications absent from Rust. The cancel callback exists only while
the parent selector can be upgraded.

The custom delete button captures the displayed row index, toolchain and scope.
The project removal uses the captured toolchain/scope; the local matches and
candidate arrays are filtered using the displayed index. This preserves the
source's observable behavior even when fuzzy ordering makes the displayed row
index differ from `candidate_id`.

## Validation

Compiler: latest unmodified upstream V 0.5.2,
`6d98ebd4b2500a8a3916552cb74eeda432aeecff`. Production is built with
`-ownership -nocache -cc gcc -gc none -no-parallel -W -no-skip-unused -shared`.
Behavior tests exercise path base and retry branches, cancellation, default
scopes, missing worktrees, navigation and form callbacks, toggle prerequisites,
factory recreation, asynchronous candidate ordering, fuzzy flags and byte
highlights, source row-index deletion and persistence after database failure.
Native strong-count/Weak-expiry checks cover channels, pending operations,
subscriptions, candidate snapshots, rendered callbacks and temporary results.
The focused gate includes AddressSanitizer and UndefinedBehaviorSanitizer,
two intended ownership rejection fixtures and an imported positive control.

The independently compiled module requires those native adapters to run inside
an editor. It does not replace them with fabricated native UI, toolchain or
database implementations. The compiler source and ownership checks are unchanged.
