// SPDX-License-Identifier: GPL-3.0-or-later
module vscodeimport

import json2
import strconv

fn uint_array(raw &string) ?[]string {
	values := json2.decode[[]Value](*raw, strict: false) or { return none }
	mut result := []string{}
	for value in values {
		if value is RawNumber {
			text := value.raw.clone()
			if text != '' && text.bytes().all(it >= `0` && it <= `9`) {
				number := strconv.parse_uint(text.clone(), 10, 64) or { continue }
				$if x32 {
					result << u32(number).str()
				} $else {
					result << number.str()
				}
			}
		}
	}
	return result
}

fn string_array(raw &string) ?[]string {
	parsed := json2.decode[json2.Any](*raw, strict: false) or { return none }
	if parsed is []json2.Any {
		mut values := []string{}
		for item in parsed { if item is string { values << item.clone() } }
		return values
	}
	return none
}

pub fn (s &VsCodeSettings) file_types() Section {
	// vscodes file association map is inverted from ours, so we flip the mapping before merging
	raw := s.read_value('files.associations') or { return Section{} }
	fields := object_fields(&raw) or { return Section{} }
	mut inverted := map[string][]string{}
	for pattern, value in fields {
		if language := string_value(&value) {
			mut patterns := (inverted[language] or { []string{} }).clone()
			if pattern !in patterns { patterns << pattern.clone() }
			inverted[language] = patterns.clone()
		}
	}
	mut out := Section{}
	for language, patterns in inverted { out.fields[language] = json_strings(&patterns) }
	return out
}

pub fn (s &VsCodeSettings) edit_predictions_settings_content() Section {
	raw := s.read_value('cursor.general.globalCursorIgnoreList') or { return Section{} }
	patterns := string_array(&raw) or { return Section{} }
	mut result := patterns.filter(it != '' && it != '...')
	if result.len == 0 { return Section{} }
	result << '...'
	return Section{
		fields: {
			'disabled_globs': json_strings(&result)
		}
	}
}

pub fn (s &VsCodeSettings) context_servers() Section {
	raw := s.read_value('mcp') or { return Section{} }
	servers := object_fields(&raw) or { return Section{} }
	mut out := Section{}
	for name, value in servers {
		config := object_fields(&value) or { continue }
		command_raw := (config['command'] or { 'null' }).clone()
		command := string_value(&command_raw) or { continue }
		mut args := []string{}
		if arg_raw := config['args'] {
			if arg_raw != 'null' {
				list := string_array(&arg_raw) or { continue }
				decoded := json2.decode[[]json2.Any](arg_raw.clone(), strict: false) or { continue }
				if list.len != decoded.len { continue }
				args = list.clone()
			}
		}
		mut env := 'null'
		if env_raw := config['env'] {
			if env_raw != 'null' {
				values := object_fields(&env_raw) or { continue }
				mut valid := true
				for _, v in values {
					if _ := string_value(&v) {
					} else {
						valid = false
						break
					}
				}
				if !valid { continue }
				env = json_object(&values)
			}
		}
		// note: we don't support envFile and type
		out.fields[name] = '{"enabled":true,"remote":false,"command":{"path":' + json2.encode(command) + ',"args":' + json_strings(&args) + ',"env":' + env + ',"timeout":null}}'
	}
	return out
}

pub fn enabled_patterns(raw &string) ?[]string {
	fields := object_fields(raw) or { return none }
	mut keys := fields.keys()
	keys.sort()
	mut result := []string{}
	for pattern in keys {
		// Zed reserves `...` for inheritance, not a literal path
		if pattern != '' && pattern != '...' && fields[pattern] == 'true' {
			result << pattern.clone()
		}
	}
	if result.len == 0 { return none }
	result << '...'
	return result
}

pub fn (s &VsCodeSettings) worktree_settings_content() Section {
	mut out := Section{
		fields: {
			'prevent_sharing_in_public_channels': 'false'
		}
	}
	if raw := s.read_value('files.exclude') {
		if patterns := enabled_patterns(&raw) {
			out.fields['file_scan_exclusions'] = json_strings(&patterns)
		}
	}
	// `files.watcherInclude` adds watch roots, not Git-ignore overrides
	// Zed cannot represent the writable exceptions in `files.readonlyExclude`
	mut has_exceptions := false
	if raw := s.read_value('files.readonlyExclude') {
		if patterns := object_fields(&raw) {
			for _, enabled in patterns {
				if enabled == 'true' {
					has_exceptions = true
					break
				}
			}
		}
	}
	if !has_exceptions {
		if raw := s.read_value('files.readonlyInclude') {
			if patterns := enabled_patterns(&raw) {
				out.fields['read_only_files'] = json_strings(&patterns)
			}
		}
	}
	return out
}

