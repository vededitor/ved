# Rank 103: file finder

This module translates all 86 production function bodies and all 83 production
comments in `crates/file_finder/src/file_finder.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`. The source has no inline test body;
its two separate test modules are excluded. The function map also records the
20 macro sites, 138 closure sites, seven derive sites, seven explicit async
blocks and nine async closures. The async closures are also indexed separately
with their existing owned task/capture mappings; they are included in the 138
closure total. This source has no async function declaration. The derive ledger distinguishes generated cloning/defaults/diagnostic
formatting, explicit equality and ordering, and unused private Rust traits.

## Local behavior

The V code implements query seeding and Unicode whitespace normalization,
100-scalar query limits, line-range parsing and navigation clipping, worktree
qualified selection equality, project-panel rank ordering, history matching and
filename-only filtering, single-file worktree deduplication, bounded sorted
insertion, stale-search rejection, cancellation-aware result extension, channel
subsequence matching, create-file placement, selection preservation and the
row-suffix exception to skipping the active file. It also implements history
invalidation, multi-selection and absolute-path alias deduplication, ignored-file
mode cycling, diff-prefix handling, debounce decisions, absolute-before-relative
searching, preview and split policies, batch focus rules, labels and highlight
positions, home-directory replacement, path elision and render/action plans.

`MissingNativeApi` provides compiling placeholders for **other modules**. The
source-local state transitions execute in the V module. Placeholder errors name
the missing integration service.

## Native adapter contract

`NativeApi.snapshot` supplies a coherent project/worktree/channel snapshot.
Worktree IDs, visibility, single-file roots, file entries and ignore flags are
inputs, not invented results. `settings` supplies the resolved user settings,
font metrics, home directory and the platform's default key context.
`small_width` must be `picker::DEFAULT_MODAL_WIDTH.to_pixels(window.rem_size())`.
The modal-width conversion uses the pinned `ModalWidthContent` implementation:
small/base, full/window, and the maximum of base and window minus 1,024, 768, or
512 pixels for medium, large, and extra-large.

`fixed_matches` and `search` are the `fuzzy_nucleo` boundaries. They must preserve
its scores, UTF-8 byte highlight offsets, path prefixes, relative-ancestor
distances, ignore settings and cancellation flag semantics. A search request
limits fuzzy results to 100. History filename filtering, ordering and duplicate
suppression remain local.

`parse_position` is the `util::paths::PathWithPosition` boundary; it must provide
the pinned parser's path/row/column behavior. The local parser handles the
file-finder-specific `:start-end` form before calling it. The deterministic test
adapter uses the already translated `utilpaths.parse_position` for its ASCII
position fixtures. `unicode_lowercase` must implement Rust's whole-string
Unicode lowercase semantics, including expansions and contextual casing; the V
ASCII fast path is local. The native Unicode placeholder reports an error rather
than silently substituting a different Unicode transform.

`begin_resolution` starts a native filesystem or project resolution immediately.
It returns one unique ticket; `wait_resolution` awaits that ticket and
`release_resolution` releases it, cancelling outstanding work if needed.
History and exact-path checks start their independent tickets before waiting.
Exact-path results are collected after fuzzy search, matching the source order.
`resolve_project_path`, `open_path`, `go_to_range`, `split_pane` and timer calls
are external await or UI boundaries. They must finish or report errors before
the translated continuation proceeds. None may retain borrowed parameters.
The native workspace owns a pane returned by `split_pane`; the returned pane ID
is a weak native reference which `open_path` must validate before use.

`register` connects the declared events to the translated handlers. The toggle
handler opens a new `FinderOpenTask` after computing `seed_query`, or calls
`FileFinder.toggle` on the active finder. Project entry events call
`subscribe_to_updates`; additions/removals request a picker refresh. Native UI
integration supplies focused/active item query suggestions to `seed_query`.

`FinderRender`, `RenderedMatch`, `SearchbarTrailer`, `PreviewUpdate` and
`PickerAction` are owned render descriptions. The renderer must apply their
layout flags, highlight byte offsets, icon/checkbox/spacer slots, focus/context
and action identifiers. A rendered checkbox transfers a `Target` owner into the
render plan; unselectable channel/create rows release that element and use a
spacer. A `FinderRender` retains its picker target and searchbar tooltips retain
their focus target. A missing result is represented by `present == false` because
the supported V syntax cannot combine `!` and `?` directly.

