// SPDX-License-Identifier: GPL-3.0-or-later
module agentlegacythread

import modules.llm.languagemodelcore as model
import modules.settings.settingsjson as json
import sync.arc

fn object(fields []string) string { return '{' + fields.join(',') + '}' }
fn json_array_text(items []string) string { return '[' + items.join(',') + ']' }
fn entry(key string, value string) string { return json.json_quote(&key) + ':' + value }
fn quote(value &string) string { return json.json_quote(value) }

fn encode_usage(usage TokenUsage) string {
	mut fields := []string{}
	if usage.input_tokens != 0 { fields << entry('input_tokens', usage.input_tokens.str()) }
	if usage.output_tokens != 0 { fields << entry('output_tokens', usage.output_tokens.str()) }
	if usage.cache_creation_input_tokens != 0 { fields << entry('cache_creation_input_tokens', usage.cache_creation_input_tokens.str()) }
	if usage.cache_read_input_tokens != 0 { fields << entry('cache_read_input_tokens', usage.cache_read_input_tokens.str()) }
	return object(fields)
}

fn encode_detailed(state &DetailedSummaryState) !string {
	match state.kind {
		.not_generated { return '"NotGenerated"' }
		.generating { return '"Generating"' }
		.generated {
			if state.text.len != 1 { return error('Generated summary requires one text payload') }
			return object([entry('Generated', object([entry('text', quote(state.text[0].borrow()))]))])
		}
	}
}

fn encode_snapshot(values &[]arc.Arc[ProjectSnapshot], codecs &Codecs) !string {
	if values.len == 0 { return 'null' }
	if values.len != 1 { return error('initial_project_snapshot must have at most one value') }
	encoded := codecs.encode_project_snapshot(values[0].get())!
	return encoded.to_json()
}

fn encode_profile(values &[]model.SharedString) !string {
	if values.len == 0 { return 'null' }
	if values.len != 1 { return error('profile must have at most one value') }
	return quote(values[0].borrow())
}

pub fn (saved &SerializedThread) to_json(codecs &Codecs) !string {
	date := codecs.encode_datetime(saved.updated_at)!
	mut messages := []string{}
	for message in saved.messages { messages << message.to_json(codecs)! }
	mut requests := []string{}
	for usage in saved.request_token_usage { requests << encode_usage(usage) }
	mut language_model := 'null'.clone()
	if saved.model.len > 1 { return error('model must have at most one value') }
	if saved.model.len == 1 {
		language_model = object([entry('provider', quote(&saved.model[0].provider)), entry('model', quote(&saved.model[0].model))])
	}
	return object([entry('version', quote(&saved.version)), entry('summary', quote(saved.summary.borrow())),
		entry('updated_at', quote(&date)), entry('messages', json_array_text(messages)),
		entry('initial_project_snapshot', encode_snapshot(&saved.initial_project_snapshot, codecs)!),
		entry('cumulative_token_usage', encode_usage(saved.cumulative_token_usage)),
		entry('request_token_usage', json_array_text(requests)), entry('detailed_summary_state', encode_detailed(&saved.detailed_summary_state)!),
		entry('model', language_model), entry('tool_use_limit_reached', saved.tool_use_limit_reached.str()),
		entry('profile', encode_profile(&saved.profile)! )])
}

pub fn (saved &SerializedThreadV0_1_0) to_json(codecs &Codecs) !string { return saved.saved.to_json(codecs)! }

pub fn (saved &LegacySerializedThread) to_json(codecs &Codecs) !string {
	date := codecs.encode_datetime(saved.updated_at)!
	mut messages := []string{}
	for message in saved.messages { messages << message.to_json(codecs)! }
	return object([entry('summary', quote(saved.summary.borrow())), entry('updated_at', quote(&date)),
		entry('messages', json_array_text(messages)), entry('initial_project_snapshot', encode_snapshot(&saved.initial_project_snapshot, codecs)!)])
}

pub fn (message &SerializedMessage) to_json(codecs &Codecs) !string {
	mut segments := []string{}
	for segment in message.segments { segments << segment.to_json() }
	mut creases := []string{}
	for crease in message.creases { creases << crease.to_json() }
	role_name := message.role.str()
	return object([entry('id', u64(message.id).str()), entry('role', quote(&role_name)),
		entry('segments', json_array_text(segments)), entry('tool_uses', encode_tool_uses(&message.tool_uses)),
		entry('tool_results', encode_tool_results(&message.tool_results, codecs)!), entry('context', quote(&message.context)),
		entry('creases', json_array_text(creases)), entry('is_hidden', message.is_hidden.str())])
}

pub fn (message &LegacySerializedMessage) to_json(codecs &Codecs) !string {
	role_name := message.role.str()
	return object([entry('id', u64(message.id).str()), entry('role', quote(&role_name)), entry('text', quote(&message.text)),
		entry('tool_uses', encode_tool_uses(&message.tool_uses)), entry('tool_results', encode_tool_results(&message.tool_results, codecs)!)])
}

pub fn (segment &SerializedMessageSegment) to_json() string {
	match segment.kind {
		.text { return object([entry('type', '"text"'), entry('text', quote(&segment.text))]) }
		.thinking {
			mut fields := [entry('type', '"thinking"'), entry('text', quote(&segment.text))]
			if signature := segment.signature { fields << entry('signature', quote(&signature)) }
			return object(fields)
		}
		.redacted_thinking { return object([entry('type', '"RedactedThinking"'), entry('data', quote(&segment.data))]) }
	}
}

pub fn (crease &SerializedCrease) to_json() string {
	return object([entry('start', crease.start.str()), entry('end', crease.end.str()),
		entry('icon_path', quote(crease.icon_path.borrow())), entry('label', quote(crease.label.borrow()))])
}

fn encode_tool_uses(tools &[]SerializedToolUse) string {
	mut items := []string{}
	for tool in tools {
		id := tool.id.str()
		items << object([entry('id', quote(&id)), entry('name', quote(tool.name.borrow())), entry('input', tool.input.to_json())])
	}
	return json_array_text(items)
}

fn encode_tool_results(results &[]SerializedToolResult, codecs &Codecs) !string {
	mut items := []string{}
	for result in results {
		id := result.tool_use_id.str()
		content := codecs.encode_tool_result_content(&result.content)!
		if result.output.len > 1 { return error('tool result output must have at most one value') }
		output := if result.output.len == 0 { 'null'.clone() } else { result.output[0].to_json() }
		items << object([entry('tool_use_id', quote(&id)), entry('is_error', result.is_error.str()),
			entry('content', content.to_json()), entry('output', output)])
	}
	return json_array_text(items)
}
