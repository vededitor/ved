// vtest vflags: -ownership
module hashedregions

import sync.arc
import modules.agent.edit_prediction.zetaprompt

const multi_text = 'fn alpha() {\n    one();\n}\n\nfn beta() {\n    two();\n}\n\nfn gamma() {\n    three();\n}\n'
const two_hunk_patch = '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -1,3 +1,3 @@\n fn alpha() {\n-    one();\n+    uno();\n }\n@@ -9,3 +9,3 @@\n fn gamma() {\n-    three();\n+    tres();\n }\n'
const test_cursor_marker = '<|user_cursor|>'

fn make_excerpt(text string, start u32, end u32, source zetaprompt.ContextSource) zetaprompt.RelatedExcerpt {
	return zetaprompt.RelatedExcerpt{ text: zetaprompt.shared_text(text), row_range: zetaprompt.RowRange{ start: start, end: end }, context_source: source }
}
fn make_related(path string, excerpts []zetaprompt.RelatedExcerpt) zetaprompt.RelatedFile {
	return zetaprompt.RelatedFile{ path: zetaprompt.shared_text(path), excerpts: excerpts, max_row: 1000 }
}
fn input_with(text string, offset int, start_row ?u32, files ?[]zetaprompt.RelatedFile) zetaprompt.Zeta2PromptInput {
	return zetaprompt.Zeta2PromptInput{ cursor_path: zetaprompt.shared_text('src/main.rs'), cursor_excerpt: zetaprompt.shared_text(text), cursor_offset_in_excerpt: offset, excerpt_start_row: start_row, related_files: files }
}
fn one_input(text &string) zetaprompt.Zeta2PromptInput {
	return input_with(text.clone(), 0, u32(0), [make_related('src/main.rs', [make_excerpt(text.clone(), 0, u32(count_newlines(text)), .current_file)])])
}
fn whole_span(input &zetaprompt.Zeta2PromptInput, replacement string) MarkerSpan {
	table := build_marker_table(input)
	return MarkerSpan{ start_id: table[0].markers[0].id.clone(), end_id: table[0].markers[table[0].markers.len-1].id.clone(), content: replacement }
}

fn test_fnv_byte_exact_seed_reseeding_and_base64_order() {
	literal_0 := ''
	assert hash_with_seed(&literal_0, 0) == u64(0xa8c7f832281a39c5)
	literal_1 := 'same content'
	assert hash_with_seed(&literal_1, 1) == u64(0x64e930af8b125fb7)
	literal_2 := 'hello\nworld\n'
	assert encode_tag_id(hash_with_seed(&literal_2, 0)) == 'JY45'
	literal_3 := 'α\n'
	assert encode_tag_id(hash_with_seed(&literal_3, 0)) == '-XwC'
	mut used := map[string]bool{}
	literal_4 := 'same content'
	assert unique_tag_id(&literal_4, mut used) == 'mnYH'
	literal_5 := 'same content'
	assert unique_tag_id(&literal_5, mut used) == '3-lE'
	literal_6 := ''
	empty := markers_for_text(&literal_6)
	assert empty.len == 2
	assert empty[0].offset == 0 && empty[1].offset == 0
	assert empty[0].id == 'FnjG' && empty[1].id == 'k-uK'
}

