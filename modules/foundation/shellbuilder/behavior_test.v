// vtest vflags: -ownership
module shellbuilder

import modules.foundation.shellutil

fn builder_for(name string) ShellBuilder {
	shell := shellutil.program_shell(name)
	runtime := shellutil.native_runtime()
	return new(&shell, false, &runtime)
}

fn test_constructor_preserves_program_config_and_labels() {
	shell := shellutil.shell_with_arguments('bash'.to_owned(), ['--login'.to_owned()], none)
	runtime := shellutil.native_runtime()
	builder := new(&shell, false, &runtime)
	blank := '\u2003\u00a0'
	text := 'echo hi'
	assert builder.command_label(&blank) == 'bash'
	assert builder.command_label(&text) == "bash -i -c 'echo hi'"
	assert builder.kind() == .posix
	parts := builder.build(no_command(), &[]string{})
	assert parts.program == 'bash'
	assert parts.args == ['--login']
}

fn test_nushell_substitution_matches_source() {
	builder := builder_for('nu')
	args := [r'${hello}', r'$world', 'nothing', r'--$something', r'$', r'${test']
	parts := builder.build(owned_command('echo'), &args)
	assert parts.program == 'nu'
	assert parts.args == ['-i', '-c',
		r"echo '$env.hello' '$env.world' nothing '--($env.something)' '$' '${test'"]
}

fn test_literal_args_preserve_remote_shell_variables() {
	builder := builder_for('nu').non_interactive().literal_args()
	args := ['host', 'cd "\$HOME"/project && exec "\$HOME"/\'a b\' exec', r'${braced}']
	parts := builder.build(owned_command('ssh'), &args)
	assert parts.args[0] == '-c'
	assert parts.args[1].contains(r'${braced}')
	assert !parts.args[1].contains(r'$env.')
}

fn test_redirection_all_shell_families() {
	for row in [['sh', 'exec </dev/null\necho test'], ['fish', 'begin; echo test; end </dev/null'],
		['nu', '(echo test\n) </dev/null'], ['csh', '(echo test\n) </dev/null'],
		['tcsh', '(echo test\n) </dev/null'], ['rc', '(echo test\n) </dev/null'],
		['xonsh', '(echo test\n) </dev/null'], ['elvish', '(echo test\n) </dev/null'],
		['powershell', r'$null | & {echo test}'], ['pwsh', r'$null | & {echo test}'],
		['cmd', '"echo test< NUL"']] {
		builder := builder_for(row[0].clone()).redirect_stdin_to_dev_null()
		parts := builder.build(owned_command('echo'), &['test'])
		assert parts.args.last() == row[1]
	}
}

fn test_noninteractive_heredoc_and_standalone_command() {
	command := 'cat <<EOF\nhello\nEOF'
	redirected := builder_for('sh').redirect_stdin_to_dev_null().build(owned_command(command), &[]string{})
	assert redirected.args == ['-i', '-c', 'exec </dev/null\ncat <<EOF\nhello\nEOF']
	plain := builder_for('fish').non_interactive().build(owned_command('echo oo'), &[]string{})
	assert plain.args == ['-c', 'echo oo']
}

fn test_windows_kind_labels_and_raw_arguments_only_on_windows_bridge() {
	runtime := shellutil.native_runtime()
	for program in ['powershell', 'pwsh', 'cmd'] {
		shell := shellutil.program_shell(program.clone())
		builder := new(&shell, true, &runtime)
		text := 'echo hi'
		label := builder.command_label(&text)
		assert label == if program == 'cmd' {
			'cmd /C "echo hi"'
		} else {
			"${program} -C 'echo hi'"
		}
		command := builder.build_std_command_for_platform(owned_command('echo'), &['hello world'], true)
		assert command.raw_arguments == (program == 'cmd')
	}
	unix_cmd := builder_for('cmd').build_std_command_for_platform(owned_command('echo'), &['hello'], false)
	assert !unix_cmd.raw_arguments
}

fn test_build_no_quote_always_substitutes_even_after_literal_args() {
	parts := builder_for('nu').literal_args().build_no_quote(owned_command('echo'), &[r'$HOME', 'a b'])
	assert parts.args == ['-i', '-c', r'echo $env.HOME a b']
}

fn test_std_command_quotes_sole_path_and_smol_wraps_result() {
	standard := builder_for('sh').build_std_command(owned_command('path with spaces'), &[]string{})
	assert standard.args == ['-i', '-c', "'path with spaces'"]
	smol := builder_for('sh').build_smol_command(owned_command('echo'), &['x'])
	assert smol.standard.program == 'sh'
	assert smol.standard.args == ['-i', '-c', 'echo x']
}

fn test_unquotable_sole_command_becomes_absent_in_std_builder() {
	command := 'bad\x00command'
	standard := builder_for('sh').build_std_command(owned_command(command), &[]string{})
	assert standard.args.len == 0
}
