module settingsaction

import json2

// Owned transparent newtypes preserve the Rust String ownership boundary.
pub struct ActionName implements IClone {
	value string
}

pub struct CommandAliasTarget implements IClone {
	value string
}

pub struct ActionWithArguments implements IClone {
pub:
	value string = 'null'
}

pub struct Schema implements IClone {
pub:
	value string
}

pub fn new_action_name(name string) ActionName {
	return ActionName{value: name}
}

pub fn new_command_alias_target(name string) CommandAliasTarget {
	return CommandAliasTarget{value: name}
}

pub fn (name &ActionName) str() string {
	return name.value.clone()
}

pub fn (name &CommandAliasTarget) str() string {
	return name.value.clone()
}

pub fn (name &'a ActionName) as_ref['a]() &'a string {
	return &name.value
}

pub fn (name &'a CommandAliasTarget) as_ref['a]() &'a string {
	return &name.value
}

pub fn action_name_schema_name() string {
	return 'ActionName'
}

pub fn alias_target_schema_name() string {
	return 'CommandAliasTarget'
}

pub fn action_arguments_schema_name() string {
	return 'ActionWithArguments'
}

pub fn action_name_json_schema() Schema {
	return Schema{value: 'true'}
}

pub fn alias_target_json_schema() Schema {
	return Schema{value: 'true'}
}

pub fn action_arguments_json_schema() Schema {
	return Schema{value: 'true'}
}

fn add_deprecation(mut fields []string, message string) {
	fields << '"deprecationMessage":' + json2.encode(message)
}

fn add_description(mut fields []string, description &string) {
	fields << '"description":' + json2.encode(*description)
}

fn alternatives(names &[]string, documentation &map[string]string, deprecations &map[string]string,
	messages &map[string]string) []string {
	mut result := []string{cap: names.len}
	for name in names {
		mut fields := ['"type":"string"', '"const":' + json2.encode(*name)]
		if message := messages[*name] {
			add_deprecation(mut fields, message.clone())
		} else if replacement := deprecations[*name] {
			add_deprecation(mut fields, 'Deprecated, use ${replacement}')
		}
		if description := documentation[*name] {
			add_description(mut fields, &description)
		}
		result << '{' + fields.join(',') + '}'
	}
	return result
}

pub fn build_action_schema(names &[]string, documentation &map[string]string,
	deprecations &map[string]string, messages &map[string]string) Schema {
	entries := alternatives(names, documentation, deprecations, messages)
	return Schema{value: '{"anyOf":[' + entries.join(',') + ']}'}
}

pub fn build_alias_schema(names &[]string, documentation &map[string]string,
	deprecations &map[string]string, messages &map[string]string) Schema {
	mut entries := alternatives(names, documentation, deprecations, messages)
	mut excluded := []string{cap: names.len + 1}
	for name in names {
		excluded << '{"const":' + json2.encode(*name) + '}'
	}
	// Arbitrary command strings are allowed, but unknown namespace::action
	// names should warn rather than look like registered actions.
	excluded << '{"pattern":"::"}'
	entries << '{"type":"string","not":{"anyOf":[' + excluded.join(',') + ']}}'
	return Schema{value: '{"anyOf":[' + entries.join(',') + ']}'}
}

// Rust's transparent serde and MergeFrom derives operate on the wrapped value.
pub fn (name &ActionName) to_json() string { return json2.encode(name.value) }
pub fn (name &CommandAliasTarget) to_json() string { return json2.encode(name.value) }

pub fn action_name_from_json(text &string) !ActionName {
	value := json2.decode[json2.Any](*text)!
	if value is string { return new_action_name(value.clone()) }
	return error('ActionName must be a JSON string')
}
pub fn alias_target_from_json(text &string) !CommandAliasTarget {
	value := json2.decode[json2.Any](*text)!
	if value is string { return new_command_alias_target(value.clone()) }
	return error('CommandAliasTarget must be a JSON string')
}
pub fn action_arguments_from_json(text &string) !ActionWithArguments {
	value := json2.decode[json2.Any](*text)!
	return ActionWithArguments{value: json2.encode(value)}
}
pub fn (name &ActionWithArguments) to_json() string { return name.value.clone() }

pub fn (mut target ActionName) merge_from(source ActionName) { target = source }
pub fn (mut target CommandAliasTarget) merge_from(source CommandAliasTarget) { target = source }
