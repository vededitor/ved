// SPDX-License-Identifier: Apache-2.0
// Exact production comment ledger from the pinned Rust source.
module gpuikeymap

// Upstream line 11
/// An opaque identifier of which version of the keymap is currently active.

// Upstream line 12
/// The keymap's version is changed whenever bindings are added or removed.

// Upstream line 16
/// A collection of key bindings for the user's application.

// Upstream line 25
/// Index of a binding within a keymap.

// Upstream line 50
/// Create a new keymap with the given bindings.

// Upstream line 57
/// Get the current version of the keymap.

// Upstream line 62
/// Add more bindings to the keymap.

// Upstream line 80
/// Reset this keymap to its initial state.

// Upstream line 88
/// Iterate over all bindings, in the order they were added.

// Upstream line 93
/// Iterate over all bindings for the given action, in the order they were added. For display,

// Upstream line 94
/// the last binding should take precedence.

// Upstream line 136
/// Returns all bindings that might match the input without checking context. The bindings

// Upstream line 137
/// returned in precedence order (reverse of the order they were added to the keymap).

// Upstream line 150
/// Returns a list of bindings that match the given input, and a boolean indicating whether or

// Upstream line 151
/// not more bindings might match if the input was longer. Bindings are returned in precedence

// Upstream line 152
/// order (higher precedence first, reverse of the order they were added to the keymap).

// Upstream line 153
///

// Upstream line 154
/// Precedence is defined by the depth in the tree (matches on the Editor take precedence over

// Upstream line 155
/// matches on the Pane, then the Workspace, etc.). Bindings with no context are treated as the

// Upstream line 156
/// same as the deepest context.

// Upstream line 157
///

// Upstream line 158
/// In the case of multiple bindings at the same depth, the ones added to the keymap later take

// Upstream line 159
/// precedence. User bindings are added after built-in bindings so that they take precedence.

// Upstream line 160
///

// Upstream line 161
/// If a binding has been disabled with `"x": null` it will not be returned. Disabled bindings

// Upstream line 162
/// are evaluated with the same precedence rules so you can disable a rule in a given context

// Upstream line 163
/// only. A disabled binding only suppresses bindings from sources with equal or weaker

// Upstream line 164
/// precedence: a base keymap null hides default bindings, but user bindings still apply.

// Upstream line 184
/// Same as `bindings_for_input`, but only looks at `keymap_bindings` instead of the whole

// Upstream line 185
/// keymap, and returns each binding with its keymap index.

// Upstream line 186
///

// Upstream line 187
/// `keymap_bindings` must be in reverse keymap order and include every binding that could

// Upstream line 188
/// match `input`. For example, leaving out a `null` binding would make the binding it disables

// Upstream line 189
/// look like it wins. `bindings_for_input` passes the whole keymap, which always meets this but

// Upstream line 190
/// goes through every binding on every call. Passing a pre-filtered list is cheaper when

// Upstream line 191
/// resolving many inputs against it.

// Upstream line 223
// A `NoAction` binding suppresses out-ranked bindings from sources with

// Upstream line 224
// equal or weaker precedence, while bindings from stronger sources (a

// Upstream line 225
// smaller meta, e.g. a user binding vs a base keymap null) still apply.

// Upstream line 226
// Bindings without a meta are treated as user bindings.

// Upstream line 272
/// Check if the given binding is enabled, given a certain key context.

// Upstream line 273
/// Returns the deepest depth at which the binding matches, or None if it doesn't match.

// Upstream line 282
/// Find the bindings that can follow the current input sequence, in precedence order. Only

// Upstream line 283
/// includes bindings that dispatch would run for their full keystrokes, so bindings disabled

// Upstream line 284
/// with `null` or `Unbind` are left out.

// Upstream line 290
// Keeps `null` and `Unbind` bindings, which can disable candidates.

// Upstream line 308
// Use the typed input rather than the binding's own keystrokes. A typed keystroke

// Upstream line 309
// can match through its physical key, like `alt-s`, or the character it produced,

// Upstream line 310
// like `ß`.

