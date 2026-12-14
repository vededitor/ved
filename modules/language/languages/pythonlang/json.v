// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

import json2
import modules.foundation.utilpaths

pub fn json_parse(raw &string) !Json {
	_ = json2.decode[json2.Any](*raw, strict: true)!
	return Json{ raw: raw.clone() }
}

pub fn json_fields(value &Json) Fields {
	parsed := json2.decode[json2.Any](value.raw, strict: true) or { return Fields{} }
	if parsed is map[string]json2.Any {
		mut fields := map[string]string{}
		for key, item in parsed { fields[key] = json2.encode(item) }
		return Fields{ is_object: true, values: fields.clone() }
	}
	return Fields{}
}

pub fn json_object(fields &map[string]string) Json {
	mut keys := fields.keys()
	keys.sort()
	mut parts := []string{}
	for key in keys { parts << json2.encode(key.clone()) + ':' + fields[key] }
	return Json{ raw: '{' + parts.join(',') + '}' }
}

fn json_string(text &string) string { return json2.encode(*text) }

fn json_array(values &[]string) string { return '[' + values.join(',') + ']' }

fn string_field(fields &Fields, key string) Text {
	if key !in fields.values { return Text{} }
	parsed := json2.decode[json2.Any](fields.values[key], strict: true) or { return Text{} }
	if parsed is string { return Text{ present: true, value: parsed.clone() } }
	return Text{}
}

fn field(fields &Fields, key string) Json { return Json{ raw: fields.values[key] or { 'null' } } }

fn child_fields(fields &Fields, key string) Fields {
	value := field(fields, key.clone())
	return json_fields(&value)
}

fn set_object(mut fields Fields, key string, child &Fields) {
	fields.values[key] = json_object(&child.values).raw.clone()
}

fn object_or_empty(value &Json) Fields {
	fields := json_fields(value)
	if fields.is_object { return fields.clone() }
	return Fields{ is_object: true }
}

fn insert_default_object(mut fields Fields, key string) {
	if key !in fields.values { fields.values[key] = '{}' }
}

fn json_has_toolchain_path(fields &Fields) bool {
	python := child_fields(fields, 'python')
	return python.is_object && ('pythonPath' in python.values || 'venvPath' in python.values)
}

// Nested settings win; missing nested keys are filled by the legacy flat object.
// Non-object server settings are preserved, including null and scalar values.
pub fn normalize_pyright_analysis_configuration(mut workspace Json, section string) {
	mut root := json_fields(&workspace)
	if !root.is_object { return }
	flat_key := section + '.analysis'
	server := child_fields(&root, section.clone())
	nested := child_fields(&server, 'analysis')
	flat := child_fields(&root, flat_key.clone())
	if !nested.is_object && !flat.is_object { return }
	mut merged := if nested.is_object { nested.clone() } else { flat.clone() }
	if nested.is_object && flat.is_object {
		for key, value in flat.values {
			if key !in merged.values { merged.values[key] = value.clone() }
		}
	}
	insert_default_object(mut root, section.clone())
	mut target := child_fields(&root, section.clone())
	if !target.is_object { return }
	set_object(mut target, 'analysis', &merged)
	set_object(mut root, section.clone(), &target)
	set_object(mut root, flat_key.clone(), &merged)
	workspace = json_object(&root.values)
}

pub fn initialization_options() Json {
	// Minimal initialization; virtual environments are set by workspace configuration.
	return Json{ raw: '{"python":{"analysis":{"autoSearchPaths":true,"useLibraryCodeForTypes":true,"autoImportCompletions":true}}}' }
}

