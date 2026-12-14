// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

import modules.agent.acp.acpv1
import json2

// Tool implementations, JSON-schema derivation/normalization, and typed serde
// conversion live in sibling crates. The host supplies these explicit calls.
pub interface ToolDependencies {
	initial_title(tool ToolSpec, input_json string) !string
	normalize_schema(schema_json string) !string
	deserialize_input(type_name string, input_json string) !string
	deserialize_output(type_name string, output_json string) !string
	replay_tool(tool ToolSpec, input_json string, output_json string) ![]PermissionToolCallUpdate
	server_id_snake_case(value string) !string
}

pub struct MissingToolDependencies {}

pub fn (_ MissingToolDependencies) initial_title(tool ToolSpec, input_json string) !string {
	return error('missing ${tool.name} initial_title adapter')
}

pub fn (_ MissingToolDependencies) normalize_schema(schema_json string) !string {
	return error('missing normalize_tool_schema adapter')
}

pub fn (_ MissingToolDependencies) deserialize_input(type_name string, input_json string) !string {
	return error('missing ${type_name} input deserializer')
}

pub fn (_ MissingToolDependencies) deserialize_output(type_name string, output_json string) !string {
	return error('missing ${type_name} output deserializer')
}

pub fn (_ MissingToolDependencies) replay_tool(tool ToolSpec, input_json string, output_json string) ![]PermissionToolCallUpdate {
	return error('missing ${tool.name} replay adapter')
}

pub fn (_ MissingToolDependencies) server_id_snake_case(value string) !string {
	return error('missing heck::ToSnakeCase adapter for ${value}')
}

pub struct JsonToolDependencies {}

pub fn (_ JsonToolDependencies) initial_title(tool ToolSpec, input_json string) !string {
	return if tool.initial_title == '' { tool.name.clone() } else { tool.initial_title.clone() }
}

pub fn (_ JsonToolDependencies) normalize_schema(schema_json string) !string {
	_ = acpv1.decode_protocol(schema_json.clone())!
	return schema_json
}

pub fn (_ JsonToolDependencies) deserialize_input(type_name string, input_json string) !string {
	_ = acpv1.decode_protocol(input_json.clone())!
	return input_json
}

pub fn (_ JsonToolDependencies) deserialize_output(type_name string, output_json string) !string {
	_ = acpv1.decode_protocol(output_json.clone())!
	return output_json
}

pub fn (_ JsonToolDependencies) replay_tool(tool ToolSpec, input_json string, output_json string) ![]PermissionToolCallUpdate {
	return []PermissionToolCallUpdate{}
}

pub fn (_ JsonToolDependencies) server_id_snake_case(value string) !string {
	for ch in value.runes() {
		if ch > 127 {
			return error('raw-JSON fixture requires a Unicode heck::ToSnakeCase adapter')
		}
	}
	return snake_case(value)
}

pub struct ToolInput implements Owned {
pub:
	id        u64
	type_name string = 'json'
}

pub struct ToolInputSender implements Owned {
pub:
	id u64
}

pub struct ToolInputRead implements IClone {
pub:
	ready   bool
	payload ToolInputPayload
	failure ?string
}

pub fn tool_input_channel(mut cx ThreadRuntime) (ToolInputSender, ToolInput) {
	id := cx.allocate_id()
	cx.input_channels[id] = ToolInputChannel{}
	return ToolInputSender{ id: id }, ToolInput{ id: id }
}

fn (cx &ThreadRuntime) input_snapshot(id u64) ?ToolInputChannel {
	if channel := cx.input_channels[id] { return channel.clone() }
	return none
}

pub fn tool_input_ready(value string, mut cx ThreadRuntime) ToolInput {
	sender, input := tool_input_channel(mut cx)
	sender.send_full(value, mut cx)
	sender.close(mut cx)
	return input
}

pub fn tool_input_invalid_json(failure string, mut cx ThreadRuntime) ToolInput {
	sender, input := tool_input_channel(mut cx)
	sender.send_invalid_json(failure, mut cx)
	sender.close(mut cx)
	return input
}

pub fn (input &ToolInput) next(mut cx ThreadRuntime) ToolInputRead {
	mut channel := cx.input_snapshot(input.id) or { return ToolInputRead{ ready: true, failure: 'tool input was not fully received' } }
	if channel.queue.len == 0 {
		if channel.closed {
			return ToolInputRead{ ready: true, failure: 'tool input was not fully received' }
		}
		return ToolInputRead{}
	}
	payload := channel.queue[0].clone()
	channel.queue.delete(0)
	cx.input_channels[input.id] = channel
	if payload.is_final && !payload.invalid_json {
		decoded := cx.tool_dependencies.deserialize_input(input.type_name.clone(), payload.json.clone()) or { return ToolInputRead{ ready: true, failure: err.msg() } }
		return ToolInputRead{ ready: true, payload: ToolInputPayload{ is_final: true, json: decoded } }
	}
	return ToolInputRead{ ready: true, payload: payload }
}

