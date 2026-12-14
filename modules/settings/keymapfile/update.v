// SPDX-License-Identifier: GPL-3.0-or-later
module keymapfile

pub fn (target &KeybindUpdateTarget['a]) action_value['a]() !JsonValue {
	return target_action_value(target.action_name, target.action_arguments, target.has_action_arguments)
}

pub fn (target &OwnedKeybindUpdateTarget) action_value() !JsonValue {
	return target_action_value(&target.action_name, &target.action_arguments, target.has_action_arguments)
}

fn target_action_value(action_name &string, action_arguments &string, has_action_arguments bool) !JsonValue {
	if *action_name == no_action_name { return json_null() }
	name := json_string(action_name.clone())
	if has_action_arguments && action_arguments.len > 0 {
		args := parse_json(action_arguments, false) or { return error('Failed to parse action arguments as JSON: ${err.msg()}') }
		return json_array([name, args])
	}
	return name
}

// BEGIN keymap_file adapted L1386
// The reason use `Host.unparse_keystroke(&stroke, os)` instead of an inner-only keystroke formatter
// END keymap_file adapted
// BEGIN keymap_file adapted L1387
// here is that, we want the user to use `ctrl-shift-4` instead of `ctrl-$`
// END keymap_file adapted
// BEGIN keymap_file adapted L1388
// by default on Windows.
// END keymap_file adapted
pub fn (target &KeybindUpdateTarget['a]) keystrokes_unparsed['a](os OperatingSystem, cx &Host) string {
	return target_keystrokes_unparsed(target.keystrokes, os, cx)
}

pub fn (target &OwnedKeybindUpdateTarget) keystrokes_unparsed(os OperatingSystem, cx &Host) string {
	return target_keystrokes_unparsed(&target.keystrokes, os, cx)
}

fn target_keystrokes_unparsed(keystrokes &[]Keystroke, os OperatingSystem, cx &Host) string {
	mut parts := []string{}
	for stroke in *keystrokes { parts << cx.unparse_keystroke(&stroke, os) }
	// KeybindingKeystroke::unparse includes Windows key-position behavior, e.g.
	// ctrl-shift-4 instead of ctrl-$; inner Keystroke::unparse is not substituted.
	return parts.join(' ')
}

pub fn (target &KeybindUpdateTarget['a]) telemetry_string['a](os OperatingSystem, cx &Host) string {
	return target_telemetry_string(target.context, target.has_context, target.keystrokes,
		target.action_name, target.action_arguments, target.has_action_arguments, os, cx)
}

pub fn (target &OwnedKeybindUpdateTarget) telemetry_string(os OperatingSystem, cx &Host) string {
	return target_telemetry_string(&target.context, target.has_context, &target.keystrokes,
		&target.action_name, &target.action_arguments, target.has_action_arguments, os, cx)
}

fn target_telemetry_string(context_text &string, has_context bool, keystrokes &[]Keystroke,
	action_name &string, action_arguments &string, has_action_arguments bool, os OperatingSystem, cx &Host) string {
	context := if has_context { context_text.clone() } else { 'global'.to_owned() }
	arguments_text := if has_action_arguments {
		action_arguments.clone()
	} else {
		'none'.to_owned()
	}
	return 'action_name: ${*action_name}, context: ${context}, action_arguments: ${arguments_text}, keystrokes: ${target_keystrokes_unparsed(keystrokes, os, cx)}'
}

fn snapshot_update_target['a](target &KeybindUpdateTarget['a]) OwnedKeybindUpdateTarget {
	return OwnedKeybindUpdateTarget{
		context: target.context.clone()
		has_context: target.has_context
		keystrokes: target.keystrokes.clone()
		action_name: target.action_name.clone()
		action_arguments: target.action_arguments.clone()
		has_action_arguments: target.has_action_arguments
	}
}

pub fn add_operation['a](source KeybindUpdateTarget['a]) KeybindUpdateOperation {
	return KeybindUpdateOperation{ kind: .add, source: snapshot_update_target(&source), target: snapshot_update_target(&source), from: snapshot_update_target(&source) }
}

// BEGIN keymap_file adapted L1294
// Describes the keybind to create
// END keymap_file adapted
// BEGIN keymap_file adapted L1296
// Describes the keybind to remove
// END keymap_file adapted
pub fn replace_operation['a](source KeybindUpdateTarget['a], target KeybindUpdateTarget['a], target_source KeybindSource) KeybindUpdateOperation {
	return KeybindUpdateOperation{ kind: .replace, source: snapshot_update_target(&source), target: snapshot_update_target(&target), from: snapshot_update_target(&target), target_keybind_source: target_source }
}

pub fn remove_operation['a](target KeybindUpdateTarget['a], target_source KeybindSource) KeybindUpdateOperation {
	return KeybindUpdateOperation{ kind: .remove, source: snapshot_update_target(&target), target: snapshot_update_target(&target), from: snapshot_update_target(&target), target_keybind_source: target_source }
}

