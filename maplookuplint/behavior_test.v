// vtest vflags: -ownership
module maplookuplint

fn test_lookup_branches_preserve_existing_values_and_insert_missing_keys() {
	cases := [hash_map_if_let, hash_map_match, hash_map_get_key_value, btree_map_match,
		btree_map_if_let, btree_map_get_key_value, btree_map_let_else, hash_map_let_else]
	for call in cases {
		mut values := map[string]u64{}
		key := 'dynamic'.repeat(7)
		assert call(mut values, owned_key(key.clone())) == 1
		values[key] = 91
		assert call(mut values, owned_key(key.clone())) == 91
		assert values.len == 1 && values[key] == 91
	}
}

fn test_mutable_lookup_and_entry_modification_share_source_behavior() {
	cases := [hash_map_get_mut, btree_map_get_mut, already_uses_entry_and_modify,
		btree_already_uses_entry_and_modify]
	for call in cases {
		mut values := map[string]u64{}
		call(mut values, owned_key('key'.to_owned()))
		assert values['key'] == 1
		call(mut values, owned_key('key'.to_owned()))
		assert values['key'] == 2
	}
}

fn test_overwrite_requires_occupancy_except_insert_entry() {
	cases := [btree_map_overwrite_when_present, fix_with_insert_entry,
		clippy_handles_hash_map_get_is_some]
	for call in cases {
		mut values := map[string]u64{}
		call(mut values, owned_key('key'.to_owned()))
		assert values.len == 0
		values['key'] = 55
		call(mut values, owned_key('key'.to_owned()))
		assert values['key'] == 2
	}
	mut values := map[string]u64{}
	already_uses_entry_insert_entry(mut values, owned_key('new'.to_owned()))
	assert values['new'] == 2
	values['new'] = 80
	already_uses_entry_insert_entry(mut values, owned_key('new'.to_owned()))
	assert values['new'] == 2
}

fn test_lazy_default_factories_and_entry_key_length() {
	for call in [fix_with_or_insert_with, already_uses_entry_or_insert_with,
		btree_already_uses_entry_or_insert_with] {
		mut values := map[string]u64{}
		call(mut values, owned_key('key'.to_owned()))
		assert values['key'] == 42
		values['key'] = 99
		call(mut values, owned_key('key'.to_owned()))
		assert values['key'] == 99
	}
	for call in [fix_with_or_insert_with_key, already_uses_entry_or_insert_with_key,
		btree_already_uses_entry_or_insert_with_key] {
		mut values := map[string]u64{}
		call(mut values, owned_key('λx'.to_owned()))
		assert values['λx'] == 3
		values['λx'] = 100
		call(mut values, owned_key('λx'.to_owned()))
		assert values['λx'] == 100
	}
	for call in [fix_with_or_default, already_uses_entry_or_default,
		btree_already_uses_entry_or_default] {
		mut values := map[string]u64{}
		call(mut values, owned_key('key'.to_owned()))
		assert 'key' in values && values['key'] == 0
		values['key'] = 3
		call(mut values, owned_key('key'.to_owned()))
		assert values['key'] == 3
	}
	mut values := map[string]u64{}
	assert already_uses_entry_key(mut values, owned_key('λx'.to_owned())) == 3
	assert btree_already_uses_entry_key(mut values, owned_key('longer'.to_owned())) == 6
	assert values.len == 0
}

fn test_membership_and_standard_map_aliases() {
	for call in [custom_hasher_alias, clippy_handles_contains_key, clippy_handles_hash_map_get_is_none,
		clippy_handles_btree_map_get_is_none, already_uses_entry_or_insert,
		btree_already_uses_entry_or_insert, insert_clones_the_key_ufcs, insert_through_alias] {
		mut values := map[string]u64{}
		call(mut values, owned_key('key'.to_owned()))
		assert values['key'] == 1
		values['key'] = 33
		call(mut values, owned_key('key'.to_owned()))
		assert values.len == 1 && values['key'] == 33
	}
}

fn test_sets_include_empty_string_special_case() {
	for call in [hash_set_if_let, set_insert_clone] {
		mut values := map[string]bool{}
		assert call(mut values, owned_key('key'.to_owned()))
		assert !call(mut values, owned_key('key'.to_owned()))
		assert call(mut values, owned_key(''.to_owned()))
		assert call(mut values, owned_key(''.to_owned()))
		assert values.len == 2
	}
	for call in [btree_set_match, set_insert_alone, btree_set_insert_alone] {
		mut values := map[string]bool{}
		assert call(mut values, owned_key('key'.to_owned()))
		assert !call(mut values, owned_key('key'.to_owned()))
		assert call(mut values, owned_key(''.to_owned()))
		assert !call(mut values, owned_key(''.to_owned()))
	}
	for call in [clippy_handles_hash_set_get_is_none, clippy_handles_btree_set_get_is_none,
		clippy_handles_set_contains] {
		mut values := map[string]bool{}
		call(mut values, owned_key('key'.to_owned()))
		call(mut values, owned_key('key'.to_owned()))
		assert values.len == 1 && 'key' in values
	}
}

