// vtest vflags: -ownership
module agentlegacythread

import modules.llm.languagemodelcore as model
import modules.llm.providers.openaiclient as wire
import sync.arc

struct TestCodecs {}
fn (_ TestCodecs) decode_datetime(text &string) !DateTime {
	if *text != '1970-01-01T00:00:00Z' { return error('test timestamp is invalid') }
	return DateTime{}
}
fn (_ TestCodecs) encode_datetime(value DateTime) !string {
	if value != DateTime{} { return error('unsupported test timestamp') }
	return '1970-01-01T00:00:00Z'
}
fn (_ TestCodecs) decode_project_snapshot(value &wire.JsonValue) !ProjectSnapshot { return ProjectSnapshot{data: value.clone()} }
fn (_ TestCodecs) encode_project_snapshot(value &ProjectSnapshot) !wire.JsonValue { return value.data.clone() }
fn (_ TestCodecs) decode_tool_result_content(value &wire.JsonValue) !ToolResultContent { return ToolResultContent{data: value.clone()} }
fn (_ TestCodecs) encode_tool_result_content(value &ToolResultContent) !wire.JsonValue { return value.data.clone() }

fn json_value(value string) wire.JsonValue { return wire.json_value(&value) or { panic(err) } }
fn tool_result(id string) SerializedToolResult {
	return SerializedToolResult{tool_use_id: model.tool_use_id_from_string(id), content: ToolResultContent{data: json_value('{"Text":"done"}')}}
}
fn decode(value string) !SerializedThread { bytes := value.bytes(); return from_json(&bytes, TestCodecs{})! }

fn test_legacy_upgrade_retains_messages_and_sets_every_new_default() {
	old := LegacySerializedThread{summary: model.shared_string('conversation'), updated_at: DateTime{seconds: 123, nanoseconds: 9},
		messages: [LegacySerializedMessage{id: 1, role: .assistant, text: 'answer'},
			LegacySerializedMessage{id: 2, role: .user, text: 'result text', tool_results: [tool_result('call')]}]}
	upgraded := old.upgrade()
	assert upgraded.version == version && *upgraded.summary.borrow() == 'conversation'
	assert upgraded.updated_at == DateTime{seconds: 123, nanoseconds: 9}
	assert upgraded.messages.len == 2 && upgraded.messages[1].tool_results.len == 1
	assert upgraded.messages[0].segments == [SerializedMessageSegment{kind: .text, text: 'answer'}]
	assert upgraded.messages[0].context == '' && upgraded.messages[0].creases.len == 0 && !upgraded.messages[0].is_hidden
	assert upgraded.cumulative_token_usage == TokenUsage{} && upgraded.request_token_usage.len == 0
	assert upgraded.detailed_summary_state.kind == .not_generated && upgraded.model.len == 0
	assert !upgraded.tool_use_limit_reached && upgraded.profile.len == 0 && upgraded.initial_project_snapshot.len == 0
}

fn test_v010_merge_replaces_results_drops_user_fields_and_preserves_metadata() {
	summary := model.shared_string('summary')
	snapshot := arc.new(ProjectSnapshot{data: json_value('{"worktree_snapshots":[],"timestamp":"1970-01-01T00:00:00Z"}')})
	old := SerializedThreadV0_1_0{saved: SerializedThread{version: version_v0_1_0,
		summary: summary.clone(), updated_at: DateTime{seconds: 42}, initial_project_snapshot: [snapshot.clone()],
		cumulative_token_usage: TokenUsage{input_tokens: 9}, request_token_usage: [TokenUsage{output_tokens: 7}],
		detailed_summary_state: DetailedSummaryState{kind: .generated, text: [model.shared_string('detail')]},
		model: [SerializedLanguageModel{provider: 'provider', model: 'model'}], tool_use_limit_reached: true,
		profile: [model.shared_string('profile')], messages: [
			SerializedMessage{id: 1, role: .user, tool_results: [tool_result('leading')]},
			SerializedMessage{id: 2, role: .assistant, segments: [SerializedMessageSegment{text: 'assistant'}], tool_results: [tool_result('old')], context: 'preserved'},
			SerializedMessage{id: 3, role: .user, segments: [SerializedMessageSegment{text: 'discarded'}], tool_results: [tool_result('first')], context: 'discarded', is_hidden: true},
			SerializedMessage{id: 4, role: .user, tool_results: [tool_result('last')]},
			SerializedMessage{id: 5, role: .user},
		]}}
	upgraded := old.upgrade()
	assert upgraded.messages.len == 3 && upgraded.messages[0].id == 1 && upgraded.messages[2].id == 5
	assert upgraded.messages[1].tool_results.len == 1 && upgraded.messages[1].tool_results[0].tool_use_id.str() == 'last'
	assert upgraded.messages[1].context == 'preserved' && upgraded.messages[1].segments[0].text == 'assistant'
	assert upgraded.version == version && upgraded.updated_at.seconds == 42
	assert upgraded.cumulative_token_usage.input_tokens == 9 && upgraded.request_token_usage[0].output_tokens == 7
	assert upgraded.detailed_summary_state.kind == .generated && *upgraded.detailed_summary_state.text[0].borrow() == 'detail'
	assert upgraded.model[0].provider == 'provider' && upgraded.model[0].model == 'model'
	assert upgraded.tool_use_limit_reached && *upgraded.profile[0].borrow() == 'profile'
	assert summary.strong_count() == 2
	assert snapshot.strong_count() == 2
}

