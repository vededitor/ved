// vtest vflags: -ownership
module reorderpatch

const sample = 'note\ndiff --git a/f b/f\nindex abc..def\n--- a/f\n+++ b/f\n@@ -1,4 +1,4 @@ section\n one\n-old\n+new\n end\n tail\n'

fn test_parse_render_and_stats() {
	p := parse_unified_diff(&sample)
	assert p.header == 'note\n'
	assert p.hunks.len == 1
	assert p.hunks[0].filename == 'f'
	assert p.hunks[0].comment == 'section'
	assert p.stats() == DiffStats{ added: 1, removed: 1 }
	rendered := p.to_string()
	q := parse_unified_diff(&rendered)
	assert q.to_string() == rendered
}

fn test_extract_deletion_retains_independent_remainder() {
	p := parse_unified_diff(&sample)
	selected := [0]
	extracted, remaining := extract_edits(&p, &selected)
	assert extracted.stats() == DiffStats{ added: 0, removed: 1 }
	assert remaining.stats() == DiffStats{ added: 1, removed: 0 }
	assert remaining.hunks[0].old_count == 3
	assert p.stats() == DiffStats{ added: 1, removed: 1 }
	assert extracted.to_string().contains('-old')
	assert remaining.to_string().contains('+new')
}

fn test_reorder_duplicate_indexes_are_skipped() {
	p := parse_unified_diff(&sample)
	result := reorder_edits(&p, [[1], [1, 0]])
	assert result.hunks.len == 2
	assert result.hunks[0].lines.any(it.kind == .addition)
	assert result.hunks[1].lines.any(it.kind == .deletion)
	assert result.stats() == p.stats()
}

fn test_order_ranges_comments_and_duplicates() {
	spec := '// feature\n3,1-2,3\n\n9-7\n5\n'
	order := parse_order_spec(&spec)
	assert order == [[1, 2, 3], [5]]
}

fn test_locations_negative_indexes() {
	p := parse_unified_diff(&sample)
	first := locate_edited_line(&p, 0) or { panic('missing first edit') }
	assert first.source_line_number == 2
	assert first.target_line_number == 2
	last := locate_edited_line(&p, -1) or { panic('missing last edit') }
	assert last.source_line_number == 3
	assert last.target_line_number == 2
	assert locate_edited_line(&p, 2) == none
	assert locate_edited_line(&p, -3) == none
}

fn test_creation_deletion_and_header_defaults() {
	create := '--- /dev/null\n+++ b/new\n@@ -0,0 +1,1 @@\n+one\n'
	p := parse_unified_diff(&create)
	assert p.hunks[0].is_file_creation()
	assert p.to_string().contains('--- /dev/null')
	header := '@@ -8 +9 @@ title'
	filename := 'f'
	h := hunk_from_header(&header, &filename, false)
	assert h.old_count == 1 && h.new_count == 1
	assert h.comment == 'title'
}

fn test_inherited_hunk_offsets_follow_changes() {
	source := '--- a/f\n+++ b/f\n@@ -1,1 +1,2 @@\n a\n+b\n@@ -9,1 +10,2 @@\n z\n+x\n'
	mut p := parse_unified_diff(&source)
	assert p.hunks[1].is_filename_inherited
	remove_edits(mut p, [0])
	assert p.hunks.len == 1
	assert p.hunks[0].new_start == 9
	assert p.hunks[0].old_start == 9
}

fn test_normalization_retains_garbage_and_limits_context() {
	source := '--- a/f\n+++ b/f\n@@ -1,6 +1,7 @@\n a\n b\n c\n d\n+new\n e\n f\n\\ No newline at end of file\n'
	mut p := parse_unified_diff(&source)
	p.normalize_hunks(1)
	assert p.hunks[0].old_start == 4
	assert p.hunks[0].old_count == 2
	assert p.hunks[0].new_count == 3
	assert p.hunks[0].lines.last().kind == .garbage
}

fn test_rust_line_endings_preserve_lone_carriage_return() {
	text := 'a\r\nb\rc\r'
	assert source_lines(&text) == ['a', 'b\rc\r']
	crlf := 'a\r\n'
	assert source_lines(&crlf) == ['a']
}

fn test_unicode_whitespace_in_headers_and_order_spec() {
	header := '@@ -2,1 +3,1 @@ name '
	hunk := hunk_from_header(&header, &header, false)
	assert hunk.old_start == 2 && hunk.new_start == 3
	assert hunk.comment == 'name'
	assert hunk.header_string() == '@@ -2,1 +3,1 @@ name'
	spec := ' 1, 2 '
	assert parse_order_spec(&spec) == [[1, 2]]
}
