// vtest vflags: -ownership
module shellutil

fn quote_text(kind ShellKind, input string) string {
	value := kind.try_quote(&input) or { panic('quote rejected') }
	return into_owned(value)
}

fn prefix_text(kind ShellKind, input string) string {
	value := kind.try_quote_prefix_aware(&input) or { panic('prefix quote rejected') }
	return into_owned(value)
}

fn test_native_kind_detection_and_defaults() {
	runtime := native_runtime()
	for name, expected in {
		'CMD.EXE':                                ShellKind.cmd
		'PowerShell.exe':                         .powershell
		'PwSh.ExE':                               .pwsh
		'NU.EXE':                                 .nushell
		'FISH.EXE':                               .fish
		'CSH.EXE':                                .csh
		'TCSH.EXE':                               .tcsh
		'RC.EXE':                                 .rc
		'XONSH.EXE':                              .xonsh
		'ELVISH.EXE':                             .elvish
		'BASH.EXE':                               .posix
		'C:/Program Files/PowerShell/7/PWSH.EXE': .pwsh
		'unknown.exe':                            .powershell
	} {
		assert new_kind(&name, true, &runtime) == expected
	}
	for name, expected in {
		'/bin/nu':      ShellKind.nushell
		'/bin/NU':      .posix
		'/bin/pwsh':    .pwsh
		'/bin/PWSH':    .posix
		'/bin/unknown': .posix
	} {
		assert new_kind(&name, false, &runtime) == expected
	}
	$if !windows {
		path := r'C:\pwsh.exe'
		assert new_kind(&path, false, &runtime) == .posix
	}
	assert Shell{}.kind == .system
	assert ShellKind.posix.display_name() == 'sh'
}

fn test_command_arguments_separators_and_keywords() {
	for kind in [ShellKind.posix, .csh, .tcsh, .rc, .fish, .powershell, .pwsh, .nushell, .cmd,
		.xonsh, .elvish] {
		assert kind.supports_posix_chaining()
		if kind == .cmd {
			assert kind.args_for_shell(true, 'echo ok') == ['/S', '/C', '"echo ok"']
			assert kind.sequential_commands_separator() == `&`
			assert kind.clear_screen_command() == 'cls' && !kind.tty_escape_args()
		} else if kind in [.powershell, .pwsh] {
			assert kind.args_for_shell(true, 'echo ok') == ['-C', 'echo ok']
		} else {
			assert kind.args_for_shell(true, 'echo ok') == ['-i', '-c', 'echo ok']
			assert kind.args_for_shell(false, 'echo ok') == ['-c', 'echo ok']
		}
	}
	assert ShellKind.powershell.sequential_and_commands_separator() == ';'
	assert ShellKind.pwsh.sequential_and_commands_separator() == '&&'
	assert ShellKind.nushell.activate_keyword() == 'overlay use'
	assert ShellKind.cmd.activate_keyword() == '' && ShellKind.pwsh.activate_keyword() == '.'
}

fn test_prefix_preserves_borrow_and_ownership() {
	plain := 'uname'.to_owned()
	first := ShellKind.posix.prepend_command_prefix(&plain)
	assert first.is_borrowed() && first.to_string() == 'uname'
	assert plain == 'uname'
	prefixed := ShellKind.nushell.prepend_command_prefix(&plain)
	assert !prefixed.is_borrowed() && prefixed.to_string() == '^uname'
	assert prefix_text(.nushell, "^'uname'") == "^'uname'"
	assert prefix_text(.nushell, "^'uname a'") == "^'uname a'"
	assert prefix_text(.nushell, 'uname') == 'uname'
	assert prefix_text(.nushell, "'uname'") == '^"\'uname\'"'
	assert prefix_text(.powershell, '&"path with space"') == "&'path with space'"
}

fn test_windows_backslashes_and_percent_rules() {
	assert quote_text(.cmd, '') == '^"^"'
	assert quote_text(.cmd, 'hello world') == '^"hello world^"'
	assert quote_text(.cmd, 'test path\\') == '^"test path\\\\^"'
	assert quote_text(.cmd, 'test\\"quote') == '^"test\\\\\\^"quote^"'
	assert quote_text(.cmd, '%PATH%^&|()') == '%%cd:~,%PATH%%cd:~,%^^^&^|^(^)'
	assert quote_text(.powershell, '') == '\'""\''
	assert quote_text(.powershell, 'hello world') == "'hello world'"
	assert quote_text(.powershell, r'$variable') == "'" + r'$variable' + "'"
	assert quote_text(.powershell, "O'Brien") == "'O''Brien'"
	assert quote_text(.pwsh, '') == "''"
	assert quote_text(.pwsh, 'x\u00a0y') == "'x\u00a0y'"
	assert quote_text(.powershell, '"quoted space"') == '\'"\\"quoted space\\""\''
}

