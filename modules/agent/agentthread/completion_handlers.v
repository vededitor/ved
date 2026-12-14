// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

import modules.agent.acp.acpv1
import json2

pub fn (mut self Thread) pending_message() AgentMessage {
	if pending := self.pending_message_snapshot() { return pending }
	self.pending_message_value = AgentMessage{}
	return AgentMessage{}
}

pub fn (mut self Thread) flush_pending_message(mut cx ThreadRuntime) {
	mut message := self.pending_message_value or { return }
	self.pending_message_value = none
	if message.content.len == 0 {
		self.notify(mut cx)
		return
	}
	for content in message.content {
		if content.kind != .tool_use { continue }
		if _ := message.result_for(content.tool_use.id) { continue }
		message.set_result(ToolResult{ tool_use_id: content.tool_use.id.clone(), tool_name: content.tool_use.name.clone(), is_error: true, content: [ToolResultPart{ kind: .text, text: tool_canceled_message }] })
	}
	self.messages << Message{ kind: .agent, agent: message }
	self.updated_at = cx.now_ms
	self.clear_summary(mut cx)
	self.notify(mut cx)
}

pub fn (mut self Thread) handle_text_event(text string, stream ThreadEventStream, mut cx ThreadRuntime) {
	stream.send_text(text.clone(), mut cx)
	mut message := self.pending_message()
	if message.content.len > 0 && message.content.last().kind == .text {
		message.content[message.content.len - 1].text += text
	} else {
		message.content << AgentMessageContent{ kind: .text, text: text }
	}
	self.pending_message_value = message
}

pub fn (mut self Thread) handle_thinking_event(text string, signature ?string, stream ThreadEventStream, mut cx ThreadRuntime) {
	stream.send_thinking(text.clone(), mut cx)
	mut message := self.pending_message()
	if message.content.len > 0 && message.content.last().kind == .thinking {
		ix := message.content.len - 1
		message.content[ix].text += text
		if sig := signature { message.content[ix].signature = sig.clone() }
	} else {
		message.content << AgentMessageContent{ kind: .thinking, text: text, signature: signature }
	}
	self.pending_message_value = message
}

pub fn (mut self Thread) handle_redacted_thinking_event(data string) {
	mut message := self.pending_message()
	message.content << AgentMessageContent{ kind: .redacted_thinking, text: data }
	self.pending_message_value = message
}

pub fn (mut self Thread) handle_completion_event(event &CompletionEvent, stream ThreadEventStream, mut cx ThreadRuntime) !ToolEventResult {
	match event.kind {
		.start_message {
			self.flush_pending_message(mut cx)
			self.pending_message_value = AgentMessage{}
		}
		.text { self.handle_text_event(event.text.clone(), stream, mut cx) }
		.thinking {
			self.handle_thinking_event(event.text.clone(), event.signature, stream, mut cx)
		}
		.redacted_thinking { self.handle_redacted_thinking_event(event.text.clone()) }
		.reasoning_details {
			details := acpv1.decode_protocol(event.json.clone())!
			mut keep := true
			if details is []json2.Any { keep = details.len > 0 }
			if keep {
				mut message := self.pending_message()
				message.reasoning_details = event.json.clone()
				self.pending_message_value = message
			}
		}
		.tool_use {
			return ToolEventResult{ task_id: self.handle_tool_use_event(event.tool_use.clone(), stream, mut cx) }
		}
		.tool_use_json_parse_error {
			return ToolEventResult{ task_id: self.handle_tool_use_json_parse_error_event(event.tool_use.clone(), event.text.clone(), stream, mut cx) }
		}
		.usage_update {
			cx.effect(HostEffect{ kind: .completion_telemetry, target: 'usage_updated', thread_id: self.thread_id.clone(), prompt_id: self.prompt_id.value.clone(), json: json2.encode(event.usage) })
			if telemetry := self.pending_compaction_telemetry {
				self.pending_compaction_telemetry = none
				telemetry.emit('succeeded', none, total_input_tokens(event.usage), mut cx)
			}
			self.update_token_usage(event.usage, mut cx)
		}
		.stop {
			if event.stop_reason == .refusal { return error('refusal') }
			if event.stop_reason == .max_tokens { return error('max tokens') }
		}
		.started, .queued, .compaction, .input_transformations {}
	}
	return ToolEventResult{}
}

pub fn (mut self Thread) send_or_update_tool_use(use &ToolUse, title string, kind string, owning_message_ix int, stream ThreadEventStream, mut cx ThreadRuntime) {
	call_id := scoped_tool_call_id(owning_message_ix, use.id)
	mut message := self.pending_message()
	mut found := false
	mut ix := message.content.len
	for ix > 0 {
		ix--
		if message.content[ix].kind == .tool_use && message.content[ix].tool_use.id == use.id {
			message.content[ix].tool_use = use.clone()
			found = true
			break
		}
	}
	if !found {
		stream.send_tool_call(call_id, use.name.clone(), title, kind, use.display_json(), mut cx)
		message.content << AgentMessageContent{ kind: .tool_use, tool_use: use.clone() }
	} else {
		stream.update_tool_call_fields(call_id, ToolCallUpdate{ title: title, kind: kind, raw_input: use.display_json() }, mut cx)
	}
	self.pending_message_value = message
}

