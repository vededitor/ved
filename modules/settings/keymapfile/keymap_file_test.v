// vtest vflags: -ownership -gc none
module keymapfile

import sync.arc

fn retained_add_operation_scope() KeybindUpdateOperation {
	context := 'Editor'.to_owned()
	name := 'requires'.to_owned()
	arguments := '{"value":1}'.to_owned()
	keys := [Keystroke{canonical: 'ctrl-a'.to_owned(), platform_text: 'ctrl-a'.to_owned()},
		Keystroke{canonical: 'ctrl-b'.to_owned(), platform_text: 'ctrl-b'.to_owned()}]
	return add_operation(KeybindUpdateTarget{context: &context, has_context: true,
		keystrokes: &keys, action_name: &name, action_arguments: &arguments,
		has_action_arguments: true})
}

fn retained_replace_operation_scope() KeybindUpdateOperation {
	old_context := 'Editor'.to_owned()
	new_context := 'Workspace'.to_owned()
	old_name := 'copy'.to_owned()
	new_name := 'requires'.to_owned()
	old_arguments := '{"old":true}'.to_owned()
	new_arguments := '{"new":2}'.to_owned()
	old_keys := [Keystroke{canonical: 'ctrl-a'.to_owned(), platform_text: 'ctrl-a'.to_owned()}]
	new_keys := [Keystroke{canonical: 'ctrl-b'.to_owned(), platform_text: 'ctrl-b'.to_owned()},
		Keystroke{canonical: 'ctrl-c'.to_owned(), platform_text: 'ctrl-c'.to_owned()}]
	return replace_operation(KeybindUpdateTarget{context: &new_context, has_context: true,
		keystrokes: &new_keys, action_name: &new_name, action_arguments: &new_arguments,
		has_action_arguments: true}, KeybindUpdateTarget{context: &old_context, has_context: true,
		keystrokes: &old_keys, action_name: &old_name, action_arguments: &old_arguments,
		has_action_arguments: true}, .user)
}

fn retained_remove_operation_scope() KeybindUpdateOperation {
	context := 'Editor'.to_owned()
	name := 'copy'.to_owned()
	arguments := '{"mode":"old"}'.to_owned()
	keys := [Keystroke{canonical: 'ctrl-a'.to_owned(), platform_text: 'ctrl-a'.to_owned()}]
	return remove_operation(KeybindUpdateTarget{context: &context, has_context: true,
		keystrokes: &keys, action_name: &name, action_arguments: &arguments,
		has_action_arguments: true}, .user)
}

fn test_add_operation_owns_inputs_after_source_scope() {
	host := fixture_host()
	aliases := map[string]string{}
	operation := retained_add_operation_scope()
	copy := operation.clone()
	assert operation.source.keystrokes[0].canonical == 'ctrl-a'
	assert operation.source.keystrokes[1].platform_text == 'ctrl-b'
	assert operation.source.action_arguments == '{"value":1}'
	telemetry := operation.generate_telemetry(.linux, &host)
	assert telemetry.new_binding.contains('requires')
	assert telemetry.new_binding.contains('{"value":1}')
	assert telemetry.new_binding.contains('ctrl-a ctrl-b')
	updated := update_keybinding(operation, '[]'.to_owned(), 2, &host, &aliases, .linux)!
	assert copy.source.action_name == 'requires'
	assert copy.source.keystrokes[1].platform_text == 'ctrl-b'
	updated_copy := update_keybinding(copy, '[]'.to_owned(), 2, &host, &aliases, .linux)!
	assert updated_copy == updated
	file := parse(&updated)!
	assert file.section_entries[0].context == 'Editor'
	assert file.section_entries[0].binding_entries[0].keystrokes == 'ctrl-a ctrl-b'
	assert file.section_entries[0].binding_entries[0].action.str() == '["requires",{"value":1}]'
}

fn test_replace_operation_owns_inputs_after_source_scope() {
	host := fixture_host()
	aliases := map[string]string{}
	operation := retained_replace_operation_scope()
	assert operation.source.context == 'Workspace'
	assert operation.target.action_arguments == '{"old":true}'
	assert operation.from.keystrokes[0].canonical == 'ctrl-a'
	telemetry := operation.generate_telemetry(.linux, &host)
	assert telemetry.new_binding.contains('{"new":2}')
	assert telemetry.removed_binding.contains('{"old":true}')
	content := '[{"context":"Editor","bindings":{"ctrl-a":["copy",{"old":true}]}}]'.to_owned()
	updated := update_keybinding(operation, content, 2, &host, &aliases, .linux)!
	file := parse(&updated)!
	assert file.section_entries.len == 1
	assert file.section_entries[0].context == 'Workspace'
	assert file.section_entries[0].binding_entries[0].keystrokes == 'ctrl-b ctrl-c'
	assert file.section_entries[0].binding_entries[0].action.str() == '["requires",{"new":2}]'
}

