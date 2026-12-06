module languagediagnostic

import sync.arc
import json2

fn test_plain_and_shared_clone() {
	message := plain('hello'.to_owned())
	assert *message.as_str() == 'hello'
	assert message.markdown() == none
	assert !message.has_lsp_markup()
	copy := message.clone()
	assert arc.ptr_eq(message.as_shared_string(), copy.as_shared_string())
	assert copy.rendered_eq(&message)
	assert message.to_lsp_message() == LspMessage('hello')
}

fn test_adapter_markdown_shares_matching_text() {
	message := plain_with_adapter_markdown('message', 'message')
	assert *(message.markdown() or { panic('missing markdown') }) == 'message'
	assert !message.has_lsp_markup()
	assert arc.ptr_eq(&message.text, &message.render_text)
	assert message.to_lsp_message() == LspMessage('message')
}

fn test_adapter_and_server_rendered_equality() {
	a := plain_with_adapter_markdown('message', '**message**')
	b := plain_with_adapter_markdown('message', '**message**')
	c := plain('message')
	assert a.rendered_eq(&b)
	assert !a.rendered_eq(&c)
}

fn test_server_markup_preserves_original_bytes() {
	markup := MarkupContent{kind: .markdown, value: '\n**message**\n'}
	message := from_lsp_markup(&markup)
	assert *message.as_str() == '**message**'
	assert *(message.markdown() or { panic('missing markdown') }) == markup.value
	assert message.has_lsp_markup()
	assert message.to_lsp_message() == LspMessage(markup.clone())
	assert message.has_untrimmed
	plain_markup := MarkupContent{kind: .plaintext, value: '  plain text  '}
	plain_message := from_lsp_markup(&plain_markup)
	assert *plain_message.as_str() == 'plain text'
	assert plain_message.markdown() == none
	assert plain_message.to_lsp_message() == LspMessage(plain_markup.clone())
}

fn test_unicode_whitespace_and_untrimmed_storage() {
	markup := MarkupContent{kind: .markdown, value: '\u0085\u2002hello\u3000'}
	message := from_lsp_markup(&markup)
	assert *message.as_str() == 'hello'
	assert *(message.markdown() or { panic('missing markdown') }) == markup.value
	unchanged := MarkupContent{kind: .markdown, value: '**message**'}
	untrimmed := from_lsp_markup(&unchanged)
	assert !untrimmed.has_untrimmed
	assert arc.ptr_eq(&untrimmed.text, &untrimmed.render_text)
}

fn test_message_serialization_round_trips() {
	markup := MarkupContent{kind: .markdown, value: '\n**message**\n'}
	message := from_lsp_markup(&markup)
	encoded := message.serialize()
	decoded := deserialize(&encoded) or { panic(err) }
	assert decoded.rendered_eq(&message)
	assert decoded.to_lsp_message() == message.to_lsp_message()
	adapter := plain_with_adapter_markdown('plain', '**plain**')
	adapter_encoded := adapter.serialize()
	adapter_decoded := deserialize(&adapter_encoded) or { panic(err) }
	assert adapter_decoded.rendered_eq(&adapter)
	assert !adapter_decoded.has_lsp_markup()
}

fn test_rejects_invalid_wire_message() {
	bad_kind := '{"message":"x","lsp_markup":{"kind":"html","value":"x"}}'
	if _ := deserialize(&bad_kind) { assert false }
	missing_message := '{"markdown":"x"}'
	if _ := deserialize(&missing_message) { assert false }
}

fn test_related_information_maps_only_buffer_locations() {
	inside := RelatedInformation[int]{location: RelatedLocation[int]{in_buffer: Range[int]{1, 3}}, message: 'detail'}
	mapped := inside.map_location[int, u64](fn (range &Range[int]) Range[u64] { return Range[u64]{u64(range.start), u64(range.end)} })
	assert (mapped.location.in_buffer or { panic('missing range') }).end == 3
	assert mapped.message == inside.message
	assert default_diagnostic().underline
}

fn test_diagnostic_json_is_flat_and_preserves_metadata() {
	markup := MarkupContent{kind: .markdown, value: '\n**message**\n'}
	diagnostic := Diagnostic{message: from_lsp_markup(&markup), source: 'rustc', code: NumberOrString(42), severity: .warning, group_id: 7, source_kind: .pulled}
	encoded := diagnostic.serialize() or { panic(err) }
	assert encoded.contains('"message":"**message**"')
	assert encoded.contains('"source_kind":"Pulled"')
	decoded := deserialize_diagnostic(&encoded) or { panic(err) }
	assert decoded.message.rendered_eq(&diagnostic.message)
	assert decoded.severity == .warning
	assert decoded.group_id == 7
	assert decoded.source_kind == .pulled
	assert decoded.underline
}

fn test_none_wire_fields_serialize_as_null_like_serde() {
	message := plain('message')
	encoded := message.serialize()
	assert encoded.contains('"markdown":null')
	assert encoded.contains('"lsp_markup":null')
	diagnostic := default_diagnostic()
	full := diagnostic.serialize() or { panic(err) }
	assert full.contains('"source":null')
	assert full.contains('"registration_id":null')
	assert full.contains('"code":null')
	assert full.contains('"code_description":null')
	assert full.contains('"data":null')
	assert full.contains('"group_id":0')
	assert full.contains('"is_primary":false')
}

fn test_present_zero_empty_and_false_fields_are_not_null() {
	diagnostic := Diagnostic{message: plain(''), source: '', registration_id: '', code: NumberOrString(0), code_description: '', data: json2.Any(false), underline: false}
	encoded := diagnostic.serialize() or { panic(err) }
	assert encoded.contains('"source":""')
	assert encoded.contains('"registration_id":""')
	assert encoded.contains('"code":0')
	assert encoded.contains('"code_description":""')
	assert encoded.contains('"data":false')
	assert encoded.contains('"underline":false')
	decoded := deserialize_diagnostic(&encoded) or { panic(err) }
	assert decoded.source != none
	assert decoded.data != none
	assert !decoded.underline
}

fn test_server_data_round_trips_nested_owned_values() {
	payload := json2.decode[json2.Any]('{"token":"kept","items":[1,"two",false]}') or { panic(err) }
	diagnostic := Diagnostic{message: plain('data'), data: payload}
	encoded := diagnostic.serialize() or { panic(err) }
	decoded := deserialize_diagnostic(&encoded) or { panic(err) }
	assert decoded.data != none
	second := decoded.serialize() or { panic(err) }
	assert second == encoded
	assert (diagnostic.serialize() or { panic(err) }) == encoded
}
