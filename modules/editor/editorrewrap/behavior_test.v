// vtest vflags: -ownership
module editorrewrap

struct FixtureHost {
	text string
	selected []Selection
	settings LanguageSettings = LanguageSettings{allow_rewrap: .anywhere}
	scope ?LanguageScope
	indents map[u32]IndentSize
	patterns map[string]RegexMatch
	expected_word_diff ?u64
mut:
	edits []AnchoredEdit
	errors []string
	transactions int
}
fn (h &FixtureHost) snapshot_text() string { return h.text.clone() }
fn (h &FixtureHost) selections() []Selection { return h.selected.clone() }
fn (h &FixtureHost) language_settings_at(_ Point) LanguageSettings { return h.settings }
fn (h &FixtureHost) language_scope_at(_ Point) ?LanguageScope { if scope := h.scope { return scope.clone() }; return none }
fn (h &FixtureHost) indent_size_for_line(row u32) IndentSize { return h.indents[row] or { IndentSize{} } }
fn (h &FixtureHost) regex_find(pattern &string, _ &string) ?RegexMatch { return h.patterns[*pattern] or { return none } }
fn (h &FixtureHost) text_diff(before &string, after &string, options DiffOptions) []RelativeEdit {
	if expected := h.expected_word_diff { assert options.max_word_diff_len == expected && options.max_word_diff_line_count == expected }
	if *before == *after { return []RelativeEdit{} }
	return [RelativeEdit{0, before.len, after.clone()}]
}
fn (_ &FixtureHost) anchor_after(offset int) Anchor { return Anchor{offset: offset} }
fn (mut h FixtureHost) apply_edits(edits []AnchoredEdit) { h.edits = edits; h.transactions++ }
fn (mut h FixtureHost) log_error(message string) { h.errors << message }

fn token_strings(text &string) ([]string, []int, []WordBreakKind) {
	mut tokenizer := new_tokenizer(text)
	mut values := []string{}
	mut lengths := []int{}
	mut kinds := []WordBreakKind{}
	for { token := tokenizer.next() or { break }; values << token.token.clone(); lengths << token.grapheme_len; kinds << token.kind }
	return values, lengths, kinds
}

fn test_tab_width_uses_scalar_characters_and_start_column() {
	a := 'abc\tab'
	b := 'x\t'
	c := '👨\u200d👩'
	assert char_len_with_expanded_tabs(0, &a, 4) == 6
	assert char_len_with_expanded_tabs(7, &b, 8) == 9
	assert char_len_with_expanded_tabs(0, &c, 4) == 3
}

fn test_word_runs_cjk_punctuation_and_nonbreaking_spaces() {
	text := '原理，进而 hello, world'
	values, lengths, _ := token_strings(&text)
	assert values == ['原', '理，', '进', '而', ' ', 'hello,', ' ', 'world']
	assert lengths == [1, 2, 1, 1, 1, 6, 1, 5]
	for ch in [rune(0xa0), 0x2007, 0x202f] {
		input := 'a${ch}b${ch}c'
		tokens, counts, kinds := token_strings(&input)
		assert tokens == [input.clone()]
		assert counts == [5] && kinds == [WordBreakKind.word]
	}
}

fn test_extended_graphemes_and_unicode_17_script_assignments() {
	text := 'a\u0301 👨\u200d👩\u200d👧\u200d👦 🇺🇳'
	values, counts, _ := token_strings(&text)
	assert values.len == 5
	assert counts == [1, 1, 1, 1, 1]
	assert is_char_ideographic(rune(0x18d1e))
	assert is_char_ideographic(rune(0x18d80))
	assert is_char_ideographic(rune(0x33479))
	assert is_char_ideographic(rune(0xa48c))
	assert !is_char_ideographic(rune(0xa48d))
	assert !is_char_ideographic(`あ`)
	assert !is_char_ideographic(`한`)
}

fn test_wrap_preserves_long_words_and_cjk_punctuation() {
	assert wrap_with_prefix('# ', '# ', 'abcdefg', 4, 4, false) == '# abcdefg'
	assert wrap_with_prefix('', '', '\thello world', 8, 4, false) == 'hello\nworld'
	assert wrap_with_prefix('// ', '// ', 'xx \nyy zz aa bb cc', 12, 4, false) == '// xx yy zz\n// aa bb cc'
	assert wrap_with_prefix('', '', '这是什么 \n 钢笔', 3, 4, false) == '这是什\n么 钢\n笔'
	assert wrap_with_prefix('', '', 'foo\u2009bar', 80, 4, false) == 'foo\u2009bar'
}

