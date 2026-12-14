// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

// Exact prefix comments. Comments from excluded diagnostic helpers are retained
// as provenance only; their Rust test implementations are not translated.

// split.rs:L416:C001
// /// Unified/split diff view toggle buttons, shared by the toolbars of every

// split.rs:L417:C002
// /// diff view (project diff, branch diff, solo diff) so they can't drift apart.

// split.rs:L541:C003
// /// The preferred diff style.

// split.rs:L543:C004
// /// True when the current width is below the minimum threshold for split

// split.rs:L544:C005
// /// mode, regardless of the current diff view style setting.

// split.rs:L634:C006
// // TODO(split-diff) we might want to tag editor events with whether they came from rhs/lhs

// split.rs:L666:C007
// // Either editor can outlive this one and the other editor. A scroll anchor set by the

// split.rs:L667:C008
// // other side can't be converted once that side's display map is released.

// split.rs:L927:C009
// // Copy soft wrap state from rhs (source of truth) to lhs

// split.rs:L1052:C010
// // Only block breakpoint actions when the left (lhs) editor has focus

// split.rs:L1070:C011
// // Only block breakpoint actions when the left (lhs) editor has focus

// split.rs:L1088:C012
// // Only block breakpoint actions when the left (lhs) editor has focus

// split.rs:L1106:C013
// // Only block breakpoint actions when the left (lhs) editor has focus

// split.rs:L1147:C014
// // Toggle the focused editor

// split.rs:L1152:C015
// // Copy the soft wrap state from the focused editor to the other editor

// split.rs:L1168:C016
// // Converting an anchor set by the other side relies on split state that the teardown below removes.

// split.rs:L1653:C017
// // Get terminal width, default to 80 if unavailable

// split.rs:L1659:C018
// // Each side gets half the terminal width minus the separator

// split.rs:L1663:C019
// // Get display snapshots for both editors

// split.rs:L1675:C020
// // Build a map from display row -> block type string

// split.rs:L1676:C021
// // Each row of a multi-row block gets an entry with the same block type

// split.rs:L1677:C022
// // For spacers, the ID is included in brackets

// split.rs:L1773:C023
// // Helper to format a single row for one side

// split.rs:L1774:C024
// // Format: "ln# diff bytes(cumul) text" or block info

// split.rs:L1775:C025
// // Line numbers come from buffer_row in RowInfo (1-indexed for display)

// split.rs:L1785:C026
// // Get row info if available

// split.rs:L1788:C027
// // Line number prefix (3 chars + space)

// split.rs:L1789:C028
// // Use buffer_row from RowInfo, which is None for block rows

// split.rs:L1793:C029
// // 1-indexed for display

// split.rs:L1795:C030
// // block rows have no line number

// split.rs:L1803:C031
// // Check if this row is a block row

// split.rs:L1814:C032
// // Get line text

// split.rs:L1818:C033
// // Diff status marker

// split.rs:L1828:C034
// // Cumulative bytes

// split.rs:L1831:C035
// // Format: "diff bytes(cumul) text" - use 3 digits for bytes, 4 for cumulative

// split.rs:L1840:C036
// // Collect row infos for both sides

// split.rs:L1850:C037
// // Calculate cumulative bytes for each side (only counting non-block rows)

// split.rs:L1855:C038
// // +1 for newline

// split.rs:L1869:C039
// // Print header

// split.rs:L1884:C040
// // Print each row
