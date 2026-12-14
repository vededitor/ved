// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module markdownparser

struct FixtureHost {
	parses map[string]RawParse
	frontmatter map[string]RawParse
	found_links map[string][]SourceRange
	html map[int]ParsedHtmlBlock
	slugs map[string]string
}

fn (host &FixtureHost) parse(text &string, options ParserOptions) !RawParse {
	assert options.tables && options.footnotes && options.strikethrough && options.tasklists
	assert options.smart_punctuation && options.heading_attributes
	assert options.pluses_delimited_metadata_blocks && options.old_footnotes && options.gfm
	assert options.superscript && options.subscript
	if options.yaml_style_metadata_blocks {
		if parsed := host.frontmatter[*text] { return parsed.clone() }
	} else {
		if parsed := host.parses[*text] { return parsed.clone() }
	}
	return error('unexpected parser input in fixture')
}

fn (host &FixtureHost) links(text &string) ![]SourceRange {
	if links := host.found_links[*text] { return links.clone() }
	return []SourceRange{}
}

fn (host &FixtureHost) parse_html_block(_ &string, range SourceRange) !HtmlParseResult {
	if block := host.html[range.start] { return HtmlParseResult{block: block.clone()} }
	return HtmlParseResult{}
}

fn (host &FixtureHost) heading_slug(text &string) !string {
	if slug := host.slugs[*text] { return slug.clone() }
	return error('unexpected heading text in fixture')
}

struct RangeCase {
	text string
	range SourceRange
}

fn test_code_ranges_and_fences() {
	cases := [
		RangeCase{'', SourceRange{}},
		RangeCase{'plain', SourceRange{end: 5}},
		RangeCase{'`` café ``', SourceRange{start: 2, end: 9}},
		RangeCase{'`missing', SourceRange{end: 8}},
		RangeCase{'``bad`', SourceRange{end: 6}},
	]
	for index in 0 .. cases.len {
		entry := &cases[index]
		assert extract_code_content_range(&entry.text) == entry.range
	}
	blocks := [
		RangeCase{'```rust\nx\n```\n', SourceRange{start: 8, end: 10}},
		RangeCase{'~~~~ lang\r\nx\r\n   ~~~~~ \t\r\n', SourceRange{start: 11, end: 14}},
		RangeCase{'```\nx\n    ```', SourceRange{start: 4, end: 13}},
		RangeCase{'```\nx\n~~~', SourceRange{start: 4, end: 9}},
		RangeCase{'~~not a fence', SourceRange{end: 13}},
	]
	for index in 0 .. blocks.len {
		entry := &blocks[index]
		assert extract_code_block_content_range(&entry.text) == entry.range
	}
}

fn test_metadata_unicode_and_frontmatter_boundaries() {
	source := 'title: café \r\ncount:\t2\n'
	rows := parse_metadata_table_rows(&source, SourceRange{end: source.len}) or { panic('rows expected') }
	assert rows.len == 2
	assert source[rows[0].key.start..rows[0].key.end] == 'title'
	assert source[rows[0].value.start..rows[0].value.end] == 'café'
	assert source[rows[1].value.start..rows[1].value.end] == '2'
	for invalid in [' nested: value\n', 'key:\n', ': value\n', 'key: value\n\n'] {
		assert parse_metadata_table_rows(&invalid, SourceRange{end: invalid.len}) == none
	}
	front := '--- \t\r\nkey: value\r\n...  \r\n'
	text := front + '# Body\n'
	candidate := yaml_frontmatter_candidate(&text) or { panic('candidate expected') }
	assert candidate == SourceRange{end: front.len}
	for invalid in ['----\nkey: value\n---\n', '---\n\n---\n', '---\nkey: value\n---suffix\n'] {
		assert yaml_frontmatter_candidate(&invalid) == none
	}
	for html in ['<br>', '<BR/>', ' <br class="a" /> ', '< br >'] { assert is_br_tag(&html) }
	for html in ['<break>', '<bravo>', 'br', '<br/ extra>'] { assert !is_br_tag(&html) }
}

fn test_root_event_balancing_and_zero_length_rule() {
	mut state := ParseState{}
	state.push_event(SourceRange{start: 0, end: 3}, MarkdownEvent{kind: .rule})
	state.push_event(SourceRange{start: 4, end: 8}, MarkdownEvent{kind: .start, tag: MarkdownTag{kind: .paragraph}})
	state.push_event(SourceRange{start: 5, end: 6}, MarkdownEvent{kind: .rule})
	state.push_event(SourceRange{start: 4, end: 8}, MarkdownEvent{kind: .end, end_tag: MarkdownTagEnd{kind: .paragraph}})
	state.push_event(SourceRange{start: 8, end: 8}, MarkdownEvent{kind: .rule})
	assert state.root_block_starts == [0, 4]
	assert state.events.len == 9
	assert state.events[0].event.kind == .root_start
	assert state.events[2].event.root_index == 0
	assert state.events[7].event.root_index == 1
	assert state.events[8].event.kind == .rule
}

