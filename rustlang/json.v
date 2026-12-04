// SPDX-License-Identifier: GPL-3.0-or-later
module rustlang

import json2

pub fn json_parse(raw &string) !Json {
	_ = json2.decode[json2.Any](*raw, strict: true)!
	return Json{ raw: raw.clone() }
}

pub fn json_fields(value &Json) Fields {
	parsed := json2.decode[json2.Any](value.raw, strict: true) or { return Fields{} }
	if parsed is map[string]json2.Any {
		mut fields := map[string]string{}
		for key, item in parsed {
			fields[key] = json2.encode(item)
		}
		return Fields{ is_object: true, values: fields.clone() }
	}
	return Fields{}
}

pub fn json_object(fields &map[string]string) Json {
	mut keys := fields.keys()
	keys.sort()
	mut parts := []string{}
	for key in keys {
		parts << json2.encode(key.clone()) + ':' + fields[key]
	}
	return Json{ raw: '{' + parts.join(',') + '}' }
}

fn json_array(values &[]string) string { return '[' + values.join(',') + ']' }

fn field(fields &Fields, key string) Json {
	return Json{ raw: (fields.values[key] or { 'null' }).clone() }
}

fn child_fields(fields &Fields, key string) Fields {
	value := field(fields, key.clone())
	return json_fields(&value)
}

fn set_object(mut fields Fields, key string, child &Fields) {
	fields.values[key] = json_object(&child.values).raw.clone()
}

fn string_field(fields &Fields, key string) Text {
	if key !in fields.values { return Text{} }
	parsed := json2.decode[json2.Any](fields.values[key], strict: true) or { return Text{} }
	if parsed is string { return Text{ present: true, value: parsed.clone() } }
	return Text{}
}

fn json_items(value &Json) ?[]Json {
	parsed := json2.decode[json2.Any](value.raw, strict: true) or { return none }
	if parsed is []json2.Any {
		mut values := []Json{}
		for item in parsed { values << Json{ raw: json2.encode(item) } }
		return values
	}
	return none
}

fn strings_from_json(value &Json) ![]string {
	values := json_items(value) or { return error('expected JSON string array') }
	mut output := []string{}
	for item in values {
		decoded := json2.decode[json2.Any](item.raw, strict: true)!
		if decoded is string {
			output << decoded.clone()
		} else {
			return error('expected JSON string')
		}
	}
	return output
}

fn required_string(fields &Fields, key string) !string {
	text := string_field(fields, key.clone())
	if !text.present { return error('missing or invalid string field: ${key}') }
	return text.value.clone()
}

fn schema_insert(mut properties Fields, parts &[]string, index int, value &Json) {
	key := parts[index].clone()
	if index == parts.len - 1 {
		properties.values[key] = value.raw.clone()
		return
	}
	if key !in properties.values { properties.values[key] = '{"type":"object","properties":{}}' }
	mut node := child_fields(&properties, key.clone())
	if !node.is_object { panic('should be an object') }
	if 'properties' !in node.values { node.values['properties'] = '{}' }
	mut children := child_fields(&node, 'properties')
	if !children.is_object { panic('properties should be an object') }
	schema_insert(mut children, parts, index + 1, value)
	set_object(mut node, 'properties', &children)
	set_object(mut properties, key.clone(), &node)
}

pub fn convert_rust_analyzer_schema(raw &Json) Json {
	array := json_items(raw) or { return raw.clone() }
	mut properties := Fields{ is_object: true }
	for item in array {
		object := json_fields(&item)
		props := child_fields(&object, 'properties')
		if !props.is_object { continue }
		// serde_json's default object order is lexical. Preserve it when keys collide.
		mut keys := props.values.keys()
		keys.sort()
		for key in keys {
			parts := key.split('.')
			start := if parts.len > 0 && parts[0] == server_name { 1 } else { 0 }
			if start == parts.len { continue }
			path := parts[start..].clone()
			value := field(&props, key.clone())
			schema_insert(mut properties, &path, 0, &value)
		}
	}
	return json_object(&{
		'type':       '"object"'
		'properties': json_object(&properties.values).raw.clone()
	})
}

