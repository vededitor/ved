// SPDX-License-Identifier: GPL-3.0-or-later
module replsshkernel

import json2
import math
import strconv

// serde_json::Value keeps unsigned integers distinct from floating-point
// values. Retain numeric tokens instead of decoding them through f64.
pub struct JsonNumber implements IClone, json2.NumberDecoder, json2.JsonEncoder {
pub mut:
	raw string
}

pub fn (mut number JsonNumber) from_json_number(raw string) ! {
	// serde_json without arbitrary_precision rejects a number that overflows
	// finite f64 storage, even when it is in an unknown connection field.
	// Checking its magnitude must not round the retained u64 integer token.
	value := strconv.atof64(raw) or { return error('number out of range') }
	if !math.is_finite(value) { return error('number out of range') }
	number.raw = raw.clone()
}
pub fn (number &JsonNumber) to_json() string { return number.raw.clone() }

pub type JsonValue = JsonNumber | string | bool | json2.Null | []JsonValue | map[string]JsonValue

pub struct ConnectionDocument implements IClone {
pub mut:
	fields map[string]JsonValue
}

pub fn parse_connection_file(raw string) !ConnectionDocument {
	value := json2.decode[JsonValue](raw, strict: true)!
	if value is map[string]JsonValue { return ConnectionDocument{value.clone()} }
	// serde_json accepts a non-object value; its later string-key indexing
	// produces null and the corresponding missing-port error after allocation.
	return ConnectionDocument{}
}

pub fn (document &ConnectionDocument) port(name string) !u16 {
	value := document.fields[name] or { return error('missing ${name}') }
	if value is JsonNumber {
		if value.raw.len == 0 || value.raw[0] == `-` || value.raw.contains_any('.eE') {
			return error('missing ${name}')
		}
		unsigned := strconv.parse_uint(value.raw, 10, 64) or { return error('missing ${name}') }
		// The source intentionally uses `as u16`, preserving its truncation.
		return u16(unsigned)
	}
	return error('missing ${name}')
}

pub fn (document &ConnectionDocument) local(ports [5]u16) ConnectionDocument {
	mut result := document.clone()
	names := ['shell_port', 'iopub_port', 'stdin_port', 'control_port', 'hb_port']
	for index, name in names {
		result.fields[name] = JsonValue(JsonNumber{ports[index].str()})
	}
	result.fields['ip'] = JsonValue('127.0.0.1'.to_owned())
	return result
}

pub fn (document &ConnectionDocument) pretty_json() string {
	return json2.encode(document.fields, prettify: true, indent_string: '  ')
}
