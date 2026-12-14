// SPDX-License-Identifier: GPL-3.0-or-later
// Shared toolbar controls from crates/search/src/search.rs.
module search

pub enum Action {
	focus_search
	select_next_match
	select_previous_match
	toggle_case_sensitive
	toggle_include_ignored
	/// Toggles whole word matching.
	toggle_whole_word
	/// Toggles regular expression mode.
	toggle_regex
	/// Toggles the replace interface.
	toggle_replace
	/// Toggles searching within selection only.
	toggle_selection
	/// Selects all search matches.
	select_all_matches
	/// Navigates to the next query in search history.
	next_history_query
	/// Navigates to the previous query in search history.
	previous_history_query
	/// Replaces all matches.
	replace_all
	/// Replaces the next match.
	replace_next
}

pub enum SearchOption as u8 {
	whole_word
	case_sensitive
	include_ignored
	regex
	one_match_per_line
	/// If set, reverse direction when finding the active match
	backwards
}

pub const all_bits = u8(0x3f)

pub enum SearchSource {
	/// Dispatches the toggle action from the button's focus handle. Only use this when the
	/// action handlers are on that focus handle's dispatch path, as workspace-level handlers
	/// resolve the active pane before a click in another pane has activated it.
	buffer
	buffer_search_bar
	project
}

pub fn (source SearchSource) discriminant() u32 { return u32(source) }

pub fn (option SearchOption) as_options() u8 { return u8(1) << u8(option) }

pub fn (option SearchOption) label() string {
	return match option {
		.whole_word { 'Match Whole Words' }
		.case_sensitive { 'Match Case Sensitivity' }
		.include_ignored { 'Also search files ignored by configuration' }
		.regex { 'Use Regular Expressions' }
		.one_match_per_line { 'One Match Per Line' }
		.backwards { 'Search Backwards' }
	}
}

pub fn (option SearchOption) icon() string {
	return match option {
		.whole_word { 'whole_word' }
		.case_sensitive { 'case_sensitive' }
		.include_ignored { 'file_ignored' }
		.regex { 'regex' }
		else { panic('${option} is not a named SearchOption') }
	}
}

pub fn (option SearchOption) to_toggle_action() Action {
	return match option {
		.whole_word { .toggle_whole_word }
		.case_sensitive { .toggle_case_sensitive }
		.include_ignored { .toggle_include_ignored }
		.regex { .toggle_regex }
		else { panic('${option} is not a toggle action') }
	}
}

pub struct Button implements Owned {
pub:
	label string
	icon string
	action Action
	source SearchSource
	focus u64
	bits u8
	toggled bool
}

pub fn (option SearchOption) as_button(active u8, source SearchSource, focus u64) Button {
	bits := option.as_options()
	return Button{label: option.label(), icon: option.icon(), action: option.to_toggle_action(),
		source: source, focus: focus, bits: bits, toggled: active & bits != 0}
}

pub fn (button &Button) id() string { return '${button.label}:${button.source.discriminant()}' }

pub interface Target {
mut:
	focus(handle u64)
	dispatch(action Action)
	toggle_buffer(bits u8)
	toggle_project(bits u8)
}

pub fn (button &Button) click(mut target Target) {
	if button.source != .project { target.focus(button.focus) }
	match button.source {
		.buffer { target.dispatch(button.action) }
		.buffer_search_bar { target.toggle_buffer(button.bits) }
		.project { target.toggle_project(button.bits) }
	}
}
