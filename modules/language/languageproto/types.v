// SPDX-License-Identifier: GPL-3.0-or-later
module languageproto

import sync.arc
import modules.language.languagediagnostic
import json2
import strconv
import math
import encoding.utf8

// Portable projections of the text/clock/LSP and generated protobuf value
// types. Wire integer discriminants come from the pinned buffer.proto schema.
pub enum LineEnding { unix windows }
pub enum ProtoLineEnding { unix windows }
pub enum CursorShape { bar block underline hollow }
pub enum ProtoCursorShape { cursor_bar cursor_block cursor_underscore cursor_hollow }
pub enum Bias { left right }
pub enum ProtoBias { left right }
pub enum ProtoMarkupKind { plain_text markdown }
pub enum SourceKind { pulled pushed other }
pub enum Severity { none error warning information hint other }
pub struct Lamport { pub: replica_id u16 value u32 }
pub struct ProtoTimestamp { pub: replica_id u32 value u32 }
pub struct Version implements IClone { pub mut: entries map[u16]u32 length int }
pub struct ProtoVectorClockEntry { pub: replica_id u32 timestamp u32 }
pub struct FullRange { pub: start u64 end u64 }
pub struct ProtoRange { pub: start u64 end u64 }
pub struct Anchor { pub: timestamp Lamport offset u32 bias Bias buffer_id u64 }
pub struct ProtoAnchor { pub: replica_id u32 timestamp u32 offset u64 bias int buffer_id ?u64 }
pub struct AnchorRange { pub: start Anchor end Anchor }
pub struct ProtoAnchorRange { pub: start ?ProtoAnchor end ?ProtoAnchor }
pub struct ProtoEditorAnchor { pub: anchor ?ProtoAnchor excerpt_id ?u64 }
pub struct Selection { pub: id u64 start Anchor end Anchor reversed bool goal_none bool = true }
pub struct ProtoSelection { pub: id u64 start ?ProtoEditorAnchor end ?ProtoEditorAnchor reversed bool }
pub struct UndoCount { pub: timestamp Lamport count u32 }
pub struct ProtoUndoCount { pub: replica_id u32 lamport_timestamp u32 count u32 }
pub struct ProtoUndoMapEntry implements IClone { pub: replica_id u32 local_timestamp u32 counts []ProtoUndoCount }
pub struct EditOperation implements IClone {
pub:
	timestamp Lamport
	version Version
	ranges []FullRange
	new_text []arc.Arc[string]
}
pub struct UndoOperation implements IClone { pub: timestamp Lamport version Version counts []UndoCount }
pub struct UpdateSelections implements IClone { pub: timestamp Lamport selections arc.Arc[[]Selection] line_mode bool cursor_shape CursorShape }
pub struct UpdateDiagnostics implements IClone { pub: timestamp Lamport server_id u64 diagnostics arc.Arc[[]DiagnosticEntry] }
pub struct UpdateCompletionTriggers implements IClone { pub: timestamp Lamport triggers []string server_id u64 }
pub struct UpdateLineEnding { pub: timestamp Lamport line_ending LineEnding }
pub type Operation = EditOperation | UndoOperation | UpdateSelections | UpdateDiagnostics | UpdateCompletionTriggers | UpdateLineEnding

pub struct ProtoEdit implements IClone { pub: replica_id u32 lamport_timestamp u32 version []ProtoVectorClockEntry ranges []ProtoRange new_text []string }
pub struct ProtoUndo implements IClone { pub: replica_id u32 lamport_timestamp u32 version []ProtoVectorClockEntry counts []ProtoUndoCount }
pub struct ProtoUpdateSelections implements IClone { pub: replica_id u32 lamport_timestamp u32 selections []ProtoSelection line_mode bool cursor_shape int }
pub struct ProtoUpdateDiagnostics implements IClone { pub: replica_id u32 lamport_timestamp u32 server_id u64 diagnostics []ProtoDiagnostic }
pub struct ProtoUpdateCompletionTriggers implements IClone { pub: replica_id u32 lamport_timestamp u32 triggers []string language_server_id u64 }
pub struct ProtoUpdateLineEnding { pub: replica_id u32 lamport_timestamp u32 line_ending int }
pub type ProtoVariant = ProtoEdit | ProtoUndo | ProtoUpdateSelections | ProtoUpdateDiagnostics | ProtoUpdateCompletionTriggers | ProtoUpdateLineEnding
pub struct ProtoOperation implements IClone { pub: variant ?ProtoVariant }

pub struct JsonData implements IClone { encoded string = 'null' }
pub fn json_data(text &string) !JsonData {
	// serde_json::Value normalizes strings and numbers, collapses duplicate
	// keys, and retains insertion order with this workspace's preserve_order.
	validate_json_data(text)!
	value := json2.decode[DiagnosticJsonValue](text.clone(), strict: true)!
	return JsonData{encoded: encode_json_data(&value)}
}

fn json_quad(text &string, offset int) !u32 {
	if offset + 4 > text.len { return error('incomplete JSON Unicode escape') }
	mut value := u32(0)
	for index in offset .. offset + 4 {
		byte := (*text)[index]
		digit := if byte >= `0` && byte <= `9` { u32(byte - `0`) }
			else if byte >= `a` && byte <= `f` { u32(byte - `a` + 10) }
			else if byte >= `A` && byte <= `F` { u32(byte - `A` + 10) }
			else { return error('invalid JSON Unicode escape') }
		value = value * 16 + digit
	}
	return value
}