fn merge_json(source &Json, target &Json) Json {
	from := json_fields(source)
	mut into := json_fields(target)
	if from.is_object && into.is_object {
		for key, raw in from.values {
			child := Json{ raw: raw.clone() }
			current := field(&into, key.clone())
			into.values[key] = merge_json(&child, &current).raw.clone()
		}
		return json_object(&into.values)
	}
	return source.clone()
}

pub fn prepare_initialize_params(original InitializeParams, enable_lsp_tasks bool) InitializeParams {
	mut result := original
	mut commands := ['"rust-analyzer.showReferences"', '"rust-analyzer.gotoLocation"',
		'"rust-analyzer.triggerParameterHints"', '"rust-analyzer.rename"']
	if enable_lsp_tasks { commands << '"rust-analyzer.runSingle"' }
	mut fields := map[string]string{}
	fields['commands'] = json_object(&{
		'commands': json_array(&commands)
	}).raw.clone()
	if enable_lsp_tasks { fields['runnables'] = '{"kinds":["cargo","shell"]}' }
	experimental := json_object(&fields)
	result.experimental = if result.has_experimental {
		merge_json(&experimental, &result.experimental)
	} else {
		experimental.clone()
	}
	result.has_experimental = true
	return result
}

pub fn (adapter &Adapter) initialization_options_schema() ?Json {
	command := call(&adapter.host, &Request{
		op:                    .language_server_command
		allow_path_lookup:     true
		allow_binary_download: false
		pre_release:           false
	}) or { return none }
	if !command.present { return none }
	output := call(&adapter.host, &Request{
		op:   .exec
		path: command.binary.path.clone()
		args: ['--print-config-schema']
	}) or {
		native_log(&adapter.host, 'debug', 'failed to execute rust-analyzer config-schema command: ${err}')
		return none
	}
	if !output.success { return none }
	raw := json_parse(&output.text) or {
		native_log(&adapter.host, 'debug', "failed to parse rust-analyzer's JSON schema output: ${err}")
		return none
	}
	// Convert rust-analyzer's array-based schema format to nested JSON Schema.
	return convert_rust_analyzer_schema(&raw)
}

pub fn semantic_token_rules(host &Host) Json {
	reply := call(host, &Request{ op: .semantic_rules, path: 'rust/semantic_token_rules.json' }) or {
		panic('failed to parse rust semantic_token_rules.json: ${err}')
	}
	if !reply.present { panic('missing rust/semantic_token_rules.json') }
	return reply.value.clone()
}

pub fn (adapter &Adapter) client_command(name &string, arguments &[]Json) ?ClientCommand {
	if *name == 'rust-analyzer.showReferences' {
		return ClientCommand{ kind: .show_locations }
	}
	if *name == 'rust-analyzer.runSingle' {
		if arguments.len == 0 { return none }
		reply := call(&adapter.host, &Request{ op: .runnable_task, value: arguments[0].clone() }) or {
			return none
		}
		if !reply.present { return none }
		return ClientCommand{ kind: .schedule_task, task: reply.task.clone() }
	}
	return none
}

pub fn parse_cargo_metadata(raw &Json) !CargoMetadata {
	root := json_fields(raw)
	packages_value := field(&root, 'packages')
	packages := json_items(&packages_value) or { return error('missing packages array') }
	mut result := []CargoPackage{}
	for package in packages {
		fields := json_fields(&package)
		id := required_string(&fields, 'id')!
		manifest := required_string(&fields, 'manifest_path')!
		targets_value := field(&fields, 'targets')
		targets := json_items(&targets_value) or { return error('missing targets array') }
		mut result_targets := []CargoTarget{}
		for target in targets {
			properties := json_fields(&target)
			name := required_string(&properties, 'name')!
			src_path := required_string(&properties, 'src_path')!
			kind_value := field(&properties, 'kind')
			kind := strings_from_json(&kind_value)!
			mut required_features := []string{}
			if 'required-features' in properties.values {
				features_value := field(&properties, 'required-features')
				required_features = strings_from_json(&features_value)!
			}
			result_targets << CargoTarget{
				name:              name
				src_path:          src_path
				kind:              kind
				required_features: required_features
			}
		}
		result << CargoPackage{ id: id, manifest_path: manifest, targets: result_targets }
	}
	return CargoMetadata{ packages: result }
}
