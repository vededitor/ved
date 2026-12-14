// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module acpthread

import json2

fn test_legacy_config_update_emits_one_converted_batch_or_nothing() {
	mut session := AcpThread{}
	mut cx := App{}
	legacy := json2.decode[[]json2.Any]('[{"id":"flag","name":"Flag","type":"boolean","currentValue":false}]')!
	session.handle_session_update(AcpSessionUpdate{kind: .config_option_update, config_options: legacy}, mut cx)!
	assert cx.events.len == 1
	assert cx.events[0].kind == .config_options_updated
	assert cx.events[0].config_options == json2.decode[[]json2.Any]('[{"configId":"flag","name":"Flag","type":"boolean","currentValue":false}]')!
	invalid := json2.decode[[]json2.Any]('[{"id":"flag","name":"Flag","type":"boolean","currentValue":true},{"id":"new","name":"New","type":"_unsupported"}]')!
	session.handle_session_update(AcpSessionUpdate{kind: .config_option_update, config_options: invalid}, mut cx) or {
		assert err.msg() == 'Unsupported legacy configuration option'
		assert cx.events.len == 1
		return
	}
	assert false
}

fn test_metadata_replacement_merge_and_clear() {
	mut stored := ?Metadata(none)
	first := MetadataUpdate{version: .v1, patch: Patch[Metadata]{
		state: .value
		value: singleton_metadata('a', JsonValue('one'))
	}}
	assert first.apply(mut stored)
	assert !first.apply(mut stored)
	second := MetadataUpdate{version: .v2, patch: Patch[Metadata]{
		state: .value
		value: singleton_metadata('b', JsonValue('two'))
	}}
	assert second.apply(mut stored)
	assert meta_string(snapshot_metadata(stored), 'a')? == 'one'
	assert meta_string(snapshot_metadata(stored), 'b')? == 'two'
	assert first.apply(mut stored)
	assert meta_string(snapshot_metadata(stored), 'b') == none
	clear := MetadataUpdate{version: .v2, patch: Patch[Metadata]{state: .null}}
	assert clear.apply(mut stored)
	assert stored == none
}

fn test_tool_call_keeps_metadata_and_name() {
	mut cx := App{}
	patch := ToolCallPatch{
		name: Patch[string]{state: .value, value: 'lookup'.to_owned()}
		meta: ToolMetadataPatch{version: .v1, legacy: singleton_metadata('k', JsonValue('v'))}
	}
	call := tool_call_from_patch('id', &patch, .acp_v1, &LanguageRegistry{}, &ToolTerminalResolver{}, mut cx)!
	assert call.tool_name? == 'lookup'
	assert meta_string(snapshot_metadata(call.meta), 'k')? == 'v'
}
