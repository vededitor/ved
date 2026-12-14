// SPDX-License-Identifier: GPL-3.0-or-later
module keymapfile

// BEGIN keymap_file adapted L1466
// Runs a sequence of actions. Does not wait for asynchronous actions to complete before running
// END keymap_file adapted
// BEGIN keymap_file adapted L1467
// the next action. Currently only works in workspace windows.
// END keymap_file adapted
// BEGIN keymap_file adapted L1468
//
// END keymap_file adapted
// BEGIN keymap_file adapted L1469
// This action is special-cased in keymap parsing to allow it to access the borrowed `Host` while parsing, so
// END keymap_file adapted
// BEGIN keymap_file adapted L1470
// that it can parse its input actions.
// END keymap_file adapted
pub fn build_sequence(value JsonValue, cx &Host) !Action {
	if value.kind != .array_value { return sequence_expected_array_error() }
	mut actions := []Action{}
	for index, item in value.children {
		wrapped := KeymapAction{ value: item.clone() }
		built := build_keymap_action(&wrapped, cx) or {
			return ActionBuildError{ name: sequence_name, detail: 'error at sequence index ${index}: ${err.msg()}' }
		}
		actions << built.action
	}
	return Action{ kind: .sequence, name: sequence_name, children: actions }
}

pub fn sequence_expected_array_error() ActionBuildError {
	return ActionBuildError{ name: sequence_name, detail: 'expected array of actions' }
}

pub fn (action &Action) sequence_action_name() string { return sequence_name_for_type() }

pub fn sequence_name_for_type() string { return sequence_name }

pub fn (action &Action) partial_eq(other &Action, cx &Host) bool {
	if action.kind != .sequence || other.kind != .sequence {
		return cx.actions_equal(action, other)
	}
	if action.children.len != other.children.len { return false }
	for i in 0 .. action.children.len {
		if !action.children[i].partial_eq(&other.children[i], cx) { return false }
	}
	return true
}

pub fn (action &Action) boxed_clone(cx &Host) Action {
	if action.kind != .sequence { return cx.clone_action(action) }
	mut children := []Action{}
	for child in action.children { children << child.boxed_clone(cx) }
	return Action{ kind: .sequence, name: sequence_name, children: children }
}

pub fn sequence_build(_ JsonValue) !Action {
	return error('${sequence_name} cannot be built directly')
}

pub fn sequence_action_json_schema() ?JsonValue {
	mut value := json_object()
	value.put('type', json_string('array'))
	mut reference := json_object()
	reference.put(r'$ref', json_string('#/$defs/KeymapAction'))
	value.put('items', reference)
	return value
}

pub fn sequence_deprecated_aliases() []string { return []string{} }

pub fn sequence_deprecation_message() ?string { return none }

pub fn sequence_documentation() ?string {
	return 'Runs a sequence of actions.\n\nNOTE: This does **not** wait for asynchronous actions to complete before running the next action.'
}

pub fn (source KeybindSource) name() string {
	return match source {
		.user { 'User' }
		.vim { 'Vim' }
		.base { 'Base' }
		.defaults { 'Default' }
		.unknown { 'Unknown' }
	}
}

pub fn (source KeybindSource) meta() u32 { return u32(source) }

pub fn source_from_meta(index u32) KeybindSource {
	return match index {
		0 { .user }
		1 { .vim }
		2 { .base }
		3 { .defaults }
		else { .unknown }
	}
}

pub fn source_from(index u32) KeybindSource { return source_from_meta(index) }

pub fn meta_from(source KeybindSource) u32 { return source.meta() }

// The native register_action macro consumes this metadata during application
// registration. Its factory still routes sequence building through Host.
pub fn sequence_registration() ActionRegistration {
	return ActionRegistration{ name: sequence_name, schema: sequence_action_json_schema(), documentation: sequence_documentation(), deprecated_aliases: sequence_deprecated_aliases(), deprecation_message: sequence_deprecation_message() }
}
