// vtest vflags: -ownership
module languageproto

import sync.arc

fn anchor(offset u32) Anchor { return Anchor{timestamp: Lamport{2, 7}, offset: offset, bias: .right, buffer_id: 9} }
fn test_line_endings_cursor_shapes_and_markup_discriminants() {
	assert deserialize_line_ending(serialize_line_ending(.windows)) == .windows
	assert deserialize_line_ending(serialize_line_ending(.unix)) == .unix
	for shape in [CursorShape.bar, .block, .underline, .hollow] { assert deserialize_cursor_shape(serialize_cursor_shape(&shape)) == shape }
	assert int(ProtoCursorShape.cursor_hollow) == 3
	assert deserialize_markup_kind(-1) == none
	assert deserialize_markup_kind(1) or { panic('markup') } == .markdown
}

fn test_anchor_validation_and_explicit_integer_truncation() {
	original := anchor(4)
	wire := serialize_anchor(&original)
	assert deserialize_anchor(wire) or { panic('anchor') } == original
	assert deserialize_anchor(ProtoAnchor{}) == none
	assert deserialize_anchor(ProtoAnchor{buffer_id: 0}) == none
	assert deserialize_anchor(ProtoAnchor{buffer_id: 1, bias: 99}) == none
	truncated := deserialize_anchor(ProtoAnchor{buffer_id: 1, replica_id: 65538, offset: u64(max_u32) + 4}) or { panic('anchor') }
	assert truncated.timestamp.replica_id == 2 && truncated.offset == 3
	if _ := deserialize_anchor_range(ProtoAnchorRange{start: wire}) { assert false } else { assert err.msg() == 'invalid anchor' }
}

fn test_dense_vector_clock_serialization_observes_max_and_zero_rules() {
	entries := [ProtoVectorClockEntry{3, 9}, ProtoVectorClockEntry{3, 4}, ProtoVectorClockEntry{10, 0}, ProtoVectorClockEntry{65537, 6}]
	version := deserialize_version(&entries)
	wire := serialize_version(&version)
	assert wire.len == 4
	assert wire[0] == ProtoVectorClockEntry{0, 0}
	assert wire[1] == ProtoVectorClockEntry{1, 6}
	assert wire[2] == ProtoVectorClockEntry{2, 0}
	assert wire[3] == ProtoVectorClockEntry{3, 9}
}

fn test_edit_roundtrip_retains_shared_original_text() {
	shared := arc.new('é replacement'.to_owned())
	edit := EditOperation{timestamp: Lamport{2, 10}, version: Version{entries: {u16(2): u32(5)}},
		ranges: [FullRange{1, 9}], new_text: [shared.clone()]}
	wire := serialize_edit_operation(&edit)
	assert shared.strong_count() == 2
	assert wire.new_text == ['é replacement']
	assert wire.version.len == 3
	decoded := deserialize_edit_operation(wire)
	assert decoded.timestamp == edit.timestamp
	assert decoded.ranges == edit.ranges
	assert *decoded.new_text[0].get() == *shared.get()
	assert !arc.ptr_eq(&decoded.new_text[0], &shared)
}

fn test_all_operation_variants_and_lamport_extraction() {
	timestamp := Lamport{4, 19}
	items := [Operation(EditOperation{timestamp: timestamp}),
		Operation(UndoOperation{timestamp: timestamp}),
		Operation(UpdateSelections{timestamp: timestamp, selections: arc.new([Selection{start: anchor(0), end: anchor(2)}]), cursor_shape: .underline}),
		Operation(UpdateDiagnostics{timestamp: timestamp, server_id: 3, diagnostics: arc.new([]DiagnosticEntry{})}),
		Operation(UpdateCompletionTriggers{timestamp: timestamp, server_id: 8, triggers: ['.'.to_owned()]}),
		Operation(UpdateLineEnding{timestamp: timestamp, line_ending: .windows})]
	for i in 0 .. items.len {
		wire := serialize_operation(&items[i])
		assert lamport_timestamp_for_operation(&wire) or { panic('timestamp') } == timestamp
		decoded := deserialize_operation(wire, &Adapters{}) or { panic(err) }
		again := serialize_operation(&decoded)
		again_timestamp := lamport_timestamp_for_operation(&again) or { panic('timestamp') }
		assert again_timestamp == timestamp, 'variant ${i}: ${again_timestamp}'
	}
}

