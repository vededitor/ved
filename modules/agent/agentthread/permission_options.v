// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub fn new_tool_permission_context(tool_name string, input_values []string) ToolPermissionContext {
	return ToolPermissionContext{ tool_name: tool_name, input_values: input_values, scope: .tool_input }
}

pub fn symlink_target_permission_context(tool_name string, target_paths []string) ToolPermissionContext {
	return ToolPermissionContext{ tool_name: tool_name, input_values: target_paths, scope: .symlink_target }
}

pub fn (context ToolPermissionContext) for_agent_skills() ToolPermissionContext {
	mut result := context.clone()
	result.scope = .agent_skills
	return result
}

fn permission_choice(label string, allow_id string, deny_id string, allow_kind PermissionOptionKind, deny_kind PermissionOptionKind, patterns []string) PermissionOptionChoice {
	return PermissionOptionChoice{
		allow:        PermissionOption{ option_id: allow_id, name: label.clone(), kind: allow_kind }
		deny:         PermissionOption{ option_id: deny_id, name: label, kind: deny_kind }
		sub_patterns: patterns
	}
}

fn permission_once_options(allow_label string, deny_label string) PermissionOptions {
	return PermissionOptions{
		kind: .flat
		flat: [
			PermissionOption{ option_id: 'allow', name: allow_label, kind: .allow_once },
			PermissionOption{ option_id: 'deny', name: deny_label, kind: .reject_once },
		]
	}
}

fn (context &ToolPermissionContext) extract_for_value(value string, dependencies &PermissionDependencies) !ExtractedPermissionPattern {
	kind := match context.tool_name {
		'terminal' { PermissionPatternKind.terminal }
		'copy_path', 'move_path', 'edit_file', 'write_file', 'delete_path', 'create_directory' {
			PermissionPatternKind.path
		}
		'fetch' { PermissionPatternKind.url }
		else { return ExtractedPermissionPattern{} }
	}
	return dependencies.extract_permission_pattern(kind, value)
}

// Canonical permission-option generation. Terminal always-rules require a shell
// with POSIX-style chaining: every command in `cargo build && rm -rf /` must be
// checked, rather than trusting a pattern matching only the first command.
// The shell adapter preserves support for POSIX, Fish 3+, Pwsh 7+, Cmd, Xonsh,
// Csh and Tcsh, and rejection for Nushell, Elvish and Rc.
pub fn (context &ToolPermissionContext) build_permission_options(dependencies &PermissionDependencies) !PermissionOptions {
	if context.scope == .symlink_target { return permission_once_options('Yes', 'No') }
	// Skills always prompt, so offer only once-only allow/deny.
	if context.scope == .agent_skills { return permission_once_options('Allow', 'Deny') }
	// Check whether the user's shell supports POSIX-like command chaining.
	supports_always := if context.tool_name == 'terminal' {
		dependencies.system_shell_supports_posix_chaining()!
	} else {
		true
	}
	// Multiple pipeline commands have individually selectable patterns.
	if context.tool_name == 'terminal' && supports_always && context.input_values.len > 0 {
		patterns := dependencies.all_terminal_patterns(context.input_values[0])!
		if patterns.len > 1 {
			return PermissionOptions{
				kind:      .dropdown_with_patterns
				tool_name: context.tool_name.clone()
				patterns:  patterns
				choices:   [
					permission_choice('Always for ${context.tool_name.replace('_', ' ')}', 'always_allow:${context.tool_name}', 'always_deny:${context.tool_name}', .allow_always, .reject_always, []),
					permission_choice('Only this time', 'allow', 'deny', .allow_once, .reject_once, []),
				]
			}
		}
	}
	// Only offer a pattern-specific choice when every input has the same pattern.
	mut extracted := ExtractedPermissionPattern{}
	if context.input_values.len > 0 {
		extracted = context.extract_for_value(context.input_values[0], dependencies)!
		for value in context.input_values[1..] {
			next := context.extract_for_value(value, dependencies)!
			if !permission_optional_strings_equal(next.pattern, extracted.pattern) {
				extracted = ExtractedPermissionPattern{}
				break
			}
		}
	}
	mut choices := []PermissionOptionChoice{}
	if supports_always {
		choices << permission_choice('Always for ${context.tool_name.replace('_', ' ')}', 'always_allow:${context.tool_name}', 'always_deny:${context.tool_name}', .allow_always, .reject_always, [])
		if pattern := extracted.pattern {
			if display := extracted.display {
				label := if context.tool_name == 'terminal' {
					'Always for `${display}` commands'
				} else {
					'Always for `${display}`'
				}
				choices << permission_choice(label, 'always_allow:${context.tool_name}', 'always_deny:${context.tool_name}', .allow_always, .reject_always, [pattern])
			}
		}
	}
	choices << permission_choice('Only this time', 'allow', 'deny', .allow_once, .reject_once, [])
	return PermissionOptions{ kind: .dropdown, choices: choices }
}

fn permission_optional_strings_equal(a ?string, b ?string) bool {
	if av := a {
		if bv := b { return av == bv }
		return false
	}
	return b == none
}

pub fn ensure_tool_call_authorization_not_interrupted(outcome &SelectedPermissionOutcome) ! {
	if outcome.option_id == follow_up_permission_denied_option_id {
		return error(tool_call_interrupted_by_follow_up_message)
	}
}

pub fn auto_resolve_permission_outcome(options &PermissionOptions, is_allow bool) !SelectedPermissionOutcome {
	kind := if is_allow {
		PermissionOptionKind.allow_once
	} else {
		PermissionOptionKind.reject_once
	}
	if options.kind == .flat {
		for option in options.flat {
			if option.kind == kind {
				return SelectedPermissionOutcome{ option_id: option.option_id.clone(), kind: option.kind }
			}
		}
	} else {
		for choice in options.choices {
			if choice.allow.kind == kind {
				return SelectedPermissionOutcome{ option_id: choice.allow.option_id.clone(), kind: choice.allow.kind }
			}
			if choice.deny.kind == kind {
				return SelectedPermissionOutcome{ option_id: choice.deny.option_id.clone(), kind: choice.deny.kind }
			}
		}
	}
	return error('permission prompt has no auto-resolution option')
}