pub fn (operation &KeybindUpdateOperation) clone() KeybindUpdateOperation {
	return clone_update_operation(operation)
}

fn clone_update_operation(operation &KeybindUpdateOperation) KeybindUpdateOperation {
	return KeybindUpdateOperation{
		kind: operation.kind
		source: operation.source.clone()
		target: operation.target.clone()
		from: operation.from.clone()
		has_from: operation.has_from
		target_keybind_source: operation.target_keybind_source
	}
}

// BEGIN keymap_file adapted L1315
// The keybind that is created
// END keymap_file adapted
// BEGIN keymap_file adapted L1317
// The keybinding that was removed
// END keymap_file adapted
// BEGIN keymap_file adapted L1319
// The source of the keybinding
// END keymap_file adapted
pub fn (operation &KeybindUpdateOperation) generate_telemetry(os OperatingSystem, cx &Host) Telemetry {
	return operation_telemetry(operation, os, cx)
}

fn operation_telemetry(operation &KeybindUpdateOperation, os OperatingSystem, cx &Host) Telemetry {
	new_binding := if operation.kind == .remove {
		'null'.to_owned()
	} else {
		operation.source.telemetry_string(os, cx)
	}
	removed_binding := if operation.kind == .add {
		'null'.to_owned()
	} else {
		operation.target.telemetry_string(os, cx)
	}
	source := if operation.kind == .add {
		'null'.to_owned()
	} else {
		operation.target_keybind_source.name().to_owned()
	}
	return Telemetry{ new_binding: new_binding, removed_binding: removed_binding, source: source }
}

pub fn (kind BindingKind) key_path() string {
	return if kind == .binding { 'bindings' } else { 'unbind' }
}

pub fn (location &BindingLocation) is_only_entry_in_section(keymap &KeymapFile) bool {
	section := &keymap.section_entries[location.index]
	return section.binding_entries.len + section.unbindings.len == 1
}

// BEGIN keymap_file adapted L1225
// Compares a keymap file entry's action value against the target action
// END keymap_file adapted
// BEGIN keymap_file adapted L1226
// value. The target is built from a loaded binding's canonical action
// END keymap_file adapted
// BEGIN keymap_file adapted L1227
// name, while the file entry may still use a deprecated alias.
// END keymap_file adapted
pub fn action_value_matches_target(action &JsonValue, target &JsonValue, deprecated_aliases &map[string]string) bool {
	if action.equals(target) { return true }
	parsed := parse_action_value(action) or { return false }
	if parsed == .null_value { return false }
	preferred := deprecated_aliases[*action_name_ref(action)] or { return false }
	target_parsed := parse_action_value(target) or { return false }
	if target_parsed == .null_value || *action_name_ref(target) != preferred || (parsed == .array_value) != (target_parsed == .array_value) {
		return false
	}
	return parsed != .array_value || action_input_ref(action).equals(action_input_ref(target))
}

fn contexts_equal(left &string, right &string, cx &Host) bool {
	mut left_valid := true
	left_predicate := cx.parse_predicate(left) or {
		left_valid = false
		ContextPredicate{}
	}
	mut right_valid := true
	right_predicate := cx.parse_predicate(right) or {
		right_valid = false
		ContextPredicate{}
	}
	return left_valid == right_valid && (!left_valid || left_predicate.canonical == right_predicate.canonical)
}

