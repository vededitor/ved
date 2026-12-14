// vtest vflags: -ownership
module toolpermissions

import modules.agent.agentsettings
import modules.tasks.shellcommandparser

fn regex(pattern string) agentsettings.CompiledRegex {
	return agentsettings.compiled_regex(&pattern, false) or { panic(err) }
}

fn fixture_program(text &string) !shellcommandparser.Program {
	if *text !in ['ls', 'cat file', 'ls && cat file'] {
		return error('fixture does not parse this input')
	}
	mut pipelines := []shellcommandparser.Pipeline{}
	for command in text.split(' && ') {
		words := command.split(' ')
		mut suffix := []shellcommandparser.AstItem{}
		for word in words[1..] {
			suffix << shellcommandparser.AstItem{ kind: .word, word: shellcommandparser.Word{ value: word.clone() } }
		}
		pipelines << shellcommandparser.Pipeline{ commands: [shellcommandparser.Command{ kind: .simple, simple: shellcommandparser.SimpleCommand{ word: shellcommandparser.Word{ value: words[0].clone() }, suffix: suffix } }] }
	}
	return shellcommandparser.Program{ complete_commands: [shellcommandparser.CompoundList{ items: [shellcommandparser.AndOrList{ first: pipelines[0].clone(), additional: pipelines[1..].clone() }] }] }
}

fn fixture_word(text &string) ![]shellcommandparser.WordPiece {
	return [shellcommandparser.WordPiece{ kind: .text, text: text.clone() }]
}

fn fixture_environment() Environment {
	return Environment{ parser: shellcommandparser.ParserHost{ parse_program: fixture_program, parse_word: fixture_word } }
}

fn test_normalization_and_rm_operand_expansion() {
	assert fixture_normalize('/tmp/../../') == '/'
	assert fixture_normalize('a/../../b') == '../b'
	assert fixture_normalize('./a/../') == ''
	assert fixture_normalize('/a//./b/../') == '/a'
	assert fixture_expand('rm -rf /tmp /') == ['rm -rf /tmp', 'rm -rf /']
	assert fixture_expand(r'rm -rf $HOME/a/..') == [r'rm -rf $HOME']
	assert fixture_expand(r'rm -- ${HOME}/a/..') == [r'rm -- ${HOME}']
	assert fixture_expand('rm -- -file /') == ['rm -- -file', 'rm -- /']
	assert fixture_expand('echo rm /') == []string{}
	assert fixture_expand('RM\u2003-rf\u2003/') == ['rm -rf /']
}

fn test_builtin_rules_override_allow_and_expand_traversal() {
	permissions := agentsettings.ToolPermissions{ default_mode: .allow }
	env := Environment{}
	for command in ['rm -rf /', 'rm / -rf', 'rm -rfv ~/', r'rm -rf ${HOME}/a/..', 'rm -rf /tmp/../../',
		'rm -rf /tmp /', 'rm -rf a/..', 'rm -- ..'] {
		decision := fixture_decide('terminal', [command.clone()], &permissions, .posix, &env)
		assert decision.kind == .deny, command
		assert decision.message == hardcoded_security_denial_message
	}
	assert fixture_decide('terminal', ['rm -rf ~/subdir'], &permissions, .posix, &env).kind == .allow
	assert fixture_decide('read_file', ['rm -rf /'], &permissions, .posix, &env).kind == .allow
}

fn test_all_commands_allow_and_deny_confirm_precedence() {
	rules := agentsettings.ToolRules{ always_allow: [regex(r'^ls$'), regex(r'^cat\b')], always_confirm: [regex('secret')], always_deny: [regex('blocked')] }
	assert fixture_commands(['ls', 'cat file'], &rules, 'terminal', true, .confirm).kind == .allow
	assert fixture_commands(['ls', 'unknown'], &rules, 'terminal', true, .confirm).kind == .confirm
	assert fixture_commands(['ls'], &rules, 'terminal', false, .confirm).kind == .confirm
	assert fixture_commands([]string{}, &rules, 'terminal', true, .confirm).kind == .confirm
	assert fixture_commands(['secret', 'blocked'], &rules, 'terminal', true, .allow).kind == .deny
	assert fixture_commands(['ls', 'secret'], &rules, 'terminal', true, .allow).kind == .confirm
}

fn test_parser_adapters_and_protected_substitutions() {
	permissions := agentsettings.ToolPermissions{
		tools: {
			'terminal': agentsettings.ToolRules{ always_allow: [regex(r'^ls$'), regex(r'^cat\b')] }
		}
	}
	env := fixture_environment()
	assert fixture_decide('terminal', ['ls && cat file'], &permissions, .posix, &env).kind == .allow
	missing := Environment{}
	assert fixture_decide('terminal', ['ls'], &permissions, .posix, &missing).message == invalid_terminal_command_message
	all := agentsettings.ToolPermissions{ default_mode: .allow }
	assert fixture_decide('terminal', [r'echo $VAR'], &all, .posix, &missing).kind == .allow
}

