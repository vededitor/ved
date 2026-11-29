// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

// Complete indexed comment ledger for the pinned production prefix.
// Test-only helper documentation is retained without translating tests.

// git_graph.rs:584
// /// Opens the Git Graph Tab.

// git_graph.rs:586
// /// Focuses the search field.

// git_graph.rs:588
// /// Focuses the next git graph tab stop.

// git_graph.rs:590
// /// Focuses the previous git graph tab stop.

// git_graph.rs:592
// /// Selects a commit half a page above the current selection.

// git_graph.rs:594
// /// Selects a commit half a page below the current selection.

// git_graph.rs:596
// /// Toggles the selected commit's changed files between flat and tree views.

// git_graph.rs:601
// /// Opens the Git Graph Tab at a specific commit.

// git_graph.rs:1169
// /// Resolves a `git::FileHistory` target from a known project path (used by

// git_graph.rs:1170
// /// callers like `project_panel` that own a focused selection but cannot be

// git_graph.rs:1171
// /// referenced from this module due to dependency direction).

// git_graph.rs:1282
// // Start at the rightmost point of the circle

// git_graph.rs:1285
// // Draw the circle using two arc_to calls (top half, then bottom half)

// git_graph.rs:1307
// /// Paints a horizontal dashed line between two x positions at a given y, used

// git_graph.rs:1308
// /// to connect a branch/tag ref label in the gutter to its commit node.

// git_graph.rs:1341
// /// Draws a commit node: a background-colored "halo" ring that masks any

// git_graph.rs:1342
// /// connector lines passing through the lane, an outer ring in the branch

// git_graph.rs:1343
// /// color, and a lighter center so the node reads as a clear, distinct point.

// git_graph.rs:1351
// // Halo: clears space around the node so crossing lines don't touch it.

// git_graph.rs:1360
// // Outer ring in the branch color.

// git_graph.rs:1363
// // Inner fill makes the node read as a ring rather than a solid dot.

// git_graph.rs:1467
// /// Per-column visibility mask owned by the view (not the resize state) so columns can be

// git_graph.rs:1468
// /// hidden regardless of whether the table is resizable. `true` means the column is hidden.

// git_graph.rs:1528
// /// Computes the height of a single commit row in the git graph.

// git_graph.rs:1529
// ///

// git_graph.rs:1530
// /// The returned value is snapped to the nearest physical pixel. This is

// git_graph.rs:1531
// /// required so that the canvas's float math and the `uniform_list` layout

// git_graph.rs:1532
// /// (which snaps to device pixels) agree on row positions; otherwise rows

// git_graph.rs:1533
// /// drift apart as the user scrolls when `ui_font_size` is fractional.

// git_graph.rs:1589
// /// Returns the column fractions in display order:

// git_graph.rs:1590
// /// `[refs, graph, description, date, author, commit]`.

// git_graph.rs:1591
// /// For path history there are no refs or graph columns, so their fractions are 0.

// git_graph.rs:1599
// // Hidden columns occupy no space in the layout, so report them as zero here even though

// git_graph.rs:1600
// // the shared redistribution helper preserves their stored width for when they return.

// git_graph.rs:1739
// // The `uniform_list` powering the table caches the item size

// git_graph.rs:1740
// // from its last layout; invalidate it so it re-measures with

// git_graph.rs:1741
// // the new row height on the next frame.

// git_graph.rs:1871
// // Only invalidate if we scanned atleast once,

// git_graph.rs:1872
// // meaning we are not inside the initial repo loading state

// git_graph.rs:1873
// // NOTE: this fixes an loading performance regression

// git_graph.rs:1879
// // Stash entries initial's scan id is 2, so we don't want to invalidate the graph before that

// git_graph.rs:1905
// /// Checks whether a ref name from git's `%D` decoration

// git_graph.rs:1906
// ///  format refers to the currently checked-out branch.

// git_graph.rs:1913
// /// Extracts a ref name (branch, remote ref, or tag) from a decoration in

// git_graph.rs:1914
// /// git's `%D` format, returning `None` for a detached `HEAD`.

// git_graph.rs:1926
// /// Renders a ref chip for the commit at `commit_idx`. Chips get a

// git_graph.rs:1927
// /// right-click handler that opens a ref-specific context menu, so that

// git_graph.rs:1928
// /// custom commands can be resolved against the clicked ref.

// git_graph.rs:2024
// /// A horizontal dashed line that grows to fill the space between a ref badge

// git_graph.rs:2025
// /// and the right edge of the refs column, visually connecting the badge to its

// git_graph.rs:2026
// /// commit node (the canvas paints the rest of the connector up to the node).

// git_graph.rs:2067
// // We fetch data outside the visible viewport to avoid loading entries when

// git_graph.rs:2068
// // users scroll through the git graph