fn test_remove_operation_owns_inputs_after_source_scope() {
	host := fixture_host()
	aliases := map[string]string{}
	operation := retained_remove_operation_scope()
	assert operation.target.context == 'Editor'
	assert operation.target.keystrokes[0].platform_text == 'ctrl-a'
	telemetry := operation.generate_telemetry(.linux, &host)
	assert telemetry.new_binding == 'null'
	assert telemetry.removed_binding.contains('{"mode":"old"}')
	content := '[{"context":"Editor","bindings":{"ctrl-a":["copy",{"mode":"old"}],"ctrl-z":"paste"}}]'.to_owned()
	updated := update_keybinding(operation, content, 2, &host, &aliases, .linux)!
	file := parse(&updated)!
	assert file.section_entries[0].binding_entries.len == 1
	assert file.section_entries[0].binding_entries[0].keystrokes == 'ctrl-z'
}

fn retained_binding_location_scope() ?BindingLocation {
	host := fixture_host()
	aliases := map[string]string{}
	content := '[{"context":"Editor","bindings":{"ctrl-a":"copy"}}]'.to_owned()
	file := parse(&content) or { panic(err) }
	target := OwnedKeybindUpdateTarget{context: 'Editor'.to_owned(), has_context: true,
		action_name: 'copy'.to_owned(),
		keystrokes: [Keystroke{canonical: 'ctrl-a'.to_owned(), platform_text: 'ctrl-a'.to_owned()}]}
	action := target.action_value() or { panic(err) }
	return find_binding(&file, &target, &action, &host, &aliases, .linux)
}

fn test_binding_location_owns_key_after_parsed_source_scope() {
	location := retained_binding_location_scope() or { panic('binding not found') }
	assert location.index == 0
	assert location.kind == .binding
	assert location.keystrokes_str == 'ctrl-a'
}

fn fixture_host() Host {
	return Host{ build_action: fixture_action, parse_predicate: fixture_context, load_binding: fixture_binding, parse_keystrokes: fixture_keystrokes, unparse_keystroke: fixture_unparse, replace_json: fixture_replace, append_json: fixture_append, action_name_schema: fixture_action_names, registered_actions: fixture_inventory, action_inventory: fixture_inventory }
}

fn fixture_action(name &string, input &JsonValue, has_input bool) !Action {
	if *name == no_action_name { return Action{ kind: .no_action, name: no_action_name } }
	if *name == unbind_name {
		return Action{ kind: .unbind, name: unbind_name, input: input.clone(), has_input: has_input }
	}
	if *name !in ['copy', 'paste', 'requires'] {
		return ActionBuildError{ name: name.clone(), not_found: true }
	}
	if *name == 'requires' && !has_input {
		return ActionBuildError{ name: name.clone(), detail: 'missing data' }
	}
	return Action{ name: name.clone(), type_id: 1, input: input.clone(), has_input: has_input }
}

fn fixture_context(text &string) !ContextPredicate {
	if text.contains('bad(') { return error('invalid predicate') }
	return ContextPredicate{ canonical: text.replace(' ', '') }
}

fn fixture_keystrokes(text &string, _ OperatingSystem) ![]Keystroke {
	mut values := []Keystroke{}
	for part in text.split(' ') {
		if part.len == 0 { continue }
		if part == 'invalid!' {
			return InvalidKeystrokeError{ keystroke: part.clone(), expected_message: 'expected a valid keystroke' }
		}
		values << Keystroke{ canonical: part.clone(), platform_text: part.clone() }
	}
	return values
}

fn fixture_unparse(stroke &Keystroke, _ OperatingSystem) string {
	return stroke.platform_text.clone()
}

fn fixture_binding(text &string, action Action, context ContextRef, use_equivalents bool, action_input string, has_input bool) !KeyBinding {
	strokes := fixture_keystrokes(text, .linux)!
	return KeyBinding{ keystrokes: strokes, action: action, context: context, use_key_equivalents: use_equivalents, action_input: action_input, has_action_input: has_input }
}