// json2 supplies the JSON grammar. These lexical checks close its current
// differences from serde_json: raw controls, unpaired UTF-16 surrogates,
// invalid UTF-8 and non-finite number overflow are not valid diagnostic data.
fn validate_json_data(text &string) ! {
	if !utf8.validate_str(*text) { return error('JSON data must be valid UTF-8') }
	mut index := 0
	mut depth := 0
	for index < text.len {
		byte := (*text)[index]
		if byte == `"` {
			index++
			mut closed := false
			for index < text.len {
				ch := (*text)[index]
				if ch == `"` { index++; closed = true; break }
				if ch < 0x20 { return error('unescaped control in JSON string') }
				if ch != `\\` { index++; continue }
				if index + 1 >= text.len { return error('incomplete JSON escape') }
				escape := (*text)[index + 1]
				if escape in [`"`, `\\`, `/`, `b`, `f`, `n`, `r`, `t`] { index += 2; continue }
				if escape != `u` { return error('invalid JSON escape') }
				first := json_quad(text, index + 2)!
				index += 6
				if first >= 0xd800 && first <= 0xdbff {
					if index + 6 > text.len || (*text)[index] != `\\` || (*text)[index + 1] != `u` { return error('unpaired JSON high surrogate') }
					second := json_quad(text, index + 2)!
					if second < 0xdc00 || second > 0xdfff { return error('invalid JSON low surrogate') }
					index += 6
				} else if first >= 0xdc00 && first <= 0xdfff { return error('unpaired JSON low surrogate') }
			}
			if !closed { return error('unterminated JSON string') }
			continue
		}
		if byte == `-` || (byte >= `0` && byte <= `9`) {
			start := index
			for index < text.len && (*text)[index] !in [u8(9), 10, 13, 32, 44, 93, 125] { index++ }
			number := strconv.atof64((*text)[start..index], allow_extra_chars: false)!
			if math.is_inf(number, 0) || math.is_nan(number) { return error('JSON number exceeds finite range') }
			continue
		}
		if byte == `{` || byte == `[` { depth++; if depth >= 128 { return error('JSON recursion limit exceeded') } }
		if byte == `}` || byte == `]` { depth-- }
		index++
	}
}
pub fn (data &JsonData) str() string { return data.encoded.clone() }
pub enum CodeKind { number text }
pub struct DiagnosticCode implements IClone { pub: kind CodeKind number i32 text string }
pub fn (code &DiagnosticCode) str() string { return if code.kind == .number { code.number.str() } else { code.text.clone() } }
pub fn diagnostic_code_from_string(text string) DiagnosticCode {
	mut valid := text.len > 0
	mut start := 0
	if text.len > 0 && text[0] in [`+`, `-`] { start = 1 }
	if start == text.len { valid = false }
	for i in start .. text.len { if text[i] < `0` || text[i] > `9` { valid = false; break } }
	if valid {
		if number := strconv.parse_int(text, 10, 64) {
			if number >= min_i32 && number <= max_i32 { return DiagnosticCode{kind: .number, number: i32(number)} }
		}
	}
	return DiagnosticCode{kind: .text, text: text}
}
pub struct Uri implements IClone { pub: text string }
pub struct Diagnostic implements IClone {
pub:
	source ?string
	source_kind SourceKind = .other
	severity Severity
	message languagediagnostic.DiagnosticMessage @[required]
	group_id u64
	is_primary bool
	underline bool
	code ?DiagnosticCode
	code_description ?Uri
	is_disk_based bool
	is_unnecessary bool
	data ?JsonData
	registration_id ?string
}
pub struct DiagnosticEntry implements IClone { pub: range AnchorRange diagnostic Diagnostic }
pub struct ProtoDiagnostic implements IClone {
pub:
	source ?string
	source_kind int
	start ?ProtoAnchor
	end ?ProtoAnchor
	message string
	markdown ?string
	markup_message_kind ?int
	untrimmed_markup_message ?string
	severity int
	group_id u64
	is_primary bool
	underline bool
	code ?string
	code_description ?string
	is_disk_based bool
	is_unnecessary bool
	data ?string
	registration_id ?string
}
pub struct Transaction implements IClone { pub: id Lamport edit_ids []Lamport start Version }
pub struct ProtoTransaction implements IClone { pub: id ?ProtoTimestamp edit_ids []ProtoTimestamp start []ProtoVectorClockEntry }
pub struct PointUtf16 { pub: row u32 column u32 }
pub struct LspPosition { pub: line u32 character u32 }
pub struct LspRange { pub: start LspPosition end LspPosition }
pub struct LspEdit implements IClone { pub: range LspRange new_text string }
pub struct ProtoTextEdit implements IClone { pub: new_text string lsp_range_start ?PointUtf16 lsp_range_end ?PointUtf16 }

// Re-exported sibling messages are opaque at this source boundary. The real
// generated protocol layer owns their schemas and wire serialization.
pub struct File implements IClone { pub: serialized string }
pub struct BufferState implements IClone {
pub:
	id u64
	file ?File
	base_text string
	line_ending ProtoLineEnding
	saved_version []ProtoVectorClockEntry
	saved_mtime ?ProtocolTime
}
pub struct ProtocolTime { pub: seconds u64 nanos u32 }

pub struct Adapters {
pub:
	parse_uri fn (&string) ?Uri = missing_uri
}
fn missing_uri(_ &string) ?Uri { panic('languageproto: connect lsp::Uri::from_str using the pinned url::Url parser') }