fn test_json_dispatch_current_v010_and_absent_version_are_distinct() {
	current := decode('{"version":"0.2.0","summary":"current","updated_at":"1970-01-01T00:00:00Z","messages":[{"id":1,"role":"user"}]}') or { panic(err) }
	assert current.version == version && current.messages[0].segments.len == 0
	v010 := decode('{"version":"0.1.0","summary":"old","updated_at":"1970-01-01T00:00:00Z","messages":[{"id":1,"role":"assistant"},{"id":2,"role":"user","tool_results":[{"tool_use_id":"call","is_error":false,"content":{"Text":"done"}}]}]}') or { panic(err) }
	assert v010.messages.len == 1 && v010.messages[0].tool_results.len == 1 && v010.version == version
	legacy := decode('{"summary":"legacy","updated_at":"1970-01-01T00:00:00Z","messages":[{"id":1,"role":"assistant","text":"answer"},{"id":2,"role":"user","text":"result","tool_results":[{"tool_use_id":"call","is_error":false,"content":{"Text":"done"}}]}]}') or { panic(err) }
	assert legacy.messages.len == 2 && legacy.messages[1].segments[0].text == 'result'
	assert legacy.messages[1].tool_results.len == 1
}

fn test_json_defaults_required_fields_types_and_duplicate_value_semantics() {
	base := '{"version":"wrong","version":"0.2.0","summary":"old","summary":"new","updated_at":"1970-01-01T00:00:00Z","messages":[],"cumulative_token_usage":{"output_tokens":3},"ignored":{"x":1}}'
	saved := decode(base) or { panic(err) }
	assert *saved.summary.borrow() == 'new' && saved.cumulative_token_usage.output_tokens == 3 && saved.cumulative_token_usage.input_tokens == 0
	for value in ['{"version":"0.2.0"}', '{"version":"0.2.0","summary":"x","updated_at":"1970-01-01T00:00:00Z","messages":null}',
		'{"version":"0.2.0","summary":"x","updated_at":"1970-01-01T00:00:00Z","messages":[],"cumulative_token_usage":null}',
		'{"version":"0.2.0","summary":"x","updated_at":"1970-01-01T00:00:00Z","messages":[],"tool_use_limit_reached":null}',
		'{"summary":"x","updated_at":"1970-01-01T00:00:00Z","messages":[{"id":1,"role":"user"}]}',
		'[]', 'false', 'null', '{', ''] {
		mut rejected := false
		decode(value.clone()) or { rejected = true }
		assert rejected
	}
}

fn test_unknown_version_rejection_precedes_foreign_decoding() {
	for value in ['{"version":"9.9.9"}', '{"version":null}', '{"version":42}', '{"version":false}', '{"version":[]}'] {
		bytes := value.bytes()
		mut rejected := false
		from_json(&bytes, MissingCodecs{}) or { rejected = true; assert err.msg().starts_with('unrecognized serialized thread version:') }
		assert rejected
	}
	bytes := '{"version":"0.2.0","summary":"x","updated_at":"1970-01-01T00:00:00Z","messages":[]}'.bytes()
	mut missing := false
	from_json(&bytes, MissingCodecs{}) or { missing = true; assert err.msg().contains('chrono') }
	assert missing
}