fn fixture_replace(contents &string, path &[]string, value &JsonValue, has_value bool, new_key &string, has_new_key bool, index int, _ int) !TextEdit {
	mut root := parse_json(contents, true)!
	if path.len == 0 {
		root.children.delete(index)
	} else if path.len == 1 {
		mut section := root.children[index].clone()
		key := (*path)[0].clone()
		i := section.key_index(&key)
		if has_value {
			section.put(key, value.clone())
		} else if i >= 0 {
			section.keys.delete(i)
			section.children.delete(i)
		}
		root.children[index] = section
	} else {
		mut section := root.children[index].clone()
		container_key := (*path)[0].clone()
		container_index := section.key_index(&container_key)
		mut entries := section.children[container_index].clone()
		key := (*path)[1].clone()
		entry_index := entries.key_index(&key)
		if has_value {
			entries.children[entry_index] = value.clone()
			if has_new_key { entries.keys[entry_index] = new_key.clone() }
		} else {
			entries.keys.delete(entry_index)
			entries.children.delete(entry_index)
		}
		section.children[container_index] = entries
		root.children[index] = section
	}
	return TextEdit{ start: 0, end: contents.len, replacement: root.str() }
}

fn fixture_append(contents &string, value &JsonValue, _ int) !TextEdit {
	mut root := if contents.trim_space().len == 0 {
		json_array([]JsonValue{})
	} else {
		parse_json(contents, true)!
	}
	root.children << value.clone()
	return TextEdit{ start: 0, end: contents.len, replacement: root.str() }
}

fn fixture_inventory() []ActionRegistration {
	mut empty_object := json_object()
	empty_object.put('type', json_string('object'))
	mut input_schema := json_object()
	input_schema.put('type', json_string('boolean'))
	return [ActionRegistration{ name: no_action_name, schema: empty_object.clone() },
		ActionRegistration{ name: unbind_name, schema: input_schema.clone() },
		ActionRegistration{ name: 'copy', schema: empty_object, deprecated_aliases: ['old_copy'], documentation: 'Copy text' },
		ActionRegistration{ name: 'requires', schema: input_schema, deprecation_message: 'Use replacement' }]
}

fn fixture_action_names(names &[]string, _ &map[string]string, _ &map[string]string, _ &map[string]string) JsonValue {
	mut value := json_object()
	mut values := []JsonValue{}
	for name in *names { values << json_string(name.clone()) }
	value.put('enum', json_array(values))
	return value
}

fn test_jsonc_and_ordered_keymap_sections() {
	text := '[// comment\n{"context":"Editor", "unbind":{"a":"copy"}, "bindings":{"b":"paste","a":"copy",}, "extra":1,},]'
	file := parse(&text)!
	assert file.section_entries.len == 1
	assert file.section_entries[0].binding_entries[0].keystrokes == 'b'
	assert file.section_entries[0].binding_entries[1].keystrokes == 'a'
	assert file.section_entries[0].unrecognized_fields == ['extra']
	assert file.sections().section_entries.len == 1
	blank := ' \n\t'
	assert parse(&blank)!.section_entries.len == 0
	bad := "[{'context':'Editor'}]"
	if _ := parse(&bad) {
		assert false
	}
	strict := '[1,]'
	if _ := parse_json(&strict, false) {
		assert false
	}
	unicode := '"\\uD83D\\uDE00"'
	assert parse_json(&unicode, false)!.text == '😀'
}

fn test_partial_loading_precedence_and_error_classes() {
	host := fixture_host()
	text := '[{"unbind":{"a":["copy",true]}, "bindings":{"a":"paste","bad":"missing","invalid!":"copy","x":4}}, {"context":"bad(","bindings":{"b":"copy"}}]'
	result := load(&text, &host)
	assert result.status == .some_failed_to_load
	assert result.key_bindings.len == 2
	assert result.key_bindings[0].action.kind == .unbind
	assert result.key_bindings[0].action.input.text == 'copy'
	assert result.key_bindings[0].action_input == 'true'
	assert result.key_bindings[1].action.name == 'paste'
	assert result.error_message.contains("didn't find an action")
	assert result.error_message.contains('invalid keystroke')
	assert result.error_message.contains('Parse error in section')
	bad := '{}'
	assert load(&bad, &host).status == .json_parse_failure
	invalid_unbind := '[{"unbind":{"a":null,"b":["zed::Unbind","copy"]}}]'
	assert load(&invalid_unbind, &host).key_bindings.len == 0
}

