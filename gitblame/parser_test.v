module gitblame
import json2

struct GoldenEntry implements IClone {
	sha string
	range RowRange
	original_line_number u32
	author ?string
	author_mail ?string
	author_time ?i64
	author_tz ?string
	committer_name ?string
	committer_email ?string
	committer_time ?i64
	committer_tz ?string
	summary ?string
	previous ?string
	filename string
	boundary bool
}
fn parse_output(output &string) ![]BlameEntry {
	mut parser := new_parser()
	lines := output.split('\n')
	for i, line in lines {
		if i + 1 == lines.len && line == '' { break }
		parser.push_line(&line)!
	}
	return parser.entries
}
fn assert_golden(output &string, expected &string) {
	actual := parse_output(output) or { panic(err) }
	want := json2.decode[[]GoldenEntry](*expected) or { panic(err) }
	assert actual.len == want.len
	for i, entry in actual {
		expected_entry := &want[i]
		assert entry.sha.str() == expected_entry.sha
		assert entry.range == expected_entry.range
		assert entry.original_line_number == expected_entry.original_line_number
		assert entry.author == expected_entry.author
		assert entry.author_mail == expected_entry.author_mail
		assert entry.author_time == expected_entry.author_time
		assert entry.author_tz == expected_entry.author_tz
		assert entry.committer_name == expected_entry.committer_name
		assert entry.committer_email == expected_entry.committer_email
		assert entry.committer_time == expected_entry.committer_time
		assert entry.committer_tz == expected_entry.committer_tz
		assert entry.summary == expected_entry.summary
		if previous := expected_entry.previous { assert entry.previous.present && entry.previous.text == previous }
		else { assert !entry.previous.present }
		assert entry.filename == expected_entry.filename
		assert entry.boundary == expected_entry.boundary
	}
}
fn test_upstream_simple_golden() {
	output := $embed_file('fixtures/blame_incremental_simple.txt').to_string()
	expected := $embed_file('fixtures/blame_incremental_simple.json').to_string()
	assert_golden(&output, &expected)
}
fn test_upstream_complex_golden() {
	output := $embed_file('fixtures/blame_incremental_complex.txt').to_string()
	expected := $embed_file('fixtures/blame_incremental_complex.json').to_string()
	assert_golden(&output, &expected)
}
fn test_upstream_uncommitted_and_inherited_boundary_golden() {
	output := $embed_file('fixtures/blame_incremental_not_committed.txt').to_string()
	expected := $embed_file('fixtures/blame_incremental_not_committed.json').to_string()
	assert_golden(&output, &expected)
	entries := parse_output(&output) or { panic(err) }
	assert entries.len == 7
	for i, entry in entries { assert entry.boundary == (i >= 4) }
}
fn test_quoted_paths_and_borrowed_previous() {
	output := '6ad46b5257ba16d12c5ca9f0d4900320959df7f4 2 2 1\nprevious 486c2409237a2c627230589e567024a96751d475 "\\303\\274rlich \\"file\\".txt"\nfilename "\\303\\274rlich \\"file\\".txt"\n'
	entries := parse_output(&output) or { panic(err) }
	assert entries.len == 1 && entries[0].filename == 'ürlich "file".txt'
	previous := entries[0].previous_sha_and_filename() or { panic('previous') }
	assert *previous.filename == 'ürlich "file".txt'
	assert previous.sha.str() == '486c2409237a2c627230589e567024a96751d475'
	assert entries[0].previous.present
}
fn test_path_escape_rules_and_lossy_utf8() {
	inputs := ['plain file.txt', r'"a\\b\"c\td"', r'"\1\12\123"', r'"\777"', r'"\303\274"', r'"\342\202"', r'"\377\376"', r'"x\"']
	want := ['plain file.txt', 'a\\b"c\td', '\x01\nS', '?7', 'ü', '�', '��', 'x']
	for i, input in inputs { assert unquote_git_path(&input) == want[i] }
}
fn test_oid_and_integer_parse_boundaries() {
	short := 'AbC'
	assert parse_oid(&short) or { panic(err) } == Oid{bytes: [u8(0xab), 0xc0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]!}
	sha256 := 'a'.repeat(64)
	assert (parse_oid(&sha256) or { panic(err) }).format == .sha256
	bad := ['','0'.repeat(41),'g']
	for value in bad { if _ := parse_oid(&value) { assert false } }
	header := 'abc\u2003+2\u00a00 1 extra'
	entry := new_from_blame_line(&header) or { panic(err) }
	assert entry.original_line_number == 2 && entry.range == RowRange{0, 1}
	bad_lines := ['', 'abc', 'abc 1', 'abc 1 2', 'abc 4294967296 1 1']
	errors := ['parsing sha','parsing original line number','parsing final line number','parsing line count','parsing original line number']
	for i, value in bad_lines { new_from_blame_line(&value) or { assert err.msg() == errors[i]; continue }; assert false }
}
fn test_uncommitted_metadata_ignored_and_unfinished_entry_not_emitted() {
	output := '0 1 1 1\nauthor-time nonsense\nfilename f\na 1 2 1\nauthor person\nfilename f\na 2 3 1\n'
	entries := parse_output(&output) or { panic(err) }
	assert entries.len == 1 && entries[0].author or { '' } == 'person'
	mut parser := new_parser()
	parser.push_current_entry()
	assert parser.entries.len == 0
	header := 'a 1 1 1'
	parser.push_line(&header) or { panic(err) }
	bad_time := 'author-time -9223372036854775809'
	parser.push_line(&bad_time) or { assert err.msg().contains('fit'); return }
	assert false
}