fn test_marker_tables_global_unique_deterministic_and_filtered() {
	input := input_with('same\n', 0, u32(0), [make_related('src/a.rs', [make_excerpt('same\n', 0, 1, .lsp), make_excerpt('same\n', 10, 11, .edit_history)]), make_related('src/b.rs', [make_excerpt('same\n', 0, 1, .current_file), make_excerpt('same\n', 5, 6, .cursor_excerpt)])])
	table := build_marker_table(&input)
	again := build_marker_table(&input)
	assert table == again
	assert table.len == 4
	mut ids := map[string]bool{}
	for i in 0 .. table.len {
		assert table[i].markers.len == 2
		assert table[i].markers[0].offset == 0 && table[i].markers[1].offset == 5
		for j in 0 .. table[i].markers.len { assert table[i].markers[j].id !in ids; ids[table[i].markers[j].id.clone()] = true }
	}
	filtered := build_editable_marker_table(&input)
	assert filtered.len == 2
	assert filtered[0].file_ix == 0 && filtered[0].excerpt_ix == 1
	assert filtered[1].file_ix == 1 && filtered[1].excerpt_ix == 0
	assert filtered[0].markers[0].id == table[0].markers[0].id
	view := marker_table_for_excerpt(&table, 1, 0) or { panic('view missing') }
	assert (*view.markers())[0].id == table[2].markers[0].id
	assert marker_table_for_excerpt(&table, 50, 0) == none
}

fn test_render_cursor_on_boundary_once_and_existing_output_newline() {
	text := 'ab\ncd'
	markers := [Marker{ id: 'aaaa', offset: 0 }, Marker{ id: 'bbbb', offset: 3 }, Marker{ id: 'cccc', offset: 5 }]
	mut output := zetaprompt.TextBuffer{ text: 'prefix'.to_owned() }
	write_snippet_with_markers(mut output, &text, &markers, MarkerCursor{ offset: 3, marker: &test_cursor_marker })
	assert output.text == 'prefix\n<|marker_aaaa|>\nab\n<|user_cursor|>\n<|marker_bbbb|>\ncd\n<|marker_cccc|>'
	assert output.text.count(test_cursor_marker) == 1
	mut eof := zetaprompt.TextBuffer{}
	write_snippet_with_markers(mut eof, &text, &markers, MarkerCursor{ offset: 5, marker: &test_cursor_marker })
	assert eof.text.ends_with('cd<|user_cursor|>\n<|marker_cccc|>')
}

fn test_extract_spans_same_id_errors_and_intermediate_stripping() {
	literal_7 := 'noise<|marker_a|>\nfirst\n<|marker_mid|>\nsecond\n<|marker_b|>tail'
	span := extract_marker_span(&literal_7) or { panic(err) }
	assert span.start_id == 'a' && span.end_id == 'b'
	assert span.content == 'first\nsecond\n'
	literal_8 := '<|marker_a|><|marker_a|>'
	same := extract_marker_span_allow_same(&literal_8) or { panic(err) }
	assert same.content == ''
	for item in ['nothing', '<|marker_', '<|marker_a|>one', '<|marker_a|>one<|marker_'] {
		if _ := extract_marker_span(&item) { assert false }
	}
	literal_9 := '<|marker_a|>same<|marker_a|>'
	if _ := extract_marker_span(&literal_9) { assert false } else { assert err.msg().contains('markers are the same') }
	literal_10 := '<|marker_a|>\nx<|marker_b|>\n<|marker_c|>\ny<|marker_d|><|marker_orphan|>'
	pairs := pair_marker_spans(&literal_10) or { panic(err) }
	assert pairs.len == 2 && pairs[0].content == 'x' && pairs[1].content == 'y'
	literal_11 := '<|marker_a|> <|marker_unterminated'
	assert find_all_marker_tags(&literal_11).len == 1
}

