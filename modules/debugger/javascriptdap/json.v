module javascriptdap

import json2

fn quote(value &string) string { return json2.Any(value.clone()).json_str() }
fn object(value &JsonValue) ?map[string]string {
	parsed := json2.decode[json2.Any](value.encoded.clone()) or { return none }
	if parsed is map[string]json2.Any {
		mut result := map[string]string{}
		for key, field in parsed { result[key.clone()] = field.json_str() }
		return result
	}
	return none
}
fn encode_object(fields &map[string]string) JsonValue {
	mut keys := fields.keys()
	keys.sort()
	mut parts := []string{cap: keys.len}
	for key in keys { parts << quote(&key) + ':' + fields[key].clone() }
	return JsonValue{ encoded: '{' + parts.join(',') + '}' }
}
fn string_field(fields &map[string]string, key string) ?string {
	if key !in fields { return none }
	parsed := json2.decode[json2.Any](fields[key].clone()) or { return none }
	if parsed is string { return parsed.clone() }
	return none
}
fn array_json(items &[]string) string {
	mut parts := []string{cap: items.len}
	for item in items { parts << quote(item) }
	return '[' + parts.join(',') + ']'
}
fn string_map_json(items &map[string]string) string {
	mut fields := map[string]string{}
	for key, value in items { fields[key.clone()] = quote(value) }
	return encode_object(&fields).encoded
}
fn copy_strings(items &map[string]string) map[string]string {
	mut copied := map[string]string{}
	for key, value in items { copied[key.clone()] = value.clone() }
	return copied
}
fn decode_env(encoded &string) ?map[string]string {
	parsed := json2.decode[json2.Any](encoded.clone()) or { return none }
	if parsed is map[string]json2.Any {
		mut result := map[string]string{}
		for key, value in parsed {
			if value is string { result[key.clone()] = value.clone() } else { return none }
		}
		return result
	}
	return none
}

// The POSIX shell splitter is an external ShellKind operation in Rust. This
// local implementation preserves quoting and escaping, without executing input.
pub fn split_posix(command &string) ?[]string {
	mut words := []string{}
	mut word := []u8{}
	mut mode := u8(0)
	mut started := false
	mut i := 0
	for i < command.len {
		ch := (*command)[i]
		if mode == `'` {
			if ch == `'` { mode = 0 } else { word << ch }
		} else if mode == `"` {
			if ch == `"` { mode = 0
			} else if ch == `\\` && i + 1 < command.len {
				i++
				next := (*command)[i]
				if next in [`$`, u8(96), `"`, `\\`] { word << next
				} else if next != `\n` { word << `\\`; word << next }
			} else { word << ch }
		} else {
			if ch in [` `, `\t`, `\r`, `\n`] {
				if started { words << word.clone().bytestr(); word.clear(); started = false }
			} else if ch in [`'`, `"`] { mode = ch; started = true
			} else if ch == `\\` {
				i++
				if i >= command.len { return none }
				if (*command)[i] != `\n` { word << (*command)[i]; started = true }
			} else { word << ch; started = true }
		}
		i++
	}
	if mode != 0 { return none }
	if started { words << word.bytestr() }
	return words
}
