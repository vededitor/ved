// vtest vflags: -ownership
module utilmarkdown

fn test_heading_slugs_keep_unicode_and_internal_spaces() {
	cases := {
		'Hello World':              'hello-world'
		'Hello  World':             'hello--world'
		'Hello-World':              'hello-world'
		'Some **bold** text':       'some-bold-text'
		"Let's try with Ü":         'lets-try-with-ü'
		'heading with 123 numbers': 'heading-with-123-numbers'
		'What about (parens)?':     'what-about-parens'
		'  leading spaces  ':       'leading-spaces'
		'\u2003日本語_²\u2003':     '日本語_²'
		'a\tb':                     'ab'
		'İ\u0345':                  'i\u0345'
	}
	for input, expected in cases {
		assert generate_heading_slug(&input) == expected
		assert input.len >= 0
	}
}

fn test_local_url_fragments_and_schemes() {
	url := './file.md#heading'.to_owned()
	parts := split_local_url_fragment(&url)
	assert parts.path() == './file.md'
	assert parts.fragment() or { '' } == 'heading'
	assert url == './file.md#heading'
	for absolute in ['https://example.com#frag', 'mailto:user@example.com', 'a+b-c.d:thing#f'] {
		result := split_local_url_fragment(&absolute)
		assert result.path() == absolute
		assert result.fragment() == none
	}
	for relative in ['', '#', './file.md'] {
		result := split_local_url_fragment(&relative)
		assert result.fragment() == none
	}
	not_scheme := '123:not-a-scheme#frag'
	result := split_local_url_fragment(&not_scheme)
	assert result.path() == '123:not-a-scheme'
	assert result.fragment() or { '' } == 'frag'
	for invalid in ['1a:', ':', 'ab/c:', 'ä:'] {
		assert !has_uri_scheme(&invalid)
	}
}

fn test_source_positions_ranges_invalid_columns_and_overflow() {
	cases := {
		'9,16':         SourcePosition{8, 15}
		'33,33':        SourcePosition{32, 32}
		'L42':          SourcePosition{41, 0}
		'L42:7':        SourcePosition{41, 6}
		'L3C5':         SourcePosition{2, 4}
		'L3C5-L8C10':   SourcePosition{2, 4}
		'L10-L20':      SourcePosition{9, 0}
		'+4:+2':        SourcePosition{3, 1}
		'5,0':          SourcePosition{4, 0}
		'5,invalid':    SourcePosition{4, 0}
		'5,4294967296': SourcePosition{4, 0}
		'4294967295':   SourcePosition{4294967294, 0}
	}
	for input, expected in cases {
		assert source_position_from_fragment(&input) or { panic(input) } == expected
	}
	for input in ['heading', '0,0', '-1', '', 'L', '+', '4294967296', '1 2', 'LL3'] {
		assert source_position_from_fragment(&input) == none
	}
}

fn test_markdown_escapes_and_owned_wrapper_clones() {
	text := '<a>[x](url) & ! ] ( ) ; \\`*_#$^~+=-'.to_owned()
	escaped := new_escaped(&text)
	assert escaped.str() == '&lt;a&gt;\\[x](url) \\& ! ] ( ) ; \\\\\\`\\*\\_\\#\\$\\^\\~\\+\\=\\-'
	assert text.starts_with('<a>')
	markdown := MarkdownString{ text: 'owned'.to_owned() }
	copy := markdown.clone()
	assert markdown.str() == 'owned'
	assert copy.str() == 'owned'
}

fn test_inline_code_normalizes_whitespace_and_delimiters() {
	cases := {
		'':               '``'
		' ':              '` `'
		'text':           '`text`'
		'text ':          '`text `'
		' text ':         '`  text  `'
		'`':              '`` ` ``'
		'``':             '``` `` ```'
		'`text`':         '`` `text` ``'
		'some `text`':    '`` some `text` ``'
		'a\nb\tc\u2003d': '`a b c d`'
		'\t\n':           '`  `'
	}
	for input, expected in cases {
		code := new_inline_code(&input)
		assert code.str() == expected
	}
}

fn test_fenced_code_and_maximum_runs() {
	tag := 'rust'
	text := '``a```b``'
	assert count_max_consecutive_chars(&text, `\``) == 3
	block := new_code_block(&tag, &text)
	assert block.str() == '````rust\n``a```b``\n````\n'
	plain := 'hello'
	assert count_max_consecutive_chars(&plain, `\``) == 0
	trailing := 'ab````'
	assert count_max_consecutive_chars(&trailing, `\``) == 4
}

fn returned_formatter() MarkdownEscaped {
 local := '<temporary>'.to_owned()
 return new_escaped(&local)
}
fn returned_split() LocalUrlFragment {
 local := 'local.md#position'.to_owned()
 return split_local_url_fragment(&local)
}
fn test_retained_views_own_storage_after_source_destruction() {
 formatter := returned_formatter()
 assert formatter.str() == '&lt;temporary&gt;'
 split := returned_split()
 assert split.path() == 'local.md'
 assert split.fragment() or { '' } == 'position'
 mut original := 'first'.to_owned()
 snapshot := new_inline_code(&original)
 original = 'second'.to_owned()
 assert snapshot.str() == '`first`'
 assert original == 'second'
}
