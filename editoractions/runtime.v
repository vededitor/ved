// SPDX-License-Identifier: GPL-3.0-or-later
module editoractions

import json2
import sync.arc

// GPUI's entity is a retained identity. Cloning it retains the same editor.
pub struct EditorHandle {
pub:
	id u64
}

pub enum CodeActionSourceKind { indicator run_menu quick_action_bar }
pub struct CodeActionSource {
pub:
	kind CodeActionSourceKind
	display_row u32
}
fn code_action_sources_equal(left ?CodeActionSource,right ?CodeActionSource) bool {
	if a := left {
		if b := right { return a.kind == b.kind && (a.kind == .quick_action_bar || a.display_row == b.display_row) }
		return false
	}
	return right == none
}
pub enum UuidVersion { v4 v7 }
pub enum OpenResultsIn { multi_buffer picker }
pub enum RevealStrategy { always no_focus never }
pub enum DiagnosticSeverity { hint information warning error }
pub struct DiagnosticSeverityFilter {
pub:
	only ?DiagnosticSeverity
	min DiagnosticSeverity = .hint
	max DiagnosticSeverity = .error
}

pub enum ActionShape { unit record newtype }
pub enum FieldKind {
	boolean
	uint32
	uint64
	text
	optional_uint64
	optional_text
	optional_results
	reveal
	severity
	native_only
}
pub struct ActionField implements Owned, IClone {
pub:
	name string
	kind FieldKind
	default_json string
	skipped bool
}
pub struct ActionDefinition implements Owned, IClone {
pub:
	kind ActionKind
	rust_type string
	name string
	registered bool
	json bool
	deny bool
	shape ActionShape
	documentation string
	aliases []string
	fields []ActionField
}

// The missing GPUI dispatch registry consumes this owned, canonical message.
// Typed builders in builders.v also expose every action's concrete payload.
pub struct SerializedAction implements Owned, IClone {
pub:
	kind ActionKind
	name string
	payload string
}

pub fn (action &SerializedAction) partial_eq(other &SerializedAction) bool {
	return action.kind == other.kind && action.payload == other.payload
}

pub fn (action &DiffClipboardWithSelectionData) partial_eq(other &DiffClipboardWithSelectionData) bool {
	return action.clipboard_text == other.clipboard_text && action.editor.get().id == other.editor.get().id
}

pub fn new_clipboard_diff(clipboard_text string, editor arc.Arc[EditorHandle]) DiffClipboardWithSelectionData {
	return DiffClipboardWithSelectionData{clipboard_text: clipboard_text, editor: editor}
}

pub fn definition_for_kind(kind ActionKind) ActionDefinition {
	definitions := all_action_definitions()
	for definition in definitions {
		if definition.kind == kind { return definition.clone() }
	}
	panic('missing action declaration')
}

pub fn registered_actions() []ActionDefinition {
	definitions := all_action_definitions()
	mut registered := []ActionDefinition{}
	for definition in definitions {
		if definition.registered { registered << definition.clone() }
	}
	return registered
}

pub fn lookup_action(name &string) ?ActionDefinition {
	definitions := all_action_definitions()
	for definition in definitions {
		if definition.registered && (definition.name == *name || *name in definition.aliases) {
			return definition.clone()
		}
	}
	return none
}

pub fn build_action(name &string, input &string) !SerializedAction {
	definition := lookup_action(name) or { return error('unknown action: ${*name}') }
	return SerializedAction{kind: definition.kind, name: definition.name.clone(), payload: normalize_input(&definition, input)!}
}

pub fn build_action_value(name &string, value &JsonValue) !SerializedAction {
	input := value.to_json()
	return build_action(name, &input)!
}

fn validate_json(input &string) ! {
	_ := parse_json_value(input)!
}

