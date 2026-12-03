// SPDX-License-Identifier: GPL-3.0-or-later
module keymapfile

import sync.arc

pub fn (section &'a KeymapSection) bindings['a]() &'a KeymapSection {
	return section
}

pub fn (keymap &'a KeymapFile) sections['a]() &'a KeymapFile {
	return keymap
}

// BEGIN keymap_file adapted L106
// Keymap action as a JSON value, since it can either be null for no action, or the name of the
// END keymap_file adapted
// BEGIN keymap_file adapted L107
// action, or an array of the name of the action and the action input.
// END keymap_file adapted
// BEGIN keymap_file adapted L108
//
// END keymap_file adapted
// BEGIN keymap_file adapted L109
// Unlike the other json types involved in keymaps (including actions), this doc-comment will not
// END keymap_file adapted
// BEGIN keymap_file adapted L110
// be included in the generated JSON schema, as it manually defines its V schema builder. The
// END keymap_file adapted
// BEGIN keymap_file adapted L111
// actual schema used for it is automatically generated in `generate_json_schema`.
// END keymap_file adapted
pub fn (action &KeymapAction) str() string {
	if action.value.kind == .string_value { return action.value.text.clone() }
	if action.value.kind == .array_value {
		mut items := []string{}
		for item in action.value.children { items << item.str() }
		return items.join(', ')
	}
	return action.value.str()
}

// BEGIN keymap_file adapted L130
// This is used when generating the JSON schema for the `KeymapAction` type, so that it can
// END keymap_file adapted
// BEGIN keymap_file adapted L131
// reference the keymap action schema.
// END keymap_file adapted
pub fn keymap_action_schema_name() string { return 'KeymapAction' }

// BEGIN keymap_file adapted L136
// This schema will be replaced with the full action schema in
// END keymap_file adapted
// BEGIN keymap_file adapted L137
// `generate_json_schema`.
// END keymap_file adapted
pub fn keymap_action_json_schema() JsonValue { return json_bool(true) }

pub fn unbind_target_schema_name() string { return 'UnbindTargetAction' }

pub fn unbind_target_json_schema() JsonValue { return json_bool(true) }

