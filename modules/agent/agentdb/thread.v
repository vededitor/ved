// SPDX-License-Identifier: GPL-3.0-or-later
module agentdb

import json2
import modules.llm.languagemodelcore as modelcore
import sync.arc

fn clone_messages(messages &[]arc.Arc[DbMessage]) []arc.Arc[DbMessage] {
	mut result := []arc.Arc[DbMessage]{cap: messages.len}
	for index in 0 .. messages.len { result << (*messages)[index].clone() }
	return result
}

pub fn shared_thread_from_db(saved &DbThread) SharedThread {
	return SharedThread{ title: saved.title.clone(), messages: clone_messages(&saved.messages), updated_at: saved.updated_at, model: if model := saved.model {
		model.clone()
	} else {
		none
	}, version: shared_thread_version.to_owned() }
}

pub fn (saved &SharedThread) clone() SharedThread {
	return SharedThread{ title: saved.title.clone(), messages: clone_messages(&saved.messages), updated_at: saved.updated_at, model: if model := saved.model {
		model.clone()
	} else {
		none
	}, version: saved.version.clone() }
}

pub fn (saved SharedThread) to_db_thread() DbThread {
	title := modelcore.shared_string('🔗 ${saved.title.str()}')
	result := DbThread{ title: title, messages: clone_messages(&saved.messages), updated_at: saved.updated_at, model: shared_model(&saved) }
	drop_owned(saved)
	return result
}

pub fn (saved &SharedThread) to_bytes(mut host Host) ![]u8 {
	json := host.encode_shared_thread(saved)!
	return host.compress(json, 3)!
}

pub fn shared_thread_from_bytes(data &[]u8, mut host Host) !SharedThread {
	mut decompressed := CodecBytes{ data: host.decompress(data)! }
	defer { decompressed.drop() }
	return host.decode_shared_thread(&decompressed.data)!
}

pub fn (saved &DbThread) to_markdown(mut host Host) string {
	return host.messages_to_markdown(&saved.messages)
}

pub fn thread_from_json(data &[]u8, mut host Host) !DbThread {
	text := host.utf8_string(data)!
	value := json2.decode[json2.Any](text, strict: true)!
	if value is map[string]json2.Any {
		if version := value['version'] {
			if version is string {
				if version == db_thread_version { return host.decode_db_thread(data)! }
			}
		}
	}
	legacy := host.decode_legacy_thread(data)!
	return upgrade_from_agent_1(legacy, mut host)!
}

fn legacy_result_output(result &LegacyToolResult) ?JsonValue {
	if output := result.output { return output.clone() }
	return none
}

fn insert_tool_result(mut results []ToolResult, result ToolResult) {
	for index in 0 .. results.len {
		if results[index].tool_use_id == result.tool_use_id {
			results[index] = result
			return
		}
	}
	results << result
}

fn legacy_generated_summary(saved &LegacyThread) []modelcore.SharedString {
	mut result := []modelcore.SharedString{}
	if saved.summary_state == .generated && saved.detailed_summary.len > 0 {
		result << saved.detailed_summary[0].clone()
	}
	return result
}

fn clone_snapshots(snapshots &[]arc.Arc[ProjectSnapshot]) []arc.Arc[ProjectSnapshot] {
	mut result := []arc.Arc[ProjectSnapshot]{cap: snapshots.len}
	for index in 0 .. snapshots.len { result << (*snapshots)[index].clone() }
	return result
}

fn legacy_model(saved &LegacyThread) ?JsonValue {
	if model := saved.model { return model.clone() }
	return none
}

fn legacy_profile(saved &LegacyThread) ?string {
	if profile := saved.profile { return profile.clone() }
	return none
}

fn shared_model(saved &SharedThread) ?JsonValue {
	if model := saved.model { return model.clone() }
	return none
}