fn test_autolinks_cross_decoded_text_and_removed_inline_html() ! {
	source := 'go https://exa<b>mple.com now'
	merged := 'go https://example.com now'
	parsed := RawParse{events: [
		RawSpannedEvent{range: SourceRange{end: source.len}, kind: .start, tag: RawTag{kind: .paragraph}},
		RawSpannedEvent{range: SourceRange{end: 14}, kind: .text, text: 'go https://exa'},
		RawSpannedEvent{range: SourceRange{start: 14, end: 17}, kind: .inline_html, text: '<b>'},
		RawSpannedEvent{range: SourceRange{start: 17, end: source.len}, kind: .text, text: 'mple.com now'},
		RawSpannedEvent{range: SourceRange{end: source.len}, kind: .end, end_tag: MarkdownTagEnd{kind: .paragraph}},
	]}
	fixture := FixtureHost{
		parses: {source.clone(): parsed}
		found_links: {merged.clone(): [SourceRange{start: 3, end: 22}]}
	}
	host := fixture
	result := parse_markdown_with_options(&source, true, false, false, &host)!
	assert result.events.len == 11
	assert result.events[3].event.kind == .start
	assert result.events[3].range == SourceRange{start: 3, end: 25}
	assert result.events[3].event.tag.dest_url.copy_text() == 'https://example.com'
	assert result.events[5].event.kind == .substituted_text
	assert result.events[5].event.text == ''
	assert result.events[5].range == SourceRange{start: 14, end: 17}
	assert result.events[8].range == SourceRange{start: 25, end: source.len}
	assert result.root_block_starts == [0]
}

fn test_table_code_and_shared_code_language() ! {
	table := r'| `a\|b` |'
	code := '```rust\nx\n```\n'
	host := FixtureHost{parses: {
		table.clone(): RawParse{events: [
			RawSpannedEvent{range: SourceRange{end: table.len}, kind: .start, tag: RawTag{kind: .table}},
			RawSpannedEvent{range: SourceRange{start: 2, end: 8}, kind: .code, text: 'a|b'},
			RawSpannedEvent{range: SourceRange{end: table.len}, kind: .end, end_tag: MarkdownTagEnd{kind: .table}},
		]}
		code.clone(): RawParse{events: [
			RawSpannedEvent{range: SourceRange{end: code.len}, kind: .start, tag: RawTag{kind: .code_block, code_fenced: true, code_info: 'rust'}},
			RawSpannedEvent{range: SourceRange{start: 8, end: 10}, kind: .text, text: 'x\n'},
			RawSpannedEvent{range: SourceRange{end: code.len}, kind: .end, end_tag: MarkdownTagEnd{kind: .code_block}},
		]}
	}}
	table_result := parse_markdown_with_options(&table, false, false, false, &host)!
	assert table_result.events[2].event.kind == .substituted_code
	assert table_result.events[2].event.text == 'a|b'
	assert table_result.events[2].range == SourceRange{start: 3, end: 7}
	code_result := parse_markdown_with_options(&code, false, false, false, &host)!
	tag := &code_result.events[1].event.tag
	assert tag.code_kind == .fenced_lang
	assert tag.code_metadata.content_range == SourceRange{start: 8, end: 10}
	assert tag.code_metadata.line_count == 1
	assert tag.code_metadata.is_fenced_closed
	assert tag.code_language.copy_text() == 'rust'
	assert tag.code_language.strong_count() == 2
}

fn test_frontmatter_restarts_body_parser_and_sorts_reference_spans() ! {
	front := '---\nkey: value\n---\n'
	body := 'Body\n[x]: /x\n[y]: /y\n'
	source := front + body
	first := body.index('[x]') or { panic('x') }
	second := body.index('[y]') or { panic('y') }
	host := FixtureHost{
		frontmatter: {front.clone(): RawParse{events: [
			RawSpannedEvent{range: SourceRange{end: front.len}, kind: .start, tag: RawTag{kind: .metadata_block, metadata_kind: .yaml_style}},
			RawSpannedEvent{range: SourceRange{start: 4, end: 15}, kind: .text, text: 'key: value\n'},
			RawSpannedEvent{range: SourceRange{end: front.len}, kind: .end, end_tag: MarkdownTagEnd{kind: .metadata_block, metadata_kind: .yaml_style}},
		]}}
		parses: {body.clone(): RawParse{
			events: [
				RawSpannedEvent{range: SourceRange{end: 4}, kind: .start, tag: RawTag{kind: .paragraph}},
				RawSpannedEvent{range: SourceRange{end: 4}, kind: .text, text: 'Body'},
				RawSpannedEvent{range: SourceRange{end: 4}, kind: .end, end_tag: MarkdownTagEnd{kind: .paragraph}},
			]
			reference_definitions: [SourceRange{start: second, end: second + 7}, SourceRange{start: first, end: first + 7}]
		}}
	}
	result := parse_markdown_with_options(&source, false, false, true, &host)!
	assert result.root_block_starts == [0, front.len]
	assert result.metadata_blocks.len == 1
	block := result.metadata_blocks[0] or { panic('missing metadata') }
	assert block.content_range == SourceRange{start: 4, end: 15}
	rows := block.rows or { panic('missing table rows') }
	assert rows.len == 1
	assert source[rows[0].value.start..rows[0].value.end] == 'value'
	assert result.link_definition_spans[0].start == front.len + first
	assert result.link_definition_spans[1].start == front.len + second
}

