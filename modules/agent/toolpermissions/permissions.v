// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/agent/src/tool_permissions.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb.
module toolpermissions

import modules.agent.agentsettings
import modules.tasks.shellcommandparser

pub const hardcoded_security_denial_message = 'Blocked by built-in security rule. This operation is considered too harmful to be allowed, and cannot be overridden by settings.'
pub const invalid_terminal_command_message = 'The terminal command could not be approved because terminal does not allow shell substitutions or interpolations in permission-protected commands. Forbidden examples include \$VAR, \${VAR}, \$(...), backticks, \$((...)), <(...), and >(...). Resolve those values before calling terminal, or ask the user for the literal value to use.'

pub enum DecisionKind {
	allow
	deny
	confirm
}

pub struct ToolPermissionDecision implements IClone {
pub:
	kind    DecisionKind
	message string
}

pub enum ShellKind {
	posix
	csh
	tcsh
	rc
	fish
	powershell
	pwsh
	nushell
	cmd
	xonsh
	elvish
	unsupported
}

pub fn (kind ShellKind) supports_posix_chaining() bool {
	return kind != .unsupported
}

// ShellKind.system and brush-parser are supplied by the caller. The parser's
// default callbacks report unavailable and preserve the source's fail-closed
// Unsupported/none behavior. All currently supported Rust shells are listed.
pub struct Environment {
pub:
	system_shell ShellKind = .posix
	parser       shellcommandparser.ParserHost
}

pub struct HardcodedSecurityRules {
pub:
	terminal_deny []agentsettings.CompiledRegex
}

// The Rust LazyLock becomes an owned immutable rule set. Compilation uses the
// shared agentsettings regex adapter; callers may retain this set across calls.
pub fn hardcoded_security_rules() HardcodedSecurityRules {
	flags := r'(--[a-zA-Z0-9][-a-zA-Z0-9_]*(=[^\s]*)?\s+|-[a-zA-Z]+\s+)*'
	trailing_flags := r'(\s+--[a-zA-Z0-9][-a-zA-Z0-9_]*(=[^\s]*)?|\s+-[a-zA-Z]+)*\s*'
	patterns := [r'\brm\s+' + flags + r'(--\s+)?/\*?' + trailing_flags + '$',
		r'\brm\s+' + flags + r'(--\s+)?~/?\*?' + trailing_flags + '$',
		r'\brm\s+' + flags + r'(--\s+)?(\$HOME|\$\{HOME\})/?(\*)?' + trailing_flags + '$',
		r'\brm\s+' + flags + r'(--\s+)?\./?\*?' + trailing_flags + '$',
		r'\brm\s+' + flags + r'(--\s+)?\.\./?\*?' + trailing_flags + '$']
	mut compiled := []agentsettings.CompiledRegex{}
	for pattern in patterns {
		compiled << agentsettings.compiled_regex(&pattern, false) or { panic('hardcoded regex should compile: ${err}') }
	}
	return HardcodedSecurityRules{ terminal_deny: compiled }
}

pub fn check_hardcoded_security_rules(tool_name &string, inputs &[]string, shell_kind ShellKind, rules &HardcodedSecurityRules, env &Environment) ?ToolPermissionDecision {
	if *tool_name != 'terminal' { return none }
	for input in *inputs {
		if matches_hardcoded_patterns(&input, &rules.terminal_deny) {
			return ToolPermissionDecision{ kind: .deny, message: hardcoded_security_denial_message }
		}
		if shell_kind.supports_posix_chaining() {
			if commands := shellcommandparser.extract_commands(&input, &env.parser) {
				for command in commands {
					if matches_hardcoded_patterns(&command, &rules.terminal_deny) {
						return ToolPermissionDecision{ kind: .deny, message: hardcoded_security_denial_message }
					}
				}
			}
		}
	}
	return none
}

pub fn matches_hardcoded_patterns(command &string, patterns &[]agentsettings.CompiledRegex) bool {
	for pattern in *patterns {
		if pattern.is_match(command) { return true }
	}
	for expanded in expand_rm_to_single_path_commands(command) {
		for pattern in *patterns {
			if pattern.is_match(&expanded) { return true }
		}
	}
	return false
}