fn normalize_input(definition &ActionDefinition, input &string) !string {
	if !definition.json { return error('${definition.name} cannot be built from JSON') }
	value := parse_json_value(input)!
	if definition.shape == .unit { return 'null' }
	if definition.shape == .newtype { return normalize_field(definition.fields[0].kind, &value)! }
	mut fields := []string{}
	if value.kind == .object {
		if definition.deny {
			for key, _ in value.object {
				mut known := false
				for field in definition.fields { if !field.skipped && field.name == key { known = true } }
				if !known { return error('unknown field: ${key}') }
			}
		}
		for field in definition.fields {
			if field.skipped { continue }
			mut normalized := field.default_json.clone()
			if raw := value.object[field.name] { normalized = normalize_field(field.kind, &raw)! }
			else if normalized.len == 0 { return error('missing field: ${field.name}') }
			fields << json2.encode(field.name) + ':' + normalized
		}
	} else if value.kind == .array {
		mut index := 0
		for field in definition.fields {
			if field.skipped { continue }
			mut normalized := field.default_json.clone()
			if index < value.array.len { normalized = normalize_field(field.kind, &value.array[index])! }
			else if normalized.len == 0 { return error('missing field: ${field.name}') }
			fields << json2.encode(field.name) + ':' + normalized
			index++
		}
		if value.array.len > index { return error('too many positional fields') }
	} else { return error('expected an action object or sequence') }
	return '{' + fields.join(',') + '}'
}

fn normalize_field(kind FieldKind, value &JsonValue) !string {
	if value.kind == .null_ && kind in [.optional_uint64, .optional_text, .optional_results] { return 'null' }
	return match kind {
		.boolean { read_bool(value)!.str() }
		.uint32 { read_u32(value)!.str() }
		.uint64, .optional_uint64 { read_u64(value)!.str() }
		.text, .optional_text { json2.encode(read_string(value)!) }
		.optional_results {
			name := unit_variant(value)!
			if name !in ['multi_buffer', 'picker'] { return error('unknown results location') }
			json2.encode(name)
		}
		.reveal {
			name := unit_variant(value)!
			if name !in ['always', 'no_focus', 'never'] { return error('unknown reveal strategy') }
			json2.encode(name)
		}
		.severity {
			filter := read_severity(value)!
			if only := filter.only { json2.encode(only.str()) }
			else { '{"min":'+json2.encode(filter.min.str())+',"max":'+json2.encode(filter.max.str())+'}' }
		}
		.native_only { return error('native field cannot be decoded') }
	}
}

