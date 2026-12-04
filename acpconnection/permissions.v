// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub enum PermissionOptionKind {
	allow_once
	allow_always
	reject_once
	reject_always
	other
}

pub struct PermissionOption implements Owned {
pub:
	option_id SharedText
	name      SharedText
	kind      PermissionOptionKind
	// Keeps an imported open-enum extension intact.
	extension_kind string
}

pub struct PermissionOptionChoice implements Owned {
pub:
	allow        PermissionOption
	deny         PermissionOption
	sub_patterns []string
}

pub struct TerminalPermissionParams implements Owned {
pub:
	patterns []string
}

pub struct SelectedPermissionOutcome implements Owned {
pub:
	option_id      SharedText
	kind           PermissionOptionKind
	extension_kind string
	terminal       []TerminalPermissionParams
}

pub fn (choice &PermissionOptionChoice) label() SharedText { return choice.allow.name.clone() }

pub fn (choice &PermissionOptionChoice) build_outcome(is_allow bool) SelectedPermissionOutcome {
	option := if is_allow { &choice.allow } else { &choice.deny }
	mut terminal := []TerminalPermissionParams{}
	if choice.sub_patterns.len > 0 {
		terminal << TerminalPermissionParams{ patterns: choice.sub_patterns.clone() }
	}
	return SelectedPermissionOutcome{
		option_id:      option.option_id.clone()
		kind:           option.kind
		extension_kind: option.extension_kind.clone()
		terminal:       terminal
	}
}

pub struct PermissionPattern implements Owned {
pub:
	pattern      string
	display_name string
}

pub enum PermissionOptionsKind {
	flat
	dropdown
	dropdown_with_patterns
}

pub struct PermissionOptions implements Owned {
pub:
	kind      PermissionOptionsKind
	options   []PermissionOption
	choices   []PermissionOptionChoice
	patterns  []PermissionPattern
	tool_name string
}

pub fn (options &PermissionOptions) is_empty() bool {
	return match options.kind {
		.flat { options.options.len == 0 }
		.dropdown, .dropdown_with_patterns { options.choices.len == 0 }
	}
}

pub fn (options &'a PermissionOptions) option_for_id['a](id &SharedText) ?&'a PermissionOption {
	match options.kind {
		.flat {
			for i in 0 .. options.options.len {
				if options.options[i].option_id.equals(id) { return &options.options[i] }
			}
		}
		.dropdown, .dropdown_with_patterns {
			for i in 0 .. options.choices.len {
				if options.choices[i].allow.option_id.equals(id) {
					return &options.choices[i].allow
				}
				if options.choices[i].deny.option_id.equals(id) { return &options.choices[i].deny }
			}
		}
	}
	return none
}

pub fn (options &'a PermissionOptions) first_option_of_kind['a](kind PermissionOptionKind) ?&'a PermissionOption {
	match options.kind {
		.flat {
			for i in 0 .. options.options.len {
				if options.options[i].kind == kind { return &options.options[i] }
			}
		}
		.dropdown, .dropdown_with_patterns {
			for i in 0 .. options.choices.len {
				if options.choices[i].allow.kind == kind { return &options.choices[i].allow }
				if options.choices[i].deny.kind == kind { return &options.choices[i].deny }
			}
		}
	}
	return none
}

pub fn (options &PermissionOptions) allow_once_option_id() ?SharedText {
	option := options.first_option_of_kind(.allow_once) or { return none }
	return option.option_id.clone()
}

pub fn (options &PermissionOptions) deny_once_option_id() ?SharedText {
	option := options.first_option_of_kind(.reject_once) or { return none }
	return option.option_id.clone()
}

pub fn (options &PermissionOptions) build_outcome_for_checked_patterns(checked_indices []u64, is_allow bool) ?SelectedPermissionOutcome {
	if options.kind != .dropdown_with_patterns {
		$if !prod {
			assert false, 'build_outcome_for_checked_patterns called on non-DropdownWithPatterns'
		}
		return none
	}
	mut patterns := []string{}
	for i in 0 .. options.patterns.len {
		if u64(i) in checked_indices { patterns << options.patterns[i].pattern.clone() }
	}
	if patterns.len == 0 { return none }
	if options.choices.len == 0 { return none }
	option := if is_allow { &options.choices[0].allow } else { &options.choices[0].deny }
	return SelectedPermissionOutcome{
		option_id:      option.option_id.clone()
		kind:           option.kind
		extension_kind: option.extension_kind.clone()
		terminal:       [TerminalPermissionParams{ patterns: patterns }]
	}
}
