// SPDX-License-Identifier: GPL-3.0-or-later
module keymapfile

// BEGIN keymap_file adapted L588
// Creates a JSON schema generator, suitable for generating json schemas
// END keymap_file adapted
// BEGIN keymap_file adapted L589
// for actions
// END keymap_file adapted
pub fn action_schema_generator() SchemaGenerator { return SchemaGenerator{} }

// BEGIN keymap_file adapted L597
// instead of using DefaultDenyUnknownFields, actions typically use
// END keymap_file adapted
// BEGIN keymap_file adapted L598
// the native action schema validation hook so that these cases are reported as parse failures. This
// END keymap_file adapted
// BEGIN keymap_file adapted L599
// is because the rest of the keymap will still load in these cases, whereas other settings
// END keymap_file adapted
// BEGIN keymap_file adapted L600
// files would not.
// END keymap_file adapted
pub fn generate_json_schema_for_registered_actions(cx &Host) JsonValue {
	// An invalid action input rejects its binding, rather than the entire keymap.
	// The adapter supplies each action's own deny_unknown_fields schema.
	return schema_from_registrations(cx.registered_actions(), cx)
}

pub fn generate_json_schema_from_inventory(cx &Host) JsonValue {
	return schema_from_registrations(cx.action_inventory(), cx)
}

fn schema_from_registrations(registrations []ActionRegistration, cx &Host) JsonValue {
	mut generator := action_schema_generator()
	mut schemas := []NamedSchema{}
	mut documentation := map[string]string{}
	mut deprecations := map[string]string{}
	mut messages := map[string]string{}
	for registration in registrations {
		merge_definitions(mut generator, &registration.definitions)
		schemas << NamedSchema{ name: registration.name.clone(), schema: registration_schema(&registration) }
		if doc := registration.documentation { documentation[registration.name] = doc.clone() }
		if message := registration.deprecation_message {
			messages[registration.name] = message.clone()
		}
		for alias in registration.deprecated_aliases {
			deprecations[alias] = registration.name.clone()
			schemas << NamedSchema{ name: alias.clone(), schema: registration_schema(&registration) }
		}
	}
	return generate_json_schema(generator, schemas, &documentation, &deprecations, &messages, cx)
}

fn registration_schema(registration &ActionRegistration) ?JsonValue {
	if item := registration.schema { return item.clone() }
	return none
}

pub fn get_action_schema_by_name(action_name &string, mut generator SchemaGenerator, cx &Host) ?JsonValue {
	registrations := cx.action_inventory()
	for registration in registrations {
		if registration.name == *action_name || *action_name in registration.deprecated_aliases {
			merge_definitions(mut generator, &registration.definitions)
			return registration_schema(&registration)
		}
	}
	return none
}

// BEGIN keymap_file adapted L677
// deprecationMessage is not part of the JSON Schema spec, but
// END keymap_file adapted
// BEGIN keymap_file adapted L678
// json-language-server recognizes it.
// END keymap_file adapted
pub fn add_deprecation(mut schema JsonValue, message string) {
	// json-language-server recognizes this extension to the JSON Schema spec.
	schema.put('deprecationMessage', json_string(message))
}

pub fn add_deprecation_preferred_name(mut schema JsonValue, name &string) {
	add_deprecation(mut schema, 'Deprecated, use ${*name}')
}

pub fn add_description(mut schema JsonValue, description &string) {
	schema.put('description', json_string(description.clone()))
}

fn named_schema(name &string, with_type bool) JsonValue {
	mut result := json_object()
	if with_type { result.put('type', json_string('string')) }
	result.put('const', json_string(name.clone()))
	return result
}

fn input_schema(name JsonValue, input JsonValue) JsonValue {
	mut result := json_object()
	result.put('type', json_string('array'))
	result.put('items', json_array([name, input]))
	result.put('minItems', json_number('2'))
	result.put('maxItems', json_number('2'))
	return result
}

fn add_action_annotations(mut schema JsonValue, name &string, documentation &map[string]string, deprecations &map[string]string, messages &map[string]string) {
	if message := messages[*name] {
		add_deprecation(mut schema, message.clone())
	} else if *name == no_action_name {
		preferred := 'null'
		add_deprecation_preferred_name(mut schema, &preferred)
	} else if preferred := deprecations[*name] {
		add_deprecation_preferred_name(mut schema, &preferred)
	}
	if description := documentation[*name] { add_description(mut schema, &description) }
}