pub fn (s &VsCodeSettings) project_settings_content() Section {
	mut all := Section{
		fields: {
			'defaults':  s.default_language_settings_content().json()
			'languages': '{}'
		}
	}
	put_child(mut all, 'edit_predictions', s.edit_predictions_settings_content())
	put_child(mut all, 'file_types', s.file_types())
	return Section{
		fields: {
			'all_languages':   all.json()
			'worktree':        s.worktree_settings_content().json()
			'lsp':             '{}'
			'dap':             '{}'
			'context_servers': s.context_servers().json()
		}
	}
}

fn color(raw &string) ?string {
	text := string_value(raw) or { return none }
	trimmed := trim_unicode(&text)
	if !trimmed.starts_with('#') { return none }
	value := trimmed[1..]
	if value.len !in [3, 4, 6, 8] { return none }
	mut hex := ''
	if value.len < 5 {
		for ch in value { hex += ch.ascii_str() + ch.ascii_str() }
	} else {
		hex = value.clone()
	}
	if hex.len == 6 { hex += 'ff' }
	number := strconv.parse_uint(hex, 16, 32) or { return none }
	return '{"r":${f32((number >> 24) & 255) / 255.0},"g":${f32((number >> 16) & 255) / 255.0},"b":${f32((number >> 8) & 255) / 255.0},"a":${f32(number & 255) / 255.0}}'
}

pub fn (s &VsCodeSettings) semantic_token_rules() Section {
	raw := s.read_value('editor.semanticTokenColorCustomizations') or { return Section{} }
	custom := object_fields(&raw) or { return Section{} }
	rules_raw := (custom['rules'] or { 'null' }).clone()
	rules := object_fields(&rules_raw) or { return Section{} }
	mut keys := rules.keys()
	keys.sort()
	mut result := []string{}
	for key in keys {
		entry := (rules[key] or { 'null' }).clone()
		value := object_fields(&entry) or { continue }
		mut rule := Section{
			fields: {
				'token_type':      json2.encode(key.clone())
				'token_modifiers': '[]'
				'style':           '[]'
			}
		}
		mut underline := value['underline'] == 'true'
		strike := value['strikethrough'] == 'true'
		if value['bold'] in ['true', 'false'] {
			rule.fields['font_weight'] = if value['bold'] == 'true' { '"bold"' } else { '"normal"' }
		}
		if value['italic'] in ['true', 'false'] {
			rule.fields['font_style'] = if value['italic'] == 'true' {
				'"italic"'
			} else {
				'"normal"'
			}
		}
		style_raw := (value['fontStyle'] or { 'null' }).clone()
		style := string_value(&style_raw) or { '' }
		match style {
			'bold' {
				rule.fields['font_style'] = '"normal"'
				rule.fields['font_weight'] = '"bold"'
			}
			'italic' {
				rule.fields['font_style'] = '"italic"'
				rule.fields['font_weight'] = '"normal"'
			}
			'underline' { underline = true }
			'bold italic', 'italic bold' {
				rule.fields['font_style'] = '"italic"'
				rule.fields['font_weight'] = '"bold"'
			}
			'normal' {
				rule.fields['font_style'] = '"normal"'
				rule.fields['font_weight'] = '"normal"'
			}
			else {}
		}
		if underline { rule.fields['underline'] = '{"inherit_foreground":true}' }
		if strike { rule.fields['strikethrough'] = '{"inherit_foreground":true}' }
		if raw_color := value['foreground'] {
			if rgba := color(&raw_color) { rule.fields['foreground_color'] = rgba.clone() }
		}
		if raw_color := value['background'] {
			if rgba := color(&raw_color) { rule.fields['background_color'] = rgba.clone() }
		}
		result << rule.json()
	}
	if result.len == 0 { return Section{} }
	return Section{
		fields: {
			'rules': '[' + result.join(',') + ']'
		}
	}
}