// git_graph.rs:2739
// /// Builds a context menu listing the refs that aren't shown inline in the

// git_graph.rs:2740
// /// gutter. Each ref is a submenu exposing that ref's actions, so users can

// git_graph.rs:2741
// /// still act on refs hidden behind the "+N" badge.

// git_graph.rs:2774
// /// Resolves the data needed to populate a single ref's context-menu entries

// git_graph.rs:2775
// /// (its short name and any custom git command tasks). Kept separate so the

// git_graph.rs:2776
// /// same entries can be rendered both as a standalone menu and as a submenu.

// git_graph.rs:2866
// // Column visibility is persisted per item, so schedule a workspace serialization.

// git_graph.rs:2897
// // Disable hiding the last remaining visible column.

// git_graph.rs:3704
// // Commit nodes are painted before the lines, which are drawn

// git_graph.rs:3705
// // over the nodes' halos to meet their rings.

// git_graph.rs:3725
// // Match the node halo to the row's effective background so

// git_graph.rs:3726
// // the ring blends seamlessly on hovered/selected rows.

// git_graph.rs:3807
// // This means that this branch was a checkout

// git_graph.rs:3913
// /// Renders the branch/tag ref labels for the refs column, positioned at the

// git_graph.rs:3914
// /// row of the commit each ref points to. This mirrors the scroll math used

// git_graph.rs:3915
// /// by `render_graph_canvas` so the labels stay in sync as the graph scrolls.

// git_graph.rs:3955
// // Hover/selected highlight colors, matching `render_graph_canvas` so the

// git_graph.rs:3956
// // band painted behind the labels in the gutter lines up with the rest of

// git_graph.rs:3957
// // the row.

// git_graph.rs:3973
// // Background highlight bands for hovered/selected rows, painted first so

// git_graph.rs:3974
// // the labels render on top of them.

// git_graph.rs:4013
// // When a commit carries multiple refs we only render a single badge

// git_graph.rs:4014
// // (preferring the checked-out branch, falling back to the first ref)

// git_graph.rs:4015
// // plus a "+N" counter, so the gutter stays legible instead of

// git_graph.rs:4016
// // cramming several truncated chips together.

// git_graph.rs:4142
// // Right-clicks open the context menu, not the details panel.

// git_graph.rs:4266
// // Start loading the graph data if we haven't started already

// git_graph.rs:4346
// // Using grid over flexbox because the structure of this side

// git_graph.rs:4347
// // panel prvents taffy from calculating a concrete width correctly,

// git_graph.rs:4348
// // which causes problems with text reflow when using flexbox.

// git_graph.rs:4349
// // grid, on the other hand, doesn't appear to give taffy the same

// git_graph.rs:4350
// // problems.

// git_graph.rs:4408
// // This happens when we changed branches, we should refresh our search as well

// git_graph.rs:4449
// // The refs and graph columns only exist in the non-path-history layout and are

// git_graph.rs:4450
// // rendered outside the table, in sync with its scroll position.

// git_graph.rs:4738
// // Registering a drop target ends the drag here; the ratio was

// git_graph.rs:4739
// // already applied while dragging.

// git_graph.rs:4996
// // Never restore an all-hidden mask (e.g. from corrupt data); the UI

// git_graph.rs:4997
// // guarantees at least one column stays visible.

// git_graph.rs:5206
// /// The bit each display column's hidden flag is stored in, indexed by display column.

// git_graph.rs:5207
// /// The refs column uses bit 5 for backward compatibility with previously saved masks.

// git_graph.rs:5215
// /// Packs the per-column visibility mask (in display order) into a bitmask using

// git_graph.rs:5216
// /// `column_bits` from [`hidden_column_bits`], so it fits in a single integer database

// git_graph.rs:5217
// /// column regardless of column count.

// git_graph.rs:5227
// /// Inverse of [`serialize_hidden_columns`]. Bits not listed in `column_bits` are ignored,

// git_graph.rs:5228
// /// and unset bits default to visible, so a mask saved before a column existed shows it.

// git_graph.rs:5331
// /// Generates a random commit DAG suitable for testing git graph rendering.

// git_graph.rs:5332
// ///

// git_graph.rs:5333
// /// The commits are ordered newest-first (like git log output), so:

// git_graph.rs:5334
// /// - Index 0 = most recent commit (HEAD)

// git_graph.rs:5335
// /// - Last index = oldest commit (root, has no parents)

// git_graph.rs:5336
// /// - Parents of commit at index I must have index > I

// git_graph.rs:5337
// ///

// git_graph.rs:5338
// /// When `adversarial` is true, generates complex topologies with many branches

// git_graph.rs:5339
// /// and octopus merges. Otherwise generates more realistic linear histories

// git_graph.rs:5340
// /// with occasional branches.