pub fn expand_rm_to_single_path_commands(command &string) []string {
	parts := unicode_words(command)
	if parts.len == 0 || parts[0].to_lower() != 'rm' { return []string{} }
	mut flags := []string{}
	mut paths := []string{}
	mut past_double_dash := false
	for part in parts[1..] {
		if !past_double_dash && part == '--' {
			past_double_dash = true
			flags << part.clone()
			continue
		}
		if !past_double_dash && part.starts_with('-') {
			flags << part.clone()
		} else {
			paths << part.clone()
		}
	}
	flags_str := if flags.len == 0 { '' } else { flags.join(' ') + ' ' }
	mut results := []string{}
	for path in paths {
		if path.starts_with('$') {
			prefix := if path.starts_with(r'${HOME}') {
				r'${HOME}'
			} else if path.starts_with(r'$HOME') {
				r'$HOME'
			} else {
				''
			}
			if prefix.len > 0 {
				suffix := path[prefix.len..]
				if suffix.len == 0 {
					results << 'rm ${flags_str}${path}'
				} else if suffix.starts_with('/') {
					normalized_suffix := normalize_path(&suffix)
					if normalized_suffix == '/' {
						results << 'rm ${flags_str}${prefix}'
					} else {
						results << 'rm ${flags_str}${prefix}${normalized_suffix}'
					}
				} else {
					results << 'rm ${flags_str}${path}'
				}
			} else {
				results << 'rm ${flags_str}${path}'
			}
			continue
		}
		mut normalized := normalize_path(&path)
		if normalized.len == 0 && !path_has_root(&path) { normalized = '.' }
		results << 'rm ${flags_str}${normalized}'
	}
	return results
}

pub fn from_input(tool_name &string, inputs &[]string, permissions &agentsettings.ToolPermissions, shell_kind ShellKind, env &Environment) ToolPermissionDecision {
	hardcoded := hardcoded_security_rules()
	if denial := check_hardcoded_security_rules(tool_name, inputs, shell_kind, &hardcoded, env) {
		return denial
	}
	for rule_name, rules in permissions.tools {
		if rule_name != *tool_name { continue }
		if invalid := check_invalid_patterns(tool_name, &rules) {
			return ToolPermissionDecision{ kind: .deny, message: invalid }
		}
		if *tool_name == 'terminal' && !is_unconditional_allow_all(&rules, permissions.default_mode) {
			for input in *inputs {
				if shellcommandparser.validate_terminal_command(&input, &env.parser) != .safe {
					return ToolPermissionDecision{ kind: .deny, message: invalid_terminal_command_message }
				}
			}
		}
		if *tool_name == 'terminal' {
			if !shell_kind.supports_posix_chaining() {
				if rules.always_allow.len > 0 {
					return ToolPermissionDecision{ kind: .deny, message: 'The ${shell_kind} shell does not support "always allow" patterns for the terminal tool because Zed cannot parse its command chaining syntax. Please remove the always_allow patterns from your tool_permissions settings, or switch to a POSIX-conforming shell.' }
				}
				return check_commands(inputs.clone(), &rules, tool_name, false, permissions.default_mode)
			}
			mut all_commands := []string{}
			mut any_parse_failed := false
			for input in *inputs {
				if commands := shellcommandparser.extract_commands(&input, &env.parser) {
					all_commands << commands
				} else {
					any_parse_failed = true
					all_commands << input.clone()
				}
			}
			return check_commands(all_commands, &rules, tool_name, !any_parse_failed, permissions.default_mode)
		}
		return check_commands(inputs.clone(), &rules, tool_name, true, permissions.default_mode)
	}
	if *tool_name == 'terminal' && permissions.default_mode != .allow {
		for input in *inputs {
			if shellcommandparser.validate_terminal_command(&input, &env.parser) != .safe {
				return ToolPermissionDecision{ kind: .deny, message: invalid_terminal_command_message }
			}
		}
	}
	return match permissions.default_mode {
		.allow { ToolPermissionDecision{ kind: .allow } }
		.deny { ToolPermissionDecision{ kind: .deny, message: 'Blocked by global default: deny' } }
		.confirm { ToolPermissionDecision{ kind: .confirm } }
	}
}

pub fn check_commands(commands []string, rules &agentsettings.ToolRules, tool_name &string, allow_enabled bool, global_default agentsettings.ToolPermissionMode) ToolPermissionDecision {
	mut any_matched_confirm := false
	mut all_matched_allow := true
	mut had_any_commands := false
	for command in commands {
		had_any_commands = true
		for pattern in rules.always_deny {
			if pattern.is_match(&command) {
				return ToolPermissionDecision{ kind: .deny, message: 'Command blocked by security rule for ${*tool_name} tool' }
			}
		}
		for pattern in rules.always_confirm {
			if pattern.is_match(&command) { any_matched_confirm = true }
		}
		mut matched_allow := false
		for pattern in rules.always_allow {
			if pattern.is_match(&command) {
				matched_allow = true
				break
			}
		}
		if !matched_allow { all_matched_allow = false }
	}
	if any_matched_confirm { return ToolPermissionDecision{ kind: .confirm } }
	if allow_enabled && all_matched_allow && had_any_commands {
		return ToolPermissionDecision{ kind: .allow }
	}
	mode := rules.default_mode or { global_default }
	return match mode {
		.deny { ToolPermissionDecision{ kind: .deny, message: '${*tool_name} tool is disabled' } }
		.allow { ToolPermissionDecision{ kind: .allow } }
		.confirm { ToolPermissionDecision{ kind: .confirm } }
	}
}

