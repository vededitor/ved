# Code context menus

This module translates all **66 production functions and 80 logic comments** in `crates/editor/src/code_context_menus.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, rank 139. The source, translated local policy and tests are GPL-3.0-or-later. Rust-derived Unicode data retains its separate MIT notice. The inline Rust test module is excluded from production accounting. Comments are retained in `source_comments.v`; the map identifies each source function and named implementations of its render/asynchronous closures.

## Local behavior

The wrapper guards navigation by visibility, delegates origin/rendering/aside behavior, exposes the actual primary scroll owner and restricts Markdown focus and aside scrolling to completions. Selection skips headers/dividers, wraps, reverses for a flipped list, preserves an unchanged index, scrolls with the nearest strategy, informs the optional provider, resolves documentation, starts nearby parsing and notifies.

Normal construction groups filter candidates by their optional starting anchor and builds separate label candidates. Snippet choices create custom completions with the selection range, score-one entries, no provider resolution and no documentation display. Default display options preserve the fixed-width choice. Group changes insert dividers and optional headers; initial selection finds the first selectable row.

Visible resolution always starts with the selected candidate, including already documented selections. It predicts 12 visible rows at the edges when no rendered range exists, otherwise uses the previous range, expands by four wrapped entries on each side, skips documented nonselected candidates and clamps a stale index with the source diagnostic. Resolution completion notifies; nearby parsing runs only when the menu ID still matches.

`FilterJob` owns the snapshot, original query, candidates, cancellation state, native task and exact provider captured by `filter`. Anchored queries use native snapshot text ranges. Batches perform smart-case fuzzy matching with limit 1000 and rematch only labels that differ from filter text. Label positions are stored separately. Completion data is read again after matching, as in the source's foreground stage. Optional sorting precedes snippet-key deduplication. Installation checks the active menu ID. Replacing/dropping a menu marks the shared cancellation state. A pending poll never fabricates completion.

Sorting preserves word-start tier, exact filter text, snippet placement, reversed `OrderedFloat` score, positions, exact-case count, optional server sort text, kind and label. Keys are built once. Stable ties, NaN and signed-zero behavior match Rust. Snippet disabling removes LSP snippet-kind completions. Word splitting follows pinned `editor/completions.rs`; first lowercase, uppercase and alphanumeric predicates use exact Rust 1.100.0 Unicode 18 tables. `sort_unicode_provenance.json` and `generate_sort_unicode.py` record/reproduce the data. An exhaustive all-codepoint digest checks equivalence.

The 16-entry Markdown cache preserves candidate/completion-match keys, source/new-text fallback, resets, exact rotate-and-swap promotion, oldest-entity reuse and previous-menu conversion. Prefetch follows outward wrapped order with two entries on either side. Asides preserve documentation variants, defer parsing Markdown, retain scroll ownership and preserve dimensions/padding/occlusion. URL callbacks retain a weak editor and resolve its workspace at click time. Aside scrolling preserves X and applies half the vertical amount after subtracting 16 pixels from height.

Lists and rows are owning render descriptions. Width counts Unicode scalars and eligible single-line documentation, preserving last-row ties. Rows retain stale-label validation before reusing fuzzy byte positions, syntax-weight removal, LSP deprecation styling, label splitting, suffix alignment, Unicode whitespace trimming, color-over-icon precedence, kind badges, list sizing and scrollbars. Kind/color projections are gated by the source's LSP/kind rules. Clicks stop propagation, confirm and detach tasks. Actions/tasks/debug scenarios retain flattening, labels, flipped navigation, width and truncation behavior, click handlers and conditional asides.

## Ownership

`ActionHandle` owns `Arc<ActionResource>`; its supplied destructor releases the native value. Buffers, providers, tasks, scroll handles, registries, Markdown and actions retain actual native owners. `WeakActionHandle` models weak editor captures. Native callbacks borrow inputs and must clone any handle retained after return.

`Shared[T]` replaces `Rc<RefCell<T>>` with an Arc and a concrete native mutex owner. Snapshots own cloned payloads; replacement moves a payload under the lock. Copy-only scroll/Markdown-status/cancellation values are copied under the lock. No borrowed payload escapes. Cancellation synchronization is stronger than Rust's relaxed atomic ordering and preserves its behavior.

Zero-or-one owning arrays model optional owning fields where current V aggregate-option projection is unsafe; scalar options remain ordinary options. `as_match` and `LabelParts` return owned versions of Rust's borrowed projections. The action iterator retains its contents while yielding owning entries. Narrow unsafe sort addresses refer only to stable borrowed arrays during synchronous comparisons and never escape.

Destructors release original fields directly, clear owning elements before freeing arrays and drop Arc/native owners. Mutable menus and named constructor/request/result owners use lexical cleanup to cover current compiler suppression after some borrows/fallible calls. The menu destructor is idempotent. Consuming request wrappers guard their values before lending them to native callbacks.

## Explicit external adapters

`CompletionHost` supplies typed unavailable adapters for scroll creation, buffer snapshots/text ranges, fuzzy tasks, provider resolution/detachment, Markdown creation/observation/reset/status, editor confirmation/workspace lookup, native operations, `styled_runs_for_code_label` and `gpui::combine_highlights`. The last two remain external sibling primitives: local code still validates label correspondence, transforms syntax runs and builds every row/layout branch. `CodeLabel.native` and `Completion.native` retain foreign values needed by adapters. Their fields, including filter text and sort keys, are exact sibling projections supplied by the bridge. The local kind/color gates reject inconsistent non-LSP projections.

`ActionHost` supplies native y-flip/scroll/notification/confirmation/detachment/text-wrapper services. Defaults return unavailable errors. Void controller handlers record errors; fallible render/constructor/poll APIs return them. The bridge supplies snapshots and current style/settings, retains detached tasks in its scheduler, routes resolved-menu and Markdown notifications and realizes the descriptors through GPUI. Fuzzy matching, language servers, Markdown parsing, text measurement, GUI realization and scheduling remain explicit external services; production never substitutes successful approximate fixtures.

## Validation

The shared driver compiles every declaration with the latest unmodified compiler using `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`. Behavior and positive ownership controls run with ASan/UBSan. Independent native counters verify resource release and Arc counts. Negative fixtures exercise a consuming constructor and a direct lifetime-bound borrow. Injected services/counters are isolated in tests and native test headers.

```sh
python3 scripts/audit_top200_batch_115_149.py /workspace/scratch/b4ce3ed7f57a/zed-upstream --module codecontextmenus
python3 scripts/validate_top200_batch_115_149.py --module codecontextmenus --sanitizers
```

The final report records compiler revision, module fingerprint and outcomes. These gates validate the local policies and ownership contracts; native editor/provider/GUI integrations remain the explicit boundaries above.
