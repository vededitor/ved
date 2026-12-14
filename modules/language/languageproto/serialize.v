// SPDX-License-Identifier: GPL-3.0-or-later
module languageproto

import sync.arc
import modules.language.languagediagnostic

pub fn deserialize_line_ending(message ProtoLineEnding) LineEnding { return match message { .unix { .unix } .windows { .windows } } }
pub fn serialize_line_ending(message LineEnding) ProtoLineEnding { return match message { .unix { .unix } .windows { .windows } } }
pub fn serialize_cursor_shape(shape &CursorShape) ProtoCursorShape { return match *shape { .bar { .cursor_bar } .block { .cursor_block } .underline { .cursor_underscore } .hollow { .cursor_hollow } } }
pub fn deserialize_cursor_shape(shape ProtoCursorShape) CursorShape { return match shape { .cursor_bar { .bar } .cursor_block { .block } .cursor_underscore { .underline } .cursor_hollow { .hollow } } }
pub fn serialize_markup_kind(kind &languagediagnostic.MarkupKind) ProtoMarkupKind { return match *kind { .plaintext { .plain_text } .markdown { .markdown } } }
pub fn deserialize_markup_kind(kind int) ?languagediagnostic.MarkupKind { return match kind { 0 { .plaintext } 1 { .markdown } else { none } } }

pub fn serialize_operation(operation &Operation) ProtoOperation {
	variant := match operation {
		EditOperation { ProtoVariant(serialize_edit_operation(operation)) }
		UndoOperation {
			mut counts := []ProtoUndoCount{}
			for count in unique_undo_counts(&operation.counts) { counts << ProtoUndoCount{u32(count.timestamp.replica_id), count.timestamp.value, count.count} }
			ProtoVariant(ProtoUndo{u32(operation.timestamp.replica_id), operation.timestamp.value, serialize_version(&operation.version), counts})
		}
		UpdateSelections { ProtoVariant(ProtoUpdateSelections{u32(operation.timestamp.replica_id), operation.timestamp.value,
			serialize_selections(&operation.selections), operation.line_mode, int(serialize_cursor_shape(&operation.cursor_shape))}) }
		UpdateDiagnostics { ProtoVariant(ProtoUpdateDiagnostics{u32(operation.timestamp.replica_id), operation.timestamp.value,
			operation.server_id, serialize_diagnostics(operation.diagnostics.get())}) }
		UpdateCompletionTriggers { ProtoVariant(ProtoUpdateCompletionTriggers{u32(operation.timestamp.replica_id), operation.timestamp.value,
			operation.triggers.clone(), operation.server_id}) }
		UpdateLineEnding { ProtoVariant(ProtoUpdateLineEnding{u32(operation.timestamp.replica_id), operation.timestamp.value,
			int(serialize_line_ending(operation.line_ending))}) }
	}
	return ProtoOperation{variant: variant}
}

pub fn serialize_edit_operation(operation &EditOperation) ProtoEdit {
	mut ranges := []ProtoRange{}
	for range in operation.ranges { ranges << serialize_range(&range) }
	mut texts := []string{}
	for index in 0 .. operation.new_text.len { texts << operation.new_text[index].get().clone() }
	return ProtoEdit{u32(operation.timestamp.replica_id), operation.timestamp.value,
		serialize_version(&operation.version), ranges, texts}
}

pub fn serialize_undo_map_entry(edit_id &Lamport, counts &[]UndoCount) ProtoUndoMapEntry {
	mut output := []ProtoUndoCount{}
	for count in counts { output << ProtoUndoCount{u32(count.timestamp.replica_id), count.timestamp.value, count.count} }
	return ProtoUndoMapEntry{u32(edit_id.replica_id), edit_id.value, output}
}

pub const chunk_size = 100
pub const test_chunk_size = 5
pub struct OperationChunks {
mut:
	operations []ProtoOperation
	done bool
	chunk_size int
}
pub fn split_operations(operations []ProtoOperation) OperationChunks {
	$if test {
		return OperationChunks{operations: operations, chunk_size: test_chunk_size}
	} $else {
		$if test_support ? { return OperationChunks{operations: operations, chunk_size: test_chunk_size} }
		$else { return OperationChunks{operations: operations, chunk_size: chunk_size} }
	}
}
pub fn (mut chunks OperationChunks) next() ?[]ProtoOperation {
	if chunks.done { return none }
	mut chunk := []ProtoOperation{}
	for chunk.len < chunks.chunk_size && chunks.operations.len > 0 { chunk << chunks.operations.pop_left() }
	if chunk.len == 0 { chunks.done = true }
	return chunk
}

pub fn serialize_selections(selections &arc.Arc[[]Selection]) []ProtoSelection {
	mut output := []ProtoSelection{}
	for selection in *selections.get() { output << serialize_selection(&selection) }
	return output
}
pub fn serialize_selection(selection &Selection) ProtoSelection {
	return ProtoSelection{selection.id, ProtoEditorAnchor{anchor: serialize_anchor(&selection.start)},
		ProtoEditorAnchor{anchor: serialize_anchor(&selection.end)}, selection.reversed}
}

