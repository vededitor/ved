// SPDX-License-Identifier: GPL-3.0-or-later
module terminaltool

import encoding.utf8
import json2

pub fn input_clone(value &Input) Input { return value.clone() }

pub fn sandboxed_input_clone(value &SandboxedInput) SandboxedInput { return value.clone() }

pub fn sandbox_input_clone(value &SandboxInput) SandboxInput { return value.clone() }

pub fn input_default() Input { return Input{} }

pub fn sandboxed_input_default() SandboxedInput { return SandboxedInput{} }

pub fn sandbox_input_default() SandboxInput { return SandboxInput{} }

pub fn selection_default() OutputSelection { return OutputSelection{} }

pub fn selection_copy(value OutputSelection) OutputSelection { return value }

fn wire_names(sandboxed bool) []string {
	mut names := ['command', 'cd', 'timeout_ms', 'head_lines', 'tail_lines']
	if sandboxed {
		names << ['allow_hosts', 'allow_all_hosts', 'fs_write_paths', 'allow_fs_write_all',
			'unsandboxed', 'reason']
	}
	return names
}

// JSON syntax is validated by json2 first. This token splitter retains integer
// lexemes so u64 accepts neither -0, floating values, nor overflowing numbers.
// It also retains duplicate known object keys, which an intermediate map loses.
fn json_parts(body &string) []string {
	mut parts := []string{}
	mut depth := 0
	mut quoted := false
	mut escaped := false
	mut start := 0
	for i in 0 .. body.len {
		b := (*body)[i]
		if quoted {
			if escaped {
				escaped = false
			} else if b == `\\` {
				escaped = true
			} else if b == `"` {
				quoted = false
			}
			continue
		}
		if b == `"` {
			quoted = true
		} else if b in [`[`, `{`] {
			depth++
		} else if b in [`]`, `}`] {
			depth--
		} else if b == `,` && depth == 0 {
			parts << (*body)[start..i].trim_space()
			start = i + 1
		}
	}
	tail := (*body)[start..].trim_space()
	if tail.len > 0 { parts << tail.clone() }
	return parts
}

fn object_colon(part &string) int {
	mut quoted := false
	mut escaped := false
	for i in 0 .. part.len {
		b := (*part)[i]
		if quoted {
			if escaped {
				escaped = false
			} else if b == `\\` {
				escaped = true
			} else if b == `"` {
				quoted = false
			}
		} else if b == `"` {
			quoted = true
		} else if b == `:` {
			return i
		}
	}
	return -1
}

fn wire_fields(text &string, sandboxed bool, from_value bool) !map[string]string {
	if !utf8.validate_str(*text) { return error('invalid UTF-8 in JSON input') }
	_ := json2.decode[json2.Any](*text, strict: true)!
	trimmed := text.trim_space()
	names := wire_names(sandboxed)
	mut fields := map[string]string{}
	if trimmed.len < 2 { return error('expected an object or struct sequence') }
	body := trimmed[1..trimmed.len - 1]
	parts := json_parts(&body)
	if trimmed[0] == `[` {
		if parts.len < 2 || parts.len > names.len {
			return error('invalid terminal input sequence length')
		}
		for i, part in parts { fields[names[i]] = part.clone() }
	} else if trimmed[0] == `{` {
		mut raw_fields := map[string]string{}
		for part in parts {
			colon := object_colon(&part)
			if colon < 0 { return error('expected object field') }
			key := json2.decode[string](part[..colon], strict: true)!
			if key !in names && !(sandboxed && key == 'allow_fs_write') { continue }
			if key in raw_fields && !from_value { return error('duplicate field `${key}`') }
			raw_fields[key] = part[colon + 1..].trim_space()
		}
		for key, token in raw_fields {
			canonical := if sandboxed && key == 'allow_fs_write' {
				'allow_fs_write_all'.clone()
			} else {
				key.clone()
			}
			if canonical in fields { return error('duplicate field `${canonical}`') }
			fields[canonical] = token.clone()
		}
	} else {
		return error('expected an object or struct sequence')
	}
	for key in ['command', 'cd'] { if key !in fields { return error('missing field `${key}`') } }
	return fields
}

