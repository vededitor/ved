// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/acp_thread/src/config_options.rs.
module acpconfigoptions

import json2

// Convert the whole batch before publishing any options to a session.
pub fn from_v1(options &[]json2.Any) ![]json2.Any {
	mut result := []json2.Any{cap: options.len}
	for option in *options {
		if option !is map[string]json2.Any { return error('Expected an object') }
		result << option_from_v1(option)!
	}
	return result
}

fn required_string(fields &map[string]json2.Any, key string) !string {
	if value := fields[key] {
		if value is string { return value.clone() }
	}
	return error('Missing or invalid field: ' + key)
}

// Preserve exact integer widths and nested nulls without a JSON round trip.
fn copy_meta(value &json2.Any) json2.Any {
	match value {
		string { return json2.Any(value.clone()) }
		[]json2.Any {
			mut items := []json2.Any{cap: value.len}
			for child in value { items << copy_meta(&child) }
			return json2.Any(items)
		}
		map[string]json2.Any { return copy_meta_fields(value) }
		else { return *value }
	}
}

fn copy_meta_fields(value &map[string]json2.Any) json2.Any {
	mut fields := map[string]json2.Any{}
	for key, child in *value { fields[key] = copy_meta(&child) }
	return json2.Any(fields)
}

fn named_fields(fields &map[string]json2.Any, description bool) !map[string]json2.Any {
	mut result := map[string]json2.Any{}
	result['name'] = required_string(fields, 'name')!
	if description {
		if text := fields['description'] {
			if text is string {
				result['description'] = text.clone()
			} else if text !is json2.Null {
				return error('Invalid configuration description')
			}
		}
	}
	if meta := fields['_meta'] {
		if meta !is json2.Null {
			if meta !is map[string]json2.Any { return error('Invalid configuration metadata') }
			result['_meta'] = copy_meta_fields(meta)
		}
	}
	return result
}

fn option_from_v1(fields &map[string]json2.Any) !json2.Any {
	mut result := named_fields(fields, true)!
	result['configId'] = required_string(fields, 'id')!
	kind := required_string(fields, 'type')!
	match kind {
		'boolean' {
			current := fields['currentValue'] or { return error('Missing configuration currentValue') }
			if current !is bool { return error('Invalid boolean configuration value') }
			result['currentValue'] = current
		}
		'select' {
			current := fields['currentValue'] or { return error('Missing configuration currentValue') }
			if current !is string { return error('Invalid select configuration value') }
			result['currentValue'] = current.clone()
			choices := fields['options'] or { return error('Missing configuration choices') }
			if choices !is []json2.Any { return error('Expected an array') }
			result['options'] = choices_from_v1(choices)!
		}
		else { return error('Unsupported legacy configuration option') }
	}
	result['type'] = kind
	if category := fields['category'] {
		// Known tags and Other(String) share their spelling on the wire.
		if category is string {
			result['category'] = category.clone()
		} else if category !is json2.Null {
			return error('Unsupported legacy configuration category')
		}
	}
	return json2.Any(result)
}

fn choices_from_v1(choices &[]json2.Any) ![]json2.Any {
	mut result := []json2.Any{cap: choices.len}
	mut grouped := false
	for i, choice in *choices {
		if choice !is map[string]json2.Any { return error('Unsupported legacy configuration choices') }
		is_group := 'group' in choice
		if i == 0 { grouped = is_group }
		if grouped != is_group { return error('Unsupported legacy configuration choices') }
		if !grouped {
			result << select_option_from_v1(choice)!
			continue
		}
		mut group := named_fields(choice, false)!
		group['groupId'] = required_string(choice, 'group')!
		items := choice['options'] or { return error('Missing group choices') }
		if items !is []json2.Any { return error('Expected an array') }
		mut converted := []json2.Any{cap: items.len}
		for item in items {
			if item !is map[string]json2.Any { return error('Unsupported legacy configuration choices') }
			converted << select_option_from_v1(item)!
		}
		group['options'] = converted
		result << json2.Any(group)
	}
	return result
}

fn select_option_from_v1(choice &map[string]json2.Any) !json2.Any {
	mut fields := named_fields(choice, true)!
	fields['value'] = required_string(choice, 'value')!
	return json2.Any(fields)
}

// Only boolean values carry a discriminator in v1. Never echo opaque payloads.
pub fn value_to_v1(value &json2.Any) !map[string]json2.Any {
	if value is map[string]json2.Any {
		kind := required_string(value, 'type')!
		if member := value['value'] {
			if kind == 'id' && member is string {
				return {'value': json2.Any(member.clone())}
			}
			if kind == 'boolean' && member is bool {
				return {'type': json2.Any('boolean'), 'value': json2.Any(member)}
			}
		}
	}
	return error('This configuration value is not supported by ACP v1')
}
