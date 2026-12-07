// SPDX-License-Identifier: GPL-3.0-or-later
// Runtime translation of the Rust map_lookup_then_insert lint fixtures.
module maplookuplint

pub fn main_fixture() {}
// These fixtures never enumerate ordered collections. The native V map
// preserves every observed lookup/insertion result for both map families.
pub type Usize = u64

// Rust String is owning even where V infers a plain string borrow.
pub struct OwnedString implements Owned, Drop {
pub mut:
    value string
}
pub fn owned_key(value string) OwnedString { return OwnedString{value: value} }
pub fn (key &OwnedString) clone() OwnedString { return owned_key(key.value.clone()) }
pub fn (mut key OwnedString) drop() { key.value = '' }

pub struct EntryMap {}
pub struct CustomMap {}
pub struct Entry {}
pub fn (value &EntryMap) get(key &string) ?&u64 { return none }
pub fn (mut value EntryMap) insert(key OwnedString, number u64) { drop_owned(key) }
pub fn (mut value EntryMap) entry(key OwnedString) Entry {
    defer { drop_owned(key) }
    panic('unimplemented: EntryMap::entry')
}
pub fn (value &CustomMap) get(key &string) ?&u64 { return none }
pub fn (mut value CustomMap) insert(key OwnedString, number u64) { drop_owned(key) }
pub struct DisguisedKey implements Owned {
pub:
    value u64
}
pub fn (key &DisguisedKey) clone() DisguisedKey { return DisguisedKey{value: key.value + 1} }
pub fn (key &DisguisedKey) to_owned() DisguisedKey { return DisguisedKey{value: key.value * 2} }
// The derived Rust Clone trait is distinct from the inherent clone method.
pub fn (key &DisguisedKey) trait_clone() DisguisedKey { return DisguisedKey{value: key.value} }
pub fn expensive() u64 { return 42 }
pub fn next_key() OwnedString { return owned_key(''.to_owned()) }
pub fn global_map() &map[string]u64 { panic('unimplemented: global_map') }

pub fn hash_map_if_let(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    if current := values[key.value] { return current }
    values[key.value] = 1
    return 1
}

pub fn hash_map_match(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    if current := values[key.value] { return current }
    values[key.value] = 1
    return 1
}

pub fn hash_map_get_key_value(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    if current := values[key.value] { return current }
    values[key.value] = 1
    return 1
}

pub fn btree_map_match(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    if current := values[key.value] { return current }
    values[key.value] = 1
    return 1
}

pub fn btree_map_if_let(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    if current := values[key.value] { return current }
    values[key.value] = 1
    return 1
}

pub fn btree_map_get_key_value(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    if current := values[key.value] { return current }
    values[key.value] = 1
    return 1
}

pub fn btree_map_let_else(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    if current := values[key.value] { return current }
    values[key.value] = 1
    return 1
}

pub fn hash_map_let_else(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    if current := values[key.value] { return current }
    values[key.value] = 1
    return 1
}

pub fn hash_map_get_mut(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if current := values[key.value] { values[key.value] = current + 1 }
    else { values[key.value] = 1 }
}

pub fn btree_map_get_mut(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if current := values[key.value] { values[key.value] = current + 1 }
    else { values[key.value] = 1 }
}

pub fn already_uses_entry_and_modify(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if current := values[key.value] { values[key.value] = current + 1 }
    else { values[key.value] = 1 }
}

pub fn btree_already_uses_entry_and_modify(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if current := values[key.value] { values[key.value] = current + 1 }
    else { values[key.value] = 1 }
}

pub fn btree_map_overwrite_when_present(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value in values { values[key.value] = 2 }
}

pub fn fix_with_insert_entry(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value in values { values[key.value] = 2 }
}

pub fn clippy_handles_hash_map_get_is_some(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value in values { values[key.value] = 2 }
}

pub fn hash_set_if_let(mut values map[string]bool, key OwnedString) bool {
    defer { drop_owned(key) }
    if key.value in values { return key.value.len == 0 }
    values[key.value] = true
    return true
}

pub fn set_insert_clone(mut values map[string]bool, key OwnedString) bool {
    defer { drop_owned(key) }
    if key.value in values { return key.value.len == 0 }
    values[key.value.clone()] = true
    return true
}

pub fn btree_set_match(mut values map[string]bool, key OwnedString) bool {
    defer { drop_owned(key) }
    if key.value in values { return false }
    values[key.value] = true
    return true
}

pub fn set_insert_alone(mut values map[string]bool, key OwnedString) bool {
    defer { drop_owned(key) }
    occupied := key.value in values
    values[key.value] = true
    return !occupied
}

pub fn btree_set_insert_alone(mut values map[string]bool, key OwnedString) bool {
    defer { drop_owned(key) }
    occupied := key.value in values
    values[key.value] = true
    return !occupied
}

pub fn fix_with_or_insert_with(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = expensive() }
}

pub fn already_uses_entry_or_insert_with(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = expensive() }
}

pub fn btree_already_uses_entry_or_insert_with(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = expensive() }
}

pub fn fix_with_or_insert_with_key(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = u64(key.value.len) }
}

pub fn already_uses_entry_or_insert_with_key(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = u64(key.value.len) }
}

pub fn btree_already_uses_entry_or_insert_with_key(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = u64(key.value.len) }
}

pub fn fix_with_or_default(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 0 }
}

pub fn already_uses_entry_or_default(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 0 }
}

pub fn btree_already_uses_entry_or_default(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 0 }
}

pub fn custom_hasher_alias(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 1 }
}

pub fn clippy_handles_contains_key(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 1 }
}

pub fn clippy_handles_hash_map_get_is_none(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 1 }
}

pub fn clippy_handles_btree_map_get_is_none(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 1 }
}

