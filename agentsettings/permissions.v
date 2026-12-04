module agentsettings

import sync.arc

pub fn (permissions &ToolPermissions) invalid_patterns() []InvalidRegexPattern {
	mut result := []InvalidRegexPattern{}
	for _, rules in permissions.tools {
		for ix in 0 .. rules.invalid_patterns.len { result << rules.invalid_patterns[ix].clone() }
	}
	return result
}

pub fn (permissions &ToolPermissions) has_invalid_patterns() bool {
	for _, rules in permissions.tools { if rules.invalid_patterns.len > 0 { return true } }
	return false
}

pub fn (regex &CompiledRegex) str() string {
	return 'CompiledRegex { pattern: "${regex.pattern}", case_sensitive: ${regex.case_sensitive} }'
}

pub fn new_compiled_regex(pattern &string, case_sensitive bool) ?CompiledRegex {
	return compiled_regex(pattern, case_sensitive) or { return none }
}

pub fn compiled_regex(pattern &string, case_sensitive bool) !CompiledRegex {
	code := compile_native_regex(pattern, case_sensitive)!
	return CompiledRegex{ pattern: pattern.clone(), case_sensitive: case_sensitive, regex: arc.new(code) }
}

pub fn (regex &CompiledRegex) is_match(input &string) bool {
	code := regex.regex.get()
	return code.is_match(input)
}

pub fn hardcoded_security_rules() HardcodedSecurityRules {
	flags := r'(--[a-zA-Z0-9][-a-zA-Z0-9_]*(=[^\s]*)?\s+|-[a-zA-Z]+\s+)*'
	trailing := r'(\s+--[a-zA-Z0-9][-a-zA-Z0-9_]*(=[^\s]*)?|\s+-[a-zA-Z]+)*\s*'
	paths := [r'/\*?', r'~/?\*?', r'(\$HOME|\$\{HOME\})/?(\*)?', r'\./?\*?', r'\.\./?\*?']
	mut patterns := []CompiledRegex{}
	for path in paths {
		pattern := r'\brm\s+' + flags + r'(--\s+)?' + path + trailing + '$'
		patterns << compiled_regex(&pattern, false) or { panic('hardcoded regex should compile: ${err}') }
	}
	return HardcodedSecurityRules{ terminal_deny: patterns }
}

pub fn check_hardcoded_security_rules(tool_name &string, terminal_tool_name &string, input &string, extracted_commands ?[]string) ?string {
	if *tool_name != *terminal_tool_name { return none }
	rules := hardcoded_security_rules()
	if matches_hardcoded_patterns(input, &rules.terminal_deny) {
		return hardcoded_security_denial_message.to_owned()
	}
	if commands := extracted_commands {
		for command in commands {
			if matches_hardcoded_patterns(&command, &rules.terminal_deny) {
				return hardcoded_security_denial_message.to_owned()
			}
		}
	}
	return none
}

pub fn matches_hardcoded_patterns(command &string, patterns &[]CompiledRegex) bool {
	for pattern in patterns { if pattern.is_match(command) { return true } }
	for expanded in expand_rm_to_single_path_commands(command) {
		for pattern in patterns { if pattern.is_match(&expanded) { return true } }
	}
	return false
}

pub fn expand_rm_to_single_path_commands(command &string) []string {
	parts := command.trim_space().fields()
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
	for path in paths { results << expanded_rm_path(&path, &flags_str) }
	return results
}

// Keep the nested return scope explicit; this also avoids a compiler cleanup
// scope bug for owned temporaries in nested branches followed by continue.
fn expanded_rm_path(path &string, flags &string) string {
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
			if suffix.len > 0 && suffix.starts_with('/') {
				normalized := normalize_path(&suffix)
				if normalized == '/' { return 'rm ${*flags}${prefix}' }
				return 'rm ${*flags}${prefix}${normalized}'
			}
		}
		return 'rm ${*flags}${*path}'
	}
	mut normalized := normalize_path(path)
	if normalized.len == 0 && !path.starts_with('/') { normalized = '.'.to_owned() }
	return 'rm ${*flags}${normalized}'
}

pub fn normalize_path(raw &string) string {
	is_absolute := raw.starts_with('/')
	mut components := []string{}
	for part in raw.split('/') {
		if part.len == 0 || part == '.' { continue }
		if part == '..' {
			if components.len > 0 && components.last() == '..' {
				components << '..'
			} else if components.len > 0 {
				components.delete_last()
			} else if !is_absolute {
				components << '..'
			}
		} else {
			components << part.clone()
		}
	}
	joined := components.join('/')
	return if is_absolute { '/${joined}' } else { joined.clone() }
}