fn test_missing_variants_and_invalid_required_enum_values() {
	if _ := deserialize_operation(ProtoOperation{}, &Adapters{}) { assert false } else { assert err.msg() == 'missing operation variant' }
	bad_shape := ProtoOperation{variant: ProtoUpdateSelections{cursor_shape: 99}}
	if _ := deserialize_operation(bad_shape, &Adapters{}) { assert false } else { assert err.msg() == 'Missing cursor shape' }
	bad_ending := ProtoOperation{variant: ProtoUpdateLineEnding{line_ending: -1}}
	if _ := deserialize_operation(bad_ending, &Adapters{}) { assert false } else { assert err.msg() == 'missing line_ending' }
}

fn test_selection_filtering_missing_anchors_and_goal_reset() {
	valid := serialize_selection(&Selection{id: 88, start: anchor(2), end: anchor(4), reversed: true})
	wire := ProtoOperation{variant: ProtoUpdateSelections{selections: [ProtoSelection{}, valid], cursor_shape: 1}}
	operation := deserialize_operation(wire, &Adapters{}) or { panic(err) }
	if operation is UpdateSelections {
		assert operation.selections.get().len == 1
		selection := (*operation.selections.get())[0]
		assert selection.id == 88 && selection.reversed && selection.goal_none
		assert operation.cursor_shape == .block
	} else { assert false }
}

fn test_operation_chunk_iterator_includes_final_empty_chunk_once() {
	mut input := []ProtoOperation{}
	for index in 0 .. test_chunk_size + 1 {
		input << ProtoOperation{variant: ProtoUpdateCompletionTriggers{lamport_timestamp: u32(index), triggers: ['trigger${index}']}}
	}
	mut chunks := split_operations(input)
	first := chunks.next() or { panic('first chunk') }
	assert first.len == test_chunk_size
	assert (lamport_timestamp_for_operation(&first[0]) or { panic('first timestamp') }).value == 0
	last := chunks.next() or { panic('last chunk') }
	assert last.len == 1
	assert (lamport_timestamp_for_operation(&last[0]) or { panic('last timestamp') }).value == u32(test_chunk_size)
	empty := chunks.next() or { panic('source yields an empty terminal chunk') }
	assert empty.len == 0
	assert chunks.next() == none
}

fn test_undo_operation_map_deduplicates_but_undo_map_history_preserves_order() {
	wire := ProtoUndo{counts: [ProtoUndoCount{1, 2, 3}, ProtoUndoCount{1, 2, 9}]}
	operation := deserialize_operation(ProtoOperation{variant: wire}, &Adapters{}) or { panic(err) }
	if operation is UndoOperation { assert operation.counts.len == 1 && operation.counts[0].count == 9 } else { assert false }
	counts := [UndoCount{Lamport{1, 2}, 3}, UndoCount{Lamport{1, 2}, 9}]
	id := Lamport{5, 6}
	entry := serialize_undo_map_entry(&id, &counts)
	decoded_id, decoded_counts := deserialize_undo_map_entry(entry)
	assert decoded_id == id && decoded_counts == counts
}

fn valid_diagnostic() ProtoDiagnostic {
	return ProtoDiagnostic{start: serialize_anchor(&Anchor{buffer_id: 1}), end: serialize_anchor(&Anchor{buffer_id: 1, offset: 2}),
		severity: 2, source_kind: 1, message: 'message', source: 'server', group_id: 3, is_primary: true, underline: true}
}
fn uri_fixture(text &string) ?Uri { if text.starts_with('https://') { return Uri{text.clone()} }; return none }

