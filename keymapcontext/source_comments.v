// SPDX-License-Identifier: Apache-2.0
module keymapcontext

// Complete original production comment archive. Implementation comments use V names.
// Rust source line 5
// /// A datastructure for resolving whether an action should be dispatched
// Rust source line 6
// /// at this point in the element tree. Contains a set of identifiers
// Rust source line 7
// /// and/or key value pairs representing the current context for the
// Rust source line 8
// /// keymap.
// Rust source line 13
// /// An entry in a KeyContext
// Rust source line 15
// /// The key (or name if no value)
// Rust source line 17
// /// The value
// Rust source line 30
// /// Initializes a key context with the supplied host operating system.
// Rust source line 47
// /// Returns the primary context entry (usually the name of the component)
// Rust source line 52
// /// Returns everything except the primary context entry.
// Rust source line 58
// /// Parse a key context from a string.
// Rust source line 59
// /// The key context format is very simple:
// Rust source line 60
// /// - either a single identifier, such as `StatusBar`
// Rust source line 61
// /// - or a key value pair, such as `mode = visible`
// Rust source line 62
// /// - separated by whitespace, such as `StatusBar mode = visible`
// Rust source line 95
// /// Check if this context is empty.
// Rust source line 100
// /// Clear this context.
// Rust source line 105
// /// Extend this context with another context.
// Rust source line 114
// /// Add an identifier to this context, if it's not already in this context.
// Rust source line 123
// /// Set a key value pair in this context, if it's not already set.
// Rust source line 134
// /// Check if this context contains a given identifier or key.
// Rust source line 139
// /// Get the associated value for a given identifier or key.
// Rust source line 166
// /// A datastructure for resolving whether an action should be dispatched
// Rust source line 167
// /// Representing a small language for describing which contexts correspond
// Rust source line 168
// /// to which actions.
// Rust source line 171
// /// A predicate that will match a given identifier.
// Rust source line 173
// /// A predicate that will match a given key-value pair.
// Rust source line 175
// /// A predicate that will match a given key-value pair not being present.
// Rust source line 177
// /// A predicate that will match a given predicate appearing below another predicate.
// Rust source line 178
// /// in the element tree
// Rust source line 183
// /// Predicate that will invert another predicate.
// Rust source line 185
// /// A predicate that will match if both of its children match.
// Rust source line 190
// /// A predicate that will match if either of its children match.
// Rust source line 219
// /// Parse a string in the same format as the keymap's context field.
// Rust source line 220
// ///
// Rust source line 221
// /// A basic equivalence check against a set of identifiers can performed by
// Rust source line 222
// /// simply writing a string:
// Rust source line 223
// ///
// Rust source line 224
// /// `StatusBar` -> A predicate that will match a context with the identifier `StatusBar`
// Rust source line 225
// ///
// Rust source line 226
// /// You can also specify a key-value pair:
// Rust source line 227
// ///
// Rust source line 228
// /// `mode == visible` -> A predicate that will match a context with the key `mode`
// Rust source line 229
// ///                      with the value `visible`
// Rust source line 230
// ///
// Rust source line 231
// /// And a logical operations combining these two checks:
// Rust source line 232
// ///
// Rust source line 233
// /// `StatusBar && mode == visible` -> A predicate that will match a context with the
// Rust source line 234
// ///                                   identifier `StatusBar` and the key `mode`
// Rust source line 235
// ///                                   with the value `visible`
// Rust source line 236
// ///
// Rust source line 237
// ///
// Rust source line 238
// /// There is also a special child `>` operator that will match a predicate that is
// Rust source line 239
// /// below another predicate:
// Rust source line 240
// ///
// Rust source line 241
// /// `StatusBar > mode == visible` -> A predicate that will match a context identifier `StatusBar`
// Rust source line 242
// ///                                  and a child context that has the key `mode` with the
// Rust source line 243
// ///                                  value `visible`
// Rust source line 244
// ///
// Rust source line 245
// /// This syntax supports `!=`, `||` and `&&` as logical operators.
// Rust source line 246
// /// You can also preface an operation or check with a `!` to negate it.
// Rust source line 257
// /// Find the deepest depth at which the predicate matches.
// Rust source line 268
// /// Eval a predicate against a set of contexts, arranged from lowest to highest.
// Rust source line 273
// /// Eval a predicate against a set of contexts, arranged from lowest to highest.
// Rust source line 296
// // Workspace > Pane > Editor
// Rust source line 297
// //
// Rust source line 298
// // Pane > (Pane > Editor) // should match?
// Rust source line 299
// // (Pane > Pane) > Editor // should not match?
// Rust source line 300
// // Pane > !Workspace <-- should match?
// Rust source line 301
// // !Workspace        <-- shouldn't match?
// Rust source line 304
// // [Workspace >  Pane], [Editor]
// Rust source line 323
// /// Returns whether or not this predicate matches all possible contexts matched by
// Rust source line 324
// /// the other predicate.