fn empty_input_schema(names []string) JsonValue {
	mut names_json := []JsonValue{}
	for name in names { names_json << json_string(name.clone()) }
	mut enum_schema := json_object()
	enum_schema.put('enum', json_array(names_json))
	mut no_properties := json_object()
	no_properties.put('type', json_string('object'))
	no_properties.put('additionalProperties', json_bool(false))
	mut result := input_schema(enum_schema, no_properties)
	add_deprecation(mut result, 'This action does not take input - just the action name string should be used.')
	return result
}

// BEGIN keymap_file adapted L699
// This is a workaround for a json-language-server issue where it matches the first
// END keymap_file adapted
// BEGIN keymap_file adapted L700
// alternative that matches the value's shape and uses that for documentation.
// END keymap_file adapted
// BEGIN keymap_file adapted L701
//
// END keymap_file adapted
// BEGIN keymap_file adapted L702
// In the case of the array validations, it would even provide an error saying that the name
// END keymap_file adapted
// BEGIN keymap_file adapted L703
// must match the name of the first alternative.
// END keymap_file adapted
// BEGIN keymap_file adapted L746
// Add an alternative for plain action names.
// END keymap_file adapted
// BEGIN keymap_file adapted L764
// Add an alternative for actions with data specified as a [name, data] array.
// END keymap_file adapted
// BEGIN keymap_file adapted L765
//
// END keymap_file adapted
// BEGIN keymap_file adapted L766
// When a struct with no deserializable fields is added by the native action registration schema, an empty
// END keymap_file adapted
// BEGIN keymap_file adapted L767
// object schema is produced. The action should be invoked without data in this case.
// END keymap_file adapted
pub fn generate_json_schema(generator SchemaGenerator, action_schemas []NamedSchema, action_documentation &map[string]string, deprecations &map[string]string, deprecation_messages &map[string]string, cx &Host) JsonValue {
	mut generated := generator
	mut empty_object := json_object()
	empty_object.put('type', json_string('object'))
	// Put impossible name alternatives first: json-language-server otherwise
	// chooses the first shape-compatible action and shows incorrect documentation.
	empty_name := ''.to_owned()
	mut empty_action_name := named_schema(&empty_name, true)
	message := 'No action named this.'
	add_description(mut empty_action_name, &message)
	add_deprecation(mut empty_action_name, message.clone())
	empty_action_input := input_schema(empty_action_name.clone(), json_bool(true))
	mut keymap_deprecations := (*deprecations).clone()
	keymap_deprecations[no_action_name] = 'null'
	mut action_names := []string{}
	for item in action_schemas { action_names << item.name.clone() }
	action_name_schema := cx.action_name_schema(&action_names, action_documentation, &keymap_deprecations, deprecation_messages)
	mut alternatives := [empty_action_input.clone()]
	mut unbind_alternatives := [empty_action_name, empty_action_input]
	mut empty_names := []string{}
	mut empty_unbind_names := []string{}
	for item in action_schemas {
		include_in_unbind := item.name != no_action_name && item.name != unbind_name
		mut plain_action := named_schema(&item.name, true)
		add_action_annotations(mut plain_action, &item.name, action_documentation, deprecations, deprecation_messages)
		if include_in_unbind { unbind_alternatives << plain_action }
		mut has_input_schema := false
		if schema := item.schema {
			if !schema.equals(&empty_object) {
				mut matches_name := named_schema(&item.name, false)
				add_action_annotations(mut matches_name, &item.name, action_documentation, deprecations, deprecation_messages)
				with_input := input_schema(matches_name, schema.clone())
				alternatives << with_input.clone()
				if include_in_unbind { unbind_alternatives << with_input }
				has_input_schema = true
			}
		}
		if !has_input_schema {
			empty_names << item.name.clone()
			if include_in_unbind { empty_unbind_names << item.name.clone() }
		}
	}
	if empty_names.len > 0 { alternatives << empty_input_schema(empty_names) }
	if empty_unbind_names.len > 0 { unbind_alternatives << empty_input_schema(empty_unbind_names) }
	generated.definitions.put('ActionName', action_name_schema)
	mut with_arguments := json_object()
	with_arguments.put('anyOf', json_array(alternatives))
	generated.definitions.put('ActionWithArguments', with_arguments)
	mut action := json_object()
	mut nullable := json_object()
	nullable.put('type', json_string('null'))
	action.put('anyOf', json_array([schema_reference('ActionName'),
		schema_reference('ActionWithArguments'), nullable]))
	generated.definitions.put('KeymapAction', action)
	mut unbind := json_object()
	unbind.put('anyOf', json_array(unbind_alternatives))
	generated.definitions.put('UnbindTargetAction', unbind)
	return root_keymap_schema(generated)
}

