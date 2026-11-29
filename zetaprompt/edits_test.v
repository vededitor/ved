// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module zetaprompt

fn test_hashline_checksums_and_encoding() {
	line := 'abc'
	assert hash_text_line(&line) == 0x26
	assert LineRef{3, 0xc3}.str() == '3:c3'
	valid := '3:c3'
	assert (parse_line_ref(&valid) or { panic('line ref') }) == LineRef{3, 0xc3}
	invalid := '3:100'
	assert parse_line_ref(&invalid) == none
	mut out := TextBuffer{}
	text := 'abc\ndef\n'
	hashline_write_editable_region(mut out, &text, 1)
	assert out.text == '\n0:26|a<|user_cursor|>bc\n1:2f|def'
	encoded := '0:26|abc\n1:2f|def\n'
	assert strip_hashline_prefixes(&encoded) == text
}

fn test_hashline_validates_both_range_endpoints() {
	old := 'a\nb\nc\n'
	valid := '<|set|>0:61-1:62\nAB\n<|insert|>2:63\nD'
	assert apply_edit_commands(&old, &valid) == 'AB\nc\nD\n'
	invalid := '<|set|>0:00-1:62\nWRONG\n'
	assert apply_edit_commands(&old, &invalid) == old
	before := '<|insert|>\nFIRST\n<|set|>1:62\nB'
	assert apply_edit_commands(&old, &before) == 'FIRST\na\nB\nc\n'
	no_edits := '  <|no_edits|>'
	assert apply_edit_commands(&old, &no_edits) == old
}

fn test_hashline_preserves_no_final_newline_and_ignores_interior_insertions() {
	old := 'a\nb\nc'
	output := '<|insert|>0:61\nignored\n<|set|>0:61-1:62\nAB\n<|insert|>1:62\nkept\n'
	assert apply_edit_commands(&old, &output) == 'AB\nkept\nc'
}

fn test_hashline_patch_local_coordinates_and_unicode_cursor() {
	old := 'a\nb\nc\n'
	patch := '--- a/file\n+++ b/file\n@@ -100,3 +100,3 @@\n a\n-b\n+bé\n c\n'
	commands := patch_to_edit_commands(&old, &patch, 4)!
	assert commands == '<|set|>1:62\nb<|user_cursor|>é'
	assert apply_edit_commands(&old, &commands) == 'a\nb<|user_cursor|>é\nc\n'
	empty := '--- a/file\n+++ b/file\n'
	assert patch_to_edit_commands(&old, &empty, none)! == '<|no_edits|>'
}

fn test_hashline_borrowed_command_ranges_and_repeated_targets() {
	output := '<|set|>0:61\nfirst\n<|set|>0:61\nsecond\n'
	commands := parse_edit_commands(&output)
	assert commands.commands.len == 2
	assert *commands.source == output
	old := 'a\n'
	assert apply_edit_commands(&old, &output) == 'second\n'
}

fn test_variable_edits_find_context_only_on_line_boundaries() {
	context := 'prefix one\none\nold\nsuffix\n'
	output := 'one\n<|fim_middle|>\nnew\n<|fim_suffix|>\nsuffix\n'
	edit := apply_variable_edit(&context, &output)!
	assert edit.range == ByteRange{15, 19}
	assert edit.text == 'new\n'
	missing := 'no delimiter'
	if _ := apply_variable_edit(&context, &missing) {
		assert false
	} else {
		assert err.msg().contains('missing <|fim_middle|>')
	}
	bad := 'absent\n<|fim_middle|>new'
	if _ := apply_variable_edit(&context, &bad) {
		assert false
	} else {
		assert err.msg().contains('prefix lines')
	}
}

fn test_variable_edit_empty_prefix_and_optional_suffix() {
	context := 'a\nb\nc\n'
	output := '<|fim_middle|>\nA\n<|fim_suffix|>\n\nb\nc\n'
	edit := apply_variable_edit(&context, &output)!
	assert edit.range == ByteRange{0, 2} && edit.text == 'A\n'
	no_suffix := 'a\n<|fim_middle|>REST'
	rest := apply_variable_edit(&context, &no_suffix)!
	assert rest.range == ByteRange{2, 6} && rest.text == 'REST'
}

fn test_variable_patch_round_trip_with_multiple_hunks() {
	old := 'a\nb\nc\nd\ne\nf\n'
	patch := '--- a/file\n+++ b/file\n@@ -90,2 +90,2 @@\n a\n-b\n+B\n@@ -200,2 +200,2 @@\n e\n-f\n+F\n'
	output := patch_to_variable_edit_output(&old, &patch, none)!
	edit := apply_variable_edit(&old, &output)!
	actual := old[..edit.range.start] + edit.text + old[edit.range.end..]
	assert actual == 'a\nB\nc\nd\ne\nF\n'
}

fn test_variable_patch_expands_ambiguous_context() {
	old := 'a\nx\ny\nold\nx\ny\nend\n'
	patch := '@@ -1,7 +1,7 @@\n a\n x\n y\n-old\n+NEW\n x\n y\n end\n'
	output := patch_to_variable_edit_output(&old, &patch, none)!
	assert output.starts_with('a\nx\ny\n')
	edit := apply_variable_edit(&old, &output)!
	assert old[..edit.range.start] + edit.text + old[edit.range.end..] == 'a\nx\ny\nNEW\nx\ny\nend\n'
}

fn test_variable_patch_error_is_not_reported_as_success() {
	old := 'a\n'
	patch := '@@ -1,1 +1,1 @@\n-missing\n+new\n'
	if _ := patch_to_variable_edit_output(&old, &patch, none) {
		assert false
	} else {
		assert err.msg().contains('could not locate hunk context')
	}
}

fn test_command_whitespace_is_unicode_and_line_references_accept_rust_plus_signs() {
	old := 'a\n'
	output := '\u00a0<|set|>+0:+61\u2003\nA\n'
	assert apply_edit_commands(&old, &output) == 'A\n'
	no_edits := '\u3000<|no_edits|>'
	assert apply_edit_commands(&old, &no_edits) == old
	max_index := '18446744073709551615:ff'
	assert (parse_line_ref(&max_index) or { panic('u64') }).index == u64(18446744073709551615)
	out_of_bounds := '<|set|>18446744073709551615:61\nignored\n'
	assert apply_edit_commands(&old, &out_of_bounds) == old
}
