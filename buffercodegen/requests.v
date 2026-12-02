// SPDX-License-Identifier: GPL-3.0-or-later
module buffercodegen

fn build_request(host &Host, state &AlternativeState, model &Model, user_prompt &string, tools bool) !Request {
	if tools { return build_request_tools(host, state, model, user_prompt) }
	prompt := transformation_prompt(host, state, user_prompt, false)!
	core := host.core.get()
	settings := core.api.settings(core.id, model)
	return Request{
		thread_id:       state.session_id.clone()
		has_temperature: settings.has_temperature
		temperature:     settings.temperature
		messages:        [RequestMessage{ role: .user, content: [prompt] }]
	}
}

fn build_request_tools(host &Host, state &AlternativeState, model &Model, user_prompt &string) !Request {
	prompt := transformation_prompt(host, state, user_prompt, true)!
	core := host.core.get()
	settings := core.api.settings(core.id, model)
	rewrite_name := rewrite_section_tool_name
	failure_name := failure_message_tool_name
	rewrite_schema := core.api.tool_schema(core.id, &rewrite_name)!
	failure_schema := core.api.tool_schema(core.id, &failure_name)!
	return Request{
		thread_id:       state.session_id.clone()
		has_temperature: settings.has_temperature
		temperature:     settings.temperature
		tool_choice_any: model.supports_any_tool_choice
		messages:        [
			RequestMessage{ role: .system, content: [prompt] },
			RequestMessage{ role: .user, content: [user_prompt.clone()] },
		]
		tools:           [
			RequestTool{
				name:        rewrite_section_tool_name
				description: 'Replaces text in <rewrite_this></rewrite_this> tags with your replacement_text.'
				schema:      rewrite_schema
			},
			RequestTool{
				name:        failure_message_tool_name
				description: "Use this tool to provide a message to the user when you're unable to complete a task."
				schema:      failure_schema
			},
		]
	}
}

fn transformation_prompt(host &Host, state &AlternativeState, user_prompt &string, tools bool) !string {
	current := snapshot(host, &state.buffer)!
	core := host.core.get()
	language := core.api.language_at(core.id, current.lease.id(), state.range.start)!
	language_name := if language.plain_text { Text{} } else { language.name.clone() }
	start := core.api.point_to_buffer(core.id, current.lease.id(), state.range.start) or {
		return error('invalid transformation range')
	}
	end := core.api.point_to_buffer(core.id, current.lease.id(), state.range.end) or {
		return error('invalid transformation range')
	}
	if start.buffer_id != end.buffer_id { return error('invalid transformation range') }
	return core.api.prompt(core.id, state.builder.id(), tools, user_prompt, &language_name,
		start.buffer_id, OffsetRange{ start: start.offset, end: end.offset }) or {
		return error('generating content prompt: ${err.msg()}')
	}
}

fn resolve_context(host &Host, mut generation Generation) !bool {
	core := host.core.get()
	context := if generation.context.id() == 0 {
		ContextPoll{ kind: .done }
	} else {
		core.api.poll_context(core.id, generation.context.id())!
	}
	if context.kind == .pending { return false }
	// LoadedContext adds its content before the user prompt in the same message.
	index := generation.request.messages.len - 1
	if index < 0 { return error('request has no user message') }
	old := generation.request.messages[index].clone()
	mut content := context.content.clone()
	for value in old.content { content << value.clone() }
	generation.request.messages[index] = RequestMessage{
		role:              old.role
		content:           content
		cache:             old.cache
		reasoning_details: old.reasoning_details.clone()
	}
	id := core.api.open_stream(core.id, &generation.model, &generation.request, generation.use_tools)!
	generation.stream << resource(host.clone(), .stream, id)
	generation.phase = if generation.use_tools {
		GenerationPhase.preamble
	} else {
		GenerationPhase.text
	}
	if !generation.use_tools { read_metadata(host, mut generation)! }
	return true
}

fn read_metadata(host &Host, mut generation Generation) ! {
	if generation.stream.len == 0 { return }
	core := host.core.get()
	metadata := core.api.stream_metadata(core.id, generation.stream[0].id())!
	generation.message_id = metadata.message_id.clone()
	generation.usage = metadata.usage
	generation.has_usage = metadata.has_usage
}
