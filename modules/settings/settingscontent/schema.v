// SPDX-License-Identifier: GPL-3.0-or-later
module settingscontent

import modules.settings.languagecontent
import modules.settings.themecontent

fn schema_members(source &string) !map[string]string {
	mut result := map[string]string{}
	for member in json_members(source, json_root_span(source)!)! {
		result[member.name.clone()] = (*source)[member.value.start..member.value.end]
	}
	return result
}

fn import_schema_document(source &string, mut definitions map[string]string) !string {
	fields := schema_members(source)!
	if '\$defs' in fields {
		raw := fields['\$defs'].clone()
		nested := schema_members(&raw)!
		for key, value in &nested { definitions[key.clone()] = value.clone() }
	}
	if '\$ref' in fields {
		reference := fields['\$ref'].clone()
		name := string_from_json(&reference)!.all_after('#/\$defs/')
		if name in definitions { return definitions[name].clone() }
	}
	return source.clone()
}

pub fn json_schema(name &string, host &SiblingCodecs) !string {
	mut definitions := map[string]string{}
	theme := themecontent.theme_settings_content_json_schema()
	_ = import_schema_document(&theme, mut definitions)!
	language_name := 'AllLanguageSettingsContent'
	language := languagecontent.json_schema(&language_name)!
	_ = import_schema_document(&language, mut definitions)!
	names := external_schema_names()
	kinds := external_schema_kinds()
	for index, key in names {
		document := host.schema(kinds[index])
		definitions[key.clone()] = import_schema_document(&document, mut definitions)!
	}
	project_doc := host.schema(.project_settings_content)
	project_schema := import_schema_document(&project_doc, mut definitions)!
	definitions['ProjectSettingsContent'] = '{"allOf":[' + project_schema + ',{"\$ref":"#/\$defs/AllLanguageSettingsContent"}]}'
	local := local_schema_definitions()
	local_definitions := schema_members(&local)!
	for key, value in &local_definitions { definitions[key.clone()] = value.clone() }
	if *name !in definitions { return error('unknown settings schema: ${*name}') }
	mut entries := []string{}
	for key, value in &definitions { entries << quote_text(&key) + ':' + *value }
	reference := '#/\$defs/' + *name
	return '{"\$ref":' + quote_text(&reference) + ',"\$defs":{' + entries.join(',') + '}}'
}