fn schema_reference(name string) JsonValue {
	mut value := json_object()
	value.put(r'$ref', json_string('#/$defs/${name}'))
	return value
}

// Explicit schema for the transparent KeymapFile/KeymapSection serde wrappers.
// This replaces schemars derive; action-specific schemas still come from GPUI.
fn root_keymap_schema(generator SchemaGenerator) JsonValue {
	mut generated := generator
	mut context := json_object()
	context.put('type', json_string('string'))
	context.put('default', json_string(''))
	context.put('description', json_string('Determines when these bindings are active. When just a name is provided, like `Editor` or `Workspace`, the bindings will be active in that context. Boolean expressions like `X && Y`, `X || Y`, `!X` are also supported. Some more complex logic including checking OS and the current file extension are also supported - see [the documentation](https://zed.dev/docs/key-bindings#contexts) for more details.'))
	mut equivalents := json_object()
	equivalents.put('type', json_string('boolean'))
	equivalents.put('default', json_bool(false))
	equivalents.put('description', json_string('This option enables specifying keys based on their position on a QWERTY keyboard, by using position-equivalent mappings for some non-QWERTY keyboards. This is currently only supported on macOS. See the documentation for more details.'))
	mut unbind := json_object()
	unbind.put('type', json_array([json_string('object'), json_string('null')]))
	unbind.put('default', json_null())
	unbind.put('additionalProperties', schema_reference('UnbindTargetAction'))
	unbind.put('description', json_string("This keymap section's unbindings, as a JSON object mapping keystrokes to actions. These are parsed before `bindings`, so bindings later in the same section can still take precedence."))
	mut bindings := json_object()
	bindings.put('type', json_array([json_string('object'), json_string('null')]))
	bindings.put('default', json_null())
	bindings.put('additionalProperties', schema_reference('KeymapAction'))
	bindings.put('description', json_string("This keymap section's bindings, as a JSON object mapping keystrokes to actions. The keystrokes key is a string representing a sequence of keystrokes to type, where the keystrokes are separated by whitespace. Each keystroke is a sequence of modifiers (`ctrl`, `alt`, `shift`, `fn`, `cmd`, `super`, or `win`) followed by a key, separated by `-`. The order of bindings does matter. When the same keystrokes are bound at the same context depth, the binding that occurs later in the file is preferred. For displaying keystrokes in the UI, the later binding for the same action is preferred."))
	mut properties := json_object()
	properties.put('context', context)
	properties.put('use_key_equivalents', equivalents)
	properties.put('unbind', unbind)
	properties.put('bindings', bindings)
	mut section := json_object()
	section.put('description', json_string('Keymap section which binds keystrokes to actions.'))
	section.put('type', json_string('object'))
	section.put('properties', properties)
	generated.definitions.put('KeymapSection', section)
	mut root := json_object()
	root.put(r'$schema', json_string(generated.draft.clone()))
	root.put('title', json_string('KeymapFile'))
	root.put('description', json_string('Keymap configuration consisting of sections. Each section may have a context predicate which determines whether its bindings are used.'))
	root.put('type', json_string('array'))
	root.put('items', schema_reference('KeymapSection'))
	root.put(r'$defs', generated.definitions)
	if generated.allow_trailing_commas { root.put('allowTrailingCommas', json_bool(true)) }
	return root
}

fn merge_definitions(mut generator SchemaGenerator, definitions &JsonValue) {
	for i, key in definitions.keys {
		generator.definitions.put(key.clone(), definitions.children[i].clone())
	}
}