fn test_path_component_mapping_preserves_same_root_and_strips_worktree() {
	literal_12 := 'src/main.rs'
	literal_13 := 'repo/src/main.rs'
	assert related_file_patch_path(&literal_12, &literal_13) == 'src/main.rs'
	literal_14 := 'src/main.rs'
	literal_15 := 'src/other.rs'
	assert related_file_patch_path(&literal_14, &literal_15) == 'src/other.rs'
	literal_16 := 'src/main.rs'
	literal_17 := 'repo/other.rs'
	assert related_file_patch_path(&literal_16, &literal_17) == 'other.rs'
	literal_18 := 'main.rs'
	literal_19 := 'main.rs'
	assert related_file_patch_path(&literal_18, &literal_19) == 'main.rs'
	literal_20 := './src/main.rs'
	literal_21 := 'repo/./src//main.rs'
	assert related_file_patch_path(&literal_20, &literal_21) == 'src/main.rs'
	literal_22 := 'src/main.rs'
	literal_23 := '/src/main.rs'
	assert related_file_patch_path(&literal_22, &literal_23) == 'src/main.rs'
	literal_24 := 'src//./main.rs/'
	literal_25 := 'src/main.rs'
	assert path_equal(&literal_24, &literal_25)
	literal_26 := './src/main.rs'
	literal_27 := 'src/main.rs'
	assert !path_equal(&literal_26, &literal_27)
	literal_28 := ''
	literal_29 := ''
	assert related_file_patch_path(&literal_28, &literal_29) == ''
}

fn test_cursor_mapping_utf8_crlf_inclusive_row_and_malformed_abort() {
	input := input_with('α\r\nbeta\n', 5, u32(20), [make_related('repo/src/main.rs', [make_excerpt('α\r\nbeta\n', 20, 22, .current_file)])])
	cursor := locate_cursor_in_related_files(&input) or { panic('missing cursor') }
	assert cursor.offset_in_excerpt == 5
	invalid := input_with('α\n', 1, u32(0), [make_related('src/main.rs', [make_excerpt('α\n', 0, 1, .current_file)])])
	assert locate_cursor_in_related_files(&invalid) == none
	cr := input_with('ab\r\n', 3, u32(0), [make_related('src/main.rs', [make_excerpt('ab\r\n', 0, 1, .current_file)])])
	assert locate_cursor_in_related_files(&cr) == none
	eof := input_with('a\n', 2, u32(0), [make_related('src/main.rs', [make_excerpt('a\n', 0, 1, .current_file)])])
	assert (locate_cursor_in_related_files(&eof) or { panic('EOF cursor missing') }).offset_in_excerpt == 2
	broken := input_with('a\nb', 2, u32(0), [make_related('src/main.rs', [make_excerpt('no newline', 0, 5, .current_file), make_excerpt('b', 1, 1, .current_file)])])
	assert locate_cursor_in_related_files(&broken) == none
}

fn test_ensure_synthesis_replaces_only_cursor_excerpts_and_preserves_arcs() {
	mut input := input_with('a\nb\n', 3, u32(0), [make_related('src/other.rs', [make_excerpt('other', 0, 0, .lsp)]), make_related('src/main.rs', [make_excerpt('elsewhere', 40, 42, .current_file), make_excerpt('overlap', 0, 0, .lsp)])])
	assert ensure_cursor_file_excerpt(mut input)
	files := copy_related_files(&input)
	assert files.len == 2 && *files[0].excerpts[0].text.get() == 'other'
	assert files[1].max_row == 1000 && files[1].excerpts.len == 1
	assert files[1].excerpts[0].row_range == zetaprompt.RowRange{ start: 0, end: 2 }
	assert files[1].excerpts[0].context_source == .current_file
	assert arc.ptr_eq(&input.cursor_excerpt.value, &files[1].excerpts[0].text.value)
	mut missing := input_with('a', 0, u32(0), none)
	assert ensure_cursor_file_excerpt(mut missing)
	assert related_file_count(&missing) == 1
	mut invalid := input_with('a', 9, u32(0), none)
	assert !ensure_cursor_file_excerpt(mut invalid)
	assert related_file_count(&invalid) == 1
	mut absent_row := input_with('a', 0, none, none)
	assert !ensure_cursor_file_excerpt(mut absent_row) && absent_row.related_files == none
	mut empty := input_with('', 0, u32(0), none)
	assert !ensure_cursor_file_excerpt(mut empty) && empty.related_files == none
}