fn read_bool(value &JsonValue) !bool {
	if value.kind == .boolean { return value.boolean }
	return error('expected a boolean')
}
fn read_u64(value &JsonValue) !u64 {
 if value.kind == .number {
  text := &value.text
  if text.len == 0 { return error('expected an unsigned integer') }
  mut result := u64(0)
  for digit in *text {
   if digit < `0` || digit > `9` { return error('expected an unsigned integer') }
   number := u64(digit - `0`)
   if result > (~u64(0)-number)/10 { return error('integer exceeds u64') }
   result = result*10+number
  }
  return result
 }
 return error('expected an unsigned integer')
}
fn read_u32(value &JsonValue) !u32 {
	integer := read_u64(value)!
	if integer > u64(4294967295) { return error('integer exceeds u32') }
	return u32(integer)
}
fn read_string(value &JsonValue) !string {
	if value.kind == .text { return value.text.clone() }
	return error('expected a string')
}
fn read_optional_u64(value &JsonValue) ?u64 {
	if value.kind == .null_ { return none }
	return read_u64(value) or { return none }
}
fn read_optional_string(value &JsonValue) ?string {
	if value.kind == .null_ { return none }
	return read_string(value) or { return none }
}
fn read_optional_results(value &JsonValue) ?OpenResultsIn {
	if value.kind == .null_ { return none }
	name := unit_variant(value) or { return none }
	return if name == 'multi_buffer' { OpenResultsIn.multi_buffer } else { OpenResultsIn.picker }
}
fn read_reveal(value &JsonValue) !RevealStrategy {
	name := unit_variant(value)!
	return match name { 'always' { RevealStrategy.always } 'no_focus' { RevealStrategy.no_focus } 'never' { RevealStrategy.never } else { return error('unknown reveal strategy') } }
}
fn unit_variant(value &JsonValue) !string {
	if value.kind == .text { return value.text.clone() }
	if value.kind == .object {
		if value.object.len == 1 {
			for name, payload in value.object { if payload.kind == .null_ { return name.clone() } }
		}
	}
	return error('expected a unit enum variant')
}
fn read_diagnostic_severity(value &JsonValue) !DiagnosticSeverity {
	name := unit_variant(value)!
	return match name {
		'hint' { DiagnosticSeverity.hint }
		'information' { DiagnosticSeverity.information }
		'warning' { DiagnosticSeverity.warning }
		'error' { DiagnosticSeverity.error }
		else { return error('unknown diagnostic severity') }
	}
}
fn read_severity(value &JsonValue) !DiagnosticSeverityFilter {
	// Untagged serde first attempts Only, then the range record.
	if only := read_diagnostic_severity(value) { return DiagnosticSeverityFilter{only: only} }
	mut minimum := DiagnosticSeverity.hint
	mut maximum := DiagnosticSeverity.error
	if value.kind == .object {
		if raw := value.object['min'] { minimum = read_diagnostic_severity(&raw)! }
		if raw := value.object['max'] { maximum = read_diagnostic_severity(&raw)! }
	} else if value.kind == .array {
		if value.array.len > 2 { return error('too many range fields') }
		if value.array.len > 0 { minimum = read_diagnostic_severity(&value.array[0])! }
		if value.array.len > 1 { maximum = read_diagnostic_severity(&value.array[1])! }
	} else { return error('expected diagnostic severity or range') }
	return DiagnosticSeverityFilter{min: minimum, max: maximum}
}

pub fn parse_uuid_version(input &string) !UuidVersion {
	value := parse_json_value(input)!
	name := unit_variant(&value)!
	return match name { 'V4' { UuidVersion.v4 } 'V7' { UuidVersion.v7 } else { return error('unknown UUID version') } }
}

// The absent schemars integration can render these typed declarations. It is
// deliberately supplied with all field/default/required rules, not an empty schema.
pub fn (definition &ActionDefinition) json_schema() ?string {
	if !definition.json || definition.shape == .unit { return none }
	if definition.shape == .newtype { return field_schema(definition.fields[0].kind) }
	mut properties := []string{}
	mut required := []string{}
	for field in definition.fields {
		if field.skipped { continue }
		properties << json2.encode(field.name) + ':' + field_schema(field.kind)
		if field.default_json.len == 0 { required << json2.encode(field.name) }
	}
	return '{"title":'+json2.encode(definition.rust_type)+',"description":'+json2.encode(definition.documentation)+',"type":"object","properties":{'+properties.join(',')+'},"required":['+required.join(',')+']'+if definition.deny { ',"additionalProperties":false}' } else { '}' }
}
fn field_schema(kind FieldKind) string {
	return match kind {
		.boolean { '{"type":"boolean"}' }
		.uint32 { '{"type":"integer","minimum":0,"maximum":4294967295}' }
		.uint64 { '{"type":"integer","minimum":0,"maximum":18446744073709551615}' }
		.text { '{"type":"string"}' }
		.optional_text { '{"type":["string","null"]}' }
		.optional_uint64 { '{"type":["integer","null"],"minimum":0,"maximum":18446744073709551615}' }
		.optional_results { '{"enum":["multi_buffer","picker",null]}' }
		.reveal { '{"enum":["always","no_focus","never"]}' }
		.severity { '{"anyOf":[{"enum":["hint","information","warning","error"]},{"type":"object","properties":{"min":{"enum":["hint","information","warning","error"]},"max":{"enum":["hint","information","warning","error"]}}}]}' }
		.native_only { '{}' }
	}
}
