module patternextraction

fn fixture_alphanumeric(character rune) bool {
	return (character >= `a` && character <= `z`) || (character >= `A` && character <= `Z`)
		|| (character >= `0` && character <= `9`) || character in [`α`, `é`, `Ⅰ`, `二`, rune(0x0345)]
}

fn fixture_prefix(command &string) ?TerminalCommandPrefix {
	match *command {
		'cargo build --release' { return TerminalCommandPrefix{command: 'cargo', tokens: ['cargo', 'build'], display: 'cargo build'} }
		'cargo test', 'cargo test 2>&1' { return TerminalCommandPrefix{command: 'cargo', tokens: ['cargo', 'test'], display: 'cargo test'} }
		'cargo   test' { return TerminalCommandPrefix{command: 'cargo', tokens: ['cargo', 'test'], display: 'cargo   test'} }
		'git-lfs pull' { return TerminalCommandPrefix{command: 'git-lfs', tokens: ['git-lfs', 'pull'], display: 'git-lfs pull'} }
		'git -C repo status' { return TerminalCommandPrefix{command: 'git', tokens: ['git'], display: 'git'} }
		'tail' { return TerminalCommandPrefix{command: 'tail', tokens: ['tail'], display: 'tail'} }
		'ENV=value cargo test' { return TerminalCommandPrefix{command: 'cargo', tokens: ['ENV=value', 'cargo', 'test'], display: 'ENV=value cargo test'} }
		'empty-tokens' { return TerminalCommandPrefix{command: 'cargo', display: 'cargo'} }
		'./script.sh' { return TerminalCommandPrefix{command: './script.sh', tokens: ['./script.sh'], display: './script.sh'} }
		'/usr/bin/git' { return TerminalCommandPrefix{command: '/usr/bin/git', tokens: ['/usr/bin/git'], display: '/usr/bin/git'} }
		'α test' { return TerminalCommandPrefix{command: 'α', tokens: ['α', 'test'], display: 'α test'} }
		else { return none }
	}
}

fn fixture_commands(command &string) ?[]string {
	match *command {
		'cargo test 2>&1 | tail | cargo test | ./script.sh' { return ['cargo test 2>&1', 'tail', 'cargo test', './script.sh'] }
		'cargo test | cargo   test' { return ['cargo test', 'cargo   test'] }
		'./script.sh | /usr/bin/git' { return ['./script.sh', '/usr/bin/git'] }
		'empty-program' { return []string{} }
		else { return none }
	}
}

fn fixture_components(text &string) []PathComponent {
	mut components := []PathComponent{}
	if text.starts_with('/') { components << PathComponent{kind: .root, text: '/'} }
	for part in text.split('/') {
		if part.len > 0 { components << PathComponent{kind: .normal, text: part.clone()} }
	}
	return components
}

fn fixture_parent(path &string) ?PathValue {
	parents := {
		'/Users/alice/project/src/main.rs': '/Users/alice/project/src'
		'/Users/alice/project/src/lib.rs': '/Users/alice/project/src'
		'/Users/alice/project/tests/a.rs': '/Users/alice/project/tests'
		'src/lib.rs': 'src'
		'src/old.rs': 'src'
		'src/new.rs': 'src'
		'other/new.rs': 'other'
		'file.txt': ''
		'/file.txt': '/'
		'/my-project/sub-dir/file.rs': '/my-project/sub-dir'
		'/path/with (parens)/file.txt': '/path/with (parens)'
		'/home/file.txt': '/home'
		'/tmp/file.txt': '/tmp'
		'windows-file': r'C:\project\src'
		'bad-left': 'invalid-utf8'
		'bad-right': 'invalid-utf8'
	}
	parent := parents[*path] or { return none }
	return PathValue{text: parent.clone(), components: fixture_components(&parent), valid_utf8: !parent.starts_with('invalid-utf8')}
}

fn fixture_collect(components &[]PathComponent) PathValue {
	mut text := ''.to_owned()
	for component in *components {
		if component.kind == .root {
			text += '/'
		} else {
			if text.len > 0 && !text.ends_with('/') { text += '/' }
			text += component.text
		}
	}
	valid := !text.starts_with('invalid-utf8')
	return PathValue{text: text, components: components.clone(), valid_utf8: valid}
}

fn fixture_url(url &string) ?ParsedUrl {
	match *url {
		'https://github.com/user/repo' { return ParsedUrl{host: 'github.com'} }
		'http://example.com/path?query=1' { return ParsedUrl{host: 'example.com'} }
		'https://typescript-eslint.io/rules/no-unused-vars' { return ParsedUrl{host: 'typescript-eslint.io'} }
		'https://[::1]:8443/' { return ParsedUrl{host: '[::1]'} }
		'https://bücher.example/path' { return ParsedUrl{host: 'xn--bcher-kva.example'} }
		'mailto:me@example.com' { return ParsedUrl{} }
		else { return none }
	}
}

fn fixture_host() Host {
	return Host{extract_terminal_command_prefix: fixture_prefix, extract_commands: fixture_commands,
		path_parent: fixture_parent, collect_path_components: fixture_collect, parse_url: fixture_url,
		is_alphanumeric: fixture_alphanumeric}
}

fn test_escape_normalization_and_plain_command_characters() {
	host := fixture_host()
	text := r'a+b.c#d&x-y~z(α)[]{}^$\|*?'
	assert escape_for_pattern(&text) == r'a\+b\.c\#d\&x-y\~z\(α\)\[\]\{\}\^\$\\\|\*\?'
	path := r'C:\my-project\src'
	assert normalize_separators(&path) == 'C:/my-project/src'
	for token in ['', '_', 'git-lfs', 'my_script', 'αéⅠ二', '\u0345'] {
		assert is_plain_command_token(&token, &host)
	}
	for token in ['-flag', './script', '/usr/bin/git', r'C:\git', 'has space', 'a.b', 'a;b'] {
		assert !is_plain_command_token(&token, &host)
	}
}