fn test_invalid_patterns_and_defaults() {
	invalid := agentsettings.ToolPermissions{
		tools: {
			'read_file': agentsettings.ToolRules{ invalid_patterns: [agentsettings.InvalidRegexPattern{ pattern: '(', rule_type: 'always_allow', error: 'unclosed' }] }
		}
	}
	env := Environment{}
	decision := fixture_decide('read_file', ['file'], &invalid, .posix, &env)
	assert decision.kind == .deny
	assert decision.message.contains('1 regex pattern failed')
	deny := agentsettings.ToolPermissions{ default_mode: .deny }
	assert fixture_decide('read_file', ['file'], &deny, .posix, &env).message == 'Blocked by global default: deny'
}

fn test_paths_check_both_raw_and_normalized_and_preserve_borrows() {
	settings := agentsettings.AgentSettings{
		default_profile:  agentsettings.profile_id('default')
		tool_permissions: agentsettings.ToolPermissions{
			default_mode: .allow
			tools:        {
				'read_file': agentsettings.ToolRules{ always_confirm: [regex(r'^secret$')], always_deny: [regex(r'^forbidden$')] }
			}
		}
	}
	env := Environment{}
	assert fixture_path('read_file', 'dir/../secret', &settings, &env).kind == .confirm
	assert fixture_path('read_file', 'dir/../forbidden', &settings, &env).kind == .deny
	assert fixture_confirm('read_file', 'dir/../secret', &settings)
	assert !fixture_confirm('read_file', 'normal', &settings)
	assert most_restrictive(ToolPermissionDecision{ kind: .allow }, ToolPermissionDecision{ kind: .deny, message: 'reason' }).message == 'reason'
}

fn fixture_normalize(value string) string { return normalize_path(&value) }

fn fixture_expand(value string) []string { return expand_rm_to_single_path_commands(&value) }

fn fixture_decide(name string, inputs []string, permissions &agentsettings.ToolPermissions, shell ShellKind, env &Environment) ToolPermissionDecision {
	return from_input(&name, &inputs, permissions, shell, env)
}

fn fixture_commands(commands []string, rules &agentsettings.ToolRules, name string, enabled bool, mode agentsettings.ToolPermissionMode) ToolPermissionDecision {
	return check_commands(commands, rules, &name, enabled, mode)
}

fn fixture_path(name string, path string, settings &agentsettings.AgentSettings, env &Environment) ToolPermissionDecision {
	return decide_permission_for_path(&name, &path, settings, env)
}

fn fixture_confirm(name string, path string, settings &agentsettings.AgentSettings) bool {
	return path_matches_always_confirm(&name, &path, settings)
}

fn fixture_normalize_platform(value string, windows bool) string {
	return normalize_path_for_platform(&value, windows)
}

fn test_windows_drive_unc_device_and_verbatim_components() {
	assert fixture_normalize_platform(r'C:\a\..\b', true) == '/b'
	assert fixture_normalize_platform(r'C:a\..\b', true) == 'b'
	assert fixture_normalize_platform(r'C:..\b', true) == '../b'
	assert fixture_normalize_platform(r'1:\a\..\b', true) == '1:/b'
	assert fixture_normalize_platform(r'\\server\share\a\..\b', true) == '/b'
	assert fixture_normalize_platform('//server/share/a/../b', true) == '/b'
	assert fixture_normalize_platform(r'\\server\share', true) == '/'
	assert fixture_normalize_platform(r'\\server', true) == '/server'
	assert fixture_normalize_platform(r'\\.\COM42\a\..\b', true) == '/b'
	assert fixture_normalize_platform(r'\\?\C:\a\..\b', true) == '/b'
	assert fixture_normalize_platform(r'\\?\UNC\server\share\a\..\b', true) == '/b'
	assert fixture_normalize_platform(r'\\?\Volume{guid}\a\..\b', true) == '/b'
	assert fixture_normalize_platform(r'\\?\C:\a/b\..\c', true) == '/c'
	assert fixture_normalize_platform(r'\\?\C:\a/../b', true) == '/a/../b'
	assert fixture_normalize_platform(r'\\?\C:/a/b', true) == '/'
	assert fixture_normalize_platform(r'\\?\UNC\server', true) == '/'
	assert fixture_normalize_platform(r'\\?\UNC\server\', true) == '/'
	assert fixture_normalize_platform(r'C:\a\..\b', false) == r'C:\a\..\b'
}
