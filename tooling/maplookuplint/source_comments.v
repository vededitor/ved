// SPDX-License-Identifier: GPL-3.0-or-later
module maplookuplint
// Original lint rationale retained alongside its translated runtime cases.
// Rust source line 1
// Tests for the `map_lookup_then_insert` lint.
// Rust source line 9
// ------------ SHOULD FIRE -----------
// Rust source line 30
// Fix: `map.entry(key).and_modify(|value| *value += 1).or_insert(1)`.
// Rust source line 69
// Fix: `map.entry(key).and_modify(|value| *value += 1).or_insert(1)`.
// Rust source line 97
// `btree_map::Entry` has no `insert_entry`; the fix here is
// Rust source line 98
// `map.entry(key).and_modify(|value| *value = 2)`.
// Rust source line 105
// Sets repeat the search too. They need no entry API: the fix is plain
// Rust source line 106
// `set.insert(value)`, which returns `false` when the value was present.
// Rust source line 134
// Fix: `map.entry(key).or_insert_with(expensive)`.
// Rust source line 144
// Fix: `map.entry(key).or_insert_with_key(|key| key.len())`.
// Rust source line 155
// Fix: `map.entry(key).or_default()`.
// Rust source line 165
// Fix: `map.entry(key).insert_entry(2)`, keeping the occupancy check.
// Rust source line 172
// Hasher aliases like `FxHashMap` resolve to `HashMap`, so they are covered.
// Rust source line 188
// A third-party map (`hashbrown`, `indexmap`, ...) that offers an inherent
// Rust source line 189
// `entry` method is covered.
// Rust source line 204
// Clippy's `unnecessary_get_then_check` only covers the std collections, so
// Rust source line 205
// the `get(..).is_none()` form on a third-party map is still ours to catch.
// Rust source line 212
// --- Keys that differ only by a value-preserving conversion ---
// Rust source line 214
// The shape that motivated conversion peeling: code in the wild looks up
// Rust source line 215
// `&key` and inserts `key.clone()`, which a textual comparison misses.
// Rust source line 269
// The lookup and the insertion may each add their own borrow/deref layers.
// Rust source line 279
// An immutable local alias of the cloned key is still the same key.
// Rust source line 298
// ------------- SHOULD NOT FIRE -------------
// Rust source line 300
// `contains_key` followed by `insert` is Clippy's `map_entry` lint.
// Rust source line 307
// `get(..).is_none()`/`is_some()` on std collections is Clippy's chain:
// Rust source line 308
// `unnecessary_get_then_check` rewrites the condition to
// Rust source line 309
// `contains_key`/`contains`, which `map_entry`/`set_contains_or_insert`
// Rust source line 310
// rewrite again.
// Rust source line 369
// `btree_map::Entry` offers every method that `hash_map::Entry` does except
// Rust source line 370
// `insert_entry`, so there is no BTreeMap mirror of that case.
// Rust source line 395
// `contains` followed by `insert` is Clippy's `set_contains_or_insert` lint.
// Rust source line 402
// A bare `insert` already searches only once.
// Rust source line 448
// `CustomMap` has no `entry` method, so there is no entry API to suggest.
// Rust source line 491
// Conversions are peeled by definition, not by name: `DisguisedKey`'s
// Rust source line 492
// inherent `clone` and `to_owned` are not `Clone::clone`/`ToOwned::to_owned`
// Rust source line 493
// and may return a different key.
// Rust source line 528
// A mutable alias may no longer hold the looked-up key by insertion time.
// Rust source line 540
// A clone of a different key is a different key.
// Rust source line 550
// `to_string` runs an arbitrary `Display` impl; only the string types are
// Rust source line 551
// guaranteed to format as themselves, so a non-string receiver stays a
// Rust source line 552
// side-effecting key and is not matched.
// Rust source line 562
// Alias resolution must not equate structurally equal but side-effecting
// Rust source line 563
// initializers: the two `next_key()` calls produce two different keys.