pub fn (input &ToolInput) recv(mut cx ThreadRuntime) ToolInputRead {
	for {
		result := input.next(mut cx)
		if !result.ready || result.failure != none { return result }
		if result.payload.invalid_json {
			return ToolInputRead{ ready: true, failure: result.payload.json.clone() }
		}
		if result.payload.is_final { return result }
	}
	return ToolInputRead{}
}

pub fn (input ToolInput) cast(type_name string) ToolInput {
	return ToolInput{ id: input.id, type_name: type_name }
}

pub fn (sender &ToolInputSender) has_received_final(cx &ThreadRuntime) bool {
	if channel := cx.input_snapshot(sender.id) { return channel.has_received_final }
	return false
}

fn (sender &ToolInputSender) send(payload ToolInputPayload, mut cx ThreadRuntime) {
	mut channel := cx.input_snapshot(sender.id) or { return }
	if channel.closed { return }
	if payload.is_final || payload.invalid_json { channel.has_received_final = true }
	channel.queue << payload
	cx.input_channels[sender.id] = channel
}

pub fn (sender &ToolInputSender) send_partial(payload string, mut cx ThreadRuntime) {
	sender.send(ToolInputPayload{ json: payload }, mut cx)
}

pub fn (sender &ToolInputSender) send_full(payload string, mut cx ThreadRuntime) {
	sender.send(ToolInputPayload{ json: payload, is_final: true }, mut cx)
}

pub fn (sender &ToolInputSender) send_invalid_json(failure string, mut cx ThreadRuntime) {
	sender.send(ToolInputPayload{ json: failure, is_final: true, invalid_json: true }, mut cx)
}

pub fn (sender &ToolInputSender) close(mut cx ThreadRuntime) {
	mut channel := cx.input_snapshot(sender.id) or { return }
	channel.closed = true
	cx.input_channels[sender.id] = channel
}

pub struct AgentToolOutput implements IClone {
pub mut:
	llm_output          []ToolResultPart
	raw_output          string = 'null'
	serialization_error ?string
}

pub fn agent_tool_output_from_error(failure string) AgentToolOutput {
	return AgentToolOutput{
		llm_output: [ToolResultPart{ kind: .text, text: failure.clone() }]
		raw_output: json2.encode([{
			'Text': failure
		}])
	}
}

pub interface AgentTool {
	description() string
	kind() string
	initial_title(input_json string, cx &ThreadRuntime) !string
	input_schema(cx &ThreadRuntime) !string
	supports_input_streaming() bool
	supports_provider(provider string) bool
	allow_in_restricted_mode() bool
	run(input ToolInput, stream ToolCallEventStream, mut cx ThreadRuntime) u64
	replay(input string, output string, stream ToolCallEventStream, mut cx ThreadRuntime) !
	erase() ErasedTool
}

pub interface AnyAgentTool {
	name() string
	description() string
	kind() string
	initial_title(input_json string, cx &ThreadRuntime) !string
	input_schema(cx &ThreadRuntime) !string
	supports_input_streaming() bool
	supports_provider(provider string) bool
	allow_in_restricted_mode() bool
	run(input ToolInput, stream ToolCallEventStream, mut cx ThreadRuntime) u64
	replay(input string, output string, stream ToolCallEventStream, mut cx ThreadRuntime) !
}

pub struct AgentToolDefaults implements IClone {
pub:
	schema string = '{}'
}

pub fn (tool &AgentToolDefaults) description() string {
	value := acpv1.decode_protocol(tool.schema.clone()) or { return '' }
	if value is map[string]json2.Any {
		if text := value['description'] {
			if text is string { return text.clone() }
		}
	}
	return ''
}

pub fn (tool &AgentToolDefaults) input_schema() string { return tool.schema.clone() }

pub fn (_ AgentToolDefaults) supports_input_streaming() bool { return false }

pub fn (_ AgentToolDefaults) supports_provider(provider string) bool { return true }

pub fn (_ AgentToolDefaults) allow_in_restricted_mode() bool { return true }

pub fn (_ AgentToolDefaults) replay(input string, output string, stream ToolCallEventStream, mut cx ThreadRuntime) ! {}

pub fn (tool &AgentToolDefaults) erase(spec ToolSpec) ErasedTool { return ErasedTool{ spec: spec } }

pub struct ErasedTool implements IClone {
pub:
	spec ToolSpec
}

