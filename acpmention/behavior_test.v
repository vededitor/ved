// vtest vflags: -ownership
module acpmention

fn parsed(text string, style PathStyle) MentionUri {
	return parse(&text, style) or { panic(err) }
}

fn test_mention_uri_variants_round_trip() {
	urls := [
		'file:///project/a.rs',
		'file:///project/',
		'file:///project/a.rs?symbol=main#L1:3',
		'file:///project/a.rs?column=4#L2:3',
		'zed:///agent/untitled-buffer#L1:1',
		'zed:///agent/thread/session?name=Thread+one',
		'zed:///agent/rule/abc?name=Legacy',
		'zed:///agent/diagnostics?include_warnings=true&include_errors=false',
		'zed:///agent/pasted-image?name=Image',
		'zed:///agent/terminal-selection?lines=3',
		'zed:///agent/git-diff?base=main',
		'zed:///agent/merge-conflict?path=src%2Fa.rs',
		'zed:///agent/skill?name=review&source=global&path=%2Fskills%2Freview.md',
		'https://example.com/test?q=hello',
	]
	for uri in urls {
		mention := parse(&uri, .posix) or { panic(err) }
		assert mention.to_uri() == uri
		encoded := mention.to_json()
		decoded := from_json(&encoded) or { panic(err) }
		assert decoded == mention
	}
}

fn test_paths_and_windows_normalization() {
	mention := parsed('/tmp/source.rs:12:4', .posix)
	assert mention.kind == .selection
	assert mention.line_range == LineRange{11, 11}
	assert mention.column or { u32(999) } == 3
	assert mention.path == '/tmp/source.rs'
	target := '`/c/Project/a%20b.rs#L2-L4`'
	link := parse_hyperlink(&target, .windows) or { panic(err) }
	assert link.path == 'C:\\Project\\a b.rs'
	assert link.line_range == LineRange{1, 3}
	literal := parse_hyperlink_literal(&target, .windows) or { panic('literal alternative') }
	assert literal.path == 'C:\\Project\\a%20b.rs'
	canonical := parsed('file:///c:/Project/a%20b.rs', .windows)
	assert canonical.path == 'C:\\Project\\a b.rs'
	assert canonical.to_uri() == 'file:///C:/Project/a%20b.rs'
}

fn test_escape_decoding_does_not_create_separators() {
	path := '/a%2Fb%5Cc%20d%F0%9F%98%80'
	assert decode_path_escapes(&path) == '/a%2Fb%5Cc d😀'
	invalid := '/a%ffb%20c'
	assert decode_path_escapes(&invalid) == invalid
	literal := '/a%zzb'
	assert decode_path_escapes(&literal) == literal
	url := 'file:///a%20b'
	assert parse_hyperlink_literal(&url, .posix) == none
}

fn test_query_validation_and_line_failures() {
	for input in ['zed:///agent/thread/a?wrong=b', 'zed:///agent/thread/a?name=a&name=b',
		'zed:///agent/skill?name=a&name=b&source=x&path=y', 'zed:///agent/diagnostics?bad=true',
		'zed:///agent/selection?path=x#L0:1', '/tmp/test:0', 'ftp://example.org/x'] {
		if _ := parse(&input, .posix) { panic('accepted ${input}') }
	}
	fallback := parsed('file:///tmp/a#L0', .posix)
	assert fallback.line_range == LineRange{1, 1}
	line := 'L1872'
	assert parse_line_range(&line) or { panic(err) } == LineRange{1871, 1871}
}

fn test_legacy_json_defaults_and_owned_copies() {
	rule := '{"Rule":{"name":"old"}}'
	mention := from_json(&rule) or { panic(err) }
	assert mention.rule_id_json == default_deprecated_rule_id()
	assert mention.to_uri() == 'zed:///agent/rule/00000000-0000-0000-0000-000000000000?name=old'
	custom := '{"Rule":{"id":{"Custom":[1,2,"x"]},"name":"kept"}}'
	custom_mention := from_json(&custom) or { panic(err) }
	copy := custom_mention.clone()
	assert custom_mention.to_json() == copy.to_json()
	diagnostics := '{"Diagnostics":{}}'
	d := from_json(&diagnostics) or { panic(err) }
	assert d.include_errors && !d.include_warnings
}

fn test_display_and_borrowed_link() {
	mention := parsed('file:///project/src/a.rs#L2:3', .posix)
	assert mention.name() == 'a.rs (2:3)'
	assert mention.tooltip_text() or { '' } == '/project/src/a.rs:1-2'
	link := mention.as_link()
	assert link.str() == '[@a.rs (2:3)](file:///project/src/a.rs#L2:3)'
	path := mention.abs_path() or { panic('path') }
	assert *path == '/project/src/a.rs'
	assert line_range_suffix(LineRange{4, 4}) == ':5'
	assert line_range_suffix(LineRange{4, 8}) == ':5-9'
	host := IconHost{}
	assert mention.icon_path(&host) == 'icons/reader.svg'
	file := parsed('file:///project/src/a.rs', .posix)
	path_host := PathHost{}
	assert file.disambiguated_name(1, &path_host) == 'src/a.rs'
}
