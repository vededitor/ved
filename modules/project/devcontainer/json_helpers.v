// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import json2

pub fn clone_json_value(value &json2.Any) json2.Any {
	match value {
		string { return json2.Any(value.clone()) }
		[]json2.Any {
			mut result := []json2.Any{}
			for child in value { result << clone_json_value(&child) }
			return json2.Any(result)
		}
		map[string]json2.Any {
			mut result := map[string]json2.Any{}
			for key, child in value { result[key] = clone_json_value(&child) }
			return json2.Any(result)
		}
		else { return *value }
	}
}

pub fn (value &JsonValue) clone() JsonValue {
	raw := json2.Any(*value)
	return JsonValue(clone_json_value(&raw))
}

pub fn json_object(values map[string]JsonValue) JsonValue {
	mut result := map[string]json2.Any{}
	for key, value in values { result[key] = json2.Any(value.clone()) }
	return JsonValue(result)
}

pub fn json_array(values []JsonValue) JsonValue {
	mut result := []json2.Any{}
	for value in values { result << json2.Any(value.clone()) }
	return JsonValue(result)
}

pub fn json_string_value(value &JsonValue) ?string {
	if value is string { return value.clone() }
	return none
}

pub fn json_map(value &JsonValue) ?map[string]JsonValue {
	if value is map[string]json2.Any {
		mut result := map[string]JsonValue{}
		for key, entry in value { result[key] = JsonValue(clone_json_value(&entry)) }
		return result
	}
	return none
}

pub fn json_items(value &JsonValue) ?[]JsonValue {
	if value is []json2.Any {
		mut result := []JsonValue{}
		for entry in value { result << JsonValue(clone_json_value(&entry)) }
		return result
	}
	return none
}
