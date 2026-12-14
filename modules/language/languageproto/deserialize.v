// SPDX-License-Identifier: GPL-3.0-or-later
module languageproto

import sync.arc
import modules.language.languagediagnostic

pub fn deserialize_anchor_range(range ProtoAnchorRange) !AnchorRange {
	first := range.start or { return error('invalid anchor') }
	last := range.end or { return error('invalid anchor') }
	start := deserialize_anchor(first) or { return error('invalid anchor') }
	end := deserialize_anchor(last) or { return error('invalid anchor') }
	return AnchorRange{start, end}
}

pub fn deserialize_operation(message ProtoOperation, adapters &Adapters) !Operation {
	variant := message.variant or { return error('missing operation variant') }
	match variant {
		ProtoEdit { return Operation(deserialize_edit_operation(variant)) }
		ProtoUndo {
			mut counts := []UndoCount{}
			for count in variant.counts { counts << UndoCount{Lamport{u16(count.replica_id), count.lamport_timestamp}, count.count} }
			return Operation(UndoOperation{Lamport{u16(variant.replica_id), variant.lamport_timestamp}, deserialize_version(&variant.version), unique_undo_counts(&counts)})
		}
		ProtoUpdateSelections {
			mut selections := []Selection{}
			for selection in variant.selections { if value := deserialize_selection(selection) { selections << value } }
			shape := match variant.cursor_shape { 0 { CursorShape.bar } 1 { .block } 2 { .underline } 3 { .hollow } else { return error('Missing cursor shape') } }
			return Operation(UpdateSelections{Lamport{u16(variant.replica_id), variant.lamport_timestamp}, arc.new(selections), variant.line_mode, shape})
		}
		ProtoUpdateDiagnostics {
			return Operation(UpdateDiagnostics{Lamport{u16(variant.replica_id), variant.lamport_timestamp}, variant.server_id,
				deserialize_diagnostics(variant.diagnostics.clone(), adapters)})
		}
		ProtoUpdateCompletionTriggers {
			return Operation(UpdateCompletionTriggers{Lamport{u16(variant.replica_id), variant.lamport_timestamp},
				variant.triggers.clone(), variant.language_server_id})
		}
		ProtoUpdateLineEnding {
			ending := match variant.line_ending { 0 { LineEnding.unix } 1 { .windows } else { return error('missing line_ending') } }
			return Operation(UpdateLineEnding{Lamport{u16(variant.replica_id), variant.lamport_timestamp}, ending})
		}
	}
}

pub fn deserialize_edit_operation(edit ProtoEdit) EditOperation {
	mut ranges := []FullRange{}
	for range in edit.ranges { ranges << deserialize_range(range) }
	mut texts := []arc.Arc[string]{}
	for index in 0 .. edit.new_text.len { texts << arc.new(edit.new_text[index].clone()) }
	return EditOperation{Lamport{u16(edit.replica_id), edit.lamport_timestamp}, deserialize_version(&edit.version), ranges, texts}
}

pub fn deserialize_undo_map_entry(entry ProtoUndoMapEntry) (Lamport, []UndoCount) {
	mut counts := []UndoCount{}
	for count in entry.counts { counts << UndoCount{Lamport{u16(count.replica_id), count.lamport_timestamp}, count.count} }
	return Lamport{u16(entry.replica_id), entry.local_timestamp}, counts
}

pub fn deserialize_selection(selection ProtoSelection) ?Selection {
	first := selection.start or { return none }
	last := selection.end or { return none }
	first_anchor := first.anchor or { return none }
	last_anchor := last.anchor or { return none }
	start := deserialize_anchor(first_anchor) or { return none }
	end := deserialize_anchor(last_anchor) or { return none }
	return Selection{id: selection.id, start: start, end: end, reversed: selection.reversed, goal_none: true}
}