fn (mut self Thread) ready_tool_error(use &ToolUse, message_ix int, failure string, stream ThreadEventStream, mut cx ThreadRuntime) u64 {
	id := cx.allocate_id()
	self.tool_operations << ToolOperation{ id: id, prompt_id: self.prompt_id.value.clone(), user_message_id: self.last_user_message_id(), generation: self.generation, stream: stream, owning_message_ix: message_ix, tool_use_id: use.id.clone(), tool_name: use.name.clone(), ready: true, completion_sequence: id, result: ToolResult{ tool_use_id: use.id.clone(), tool_name: use.name.clone(), is_error: true, content: [ToolResultPart{ kind: .text, text: failure }] } }
	return id
}

pub fn (mut self Thread) handle_tool_use_event(use ToolUse, stream ThreadEventStream, mut cx ThreadRuntime) ?u64 {
	self.notify(mut cx)
	message_ix := self.messages.len
	selected := self.tool(use.name.clone())
	mut title := use.name.clone()
	mut kind := 'other'
	if tool := selected {
		if input := use.into_json() {
			title = ErasedTool{ spec: tool.clone() }.initial_title(input, &cx) or {
				cx.errors << err.msg()
				use.name.clone()
			}
		}
		kind = tool.kind.clone()
	}
	self.send_or_update_tool_use(&use, title, kind, message_ix, stream, mut cx)
	tool := self.tool(use.name.clone()) or { return self.ready_tool_error(&use, message_ix, 'No tool named ${use.name} exists', stream, mut cx) }
	input := use.into_json() or { return self.ready_tool_error(&use, message_ix, err.msg(), stream, mut cx) }
	if !use.is_input_complete {
		if !tool.supports_input_streaming { return none }
		mut turn := self.running_turn_snapshot() or { return none }
		if sender_id := turn.streaming_tool_inputs[use.id] {
			ToolInputSender{ id: sender_id }.send_partial(input, mut cx)
			return none
		}
		sender, receiver := tool_input_channel(mut cx)
		sender.send_partial(input, mut cx)
		turn.streaming_tool_inputs[use.id] = sender.id
		self.running_turn = turn
		return self.run_tool(tool, receiver, use.id.clone(), use.name.clone(), message_ix, stream, mut cx)
	}
	mut turn := self.running_turn_snapshot() or { return none }
	if sender_id := turn.streaming_tool_inputs[use.id] {
		turn.streaming_tool_inputs.delete(use.id)
		self.running_turn = turn
		ToolInputSender{ id: sender_id }.send_full(input, mut cx)
		ToolInputSender{ id: sender_id }.close(mut cx)
		return none
	}
	receiver := tool_input_ready(input, mut cx)
	return self.run_tool(tool, receiver, use.id.clone(), use.name.clone(), message_ix, stream, mut cx)
}

pub fn (mut self Thread) handle_tool_use_json_parse_error_event(original ToolUse, parse_error string, stream ThreadEventStream, mut cx ThreadRuntime) ?u64 {
	use := ToolUse{
		id:                original.id.clone()
		name:              original.name.clone()
		input_json:        '{}'
		raw_input:         if original.raw_input != '' {
			original.raw_input.clone()
		} else {
			original.input_json.clone()
		}
		is_input_complete: true
	}
	message_ix := self.messages.len
	self.send_or_update_tool_use(&use, use.name.clone(), 'other', message_ix, stream, mut cx)
	tool := self.tool(use.name.clone()) or { return self.ready_tool_error(&use, message_ix, 'No tool named ${use.name} exists', stream, mut cx) }
	failure := 'Error parsing input JSON: ${parse_error}'
	if tool.supports_input_streaming {
		mut turn := self.running_turn_snapshot() or { return none }
		if sender_id := turn.streaming_tool_inputs[use.id] {
			turn.streaming_tool_inputs.delete(use.id)
			self.running_turn = turn
			ToolInputSender{ id: sender_id }.send_invalid_json(failure, mut cx)
			ToolInputSender{ id: sender_id }.close(mut cx)
			return none
		}
	}
	receiver := tool_input_invalid_json(failure, mut cx)
	return self.run_tool(tool, receiver, use.id.clone(), use.name.clone(), message_ix, stream, mut cx)
}