fn test_action_shapes_sequences_and_deep_clone() {
	host := fixture_host()
	text := '["action::Sequence", ["copy",["action::Sequence",["paste"]],null]]'
	value := parse_json(&text, false)!
	built := build_keymap_action_value(&value, &host)!
	assert built.action.kind == .sequence
	assert built.action.children.len == 3
	assert built.action.children[1].children[0].name == 'paste'
	assert !built.has_input
	copy := built.action.boxed_clone(&host)
	assert built.action.partial_eq(&copy, &host)
	invalid := '["action::Sequence",["copy","missing"]]'
	invalid_value := parse_json(&invalid, false)!
	if _ := build_keymap_action_value(&invalid_value, &host) {
		assert false
	} else {
		assert err.msg().contains('index 1')
	}
	missing_input := json_string(sequence_name)
	if _ := build_keymap_action_value(&missing_input, &host) {
		assert false
	} else {
		assert err.msg().contains('expected array of actions')
	}
	bad_shape_text := '[false, 1]'
	bad_shape := parse_json(&bad_shape_text, false)!
	if _ := parse_action_value(&bad_shape) {
		assert false
	}
	if _ := sequence_build(json_null()) {
		assert false
	}
}

fn test_default_removal_and_replacement_suppression() {
	host := fixture_host()
	empty := ''.to_owned()
	context := 'Editor'.to_owned()
	name := 'copy'.to_owned()
	old_text := 'a'
	new_text := 'b'
	old_keys := fixture_keystrokes(&old_text, .linux)!
	new_keys := fixture_keystrokes(&new_text, .linux)!
	target := KeybindUpdateTarget{ context: &context, has_context: true, keystrokes: &old_keys, action_name: &name, action_arguments: &empty }
	source := KeybindUpdateTarget{ context: &context, has_context: true, keystrokes: &new_keys, action_name: &name, action_arguments: &empty }
	aliases := map[string]string{}
	removed := update_keybinding(remove_operation(target, .defaults), '[]'.to_owned(), 2, &host, &aliases, .linux)!
	removed_file := parse(&removed)!
	assert removed_file.section_entries.len == 1
	assert removed_file.section_entries[0].unbindings[0].keystrokes == 'a'
	replaced := update_keybinding(replace_operation(source, target, .defaults), '[]'.to_owned(), 2, &host, &aliases, .linux)!
	file := parse(&replaced)!
	assert file.section_entries.len == 2
	assert file.section_entries[0].binding_entries[0].keystrokes == 'b'
	assert file.section_entries[1].unbindings[0].keystrokes == 'a'
	same := update_keybinding(replace_operation(target, target, .defaults), '[]'.to_owned(), 2, &host, &aliases, .linux)!
	assert parse(&same)!.section_entries.len == 1
	telemetry := remove_operation(target, .defaults).generate_telemetry(.linux, &host)
	assert telemetry.new_binding == 'null' && telemetry.source == 'Default'
}

fn test_user_edits_aliases_duplicate_precedence_and_context_move() {
	host := fixture_host()
	empty := ''.to_owned()
	first_context := 'Editor'.to_owned()
	second_context := 'Workspace'.to_owned()
	name := 'copy'.to_owned()
	old_text := 'a'
	new_text := 'c'
	keys := fixture_keystrokes(&old_text, .linux)!
	new_keys := fixture_keystrokes(&new_text, .linux)!
	target := KeybindUpdateTarget{ context: &first_context, has_context: true, keystrokes: &keys, action_name: &name, action_arguments: &empty }
	source := KeybindUpdateTarget{ context: &second_context, has_context: true, keystrokes: &new_keys, action_name: &name, action_arguments: &empty }
	aliases := {
		'old_copy': 'copy'
	}
	content := '[{"context":"Editor","use_key_equivalents":true,"bindings":{"a":"old_copy","b":"paste"}},{"context":"Editor","bindings":{"a":"copy"}}]'
	removed := update_keybinding(remove_operation(target, .user), content.clone(), 4, &host, &aliases, .linux)!
	removed_file := parse(&removed)!
	assert removed_file.section_entries.len == 2
	assert removed_file.section_entries[0].binding_entries.len == 1
	assert removed_file.section_entries[1].binding_entries[0].keystrokes == 'a'
	changed := update_keybinding(replace_operation(source, target, .user), content.clone(), 4, &host, &aliases, .linux)!
	changed_file := parse(&changed)!
	assert changed_file.section_entries.len == 3
	assert changed_file.section_entries[0].binding_entries.len == 1
	assert changed_file.section_entries[2].context == 'Workspace'
	assert changed_file.section_entries[2].use_key_equivalents
	assert changed_file.section_entries[2].binding_entries[0].keystrokes == 'c'
	invalid := '{broken'.to_owned()
	if _ := update_keybinding(add_operation(source), invalid, 2, &host, &aliases, .linux) {
		assert false
	} else {
		assert err.msg().contains('Failed to parse keymap')
	}
}