pub fn (tool &ErasedTool) name() string { return tool.spec.name.clone() }

pub fn (tool &ErasedTool) description() string { return tool.spec.description.clone() }

pub fn (tool &ErasedTool) kind() string { return tool.spec.kind.clone() }

pub fn (tool &ErasedTool) supports_input_streaming() bool {
	return tool.spec.supports_input_streaming
}

pub fn (tool &ErasedTool) supports_provider(provider string) bool {
	return tool.spec.supported_providers.len == 0 || provider in tool.spec.supported_providers
}

pub fn (tool &ErasedTool) allow_in_restricted_mode() bool {
	return tool.spec.allow_in_restricted_mode
}

pub fn (tool &ErasedTool) initial_title(input_json string, cx &ThreadRuntime) !string {
	// The typed deserializer reports invalid input to the sibling title callback
	// as the untouched original JSON, matching Result<Input, Value> erasure.
	parsed := cx.tool_dependencies.deserialize_input(tool.spec.name.clone(), input_json.clone()) or { input_json.clone() }
	return cx.tool_dependencies.initial_title(tool.spec.clone(), parsed)
}

pub fn (tool &ErasedTool) input_schema(cx &ThreadRuntime) !string {
	return cx.tool_dependencies.normalize_schema(tool.spec.input_schema.clone())
}

pub fn (tool &ErasedTool) run(input ToolInput, stream ToolCallEventStream, mut cx ThreadRuntime) u64 {
	return cx.effect(HostEffect{ kind: .run_tool, tool: tool.spec.clone(), input_channel: input.id, input_type: tool.spec.name.clone(), permission_stream_id: stream.id })
}

pub fn (tool &ErasedTool) replay(input string, output string, stream ToolCallEventStream, mut cx ThreadRuntime) ! {
	decoded_input := cx.tool_dependencies.deserialize_input(tool.spec.name.clone(), input)!
	decoded_output := cx.tool_dependencies.deserialize_output(tool.spec.name.clone(), output)!
	updates := cx.tool_dependencies.replay_tool(tool.spec.clone(), decoded_input, decoded_output)!
	for update in updates {
		stream.update_fields(mut cx.permissions, fn [update] (_ PermissionToolCallUpdate) PermissionToolCallUpdate {
			return update.clone()
		})!
	}
}

pub fn (tool &ErasedTool) erase() ErasedTool { return tool.clone() }

pub fn (mut self Thread) add_tool(tool ToolSpec) {
	for existing in self.tools {
		assert existing.name != tool.name, 'Duplicate tool name: ${tool.name}'
	}
	self.tools << tool
	self.tools.sort(a.name < b.name)
}

pub fn (mut self Thread) add_default_tools(mut cx ThreadRuntime) ! {
	names := ['copy_path', 'create_directory', 'delete_path', 'edit_file', 'write_file', 'fetch',
		'find_path', 'grep', 'list_directory', 'move_path', 'read_file', 'terminal',
		'sandboxed_terminal', 'web_search', 'ask_user', 'diagnostics', 'find_references',
		'get_code_actions', 'apply_code_action', 'go_to_definition', 'rename']
	mut wanted := names.clone()
	if self.depth() < max_subagent_depth { wanted << 'spawn_agent' }
	wanted << ['create_thread', 'list_agents_and_models']
	for name in wanted {
		mut found := false
		for tool in cx.tools {
			if tool.name == name && tool.context_server == '' {
				self.add_tool(tool.clone())
				found = true
				break
			}
		}
		if !found { return error('missing ${name} constructor adapter') }
	}
	cx.effect(HostEffect{ kind: .notify, thread_id: self.thread_id.clone(), target: 'read_file_update_agent_location', text: (!self.is_subagent()).str() })
}

fn replace_tool(mut tools []ToolSpec, tool ToolSpec) {
	for ix, item in tools {
		if item.name == tool.name {
			tools[ix] = tool
			return
		}
	}
	tools << tool
}

fn snake_case(value string) string {
	chars := value.runes()
	mut out := ''
	for ix, ch in chars {
		if ch >= `A` && ch <= `Z` {
			previous_lower := ix > 0 && ((chars[ix - 1] >= `a` && chars[ix - 1] <= `z`) || (chars[ix - 1] >= `0` && chars[ix - 1] <= `9`))
			next_lower := ix > 0 && ix + 1 < chars.len && chars[ix + 1] >= `a` && chars[ix + 1] <= `z`
			if out != '' && !out.ends_with('_') && (previous_lower || next_lower) { out += '_' }
			out += (ch + 32).str()
		} else if (ch >= `a` && ch <= `z`) || (ch >= `0` && ch <= `9`) {
			out += ch.str()
		} else if out != '' && !out.ends_with('_') {
			out += '_'
		}
	}
	return out.trim('_')
}

