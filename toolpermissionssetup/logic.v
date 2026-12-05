module toolpermissionssetup

/// Parses a string containing backtick-delimited code spans into a `StyledText`
/// with code background highlights applied to each span.
pub fn render_inline_code_markdown(text &string) StyledText {
	mut plain := ''.to_owned()
	mut highlights := []Highlight{}
	mut in_code := false
	mut code_start := 0
	for ch in text.runes() {
		if ch == `\`` {
			if in_code {
				highlights << Highlight{ start: code_start, end: plain.len, background: 'surface_background' }
			} else {
				code_start = plain.len
			}
			in_code = !in_code
		} else {
			plain += ch.str()
		}
	}
	return StyledText{ text: plain, highlights: highlights }
}

pub fn get_tool_rules(tool_name &string, mut host Host) ToolRulesView {
	settings := host.permissions()
	permissions := settings.get()
	if *tool_name !in permissions.tools {
		return ToolRulesView{ default_mode: permissions.default_mode }
	}
	rules := borrow_rules(permissions.tools[*tool_name])
	mut allow := []string{}
	mut deny := []string{}
	mut confirm := []string{}
	mut invalid := []InvalidPatternView{}
	for i in 0 .. rules.always_allow.len { allow << rules.always_allow[i].pattern.clone() }
	for i in 0 .. rules.always_deny.len { deny << rules.always_deny[i].pattern.clone() }
	for i in 0 .. rules.always_confirm.len { confirm << rules.always_confirm[i].pattern.clone() }
	for i in 0 .. rules.invalid_patterns.len { invalid << rules.invalid_patterns[i].clone() }
	return ToolRulesView{ default_mode: rules.default_mode or { permissions.default_mode }, always_allow: allow, always_deny: deny, always_confirm: confirm, invalid_patterns: invalid }
}

fn any_input_matches(rule &CompiledRule, inputs &[]string, mut host Host) bool {
	for i in 0 .. inputs.len { if host.regex_matches(rule.regex.get(), inputs[i]) { return true } }
	return false
}

// For terminal commands, parse chained commands (&&, ||, ;) so the preview
// matches the real permission engine's behavior.
// When parsing fails (extract_commands returns None), the real engine
// ignores always_allow rules, so we track parse success to mirror that.
// The real engine requires ALL commands to match at least one allow
// pattern for the overall verdict to be Allow. Compute that first,
// then show individual patterns with correct override status.
pub fn find_matched_patterns(tool_id &string, input &string, mut host Host) []MatchedPattern {
	settings := host.permissions()
	permissions := settings.get()
	if *tool_id !in permissions.tools { return []MatchedPattern{} }
	rules := borrow_rules(permissions.tools[*tool_id])
	mut matched := []MatchedPattern{}
	parsed := preview_inputs(tool_id, input, mut host)
	inputs := parsed.inputs
	allow_enabled := parsed.allow_enabled
	mut has_deny := false
	mut has_confirm := false
	for i in 0 .. rules.always_deny.len {
		if any_input_matches(&rules.always_deny[i], &inputs, mut host) {
			has_deny = true
			matched << MatchedPattern{ pattern: rules.always_deny[i].pattern.clone(), rule_type: .deny }
		}
	}
	for i in 0 .. rules.always_confirm.len {
		if any_input_matches(&rules.always_confirm[i], &inputs, mut host) {
			has_confirm = true
			matched << MatchedPattern{ pattern: rules.always_confirm[i].pattern.clone(), rule_type: .confirm, is_overridden: has_deny }
		}
	}
	mut all_allowed := inputs.len > 0
	for i in 0 .. inputs.len {
		mut allowed := false
		for j in 0 .. rules.always_allow.len {
			if host.regex_matches(rules.always_allow[j].regex.get(), inputs[i]) {
				allowed = true
				break
			}
		}
		if !allowed {
			all_allowed = false
			break
		}
	}
	for i in 0 .. rules.always_allow.len {
		if any_input_matches(&rules.always_allow[i], &inputs, mut host) {
			matched << MatchedPattern{ pattern: rules.always_allow[i].pattern.clone(), rule_type: .allow, is_overridden: !allow_enabled || has_deny || has_confirm || !all_allowed }
		}
	}
	return matched
}

// ShellKind is only used for terminal tool's hardcoded security rules;
// for other tools, the check returns None immediately.
pub fn evaluate_test_input(tool_id &string, input &string, mut host Host) Decision {
	settings := host.permissions()
	shell := host.system_shell()
	return host.permission_from_input(tool_id, [input.clone()], settings.get(), shell)
}

pub fn decision_to_mode(decision &Decision) ToolPermissionMode { return decision.mode }

pub fn implied_mode_from_patterns(patterns &[]MatchedPattern, default_mode ToolPermissionMode) ToolPermissionMode {
	mut deny := false
	mut confirm := false
	mut allow := false
	for pattern in patterns {
		if pattern.is_overridden { continue }
		match pattern.rule_type {
			.deny { deny = true }
			.confirm { confirm = true }
			.allow { allow = true }
		}
	}
	if deny { return .deny }
	if confirm { return .confirm }
	if allow { return .allow }
	return default_mode
}

pub fn mode_display_label(mode ToolPermissionMode) string {
	return match mode {
		.allow { 'Allow' }
		.deny { 'Deny' }
		.confirm { 'Confirm' }
	}
}

pub fn verdict_color(mode ToolPermissionMode) string {
	return match mode {
		.allow { 'success' }
		.deny { 'error' }
		.confirm { 'warning' }
	}
}

fn trim_text(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && whitespace(runes[start]) { start++ }
	for end > start && whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn whitespace(ch rune) bool {
	return ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)
}

fn borrow_rules(rules &'a ToolRules) &'a ToolRules { return rules }

struct PreviewInputs {
	inputs        []string
	allow_enabled bool
}

fn preview_inputs(tool_id &string, input &string, mut host Host) PreviewInputs {
	if *tool_id == 'terminal' {
		if commands := host.extract_commands(input) {
			return PreviewInputs{ inputs: commands, allow_enabled: true }
		}
		return PreviewInputs{ inputs: [input.clone()], allow_enabled: false }
	}
	return PreviewInputs{ inputs: [input.clone()], allow_enabled: true }
}