fn test_schema_excludes_invalid_unbind_targets_and_deprecates_empty_inputs() {
	host := fixture_host()
	value := generate_json_schema_from_inventory(&host)
	defs_key := r'$defs'
	defs := &value.children[value.key_index(&defs_key)]
	unbind_key := 'UnbindTargetAction'
	unbind := &defs.children[defs.key_index(&unbind_key)]
	text := unbind.str()
	assert !text.contains(no_action_name)
	assert !text.contains(unbind_name)
	assert text.contains('copy') && text.contains('requires')
	assert text.contains('This action does not take input')
	assert text.contains('Use replacement')
	assert text.contains('Deprecated, use copy')
	mut generator := action_schema_generator()
	alias_name := 'old_copy'
	missing_name := 'missing'
	assert get_action_schema_by_name(&alias_name, mut generator, &host) != none
	assert get_action_schema_by_name(&missing_name, mut generator, &host) == none
}

fn fixture_load_missing() FileLoadResult { return FileLoadResult{ status: .not_found } }

fn fixture_initial() string { return '[ /* initial */ ]'.to_owned() }

fn fixture_load_failed() FileLoadResult {
	return FileLoadResult{ status: .failed, error_message: 'permission denied' }
}

fn test_async_filesystem_owner_and_fallback() {
	filesystem := arc.new(FileSystem{ load: fixture_load_missing, initial_content: fixture_initial })
	task := load_keymap_file(&filesystem)
	assert filesystem.strong_count() == 2
	assert task.wait()! == '[ /* initial */ ]'
	assert filesystem.strong_count() == 1
	failing := arc.new(FileSystem{ load: fixture_load_failed, initial_content: fixture_initial })
	if _ := load_keymap_file(&failing).wait() {
		assert false
	} else {
		assert err.msg() == 'permission denied'
	}
	assert KeybindSource.defaults.meta() == 3
	assert source_from_meta(100) == .unknown
}

struct FixtureValidator {
	reject bool
}

fn (validator &FixtureValidator) action_type_id() u64 { return 1 }

fn (validator &FixtureValidator) validate(_ &KeyBinding) ! {
	if validator.reject { return error('binding rejected by registered validator') }
}

fn fixture_allow_validator() KeyBindingValidator { return FixtureValidator{} }

fn fixture_reject_validator() KeyBindingValidator { return FixtureValidator{ reject: true } }

fn test_validator_registration_replaces_duplicate_action_type() {
	registry := register_validators([
		ValidatorRegistration{ build: fixture_allow_validator },
		ValidatorRegistration{ build: fixture_reject_validator },
	])
	assert registry.entries.len == 1
	host := Host{ build_action: fixture_action, parse_predicate: fixture_context, load_binding: fixture_binding, validators: [arc.new(registry)] }
	text := '[{"bindings":{"a":"copy"}}]'
	result := load(&text, &host)
	assert result.status == .some_failed_to_load
	assert result.key_bindings.len == 0
	assert result.error_message.contains('binding rejected by registered validator')
}

fn test_json_number_equivalence_and_typed_duplicate_fields() {
	left_text := '1e2'
	right_text := '100.0'
	left := parse_json(&left_text, false)!
	right := parse_json(&right_text, false)!
	assert left.equals(&right)
	integer_text := '100'
	integer := parse_json(&integer_text, false)!
	assert !left.equals(&integer)
	duplicate := '[{"context":"Editor","context":"Workspace"}]'
	if _ := parse(&duplicate) {
		assert false
	}
	large := '1e9999'
	if _ := parse_json(&large, false) {
		assert false
	}
}

fn test_shared_predicate_retains_owner_across_multiple_bindings() {
	host := fixture_host()
	text := '[{"context":"Editor","bindings":{"a":"copy","b":"paste"}}]'
	result := load(&text, &host)
	assert result.status == .success
	assert result.key_bindings.len == 2
	assert result.key_bindings[0].context.owners.len == 1
	assert result.key_bindings[0].context.owners[0].get().canonical == 'Editor'
	assert arc.ptr_eq(&result.key_bindings[0].context.owners[0], &result.key_bindings[1].context.owners[0])
	assert result.key_bindings[0].context.owners[0].strong_count() == 2
	cloned := result.key_bindings.clone()
	assert result.key_bindings[0].context.owners[0].strong_count() == 4
	assert arc.ptr_eq(&result.key_bindings[0].context.owners[0], &cloned[0].context.owners[0])
}