pub fn is_unconditional_allow_all(rules &agentsettings.ToolRules, global_default agentsettings.ToolPermissionMode) bool {
	mode := rules.default_mode or { global_default }
	return rules.always_deny.len == 0 && rules.always_confirm.len == 0 && mode == .allow
}

pub fn check_invalid_patterns(tool_name &string, rules &agentsettings.ToolRules) ?string {
	if rules.invalid_patterns.len == 0 { return none }
	count := rules.invalid_patterns.len
	pattern_word := if count == 1 { 'pattern' } else { 'patterns' }
	return 'The ${*tool_name} tool cannot run because ${count} regex ${pattern_word} failed to compile. Please fix the invalid patterns in your tool_permissions settings.'
}

pub fn decide_permission_from_settings(tool_name &string, inputs &[]string, settings &agentsettings.AgentSettings, env &Environment) ToolPermissionDecision {
	return from_input(tool_name, inputs, &settings.tool_permissions, env.system_shell, env)
}

pub fn normalize_path(raw &string) string {
	$if windows {
		return normalize_path_for_platform(raw, true)
	}
	return normalize_path_for_platform(raw, false)
}

// Rust Path.components is platform specific. The switch also lets the exact
// Windows component rules be exercised on a non-Windows validation host.
pub fn normalize_path_for_platform(raw &string, windows bool) string {
	parsed := path_components(raw, windows)
	mut components := []string{}
	for component in parsed.parts {
		if component == '.' { continue }
		if component == '..' {
			if components.len > 0 && components.last() == '..' {
				components << '..'
			} else if components.len > 0 {
				_ = components.pop()
			} else if !parsed.rooted {
				components << '..'
			}
		} else {
			components << component.clone()
		}
	}
	joined := components.join('/')
	return if parsed.rooted { '/' + joined } else { joined }
}

pub fn decide_permission_for_paths(tool_name &string, raw_paths &[]string, settings &agentsettings.AgentSettings, env &Environment) ToolPermissionDecision {
	raw_decision := decide_permission_from_settings(tool_name, raw_paths, settings, env)
	mut normalized := []string{}
	mut any_changed := false
	for path in *raw_paths {
		norm := normalize_path(&path)
		if path != norm { any_changed = true }
		normalized << norm
	}
	if !any_changed { return raw_decision }
	normalized_decision := decide_permission_from_settings(tool_name, &normalized, settings, env)
	return most_restrictive(raw_decision, normalized_decision)
}

pub fn decide_permission_for_path(tool_name &string, raw_path &string, settings &agentsettings.AgentSettings, env &Environment) ToolPermissionDecision {
	paths := [raw_path.clone()]
	return decide_permission_for_paths(tool_name, &paths, settings, env)
}

pub fn path_matches_always_confirm(tool_name &string, raw_path &string, settings &agentsettings.AgentSettings) bool {
	for rule_name, rules in settings.tool_permissions.tools {
		if rule_name != *tool_name { continue }
		normalized := normalize_path(raw_path)
		for rule in rules.always_confirm {
			if rule.is_match(raw_path) || rule.is_match(&normalized) { return true }
		}
	}
	return false
}

pub fn most_restrictive(a ToolPermissionDecision, b ToolPermissionDecision) ToolPermissionDecision {
	if a.kind == .deny { return a }
	if b.kind == .deny { return b }
	if a.kind == .confirm || b.kind == .confirm { return ToolPermissionDecision{ kind: .confirm } }
	return a
}

fn path_has_root(path &string) bool {
	$if windows {
		return path_components(path, true).rooted
	}
	return path.starts_with('/')
}

// Rust split_whitespace includes Unicode White_Space, including non-ASCII
// separators. Keep this normalization independent of the shell parser.
fn unicode_words(text &string) []string {
	mut result := []string{}
	mut word := []rune{}
	for ch in text.runes() {
		if ch in [rune(9), 10, 11, 12, 13, 32, 133, 160, 5760, 8232, 8233, 8239, 8287, 12288] || (ch >= 8192 && ch <= 8202) {
			if word.len > 0 {
				result << word.string()
				word = []rune{}
			}
		} else {
			word << ch
		}
	}
	if word.len > 0 { result << word.string() }
	return result
}