fn cow_borrow_scope(input &zetaprompt.Zeta2PromptInput, shared &arc.Arc[string]) {
	table := build_marker_table(input)
	parsed := merge_contiguous_snippets(input, table) or { panic(err) }
	snippets := &parsed.values
	assert snippets.len == 1 && (*snippets)[0].is_borrowed
	assert (*snippets)[0].text() == shared.get()
	assert arc.ptr_eq(&(*snippets)[0].borrowed_text.value, shared)
	assert shared.strong_count() == 3
}
fn cow_owned_scope() arc.Weak[string] {
	shared := arc.new('kept\n'.to_owned())
	weak := shared.downgrade()
	input := input_with('cursor', 0, u32(0), [make_related('src/main.rs', [zetaprompt.RelatedExcerpt{ text: zetaprompt.SharedText{ value: shared.clone() }, row_range: zetaprompt.RowRange{ start: 0, end: 1 }, context_source: .current_file }])])
	assert shared.strong_count() == 2
	cow_borrow_scope(&input, &shared)
	assert shared.strong_count() == 2
	return weak
}
fn test_borrowed_cow_has_no_byte_copy_and_releases_arc_guard_at_scope_exit() {
	weak := cow_owned_scope()
	assert weak.upgrade() == none
}

fn test_cow_coalescing_adds_separator_offsets_and_respects_three_adjacency_checks() {
	input := input_with('one', 0, u32(0), [make_related('src/main.rs', [make_excerpt('one', 0, 1, .current_file), make_excerpt('two\n', 1, 2, .current_file), make_excerpt('gap', 5, 6, .current_file)]), make_related('src/other.rs', [make_excerpt('other', 6, 7, .current_file)])])
	table := build_marker_table(&input)
	parsed := merge_contiguous_snippets(&input, table) or { panic(err) }
	snippets := &parsed.values
	assert snippets.len == 3
	assert !(*snippets)[0].is_borrowed && *(*snippets)[0].text() == 'one\ntwo\n'
	assert (*snippets)[0].markers.len == 4
	assert (*snippets)[0].markers[1].offset == 3 && (*snippets)[0].markers[2].offset == 4 && (*snippets)[0].markers[3].offset == 8
	assert (*snippets)[0].last_excerpt_ix == 1 && (*snippets)[0].end_row == 2
	assert (*snippets)[1].is_borrowed && (*snippets)[2].is_borrowed
	bad_table := [SnippetMarkers{ file_ix: 50 }]
	if _ := merge_contiguous_snippets(&input, bad_table) { assert false } else { assert err.msg().contains('file index') }
}

fn test_single_block_encoder_noop_nearest_ties_insertion_and_utf8() {
	markers := [Marker{ id: 'a', offset: 0 }, Marker{ id: 'b', offset: 3 }, Marker{ id: 'c', offset: 6 }]
	assert *nearest_marker_id(&markers, 0) == 'a'
	assert *nearest_marker_id(&markers, 5) == 'c'
	ties := [Marker{ id: 'left', offset: 0 }, Marker{ id: 'right', offset: 4 }]
	assert *nearest_marker_id(&ties, 2) == 'left'
	empty := []Marker{}
	assert *nearest_marker_id(&empty, none) == 'unknown'
	literal_30 := 'abcxyz'
	literal_31 := 'abcxyz'
	assert (encode_from_old_and_new(&literal_30, &literal_31, &markers, 4, &test_cursor_marker) or { panic(err) }) == '<|marker_b|><|marker_b|>'
	literal_32 := 'abcxyz'
	literal_33 := 'abc!xyz'
	encoded := encode_from_old_and_new(&literal_32, &literal_33, &markers, 4, &test_cursor_marker) or { panic(err) }
	assert encoded == '<|marker_b|>\n!<|user_cursor|>xyz\n<|marker_c|>'
	literal_34 := 'α\n'
	unicode_markers := markers_for_text(&literal_34)
	literal_35 := 'α\n'
	literal_36 := 'β\n'
	unicode := encode_from_old_and_new(&literal_35, &literal_36, &unicode_markers, none, &test_cursor_marker) or { panic(err) }
	assert unicode.contains('\nβ\n')
	literal_37 := 'a'
	literal_38 := 'b'
	if _ := encode_from_old_and_new(&literal_37, &literal_38, &empty, none, &test_cursor_marker) { assert false } else { assert err.msg() == 'start marker out of range' }
}