fn test_preserved_whitespace_newlines_and_hanging_prefix() {
	assert wrap_with_prefix('', '', 'a  b\nc', 20, 4, true) == 'a  b\nc'
	assert wrap_with_prefix('', '', 'a  \n b', 20, 4, false) == 'a b'
	assert wrap_with_prefix('- ', '  ', 'one two three', 9, 4, false) == '- one two\n  three'
	assert wrap_with_prefix('', '', 'a\u00a0b\u00a0c', 2, 4, false) == 'a\u00a0b\u00a0c'
}

fn test_read_only_and_single_line_return_before_snapshot_or_edits() {
	mut host := FixtureHost{text: 'one two', selected: [Selection{}]}
	Editor{read_only: true}.rewrap(RewrapOptions{}, mut host)
	Editor{single_line: true}.rewrap(RewrapOptions{}, mut host)
	assert host.transactions == 0
}

fn test_empty_selection_expands_paragraph_and_emits_anchored_diff() {
	mut host := FixtureHost{text: 'one two\nthree four\n\nlast', selected: [Selection{start: Point{0, 1}, end: Point{0, 1}}], expected_word_diff: max_u64}
	Editor{}.rewrap(RewrapOptions{line_length: 9}, mut host)
	assert host.transactions == 1
	assert host.edits.len == 1
	assert host.edits[0].start.offset == 0
	assert host.edits[0].end.offset == 18
	assert host.edits[0].text == 'one two\nthree\nfour'
}

fn test_comment_scope_language_gate_and_override_diff_policy() {
	scope := LanguageScope{line_comment_prefixes: ['// '.to_owned()]}
	mut host := FixtureHost{text: '// one two three', selected: [Selection{}], scope: scope,
		settings: LanguageSettings{allow_rewrap: .in_comments}, expected_word_diff: 0}
	Editor{}.rewrap(RewrapOptions{line_length: 10, override_language_settings: true}, mut host)
	assert host.edits[0].text == '// one two\n// three'
	mut restricted := FixtureHost{text: 'one two three', selected: [Selection{}], settings: LanguageSettings{allow_rewrap: .in_comments}}
	Editor{}.rewrap(RewrapOptions{line_length: 4}, mut restricted)
	assert restricted.edits.len == 0
	assert restricted.transactions == 1
	Editor{hard_wrap: 4}.rewrap(RewrapOptions{}, mut restricted)
	assert restricted.edits.len == 1
}

fn test_regex_first_noninitial_match_stops_find_map() {
	scope := LanguageScope{rewrap_prefixes: ['first'.to_owned(), 'second'.to_owned()]}
	host := FixtureHost{text: '- item', scope: scope.clone(), patterns: {'first': RegexMatch{2, 4}, 'second': RegexMatch{0, 2}}}
	buffer := snapshot(host.snapshot_text())
	optional := ?LanguageScope(scope)
	format := row_format(0, &optional, &buffer, &host)
	assert format.rewrap == none
}

fn test_block_comment_delimiters_and_indent_are_reassembled() {
	config := BlockCommentConfig{start: '/*', end: '*/', prefix: '* ', tab_size: 1}
	format := RowFormat{comment: CommentFormat{kind: .block_start, config: config}}
	indent, prefix, inside := line_prefix(&format)
	assert inside && indent.len == 1 && prefix == ' * '
	text := '/* one two three */'
	stripped := strip_prefixes(&text, &format, indent, &prefix) or { panic(err) }
	assert stripped.lines == ['one two three']
	assert stripped.first_delimiter or { '' } == '/*'
	assert stripped.last_delimiter or { '' } == '*/'
	assert stripped.first_indent or { 'invalid' } == ''
}

fn test_range_partitioning_respects_blank_lines_and_comment_indentation() {
	scope := LanguageScope{line_comment_prefixes: ['// '.to_owned()]}
	host := FixtureHost{text: '// one two\n  // three four\n\n// five six', scope: scope,
		indents: {u32(1): IndentSize{len: 2}}}
	buffer := snapshot(host.snapshot_text())
	ranges := selection_ranges(Selection{end: Point{3, 11}}, &buffer, &host)
	assert ranges.len == 3
	assert ranges[0].start_row == 0 && ranges[0].end_row == 0
	assert ranges[1].format.indent.len == 2
	assert ranges[2].start_row == 3
}

fn test_missing_comment_prefix_aborts_whole_range_and_logs() {
	format := RowFormat{comment: CommentFormat{kind: .block_line, prefix: '* '}}
	text := '* first\nnot prefixed'
	prefix := '* '
	if _ := strip_prefixes(&text, &format, IndentSize{}, &prefix) { assert false }
}
