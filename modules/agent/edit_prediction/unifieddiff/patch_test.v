// vtest vflags: -ownership
module unifieddiff

fn test_paths_headers_and_quoted_names() {
	quoted := '--- "a/folder/some file"\ttimestamp'
	line := parse_diff_line(&quoted)
	assert line.kind == .old_path && line.text == 'folder/some file'
	header := '@@ -3,2 +4 @@ extra'
	parsed := parse_diff_line(&header)
	location := parsed.location or { panic('missing location') }
	assert location.start_line_old == 2 && location.count_old == 2
	assert location.start_line_new == 3 && location.count_new == 1
	assert parsed.to_string() == '@@ -3,2 +4,1 @@'
}

fn test_cow_prefix_and_metadata() {
	source := 'diff --git a/root/f b/root/f\n--- a/root/f\n+++ b/root/f\n@@ -1 +1 @@\n-a\n+b\n'
	empty := ''
	unchanged := strip_diff_path_prefix(&source, &empty)
	assert unchanged.is_borrowed && unchanged.to_string() == source
	prefix := 'root'
	rewritten := strip_diff_path_prefix(&source, &prefix)
	assert !rewritten.is_borrowed
	value := rewritten.to_string()
	assert value.contains('--- a/f\n+++ b/f')
	cleaned := strip_diff_metadata(&value)
	assert !cleaned.contains('diff --git')
}

fn test_parser_coalesces_edits_and_reports_rename() {
	source := '--- a/old\n+++ b/new\n@@ -1,2 +1,2 @@\n a\n-old\n+new\n'
	mut parser := new_diff_parser(&source)
	step := parser.next() or { panic(err) }
	event := step.get_event() or { panic('no event') }
	assert event.kind == .hunk && event.path == 'old'
	assert event.hunk.context == 'a\nold\n'
	assert event.hunk.edits.len == 1
	assert event.hunk.edits[0].range == Range{ start: 2, end: 6 }
	assert event.hunk.edits[0].text == 'new\n'
	end_step := parser.next() or { panic(err) }
	end_event := end_step.get_event() or { panic('no file end') }
	assert end_event.renamed_to or { '' } == 'new'
	last := parser.next() or { panic(err) }
	assert last.event == none
}

fn test_application_with_phantom_newline_and_real_marker() {
	text := 'one\nold'
	patch := '--- a/f\n+++ b/f\n@@ -1,2 +1,2 @@\n one\n-old\n+new\n'
	result := apply_diff_to_string(&patch, &text) or { panic(err) }
	assert result == 'one\nnew'
	marked := '--- a/f\n+++ b/f\n@@ -1,2 +1,2 @@\n one\n-old\n+new\n\\ No newline at end of file\n'
	result2 := apply_diff_to_string(&marked, &text) or { panic(err) }
	assert result2 == 'one\nnew'
}

fn test_repeated_context_uses_line_number_and_line_delta() {
	text := 'same\nsame\n'
	patch := '--- a/f\n+++ b/f\n@@ -2 +2 @@\n-same\n+other\n'
	result, offset := apply_diff_to_string_with_hunk_offset(&patch, &text) or { panic(err) }
	assert result == 'same\nother\n'
	assert offset or { -1 } == 5
}

fn test_cursor_round_trip_and_unicode_boundary() {
	patch := '@@ -1 +1 @@\n+猫abc\n'
	encoded := encode_cursor_in_patch(&patch, 3)
	assert encoded.contains('猫<|user_cursor|>abc')
	cleaned, cursor := extract_cursor_from_patch(&encoded)
	assert cleaned == patch && cursor or { -1 } == 3
	invalid := encode_cursor_in_patch(&patch, 1)
	assert invalid == patch
}

fn test_generated_diff_context_offsets_and_application() {
	old := 'a\nb\nc\nd\n'
	new := 'a\nB\nc\nd\n'
	diff := unified_diff_with_context(&old, &new, 10, 20, 1)
	assert diff == '@@ -11,3 +21,3 @@\n a\n-b\n+B\n c\n'
	patch := '--- a/f\n+++ b/f\n' + unified_diff_with_context(&old, &new, 0, 0, 1)
	assert apply_diff_to_string(&patch, &old) or { panic(err) } == new
}

fn test_empty_context_candidates_and_creation() {
	mut hunk := Hunk{}
	text := '猫a'
	assert find_context_candidates(&text, mut hunk) == [0, 3, 4]
	empty := ''
	patch := '--- /dev/null\n+++ b/f\n@@ -0,0 +1,1 @@\n+new\n'
	assert apply_diff_to_string(&patch, &empty) or { panic(err) } == 'new\n'
}

fn test_multiple_hunks_adjust_ambiguous_context_after_insertions() {
	text := 'a\nsame\nsame\n'
	patch := '--- a/f\n+++ b/f\n@@ -1 +1,2 @@\n-a\n+A\n+B\n@@ -3 +4 @@\n-same\n+last\n'
	assert apply_diff_to_string(&patch, &text) or { panic(err) } == 'A\nB\nsame\nlast\n'
	ambiguous := '--- a/f\n+++ b/f\n@@ ... @@\n-same\n+other\n'
	if _ := apply_diff_to_string(&ambiguous, &text) {
		assert false, 'ambiguous context requires a line number'
	}
}

fn test_separate_generated_hunks_and_line_classification() {
	old := 'a\nb\nc\nd\ne\nf\ng\nh\n'
	new := 'a\nB\nc\nd\ne\nf\nG\nh\n'
	diff := unified_diff_with_context(&old, &new, 0, 0, 1)
	assert diff.count('@@ -') == 2
	patch := '--- a/f\n+++ b/f\n' + diff
	assert apply_diff_to_string(&patch, &old) or { panic(err) } == new
	malformed := '---x'
	assert parse_diff_line(&malformed).kind == .deletion
	vertical := '\vpath'
	assert eat_required_whitespace(&vertical) == none
}

fn test_unicode_whitespace_in_hunk_range_tokens() {
	header := '@@ -2,1 +3,1 @@'
	parsed := parse_diff_line(&header)
	location := parsed.location or { panic('expected Unicode-separated ranges') }
	assert location.start_line_old == 1 && location.start_line_new == 2
}

fn test_hunk_header_unsigned_integer_signs_and_bounds() {
	for header in ['@@ -+1,1 +1,1 @@', '@@ -1,+1 +1,1 @@', '@@ -1,1 ++1,+1 @@',
		'@@ -+0001,+01 ++0001,+01 @@'] {
		parsed := parse_diff_line(&header)
		assert parsed.kind == .hunk_header
		location := parsed.location or { panic('expected signed unsigned ranges') }
		assert location == HunkLocation{ count_old: 1, count_new: 1 }
	}
	boundary := '@@ -+0,+0 ++4294967295,+4294967295 @@'
	parsed := parse_diff_line(&boundary)
	location := parsed.location or { panic('expected u32 boundary ranges') }
	assert location == HunkLocation{ start_line_new: 4294967294, count_new: 4294967295 }
	for number in ['', '+', '++1', '-1', '+-1', '4294967296', '+4294967296', '1_0', '1.0'] {
		for header in ['@@ -${number},1 +1,1 @@', '@@ -1,${number} +1,1 @@', '@@ -1,1 +${number},1 @@',
			'@@ -1,1 +1,${number} @@'] {
			assert parse_diff_line(&header).kind == .garbage
		}
	}
}
