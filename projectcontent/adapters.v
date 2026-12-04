// SPDX-License-Identifier: GPL-3.0-or-later
module projectcontent

import json2
import math

// Sibling adapters retain owned JSON until the complete language and terminal
// settings modules are connected. Their unknown fields are never discarded.
pub struct JsonValue implements IClone {
mut:
	raw string = 'null'
}

pub fn json_value_from_json(source &string) !JsonValue {
	json_validate(source)!
	return JsonValue{ raw: source.clone() }
}

pub fn (value &JsonValue) to_json() string { return value.raw.clone() }

pub fn (value &JsonValue) == (other &JsonValue) bool {
	left := json2.decode[json2.Any](value.raw, strict: true) or { return false }
	right := json2.decode[json2.Any](other.raw, strict: true) or { return false }
	return left == right
}

pub fn (mut value JsonValue) merge_from(other &JsonValue) {
	left := value.raw.trim_space()
	right := other.raw.trim_space()
	if left.starts_with('{') && right.starts_with('{') {
		mut fields := map[string]JsonValue{}
		for member in json_members(&left, json_root_span(&left) or { panic(err) }) or { panic(err) } {
			fields[member.name.clone()] = JsonValue{ raw: left[member.value.start..member.value.end] }
		}
		for member in json_members(&right, json_root_span(&right) or { panic(err) }) or { panic(err) } {
			incoming := JsonValue{ raw: right[member.value.start..member.value.end] }
			if existing := fields[member.name] {
				mut merged := existing.clone()
				merged.merge_from(&incoming)
				fields[member.name.clone()] = merged
			} else {
				fields[member.name.clone()] = incoming
			}
		}
		mut parts := []string{}
		for key, item in &fields { parts << json2.encode(key) + ':' + item.to_json() }
		value.raw = '{' + parts.join(',') + '}'
	} else {
		value.raw = other.raw.clone()
	}
}

pub struct AllLanguageSettingsContent implements IClone {
pub mut:
	fields JsonValue = JsonValue{ raw: '{}' }
}

pub fn (value &AllLanguageSettingsContent) to_json() string { return value.fields.to_json() }

pub fn (mut value AllLanguageSettingsContent) merge_from(other &AllLanguageSettingsContent) {
	value.fields.merge_from(&other.fields)
}

pub struct ProjectTerminalSettingsContent implements IClone {
pub mut:
	fields JsonValue = JsonValue{ raw: '{}' }
}

fn project_terminal_settings_content_from_json(source &string) !ProjectTerminalSettingsContent {
	_ = json_members(source, json_root_span(source)!)!
	return ProjectTerminalSettingsContent{ fields: json_value_from_json(source)! }
}

pub fn (value &ProjectTerminalSettingsContent) to_json() string { return value.fields.to_json() }

pub fn (mut value ProjectTerminalSettingsContent) merge_from(other &ProjectTerminalSettingsContent) {
	value.fields.merge_from(&other.fields)
}

pub type DelayMs = u64

fn delay_ms_from_json(source &string) !DelayMs { return DelayMs(u64_json(source)!) }

pub fn (value DelayMs) to_json() string { return u64(value).str() }

pub fn (value DelayMs) clone() DelayMs { return value }

pub fn (mut value DelayMs) merge_from(other &DelayMs) { value = *other }

fn u32_json(source &string) !u32 {
	value := u64_json(source)!
	if value > 0xffffffff { return error('unsigned integer exceeds u32') }
	return u32(value)
}

pub struct SaturatingBool {
pub mut:
	value bool
}

fn saturating_bool_from_json(source &string) !SaturatingBool {
	return SaturatingBool{ value: bool_json(source)! }
}

pub fn (value SaturatingBool) to_json() string { return value.value.str() }

pub fn (value SaturatingBool) clone() SaturatingBool { return value }

pub fn (mut value SaturatingBool) merge_from(other &SaturatingBool) {
	value.value = value.value || other.value
}

pub struct SplicingVec implements IClone {
pub mut:
	values []string
}

fn splicing_vec_from_json(source &string) !SplicingVec {
	mut context := ParseContext{}
	path := ''
	return SplicingVec{ values: string_array_from_json(source, &path, mut context)! }
}

pub fn (value &SplicingVec) to_json() string { return string_array_json(&value.values) }

pub fn (mut value SplicingVec) merge_from(other &SplicingVec) {
	mut combined := []string{}
	mut seen := map[string]bool{}
	for entry in &other.values {
		if *entry == '...' {
			for inherited in &value.values {
				if *inherited !in seen {
					seen[inherited.clone()] = true
					combined << inherited.clone()
				}
			}
		} else if *entry !in seen {
			seen[entry.clone()] = true
			combined << entry.clone()
		}
	}
	value.values = combined
}