// BEGIN keymap_file adapted L47
// Note that the doc comments on these are shown by json-language-server when editing the keymap, so
// END keymap_file adapted
// BEGIN keymap_file adapted L48
// they should be considered user-facing documentation. Documentation is not handled well with
// END keymap_file adapted
// BEGIN keymap_file adapted L49
// The source schemars-0.8 generator rendered newlines as plain text; keep schema descriptions as a single string (see
// END keymap_file adapted
// BEGIN keymap_file adapted L50
// https://github.com/GREsau/schemars/issues/38#issuecomment-2282883519). So for now these docs
// END keymap_file adapted
// BEGIN keymap_file adapted L51
// avoid newlines.
// END keymap_file adapted
// BEGIN keymap_file adapted L52
//
// END keymap_file adapted
// BEGIN keymap_file adapted L53
// Source TODO retained: once the native schemars generator supports newlines, richer descriptions can be supplied;
// END keymap_file adapted
// BEGIN keymap_file adapted L54
// the source tracking issue is https://github.com/GREsau/schemars/issues/112.
// END keymap_file adapted
// BEGIN keymap_file adapted L56
// Keymap configuration consisting of sections. Each section may have a context predicate which
// END keymap_file adapted
// BEGIN keymap_file adapted L57
// determines whether its bindings are used.
// END keymap_file adapted
// BEGIN keymap_file adapted L62
// Keymap section which binds keystrokes to actions.
// END keymap_file adapted
// BEGIN keymap_file adapted L65
// Determines when these bindings are active. When just a name is provided, like `Editor` or
// END keymap_file adapted
// BEGIN keymap_file adapted L66
// `Workspace`, the bindings will be active in that context. Boolean expressions like `X && Y`,
// END keymap_file adapted
// BEGIN keymap_file adapted L67
// `X || Y`, `!X` are also supported. Some more complex logic including checking OS and the
// END keymap_file adapted
// BEGIN keymap_file adapted L68
// current file extension are also supported - see [the
// END keymap_file adapted
// BEGIN keymap_file adapted L69
// documentation](https://zed.dev/docs/key-bindings#contexts) for more details.
// END keymap_file adapted
// BEGIN keymap_file adapted L72
// This option enables specifying keys based on their position on a QWERTY keyboard, by using
// END keymap_file adapted
// BEGIN keymap_file adapted L73
// position-equivalent mappings for some non-QWERTY keyboards. This is currently only supported
// END keymap_file adapted
// BEGIN keymap_file adapted L74
// on macOS. See the documentation for more details.
// END keymap_file adapted
// BEGIN keymap_file adapted L77
// This keymap section's unbindings, as a JSON object mapping keystrokes to actions. These are
// END keymap_file adapted
// BEGIN keymap_file adapted L78
// parsed before `bindings`, so bindings later in the same section can still take precedence.
// END keymap_file adapted
// BEGIN keymap_file adapted L81
// This keymap section's bindings, as a JSON object mapping keystrokes to actions. The
// END keymap_file adapted
// BEGIN keymap_file adapted L82
// keystrokes key is a string representing a sequence of keystrokes to type, where the
// END keymap_file adapted
// BEGIN keymap_file adapted L83
// keystrokes are separated by whitespace. Each keystroke is a sequence of modifiers (`ctrl`,
// END keymap_file adapted
// BEGIN keymap_file adapted L84
// `alt`, `shift`, `fn`, `cmd`, `super`, or `win`) followed by a key, separated by `-`. The
// END keymap_file adapted
// BEGIN keymap_file adapted L85
// order of bindings does matter. When the same keystrokes are bound at the same context depth,
// END keymap_file adapted
// BEGIN keymap_file adapted L86
// the binding that occurs later in the file is preferred. For displaying keystrokes in the UI,
// END keymap_file adapted
// BEGIN keymap_file adapted L87
// the later binding for the same action is preferred.
// END keymap_file adapted
// BEGIN keymap_file adapted L92
// This struct intentionally uses permissive types for its fields, rather than validating during
// END keymap_file adapted
// BEGIN keymap_file adapted L93
// deserialization. The purpose of this is to allow loading the portion of the keymap that doesn't
// END keymap_file adapted
// BEGIN keymap_file adapted L94
// have errors. The downside of this is that the errors are not reported with line+column info.
// END keymap_file adapted
// BEGIN keymap_file adapted L95
// Unfortunately the implementations of the source span wrappers for preserving this information are
// END keymap_file adapted
// BEGIN keymap_file adapted L96
// highly inconvenient (the Rust serde_spanned adapter) and in some cases don't work at all here
// END keymap_file adapted
// BEGIN keymap_file adapted L97
// (the Rust JSON span adapter). The V diagnostic contract likewise keeps validation separate from span-aware decoding.
// END keymap_file adapted
pub fn parse(content &string) !KeymapFile {
	if content.trim_space().len == 0 { return KeymapFile{} }
	root := parse_json(content, true)!
	if root.kind != .array_value { return error('keymap must be a JSON array of sections') }
	mut sections := []KeymapSection{}
	for value in root.children {
		if value.kind != .object_value { return error('keymap section must be a JSON object') }
		for duplicate in value.duplicate_keys {
			if duplicate in ['context', 'use_key_equivalents', 'bindings', 'unbind'] {
				return error('duplicate keymap section field: ${duplicate}')
			}
		}
		mut context := ''.to_owned()
		mut use_key_equivalents := false
		mut unbindings := []BindingEntry{}
		mut bindings := []BindingEntry{}
		mut unknown := []string{}
		for i, name in value.keys {
			field := &value.children[i]
			match name {
				'context' {
					if field.kind != .string_value { return error('context must be a string') }
					context = field.text.clone()
				}
				'use_key_equivalents' {
					if field.kind != .boolean_value {
						return error('use_key_equivalents must be a boolean')
					}
					use_key_equivalents = field.boolean
				}
				'bindings', 'unbind' {
					if field.kind == .null_value { continue }
					if field.kind != .object_value {
						return error('${name} must be a JSON object or null')
					}
					mut entries := []BindingEntry{}
					for j, key in field.keys {
						entries << BindingEntry{ keystrokes: key.clone(), action: field.children[j].clone() }
					}
					if name == 'bindings' {
						bindings = entries.clone()
					} else {
						unbindings = entries.clone()
					}
				}
				else { unknown << name.clone() }
			}
		}
		sections << KeymapSection{ context: context, use_key_equivalents: use_key_equivalents, unbindings: unbindings, binding_entries: bindings, unrecognized_fields: unknown }
	}
	return KeymapFile{ section_entries: sections }
}

pub fn load_asset(asset_path &string, source ?KeybindSource, cx &Host) ![]KeyBinding {
	contents := cx.asset(asset_path)!
	result := load(&contents, cx)
	if result.status == .json_parse_failure {
		return error('JSON parse error in built-in keymap "${*asset_path}": ${result.error_message}')
	}
	if result.status == .some_failed_to_load {
		return error('Error loading built-in keymap "${*asset_path}": ${result.error_message}')
	}
	mut bindings := result.key_bindings.clone()
	if source_value := source {
		for mut binding in bindings { binding.meta = source_value.meta() }
	}
	return bindings
}