pub fn (self &Thread) enabled_tools(cx &ThreadRuntime) []ToolSpec {
	model := self.model() or { return []ToolSpec{} }
	profile := cx.settings.profiles[self.profile_id] or { return []ToolSpec{} }
	mut tools := []ToolSpec{}
	for source in self.tools {
		if cx.project.restricted && !source.allow_in_restricted_mode { continue }
		terminal := source.name in ['terminal', 'sandboxed_terminal']
		profile_name := if terminal { 'terminal' } else { source.name.clone() }
		if source.supported_providers.len > 0 && model.provider !in source.supported_providers {
			continue
		}
		if !profile.tools[profile_name] { continue }
		if terminal && ((source.name == 'sandboxed_terminal') != cx.project.sandbox_enabled) {
			continue
		}
		name := if terminal { 'terminal' } else { provider_compatible_tool_name(source.name) }
		if name in cx.settings.disabled_tools { continue }
		if name == 'create_thread' && !cx.create_thread_feature { continue }
		if name == 'rename' && !cx.rename_tool_feature { continue }
		if name in ['find_references', 'get_code_actions', 'apply_code_action', 'go_to_definition'] && !cx.lsp_tool_feature {
			continue
		}
		mut tool := source.clone()
		tool.registered_name = source.name.clone()
		tool.name = name
		replace_tool(mut tools, tool)
	}
	mut server_tools := []ToolSpec{}
	mut seen := map[string]bool{}
	mut duplicates := map[string]bool{}
	for tool in tools { seen[tool.name] = true }
	for source in cx.tools {
		if source.context_server == '' { continue }
		enabled := profile.context_servers[source.context_server] or { []string{} }
		if !profile.enable_all_context_servers && source.name !in enabled { continue }
		name := provider_compatible_tool_name(source.name)
		if seen[name] { duplicates[name] = true }
		seen[name] = true
		mut tool := source.clone()
		tool.registered_name = source.name.clone()
		tool.name = name
		server_tools << tool
	}
	for source in server_tools {
		mut tool := source.clone()
		if duplicates[source.name] {
			available := max(0, max_tool_name_length - source.name.len)
			if available >= 2 {
				server_name := cx.tool_dependencies.server_id_snake_case(source.context_server.clone()) or { panic(err) }
				prefix := provider_compatible_tool_name(server_name)
				tool.name = prefix[..min(prefix.len, available - 1)] + '_' + source.name
			}
		}
		replace_tool(mut tools, tool)
	}
	tools.sort(a.name < b.name)
	return tools.clone()
}

pub fn (mut self Thread) refresh_turn_tools(cx &ThreadRuntime) {
	tools := self.enabled_tools(cx)
	if mut turn := self.running_turn_snapshot() {
		turn.tools = tools
		self.running_turn = turn
	}
}

pub fn (self &Thread) tool(name string) ?ToolSpec {
	if turn := self.running_turn_snapshot() {
		for tool in turn.tools { if tool.name == name { return tool.clone() } }
	}
	return none
}

pub fn build_request_tools(tools []ToolSpec, cx &ThreadRuntime) []RequestTool {
	mut requests := []RequestTool{}
	for tool in tools {
		mut description := tool.description.clone()
		mut schema := ErasedTool{ spec: tool.clone() }.input_schema(cx) or { panic(err) }
		if !cx.sandbox_feature {
			if tool.name == 'fetch' {
				description = 'Fetches a URL and returns the content as Markdown.'
			} else if tool.name == 'create_directory' {
				description = 'Creates a new directory at the specified path within the project. Returns confirmation that the directory was created.\n\nThis tool creates a directory and all necessary parent directories. It should be used whenever you need to create new directories within the project.\nThe only supported path outside the project is `~/.agents/skills` or a descendant, for global agent skills.'
				schema = remove_schema_reason(schema)
			}
		}
		requests << RequestTool{ name: tool.name.clone(), description: description, input_schema: schema, supports_input_streaming: tool.supports_input_streaming }
	}
	return requests
}

fn remove_schema_reason(raw string) string {
	value := acpv1.decode_protocol(raw.clone()) or { return raw }
	if value is map[string]json2.Any {
		mut object := map[string]json2.Any{}
		for key, item in value {
			if key == 'properties' && item is map[string]json2.Any {
				mut props := map[string]json2.Any{}
				for prop, data in item {
					if prop != 'reason' { props[prop.clone()] = acpv1.clone_protocol(&data) }
				}
				object[key.clone()] = props
			} else {
				object[key.clone()] = acpv1.clone_protocol(&item)
			}
		}
		return json2.encode(object)
	}
	return raw
}