fn test_patch_normalization_no_edits_unknown_reversed_and_cross_snippet_errors() {
	literal_39 := 'old'
	input := one_input(&literal_39)
	spans := [whole_span(&input, 'new\n<|user_cursor|>')]
	result := build_patch_from_spans(&input, &spans, &test_cursor_marker) or { panic(err) }
	cursor := observe_cursor(&result)
	assert cursor.new_text == 'new' && cursor.cursor_offset_in_new_text == 3
	assert result.patch.contains('-old\n+new\n')
	literal_40 := '\u2003NO_EDITS\u2003<[end▁of▁sentence]>'
	assert (parse_output_as_patch(&input, &literal_40, &test_cursor_marker) or { panic(err) }) == ''
	missing := [MarkerSpan{ start_id: 'not-found', end_id: 'also-missing' }]
	if _ := build_patch_from_spans(&input, &missing, &test_cursor_marker) { assert false } else { assert err.msg().starts_with('unknown start') }
	table := build_marker_table(&input)
	reverse := [MarkerSpan{ start_id: table[0].markers[1].id.clone(), end_id: table[0].markers[0].id.clone() }]
	if _ := build_patch_from_spans(&input, &reverse, &test_cursor_marker) { assert false } else { assert err.msg().contains('must come before') }
	other_input := input_with('a', 0, u32(0), [make_related('src/main.rs', [make_excerpt('a', 0, 1, .current_file), make_excerpt('b', 10, 11, .current_file)])])
	other_table := build_marker_table(&other_input)
	cross := [MarkerSpan{ start_id: other_table[0].markers[0].id.clone(), end_id: other_table[1].markers[1].id.clone() }]
	if _ := build_patch_from_spans(&other_input, &cross, &test_cursor_marker) { assert false } else { assert err.msg().contains('not contiguous') }
}

fn test_empty_span_insertion_and_multiple_cursor_removal() {
	literal_41 := ''
	input := one_input(&literal_41)
	spans := [whole_span(&input, 'a<|user_cursor|>b<|user_cursor|>')]
	result := build_patch_from_spans(&input, &spans, &test_cursor_marker) or { panic(err) }
	cursor := observe_cursor(&result)
	assert cursor.new_text == 'ab\n' && cursor.cursor_offset_in_new_text == 1
	assert cursor.old_text == ''
}

