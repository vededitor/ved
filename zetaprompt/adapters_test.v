// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module zetaprompt

fn adapter_input() Zeta2PromptInput {
	return Zeta2PromptInput{ cursor_path: shared_text('a.v'), cursor_excerpt: shared_text('old\n'), cursor_offset_in_excerpt: 1, excerpt_ranges: ExcerptRanges{ editable_350: ByteRange{0, 4}, editable_350_context_150: ByteRange{0, 4} } }
}

fn fixture_ranges(text &string, cursor int, syntax &[]ByteRange, editable int, context int) !RangePair {
	assert *text == 'old\n' && cursor == 1 && syntax.len == 0
	assert editable == 350 && context == 150
	return RangePair{ByteRange{0, 4}, ByteRange{0, 4}}
}

fn fixture_write_marked(style MarkerStyle, text &string, cursor int, marker &string) !string {
	assert style == .v0318 && *text == 'old\n' && cursor == 1 && *marker == cursor_marker
	return '<|marker_0|>o<|user_cursor|>ld\n<|marker_1|>'
}

fn fixture_apply_span(style MarkerStyle, old &string, output &string, cursor ?int) !string {
	assert style == .v0318 && *old == 'old\n'
	assert *output == 'MODEL' && cursor == none
	return 'new<|user_cursor|>\n'
}

fn fixture_offsets(style MarkerStyle, old &string) ![]int {
	assert style == .v0318 && *old == 'old\n'
	return [0, 2, 4]
}

fn fixture_nearest(cursor ?int, offsets &[]int) !int {
	assert (cursor or { -1 }) == 3 && *offsets == [0, 2, 4]
	return 1
}

fn fixture_tag(number int, relative bool) !string {
	assert number == 1 && !relative
	return '<|marker_1|>'
}

fn fixture_apply_diff(patch &string, old &string) !DiffApplication {
	assert *patch == '--- a/a.v\n+++ b/a.v\n@@ -1 +1 @@\n-old\n+NEW\n'
	assert *old == 'old\n'
	return DiffApplication{ text: 'NEW\n', first_hunk_offset: 0 }
}

fn fixture_encode_span(style MarkerStyle, old &string, new_text &string, cursor ?int, marker &string, ending &string) !string {
	assert style == .v0318 && *old == 'old\n' && *new_text == 'NEW\n'
	assert (cursor or { -1 }) == 2 && *marker == cursor_marker && *ending == qwen_end_marker
	return '<|marker_0|>NE<|user_cursor|>W\n<|marker_1|><|im_end|>'
}

fn test_missing_sibling_algorithms_fail_explicitly() {
	input := adapter_input()
	adapters := Adapters{}
	if _ := format_zeta_prompt(&input, .v0318_seed_multi_regions, &adapters) {
		assert false
	} else {
		assert err.msg().contains('missing adapter: multi_region.write_editable_with_markers')
	}
	if _ := format_zeta_prompt(&input, .v0327_single_file, &adapters) {
		assert false
	} else {
		assert err.msg().contains('missing adapter: multi_region.compute_v0327_editable_range')
	}
	output := 'MODEL'
	if _ := parse_zeta2_model_output(&output, .v0318_seed_multi_regions, &input, &adapters) {
		assert false
	} else {
		assert err.msg().contains('missing adapter: multi_region.apply_marker_span')
	}
}

fn test_marker_format_routes_algorithms_and_end_markers() {
	input := adapter_input()
	adapters := Adapters{ write_marked: fixture_write_marked, apply_marker_span: fixture_apply_span }
	prompt := format_zeta_prompt(&input, .v0608_qwen_multi_regions, &adapters)!
	value := prompt.value or { panic('prompt') }
	assert value.starts_with('<|fim_prefix|><|file_sep|>a.v\n')
	assert value.ends_with('<|marker_1|>\n<|fim_suffix|>\n<|fim_middle|>')
	output := 'MODEL<|im_end|>'
	parsed := parse_zeta2_model_output(&output, .v0608_qwen_multi_regions, &input, &adapters)!
	assert parsed.new_editable_region == 'new\n'
	assert (parsed.cursor_offset_in_new_editable_region or { -1 }) == 3
}

fn test_empty_marker_patch_and_nonempty_training_encoding() {
	old := 'old\n'
	empty := '--- a/a.v\n+++ b/a.v\n'
	adapters := Adapters{ marker_offsets: fixture_offsets, nearest_marker_number: fixture_nearest, marker_tag: fixture_tag, apply_diff: fixture_apply_diff, encode_marker_span: fixture_encode_span }
	encoded := encode_patch_as_output_for_format(.v0608_qwen_multi_regions, &old, &empty, 3, &adapters)!
	assert (encoded.value or { panic('encoded') }) == '<|marker_1|><|marker_1|><|im_end|>'
	input := adapter_input()
	patch := '--- a/a.v\n+++ b/a.v\n@@ -1 +1 @@\n-old\n+NEW\n'
	assert format_expected_output(&input, .v0608_qwen_multi_regions, &patch, 2, &adapters)! == '<|marker_0|>NE<|user_cursor|>W\n<|marker_1|><|im_end|>'
	assert format_expected_output(&input, .v0131_git_merge_markers_prefix, &patch, 2, &adapters)! == 'NE<|user_cursor|>W\n>>>>>>> UPDATED\n'
}

