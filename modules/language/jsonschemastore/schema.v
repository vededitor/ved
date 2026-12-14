// SPDX-License-Identifier: GPL-3.0-or-later
module jsonschemastore

import modules.settings.settingsjson as json
import sync.arc

pub fn inject_feature_flags_schema(mut schema json.JsonValue, mut runtime Runtime) {
	key := r'$defs'
	index := schema.key_index(&key)
	if index < 0 || schema.children[index].kind != .object_value { return }
	schema.children[index].put(runtime.feature_flags_schema_name(), runtime.feature_flags_schema())
}

pub fn generate_jsonc_schema() json.JsonValue {
	mut schema := json.json_object()
	schema.put(r'$schema', json.json_string(draft2019_09))
	schema.put('allowTrailingCommas', json.json_bool(true))
	schema.put(r'$defs', json.json_object())
	return schema
}

pub fn generate_inspector_style_schema(mut runtime Runtime) json.JsonValue {
	generator := SchemaGenerator{ deny_unknown_fields: true }
	return runtime.inspector_style_schema(&generator)
}

pub fn normalize_action_name(name &string) string { return name.replace('::', '__') }

pub fn denormalize_action_name(name &string) string { return name.replace('__', '::') }

pub fn normalized_action_file_name(name &string) string {
	return normalized_action_name_to_file_name(normalize_action_name(name))
}

pub fn normalized_action_name_to_file_name(name string) string { return name + '.json' }

pub fn root_schema_from_action_schema(action_schema ?json.JsonValue, mut generator SchemaGenerator) json.JsonValue {
	action := action_schema or { return json.json_bool(false) }
	meta := generator.meta_schema or { panic('meta_schema should be present in schemars settings') }
	mut root := json.json_object()
	root.put(r'$schema', json.json_string(meta.clone()))
	root.put('allowTrailingCommas', json.json_bool(true))
	root.put(r'$defs', generator.definitions.clone())
	object := ensure_schema_object(&action)
	for index in 0 .. object.keys.len {
		root.put(object.keys[index].clone(), object.children[index].clone())
	}
	return root
}

fn ensure_schema_object(value &json.JsonValue) json.JsonValue {
	if value.kind == .object_value { return value.clone() }
	assert value.kind == .boolean_value
	mut object := json.json_object()
	if !value.boolean { object.put('not', json.json_object()) }
	return object
}

pub fn all_schema_file_associations(languages &arc.Arc[LanguageRegistry], location ?&SettingsLocation, mut runtime Runtime) json.JsonValue {
	mut globs := []string{}
	for suffix in languages.get().jsonc_suffixes {
		globs << '*.${suffix}'
		globs << suffix.clone()
	}
	for glob in runtime.jsonc_file_type_overrides(location) { globs << glob.clone() }
	paths := runtime.paths()
	settings := schema_file_match(&paths.settings)
	keymap := schema_file_match(&paths.keymap)
	tasks := schema_file_match(&paths.tasks)
	debug_path := schema_file_match(&paths.debug_scenarios)
	snippet_path := paths.snippets_dir.trim_right('/\\') + '/*.json'
	snippets := schema_file_match(&snippet_path)
	mut result := []json.JsonValue{}
	result << association([settings], '${schema_uri_prefix}settings')
	result << association([paths.local_settings.clone()], '${schema_uri_prefix}project_settings')
	result << association([keymap], '${schema_uri_prefix}keymap')
	result << association([tasks, paths.local_tasks.clone()], '${schema_uri_prefix}tasks')
	result << association([debug_path, paths.local_debug.clone()], '${schema_uri_prefix}debug_tasks')
	result << association([snippets], '${schema_uri_prefix}snippets')
	result << association(['tsconfig.json'], '${schema_uri_prefix}tsconfig')
	result << association(['package.json'], '${schema_uri_prefix}package_json')
	result << association(globs, '${schema_uri_prefix}jsonc')
	if runtime.debug_assertions() {
		result << association(['zed-inspector-style.json'], '${schema_uri_prefix}zed_inspector_style')
	}
	for action in runtime.all_action_names() {
		normalized := normalize_action_name(&action)
		file_name := normalized_action_name_to_file_name(normalized.clone())
		result << association([file_name], '${schema_uri_prefix}action/${normalized}')
	}
	return json.json_array(result)
}

fn association(matches []string, url string) json.JsonValue {
	mut values := []json.JsonValue{}
	for value in matches { values << json.json_string(value.clone()) }
	mut entry := json.json_object()
	entry.put('fileMatch', json.json_array(values))
	entry.put('url', json.json_string(url))
	return entry
}

pub fn schema_file_match(path &string) string {
	normalized := path.replace('\\', '/')
	parts := normalized.split('/')
	assert parts.len >= 2
	return parts[parts.len - 2] + '/' + parts[parts.len - 1]
}
