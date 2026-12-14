// SPDX-License-Identifier: GPL-3.0-or-later
module docspreprocessor

import modules.settings.keymapfile

pub fn parse_overlay(name &string) ?KeymapOverlay {
	if *name == 'jetbrains' { return .jetbrains }
	return none
}

pub fn (overlay KeymapOverlay) keymap['a](resources &'a Resources, system OperatingSystem) &'a keymapfile.KeymapFile {
	return if system == .macos { &resources.jetbrains_macos } else { &resources.jetbrains_linux }
}

pub fn (resources &'a Resources) find_action_by_name['a](name &string) ?&'a ActionDef {
	mut first := 0
	mut last := resources.manifest.actions.len
	for first < last {
		middle := first + (last - first) / 2
		if resources.manifest.actions[middle].name == *name {
			return &resources.manifest.actions[middle]
		}
		if resources.manifest.actions[middle].name < *name {
			first = middle + 1
		} else {
			last = middle
		}
	}
	return none
}

pub fn actions_available(resources &Resources) bool { return resources.manifest.actions.len > 0 }

pub fn is_missing_action(resources &Resources, name &string) bool {
	return actions_available(resources) && resources.find_action_by_name(name) == none
}

// Find the last binding (in keymap order) for the given action.
// Exact action matches are preferred over parameterized variants.
pub fn find_binding_in_keymap(keymap &keymapfile.KeymapFile, action &string) ?string {
	for exact in [true, false] {
		for section_index := keymap.section_entries.len - 1; section_index >= 0; section_index-- {
			section := &keymap.section_entries[section_index]
			for binding_index := section.binding_entries.len - 1; binding_index >= 0; binding_index-- {
				binding := &section.binding_entries[binding_index]
				item := keymapfile.KeymapAction{ value: binding.action.clone() }
				text := item.str()
				// Look for exact match
				if exact && text == *action { return binding.keystrokes.clone() }
				// Look for parameterized match
				if !exact && name_for_action(text) == *action { return binding.keystrokes.clone() }
			}
		}
	}
	return none
}

pub fn find_binding(resources &Resources, system OperatingSystem, action &string) ?string {
	return match system {
		.macos { find_binding_in_keymap(&resources.macos, action) }
		.linux { find_binding_in_keymap(&resources.linux, action) }
		.windows { find_binding_in_keymap(&resources.windows, action) }
	}
}

pub fn find_binding_with_overlay(resources &Resources, system OperatingSystem, action &string, overlay ?KeymapOverlay) ?string {
	if selected := overlay {
		selected_map := selected.keymap(resources, system)
		if value := find_binding_in_keymap(selected_map, action) { return value }
	}
	return find_binding(resources, system, action)
}

// Remove configurable options from a stringified action, leaving its name.
// A plain action string is unchanged: name_for_action('workspace::Save').
// For an action with options, the first comma separates the quoted name:
// name_for_action('"editor::ToggleComments", {"advance_downwards":false}').
pub fn name_for_action(action_as_str string) string {
	name := action_as_str.all_before(',')
	return name.trim('"')
}

pub fn format_binding(binding string) string { return binding.replace('\\', '\\\\') }

pub fn load_keymap(path &string, host &Host) !keymapfile.KeymapFile {
	content := host.asset(path)!
	return keymapfile.parse(&content)!
}

fn member['a](value &'a keymapfile.JsonValue, name string) ?&'a keymapfile.JsonValue {
	index := value.key_index(&name)
	if index < 0 { return none }
	return &value.children[index]
}

fn required_string(value &keymapfile.JsonValue, name string) !string {
	item := member(value, name.clone()) or { return error('missing ${name}') }
	if item.kind != .string_value { return error('${name} must be a string') }
	return item.text.clone()
}

struct OptionalText {
	value ?string
}

fn optional_string(value &keymapfile.JsonValue, name string) !OptionalText {
	item := member(value, name.clone()) or { return OptionalText{} }
	if item.kind == .null_value { return OptionalText{} }
	if item.kind != .string_value { return error('${name} must be a string') }
	return OptionalText{ value: item.text.clone() }
}