fn test_diagnostic_lsp_markup_roundtrip_keeps_untrimmed_original() {
	base := valid_diagnostic()
	markup := ProtoDiagnostic{...base, markup_message_kind: 1, untrimmed_markup_message: ' \n**bold**\n ', markdown: 'ignored', code: '+0012',
		code_description: 'https://example.test/code', registration_id: 'reg'}
	decoded := deserialize_diagnostics([markup], &Adapters{parse_uri: uri_fixture})
	assert decoded.get().len == 1
	item := &(*decoded.get())[0]
	assert *item.diagnostic.message.as_str() == '**bold**'
	code := item.diagnostic.code or { panic('code') }
	assert code.number == 12
	wire := serialize_diagnostics(decoded.get())
	assert wire[0].message == '**bold**'
	assert wire[0].untrimmed_markup_message or { '' } == ' \n**bold**\n '
	assert wire[0].markdown == none
	assert wire[0].code or { '' } == '12'
	assert wire[0].registration_id or { '' } == 'reg'
}

fn test_diagnostics_filter_invalid_data_anchor_severity_and_source_kind() {
	base := valid_diagnostic()
	items := [ProtoDiagnostic{...valid_diagnostic(), data: '{bad'}, ProtoDiagnostic{...valid_diagnostic(), start: none},
		ProtoDiagnostic{...valid_diagnostic(), severity: 0}, ProtoDiagnostic{...valid_diagnostic(), source_kind: 9},
		ProtoDiagnostic{...base, code_description: 'relative invalid', data: '{"n":18446744073709551615}'}]
	decoded := deserialize_diagnostics(items, &Adapters{parse_uri: uri_fixture})
	assert decoded.get().len == 1
	item := &(*decoded.get())[0]
	assert item.diagnostic.code_description == none
	data := item.diagnostic.data or { panic('data') }
	assert data.str() == '{"n":18446744073709551615}'
	for invalid in ['"raw\ncontrol"', '"\\ud800"', '"\\ud800\\ue000"', '{"n":1e999}'] {
		if _ := json_data(&invalid) { assert false }
	}
	valid := '{"emoji":"\\ud83d\\ude00"}'
	valid_data := json_data(&valid) or { panic(err) }
	assert valid_data.str() == '{"emoji":"😀"}'
	normalized_input := ' { "z" : 1, "a" : [true, null, {"x":2,"x":3}], "z": 4, "escaped":"\\u0061\\/" } '
	normalized := json_data(&normalized_input) or { panic(err) }
	assert normalized.str() == '{"z":4,"a":[true,null,{"x":3}],"escaped":"a/"}'
	numbers_input := '[18446744073709551615,-9223372036854775808,-0,1.00,1e15,1e16,1e-5,1e-6,18446744073709551616]'
	numbers := json_data(&numbers_input) or { panic(err) }
	assert numbers.str() == '[18446744073709551615,-9223372036854775808,-0.0,1.0,1000000000000000.0,1e+16,0.00001,1e-6,1.8446744073709552e+19]'
}

fn test_unknown_markup_kind_uses_adapter_markdown_and_numeric_code_limits() {
	base := valid_diagnostic()
	decoded := deserialize_diagnostics([ProtoDiagnostic{...base, markup_message_kind: 99, markdown: '**adapter**'}], &Adapters{})
	message := &(*decoded.get())[0].diagnostic.message
	assert !message.has_lsp_markup()
	md := message.markdown() or { panic('markdown') }
	assert *md == '**adapter**'
	assert diagnostic_code_from_string('-2147483648').kind == .number
	assert diagnostic_code_from_string('2147483648').kind == .text
	assert diagnostic_code_from_string(' 12').kind == .text
}

fn test_transactions_and_utf16_lsp_ranges_roundtrip() {
	transaction := Transaction{id: Lamport{1, 2}, edit_ids: [Lamport{2, 3}], start: Version{entries: {u16(1): u32(4)}}}
	decoded := deserialize_transaction(serialize_transaction(&transaction)) or { panic(err) }
	assert decoded.id == transaction.id && decoded.edit_ids == transaction.edit_ids
	if _ := deserialize_transaction(ProtoTransaction{}) { assert false } else { assert err.msg() == 'missing transaction id' }
	edit := LspEdit{range: LspRange{LspPosition{4, 2}, LspPosition{5, 9}}, new_text: 'é中'}
	result := deserialize_lsp_edit(serialize_lsp_edit(edit.clone())) or { panic('edit') }
	assert result.range == edit.range && result.new_text == edit.new_text
	assert deserialize_lsp_edit(ProtoTextEdit{new_text: 'x'}) == none
}