fn test_full_wire_model_roundtrip_tags_signatures_and_large_unsigned_ids() {
	encoded := '{"version":"0.2.0","summary":"full","updated_at":"1970-01-01T00:00:00Z","messages":[{"id":18446744073709551615,"role":"assistant","segments":[{"type":"text","text":"hello"},{"type":"thinking","text":"thought"},{"type":"thinking","text":"signed","signature":"sig"},{"type":"RedactedThinking","data":"opaque"}],"tool_uses":[{"id":"call","name":"tool","input":{"n":18446744073709551615}}],"tool_results":[{"tool_use_id":"call","is_error":true,"content":{"Text":"done"},"output":{"ok":true}}],"context":"context","creases":[{"start":1,"end":9,"icon_path":"icon","label":"label"}],"is_hidden":true}],"initial_project_snapshot":{"worktree_snapshots":[],"timestamp":"1970-01-01T00:00:00Z"},"cumulative_token_usage":{"input_tokens":9},"request_token_usage":[{}, {"output_tokens":4}],"detailed_summary_state":{"Generated":{"text":"details"}},"model":{"provider":"p","model":"m"},"tool_use_limit_reached":true,"profile":"profile"}'
	saved := decode(encoded) or { panic(err) }
	assert u64(saved.messages[0].id) == u64(0xffffffffffffffff)
	assert saved.messages[0].segments[1].signature == none
	assert (saved.messages[0].segments[2].signature or { '' }) == 'sig'
	assert saved.messages[0].segments[3].kind == .redacted_thinking
	serialized := saved.to_json(TestCodecs{}) or { panic(err) }
	assert serialized.contains('"type":"RedactedThinking"')
	assert !serialized.contains('"signature":null')
	assert !serialized.contains('"input_tokens":0')
	roundtrip := decode(serialized) or { panic(err) }
	assert saved.equals(&roundtrip)
}

fn test_some_json_null_survives_upgrade_but_deserializes_as_none() {
	message := LegacySerializedMessage{id: 1, role: .assistant, text: '', tool_results: [SerializedToolResult{
		tool_use_id: model.tool_use_id_from_string('call'), content: ToolResultContent{data: json_value('{"Text":"done"}')}, output: [wire.JsonValue{}]}]}
	upgraded := message.upgrade()
	assert upgraded.tool_results[0].output.len == 1
	encoded := upgraded.to_json(TestCodecs{}) or { panic(err) }
	assert encoded.contains('"output":null')
	saved := decode('{"version":"0.2.0","summary":"x","updated_at":"1970-01-01T00:00:00Z","messages":[' + encoded + ']}') or { panic(err) }
	assert saved.messages[0].tool_results[0].output.len == 0
	assert !upgraded.equals(&saved.messages[0])
}

fn test_summary_unit_variants_and_invalid_tag_and_unsigned_values() {
	for state in ['"NotGenerated"', '"Generating"', '{"NotGenerated":null}', '{"Generating":null}'] {
		saved := decode('{"version":"0.2.0","summary":"x","updated_at":"1970-01-01T00:00:00Z","messages":[],"detailed_summary_state":' + state + '}') or { panic(err) }
		assert saved.detailed_summary_state.kind in [.not_generated, .generating]
	}
	for message in ['{"id":-1,"role":"user"}', '{"id":1.0,"role":"user"}', '{"id":1,"role":"unknown"}',
		'{"id":1,"role":"user","segments":[{"type":"redacted_thinking","data":"x"}]}',
		'{"id":1,"role":"user","segments":null}'] {
		mut rejected := false
		decode('{"version":"0.2.0","summary":"x","updated_at":"1970-01-01T00:00:00Z","messages":[' + message + ']}') or { rejected = true }
		assert rejected
	}
}

fn test_serde_positional_record_forms_and_missing_trailing_defaults() {
	legacy := decode('["summary","1970-01-01T00:00:00Z",[[7,"user","hello"]]]') or { panic(err) }
	assert legacy.messages[0].segments[0].text == 'hello' && legacy.messages[0].id == 7
	current := decode('{"version":"0.2.0","summary":"s","updated_at":"1970-01-01T00:00:00Z","messages":[[9,"assistant",[],[["call","tool",null]],[["call",false,{"Text":"done"}]],"ctx",[[1,2,"icon","label"]],true]],"model":["p","m"],"cumulative_token_usage":[5],"detailed_summary_state":{"Generated":["detail"]}}') or { panic(err) }
	assert current.messages[0].tool_uses[0].name.str() == 'tool'
	assert current.messages[0].tool_results[0].output.len == 0 && current.messages[0].is_hidden
	assert current.messages[0].creases[0].end == 2 && current.model[0].provider == 'p'
	assert current.cumulative_token_usage.input_tokens == 5 && current.cumulative_token_usage.output_tokens == 0
	assert current.detailed_summary_state.text[0].str() == 'detail'
}
