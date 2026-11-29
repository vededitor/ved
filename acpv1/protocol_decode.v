// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

// json2.Any chooses floating point first. The SDK's serde_json::Value retains
// signed/unsigned 64-bit integers, so capture numeric tokens before conversion.
// Strings and all JSON syntax still use the standard checked json2 decoder.
struct ProtocolNumber implements IClone, json2.NumberDecoder {
mut:
	raw string
}

pub fn (mut number ProtocolNumber) from_json_number(raw_number string) ! {
	number.raw = raw_number.clone()
}

type ProtocolValue = []ProtocolValue
	| map[string]ProtocolValue
	| ProtocolNumber
	| string
	| bool
	| json2.Null

pub fn decode_protocol(text string) !json2.Any {
	value := json2.decode[ProtocolValue](text, strict: true)!
	return protocol_value_to_any(&value)
}

fn protocol_value_to_any(value &ProtocolValue) !json2.Any {
	match value {
		string { return json2.Any(value.clone()) }
		bool { return json2.Any(value) }
		json2.Null { return json2.Any(json2.Null{}) }
		ProtocolNumber {
			if value.raw != '-0' && !value.raw.contains('.') && !value.raw.contains('e') && !value.raw.contains('E') {
				if value.raw.starts_with('-') {
					if number := json2.decode[i64](value.raw.clone(), strict: true) {
						return json2.Any(number)
					}
				} else {
					if number := json2.decode[u64](value.raw.clone(), strict: true) {
						return json2.Any(number)
					}
				}
			}
			return json2.Any(json2.decode[f64](value.raw.clone(), strict: true)!)
		}
		[]ProtocolValue {
			mut values := []json2.Any{}
			for item in value { values << protocol_value_to_any(&item)! }
			return json2.Any(values)
		}
		map[string]ProtocolValue {
			mut values := map[string]json2.Any{}
			for key, item in value { values[key] = protocol_value_to_any(&item)! }
			return json2.Any(values)
		}
	}
}