pub fn load_asset_allow_partial_failure(asset_path &string, cx &Host) ![]KeyBinding {
	contents := cx.asset(asset_path)!
	result := load(&contents, cx)
	if result.status == .json_parse_failure {
		return error('JSON parse error in built-in keymap "${*asset_path}": ${result.error_message}')
	}
	if result.status == .some_failed_to_load && result.key_bindings.len == 0 {
		return error('Error loading built-in keymap "${*asset_path}": ${result.error_message}')
	}
	return result.key_bindings.clone()
}

pub fn load(content &string, cx &Host) KeymapFileLoadResult {
	keymap := parse(content) or { return KeymapFileLoadResult{ status: .json_parse_failure, error_message: err.msg() } }
	return keymap.load_keymap(cx)
}

// BEGIN keymap_file adapted L269
// Accumulate errors in order to support partial load of user keymap in the presence of
// END keymap_file adapted
// BEGIN keymap_file adapted L270
// errors in context and binding parsing.
// END keymap_file adapted
// BEGIN keymap_file adapted L288
// Leading space is to separate from the message indicating which section
// END keymap_file adapted
// BEGIN keymap_file adapted L289
// the error occurred in.
// END keymap_file adapted
pub fn (keymap &KeymapFile) load_keymap(cx &Host) KeymapFileLoadResult {
	return load_keymap_impl(keymap, cx)
}

fn load_keymap_impl(keymap &KeymapFile, cx &Host) KeymapFileLoadResult {
	// Accumulate diagnostics so malformed contexts/actions only reject their own
	// section/binding. Unbindings are loaded first, preserving source precedence.
	mut errors := []string{}
	mut bindings := []KeyBinding{}
	for section in keymap.section_entries {
		mut context := ContextRef{}
		if section.context.len != 0 {
			predicate := cx.parse_predicate(&section.context) or {
				section_error := ' Parse error in section `context` field: ${err.msg()}'
				errors << section_error_message(&section.context, &section_error)
				continue
			}
			context = ContextRef{ owners: [arc.new(predicate)] }
		}
		mut section_errors := ''.to_owned()
		if section.unrecognized_fields.len > 0 {
			mut fields := []string{}
			for name in section.unrecognized_fields { fields << json_quote(&name) }
			text := '[' + fields.join(', ') + ']'
			section_errors += '\n\n - Unrecognized fields: ' + markdown_inline_code(&text)
		}
		for entry in section.unbindings {
			action := UnbindTargetAction{ value: entry.action.clone() }
			binding := load_unbinding(&entry.keystrokes, &action, clone_context(&context), section.use_key_equivalents, cx) or {
				message := err.msg()
				section_errors += binding_error_message(&entry.keystrokes, &message, true)
				continue
			}
			bindings << binding
		}
		for entry in section.binding_entries {
			action := KeymapAction{ value: entry.action.clone() }
			binding := load_keybinding(&entry.keystrokes, &action, clone_context(&context), section.use_key_equivalents, cx) or {
				message := err.msg()
				section_errors += binding_error_message(&entry.keystrokes, &message, false)
				continue
			}
			bindings << binding
		}
		if section_errors.len > 0 {
			errors << section_error_message(&section.context, &section_errors)
		}
	}
	if errors.len == 0 { return KeymapFileLoadResult{ status: .success, key_bindings: bindings } }
	return KeymapFileLoadResult{ status: .some_failed_to_load, key_bindings: bindings, error_message: 'Errors in user keymap file.' + errors.join('') }
}

fn clone_context(context &ContextRef) ContextRef {
	if context.owners.len > 0 { return ContextRef{ owners: [context.owners[0].clone()] } }
	return ContextRef{}
}

fn section_error_message(context &string, errors &string) string {
	if context.len == 0 { return '\nIn section without context predicate:' + *errors }
	label := 'context = "${context}"'
	return '\nIn section with ' + markdown_inline_code(&label) + ':' + *errors
}

fn binding_error_message(keystrokes &string, message &string, unbinding bool) string {
	lines := message.split_into_lines()
	mut indented := if lines.len > 0 { lines[0].clone() } else { ''.to_owned() }
	for i in 1 .. lines.len { indented += '  ' + lines[i] + '\n' }
	quoted := '"${*keystrokes}"'
	kind := if unbinding { 'unbind' } else { 'binding' }
	return '\n\n- In ${kind} ' + markdown_inline_code(&quoted) + ', ' + indented
}