fn test_csh_and_nushell_rules() {
	for kind in [ShellKind.csh, .tcsh] {
		assert quote_text(kind, '--flag=a/b.c') == "'--flag=a/b.c'"
		assert quote_text(kind, '%agent') == "'%agent'"
		assert quote_text(kind, '50%') == '50%'
		assert quote_text(kind, "O'Brien!") == "'O'\\''Brien'\\!"
		assert quote_text(kind, 'line\nbreak') == "'line\\\nbreak'"
		assert rejects_quote(kind, 'nul\x00byte')
	}
	assert quote_text(.nushell, 'O\'Brien \\ "x" ' + r'$y') == '"O\'Brien \\\\ \\\"x\\\" ' + r'$y' + '"'
	assert rejects_quote(ShellKind.nushell, 'nul\x00byte')
	assert quote_text(.nushell, '') == "''"
}

fn test_shlex_quote_and_split_roundtrip() {
	for text in ['', 'plain', 'a b', "O'Brien", r'C:\Temp\O\Brien', 'line\nbreak', '^caret', 'x^y',
		r'$x', '!x', '钥匙🔑', '\t # hash', 'trailing\\', '\'"$`!^\\'] {
		quoted := quote_text(.posix, text.clone())
		words := split_text(ShellKind.posix, quoted.clone()) or { panic(quoted) }
		assert words == [text]
	}
	assert rejects_quote(ShellKind.posix, 'x\x00y')
}

fn test_shlex_split_errors_comments_and_escape_contexts() {
	assert split_text(ShellKind.posix, 'a#b # ignored\n\'\' "x\\qy" z\\\nq\r') or { []string{} } == [
		'a#b',
		'',
		r'x\qy',
		'zq\r',
	]
	assert split_text(ShellKind.cmd, '"unclosed') == none
	assert split_text(ShellKind.cmd, 'x\\') == none
	assert split_text(ShellKind.fish, "'unclosed") == none
	assert split_text(ShellKind.posix, 'x\x00y') or { []string{} } == ['x\x00y']
}

fn test_variables_preserve_malformed_and_shell_specific_forms() {
	for input in [r'${', r'${FOO', r'${café', r'${}', r'${日本'] {
		for kind in [ShellKind.powershell, .pwsh, .cmd, .nushell] {
			assert variable(kind, input.clone()) == input
		}
	}
	assert variable(ShellKind.cmd, r'${FOO}') == '%FOO%'
	assert variable(ShellKind.powershell, r'${日本}') == r'$env:日本'
	assert variable(ShellKind.pwsh, r'${FOO:-bar}') == r'${FOO:-bar}'
	assert variable(ShellKind.nushell, r'$env.FOO/$FOO/${a b}/$_x/$2') == r'$env.FOO/($env.FOO)/($env.a b)/($env._x)/$2'
	assert variable(ShellKind.nushell, r'$ᢅx²/$ͅz') == r'$env.ᢅx²/($env.ͅz)'
}

fn test_program_arguments_borrow_configuration() {
	runtime := native_runtime()
	shell := shell_with_arguments('pwsh', ['-NoProfile'], 'title')
	parts := shell.program_and_args(&runtime)
	assert parts.program == 'pwsh' && parts.args().to_array() == ['-NoProfile']
	assert shell.program(&runtime) == 'pwsh'
	assert shell.clone() == shell
}

fn test_shell_serde_defaults_arrays_and_duplicate_fields() {
	for source in ['"system"', '{"system":null}', '{"program":"sh"}',
		'{"with_arguments":{"program":"sh","args":[]}}', '{"with_arguments":["sh",["-i"],"title"]}'] {
		shell := parse_shell(source.clone()) or { panic(err) }
		roundtrip := parse_shell(shell.to_json()) or { panic(err) }
		assert roundtrip == shell
	}
	for invalid in ['null', '{"system":1}', '{"program":4}', '{"with_arguments":{"program":"x"}}',
		'{"with_arguments":{"program":"x","args":null}}',
		'{"with_arguments":{"program":"x","program":"y","args":[]}}', '{"system":null,"system":null}',
		'{"with_arguments":["sh",[],null,1]}'] {
		if _ := parse_shell(invalid.clone()) {
			assert false, invalid
		}
	}
	assert (parse_shell('{"with_arguments":{"program":"sh","args":[],"ignored":1,"ignored":2}}') or { panic(err) }).kind == .with_arguments
	for kind in [ShellKind.posix, .csh, .tcsh, .rc, .fish, .powershell, .pwsh, .nushell, .cmd,
		.xonsh, .elvish] {
		assert parse_kind(kind.to_json()) or { panic(err) } == kind
	}
	assert parse_kind('{"PowerShell":null}') or { panic(err) } == .powershell
	if _ := parse_kind('"powershell"') {
		assert false
	}
}

fn variable(kind ShellKind, input string) string { return kind.to_shell_variable(&input) }

fn split_text(kind ShellKind, input string) ?[]string { return kind.split(&input) }

fn parse_shell(input string) !Shell { return shell_from_json(&input) }

fn parse_kind(input string) !ShellKind { return shell_kind_from_json(&input) }

fn rejects_quote(kind ShellKind, input string) bool { return kind.try_quote(&input) == none }