fn field_token(fields &map[string]string, key string) string {
	if key in fields { return fields[key].clone() }
	return 'null'.clone()
}

fn string_field(fields &map[string]string, key string) !string {
	token := field_token(fields, key)
	return json2.decode[string](token, strict: true)
}

struct UnsignedField {
	value ?u64
}

struct BooleanField {
	value ?bool
}

fn unsigned_field(fields &map[string]string, key string) !UnsignedField {
	token := field_token(fields, key)
	if token == 'null' { return UnsignedField{} }
	if token.len == 0 { return error('expected unsigned integer') }
	mut value := u64(0)
	for b in token.bytes() {
		if b < `0` || b > `9` { return error('expected unsigned integer') }
		digit := u64(b - `0`)
		if value > (u64(18446744073709551615) - digit) / 10 {
			return error('integer out of range for u64')
		}
		value = value * 10 + digit
	}
	return UnsignedField{ value: value }
}

fn boolean_field(fields &map[string]string, key string) !BooleanField {
	token := field_token(fields, key)
	if token == 'null' { return BooleanField{} }
	if token == 'true' { return BooleanField{ value: true } }
	if token == 'false' { return BooleanField{ value: false } }
	return error('expected optional boolean')
}

fn strings_field(fields &map[string]string, key string) ![]string {
	if key !in fields { return []string{} }
	token := field_token(fields, key)
	value := json2.decode[json2.Any](token, strict: true)!
	if value is []json2.Any {
		mut strings := []string{}
		for item in value {
			if item is string {
				strings << item.clone()
			} else {
				return error('expected string array element')
			}
		}
		return strings
	}
	return error('expected an array of strings')
}

fn reason_field(fields &map[string]string) !Text {
	token := field_token(fields, 'reason')
	if token == 'null' { return Text{} }
	return Text{ present: true, value: json2.decode[string](token, strict: true)! }
}

fn input_from_fields(fields &map[string]string) !Input {
	return Input{ command: string_field(fields, 'command')!, cd: string_field(fields, 'cd')!, timeout_ms: unsigned_field(fields, 'timeout_ms')!.value, head_lines: unsigned_field(fields, 'head_lines')!.value, tail_lines: unsigned_field(fields, 'tail_lines')!.value }
}

fn sandboxed_input_from_fields(fields &map[string]string) !SandboxedInput {
	return SandboxedInput{ command: string_field(fields, 'command')!, cd: string_field(fields, 'cd')!, timeout_ms: unsigned_field(fields, 'timeout_ms')!.value, head_lines: unsigned_field(fields, 'head_lines')!.value, tail_lines: unsigned_field(fields, 'tail_lines')!.value, allow_hosts: strings_field(fields, 'allow_hosts')!, allow_all_hosts: boolean_field(fields, 'allow_all_hosts')!.value, fs_write_paths: strings_field(fields, 'fs_write_paths')!, allow_fs_write_all: boolean_field(fields, 'allow_fs_write_all')!.value, unsandboxed: boolean_field(fields, 'unsandboxed')!.value, reason: reason_field(fields)! }
}

pub fn input_deserialize(text &string) !Input {
	fields := wire_fields(text, false, false)!
	return input_from_fields(&fields)
}

pub fn input_deserialize_value(text &string) !Input {
	fields := wire_fields(text, false, true)!
	return input_from_fields(&fields)
}

pub fn sandboxed_input_deserialize(text &string) !SandboxedInput {
	fields := wire_fields(text, true, false)!
	return sandboxed_input_from_fields(&fields)
}

pub fn sandboxed_input_deserialize_value(text &string) !SandboxedInput {
	fields := wire_fields(text, true, true)!
	return sandboxed_input_from_fields(&fields)
}

fn unsigned_json(value ?u64) string {
	if number := value { return number.str() }
	return 'null'.clone()
}

fn boolean_json(value ?bool) string {
	if boolean := value { return boolean.str() }
	return 'null'.clone()
}

fn quote_json(value &string) !string {
	if !utf8.validate_str(*value) { return error('Rust String contains invalid UTF-8') }
	return json2.encode(*value)
}