fn test_borrowed_key_conversions_and_independent_storage() {
	for call in [insert_key_to_owned, insert_key_to_string, insert_key_string_from,
		insert_clone_of_deref] {
		mut values := map[string]u64{}
		mut key := 'allocated'.repeat(8)
		expected := key.clone()
		call(mut values, &key)
		key = 'replacement'.to_owned()
		assert values[expected] == 1 && key == 'replacement'
		values[expected] = 13
		call(mut values, &expected)
		assert values[expected] == 13
	}
	mut bytes := [u8(0), 255, 1, 16]
	mut values := BytesMap{}
	insert_key_to_vec(mut values, &bytes)
	bytes[0] = 3
	original := [u8(0), 255, 1, 16]
	assert values.get(&original) or { 0 } == 1
	assert values.get(&bytes) == none
	insert_key_to_vec(mut values, &original)
	assert values.len() == 1
}

fn test_vector_values_append_without_replacing_previous_owned_elements() {
	mut values := map[string][]u64{}
	insert_clones_the_key(mut values, owned_key('key'.to_owned()), 7)
	insert_clones_the_key(mut values, owned_key('key'.to_owned()), 9)
	insert_clones_the_key(mut values, owned_key('other'.to_owned()), 2)
	assert values['key'] == [u64(7), 9]
	assert values['other'] == [u64(2)]
}

fn test_distinct_keys_maps_and_mutated_aliases_stay_distinct() {
	for call in [different_key, clone_of_different_key] {
		mut values := map[string]u64{}
		call(mut values, owned_key('first'.to_owned()), owned_key('second'.to_owned()))
		assert 'first' !in values && values['second'] == 1
		values['first'] = 9
		call(mut values, owned_key('first'.to_owned()), owned_key('third'.to_owned()))
		assert 'third' !in values
	}
	mut first := map[string]u64{}
	mut second := map[string]u64{}
	different_map(&first, mut second, owned_key('key'.to_owned()))
	assert first.len == 0 && second['key'] == 1
	first['other'] = 3
	different_map(&first, mut second, owned_key('other'.to_owned()))
	assert 'other' !in second
	mutated_alias(mut second, owned_key('key2'.to_owned()))
	assert 'key2' !in second && second['key2!'] == 1
	key := 'key'.to_owned()
	assert lookup_without_insert(&second, &key) or { 0 } == 1
	missing := 'missing'.to_owned()
	assert lookup_without_insert(&second, &missing) == none
}

fn test_inherent_methods_do_not_become_identity_clones() {
	key := DisguisedKey{ value: 7 }
	assert key.clone().value == 8 && key.to_owned().value == 14
	assert key.trait_clone().value == 7
	mut values := map[u64]u64{}
	inherent_clone_is_a_different_key(mut values, DisguisedKey{ value: 7 })
	inherent_to_owned_is_a_different_key(mut values, DisguisedKey{ value: 7 })
	assert 7 !in values && values[8] == 1 && values[14] == 1
	values[7] = 3
	values.delete(8)
	values.delete(14)
	inherent_clone_is_a_different_key(mut values, DisguisedKey{ value: 7 })
	inherent_to_owned_is_a_different_key(mut values, DisguisedKey{ value: 7 })
	assert 8 !in values && 14 !in values
}

fn test_deferred_closure_is_not_invoked_and_source_fixture_stubs_remain_empty() {
	mut values := map[string]u64{}
	insertion_in_deferred_closure(mut values, owned_key('later'.to_owned()))
	assert values.len == 0
	values['already'] = 4
	insertion_in_deferred_closure(mut values, owned_key('already'.to_owned()))
	assert values.len == 1 && values['already'] == 4
	insertion_in_deferred_closure(mut values, owned_key('absent'.repeat(8)))
	assert values.len == 1 && values['already'] == 4
	mut entry := EntryMap{}
	entry_compatible_custom_map(mut entry, owned_key('key'.to_owned()))
	mut custom := CustomMap{}
	non_standard_map(mut custom, owned_key('key'.to_owned()))
	key := 'key'.to_owned()
	assert entry.get(&key) == none && custom.get(&key) == none
	main_fixture()
}

fn test_separate_key_expressions_keep_source_results() {
	mut values := map[string]u64{}
	side_effecting_key(mut values)
	assert values[''] == 1
	values[''] = 8
	aliases_of_two_generated_keys(mut values)
	assert values[''] == 8
	values.clear()
	aliases_of_two_generated_keys(mut values)
	assert values[''] == 1
	to_string_of_non_string_key(mut values, u32(4294967295))
	assert values['4294967295'] == 1
	values['4294967295'] = 3
	to_string_of_non_string_key(mut values, u32(4294967295))
	assert values['4294967295'] == 3
}