pub fn upgrade_from_agent_1(saved LegacyThread, mut host Host) !DbThread {
	mut messages := []arc.Arc[DbMessage]{}
	mut request_usage := map[string]TokenUsage{}
	mut last_user_id := ''.to_owned()
	mut has_last_user := false
	for index in 0 .. saved.messages.len {
		msg := &saved.messages[index]
		if msg.role == .system {
			// Skip system messages as they're not supported in the new format
			continue
		}
		mut content := []MessageContent{}
		if msg.role == .user {
			// Convert segments to content
			for segment_index in 0 .. msg.segments.len {
				segment := &msg.segments[segment_index]
				match segment.kind {
					.text { content << MessageContent{ kind: .text, text: segment.text.clone() } }
					.thinking {
						// User messages don't have thinking segments, but handle gracefully
						content << MessageContent{ kind: .text, text: segment.text.clone() }
					}
					.redacted_thinking {
						// User messages don't have redacted thinking, skip.
					}
				}
			}
			// If no content was added, add context as text if available
			if content.len == 0 && msg.context.len > 0 {
				content << MessageContent{ kind: .text, text: msg.context.clone() }
			}
			// MessageId from old format can't be meaningfully converted, so generate a new one
			id := host.new_user_message_id()
			last_user_id = id.clone()
			has_last_user = true
			messages << arc.new(DbMessage{ role: .user, user_id: id, content: content })
			continue
		}
		// Convert segments to content
		for segment_index in 0 .. msg.segments.len {
			segment := &msg.segments[segment_index]
			match segment.kind {
				.text { content << MessageContent{ kind: .text, text: segment.text.clone() } }
				.thinking {
					content << MessageContent{ kind: .thinking, text: segment.text.clone(), signature: if signature := segment.signature {
						signature.clone()
					} else {
						none
					} }
				}
				.redacted_thinking {
					content << MessageContent{ kind: .redacted_thinking, data: segment.data.clone() }
				}
			}
		}
		// Convert tool uses
		mut tool_names := map[string]string{}
		for tool_index in 0 .. msg.tool_uses.len {
			tool := &msg.tool_uses[tool_index]
			tool_names[tool.id] = tool.name.clone()
			content << MessageContent{ kind: .tool_use, tool_id: tool.id.clone(), tool_name: tool.name.clone(), raw_input: tool.input.to_json(), input: tool.input.clone(), is_input_complete: true }
		}
		// Convert tool results
		mut results := []ToolResult{}
		for result_index in 0 .. msg.tool_results.len {
			result := &msg.tool_results[result_index]
			name := if result.tool_use_id in tool_names {
				tool_names[result.tool_use_id].clone()
			} else {
				'unknown'.to_owned()
			}
			tool_names.delete(result.tool_use_id)
			insert_tool_result(mut results, ToolResult{ tool_use_id: result.tool_use_id.clone(), tool_name: name, is_error: result.is_error, content: [result.content.clone()], output: legacy_result_output(result) })
		}
		if has_last_user && index < saved.request_token_usage.len {
			request_usage[last_user_id.clone()] = saved.request_token_usage[index]
		}
		messages << arc.new(DbMessage{ role: .assistant, content: content, tool_results: results })
	}
	return DbThread{ title: saved.summary.clone(), messages: messages, updated_at: saved.updated_at, detailed_summary: legacy_generated_summary(&saved), initial_project_snapshot: clone_snapshots(&saved.initial_project_snapshot), cumulative_token_usage: saved.cumulative_token_usage, request_token_usage: request_usage, model: legacy_model(&saved), profile: legacy_profile(&saved) }
}

pub fn data_type_from_string(value &string) !DataType {
	return match *value {
		'json' { DataType.json }
		'zstd' { DataType.zstd }
		else { return error('Unknown data type: ${*value}') }
	}
}

pub fn (kind DataType) bind(statement &Statement, start_index int, mut host Host) !int {
	value := if kind == .json { 'json' } else { 'zstd' }
	return host.bind_text(statement, start_index, &value)!
}

pub fn data_type_column(statement &Statement, start_index int, mut host Host) !(DataType, int) {
	value, next := host.column_text(statement, start_index)!
	return data_type_from_string(&value)!, next
}