fn find_binding(keymap &KeymapFile, target &OwnedKeybindUpdateTarget, target_action &JsonValue, cx &Host, deprecated_aliases &map[string]string, os OperatingSystem) ?BindingLocation {
	empty := ''.to_owned()
	context := if target.has_context { &target.context } else { &empty }
	for index in 0 .. keymap.section_entries.len {
		section := &keymap.section_entries[index]
		if !contexts_equal(&section.context, context, cx) { continue }
		if location := find_binding_in_entries(&section.binding_entries, .binding, index, target, target_action, cx, deprecated_aliases, os) {
			return location
		}
		if location := find_binding_in_entries(&section.unbindings, .unbind, index, target, target_action, cx, deprecated_aliases, os) {
			return location
		}
	}
	return none
}

fn find_binding_in_entries(entries &[]BindingEntry, kind BindingKind, index int, target &OwnedKeybindUpdateTarget, target_action &JsonValue, cx &Host, deprecated_aliases &map[string]string, os OperatingSystem) ?BindingLocation {
	for i in 0 .. entries.len {
		entry := &(*entries)[i]
		keystrokes := cx.parse_keystrokes(&entry.keystrokes, os) or { continue }
		if keystrokes.len != target.keystrokes.len { continue }
		mut matches := true
		for j in 0 .. keystrokes.len {
			if !cx.should_match(&keystrokes[j], &target.keystrokes[j]) {
				matches = false
				break
			}
		}
		if !matches || !action_value_matches_target(&entry.action, target_action, deprecated_aliases) {
			continue
		}
		return BindingLocation{ index: index, kind: kind, keystrokes_str: entry.keystrokes.clone() }
	}
	return none
}

fn apply_text_edit(contents string, edit TextEdit) !string {
	if edit.start < 0 || edit.end < edit.start || edit.end > contents.len {
		return error('settings_json adapter returned an invalid edit range')
	}
	return contents[..edit.start] + edit.replacement + contents[edit.end..]
}

fn replace_binding(contents string, location &BindingLocation, value &JsonValue, has_value bool, new_key &string, has_new_key bool, tab_size int, cx &Host) !string {
	path := [location.kind.key_path(), location.keystrokes_str.clone()]
	edit := cx.replace_json(&contents, &path, value, has_value, new_key, has_new_key, location.index, tab_size)!
	return apply_text_edit(contents, edit)
}

fn append_binding(contents string, target &OwnedKeybindUpdateTarget, unbind bool, use_key_equivalents bool, tab_size int, os OperatingSystem, cx &Host) !string {
	mut value := json_object()
	if target.has_context { value.put('context', json_string(target.context.clone())) }
	if use_key_equivalents { value.put('use_key_equivalents', json_bool(true)) }
	mut bindings := json_object()
	bindings.put(target.keystrokes_unparsed(os, cx), target.action_value()!)
	value.put(if unbind { 'unbind' } else { 'bindings' }, bindings)
	edit := cx.append_json(&contents, &value, tab_size)!
	return apply_text_edit(contents, edit)
}