fn test_terminal_patterns_all_token_shapes_and_display() {
	host := fixture_host()
	cases := {
		'cargo build --release': r'^cargo\s+build(\s|$)'
		'git-lfs pull': r'^git-lfs\s+pull(\s|$)'
		'git -C repo status': r'^git\b'
		'ENV=value cargo test': r'^ENV=value\s+cargo\s+test(\s|$)'
		'α test': r'^α\s+test(\s|$)'
	}
	for command, expected in cases {
		assert extract_terminal_pattern(&command, &host) or { panic('missing pattern') } == expected
	}
	spaces := 'cargo   test'
	assert extract_terminal_pattern(&spaces, &host) or { '' } == r'^cargo\s+test(\s|$)'
	assert extract_terminal_pattern_display(&spaces, &host) or { '' } == spaces
	for command in ['invalid shell', './script.sh', '/usr/bin/git', 'empty-tokens'] {
		assert extract_terminal_pattern(&command, &host) == none
		assert extract_terminal_permission_pattern(&command, &host) == none
	}
	empty := 'empty-tokens'
	assert extract_terminal_pattern_display(&empty, &host) or { '' } == 'cargo'
}

fn test_pipeline_patterns_filter_and_deduplicate_in_stable_order() {
	host := fixture_host()
	command := 'cargo test 2>&1 | tail | cargo test | ./script.sh'
	patterns := extract_all_terminal_patterns(&command, &host)
	assert patterns.len == 2
	assert patterns[0].pattern == r'^cargo\s+test(\s|$)'
	assert patterns[0].display_name == 'cargo test'
	assert patterns[1].pattern == r'^tail\b'
	for invalid in ['bad parse', './script.sh | /usr/bin/git', 'empty-program'] {
		assert extract_all_terminal_patterns(&invalid, &host).len == 0
	}
	different_display := 'cargo test | cargo   test'
	assert extract_all_terminal_patterns(&different_display, &host).len == 2
}

fn test_path_patterns_roots_invalid_text_and_special_characters() {
	host := fixture_host()
	cases := {
		'/Users/alice/project/src/main.rs': '^/Users/alice/project/src/'
		'src/lib.rs': '^src/'
		'/my-project/sub-dir/file.rs': '^/my-project/sub-dir/'
		'/path/with (parens)/file.txt': r'^/path/with \(parens\)/'
		'windows-file': '^C:/project/src/'
	}
	for path, expected in cases {
		assert extract_path_pattern(&path, &host) or { panic('missing path') } == expected
	}
	path := '/path/with (parens)/file.txt'
	assert extract_path_pattern_display(&path, &host) or { '' } == '/path/with (parens)/'
	for missing in ['file.txt', '/file.txt', '<no-parent>', 'bad-left'] {
		assert extract_path_pattern(&missing, &host) == none
		assert extract_path_pattern_display(&missing, &host) == none
	}
}

fn test_copy_move_common_components_and_each_failure() {
	host := fixture_host()
	cases := {
		'/Users/alice/project/src/main.rs\n/Users/alice/project/src/lib.rs': '^/Users/alice/project/src/'
		'/Users/alice/project/src/main.rs\n/Users/alice/project/tests/a.rs': '^/Users/alice/project/'
		'src/old.rs\nsrc/new.rs': '^src/'
	}
	for input, expected in cases {
		assert extract_copy_move_pattern(&input, &host) or { panic('missing common parent') } == expected
	}
	input := 'src/old.rs\nsrc/new.rs'
	assert extract_copy_move_pattern_display(&input, &host) or { '' } == 'src/'
	for missing in ['just/a/path.rs', '/home/file.txt\n/tmp/file.txt', 'src/old.rs\nother/new.rs', 'bad-left\nbad-right', '<missing>\nsrc/new.rs', 'src/old.rs\n<missing>'] {
		assert extract_copy_move_pattern(&missing, &host) == none
		assert extract_copy_move_pattern_display(&missing, &host) == none
	}
}

fn test_url_parse_host_absence_and_normalized_domain() {
	host := fixture_host()
	cases := {
		'https://github.com/user/repo': r'^https?://github\.com'
		'http://example.com/path?query=1': r'^https?://example\.com'
		'https://typescript-eslint.io/rules/no-unused-vars': r'^https?://typescript-eslint\.io'
		'https://[::1]:8443/': r'^https?://\[::1\]'
		'https://bücher.example/path': r'^https?://xn--bcher-kva\.example'
	}
	for url, expected in cases {
		assert extract_url_pattern(&url, &host) or { panic('missing URL') } == expected
	}
	url := 'https://bücher.example/path'
	assert extract_url_pattern_display(&url, &host) or { '' } == 'xn--bcher-kva.example'
	for missing in ['not a url', 'mailto:me@example.com'] {
		assert extract_url_pattern(&missing, &host) == none
		assert extract_url_pattern_display(&missing, &host) == none
	}
}

fn test_uninstalled_external_adapters_cannot_create_permissions() {
	host := Host{}
	input := 'cargo test'
	assert extract_terminal_pattern(&input, &host) == none
	assert extract_all_terminal_patterns(&input, &host).len == 0
	assert extract_path_pattern(&input, &host) == none
	assert extract_copy_move_pattern(&input, &host) == none
	assert extract_url_pattern(&input, &host) == none
}
