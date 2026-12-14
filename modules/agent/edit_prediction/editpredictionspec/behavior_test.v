// vtest vflags: -ownership
module editpredictionspec

import sync.arc

fn text_event(text string) MarkdownEvent {
	return MarkdownEvent{kind: .text, text: text}
}
fn heading_events(level int, title string) []MarkdownEvent {
	return [MarkdownEvent{kind: .start, tag: MarkdownTag{kind: .heading}},
		text_event(title), MarkdownEvent{kind: .end,
		end_tag: MarkdownTagEnd{kind: .heading, level: level}}]
}
fn code_events(info string, text string) []MarkdownEvent {
	return [MarkdownEvent{kind: .start,
		tag: MarkdownTag{kind: .code_block, code_fenced: true, code_info: info}},
		text_event(text), MarkdownEvent{kind: .end,
		end_tag: MarkdownTagEnd{kind: .code_block}}]
}
fn fixture_parser(_ &string) ![]MarkdownEvent {
	mut events := heading_events(1, 'Example name')
	events << heading_events(2, 'EDIT HISTORY')
	events << text_event(accepted_prediction_marker)
	events << code_events('diff', '-a\n+b\n')
	events << code_events('diff', '-b\n+c\n')
	events << heading_events(2, 'Recently Opened Files')
	events << code_events('', 'src/one.v\t12\nsrc/two.v\n')
	events << heading_events(2, 'Cursor Position')
	events << code_events('  src/main.v  ', 'a<|user_cursor|>b\n')
	events << heading_events(2, 'Expected Patch')
	events << code_events('diff', '-a\n+b\n')
	events << code_events('diff', '-a\n+c\n')
	events << heading_events(2, 'Rejected Patch')
	events << code_events('diff', '-a\n+d\n')
	events << heading_events(2, 'Reasoning')
	events << text_event('ignored by upstream parser')
	return events.clone()
}

fn test_filename_and_path_list_unsigned_positions() {
	mut spec := new_spec()
	spec.name = 'é a:b~c^d?e*f[g\\h@i{j/k<l>m|n"o'
	assert spec.filename() == 'é-a-b-c-d-e-f-g-h-i-j-k-l-m-n-o'
	text := '\u2003one.v\t+12\u2003\n two.v\t-1\nthree.v\t18446744073709551616\nlast\tbad\n\n'
	paths := parse_path_list(&text)
	assert paths.len == 4
	assert *paths[0].path.get() == 'one.v'
	assert paths[0].cursor_position or { 0 } == 12
	assert paths[1].cursor_position == none
	assert paths[2].cursor_position == none
	assert *paths[3].path.get() == 'last'
}

fn test_markdown_sections_and_empty_history() {
	mut spec := new_spec()
	spec.name = 'An example'
	spec.repository_url = 'https://example.test/repo'
	spec.revision = 'abc'
	spec.cursor_path = arc.new('src/main.v'.to_owned())
	spec.cursor_position = 'a<|user_cursor|>b'
	spec.reasoning = 'Because'
	spec.uncommitted_diff = '-old\n+new'
	spec.expected_patches = ['+fixed'.to_owned()]
	spec.rejected_patch = '+wrong'
	spec.uncommitted_diff_contains_edit_history = true
	text := spec.to_markdown()
	assert text.starts_with('+++\nrepository_url = "https://example.test/repo"\nrevision = "abc"\n')
	assert text.contains('uncommitted_diff_requires_edit_history_rollback = true')
	assert text.contains('## Reasoning\n\nBecause\n\n')
	assert text.contains('## Edit History\n\n(No edit history)\n\n')
	assert text.contains('```src/main.v\na<|user_cursor|>b\n```')
	assert text.ends_with('## Rejected Patch\n\n```diff\n+wrong\n```\n\n')
}

fn test_front_matter_unicode_escaping_defaults_and_invalid_types() {
	tags := ['one'.to_owned(), 'two'.to_owned()]
	url := 'https://a.test/é"\\'
	rev := 'r\n2'
	view := FrontMatterView{&url, &rev, &tags, true}
	text := encode_front_matter(&view)
	parsed := decode_front_matter(&text) or { panic(err) }
	assert parsed.repository_url == url
	assert parsed.revision == rev
	assert parsed.tags == tags
	assert parsed.uncommitted_diff_requires_edit_history_rollback
	invalid := 'repository_url = 2\nrevision = "r"'
	if _ := decode_front_matter(&invalid) { assert false }
}