fn strings_json(values &[]string) !string {
	mut parts := []string{}
	for value in values { parts << quote_json(value)! }
	return '[${parts.join(',')}]'
}

pub fn input_serialize(value &Input) !string {
	command := quote_json(&value.command)!
	cd := quote_json(&value.cd)!
	return '{"command":${command},"cd":${cd},"timeout_ms":${unsigned_json(value.timeout_ms)},"head_lines":${unsigned_json(value.head_lines)},"tail_lines":${unsigned_json(value.tail_lines)}}'
}

pub fn sandboxed_input_serialize(value &SandboxedInput) !string {
	command := quote_json(&value.command)!
	cd := quote_json(&value.cd)!
	hosts := strings_json(&value.allow_hosts)!
	paths := strings_json(&value.fs_write_paths)!
	reason := if value.reason.present { quote_json(&value.reason.value)! } else { 'null'.clone() }
	return '{"command":${command},"cd":${cd},"timeout_ms":${unsigned_json(value.timeout_ms)},"head_lines":${unsigned_json(value.head_lines)},"tail_lines":${unsigned_json(value.tail_lines)},"allow_hosts":${hosts},"allow_all_hosts":${boolean_json(value.allow_all_hosts)},"fs_write_paths":${paths},"allow_fs_write_all":${boolean_json(value.allow_fs_write_all)},"unsandboxed":${boolean_json(value.unsandboxed)},"reason":${reason}}'
}

fn unsigned_debug(value ?u64) string {
	if n := value { return 'Some(${n})' }
	return 'None'.clone()
}

fn boolean_debug(value ?bool) string {
	if b := value { return 'Some(${b})' }
	return 'None'.clone()
}

fn strings_debug(values &[]string, host &Host) string {
	mut parts := []string{}
	for value in values { parts << host.debug_string(host.context_id, value) }
	return '[${parts.join(', ')}]'
}

fn text_debug(value &Text, host &Host) string {
	if !value.present { return 'None'.clone() }
	quoted := host.debug_string(host.context_id, &value.value)
	return 'Some(${quoted})'
}

pub fn input_debug(value &Input, host &Host) string {
	command := host.debug_string(host.context_id, &value.command)
	cd := host.debug_string(host.context_id, &value.cd)
	return 'TerminalToolInput { command: ${command}, cd: ${cd}, timeout_ms: ${unsigned_debug(value.timeout_ms)}, head_lines: ${unsigned_debug(value.head_lines)}, tail_lines: ${unsigned_debug(value.tail_lines)} }'
}

pub fn sandboxed_input_debug(value &SandboxedInput, host &Host) string {
	command := host.debug_string(host.context_id, &value.command)
	cd := host.debug_string(host.context_id, &value.cd)
	return 'SandboxedTerminalToolInput { command: ${command}, cd: ${cd}, timeout_ms: ${unsigned_debug(value.timeout_ms)}, head_lines: ${unsigned_debug(value.head_lines)}, tail_lines: ${unsigned_debug(value.tail_lines)}, allow_hosts: ${strings_debug(&value.allow_hosts, host)}, allow_all_hosts: ${boolean_debug(value.allow_all_hosts)}, fs_write_paths: ${strings_debug(&value.fs_write_paths, host)}, allow_fs_write_all: ${boolean_debug(value.allow_fs_write_all)}, unsandboxed: ${boolean_debug(value.unsandboxed)}, reason: ${text_debug(&value.reason, host)} }'
}

pub fn sandbox_input_debug(value &SandboxInput, host &Host) string {
	return 'TerminalSandboxInput { allow_hosts: ${strings_debug(&value.allow_hosts, host)}, allow_all_hosts: ${boolean_debug(value.allow_all_hosts)}, fs_write_paths: ${strings_debug(&value.fs_write_paths, host)}, allow_fs_write_all: ${boolean_debug(value.allow_fs_write_all)}, unsandboxed: ${boolean_debug(value.unsandboxed)}, reason: ${text_debug(&value.reason, host)} }'
}

pub fn selection_debug(value OutputSelection) string {
	return 'TerminalOutputSelection { head_lines: ${unsigned_debug(value.head_lines)}, tail_lines: ${unsigned_debug(value.tail_lines)} }'
}
