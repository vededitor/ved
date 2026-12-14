// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

fn json_decode_value(text string, host &Host) !JsonValue {
	reply := call_owned(host, Request{ op: .json_decode, texts: [text.clone()] })!
	if reply.state != .ready || reply.json_values.len != 1 {
		return error('invalid JSON value: ${reply.error}')
	}
	return reply.json_values[0].clone()
}

fn json_encode_value(value JsonValue, host &Host) !string {
	reply := call_owned(host, Request{ op: .json_encode, json_values: [value.clone()] })!
	if reply.state != .ready { return error('JSON serialization failed: ${reply.error}') }
	return reply.result.clone()
}

fn required_json_field(object &JsonValue, name string) !JsonValue {
	if object.kind != .object { return error('expected an object') }
	for field in object.fields { if field.name == name { return field.value.clone() } }
	return error('missing field `${name}`')
}

fn json_unsigned(value &JsonValue, max u64) !u64 {
	if value.kind != .number || !value.unsigned.present || value.unsigned.value > max {
		return error('expected unsigned integer in range 0..${max}')
	}
	return value.unsigned.value
}

pub fn parse_launch_browser(text string, host &Host) !LaunchBrowserParams {
	value := json_decode_value(text, host)!
	port := required_json_field(&value, 'serverPort')!
	params := required_json_field(&value, 'params')!
	if params.kind != .object { return error('params must be an object') }
	mut result := LaunchBrowserParams{ server_port: u16(json_unsigned(&port, 65535)!) }
	for field in params.fields { result.params[field.name] = field.value.encoded.clone() }
	for field in value.fields {
		if field.name != 'serverPort' && field.name != 'params' {
			result.other[field.name] = field.value.encoded.clone()
		}
	}
	return result.clone()
}

pub fn parse_kill_browser(text string, host &Host) !KillBrowserParams {
	value := json_decode_value(text, host)!
	if value.kind == .array {
		if value.elements.len != 1 {
			return error('KillCompanionBrowserParams sequence requires one field')
		}
		return KillBrowserParams{ launch_id: json_unsigned(&value.elements[0], u64(0xffffffffffffffff))! }
	}
	id := required_json_field(&value, 'launchId')!
	return KillBrowserParams{ launch_id: json_unsigned(&id, u64(0xffffffffffffffff))! }
}

fn json_unsigned_value(number u64) JsonValue {
	return JsonValue{ kind: .number, encoded: number.str(), unsigned: OptU64{ present: true, value: number } }
}

fn json_map_value(values &map[string]string, host &Host) !JsonValue {
	mut fields := []JsonField{}
	keys := ordered_string_keys(values.keys(), host)
	for key in keys {
		fields << JsonField{ name: key.clone(), value: json_decode_value(values[key], host)! }
	}
	return JsonValue{ kind: .object, fields: fields.clone() }
}

pub fn serialize_launch_browser(value &LaunchBrowserParams, host &Host) !string {
	params := json_map_value(&value.params, host)!
	mut fields := [
		JsonField{ name: 'serverPort', value: json_unsigned_value(u64(value.server_port)) },
		JsonField{ name: 'params', value: params.clone() },
	]
	keys := ordered_string_keys(value.other.keys(), host)
	for key in keys {
		fields << JsonField{ name: key.clone(), value: json_decode_value(value.other[key], host)! }
	}
	return json_encode_value(JsonValue{ kind: .object, fields: fields.clone() }, host)
}

pub fn serialize_kill_browser(value KillBrowserParams, host &Host) !string {
	return json_encode_value(JsonValue{ kind: .object, fields: [JsonField{ name: 'launchId', value: json_unsigned_value(value.launch_id) }] }, host)
}

fn json_string_value(text string, host &Host) string {
	return json_encode_value(JsonValue{ kind: .string_value, text: text.clone() }, host) or { panic(err.msg()) }
}

fn ordered_string_keys(keys []string, host &Host) []string {
	result := sync_call(host, Request{ op: .string_map_order, texts: keys.clone() })
	assert result.texts.len == keys.len
	for key in keys {
		assert key in result.texts
	}
	return result.texts.clone()
}