fn heading_events(text string, offset int) []SpannedEvent {
	return [
		SpannedEvent{range: SourceRange{start: offset, end: offset}, event: MarkdownEvent{kind: .start, tag: MarkdownTag{kind: .heading}}},
		SpannedEvent{range: SourceRange{start: offset, end: offset}, event: MarkdownEvent{kind: .substituted_text, text: text}},
		SpannedEvent{range: SourceRange{start: offset, end: offset}, event: MarkdownEvent{kind: .end, end_tag: MarkdownTagEnd{kind: .heading}}},
	]
}

fn test_heading_collision_limit_and_first_footnote_text() ! {
	mut events := []SpannedEvent{}
	mut slug_map := map[string]string{}
	for index in 0 .. 128 {
		label := if index == 0 { 'a' } else { 'a-${index}' }
		slug_map[label] = label.clone()
		events << heading_events(label.clone(), index)
	}
	events << heading_events('a', 200)
	host := FixtureHost{slugs: slug_map}
	source := ''
	slugs := build_heading_slugs(&source, &events, &host)!
	assert slugs.len == 128
	assert slugs['a'] == 0
	assert slugs['a-127'] == 127
	footnote_events := [
		SpannedEvent{event: MarkdownEvent{kind: .start, tag: MarkdownTag{kind: .footnote_definition, label: shared_text('id')}}},
		SpannedEvent{range: SourceRange{start: 2, end: 3}, event: MarkdownEvent{kind: .substituted_text, text: 'x'}},
		SpannedEvent{range: SourceRange{start: 5, end: 6}, event: MarkdownEvent{kind: .text}},
		SpannedEvent{range: SourceRange{start: 8, end: 9}, event: MarkdownEvent{kind: .text}},
	]
	definitions := build_footnote_definitions(&footnote_events)
	assert definitions['id'] == 5
}

fn test_links_only_and_missing_dependencies_are_explicit() ! {
	source := 'x https://vlang.io y'
	host := FixtureHost{found_links: {source.clone(): [SourceRange{start: 2, end: 18}]}}
	events := parse_links_only(&source, &host)!
	assert events.len == 5
	assert events[0].range == SourceRange{end: 2}
	assert events[1].event.tag.dest_url.copy_text() == 'https://vlang.io'
	assert events[4].range == SourceRange{start: 18, end: source.len}
	missing := MissingParserHost{}
	if _ := parse_markdown_with_options(&source, false, false, false, &missing) {
		assert false
	} else { assert err.msg().contains('pulldown-cmark') }
}

fn retain_shared_text() SharedText {
	original := shared_text('independent lifetime'.to_owned())
	retained := original.clone()
	assert original.strong_count() == 2
	return retained
}

fn test_shared_text_survives_cloning_and_owner_drop() {
	retained := retain_shared_text()
	assert retained.copy_text() == 'independent lifetime'
	assert retained.strong_count() == 1
	view := retained.borrow() or { panic('owned text has a view') }
	assert *view == 'independent lifetime'
	empty := SharedText{}
	empty_clone := empty.clone()
	assert empty_clone.copy_text() == ''
	assert empty.borrow() == none
}

fn test_fenced_source_uses_native_range_and_shared_path() ! {
	source := '```rust src/main.rs#L10:5-L20\nx\n```\n'
	host := FixtureHost{parses: {source.clone(): RawParse{events: [
		RawSpannedEvent{range: SourceRange{end: source.len}, kind: .start, tag: RawTag{
			kind: .code_block
			code_fenced: true
			code_info: 'rust src/main.rs#L10:5-L20'
		}},
		RawSpannedEvent{range: SourceRange{end: source.len}, kind: .end, end_tag: MarkdownTagEnd{kind: .code_block}},
	]}}}
	result := parse_markdown_with_options(&source, false, false, false, &host)!
	tag := &result.events[1].event.tag
	assert tag.code_kind == .fenced_src
	assert result.language_names.len == 0
	assert 'src/main.rs' in result.language_paths
	assert result.language_paths['src/main.rs'].strong_count() == 2
	path := tag.code_path or { panic('missing path') }
	assert path.path.copy_text() == 'src/main.rs'
	lines := path.range or { panic('missing source range') }
	assert lines.start.str() == 'L10:5'
	assert lines.end.str() == 'L20'
}
