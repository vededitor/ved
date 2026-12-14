// SPDX-License-Identifier: GPL-3.0-or-later
module pendingbindings

// Original production comments from the pinned Rust source.
// Candidates come in precedence order, so the first binding for a sequence is the one
// dispatch tries first. Dispatch only moves on to the next binding when nothing on the
// focus path handles the first action. Like GPUI's shortcut display, the popup treats the
// later bindings as shadowed and shows only the first. Bindings for the same sequence
// share a first keystroke, so checking the group is enough.
// A group row would hide what the next keystroke runs, so a binding that completes on it
// gets its own row and only the longer bindings collapse. Sorting moves the group row
// down with the other groups, away from that row.
// Measure the actual key components so the fixed header and scrolling rows
// share a column width. Labels get their full width first and the key column takes
// what's left of the panel, so a long sequence fades out instead of cropping labels.
// `px_2` on both sides, the `gap_2` between columns, and the panel's 1px borders.
// Title section