fn fixture_unified_diff(old &string, new_text &string, old_row u32, new_row u32, context u32) !string {
	assert *old == 'old\n' && *new_text == 'new\n'
	assert old_row == 11 && new_row == 11 && context == 1
	return '@@ -12 +12 @@\n-old\n+new\n'
}

fn fixture_encode_cursor(patch &string, cursor ?int) !string {
	assert *patch == '--- a/file.v\n+++ b/file.v\n@@ -12 +12 @@\n-old\n+new\n'
	assert (cursor or { -1 }) == 2
	return patch.clone() + 'CURSOR 2'
}

fn test_patch_conversion_normalizes_newlines_and_offsets() {
	path := '/file.v'
	excerpt := 'before\nold'
	parsed := ParsedOutput{ new_editable_region: 'new', range_in_excerpt: ByteRange{7, 10}, cursor_offset_in_new_editable_region: 2 }
	adapters := Adapters{ unified_diff: fixture_unified_diff, encode_cursor_in_patch: fixture_encode_cursor }
	patch := parsed_output_to_patch_for_excerpt(&path, &excerpt, 10, parsed, &adapters)!
	assert patch.ends_with('CURSOR 2')
}

fn test_zeta3_format_selects_current_file_and_uses_byte_ranges() {
	input := Zeta3PromptInput{ cursor_path: shared_text('a.v'), cursor_position: FilePosition{5, 1}, editable_context: [RelatedFile{ path: shared_text('a.v'), max_row: 6, excerpts: [RelatedExcerpt{ row_range: RowRange{5, 6}, text: shared_text('old\n'), context_source: .current_file }] }] }
	adapters := Adapters{ compute_ranges: fixture_ranges, write_marked: fixture_write_marked }
	prompt := format_zeta3_prompt(&input, .v0318_seed_multi_regions, &adapters)!
	assert (prompt.value or { panic('prompt') }).count('<filename>a.v') == 1
	unsupported := format_zeta3_prompt(&input, .v0211_seed_coder, &adapters)!
	assert unsupported.value == none
}

fn fixture_hash_context(input &Zeta2PromptInput) !HashContext {
	assert *input.cursor_path.get() == 'a.v'
	return HashContext{ marker_table: [SnippetMarkers{ file_ix: 0, excerpt_ix: 0, markers: [HashMarker{'abcd', 0}] }], cursor: RelatedFileCursor{0, 0, 1} }
}

fn fixture_hash_render(text &string, markers &[]HashMarker, cursor ?int, token &string) !string {
	assert markers.len == 1 && markers[0].id == 'abcd' && *token == cursor_marker
	if offset := cursor { return '<|marker_abcd|>' + text[..offset] + *token + text[offset..] }
	return text.clone()
}

fn fixture_hash_path(_ &string, related &string) !string { return related.clone() }

fn fixture_hash_parse(input &Zeta2PromptInput, output &string, marker &string) !string {
	assert *input.cursor_path.get() == 'a.v' && *output == 'JUMP' && *marker == cursor_marker
	return 'PATCH'
}

fn test_hash_region_budget_requires_cursor_and_skips_oversized_optional_excerpts() {
	input := Zeta2PromptInput{
		cursor_path:    shared_text('a.v')
		cursor_excerpt: shared_text('old\n')
		related_files:  [
			RelatedFile{ path: shared_text('a.v'), max_row: 1, excerpts: [RelatedExcerpt{ row_range: RowRange{0, 1}, text: shared_text('old\n'), order: 1 }] },
			RelatedFile{ path: shared_text('huge.v'), max_row: 1, excerpts: [RelatedExcerpt{ row_range: RowRange{0, 1}, text: shared_text('x'.repeat(2000)), order: 0 }] },
			RelatedFile{ path: shared_text('tiny.v'), max_row: 1, excerpts: [RelatedExcerpt{ row_range: RowRange{0, 1}, text: shared_text('TINY\n'), order: 2 }] },
		]
	}
	adapters := Adapters{ hash_context: fixture_hash_context, render_hash_snippet: fixture_hash_render, related_patch_path: fixture_hash_path, parse_hash_patch: fixture_hash_parse }
	formatted := format_prompt_with_budget_for_format(&input, .v0615_hash_regions, 100, &adapters)!
	prompt := formatted.value or { panic('prompt') }
	assert prompt.contains('<|marker_abcd|>o<|user_cursor|>ld\n') && prompt.contains('TINY')
	assert !prompt.contains('huge.v')
	tiny := format_prompt_with_budget_for_format(&input, .v0615_hash_regions, 1, &adapters)!
	assert tiny.value == none
	jump := 'JUMP'
	assert parse_zeta2_model_output_as_patch(&jump, .v0615_hash_regions, &input, &adapters)! == 'PATCH'
	if _ := parse_zeta2_model_output(&jump, .v0615_hash_regions, &input, &adapters) {
		assert false
	} else {
		assert err.msg().contains('use parse_zeta2_model_output_as_patch')
	}
}
