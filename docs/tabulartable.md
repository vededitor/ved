# Reusable table viewer translation

This module translates the 22 production functions and 41 comments in `crates/tabular_data_preview/src/table_view.rs`, lines 1–470, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (rank 558). Exact owners, source lines, production ranges, and comments are recorded in `tabulartable_translation.json`. Rust inline tests are excluded from the production inventory; the translated behavior has separate V tests.

## Preserved behavior

The table initializes editor-configured scrollbars, pixel-snapped line height, focus, one resizable column, and a top-aligned list with a one-pixel row separator. Replacing content resets the visible list immediately, updates identifier-column sizing, clears loading, and schedules recomputation. When the number of columns is unchanged, only the identifier column is reconfigured, preserving user-resized data columns. Filter errors log the original message and return without scheduling work.

Filter/sort input owns snapshots of content and filters plus the selected sorting state. A host performs the missing sibling mapping computation in the background and invokes the owned `FilterSortCompletion` on the UI thread. The callback upgrades a weak view reference, installs the mapping, uses the most recently measured row height, resets the list, and notifies. Replacing or destroying the stored task calls its native cancellation adapter. A completion after view destruction safely returns without updating the host.

Selections keep data-space anchor and focus identities. Display bounds require both endpoints to remain visible. First single-cell navigation initializes at the first displayed cell; page/edge moves and first extended moves retain the source behavior. An invisible focus falls back to display coordinate zero while preserving an extended anchor. Navigation is enabled in test and non-production builds, matching the source's test/debug gate.

Movement preserves saturating edge logic, vertical page size of visible rows minus two with a minimum of one, horizontal page movement of one column, one-row vertical reveal cushions, and twenty-pixel horizontal peek padding. Horizontal width calculation excludes the pinned identifier column and delegates actual pixel/rem conversion to the native column state.

Performance recording calls the operation once, stores elapsed duration and a fresh measurement timestamp, and returns the operation's result. Formatting sorts metric names, uses the source's f32 seconds-to-milliseconds calculation, emits three decimal places, and reports whole elapsed seconds. The clock adapter defaults to V's real monotonic clock and is deterministic in tests.

## Ownership and missing dependencies

The unique `TableView` owns an Arc-backed state so asynchronous callbacks can hold real weak references. Native interaction, column, list, and focus allocations have concrete once-only release operations; focus clones share an Arc owner. A native task cancels once and releases its backend owner. Shared content/filter snapshots use real Arc owners around typed payload interfaces. No custom table-state destructor suppresses recursive cleanup.

`DataEngine`, `DisplayToDataMapping`, and content/filter payload interfaces represent the missing sibling data engine. They supply engine mutation, mapping lookup, and immutable background inputs; filtering/sorting internals belong to that sibling. `TableHost` supplies native GPUI resources, serialized UI updates, asynchronous scheduling, notifications, logging, measured geometry, and the row-identifier width function defined outside this Rust file. `MissingServices` provides explicit typed placeholders that fail if called. Source-local navigation, selection, width-update choices, timing, cancellation order, and completion logic are implemented here.

## Validation and licensing

Tests cover constructor and replacement ordering, preservation of resized widths, task replacement and cancellation, late completion, current row height at completion, filter errors, data/display mapping, every direction and movement unit, reveal cushions, rem widths, native release counts, and deterministic performance formatting. Ownership fixtures require a moved native resource to fail at its intended use and run an imported positive shared-content control. The batch10 gate compiles all production functions in unmodified upstream V ownership mode and executes normal and ASAN/UBSAN tests.

The pinned `crates/tabular_data_preview/Cargo.toml` does not declare a package license. Existing source notices are preserved, and this translation does not invent an SPDX declaration.
