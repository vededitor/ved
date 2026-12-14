// SPDX-License-Identifier: Apache-2.0
module a11ydebug

// Verbatim source commentary; native integration is documented separately.
//! Developer tooling for inspecting the accessibility tree.
//!
//! [`A11yDebug`] retains the last [`TreeUpdate`] sent to the platform adapter so
//! it can be serialized on demand (see
//! [`crate::Window::debug_a11y_tree_json`]). In `cfg(debug_assertions)` builds,
//! we capture extra info.
/// Whether the node was synthesized via
/// [`crate::Element::a11y_synthetic_children`] rather than created from a
/// real element with a role and ID.
/// The type name of the `Render` view that was rendering when the node was
/// created.
/// The [`ElementId`](crate::ElementId) of the creating element (the leaf of
/// its `GlobalElementId`, not the full path). For a synthetic node, this is
/// the real element whose `a11y_synthetic_children` produced it.
/// Source location where the creating element was constructed.
/// Monotonic counter incremented on each captured frame, so a re-dump makes
/// it obvious whether the tree actually refreshed.
/// Metadata about the most recently captured frame.
/// Serialize the last tree update to a readable JSON string. Node ids are
/// replaced with short ephemeral ids (`a`, `b`, ..., `z`, `aa`, ...).
// Only surface synthetic nodes; `false` is the default and
// would just be noise on every real node.
// Provenance (debug builds only), ordered before the accessibility section.
// Accessibility semantics for this node, grouped together.
// Which action types the node supports. AccessKit keeps these in a private
// bitset with no getter or iterator, so we probe each variant. `Action::n`
// (from AccessKit's `enumn` feature) maps a discriminant to its variant,
// returning `None` past the last one - so this can't drift out of sync with
// AccessKit's `Action` enum the way a hand-maintained list would.
// String properties.
// Boolean / enum states.
// Numeric properties.
// Set / table properties.
/// Maps a 0-based index to a short id in the sequence `a, b, ..., z, aa, ab,
/// ...` (bijective base-26).