// util.paths.normalize_lexically is an external dependency; this local adapter
// implements its platform-independent lexical contract, including root escape.
fn normalize_grant(raw &string) !string {
	mut components := []string{}
	for part in raw.split('/') {
		if part.len == 0 || part == '.' { continue }
		if part == '..' {
			if components.len == 0 || components.last() == '..' {
				if raw.starts_with('/') { return error('path escapes the filesystem root') }
				components << '..'
			} else {
				components.delete_last()
			}
		} else {
			components << part.clone()
		}
	}
	joined := components.join('/')
	return if raw.starts_with('/') { '/${joined}' } else { joined.clone() }
}

pub fn compile_sandbox_permissions(content ?SandboxPermissionsContent) SandboxPermissions {
	if value := content { return compile_sandbox_content(&value) }
	return default_sandbox_permissions()
}

fn compile_sandbox_content(value &SandboxPermissionsContent) SandboxPermissions {
	mut write_paths := []GrantedWritePath{}
	if entries := value.write_paths {
		for entry in entries {
			requested := normalize_grant(&entry.requested) or { continue }
			mut resolved := ?string(none)
			if raw := entry.resolved { resolved = normalize_grant(&raw) or { continue } }
			insert_granted_subtree(mut write_paths, GrantedWritePath{ requested: requested, resolved: resolved })
		}
	}
	return SandboxPermissions{
		allow_all_hosts:         value.allow_all_hosts or { false }
		network_hosts:           if hosts := value.network_hosts {
			hosts.clone()
		} else {
			[]string{}
		}
		allow_fs_write_all:      value.allow_fs_write_all or { false }
		allow_unsandboxed:       value.allow_unsandboxed or { false }
		write_paths:             write_paths
		warn_confusable_unicode: value.warn_confusable_unicode or { true }
	}
}

fn path_starts_with(path &string, base &string) bool {
	if *path == *base || base.len == 0 { return true }
	return if *base == '/' {
		path.starts_with('/')
	} else {
		path.starts_with(base.trim_right('/') + '/')
	}
}

pub fn insert_granted_subtree(mut subtrees []GrantedWritePath, granted GrantedWritePath) {
	canonical := granted.canonical_or_requested()
	for existing in subtrees {
		previous := existing.canonical_or_requested()
		if path_starts_with(&canonical, &previous) { return }
	}
	mut retained := []GrantedWritePath{}
	for existing in subtrees {
		previous := existing.canonical_or_requested()
		if !path_starts_with(&previous, &canonical) { retained << existing.clone() }
	}
	retained << granted
	subtrees.clear()
	for entry in retained { subtrees << entry.clone() }
}

pub struct CompiledRules implements IClone {
pub:
	compiled []CompiledRegex
	errors   []InvalidRegexPattern
}

pub fn compile_regex_rules(rules []ToolRegexRule, rule_type &string) CompiledRules {
	mut compiled := []CompiledRegex{}
	mut errors := []InvalidRegexPattern{}
	for rule in rules {
		if rule.pattern.len == 0 {
			errors << InvalidRegexPattern{ pattern: rule.pattern.clone(), rule_type: rule_type.clone(), error: 'empty regex patterns are not allowed' }
			continue
		}
		pattern := compiled_regex(&rule.pattern, rule.case_sensitive or { false }) or {
			errors << InvalidRegexPattern{ pattern: rule.pattern.clone(), rule_type: rule_type.clone(), error: err.msg() }
			continue
		}
		compiled << pattern
	}
	return CompiledRules{ compiled: compiled, errors: errors }
}

pub fn compile_tool_permissions(content ?ToolPermissionsContent) ToolPermissions {
	if value := content { return compile_tool_content(&value) }
	return ToolPermissions{}
}

fn compile_tool_content(value &ToolPermissionsContent) ToolPermissions {
	mut tools := map[string]ToolRules{}
	allow_name := 'always_allow'
	deny_name := 'always_deny'
	confirm_name := 'always_confirm'
	for name, content_rules in value.tools {
		allow := compile_regex_rules(content_rules.always_allow.clone(), &allow_name)
		deny := compile_regex_rules(content_rules.always_deny.clone(), &deny_name)
		confirm := compile_regex_rules(content_rules.always_confirm.clone(), &confirm_name)
		mut errors := allow.errors.clone()
		errors << deny.errors.clone()
		errors << confirm.errors.clone()
		for invalid in errors {
			eprintln('Invalid regex pattern in tool_permissions for ${name} tool (${invalid.rule_type}): ${invalid.pattern} - ${invalid.error}')
		}
		tools[name] = ToolRules{ default_mode: content_rules.default_mode, always_allow: allow.compiled.clone(), always_deny: deny.compiled.clone(), always_confirm: confirm.compiled.clone(), invalid_patterns: errors }
	}
	return ToolPermissions{ default_mode: value.default_mode or { ToolPermissionMode.confirm }, tools: tools }
}