pub fn serialize_diagnostics(diagnostics &[]DiagnosticEntry) []ProtoDiagnostic {
	mut output := []ProtoDiagnostic{}
	for index in 0 .. diagnostics.len {
		entry := &(*diagnostics)[index]
		output << serialize_diagnostic(&entry.diagnostic, entry.range)
	}
	return output
}

fn serialize_diagnostic(diagnostic &Diagnostic, range AnchorRange) ProtoDiagnostic {
	mut markdown := ?string(none)
	mut kind := ?int(none)
	mut untrimmed := ?string(none)
	if markup := diagnostic.message.lsp_markup() {
		kind = int(serialize_markup_kind(&markup.kind))
		if *markup.value != *diagnostic.message.as_str() { untrimmed = markup.value.clone() }
	} else if value := diagnostic.message.markdown() { markdown = value.clone() }
	mut code := ?string(none)
	if value := diagnostic.code { code = value.str() }
	mut description := ?string(none)
	if value := diagnostic.code_description { description = value.text.clone() }
	mut data := ?string(none)
	if value := diagnostic.data { data = value.str() }
	severity := match diagnostic.severity { .error { 1 } .warning { 2 } .information { 3 } .hint { 4 } else { 0 } }
	return ProtoDiagnostic{
		source: if value := diagnostic.source { value.clone() } else { none }
		source_kind: int(diagnostic.source_kind)
		start: serialize_anchor(&range.start)
		end: serialize_anchor(&range.end)
		message: diagnostic.message.str()
		markdown: markdown
		markup_message_kind: kind
		untrimmed_markup_message: untrimmed
		severity: severity
		group_id: diagnostic.group_id
		is_primary: diagnostic.is_primary
		underline: diagnostic.underline
		code: code
		code_description: description
		is_disk_based: diagnostic.is_disk_based
		is_unnecessary: diagnostic.is_unnecessary
		data: data
		registration_id: if value := diagnostic.registration_id { value.clone() } else { none }
	}
}

pub fn serialize_anchor(anchor &Anchor) ProtoAnchor {
	return ProtoAnchor{u32(anchor.timestamp.replica_id), anchor.timestamp.value, u64(anchor.offset), int(anchor.bias), anchor.buffer_id}
}
pub fn serialize_anchor_range(range AnchorRange) ProtoAnchorRange { return ProtoAnchorRange{serialize_anchor(&range.start), serialize_anchor(&range.end)} }
pub fn serialize_transaction(transaction &Transaction) ProtoTransaction {
	mut ids := []ProtoTimestamp{}
	for id in transaction.edit_ids { ids << serialize_timestamp(id) }
	return ProtoTransaction{serialize_timestamp(transaction.id), ids, serialize_version(&transaction.start)}
}
pub fn serialize_timestamp(timestamp Lamport) ProtoTimestamp { return ProtoTimestamp{u32(timestamp.replica_id), timestamp.value} }
pub fn deserialize_timestamp(timestamp ProtoTimestamp) Lamport { return Lamport{u16(timestamp.replica_id), timestamp.value} }
pub fn serialize_range(range &FullRange) ProtoRange { return ProtoRange{range.start, range.end} }
pub fn deserialize_range(range ProtoRange) FullRange { return FullRange{range.start, range.end} }
pub fn deserialize_version(message &[]ProtoVectorClockEntry) Version {
	mut version := Version{}
	for entry in message {
		id := u16(entry.replica_id)
		if entry.timestamp > 0 {
			if int(id) + 1 > version.length { version.length = int(id) + 1 }
			if entry.timestamp > version.entries[id] { version.entries[id] = entry.timestamp }
		}
	}
	return version
}
pub fn serialize_version(version &Version) []ProtoVectorClockEntry {
	mut length := version.length
	for replica, timestamp in version.entries { if timestamp > 0 && int(replica) + 1 > length { length = int(replica) + 1 } }
	mut output := []ProtoVectorClockEntry{}
	for replica in 0 .. length { output << ProtoVectorClockEntry{u32(replica), version.entries[u16(replica)]} }
	return output
}

fn unique_undo_counts(counts &[]UndoCount) []UndoCount {
	mut output := []UndoCount{}
	for count in counts {
		mut found := -1
		for i, previous in output { if previous.timestamp == count.timestamp { found = i; break } }
		if found >= 0 { output[found] = count } else { output << count }
	}
	return output
}
pub fn serialize_lsp_edit(edit LspEdit) ProtoTextEdit {
	return ProtoTextEdit{edit.new_text.clone(), PointUtf16{edit.range.start.line, edit.range.start.character},
		PointUtf16{edit.range.end.line, edit.range.end.character}}
}
pub fn deserialize_lsp_edit(edit ProtoTextEdit) ?LspEdit {
	start := edit.lsp_range_start or { return none }
	end := edit.lsp_range_end or { return none }
	return LspEdit{LspRange{LspPosition{start.row, start.column}, LspPosition{end.row, end.column}}, edit.new_text.clone()}
}