pub struct ExtendingVec[T] implements IClone {
pub mut:
	values []T
}

pub fn (mut value ExtendingVec[T]) merge_from[T](other &ExtendingVec[T]) {
	for item in &other.values {
		$if T is string {
			value.values << item.clone()
		} $else {
			value.values << item.clone()
		}
	}
}

pub fn (value &ExtendingVec[T]) to_json[T]() string {
	mut parts := []string{}
	for item in &value.values {
		$if T is string {
			parts << json2.encode(item)
		} $else {
			parts << item.to_json()
		}
	}
	return '[' + parts.join(',') + ']'
}

// GPUI's color adapter uses the same short/long hexadecimal representations.
pub struct Rgba {
pub mut:
	r f32
	g f32
	b f32
	a f32 = 1
}

fn rgba_from_json(source &string) !Rgba {
	decoded := json2.decode[string](*source, strict: true)!
	text := trim_rust_whitespace(&decoded)
	if !text.starts_with('#') || text.len !in [4, 5, 7, 9] {
		return error('expected #rgb, #rgba, #rrggbb or #rrggbbaa')
	}
	mut digits := []u8{}
	for c in text[1..] {
		if c >= `0` && c <= `9` {
			digits << c - `0`
		} else if c >= `a` && c <= `f` {
			digits << c - `a` + 10
		} else if c >= `A` && c <= `F` {
			digits << c - `A` + 10
		} else {
			return error('invalid color digit')
		}
	}
	mut bytes := []u8{}
	if digits.len in [3, 4] {
		for digit in digits { bytes << digit * 17 }
	} else {
		for i := 0; i < digits.len; i += 2 { bytes << digits[i] * 16 + digits[i + 1] }
	}
	if bytes.len == 3 { bytes << u8(255) }
	return Rgba{ r: f32(bytes[0]) / 255, g: f32(bytes[1]) / 255, b: f32(bytes[2]) / 255, a: f32(bytes[3]) / 255 }
}

fn color_byte(value f32) u8 {
	if math.is_nan(f64(value)) || value <= 0 { return 0 }
	if value >= 1 { return 255 }
	return u8(math.round(f64(value * 255)))
}

pub fn (value Rgba) to_json() string {
	r, g, b, a := color_byte(value.r), color_byte(value.g), color_byte(value.b), color_byte(value.a)
	return '"#${r:02x}${g:02x}${b:02x}${a:02x}"'
}

pub fn (value Rgba) clone() Rgba { return value }

pub fn (mut value Rgba) merge_from(other &Rgba) { value = *other }

pub enum ColorOverrideKind {
	inherit_foreground
	replace
}

pub struct SemanticTokenColorOverride {
pub mut:
	kind               ColorOverrideKind
	inherit_foreground bool
	color              Rgba
}

fn semantic_token_color_override_from_json(source &string) !SemanticTokenColorOverride {
	if *source in ['true', 'false'] {
		return SemanticTokenColorOverride{ inherit_foreground: bool_json(source)! }
	}
	return SemanticTokenColorOverride{ kind: .replace, color: rgba_from_json(source)! }
}

pub fn (value SemanticTokenColorOverride) to_json() string {
	return if value.kind == .inherit_foreground {
		value.inherit_foreground.str()
	} else {
		value.color.to_json()
	}
}

pub fn (value SemanticTokenColorOverride) clone() SemanticTokenColorOverride { return value }

pub fn (mut value SemanticTokenColorOverride) merge_from(other &SemanticTokenColorOverride) {
	value = *other
}

pub struct LspSettingsMap implements IClone {
pub mut:
	values map[string]LspSettings
}

pub fn (value LspSettingsMap) into_iter() map[string]LspSettings { return value.values }

pub fn (value &LspSettingsMap) to_json() string { return lsp_settings_map_json(&value.values) }

pub fn (mut value LspSettingsMap) merge_from(other &LspSettingsMap) {
	for key, item in &other.values {
		if prior := value.values[key] {
			mut combined := prior.clone()
			combined.merge_from(item)
			value.values[key.clone()] = combined
		} else {
			value.values[key.clone()] = item.clone()
		}
	}
}

pub enum ContextServerKind {
	stdio
	http
	extension
}

pub struct ContextServerSettingsContent implements IClone {
pub mut:
	kind     ContextServerKind
	enabled  bool = true
	remote   bool
	command  ContextServerCommand
	url      string
	headers  map[string]string
	timeout  ?u64
	oauth    ?OAuthClientSettings
	settings JsonValue
}

pub fn context_server_settings_content_from_json(source &string) !ContextServerSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_context_server_settings_content(source, &path, mut context)
}

