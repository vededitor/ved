// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/agent/src/tools.rs at 1ee5d079.
module agenttools

import modules.llm.toolschema

// Every built-in tool name, in the source macro's declared order.
pub const all_tool_names = ['apply_code_action', 'ask_user', 'copy_path',
	'create_directory', 'create_thread', 'delete_path', 'diagnostics', 'edit_file',
	'fetch', 'find_path', 'find_references', 'get_code_actions', 'go_to_definition',
	'grep', 'list_agents_and_models', 'list_directory', 'move_path', 'read_file',
	'rename', 'skill', 'spawn_agent', 'terminal', 'web_search', 'write_file']

// Deserialize a value that may have been provided as a JSON-encoded string
// instead of the structured value. Some models occasionally stringify nested
// arguments, so we accept either form.
pub fn deserialize_maybe_stringified[T](input &string, decode fn (&toolschema.Value) !T) !T {
	raw := toolschema.parse(input) or { return error('invalid JSON: ${err.msg()}') }
	value := decode(&raw) or {
		if raw.kind != .string_value { return to_custom_error(err.msg()) }
		nested := toolschema.parse(&raw.text) or { return to_custom_error(err.msg()) }
		return decode(&nested) or { return to_custom_error(err.msg()) }
	}
	return value
}

pub fn to_custom_error(message string) IError { return error(message) }

pub fn str_eq(a &string, b &string) bool {
	if a.len != b.len { return false }
	for i in 0 .. a.len { if (*a)[i] != (*b)[i] { return false } }
	return true
}

pub fn validate_tool_names() ! {
	for i in 0 .. all_tool_names.len {
		for j in i + 1 .. all_tool_names.len {
			if str_eq(&all_tool_names[i], &all_tool_names[j]) {
				return error('Duplicate tool name in tools! macro')
			}
		}
	}
}

pub struct ToolDefinition {
pub:
	description string
	input_schema toolschema.Value
	supports_input_streaming bool
}
pub struct LanguageModelRequestTool {
pub:
	name string
	description string
	input_schema toolschema.Value
	supports_input_streaming bool
	input_kind string = 'function'
}

// Implementations of each AgentTool live in sibling files. These are typed
// contracts for their static metadata and provider/restricted-mode policies.
pub interface ToolHost {
	supports_provider(name &string, provider &string) bool
	allow_in_restricted_mode(name &string) bool
	definition(name &string) !ToolDefinition
}
pub struct MissingToolHost {}
pub fn (_ &MissingToolHost) supports_provider(_ &string, _ &string) bool {
	panic('AgentTool provider policy adapter is not connected')
}
pub fn (_ &MissingToolHost) allow_in_restricted_mode(_ &string) bool {
	panic('AgentTool restricted-mode policy adapter is not connected')
}
pub fn (_ &MissingToolHost) definition(_ &string) !ToolDefinition {
	return error('AgentTool schema and description adapter is not connected')
}

pub fn tool_supports_provider(name &string, provider &string, host &ToolHost) bool {
	for tool_name in all_tool_names {
		if *name == tool_name { return host.supports_provider(&tool_name, provider) }
	}
	return false
}

pub fn tool_allowed_in_restricted_mode(name &string, host &ToolHost) bool {
	for tool_name in all_tool_names {
		if *name == tool_name { return host.allow_in_restricted_mode(&tool_name) }
	}
	return true
}

pub fn language_model_tool(name &string, host &ToolHost) !LanguageModelRequestTool {
	definition := host.definition(name)!
	mut schema := definition.input_schema.clone()
	toolschema.normalize_tool_schema(mut schema)
	return LanguageModelRequestTool{
		name: name.clone()
		description: definition.description.clone()
		input_schema: schema
		supports_input_streaming: definition.supports_input_streaming
	}
}

pub fn built_in_tools(host &ToolHost) ![]LanguageModelRequestTool {
	validate_tool_names()!
	mut result := []LanguageModelRequestTool{cap: all_tool_names.len}
	for name in all_tool_names { result << language_model_tool(&name, host)! }
	return result
}

pub struct FeatureFlags {
pub:
	rename_tool bool
	lsp_tools bool
	create_thread_tool bool
}

// The UI2 agent-profile host supplies the same flag snapshot to this function
// and Thread::enabled_tools, preventing an offered-but-disabled tool.
pub fn tool_feature_flag_enabled(tool_name &string, flags &FeatureFlags) bool {
	return match *tool_name {
		'rename' { flags.rename_tool }
		'find_references', 'get_code_actions', 'apply_code_action', 'go_to_definition' { flags.lsp_tools }
		'create_thread' { flags.create_thread_tool }
		else { true }
	}
}
