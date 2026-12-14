// SPDX-License-Identifier: GPL-3.0-or-later
module golang

import json2

fn fields(raw &string) map[string]string {
	parsed := json2.decode[json2.Any](*raw, strict: true) or { return map[string]string{} }
	mut result := map[string]string{}
	if parsed is map[string]json2.Any {
		for key, item in parsed { result[key] = json2.encode(item) }
	}
	return result
}

fn object(values &map[string]string) string {
	mut keys := values.keys()
	keys.sort()
	mut parts := []string{}
	for key in keys { parts << json2.encode(key.clone()) + ':' + values[key] }
	return '{' + parts.join(',') + '}'
}

fn text_value(raw &string) ?string {
	value := json2.decode[json2.Any](*raw, strict: true) or { return none }
	if value is string { return value.clone() }
	return none
}

fn merge_json(source &string, target &string) string {
	if source.trim_space().starts_with('{') && target.trim_space().starts_with('{') {
		from := fields(source)
		mut into := fields(target)
		for key, val in from {
			old := (into[key] or { 'null' }).clone()
			into[key] = merge_json(&val, &old)
		}
		return object(&into)
	}
	return source.clone()
}

pub fn json_string_array(value &Json, key &string) []string {
	values := fields(&value.raw)
	raw := (values[*key] or { 'null' }).clone()
	parsed := json2.decode[json2.Any](raw, strict: true) or { return []string{} }
	mut result := []string{}
	if parsed is []json2.Any {
		for item in parsed { if item is string { result << item.clone() } }
	}
	return result
}