fn test_edit_order_stability_overlap_and_last_cursor_in_first_snippet() {
	input := input_with('abcd', 0, u32(0), [make_related('src/main.rs', [make_excerpt('abcd', 0, 0, .current_file)]), make_related('src/second.rs', [make_excerpt('second', 8, 8, .current_file)])])
	parsed := merge_contiguous_snippets(&input, build_marker_table(&input)) or { panic(err) }
	snippets := &parsed.values
	edits := [ParsedSpanEdit{ snippet_ix: 1, range: ByteRange{ start: 0, end: 6 }, new_text: 'SECOND', cursor_offset_in_new_text: 2 }, ParsedSpanEdit{ snippet_ix: 0, range: ByteRange{ start: 1, end: 3 }, new_text: 'X', cursor_offset_in_new_text: 0 }, ParsedSpanEdit{ snippet_ix: 0, range: ByteRange{ start: 1, end: 4 }, new_text: 'ignored' }, ParsedSpanEdit{ snippet_ix: 0, range: ByteRange{ start: 3, end: 3 }, new_text: 'I', cursor_offset_in_new_text: 1 }, ParsedSpanEdit{ snippet_ix: 0, range: ByteRange{ start: 3, end: 3 }, new_text: 'J', cursor_offset_in_new_text: 1 }]
	result := assemble_patch_from_edits(&input, snippets, edits) or { panic(err) }
	assert result.patch.starts_with('--- a/src/second.rs')
	assert result.patch.contains('+aXIJd') && !result.patch.contains('ignored')
	cursor := observe_cursor(&result)
	assert cursor.path == 'src/second.rs' && cursor.cursor_offset_in_new_text == 2
	only := [ParsedSpanEdit{ snippet_ix: 0, range: ByteRange{ start: 1, end: 1 }, new_text: 'X', cursor_offset_in_new_text: 0 }, ParsedSpanEdit{ snippet_ix: 0, range: ByteRange{ start: 3, end: 3 }, new_text: 'Y', cursor_offset_in_new_text: 1 }]
	last := assemble_patch_from_edits(&input, snippets, only) or { panic(err) }
	last_cursor := observe_cursor(&last)
	assert last_cursor.new_text == 'aXbcYd' && last_cursor.cursor_offset_in_new_text == 5
}

fn test_trailing_deletion_threshold_unicode_blank_and_midline_cutoff() {
	literal_42 := 'head\na\nb\nc\n'
	literal_43 := 'head\n'
	assert detect_trailing_deletion(&literal_42, &literal_43) == none
	literal_44 := 'head remainder\na\nb\nc\n'
	literal_45 := 'head'
	deleted := detect_trailing_deletion(&literal_44, &literal_45) or { panic('mid-line truncation missing') }
	assert deleted == ' remainder\na\nb\nc'
	literal_46 := 'head\na\n\u2003\nb\nc\n'
	literal_47 := 'head\n'
	assert detect_trailing_deletion(&literal_46, &literal_47) == none
	literal_48 := 'head\na\nb\nc\nd\n'
	literal_49 := 'head\n'
	assert (detect_trailing_deletion(&literal_48, &literal_49) or { panic('missing deletion') }) == 'a\nb\nc\nd'
	literal_50 := 'head\na\nb\nc\nd\n'
	input := one_input(&literal_50)
	truncated := [whole_span(&input, 'head\n')]
	if _ := build_patch_from_spans(&input, &truncated, &test_cursor_marker) { assert false } else { assert err.msg().contains('looks truncated') }
	delete_all := [whole_span(&input, '')]
	assert (build_patch_from_spans(&input, &delete_all, &test_cursor_marker) or { panic(err) }).patch.contains('-head')
}

fn test_trailing_deletion_after_other_edit_rejects_tail_but_allows_middle() {
	old := 'first\nkeep\na\nb\nc\nd\n'
	literal_51 := 'FIRST\nkeep\n'
	assert (detect_trailing_deletion(&old, &literal_51) or { panic('missing deletion-only trailing hunk') }) == 'a\nb\nc\nd'
	literal_52 := 'first\na\nb\nc\nd\nkeep\n'
	literal_53 := 'FIRST\nkeep\n'
	assert detect_trailing_deletion(&literal_52, &literal_53) == none
	literal_54 := 'FIRST\nkeep\nreplacement\n'
	assert detect_trailing_deletion(&old, &literal_54) == none
}