pub fn deserialize_diagnostics(diagnostics []ProtoDiagnostic, adapters &Adapters) arc.Arc[[]DiagnosticEntry] {
	mut output := []DiagnosticEntry{}
	for index in 0 .. diagnostics.len {
		diagnostic := &diagnostics[index]
		mut data := ?JsonData(none)
		if encoded := diagnostic.data {
			parsed := json_data(&encoded) or { continue }
			data = parsed
		}
		mut markup_kind := ?languagediagnostic.MarkupKind(none)
		if kind := diagnostic.markup_message_kind { markup_kind = deserialize_markup_kind(kind) }
		message := if kind := markup_kind {
			text := if untrimmed := diagnostic.untrimmed_markup_message { untrimmed.clone() } else { diagnostic.message.clone() }
			languagediagnostic.from_lsp_markup(&languagediagnostic.MarkupContent{kind, text})
		} else {
			languagediagnostic.plain_with_adapter_markdown(diagnostic.message.clone(), if value := diagnostic.markdown { value.clone() } else { none })
		}
		first := diagnostic.start or { continue }
		last := diagnostic.end or { continue }
		start := deserialize_anchor(first) or { continue }
		end := deserialize_anchor(last) or { continue }
		severity := match diagnostic.severity { 1 { Severity.error } 2 { .warning } 3 { .information } 4 { .hint } else { continue } }
		source_kind := match diagnostic.source_kind { 0 { SourceKind.pulled } 1 { .pushed } 2 { .other } else { continue } }
		mut code := ?DiagnosticCode(none)
		if value := diagnostic.code { code = diagnostic_code_from_string(value.clone()) }
		mut description := ?Uri(none)
		if value := diagnostic.code_description { description = adapters.parse_uri(&value) }
		output << DiagnosticEntry{AnchorRange{start, end}, Diagnostic{
			source: if value := diagnostic.source { value.clone() } else { none }
			source_kind: source_kind
			severity: severity
			message: message
			group_id: diagnostic.group_id
			is_primary: diagnostic.is_primary
			underline: diagnostic.underline
			code: code
			code_description: description
			is_disk_based: diagnostic.is_disk_based
			is_unnecessary: diagnostic.is_unnecessary
			data: data
			registration_id: if value := diagnostic.registration_id { value.clone() } else { none }
		}}
	}
	return arc.new(output)
}

pub fn deserialize_anchor(anchor ProtoAnchor) ?Anchor {
	buffer_id := anchor.buffer_id or { return none }
	if buffer_id == 0 { return none }
	bias := match anchor.bias { 0 { Bias.left } 1 { .right } else { return none } }
	return Anchor{Lamport{u16(anchor.replica_id), anchor.timestamp}, u32(anchor.offset), bias, buffer_id}
}

pub fn lamport_timestamp_for_operation(operation &ProtoOperation) ?Lamport {
	variant := operation.variant or { return none }
	return match variant {
		ProtoEdit { Lamport{u16(variant.replica_id), variant.lamport_timestamp} }
		ProtoUndo { Lamport{u16(variant.replica_id), variant.lamport_timestamp} }
		ProtoUpdateSelections { Lamport{u16(variant.replica_id), variant.lamport_timestamp} }
		ProtoUpdateDiagnostics { Lamport{u16(variant.replica_id), variant.lamport_timestamp} }
		ProtoUpdateCompletionTriggers { Lamport{u16(variant.replica_id), variant.lamport_timestamp} }
		ProtoUpdateLineEnding { Lamport{u16(variant.replica_id), variant.lamport_timestamp} }
	}
}

pub fn deserialize_transaction(transaction ProtoTransaction) !Transaction {
	id := transaction.id or { return error('missing transaction id') }
	mut ids := []Lamport{}
	for edit_id in transaction.edit_ids { ids << deserialize_timestamp(edit_id) }
	return Transaction{deserialize_timestamp(id), ids, deserialize_version(&transaction.start)}
}