pub fn (mut self Thread) run_tool(tool ToolSpec, input ToolInput, tool_use_id string, tool_name string, owning_message_ix int, stream ThreadEventStream, mut cx ThreadRuntime) u64 {
	if cx.project.restricted && !tool.allow_in_restricted_mode {
		return self.ready_tool_error(&ToolUse{ id: tool_use_id, name: tool_name }, owning_message_ix, 'workspace has become restricted', stream, mut cx)
	}
	call_id := scoped_tool_call_id(owning_message_ix, tool_use_id)
	permission := new_tool_call_event_stream(mut cx.permissions, PermissionStreamConfig{ tool_use_id: tool_use_id.clone(), tool_call_id: call_id.clone(), event_stream_id: stream.id, filesystem_available: true, grants_id: self.sandbox_grants_id, weak_thread_id: self.thread_id.clone() }) or { panic(err) }
	stream.update_tool_call_fields(call_id.clone(), ToolCallUpdate{ status: .in_progress }, mut cx)
	supports_images := if model := self.model() { model.supports_images } else { false }
	id := cx.effect(HostEffect{ kind: .run_tool, thread_id: self.thread_id.clone(), prompt_id: self.prompt_id.value.clone(), generation: self.generation, stream_id: stream.id, tool: tool.clone(), tool_use: ToolUse{ id: tool_use_id.clone(), name: tool_name.clone() }, tool_call_id: call_id, input_channel: input.id, input_type: tool.name.clone(), permission_stream_id: permission.id, owning_message_ix: owning_message_ix, user_message_id: self.last_user_message_id() })
	self.tool_operations << ToolOperation{ id: id, prompt_id: self.prompt_id.value.clone(), user_message_id: self.last_user_message_id(), generation: self.generation, stream: stream, permission_stream_id: permission.id, owning_message_ix: owning_message_ix, tool_use_id: tool_use_id, tool_name: tool_name, input_channel: input.id, supports_images: supports_images }
	return id
}

pub fn (mut self Thread) complete_tool(task_id u64, output AgentToolOutput, failed bool, mut cx ThreadRuntime) ! {
	mut index := -1
	for ix, op in self.tool_operations {
		if op.id == task_id {
			index = ix
			break
		}
	}
	if index < 0 { return error('unknown tool task') }
	mut op := self.tool_operations[index].clone()
	if op.ready { return error('tool task already completed') }
	mut result_output := output.clone()
	mut is_error := failed
	if problem := output.serialization_error {
		cx.errors << problem.clone()
		result_output.raw_output = 'null'
	}
	if !failed && !op.supports_images {
		contains_image := result_output.llm_output.any(it.kind == .image)
		if contains_image {
			if result_output.llm_output.any(it.kind != .image) {
				for mut part in result_output.llm_output {
					if part.kind == .image {
						part = ToolResultPart{ kind: .text, text: "[Tool responded with an image, but this model doesn't support images]" }
					}
				}
			} else {
				result_output = agent_tool_output_from_error("Attempted to read an image, but this model doesn't support it.")
				is_error = true
			}
		}
	}
	op.result = ToolResult{ tool_use_id: op.tool_use_id.clone(), tool_name: op.tool_name.clone(), is_error: is_error, content: result_output.llm_output.clone(), output_json: result_output.raw_output.clone() }
	op.ready = true
	op.completion_sequence = cx.allocate_id()
	self.tool_operations[index] = op.clone()
	if !cx.thread_alive(self.thread_id, op.generation) { return }
	if mut turn := self.running_turn_snapshot() {
		if turn.prompt_id == op.prompt_id && !turn.stream_finished && is_error {
			if sender_id := turn.streaming_tool_inputs[op.tool_use_id] {
				if !ToolInputSender{ id: sender_id }.has_received_final(&cx) {
					turn.stream_finished = true
					cx.effect(HostEffect{ kind: .cancel_stream, thread_id: self.thread_id.clone(), stream_id: turn.stream_effect_id, target: 'streaming tool failed' })
					self.running_turn = turn
				}
			}
		}
	}
	self.drive_ready_tool_results(mut cx)!
	self.run_turn_internal(mut cx)!
}

pub fn (mut self Thread) process_tool_result(stream ThreadEventStream, prompt_id string, user_message_id ?string, owning_message_ix int, result ToolResult, mut cx ThreadRuntime) {
	stream.update_tool_call_fields(scoped_tool_call_id(owning_message_ix, result.tool_use_id), ToolCallUpdate{
		status:     if result.is_error {
			.failed
		} else {
			.completed
		}
		raw_output: result.output_json
	}, mut cx)
	if self.prompt_id.value == prompt_id {
		mut message := self.pending_message()
		message.set_result(result)
		self.pending_message_value = message
		return
	}
	user_id := user_message_id or { return }
	mut owning_user := ''
	mut ix := min(owning_message_ix, self.messages.len)
	for ix > 0 {
		ix--
		if self.messages[ix].kind == .user {
			owning_user = self.messages[ix].user.id.clone()
			break
		}
	}
	if owning_user != user_id || owning_message_ix >= self.messages.len { return }
	frozen := self.messages[owning_message_ix].clone()
	if frozen.kind != .agent { return }
	if !frozen.agent.content.any(it.kind == .tool_use && it.tool_use.id == result.tool_use_id) {
		return
	}
	mut agent := frozen.agent.clone()
	agent.set_result(result)
	self.messages[owning_message_ix] = Message{ kind: .agent, agent: agent }
	self.retained_history_revision++
	self.clear_summary(mut cx)
	self.notify(mut cx)
}

pub fn (self &Thread) pending_message_snapshot() ?AgentMessage {
	if message := self.pending_message_value { return message.clone() }
	return none
}
