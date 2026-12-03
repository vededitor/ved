# Hover-link translation and native boundaries

`hoverlinks` translates all 21 production function bodies in
`crates/editor/src/hover_links.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. Production occupies lines 1–1199;
the trailing inline test module is excluded by `top 200.txt`'s policy.
The 84 production comments are preserved in an indexed V ledger, and adapted
explanations sit beside their corresponding V decisions. The source map also
records 15 macro sites, 51 closures, seven derives and one separate async block.

## What runs in V

Range containment distinguishes inclusive text-anchor endpoints from Rust's
half-open inlay byte ranges. Definition self-links and same-project-file links
are excluded at the source's respective precision. Document-link URI routing
retains file fragments through the LSP location path.

The hover state machine prioritizes resolved document links over URL and file
heuristics, then also requests definitions. It retains unresolved link ranges,
uses the highlighted word when an LSP origin range is missing, and caches misses
by trigger point. The completion logic preserves the source's distinction
between a missing result, an unresolved document range, and a result with links.
Shift selects symbol versus type-definition requests under the same source rules.

URL and filename scanning decode UTF-8 only at the cursor and nearby character
boundaries. They preserve the 2048-character/byte budget calculations, inclusive
URL hit endpoints, leading/trailing selection whitespace, quote behavior,
escaped-whitespace byte accounting, and candidate punctuation/Markdown ordering.
They do not materialize a rune array for the full buffer.

File resolution is a lazy continuation: each candidate tries its raw path first,
then parses its row/column only on a miss, tries the stripped path, tries every
raw-path language suffix, and then every stripped-path suffix. A successful
resolution stops before later candidates or parser calls. Directories are
rejected; the precise source highlight is calculated only after a file succeeds.
Navigation saturates one-based row/column coordinates before delegating clipping
to the external buffer primitive.

Click handling performs selection finalization, cache refresh and filtering,
workspace/anchor checks after asynchronous definitions, picker dispatch,
split navigation, and Find All References fallback locally. Popover scrolling
precedes context-menu scrolling.

## External dependency contracts

`NativeApi` contains typed function pointers for operations supplied by other
Rust modules or libraries. Its default operational callbacks panic with the
missing operation's name. A missing integration therefore cannot silently
report successful native work.

| Contract | Responsibility of the native implementation |
| --- | --- |
| Snapshot, anchor validity/bias/comparison, range mapping and display conversion | Preserve CRDT ordering, excerpt boundaries, buffer identity and UTF-8 anchor boundaries. Snapshot native entities retain their backing immutable snapshot. |
| Buffer text and language scope | Supply valid UTF-8 text, project-file identity and path suffixes for that snapshot. |
| `find_url_ranges` | Run the external linkify URL-only matcher and return ordered byte ranges within the borrowed input. |
| URI and fragment parsing | Preserve `url::Url`, `lsp::Uri` and `source_position_from_fragment` semantics. |
| `parse_path_position` | Preserve the external `PathWithPosition` grammar. It is called only after a raw candidate fails. |
| Document links and definitions | Return a task lease, or no task where the source API permits it. LspStore remains responsible for deduplicating shared document-link work. |
| Project path resolution | Resolve one requested candidate in the source buffer; completion reports an optional resolved path and its file/directory classification. |
| Navigation, selection, highlights, focus and actions | Execute the corresponding sibling Editor/GPUI primitives. Highlight thickness is one pixel; the host supplies the current theme's link-hover color. |
| `release_task` | Release exactly the adopted native task lease, cancelling only when `cancel` is true. Shared native owners, if any, retain their own leases. |
| `release_entity` | Release exactly the native entity lease adopted by an Entity allocation. |

Native callbacks borrow reference arguments only for the call. If a native task
needs an argument after returning, it must retain its own copy/lease. Snapshot
and entity IDs must be stable and unique within a host's lifetime. New adoption
requires an already-retained native lease; ordinary copying calls `clone()`.

## Ownership and scheduling

`Entity` and `Host` have real `sync.arc` storage. `Entity.clone()` shares the
same allocation. `WeakEntity` uses `arc.Weak`, and `upgrade()` cannot resurrect
a dead value. `OpenDefinitionLocations` owns an Arc of its payload; `clone()`
and `eq()` preserve Rust's pointer-identity behavior. Strings, arrays, locations,
snapshots and continuations are owned values; read-only inputs use `&`, and
state changes use `mut` receivers.

`TaskLease` is unique and implements Drop. An unfinished task is cancelled on
drop; completed tasks are closed explicitly and idempotently. Hover continuations
belong to the editor and are cancelled when hidden or replaced. Their project,
provider and buffer entities remain alive across suspension.

Detached click/navigation continuations and deferred picker actions belong to
`ForegroundExecutor`, independently of editor lifetime. The foreground host
retains this executor, calls `poll_tasks(mut editors)` on wakeups, and supplies
the current translated editor registry. Native futures finish even after their
target editor disappears; weak updates then decline to access that editor.
Deferred actions retain their focus handle and can still dispatch through it.
Drop the executor only when shutting down its foreground task domain.

The pinned ownership compiler accepts a reference to a scalar field returned
through a method across an owner move. The discarded API shape is retained
only in `ownership_fixtures/scalar_field_reference_gap.v.txt`. Production
`TriggerPoint.anchor()` returns a scalar Copy Anchor instead; the selected Rust
caller only reads that anchor, so the observable behavior is preserved without
exposing an unchecked alias. Direct owner borrows are tested separately.

Temporary optional Arc upgrades require care in this compiler. Production
upgrade sites bind the strong owner and drop it explicitly after each update.
The runtime checks verify that repeated live-editor polling does not retain an
editor after its last real owner is dropped.

The pinned compiler also inserts implicit `IClone` copies for owning-array
`foreach` bindings and can omit their cleanup. Location inspection therefore
uses indexed borrows, and definition collection consumes the returned locations
in their original order. Optional fields are inspected through checked
smart-casts, so a borrowed payload cannot become a temporary owner. Picker
construction retains the target locations and releases the consumed source
links before deferring the action. The resource regression observes exactly one
native target-buffer release through direct navigation, hover collection, click
refresh, picker dispatch, borrowed action locations and cached-link filtering;
it also checks weak-reference expiry. These changes preserve shared allocation
identity without changing the compiler or disabling ownership checks.

Native navigation and action callbacks receive owning arguments. They must
consume those arguments or retain them for asynchronous work; the synchronous
test adapters explicitly release them once their work is complete.

## Reproduction

Set `V_COMPILER` to an unmodified ownership-enabled compiler, then run:

```sh
python3 scripts/record_hover_links_translation.py /path/to/pinned/zed/crates/editor/src/hover_links.rs
python3 scripts/check_hover_links_ownership.py
```

The ownership check compiles every module declaration with `-no-skip-unused
-shared`, runs a behavior/resource-lifetime example with `-ownership -gc none`,
and requires nine negative programs to fail at their intended move/borrow
diagnostic. Its machine-readable result is
`docs/hover_links_ownership_validation.json`. The native adapters in the example
are deterministic test doubles; these checks do not claim live Zed integration.
