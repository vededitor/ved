// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub fn is_canceled_tool_result(result &ToolResult) bool {
	return result.is_error && result.content.len == 1 && result.content[0].kind == .text && result.content[0].text == tool_canceled_message
}

pub fn tool_result_content_for_replay(result &ToolResult) ?[]ToolResultPart {
	has_image := result.content.any(it.kind == .image)
	if !has_image && result.output_json != none { return none }
	mut content := []ToolResultPart{}
	for part in result.content {
		if part.kind == .image {
			mut image_part := part.clone()
			image_part.image.mime_type = 'image/png'
			content << image_part
		} else if part.text != '' {
			content << part.clone()
		}
	}
	if content.len == 0 { return none }
	return content
}

pub fn (mut self Thread) replay(mut cx ThreadRuntime) ThreadEventStream {
	stream := new_thread_event_stream(mut cx)
	for message_ix, message in self.messages {
		match message.kind {
			.user { stream.send_user_message(&message.user, mut cx) }
			.agent {
				for content in message.agent.content {
					match content.kind {
						.text { stream.send_text(content.text.clone(), mut cx) }
						.thinking { stream.send_thinking(content.text.clone(), mut cx) }
						.tool_use {
							self.replay_tool_call(&content.tool_use, message.agent.result_for(content.tool_use.id), message_ix, stream, mut cx)
						}
						else {}
					}
				}
			}
			.compaction {
				id := 'replay-compaction-${message_ix}'
				stream.send_context_compaction(id.clone(), .completed, mut cx)
				if message.compaction.kind == .summary {
					stream.send_context_compaction_update(id, message.compaction.summary.clone(), mut cx)
				}
			}
			.resume {}
		}
	}
	return stream
}

pub fn (self &Thread) replay_tool_call(use &ToolUse, tool_result ?ToolResult, message_ix int, stream ThreadEventStream, mut cx ThreadRuntime) {
	mut output := ?string(none)
	mut replay_content := ?[]ToolResultPart(none)
	mut status := ToolStatus.failed
	if result := tool_result {
		if is_canceled_tool_result(&result) { return }
		output = result.output_json
		replay_content = tool_result_content_for_replay(&result)
		status = if result.is_error { .failed } else { .completed }
	}
	call_id := scoped_tool_call_id(message_ix, use.id)
	mut selected := ?ToolSpec(none)
	for tool in self.tools {
		if tool.name == use.name {
			selected = tool.clone()
			break
		}
	}
	if selected == none {
		for tool in cx.tools {
			if tool.context_server != '' && tool.name == use.name {
				selected = tool.clone()
				break
			}
		}
	}
	tool := selected or {
		stream.send_tool_call(call_id.clone(), use.name.clone(), use.name.clone(), 'other', use.display_json(), mut cx)
		stream.update_tool_call_fields(call_id, ToolCallUpdate{ status: status, raw_output: output, content: replay_content or { []ToolResultPart{} } }, mut cx)
		return
	}
	input := use.into_json() or { return }
	title := ErasedTool{ spec: tool.clone() }.initial_title(input.clone(), &cx) or {
		cx.errors << err.msg()
		use.name.clone()
	}
	stream.send_tool_call(call_id.clone(), use.name.clone(), title, tool.kind.clone(), input.clone(), mut cx)
	if content := replay_content {
		stream.update_tool_call_fields(call_id.clone(), ToolCallUpdate{ content: content }, mut cx)
	}
	if raw := output {
		permission := new_tool_call_event_stream(mut cx.permissions, PermissionStreamConfig{ tool_use_id: use.id.clone(), tool_call_id: call_id.clone(), event_stream_id: stream.id, filesystem_available: true, grants_id: self.sandbox_grants_id, weak_thread_id: self.thread_id.clone() }) or { panic(err) }
		ErasedTool{ spec: tool }.replay(input, raw.clone(), permission, mut cx) or { cx.errors << err.msg() }
		cx.bridge_permission_events()
		stream.update_tool_call_fields(call_id, ToolCallUpdate{ status: status, raw_output: raw }, mut cx)
	} else {
		stream.update_tool_call_fields(call_id, ToolCallUpdate{ status: status }, mut cx)
	}
}
