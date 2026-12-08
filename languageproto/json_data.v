// SPDX-License-Identifier: GPL-3.0-or-later
module languageproto

import json2
import math
import strconv

// Capture number tokens before json2.Any's float-first conversion can round
// an exact serde_json u64. The normalized representation owns its storage.
struct DiagnosticJsonNumber implements IClone, json2.NumberDecoder {
mut:
	encoded string
}

type DiagnosticJsonValue = []DiagnosticJsonValue
	| map[string]DiagnosticJsonValue
	| DiagnosticJsonNumber
	| string
	| bool
	| json2.Null

pub fn (mut number DiagnosticJsonNumber) from_json_number(raw string) ! {
	number.encoded = normalize_json_number(raw)!
}

fn normalize_json_number(raw string) !string {
	if raw != '-0' && !raw.contains('.') && !raw.contains('e') && !raw.contains('E') {
		if raw.starts_with('-') {
			if value := strconv.parse_int(raw, 10, 64) {
				return value.str()
			}
		} else {
			if value := strconv.parse_uint(raw, 10, 64) {
				return value.str()
			}
		}
	}
	value := strconv.atof64(raw, allow_extra_chars: false)!
	if math.is_inf(value, 0) || math.is_nan(value) { return error('JSON number exceeds finite range') }
	return encode_json_float(value)
}

// serde_json 1.0.154 uses zmij 1.0.23: shortest round-trip digits, fixed
// notation for decimal exponents -5 through 15, a decimal point for integral
// floats, and an explicit plus sign for positive scientific exponents.
fn encode_json_float(value f64) string {
	if value == 0 { return if math.signbit(value) { '-0.0' } else { '0.0' } }
	scientific := strconv.f64_to_str(value, 17)
	marker := scientific.index('e') or { panic('finite float lacks exponent') }
	exponent := scientific[marker + 1..].int()
	if exponent >= -5 && exponent <= 15 { return strconv.f64_to_str_l_with_dot(value) }
	sign := if exponent >= 0 { '+' } else { '' }
	return scientific[..marker] + 'e' + sign + exponent.str()
}

fn encode_json_data(value &DiagnosticJsonValue) string {
	match value {
		DiagnosticJsonNumber { return value.encoded.clone() }
		string { return json2.encode(value.clone()) }
		bool { return if value { 'true' } else { 'false' } }
		json2.Null { return 'null' }
		[]DiagnosticJsonValue {
			mut items := []string{}
			for item in value { items << encode_json_data(&item) }
			return '[' + items.join(',') + ']'
		}
		map[string]DiagnosticJsonValue {
			mut fields := []string{}
			for key, item in value { fields << json2.encode(key.clone()) + ':' + encode_json_data(&item) }
			return '{' + fields.join(',') + '}'
		}
	}
}