pub fn load_all_actions(path &string, ci bool, host &Host) !ActionManifest {
	content := host.read_file(path) or {
		if ci { return error('actions.json not found at ${*path}: ${err}') }
		message := 'Warning: actions.json not found, action validation will be skipped: ${err}'
		host.warning(&message)
		return ActionManifest{}
	}
	root := keymapfile.parse_json(&content, false) or { return error('Failed to parse actions.json: ${err}') }
	key := 'actions'
	items := member(&root, key) or { return error('Failed to parse actions.json: missing actions') }
	if items.kind != .array_value { return error('actions must be an array') }
	mut actions := []ActionDef{}
	for value in items.children {
		name := required_string(&value, 'name')!
		human := required_string(&value, 'human_name')!
		aliases_value := member(&value, 'deprecated_aliases') or { return error('missing deprecated_aliases') }
		if aliases_value.kind != .array_value {
			return error('deprecated_aliases must be an array')
		}
		mut aliases := []string{}
		for alias in aliases_value.children {
			if alias.kind != .string_value {
				return error('deprecated_aliases must contain strings')
			}
			aliases << alias.text.clone()
		}
		mut schema := ?keymapfile.JsonValue(none)
		if found := member(&value, 'schema') {
			if found.kind != .null_value { schema = found.clone() }
		}
		message := optional_string(&value, 'deprecation_message')!
		docs := optional_string(&value, 'documentation')!
		actions << ActionDef{
			name:                name
			human_name:          human
			deprecated_aliases:  aliases
			schema:              schema
			deprecation_message: message.value
			docs:                docs.value
		}
	}
	actions.sort(a.name < b.name)
	definitions := if found := member(&root, 'schema_definitions') {
		found.clone()
	} else {
		keymapfile.json_object()
	}
	if definitions.kind != .object_value { return error('schema_definitions must be an object') }
	return ActionManifest{ actions: actions, schema_definitions: definitions }
}

pub fn generate_big_table_of_actions(resources &Resources) string {
	mut indexes := []int{len: resources.manifest.actions.len, init: index}
	// Source manifests are sorted on load; explicitly sorting the indexes also
	// honors programmatically constructed resources without cloning the actions.
	for i in 1 .. indexes.len {
		mut j := i
		for j > 0 && resources.manifest.actions[indexes[j]].name < resources.manifest.actions[indexes[j - 1]].name {
			indexes[j], indexes[j - 1] = indexes[j - 1], indexes[j]
			j--
		}
	}
	// Start the definition list with custom styling for better spacing
	mut output := '<dl style="line-height: 1.8;">\n'.to_owned()
	for index in indexes {
		action := &resources.manifest.actions[index]
		// Add the humanized action name as the term with margin
		output += '<dt style="margin-top: 1.5em; margin-bottom: 0.5em; font-weight: bold;"><code>'
		output += action.human_name + '</code></dt>\n'
		// Add the definition with keymap name and description
		output += '<dd style="margin-left: 2em; margin-bottom: 1em;">\n'
		// Add the description, escaping HTML if needed
		if description := action.docs {
			output += description.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;') + '<br>\n'
		}
		output += 'Keymap Name: <code>' + action.name + '</code><br>\n'
		if action.deprecated_aliases.len > 0 {
			output += 'Deprecated Alias(es): '
			for alias in action.deprecated_aliases { output += '<code>' + alias + '</code>, ' }
		}
		output += '\n</dd>\n'
	}
	// Close the definition list
	output += '</dl>\n'
	return output
}

pub fn keymap_schema_for_actions(actions &[]ActionDef, definitions &keymapfile.JsonValue, host &Host) keymapfile.JsonValue {
	mut generator := keymapfile.action_schema_generator()
	for i, key in definitions.keys {
		generator.definitions.put(key.clone(), definitions.children[i].clone())
	}
	mut schemas := []keymapfile.NamedSchema{}
	mut documentation := map[string]string{}
	mut deprecations := map[string]string{}
	mut messages := map[string]string{}
	for action in actions {
		// schemars accepts only JSON objects and booleans as schema values.
		mut schema := ?keymapfile.JsonValue(none)
		if item := action.schema {
			if item.kind in [.object_value, .boolean_value] { schema = item.clone() }
		}
		schemas << keymapfile.NamedSchema{ name: action.name.clone(), schema: schema }
		if doc := action.docs { documentation[action.name] = doc.clone() }
		if message := action.deprecation_message { messages[action.name] = message.clone() }
		for alias in action.deprecated_aliases {
			deprecations[alias] = action.name.clone()
			mut alias_schema := ?keymapfile.JsonValue(none)
			if item := action.schema {
				if item.kind in [.object_value, .boolean_value] { alias_schema = item.clone() }
			}
			schemas << keymapfile.NamedSchema{ name: alias.clone(), schema: alias_schema }
		}
	}
	return keymapfile.generate_json_schema(generator, schemas, &documentation, &deprecations, &messages, &host.keymap_host)
}
