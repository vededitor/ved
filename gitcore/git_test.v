module gitcore

fn test_oid_short_full_and_invalid_lengths() {
	short := 'aBc1234'
	oid := oid_from_str(&short) or { panic(err) }
	assert oid.str() == 'abc1234000000000000000000000000000000000'
	assert oid.display_short() == 'abc1234'
	assert oid.as_bytes().len == 20
	full := '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'
	sha256 := oid_from_str(&full) or { panic(err) }
	assert sha256.str() == full
	assert sha256.as_bytes().len == 32
	for invalid in ['', 'a'.repeat(41), 'a'.repeat(63), 'zz'] {
		mut failed := false
		oid_from_str(&invalid) or { failed = true }
		assert failed
	}
	data := [u8(0)].repeat(20)
	zero := oid_from_bytes(&data) or { panic(err) }
	assert zero.is_zero()
	assert !oid.is_zero()
	assert oid.serialize() == '"abc1234000000000000000000000000000000000"'
}
fn test_oid_copy_borrow_native_word_and_normalization() {
	text := '0102030405060708'
	first := oid_from_str(&text) or { panic(err) }
	second := first
	assert first.str() == second.str()
	bytes := first.as_bytes()
	assert bytes[0] == 1 && bytes[7] == 8
	$if little_endian { assert first.to_u32() == 0x04030201; assert first.to_usize() == uint(0x0807060504030201) }
	$else { assert first.to_u32() == 0x01020304; assert first.to_usize() == uint(0x0102030405060708) }
	query := '\u2003branch  name\u2003'
	assert normalize_branch_name(&query) == 'branch--name'
	assert run_hook_from_proto(0) or { panic('hook missing') } == .pre_commit
	assert run_hook_from_proto(1) == none
}
fn test_action_metadata_keeps_deprecated_aliases() {
	assert all_actions().len == 50
	assert Action.restore.name() == 'git::Restore'
	assert Action.restore.deprecated_aliases() == ['editor::RevertSelectedHunks']
	assert Action.blame.deprecated_aliases() == ['editor::ToggleGitBlame']
	assert restore_file_aliases() == ['editor::RevertFile']
}
