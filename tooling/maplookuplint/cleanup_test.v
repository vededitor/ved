// vtest vflags: -ownership
module maplookuplint

#include "@VMODROOT/tooling/maplookuplint/ownership_checks/heap_checks.h"

fn C.zed_cleanup_begin()
fn C.zed_cleanup_end() int
fn C.zed_cleanup_allocations() int

struct CleanupMap implements Owned {
mut:
	values map[string]u64
}

fn begin_cleanup_check() {
	$if track_heap ? {
		C.zed_cleanup_begin()
	}
}

fn finish_cleanup_check(label string) {
	$if track_heap ? {
		live := C.zed_cleanup_end()
		assert C.zed_cleanup_allocations() > 0
		assert live == 0, label
	}
}

fn test_closed_insertion_capture_releases_without_running_and_can_run() {
	begin_cleanup_check()
	check_closed_insertion_capture()
	finish_cleanup_check('closed insertion capture')
}

fn check_closed_insertion_capture() {
	mut owner := CleanupMap{}
	insertion_in_deferred_closure(mut owner.values, owned_key('discarded'.repeat(8).to_owned()))
	assert owner.values.len == 0
	owner.values['occupied'] = 9
	insertion_in_deferred_closure(mut owner.values, owned_key('occupied'.to_owned()))
	assert owner.values.len == 1 && owner.values['occupied'] == 9
	DeferredInsertion{ key: owned_key('executed'.to_owned()) }.run(mut owner.values)
	assert owner.values['executed'] == 1
	drop_owned(owner)
}

fn test_binary_key_scratch_releases_on_present_and_missing_lookup() {
	bytes := [u8(0), 255, 16, 1]
	missing := [u8(1), 255, 16, 1]
	empty := []u8{}
	begin_cleanup_check()
	check_binary_key_scratch(&bytes, &missing, &empty)
	finish_cleanup_check('binary key scratch')
}

fn check_binary_key_scratch(bytes &[]u8, missing &[]u8, empty &[]u8) {
	mut values := BytesMap{}
	insert_key_to_vec(mut values, bytes)
	insert_key_to_vec(mut values, bytes)
	insert_key_to_vec(mut values, empty)
	assert values.len() == 2
	assert values.get(bytes) or { 0 } == 1
	assert values.get(empty) or { 0 } == 1
	assert values.get(missing) == none
	drop_owned(values)
}

fn test_formatted_and_generated_keys_release_all_evaluated_temporaries() {
	begin_cleanup_check()
	check_formatted_and_generated_keys()
	finish_cleanup_check('formatted and generated keys')
}

fn check_formatted_and_generated_keys() {
	mut owner := CleanupMap{}
	to_string_of_non_string_key(mut owner.values, u32(4294967295))
	assert owner.values['4294967295'] == 1
	owner.values['4294967295'] = 7
	to_string_of_non_string_key(mut owner.values, u32(4294967295))
	assert owner.values['4294967295'] == 7
	side_effecting_key(mut owner.values)
	side_effecting_key(mut owner.values)
	aliases_of_two_generated_keys(mut owner.values)
	assert owner.values[''] == 1
	drop_owned(owner)
}

fn test_mutated_and_cloned_aliases_release_replaced_and_inserted_storage() {
	begin_cleanup_check()
	check_mutated_and_cloned_aliases()
	finish_cleanup_check('mutated and cloned aliases')
}

fn check_mutated_and_cloned_aliases() {
	mut owner := CleanupMap{}
	mutated_alias(mut owner.values, owned_key('key'.repeat(3).to_owned()))
	assert owner.values['keykeykey!'] == 1 && 'keykeykey' !in owner.values
	owner.values['keykeykey'] = 4
	mutated_alias(mut owner.values, owned_key('key'.repeat(3).to_owned()))
	assert owner.values['keykeykey'] == 4
	insert_through_alias(mut owner.values, owned_key('alias'.repeat(3).to_owned()))
	insert_clones_the_key_ufcs(mut owner.values, owned_key('clone'.repeat(3).to_owned()))
	assert owner.values['aliasaliasalias'] == 1 && owner.values['clonecloneclone'] == 1
	drop_owned(owner)
}
