// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

// Protocol payloads are owned snapshots. SDK extension fields, JSON null and
// absent fields remain distinct across the v1/v2 adapter boundary.
pub fn clone_protocol(value &json2.Any) json2.Any {
	match value {
		string { return json2.Any(value.clone()) }
		[]json2.Any {
			mut result := []json2.Any{}
			for child in value { result << clone_protocol(&child) }
			return json2.Any(result)
		}
		map[string]json2.Any {
			mut result := map[string]json2.Any{}
			for key, child in value { result[key] = clone_protocol(&child) }
			return json2.Any(result)
		}
		else { return *value }
	}
}

fn p_optional(value ?json2.Any) ?json2.Any {
	if item := value { return clone_protocol(&item) }
	return none
}

fn p_field(value &json2.Any, key string) ?json2.Any {
	if value is map[string]json2.Any {
		if item := value[key] { return clone_protocol(&item) }
	}
	return none
}

fn p_string(value &json2.Any) ?string {
	if value is string { return value.clone() }
	return none
}

fn p_string_field(value &json2.Any, key string) ?string {
	item := p_field(value, key) or { return none }
	return p_string(&item)
}

fn p_bool(value &json2.Any) ?bool {
	if value is bool { return value }
	return none
}

fn p_integer(value &json2.Any) ?i64 {
	match value {
		int { return i64(value) }
		i64 { return value }
		u64 {
			if value <= u64(max_i64) { return i64(value) }
		}
		f64 {
			if value >= -9223372036854775808.0 && value < 9223372036854775808.0 && value == f64(i64(value)) {
				return i64(value)
			}
		}
		f32 {
			if f64(value) >= -9223372036854775808.0 && f64(value) < 9223372036854775808.0 && f64(value) == f64(i64(value)) {
				return i64(value)
			}
		}
		else {}
	}
	return none
}

fn p_array(value &json2.Any) ?[]json2.Any {
	if value is []json2.Any {
		mut result := []json2.Any{}
		for item in value { result << clone_protocol(&item) }
		return result
	}
	return none
}

fn p_object(value &json2.Any) ?map[string]json2.Any {
	if value is map[string]json2.Any {
		mut copied_object := map[string]json2.Any{}
		for key, item in value { copied_object[key] = clone_protocol(&item) }
		return copied_object.clone()
	}
	return none
}

fn p_has(value &json2.Any, key string) bool {
	item := p_field(value, key) or { return false }
	return item !is json2.Null
}

fn p_strings(values []string) json2.Any {
	mut result := []json2.Any{}
	for value in values { result << json2.Any(value.clone()) }
	return json2.Any(result)
}

fn p_failure(message string) RpcFailure {
	return RpcFailure{ code: -32603, message: message }
}