fn test_parse_events_and_front_matter_without_synthesizing_reasoning() {
	input := '+++\nrepository_url = "repo"\nrevision = "rev"\ntags = ["a"]\n+++\n\n# body'
	spec := from_markdown(&input, &MarkdownBackend{parse: fixture_parser}) or { panic(err) }
	assert spec.name == 'Example name'
	assert spec.repository_url == 'repo'
	assert spec.tags == ['a']
	assert spec.edit_history == '// User accepted prediction:\n-a\n+b\n-b\n+c\n'
	assert *spec.cursor_path.get() == 'src/main.v'
	assert spec.expected_patches.len == 2
	assert spec.recently_opened_files[0].cursor_position or { 0 } == 12
	assert spec.rejected_patch or { '' } == '-a\n+d\n'
	assert spec.reasoning == none
}

fn bad_heading(_ &string) ![]MarkdownEvent { return heading_events(5, 'unsupported') }
fn bad_indent(_ &string) ![]MarkdownEvent {
	return [MarkdownEvent{kind: .start, tag: MarkdownTag{kind: .code_block}}]
}
fn no_cursor(_ &string) ![]MarkdownEvent { return []MarkdownEvent{} }
fn test_parser_failure_contracts() {
	input := ''.to_owned()
	if _ := from_markdown(&input, &MarkdownBackend{}) { assert false } else { assert err.msg().contains('pulldown-cmark') }
	if _ := from_markdown(&input, &MarkdownBackend{parse: bad_heading}) { assert false } else { assert err.msg().contains('h5') }
	if _ := from_markdown(&input, &MarkdownBackend{parse: bad_indent}) { assert false } else { assert err.msg() == 'Unexpected indented codeblock' }
	if _ := from_markdown(&input, &MarkdownBackend{parse: no_cursor}) { assert false } else { assert err.msg() == 'Missing cursor position codeblock' }
}

fn test_inline_cursor_has_priority_and_byte_offsets() {
	mut spec := new_spec()
	spec.cursor_position = 'é<|user_cursor|>中\n//^[CURSOR_POSITION]'
	excerpt, offset := spec.cursor_excerpt() or { panic(err) }
	assert excerpt == 'é中\n//^[CURSOR_POSITION]'
	assert offset == 2
}

fn test_caret_and_less_than_cursor_lines_and_trailing_newlines() {
	mut spec := new_spec()
	spec.cursor_position = 'one\néabc\n// ^[CURSOR_POSITION]\ntail\n\n'
	excerpt, offset := spec.cursor_excerpt() or { panic(err) }
	assert excerpt == 'one\néabc\ntail'
	assert offset == 7
	spec.cursor_position = 'abcdef\n  // <[CURSOR_POSITION]'
	other, less := spec.cursor_excerpt() or { panic(err) }
	assert other == 'abcdef'
	assert less == 2
	spec.cursor_position = 'abc\n// [CURSOR_POSITION]'
	if _, _ := spec.cursor_excerpt() { assert false }
}

fn test_cursor_formatter_and_shared_path_clones() {
	mut spec := new_spec()
	text := 'é中z'
	prefix := '//'
	spec.set_cursor_excerpt(&text, 5, &prefix)
	excerpt, cursor := spec.cursor_excerpt() or { panic(err) }
	assert excerpt == text
	assert cursor == 5
	shared := spec.cursor_path.clone()
	assert arc.ptr_eq(&shared, &spec.cursor_path)
	assert shared.strong_count() == 2
}

fn test_expected_patch_cursor_roundtrip() {
	mut spec := new_spec()
	patch := '--- a/a\n+++ b/a\n@@ -1 +1 @@\n-old\n+new\n'
	spec.set_expected_patches_with_cursor_positions([PatchCursor{patch.clone(), 2}])
	assert spec.expected_patches[0].contains(inline_cursor_marker)
	decoded := spec.expected_patches_with_cursor_positions()
	assert decoded[0].patch == patch
	assert decoded[0].cursor_offset or { -1 } == 2
}