pub fn (adapter &Adapter) workspace_configuration(toolchain &Toolchain) !Json {
	reply := call(&adapter.host, &Request{ op: .settings, server: adapter.kind })!
	mut settings := if reply.present { reply.value.clone() } else { Json{} }
	match adapter.kind {
		.ty {
			if !reply.present { settings = Json{ raw: '{}' } }
			if toolchain.present {
				if data := toolchain_data_from_json(&toolchain.as_json, &adapter.host) {
					if data.environment.executable.present && data.environment.prefix.present {
						uri := call(&adapter.host, &Request{ op: .path_to_uri, path: data.environment.executable.value.clone() })!
						if uri.present {
							mut root := json_fields(&settings)
							if root.is_object && 'pythonExtension' !in root.values {
								executable := json_object(&{
									'uri':       json_string(&uri.text)
									'sysPrefix': json_string(&data.environment.prefix.value)
								})
								environment := json_object(&{
									'executable': executable.raw.clone()
								})
								root.values['pythonExtension'] = json_object(&{
									'activeEnvironment': environment.raw.clone()
								}).raw.clone()
								settings = json_object(&root.values)
							}
						}
					}
				}
			}
			return json_object(&{
				'ty': settings.raw.clone()
			})
		}
		.pyright, .basedpyright {
			mut root := object_or_empty(&settings)
			if adapter.kind == .basedpyright {
				// Basedpyright defaults to strict; source selects standard unless configured.
				insert_default_object(mut root, 'basedpyright.analysis')
				mut analysis := child_fields(&root, 'basedpyright.analysis')
				if analysis.is_object && 'typeCheckingMode' !in analysis.values {
					analysis.values['typeCheckingMode'] = '"standard"'
					set_object(mut root, 'basedpyright.analysis', &analysis)
				}
				// Ruff supplies organize imports by default.
				insert_default_object(mut root, 'basedpyright')
				mut based := child_fields(&root, 'basedpyright')
				if based.is_object && 'disableOrganizeImports' !in based.values {
					based.values['disableOrganizeImports'] = 'true'
					set_object(mut root, 'basedpyright', &based)
				}
			}
			if toolchain.present && !json_has_toolchain_path(&root) {
				if toolchain_configuration_valid(&toolchain.as_json, &adapter.host, adapter.kind == .basedpyright) {
					insert_default_object(mut root, 'python')
					mut python := child_fields(&root, 'python')
					// Pyright replaces scalar python configuration; Basedpyright preserves it.
					if !python.is_object && adapter.kind == .pyright {
						python = Fields{ is_object: true }
					}
					if python.is_object {
						python.values['pythonPath'] = json_string(&toolchain.path)
						set_object(mut root, 'python', &python)
					}
				}
			}
			settings = json_object(&root.values)
			section := if adapter.kind == .pyright { 'python' } else { 'basedpyright' }
			normalize_pyright_analysis_configuration(mut settings, section)
			return settings
		}
		.pylsp {
			if !reply.present {
				settings = Json{ raw: '{"plugins":{"pycodestyle":{"enabled":false},"rope_autoimport":{"enabled":true,"memory":true},"pylsp_mypy":{"enabled":false}},"rope":{"ropeFolder":null}}' }
			}
			if toolchain.present {
				mut root := object_or_empty(&settings)
				insert_default_object(mut root, 'plugins')
				mut plugins := child_fields(&root, 'plugins')
				if plugins.is_object {
					insert_default_object(mut plugins, 'jedi')
					mut jedi := child_fields(&plugins, 'jedi')
					if jedi.is_object && 'environment' !in jedi.values {
						jedi.values['environment'] = json_string(&toolchain.path)
						set_object(mut plugins, 'jedi', &jedi)
					}
					insert_default_object(mut plugins, 'pylsp_mypy')
					mut mypy := child_fields(&plugins, 'pylsp_mypy')
					if mypy.is_object && 'overrides' !in mypy.values {
						mypy.values['overrides'] = '["--python-executable",' + json_string(&toolchain.path) + ',"--cache-dir=/dev/null",true]'
						set_object(mut plugins, 'pylsp_mypy', &mypy)
					}
					set_object(mut root, 'plugins', &plugins)
				}
				settings = json_object(&root.values)
			}
			return json_object(&{
				'pylsp': settings.raw.clone()
			})
		}
		.pyrefly {
			if toolchain.present {
				if data := toolchain_data_from_json(&toolchain.as_json, &adapter.host) {
					mut root := object_or_empty(&settings)
					if data.environment.executable.present {
						path := call(&adapter.host, &Request{ op: .path_display, path: data.environment.executable.value.clone() })!
						root.values['pythonPath'] = json_string(&path.text)
					}
					settings = json_object(&root.values)
				}
			}
			return settings
		}
		.ruff { return settings }
	}
}

fn schema_entry(value &Json) Json {
	fields := json_fields(value)
	mut result := map[string]string{}
	doc := string_field(&fields, 'doc')
	if doc.present { result['markdownDescription'] = json_string(&doc.value) }
	if 'default' in fields.values { result['default'] = fields.values['default'].clone() }
	typ := string_field(&fields, 'value_type')
	if typ.present {
		if typ.value.contains('|') {
			mut values := []string{}
			for part in typ.value.split('|') {
				item := utilpaths.trim_unicode(&part).trim('"')
				if item.len > 0 { values << json_string(&item) }
			}
			if values.len > 0 {
				result['type'] = '"string"'
				result['enum'] = json_array(&values)
			}
		} else if typ.value.starts_with('list[') {
			result['type'] = '"array"'
			if typ.value.ends_with(']') {
				item := typ.value[5..typ.value.len - 1]
				item_type := match item {
					'str' { 'string' }
					'int' { 'integer' }
					'bool' { 'boolean' }
					else { 'string' }
				}
				result['items'] = json_object(&{
					'type': json_string(&item_type)
				}).raw.clone()
			}
		} else if typ.value.starts_with('dict[') {
			result['type'] = '"object"'
		} else {
			type_name := match typ.value {
				'bool' { 'boolean' }
				'int', 'usize' { 'integer' }
				else { 'string' }
			}
			result['type'] = json_string(&type_name)
		}
	}
	return json_object(&result)
}

fn schema_insert(mut properties Fields, parts &[]string, index int, value &Json) {
	key := parts[index].clone()
	if index == parts.len - 1 {
		properties.values[key] = schema_entry(value).raw.clone()
		return
	}
	if key !in properties.values { properties.values[key] = '{"type":"object","properties":{}}' }
	mut node := child_fields(&properties, key.clone())
	if !node.is_object { panic('should be an object') }
	insert_default_object(mut node, 'properties')
	mut children := child_fields(&node, 'properties')
	if !children.is_object { panic('properties should be an object') }
	schema_insert(mut children, parts, index + 1, value)
	set_object(mut node, 'properties', &children)
	set_object(mut properties, key.clone(), &node)
}

pub fn convert_ruff_schema(raw &Json) Json {
	source := json_fields(raw)
	if !source.is_object { return raw.clone() }
	mut properties := Fields{ is_object: true }
	mut keys := source.values.keys()
	keys.sort()
	for key in keys {
		parts := key.split('.')
		value := field(&source, key.clone())
		schema_insert(mut properties, &parts, 0, &value)
	}
	return json_object(&{
		'type':       '"object"'
		'properties': json_object(&properties.values).raw.clone()
	})
}

fn toolchain_configuration_valid(value &Json, host &Host, environment_only bool) bool {
	if environment_only {
		decoded := call(host, &Request{ op: .decode_environment, value: value.clone() }) or { return false }
		return decoded.present
	}
	_ = toolchain_data_from_json(value, host) or { return false }
	return true
}
