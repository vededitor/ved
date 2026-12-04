// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

// Indexed production comments from the pinned Rust source.

// source-comment:476
// Focus child sessions if the parent has never emitted a stopped event;

// source-comment:477
// this improves our JavaScript experience, as it always spawns a "main" session that then spawns subsessions.

// source-comment:1156
// unfortunately debug tasks don't have an easy way to globally

// source-comment:1157
// identify them. to jump to the one that you just created or an

// source-comment:1158
// old one that you're choosing to edit we use a heuristic of searching for a line with `label:  <your label>` from the end rather than the start so we bias towards more renctly

// source-comment:1474
// We might want to make this an event subscription and only notify when a new thread is selected

// source-comment:1475
// This is used to filter the command menu correctly

// source-comment:1487
// Maintain topological sort order of sessions