## Ownership and task execution

Build with the unmodified V compiler and `-ownership`. `Host` is an Arc owner of
its native context. `Target` is an Arc owner of an entity/focus/element token;
`WeakTarget` preserves weak identity. The last owner releases the native token.
Resolvers are unique `Owned, Drop` tickets. Rust Arc/AtomicBool search flags use
`sync.arc.Atomic[bool]`. Search results cannot be applied to a different finder:
the completion retains the weak target and compares actual Arc allocation
identity before mutation.

`FinderOpenTask`, `HistoryTask`, `UpdateTask`, `SearchTask`, `AbsoluteTask` and
`OpenTask` own their captured query/history/result buffers and host references.
Their `run` methods consume them. The external executor consumes `OpenTask`
through `schedule_open` and must invoke `run`, or release the task on cancellation.
A native picker integration drives update/history/search tasks against the
matching delegate, respecting the host application's foreground executor.
Only source-local work is implemented here; the module does not create a native
GPUI event loop or a parallel fuzzy/filesystem runtime.

Independent project, match and path snapshots explicitly clone strings/arrays.
This replaces immutable Rust `Arc<RelPath>` sharing with independent owned data
where allocation identity is unobservable in the file-finder source. Host and
entity sharing, weak identity and atomic cancellation use actual Arc objects.
The allocation and performance characteristics of snapshot copies differ.

`FileSearchQuery.path_query` returns an independent owned string slice. The
supported compiler accepted escaped references returned through a string-field
projection, so the port exposes no such borrowed string API. `borrow_query`
returns a direct named-lifetime reference to the complete query, following the
repository's existing SSH `to_cow` pattern; the compiler rejects escaping and
reassigning that borrowed owner. This preserves query data and decisions while
adding an allocation for each returned path prefix.

The retained-view audit also found that the compiler accepted both local-storage
escape and source-owner movement for `Match.relative_path` and `Matches.get`.
A borrowed `PathComponentSlice` rejected direct scope escape, but still accepted
moving its source string while the returned aggregate remained live. Therefore
relative paths, indexed matches and component slices now return independent
owned snapshots. `PathComponentSlice` owns its path string and component metadata;
its component primitive uses `utilpaths`. Three runtime tests retain the results
after their source scopes exit, including nested match strings and highlight
arrays, and execute under AddressSanitizer. The exact historical probe sources
and compiler outcomes are in
[the retained-view probe record](file_finder_retained_borrow_probes.json).

Arc upgrades use named local bindings. An ignored optional upgrade (`if _ :=`)
left a temporary strong owner alive in a focused compiler probe. Imported
method bodies also omitted local/parameter destruction, as already documented
for the SSH/WGPU ports. The public methods therefore forward their exact
move/borrow signatures into private free-function implementations; the
[source adaptation map](file_finder_method_cleanup_adaptations.json) identifies
those helpers. Native-resource counters check the complete workflow and simple
owner/weak-owner cases. No ownership suppression, unsafe ownership cast or
compiler patch is used. The only explicit `unsafe` in the module releases the
native API holder array from the host destructor, following the repository's
existing Arc host pattern.

Create-file preview construction uses its own ordinary function so its owned
display string lives at function scope. The compiler's cleanup of the earlier
branch-local construction freed the promoted string twice. The helper preserves
the same branch decisions and ownership transfer; the sanitizer run verifies
that the complete preview and resource-release workflow executes without a
memory diagnostic.

## Verification

Run `V_COMPILER=/path/to/v scripts/test_file_finder.sh` to compile every
production declaration, execute the behavior tests and check four real compiler
ownership rejections plus a positive borrow/clone control.

Run `V_COMPILER=/path/to/v scripts/sanitize_file_finder.sh` for the same behavior
suite under AddressSanitizer. LeakSanitizer is disabled for this run; the test's
explicit counters separately verify release of native targets and resolver
tickets. This does not claim that all V string/array allocations are leak-free.

Regenerate source metadata with:

```sh
python3 scripts/record_file_finder_translation.py /path/to/zed/crates/file_finder/src/file_finder.rs
```

The function and comment audit establishes source coverage. Behavior tests use
controlled native adapters; they do not establish full GPUI/project integration
or native filesystem/fuzzy matching equivalence.
