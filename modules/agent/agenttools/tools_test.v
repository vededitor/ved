// vtest vflags: -ownership
module agenttools

import modules.llm.toolschema

fn decode_name(value &toolschema.Value) !string {
	if value.kind != .object { return error('expected object') }
	name := value.property(&borrowed_test_input_1) or { return error('missing name') }
	if name.kind != .string_value { return error('expected string name') }
	return name.text.clone()
}

fn test_direct_and_stringified_deserialization_and_original_errors() {
	assert deserialize_maybe_stringified[string](&borrowed_test_input_2, decode_name) or { panic(err) } == 'direct'
	assert deserialize_maybe_stringified[string](&borrowed_test_input_3, decode_name) or { panic(err) } == 'nested'
	if _ := deserialize_maybe_stringified[string](&borrowed_test_input_4, decode_name) { assert false } else { assert err.msg() == 'expected object' }
	if _ := deserialize_maybe_stringified[string](&borrowed_test_input_5, decode_name) { assert false } else { assert err.msg().starts_with('invalid JSON:') }
}

struct Policies {}
fn (_ &Policies) supports_provider(_ &string, provider &string) bool { return *provider == 'supported' }
fn (_ &Policies) allow_in_restricted_mode(name &string) bool { return *name != 'fetch' && *name != 'terminal' }
fn (_ &Policies) definition(_ &string) !ToolDefinition {
	return ToolDefinition{description: 'description', input_schema: toolschema.parse(&borrowed_test_input_6)!, supports_input_streaming: true}
}

fn test_registry_order_schema_normalization_and_shared_feature_gate() {
	host := ToolHost(Policies{})
	validate_tool_names() or { panic(err) }
	tools := built_in_tools(&host) or { panic(err) }
	assert tools.len == 24
	for i, tool in tools {
		assert tool.name == all_tool_names[i]
		assert 'title' !in tool.input_schema.object
		assert tool.input_schema.object['properties'].kind == .object
	}
	assert !tool_supports_provider(&borrowed_test_input_7, &borrowed_test_input_8, &host)
	assert tool_supports_provider(&borrowed_test_input_9, &borrowed_test_input_8, &host)
	assert tool_allowed_in_restricted_mode(&borrowed_test_input_7, &host)
	assert !tool_allowed_in_restricted_mode(&borrowed_test_input_10, &host)
	assert !tool_feature_flag_enabled(&borrowed_test_input_11, &FeatureFlags{})
	assert tool_feature_flag_enabled(&borrowed_test_input_11, &FeatureFlags{rename_tool: true})
	assert tool_feature_flag_enabled(&borrowed_test_input_12, &FeatureFlags{})
	assert !tool_feature_flag_enabled(&get_code_actions_name, &FeatureFlags{})
}

const borrowed_test_input_1 = 'name'
const borrowed_test_input_2 = '{"name":"direct"}'
const borrowed_test_input_3 = '"{\\"name\\":\\"nested\\"}"'
const borrowed_test_input_4 = 'false'
const borrowed_test_input_5 = '{broken'
const borrowed_test_input_6 = '{"title":"remove","type":"object"}'
const borrowed_test_input_7 = 'unknown'
const borrowed_test_input_8 = 'supported'
const borrowed_test_input_9 = 'read_file'
const borrowed_test_input_10 = 'fetch'
const borrowed_test_input_11 = 'rename'
const borrowed_test_input_12 = 'grep'

const get_code_actions_name = 'get_code_actions'
