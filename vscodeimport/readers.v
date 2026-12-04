// SPDX-License-Identifier: GPL-3.0-or-later
module vscodeimport

import json2
import strconv
import encoding.utf8

// Preserve the distinction between integers and floating-point numbers and
// retain the full u64 range instead of decoding every number through f64.
struct RawNumber implements Owned, IClone {
mut:
	raw string
}

fn (mut number RawNumber) from_json_number(raw string) ! { number.raw = raw }

type Value = []Value | map[string]Value | string | bool | RawNumber | json2.Null

fn encode_value(value &Value) string {
	match value {
		[]Value {
			mut parts := []string{}
			for item in value { parts << encode_value(&item) }
			return '[' + parts.join(',') + ']'
		}
		map[string]Value {
			mut pairs := map[string]string{}
			for key, item in value { pairs[key] = encode_value(&item) }
			return json_object(&pairs)
		}
		string { return json2.encode(value.clone()) }
		bool { return value.str() }
		RawNumber { return value.raw.clone() }
		json2.Null { return 'null' }
	}
}

fn object_fields(raw &string) ?map[string]string {
	cleaned := jsonc_clean(raw) or { return none }
	parsed := json2.decode[Value](cleaned, strict: true) or { return none }
	if parsed is map[string]Value {
		mut result := map[string]string{}
		for key, item in parsed { result[key] = encode_value(&item) }
		return result
	}
	return none
}

fn string_value(raw &string) ?string {
	v := json2.decode[json2.Any](*raw, strict: false) or { return none }
	if v is string { return v.clone() }
	return none
}

fn json_strings(values &[]string) string { return json2.encode(values.clone()) }

fn json_object(values &map[string]string) string {
	mut keys := values.keys()
	keys.sort()
	mut parts := []string{}
	for k in keys { parts << json2.encode(k.clone()) + ':' + values[k] }
	return '{' + parts.join(',') + '}'
}

pub fn (section &Section) json() string { return json_object(&section.fields) }

pub fn (content &SettingsContent) json() string {
	mut fields := content.values.fields.clone()
	for name, section in content.sections { fields[name] = section.json() }
	return json_object(&fields)
}

pub fn parse_settings(raw &string, source Source, path string, platform Platform) !VsCodeSettings {
	fields := object_fields(raw) or { return error('settings must be a JSON object') }
	return VsCodeSettings{ source: source, path: arc_path(path), platform: platform, content: fields }
}

pub fn load_user_settings(source Source, host &Host, platform Platform) !VsCodeSettings {
	candidates := call(host, &Request{ op: .candidate_paths, source: source })!
	mut selected := ''
	for path in candidates.paths {
		present := call(host, &Request{ op: .is_file, path: path.clone() })!
		if present.present { selected = path.clone() }
	}
	if selected == '' {
		return error('No settings file found, expected to find it in one of the following paths:\n' + candidates.paths.join('\n'))
	}
	loaded := call(host, &Request{ op: .load, path: selected.clone() }) or { return error('Error loading ${source} settings file from ${selected}: ${err}') }
	return parse_settings(&loaded.text, source, selected.clone(), platform) or { return error('Error parsing ${source} settings file from ${selected}: ${err}') }
}

pub fn (s &VsCodeSettings) read_value(setting string) ?string {
	value := s.content[setting] or { return none }
	return value.clone()
}

pub fn (s &VsCodeSettings) read_str(setting string) ?string {
	raw := s.read_value(setting) or { return none }
	return string_value(&raw)
}

pub fn (s &VsCodeSettings) read_string(setting string) ?string { return s.read_str(setting) }

pub fn (s &VsCodeSettings) read_window_title_format() ?string {
	raw := s.read_string('window.title') or { return none }
	translated := translate_vscode_window_title_format(&raw)
	// If every placeholder is dropped during translation, keep Zed's
	// default title behavior instead of importing a template that
	// renders as nothing but whitespace.
	if trim_unicode(&translated) == '' { return none }
	return translated
}

pub fn (s &VsCodeSettings) read_bool(setting string) ?bool {
	raw := s.read_value(setting) or { return none }
	if raw == 'true' { return true }
	if raw == 'false' { return false }
	return none
}

pub fn (s &VsCodeSettings) read_f32(setting string) ?f32 {
	raw := s.read_value(setting) or { return none }
	if raw == '' || raw[0] !in [`-`, `0`, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9`] {
		return none
	}
	return f32(strconv.atof64(raw.clone()) or { return none })
}

pub fn (s &VsCodeSettings) read_u64(setting string) ?u64 {
	raw := s.read_value(setting) or { return none }
	if raw == '' || !raw.bytes().all(it >= `0` && it <= `9`) { return none }
	return strconv.parse_uint(raw.clone(), 10, 64) or { return none }
}

pub fn (s &VsCodeSettings) read_usize(setting string) ?u64 {
	v := s.read_u64(setting) or { return none }
	$if x32 {
		if v > u64(0xffffffff) { return none }
	}
	return v
}

pub fn (s &VsCodeSettings) read_u32(setting string) ?u32 {
	v := s.read_u64(setting) or { return none }
	if v > u64(0xffffffff) { return none }
	return u32(v)
}

pub fn (s &VsCodeSettings) read_enum(setting string, mappings &map[string]string) ?string {
	value := s.read_str(setting) or { return none }
	raw := mappings[value] or { return none }
	return raw.clone()
}

pub fn (s &VsCodeSettings) read_fonts(setting string) Fonts {
	css := s.read_str(setting) or { return Fonts{} }
	mut buffer := ''
	mut quote := rune(0)
	mut fonts := []string{}
	for ch in css.runes() {
		if quote == 0 && ch in [`"`, `'`] {
			quote = ch
		} else if quote != 0 && ch == quote {
			quote = 0
		} else if ch == `,` && quote == 0 {
			trimmed := trim_unicode(&buffer)
			if trimmed != '' { fonts << trimmed.clone() }
			buffer = ''
		} else {
			buffer += ch.str()
		}
	}
	trimmed := trim_unicode(&buffer)
	if trimmed != '' { fonts << trimmed.clone() }
	if fonts.len == 0 { return Fonts{} }
	primary := fonts[0].clone()
	return Fonts{ primary: primary, fallbacks: fonts[1..].clone() }
}

fn put_bool(s &VsCodeSettings, mut out Section, target string, key string) {
	if v := s.read_bool(key) { out.fields[target] = v.str() }
}

fn put_string(s &VsCodeSettings, mut out Section, target string, key string) {
	if v := s.read_string(key) { out.fields[target] = json2.encode(v) }
}

fn put_float(s &VsCodeSettings, mut out Section, target string, key string) {
	if v := s.read_f32(key) { out.fields[target] = json2.encode(v) }
}

fn put_uint(s &VsCodeSettings, mut out Section, target string, key string, nonzero bool, bits32 bool) {
	if v := s.read_u64(key) {
		if (!nonzero || v > 0) && (!bits32 || v <= u64(0xffffffff)) { out.fields[target] = v.str() }
	}
}

fn put_enum(s &VsCodeSettings, mut out Section, target string, key string, mappings map[string]string) {
	if v := s.read_enum(key, &mappings) { out.fields[target] = v.clone() }
}

fn put_child(mut out Section, name string, child Section) {
	if child.fields.len > 0 { out.fields[name] = child.json() }
}

pub fn skip_default(value Section) ?Section {
	if value.fields.len == 0 { return none }
	return value
}

fn trim_unicode(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && utf8.is_space(runes[start]) { start++ }
	for end > start && utf8.is_space(runes[end - 1]) { end-- }
	return runes[start..end].string()
}