fn test_multihunk_roundtrip_partial_reachability_and_cursor_per_hunk() {
	input := one_input(&multi_text)
	encoded := encode_patch_as_output(&input, &two_hunk_patch, none, &test_cursor_marker) or { panic(err) }
	assert encoded.count(marker_tag_prefix) == 4 && encoded.count(v0615_end_marker) == 1
	assert encoded.contains('uno();') && encoded.contains('tres();')
	patch := parse_output_as_patch(&input, &encoded, &test_cursor_marker) or { panic(err) }
	assert patch.contains('-    one();') && patch.contains('+    uno();') && patch.contains('+    tres();')
	partial := two_hunk_patch+'--- a/other.rs\n+++ b/other.rs\n@@ -1,1 +1,1 @@\n-gone();\n+kept();\n'
	partial_output := encode_patch_as_output(&input, &partial, none, &test_cursor_marker) or { panic(err) }
	assert partial_output == encoded
	unknown := '--- a/other.rs\n+++ b/other.rs\n@@ -1,1 +1,1 @@\n-gone();\n+kept();\n'
	assert (encode_patch_as_output(&input, &unknown, none, &test_cursor_marker) or { panic(err) }) == no_edits+v0615_end_marker
	literal_55 := 'one\ntwo\nthree\n'
	assert (encode_patch_as_output(&input, &literal_55, none, &test_cursor_marker) or { panic(err) }) == no_edits+v0615_end_marker
	with_cursor := encode_patch_as_output(&input, &two_hunk_patch, 0, &test_cursor_marker) or { panic(err) }
	assert with_cursor.count(test_cursor_marker) == 2
}

fn test_disambiguation_rows_and_first_matching_noncontiguous_excerpt() {
	text := 'same\nsame\n'
	candidates := [0, 5]
	assert (resolve_hunk_offset(&text, &candidates, 10, u32(11)) or { -1 }) == 5
	assert resolve_hunk_offset(&text, &candidates, 10, none) == none
	single := [5]
	assert (resolve_hunk_offset(&text, &single, 10, u32(999)) or { -1 }) == 5
	input := input_with('first\n', 0, u32(0), [make_related('src/main.rs', [make_excerpt('first\n', 0, 1, .current_file), make_excerpt('target\n', 10, 11, .current_file)])])
	patch := '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -11,1 +11,1 @@\n-target\n+changed\n'
	assert (encode_patch_as_output(&input, &patch, none, &test_cursor_marker) or { panic(err) }) == no_edits+v0615_end_marker
}

fn observe_cursor(result &PatchResult) HashRegionCursor {
	cursor := result.cursor or { panic('no cursor') }
	return HashRegionCursor{ path: cursor.path.clone(), cursor_offset_in_new_text: cursor.cursor_offset_in_new_text, new_text: cursor.new_text.clone(), old_text: cursor.old_text.clone(), start_row: cursor.start_row }
}

fn test_windows_path_components_prefix_case_and_native_collection() {
	cursor := r'src\main.rs'
	worktree := r'repo\src\main.rs'
	assert related_file_patch_path_for(&cursor, &worktree, .windows) == r'src\main.rs'
	forward := 'repo/src/main.rs'
	assert related_file_patch_path_for(&cursor, &forward, .windows) == r'src\main.rs'
	drive_a := r'c:\src\main.rs'
	drive_b := r'C:/src/main.rs'
	assert path_equal_for(&drive_a, &drive_b, .windows)
	relative_drive := r'C:src\main.rs'
	assert !path_equal_for(&relative_drive, &drive_b, .windows)
	root_only := r'\src\main.rs'
	assert !path_equal_for(&root_only, &drive_b, .windows)
	same_drive_other := r'C:\elsewhere\file.rs'
	assert related_file_patch_path_for(&drive_a, &same_drive_other, .windows) == same_drive_other
	other_drive := r'D:\src\main.rs'
	assert related_file_patch_path_for(&drive_a, &other_drive, .windows) == root_only
	unc_a := r'\\server\share\src\main.rs'
	unc_b := r'\\Server\share\src\main.rs'
	assert !path_equal_for(&unc_a, &unc_b, .windows)
	verbatim_a := r'\\?\c:\src\main.rs'
	verbatim_b := r'\\?\C:\src\main.rs'
	assert path_equal_for(&verbatim_a, &verbatim_b, .windows)
	verbatim_forward := r'\\?\C:\src/main.rs'
	assert !path_equal_for(&verbatim_a, &verbatim_forward, .windows)
	unix_backslash := r'repo\src\main.rs'
	assert related_file_patch_path_for(&cursor, &unix_backslash, .unix) == unix_backslash
}

