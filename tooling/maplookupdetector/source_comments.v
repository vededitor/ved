// SPDX-License-Identifier: GPL-3.0-or-later
module maplookupdetector

// All original production comments retained for source traceability.
// Rust line 12
/// ### What it does

// Rust line 13
///

// Rust line 14
/// Flags control flow that branches on map value lookup methods and then

// Rust line 15
/// inserts into the same map with the same key.

// Rust line 16
///

// Rust line 17
/// The lint applies to any map type with an inherent `entry` method: std's

// Rust line 18
/// `HashMap` and `BTreeMap`, hasher aliases such as `FxHashMap`, and

// Rust line 19
/// third-party maps such as `hashbrown::HashMap` or `indexmap::IndexMap`.

// Rust line 20
///

// Rust line 21
/// The lint covers direct `match`, `if let`, `is_some`/`is_none`, and

// Rust line 22
/// `let ... else` forms using `get`, `get_mut`, or `get_key_value`.

// Rust line 23
///

// Rust line 24
/// Keys are compared after stripping borrows and derefs, peeling

// Rust line 25
/// conversions that yield an owned key equal to the original (`clone`,

// Rust line 26
/// `to_owned`, `to_string` on string types, `to_vec` on slices, and

// Rust line 27
/// `String::from` on `&str`), and resolving immutable local aliases to

// Rust line 28
/// their initializers. So looking up `&key` and inserting `key.clone()`

// Rust line 29
/// is recognized as the same key. Each peeled conversion is resolved by

// Rust line 30
/// definition, not by name, so an unrelated user method that happens to

// Rust line 31
/// be called `clone` does not count.

// Rust line 32
///

// Rust line 33
/// When such a conversion is peeled, the diagnostic carries a note: the

// Rust line 34
/// entry API takes the key by value up front, so a conversion the

// Rust line 35
/// original code performs only on the miss path would run on every call.

// Rust line 36
///

// Rust line 37
/// The same pattern on `HashSet` and `BTreeSet` is also flagged. Sets have

// Rust line 38
/// no stable entry API, and need none: `insert` alone searches once, skips

// Rust line 39
/// duplicates, and returns `false` when the value was already present.

// Rust line 40
///

// Rust line 41
/// Forms that Clippy already rewrites are excluded. `contains_key` or

// Rust line 42
/// `contains` followed by `insert` is `map_entry` or

// Rust line 43
/// `set_contains_or_insert`, and `get(..).is_some()`/`is_none()` on the

// Rust line 44
/// std collections is `unnecessary_get_then_check`, whose `contains_key`/

// Rust line 45
/// `contains` suggestion feeds the former two.

// Rust line 46
///

// Rust line 47
/// ### Why is this bad?

// Rust line 48
///

// Rust line 49
/// The lookup searches the map once and `insert` searches it again. The

// Rust line 50
/// map's entry API can reuse the result of one search.

// Rust line 164
// The purity check runs on the peeled key so that borrows and

// Rust line 165
// value-preserving conversions do not count as side effects.

// Rust line 175
/// Searches `node` for an insertion into `lookup`'s map under `lookup`'s key.

// Rust line 176
/// Returns `Some(key_converted)` when one is found, where `key_converted`

// Rust line 177
/// records whether the match required peeling an owned-key conversion.

// Rust line 196
// Maps insert `(key, value)`; sets insert only the value.

// Rust line 207
/// Checks whether the two key expressions denote the same key value. Returns

// Rust line 208
/// `Some(key_converted)` on a match, where `key_converted` records whether an

// Rust line 209
/// owned-key conversion had to be peeled to see it.

// Rust line 210
///

// Rust line 211
/// Two forms are recognized:

// Rust line 212
/// * the keys are equal after peeling borrows, derefs, and value-preserving

// Rust line 213
///   conversions, e.g. looking up `&entry.key` and inserting

// Rust line 214
///   `entry.key.clone()`;

// Rust line 215
/// * after additionally resolving immutable local aliases to their

// Rust line 216
///   initializers, e.g. `let owned = key.clone();` before a lookup of `&key`

// Rust line 217
///   and an insertion of `owned`. Both resolved forms must be free of side

// Rust line 218
///   effects: two structurally equal side-effecting initializers (say, two

// Rust line 219
///   separate `next_key()` calls) are two different key values.

// Rust line 244
/// Follows immutable local bindings back to their initializers, peeling each

// Rust line 245
/// initializer down to its underlying key expression. `expr_or_init` only

// Rust line 246
/// resolves bindings that cannot be reassigned, so the binding's value is the

// Rust line 247
/// initializer's value wherever the binding is referenced.

// Rust line 262
/// Strips layers that do not change which slot of the map the key selects:

// Rust line 263
/// borrows, derefs, and owned-key conversions of the underlying expression.

// Rust line 285
/// If `expression` is a conversion that yields an owned key equal to its

// Rust line 286
/// input — under the same `Eq`/`Hash`/`Ord` contract the map lookup itself

// Rust line 287
/// relies on — returns the input.

// Rust line 288
///

// Rust line 289
/// Each conversion is resolved by definition, not by name, so a user-defined

// Rust line 290
/// method that merely happens to be called `clone` or `to_owned` does not

// Rust line 291
/// count. For the `ToOwned` family, the `Borrow` contract (the owned and

// Rust line 292
/// borrowed forms hash and compare identically) is the same contract that

// Rust line 293
/// makes the map lookup itself well-defined. For `Clone`, the original code

// Rust line 294
/// already inserts the clone under the probed key, so the lint assumes

// Rust line 295
/// nothing the code did not.

// Rust line 308
// `ToString` runs an arbitrary `Display` impl; only the

// Rust line 309
// string types are guaranteed to format as themselves.

// Rust line 324
// UFCS forms: `Clone::clone(&key)`, `ToOwned::to_owned(&key)`, and

// Rust line 325
// `String::from(key)` where `key` is a `&str`.

// Rust line 342
/// Whether `item` is an associated item of the trait named by the diagnostic

// Rust line 343
/// item `trait_name`. Qualified paths can resolve to a trait impl's item

// Rust line 344
/// rather than the trait's, so impl items are first mapped back to the trait

// Rust line 345
/// item they implement.

// Rust line 362
/// Clippy already rewrites `get(..).is_some()`/`is_none()` on the std maps

// Rust line 363
/// and sets: `unnecessary_get_then_check` turns the condition into

// Rust line 364
/// `contains_key`/`contains`, which `map_entry`/`set_contains_or_insert` then

// Rust line 365
/// turn into the final form. Defer to that chain instead of duplicating it.

// Rust line 366
/// Conditions using `get_mut` or `get_key_value`, and any `get` on a non-std

// Rust line 367
/// map, are not covered by Clippy and stay ours.

// Rust line 387
/// Sets are gated by diagnostic name rather than by an `entry` method: their

// Rust line 388
/// entry API is unstable (`hash_set_entry`), and the suggested rewrite (plain

// Rust line 389
/// `insert`) relies on std's no-op-when-present insertion semantics.

// Rust line 397
/// A lookup-then-insert pattern is only worth reporting when the map offers an

// Rust line 398
/// entry API to rewrite it with. Rather than hard-coding `HashMap` and

// Rust line 399
/// `BTreeMap`, accept any type whose inherent impls provide an `entry` method;

// Rust line 400
/// this also covers maps like `hashbrown::HashMap` and `indexmap::IndexMap`.

// Rust line 401
/// Hasher aliases such as `FxHashMap` need no special case because they

// Rust line 402
/// resolve to the underlying map type.
