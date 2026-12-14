// SPDX-License-Identifier: GPL-3.0-or-later
module settingsstore

// Shared customizations are valid for both user and project settings schemas.
// BEGIN settings_store source comments L1224-L1228
// Configure the language-specific and LSP adapter schema replacements shared by
// both user and project settings.
// END settings_store source comments
pub fn configure_schema_generator(host &Host, generator u64, params &SettingsJsonSchemaParams) ! {
	language_ref := host.api().schema_subschema(host.id(), generator, .language_settings)!
	if params.language_names.len > 0 {
		mut languages := map[string]Json{}
		for name in params.language_names { languages[name.clone()] = language_ref.clone() }
		language_map := json_object({
			'type':         json_string('object')
			'errorMessage': json_string('No language with this name is installed.')
			'properties':   json_object(languages)
		})
		host.api().schema_replace(host.id(), generator, .language_to_settings, &language_map)!
		patterns_ref := host.api().schema_subschema(host.id(), generator, .file_type_patterns)!
		mut patterns := map[string]Json{}
		for name in params.language_names { patterns[name.clone()] = patterns_ref.clone() }
		file_type_map := json_object({
			'type':                 json_string('object')
			'errorMessage':         json_string('No language with this name is installed.')
			'properties':           json_object(patterns)
			'additionalProperties': patterns_ref.clone()
		})
		host.api().schema_replace(host.id(), generator, .file_type_map, &file_type_map)!
	}
	_ = host.api().schema_subschema(host.id(), generator, .lsp_settings)!
	definition_name := 'LspSettings'
	lsp_definition := host.api().schema_definition(host.id(), generator, &definition_name)!
	if params.lsp_adapter_names.len > 0 {
		if lsp_definition.kind != .object_value { return error('LspSettings should be an object') }
		mut adapters := map[string]Json{}
		for name in params.lsp_adapter_names {
			mut base := lsp_definition.clone()
			if 'properties' in base.properties {
				properties := base.properties['properties'].clone()
				if properties.kind == .object_value {
					mut replacements := properties.clone()
					replacements.properties['initialization_options'] = json_object({
						'$ref': json_string('${lsp_settings_schema_url_prefix}${name}/initialization_options')
					})
					replacements.properties['settings'] = json_object({
						'$ref': json_string('${lsp_settings_schema_url_prefix}${name}/settings')
					})
					base.properties['properties'] = replacements
				}
			}
			adapters[name.clone()] = base
		}
		lsp_map := json_object({
			'type':       json_string('object')
			'properties': json_object(adapters)
		})
		host.api().schema_replace(host.id(), generator, .lsp_settings_map, &lsp_map)!
	}
}

pub fn json_schema(host &Host, params &SettingsJsonSchemaParams) !Json {
	id := host.api().schema_new(host.id(), .user, SchemaOptions{})!
	mut generator := new_resource(host, .schema, id)
	defer { generator.drop() }
	configure_schema_generator(host, generator.id(), params)!
	if params.font_names.len > 0 {
		mut names := params.font_names.clone()
		for name in virtual_font_names { names << name.clone() }
		names.sort()
		mut unique := []string{}
		for name in names {
			if unique.len == 0 || unique[unique.len - 1] != name { unique << name.clone() }
		}
		font_schema := json_object({
			'type': json_string('string')
			'enum': json_strings(&unique)
		})
		host.api().schema_replace(host.id(), id, .font_family, &font_schema)!
	}
	if params.theme_names.len > 0 {
		themes := json_object({
			'type': json_string('string')
			'enum': json_strings(&params.theme_names)
		})
		host.api().schema_replace(host.id(), id, .theme, &themes)!
	}
	if params.icon_theme_names.len > 0 {
		themes := json_object({
			'type': json_string('string')
			'enum': json_strings(&params.icon_theme_names)
		})
		host.api().schema_replace(host.id(), id, .icon_theme, &themes)!
	}
	if params.action_names.len > 0 {
		actions := host.api().command_alias_schema(host.id(), params)!
		host.api().schema_replace(host.id(), id, .command_alias, &actions)!
	}
	return host.api().schema_root(host.id(), id, .user)
}

// Project schemas deliberately omit user-only font/theme/command replacements.
// BEGIN settings_store source comments L1364-L1365
// Generate only project-valid settings schemas; user-only font, theme and command
// alias customizations are intentionally absent.
// END settings_store source comments
pub fn project_json_schema(host &Host, params &SettingsJsonSchemaParams) !Json {
	id := host.api().schema_new(host.id(), .project, SchemaOptions{})!
	mut generator := new_resource(host, .schema, id)
	defer { generator.drop() }
	configure_schema_generator(host, generator.id(), params)!
	return host.api().schema_root(host.id(), id, .project)
}