pub fn already_uses_entry_or_insert(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 1 }
}

pub fn btree_already_uses_entry_or_insert(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = 1 }
}

pub fn entry_compatible_custom_map(mut values EntryMap, key OwnedString)  {
    if values.get(&key.value) == none { values.insert(key, 1) }
    else { drop_owned(key) }
}

pub fn non_standard_map(mut values CustomMap, key OwnedString)  {
    if values.get(&key.value) == none { values.insert(key, 1) }
    else { drop_owned(key) }
}

pub fn insert_clones_the_key(mut values map[string][]u64, key OwnedString, value u64)  {
    defer { drop_owned(key) }
    if key.value in values { values[key.value] << value }
    else { values[key.value.clone()] = [value] }
}

pub fn insert_clones_the_key_ufcs(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value.clone()] = 1 }
}

pub fn insert_key_to_owned(mut values map[string]u64, key &string)  {
    if *key !in values { values[key.clone()] = 1 }
}

pub fn insert_key_to_string(mut values map[string]u64, key &string)  {
    if *key !in values { values[key.clone()] = 1 }
}

pub fn insert_key_string_from(mut values map[string]u64, key &string)  {
    if *key !in values { values[key.clone()] = 1 }
}

pub fn insert_clone_of_deref(mut values map[string]u64, key &string)  {
    if *key !in values { values[key.clone()] = 1 }
}

// Byte-array keys are encoded bijectively into hexadecimal map keys. This
// retains byte equality, including NUL and non-UTF-8 bytes, and owns each key.
pub struct BytesMap implements Owned {
mut:
    values map[string]u64
}
pub fn byte_key(key &[]u8) string {
    alphabet := '0123456789abcdef'
    mut encoded := []u8{cap: key.len * 2}
    for value in key {
        encoded << alphabet[int(*value >> 4)]
        encoded << alphabet[int(*value & 15)]
    }
    return encoded.bytestr()
}
pub fn (values &BytesMap) get(key &[]u8) ?u64 {
    encoded := byte_key(key)
    return values.values[encoded] or { return none }
}
pub fn (values &BytesMap) len() int { return values.values.len }

pub fn insert_key_to_vec(mut values BytesMap, key &[]u8)  {
    encoded := byte_key(key)
    defer { drop_owned(encoded) }
    if encoded !in values.values { values.values[encoded] = 1 }
}

pub fn insert_through_alias(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    owned := key.value.clone()
    defer { drop_owned(owned) }
    if key.value !in values { values[owned] = 1 }
}

pub fn clippy_handles_hash_set_get_is_none(mut values map[string]bool, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = true }
}

pub fn clippy_handles_btree_set_get_is_none(mut values map[string]bool, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = true }
}

pub fn clippy_handles_set_contains(mut values map[string]bool, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in values { values[key.value] = true }
}

pub fn already_uses_entry_insert_entry(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    values[key.value] = 2
}

pub fn already_uses_entry_key(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    return u64(key.value.len)
}

pub fn btree_already_uses_entry_key(mut values map[string]u64, key OwnedString) u64 {
    defer { drop_owned(key) }
    return u64(key.value.len)
}

pub fn different_key(mut values map[string]u64, first OwnedString, second OwnedString)  {
    defer { drop_owned(first)
        drop_owned(second) }
    if first.value !in values { values[second.value] = 1 }
}

pub fn clone_of_different_key(mut values map[string]u64, first OwnedString, second OwnedString)  {
    defer { drop_owned(first)
        drop_owned(second) }
    if first.value !in values { values[second.value.clone()] = 1 }
}

pub fn different_map(first &map[string]u64, mut second map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    if key.value !in first { second[key.value] = 1 }
}

pub fn lookup_without_insert(values &map[string]u64, key &string) ?u64 {
    return values[*key] or { return none }
}

pub fn insertion_in_deferred_closure(mut values map[string]u64, key OwnedString)  {
    if key.value !in values {
        later := fn [mut values, key] () { values[key.value] = 1 }
        drop_owned(later)
    } else { drop_owned(key) }
}

pub fn side_effecting_key(mut values map[string]u64)  {
    first := next_key()
    defer { drop_owned(first) }
    if first.value !in values { values[next_key().value] = 1 }
}

pub fn side_effecting_map(key OwnedString)  {
    defer { drop_owned(key) }
    first := global_map()
    if key.value !in first {
        mut second := global_map()
        insert_global(mut second, &key.value)
    }
}

pub fn inherent_clone_is_a_different_key(mut values map[u64]u64, key DisguisedKey)  {
    defer { drop_owned(key) }
    if key.value !in values {
        converted := key.clone()
        values[converted.value] = 1
    }
}

pub fn inherent_to_owned_is_a_different_key(mut values map[u64]u64, key DisguisedKey)  {
    defer { drop_owned(key) }
    if key.value !in values {
        converted := key.to_owned()
        values[converted.value] = 1
    }
}

pub fn mutated_alias(mut values map[string]u64, key OwnedString)  {
    defer { drop_owned(key) }
    mut owned := key.value.clone()
    owned += '!'
    defer { drop_owned(owned) }
    if key.value !in values { values[owned] = 1 }
}

pub fn to_string_of_non_string_key(mut values map[string]u64, id u32)  {
    first := id.str()
    defer { drop_owned(first) }
    if first !in values { values[id.str()] = 1 }
}

pub fn aliases_of_two_generated_keys(mut values map[string]u64)  {
    first := next_key()
    second := next_key()
    defer { drop_owned(first)
        drop_owned(second) }
    if first.value !in values { values[second.value] = 1 }
}

fn insert_global(mut values map[string]u64, key &string) { values[key.clone()] = 1 }
