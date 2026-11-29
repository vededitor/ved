// SPDX-License-Identifier: GPL-3.0-or-later
module acpthread

// External connection.rs permission-option contract needed by conversation_view.
// Flat remains the default for the existing ACP transport adapters.
pub enum PermissionOptionsKind {
	flat
	dropdown
	dropdown_with_patterns
}

pub struct PermissionOptionChoice implements IClone {
pub mut:
	allow        PermissionOption
	deny         PermissionOption
	sub_patterns []string
}

pub struct PermissionPattern implements IClone {
pub mut:
	pattern      string
	display_name string
}

pub fn (choice &PermissionOptionChoice) label() string { return choice.allow.name.clone() }

pub fn (choice &PermissionOptionChoice) build_outcome(is_allow bool) SelectedPermissionOutcome {
	option := if is_allow { choice.allow.clone() } else { choice.deny.clone() }
	mut outcome := new_selected_permission(option.id.clone(), option.kind)
	if choice.sub_patterns.len > 0 {
		outcome.params = SelectedPermissionParams{ patterns: choice.sub_patterns.clone() }
	}
	return outcome
}

pub fn (options &PermissionOptions) is_empty() bool {
	return if options.kind == .flat { options.options.len == 0 } else { options.choices.len == 0 }
}

pub fn (options &PermissionOptions) first_option_of_kind(kind PermissionOptionKind) ?PermissionOption {
	if options.kind == .flat {
		for option in options.options {
			if option.kind == kind { return option.clone() }
		}
	} else {
		for choice in options.choices {
			if choice.allow.kind == kind { return choice.allow.clone() }
			if choice.deny.kind == kind { return choice.deny.clone() }
		}
	}
	return none
}

pub fn (options &PermissionOptions) allow_once_option_id() ?string {
	option := options.first_option_of_kind(.allow_once) or { return none }
	return option.id.clone()
}

pub fn (options &PermissionOptions) deny_once_option_id() ?string {
	option := options.first_option_of_kind(.reject_once) or { return none }
	return option.id.clone()
}

pub fn (options &PermissionOptions) build_outcome_for_checked_patterns(checked_indices []int, is_allow bool) ?SelectedPermissionOutcome {
	if options.kind != .dropdown_with_patterns { return none }
	mut checked_patterns := []string{}
	for index, pattern in options.patterns {
		if index in checked_indices { checked_patterns << pattern.pattern.clone() }
	}
	if checked_patterns.len == 0 || options.choices.len == 0 { return none }
	// Use the first choice (the "Always" choice) as the base for the outcome.
	choice := options.choices[0]
	option := if is_allow { choice.allow.clone() } else { choice.deny.clone() }
	return SelectedPermissionOutcome{
		option_id:   option.id.clone()
		option_kind: option.kind
		params:      SelectedPermissionParams{ patterns: checked_patterns }
	}
}