// BEGIN keymap_file adapted L893
// When replacing or removing a non-user binding, we may need to write an unbind entry
// END keymap_file adapted
// BEGIN keymap_file adapted L894
// to suppress the original default binding.
// END keymap_file adapted
// BEGIN keymap_file adapted L898
// if trying to replace a keybinding that is not user-defined, treat it as an add operation
// END keymap_file adapted
// BEGIN keymap_file adapted L912
// if trying to remove a keybinding that is not user-defined, treat it as creating an
// END keymap_file adapted
// BEGIN keymap_file adapted L913
// unbind entry for the removed action
// END keymap_file adapted
// BEGIN keymap_file adapted L923
// Sanity check that keymap contents are valid, even though we only use it for Replace.
// END keymap_file adapted
// BEGIN keymap_file adapted L924
// We don't want to modify the file if it's invalid.
// END keymap_file adapted
// BEGIN keymap_file adapted L986
// if we are only changing the keybinding (common case)
// END keymap_file adapted
// BEGIN keymap_file adapted L987
// not the context, etc. Then just update the binding in place
// END keymap_file adapted
// BEGIN keymap_file adapted L1004
// if we are replacing the only binding in the section,
// END keymap_file adapted
// BEGIN keymap_file adapted L1005
// just update the section in place, updating the context
// END keymap_file adapted
// BEGIN keymap_file adapted L1006
// and the binding
// END keymap_file adapted
// BEGIN keymap_file adapted L1032
// if we are replacing one of multiple bindings in a section
// END keymap_file adapted
// BEGIN keymap_file adapted L1033
// with a context change, remove the existing binding from the
// END keymap_file adapted
// BEGIN keymap_file adapted L1034
// section, then treat this operation as an add operation of the
// END keymap_file adapted
// BEGIN keymap_file adapted L1035
// new binding with the updated context.
// END keymap_file adapted
pub fn update_keybinding(operation KeybindUpdateOperation, keymap_contents string, tab_size int, cx &Host, deprecated_aliases &map[string]string, os OperatingSystem) !string {
	mut contents := keymap_contents
	mut kind := operation.kind
	mut has_from := operation.has_from
	mut from := operation.from.clone()
	source := operation.source.clone()
	target := operation.target.clone()
	mut suppression_unbind := false
	// Editing a default creates a user binding. Suppress its original key only
	// when the keys changed; removing a default always writes an unbind entry.
	if kind == .replace && operation.target_keybind_source != .user {
		suppression_unbind = target.keystrokes_unparsed(os, cx) != source.keystrokes_unparsed(os, cx)
		kind = .add
		has_from = true
		from = target.clone()
	} else if kind == .remove && operation.target_keybind_source != .user {
		suppression_unbind = true
	}
	// Validate before any mutation, including Add/Remove paths.
	keymap := parse(&contents) or { return error('Failed to parse keymap: ${err.msg()}') }
	empty := ''.to_owned()
	null := json_null()
	if kind == .remove && operation.target_keybind_source == .user {
		target_action := target.action_value() or { return error('Failed to generate target action JSON value: ${err.msg()}') }
		location := find_binding(&keymap, &target, &target_action, cx, deprecated_aliases, os) or { return error('Failed to find keybinding to remove') }
		if location.is_only_entry_in_section(&keymap) {
			path := []string{}
			edit := cx.replace_json(&contents, &path, &null, false, &empty, false, location.index, tab_size)!
			return apply_text_edit(contents, edit)
		}
		return replace_binding(contents, &location, &null, false, &empty, false, tab_size, cx)
	}
	if kind == .replace {
		target_action := target.action_value() or { return error('Failed to generate target action JSON value: ${err.msg()}') }
		source_action := source.action_value() or { return error('Failed to generate source action JSON value: ${err.msg()}') }
		if location := find_binding(&keymap, &target, &target_action, cx, deprecated_aliases, os) {
			new_key := source.keystrokes_unparsed(os, cx)
			if target.has_context == source.has_context && (!target.has_context || target.context == source.context) {
				return replace_binding(contents, &location, &source_action, true, &new_key, true, tab_size, cx)
			} else if location.is_only_entry_in_section(&keymap) {
				contents = replace_binding(contents, &location, &source_action, true, &new_key, true, tab_size, cx)!
				path := ['context']
				context_value := json_string(source.context.clone())
				edit := cx.replace_json(&contents, &path, &context_value, source.has_context, &empty, false, location.index, tab_size)!
				return apply_text_edit(contents, edit)
			} else {
				contents = replace_binding(contents, &location, &null, false, &empty, false, tab_size, cx)!
				kind = .add
				has_from = true
				from = target.clone()
			}
		} else {
			message := 'Failed to find keybinding to update `${target.keystrokes_unparsed(os, cx)} -> ${target_action.str()}` creating new binding for `${source.keystrokes_unparsed(os, cx)} -> ${source_action.str()}` instead'
			cx.log_warning(&message)
			kind = .add
			has_from = true
			from = target.clone()
		}
	}
	if kind == .add {
		mut use_key_equivalents := false
		if has_from {
			mut parsed := true
			action := from.action_value() or {
				message := 'Failed to serialize action value. `use_key_equivalents` on new keybinding may be incorrect: ${err.msg()}'
				cx.log_warning(&message)
				parsed = false
				json_null()
			}
			if parsed {
				if location := find_binding(&keymap, &from, &action, cx, deprecated_aliases, os) {
					use_key_equivalents = keymap.section_entries[location.index].use_key_equivalents
				}
			}
		}
		contents = append_binding(contents, &source, false, use_key_equivalents, tab_size, os, cx)!
	}
	if suppression_unbind {
		contents = append_binding(contents, &target, true, false, tab_size, os, cx)!
	}
	return contents
}