pub fn load_keybinding(keystrokes &string, action &KeymapAction, context ContextRef, use_key_equivalents bool, cx &Host) !KeyBinding {
	return load_keybinding_action_value(keystrokes, &action.value, context, use_key_equivalents, cx)
}

pub fn load_keybinding_action_value(keystrokes &string, action &JsonValue, context ContextRef, use_key_equivalents bool, cx &Host) !KeyBinding {
	built := build_keymap_action_value(action, cx)!
	binding := cx.load_binding(keystrokes, built.action, context, use_key_equivalents, built.input_string, built.has_input) or { return error(binding_load_error(err)) }
	if cx.validators.len > 0 {
		registry := cx.validators[0].get()
		for i in 0 .. registry.entries.len {
			entry := &registry.entries[i]
			if entry.type_id == binding.action.type_id {
				entry.validator.validate(&binding)!
				break
			}
		}
	}
	return binding
}

fn binding_load_error(err IError) string {
	if err is InvalidKeystrokeError {
		quoted := '"${err.keystroke}"'
		return 'invalid keystroke ' + markdown_inline_code(&quoted) + '. ' + err.expected_message
	}
	return err.msg()
}

pub fn load_unbinding(keystrokes &string, action &UnbindTargetAction, context ContextRef, use_key_equivalents bool, cx &Host) !KeyBinding {
	binding := load_keybinding_action_value(keystrokes, &action.value, context, use_key_equivalents, cx)!
	if binding.action.kind == .no_action {
		return error('expected action name string or [name, input] array.')
	}
	if binding.action.name == unbind_name {
		quoted := '"${unbind_name}"'
		return error("can't use " + markdown_inline_code(&quoted) + ' as an unbind target.')
	}
	unbind := Action{ kind: .unbind, name: unbind_name, input: json_string(binding.action.name.clone()), has_input: true }
	return cx.load_binding(keystrokes, unbind, clone_context(&binding.context), use_key_equivalents, binding.action_input.clone(), binding.has_action_input) or { return error(binding_load_error(err)) }
}

fn action_shape_error(action &JsonValue, wrong_name bool) IError {
	text := action.str()
	if wrong_name {
		return error('expected two-element array of `[name, input]`, but the first element is not a string in ' + markdown_inline_code(&text) + '.')
	}
	return error('expected two-element array of `[name, input]`. Instead found ' + markdown_inline_code(&text) + '.')
}

pub fn parse_action_value(action &JsonValue) !JsonKind {
	if action.kind == .array_value {
		if action.children.len != 2 { return action_shape_error(action, false) }
		if action.children[0].kind != .string_value { return action_shape_error(action, true) }
		return action.kind
	}
	if action.kind == .string_value { return action.kind }
	if action.kind == .null_value { return action.kind }
	return action_shape_error(action, false)
}

pub fn build_keymap_action(action &KeymapAction, cx &Host) !BuiltAction {
	return build_keymap_action_value(&action.value, cx)
}

pub fn build_keymap_action_value(action &JsonValue, cx &Host) !BuiltAction {
	parsed := parse_action_value(action)!
	if parsed == .null_value {
		return BuiltAction{ action: Action{ kind: .no_action, name: no_action_name } }
	}
	mut input_string := ''.to_owned()
	has_input := (parsed == .array_value) && *action_name_ref(action) != sequence_name
	if has_input { input_string = action_input_ref(action).str() }
	mut built := Action{}
	if *action_name_ref(action) == sequence_name {
		if !(parsed == .array_value) {
			return error(build_error_text(sequence_expected_array_error(), &input_string, false))
		}
		built = build_sequence(action_input_ref(action).clone(), cx) or { return error(build_error_text(err, &input_string, false)) }
	} else {
		built = cx.build_action(action_name_ref(action), action_input_ref(action), parsed == .array_value) or { return error(build_error_text(err, &input_string, has_input)) }
	}
	return BuiltAction{ action: built, input_string: input_string, has_input: has_input }
}

fn build_error_text(err IError, input &string, has_input bool) string {
	if err is ActionBuildError {
		quoted := '"${err.name}"'
		name := markdown_inline_code(&quoted)
		if err.not_found { return "didn't find an action named " + name + '.' }
		if has_input {
			return "can't build " + name + ' action from input value ' + markdown_inline_code(input) + ': ' + markdown_escape(&err.detail)
		}
		return "can't build " + name + ' action - it requires input data via [name, input]: ' + markdown_escape(&err.detail)
	}
	return err.msg()
}

fn action_name_ref(value &JsonValue) &string {
	if value.kind == .array_value { return &value.children[0].text }
	return &value.text
}

fn action_input_ref(value &JsonValue) &JsonValue {
	if value.kind == .array_value { return &value.children[1] }
	return value
}