fn decode_context_server_settings_content(source &string, path &string, mut context ParseContext) !ContextServerSettingsContent {
	// Serde's untagged enum probes each complete variant in declaration order.
	// Unknown fields in an unsuccessful variant may be ignored by a later one.
	if stdio := decode_stdio_context(source, path, mut context) { return stdio }
	if http := decode_http_context(source, path, mut context) { return http }
	members := json_members(source, json_root_span(source)!)!
	keys := ['enabled', 'remote', 'settings']
	reject_known_duplicates(&members, &keys)!
	mut value := ContextServerSettingsContent{ kind: .extension }
	for member in &members {
		raw := &(*source)[member.value.start..member.value.end]
		match member.name {
			'enabled' { value.enabled = bool_json(raw)! }
			'remote' { value.remote = bool_json(raw)! }
			'settings' { value.settings = json_value_from_json(raw)! }
			else {}
		}
	}
	return value
}

fn decode_stdio_context(source &string, path &string, mut context ParseContext) !ContextServerSettingsContent {
	members := json_members(source, json_root_span(source)!)!
	keys := ['enabled', 'remote', 'command', 'args', 'env', 'timeout']
	reject_known_duplicates(&members, &keys)!
	mut value := ContextServerSettingsContent{ kind: .stdio }
	for member in &members {
		raw := &(*source)[member.value.start..member.value.end]
		if member.name == 'enabled' { value.enabled = bool_json(raw)! }
		if member.name == 'remote' { value.remote = bool_json(raw)! }
	}
	value.command = decode_context_server_command(source, path, mut context)!
	return value
}

fn decode_http_context(source &string, path &string, mut context ParseContext) !ContextServerSettingsContent {
	members := json_members(source, json_root_span(source)!)!
	keys := ['enabled', 'url', 'headers', 'timeout', 'oauth']
	reject_known_duplicates(&members, &keys)!
	mut value := ContextServerSettingsContent{ kind: .http }
	mut has_url := false
	for member in &members {
		raw := &(*source)[member.value.start..member.value.end]
		child_path := *path + '.' + member.name
		match member.name {
			'enabled' { value.enabled = bool_json(raw)! }
			'url' {
				value.url = json2.decode[string](*raw, strict: true)!
				has_url = true
			}
			'headers' { value.headers = string_map_from_json(raw, &child_path, mut context)! }
			'timeout' {
				if *raw != 'null' { value.timeout = u64_json(raw)! }
			}
			'oauth' {
				if *raw != 'null' {
					value.oauth = decode_o_auth_client_settings(raw, &child_path, mut context)!
				}
			}
			else {}
		}
	}
	if !has_url { return error('missing URL') }
	return value
}

pub fn (value &ContextServerSettingsContent) to_json() string {
	mut fields := ['"enabled":' + value.enabled.str()]
	match value.kind {
		.stdio {
			fields << '"remote":' + value.remote.str()
			command := value.command.to_json()
			if command.len > 2 { fields << command[1..command.len - 1] }
		}
		.http {
			fields << '"url":' + json2.encode(value.url)
			if value.headers.len > 0 { fields << '"headers":' + string_map_json(&value.headers) }
			fields << '"timeout":' + if timeout := value.timeout { timeout.str() } else { 'null' }
			if oauth := value.oauth { fields << '"oauth":' + oauth.to_json() }
		}
		.extension {
			fields << '"remote":' + value.remote.str()
			fields << '"settings":' + value.settings.to_json()
		}
	}
	return '{' + fields.join(',') + '}'
}

pub fn (mut value ContextServerSettingsContent) merge_from(other &ContextServerSettingsContent) {
	// The pinned MergeFrom derive replaces every enum, including equal variants.
	value = other.clone()
}

// Explicit debug formatting preserves the source's redaction boundary.
fn should_redact(name &string) bool {
	for suffix in ['KEY', 'TOKEN', 'PASSWORD', 'SECRET', 'PASS', 'CREDENTIALS', 'LICENSE'] {
		if name.ends_with(suffix) { return true }
	}
	return false
}

fn debug_quote(value &string) string { return json2.encode(*value) }

fn is_rust_whitespace(ch rune) bool {
	return (ch >= 9 && ch <= 13) || ch in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2000, 0x2001, 0x2002,
		0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028, 0x2029, 0x202f,
		0x205f, 0x3000]
}

fn trim_rust_whitespace(text &string) string {
	runes := text.runes()
	mut first := 0
	mut last := runes.len
	mut first_byte := 0
	mut last_byte := text.len
	for first < last && is_rust_whitespace(runes[first]) {
		first_byte += runes[first].length_in_bytes()
		first++
	}
	for last > first && is_rust_whitespace(runes[last - 1]) {
		last--
		last_byte -= runes[last].length_in_bytes()
	}
	return (*text)[first_byte..last_byte]
}