fn patch_capture_scope(input &zetaprompt.Zeta2PromptInput) {
	spans := [whole_span(input, 'changed\n')]
	result := build_patch_from_spans(input, &spans, &test_cursor_marker) or { panic(err) }
	assert result.patch.contains('+changed')
}
fn encoded_capture_scope(input &zetaprompt.Zeta2PromptInput) {
	patch := '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -1,1 +1,1 @@\n-kept\n+changed\n'
	encoded := encode_patch_as_output(input, &patch, none, &test_cursor_marker) or { panic(err) }
	assert encoded.contains('changed')
}
fn patch_capture_lifetime() arc.Weak[string] {
	shared := arc.new('kept\n'.to_owned())
	weak := shared.downgrade()
	input := input_with('cursor', 0, u32(0), [make_related('src/main.rs', [zetaprompt.RelatedExcerpt{ text: zetaprompt.SharedText{ value: shared.clone() }, row_range: zetaprompt.RowRange{ start: 0, end: 1 }, context_source: .current_file }])])
	assert shared.strong_count() == 2
	patch_capture_scope(&input)
	assert shared.strong_count() == 2
	encoded_capture_scope(&input)
	assert shared.strong_count() == 2
	return weak
}
fn test_patch_parsing_and_encoding_release_temporary_shared_text_guards() {
	weak := patch_capture_lifetime()
	assert weak.upgrade() == none
}

fn normalize_capture_lifetime() arc.Weak[string] {
	shared := arc.new('one\ntwo\n'.to_owned())
	weak := shared.downgrade()
	mut input := zetaprompt.Zeta2PromptInput{ cursor_path: zetaprompt.shared_text('src/main.rs'), cursor_excerpt: zetaprompt.SharedText{ value: shared.clone() }, cursor_offset_in_excerpt: 5, excerpt_start_row: u32(0), related_files: [make_related('src/main.rs', [make_excerpt('elsewhere', 40, 42, .current_file)])] }
	assert shared.strong_count() == 2
	assert ensure_cursor_file_excerpt(mut input)
	assert shared.strong_count() == 3
	assert ensure_cursor_file_excerpt(mut input)
	assert shared.strong_count() == 3
	return weak
}
fn test_synthesis_releases_outer_clones_and_retains_only_source_arc_owners() {
	weak := normalize_capture_lifetime()
	assert weak.upgrade() == none
}

fn test_marker_view_guard_survives_early_table_destruction_and_releases_ids() {
	table := [SnippetMarkers{ markers: [Marker{ id: 'retained'.to_owned(), offset: 3 }] }]
	view := marker_table_for_excerpt(&table, 0, 0) or { panic('missing') }
	weak := view.guard.downgrade()
	assert view.guard.strong_count() == 1
	moved := table
	drop_owned(moved)
	assert (*view.markers())[0].id == 'retained' && (*view.markers())[0].offset == 3
	drop_owned(view)
	assert weak.upgrade() == none
}

fn test_parse_guard_survives_early_input_destruction_and_releases_text() {
	text := 'survives'
	input := one_input(&text)
	parsed := merge_contiguous_snippets(&input, build_marker_table(&input)) or { panic(err) }
	weak := parsed.values[0].borrowed_text.value.downgrade()
	moved := input
	drop_owned(moved)
	assert *parsed.values[0].text() == 'survives'
	drop_owned(parsed)
	assert weak.upgrade() == none
}

fn copy_related_files(input &zetaprompt.Zeta2PromptInput) []zetaprompt.RelatedFile {
	if files := input.related_files { return files.clone() }
	panic('no files')
}
fn related_file_count(input &zetaprompt.Zeta2PromptInput) int {
	if files := input.related_files { return files.len }
	panic('no files')
}
