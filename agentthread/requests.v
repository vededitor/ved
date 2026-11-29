// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

import json2

pub fn (self &Thread) build_request_messages(available_tools []string, cx &ThreadRuntime) []RequestMessage {
	mut messages := self.build_request_messages_until(available_tools, self.messages.len, cx)
	if pending := self.pending_message_value { messages << pending.to_request() }
	return messages.clone()
}

pub fn (self &Thread) build_request_messages_until(available_tools []string, end_ix int, cx &ThreadRuntime) []RequestMessage {
	// SystemPromptTemplate is a sibling template renderer. Its adapter receives
	// every dynamic input, and must supply the rendered system prompt for this
	// request through the snapshot. An absent renderer is a visible failure.
	prompt := cx.prompt_dependencies.render(SystemPromptInput{
		project_context: cx.project.context.clone()
		available_tools: available_tools
		model_name:      if model := self.model() {
			?string(model.name.clone())
		} else {
			?string(none)
		}
		date:            cx.local_date.clone()
		user_agents_md:  cx.user_agents_md
		sandboxing:      cx.project.sandbox_enabled
		is_linux:        cx.is_linux
		is_windows:      cx.is_windows
		shell:           cx.shell.clone()
		templates_id:    self.templates
	}) or { panic('failed to build system prompt: ${err}') }
	mut messages := [RequestMessage{ role: .system, content: [RequestContent{ kind: .text, text: prompt }] }]
	self.extend_request_history_until(mut messages, min(end_ix, self.messages.len))
	if messages.len > 0 { messages[messages.len - 1].cache = true }
	return messages.clone()
}

pub fn (self &Thread) extend_request_history_until(mut request_messages []RequestMessage, end_ix int) {
	extend_request_history_until(self.messages, mut request_messages, end_ix)
}

pub fn (self &Thread) build_completion_request(intent CompletionIntent, cx &ThreadRuntime) !CompletionRequest {
	model := self.model() or { return error(NoModelConfiguredError{}.str()) }
	tools := if turn := self.running_turn_snapshot() {
		build_request_tools(turn.tools, cx)
	} else {
		[]RequestTool{}
	}
	available := tools.map(it.name.clone())
	return CompletionRequest{
		thread_id:        self.thread_id.clone()
		prompt_id:        self.prompt_id.value.clone()
		intent:           if self.is_subagent() && intent == .user_prompt {
			.subagent
		} else {
			intent
		}
		messages:         self.build_request_messages(available, cx)
		tools:            tools
		temperature:      temperature_for_model(model, cx)
		thinking_enabled: self.thinking_enabled_value || !model.supports_disabling_thinking_at_effort(self.thinking_effort_value)
		thinking_effort:  self.thinking_effort_value
		speed:            valid_speed(self.speed_value, &model)
	}
}

pub fn (self &Thread) auto_compaction_enabled(cx &ThreadRuntime) bool {
	capacity := self.input_token_capacity() or { return false }
	return cx.settings.auto_compact && capacity >= min_compaction_context_window
}

pub fn (self &Thread) compaction_message_target_ix(cx &ThreadRuntime) ?int {
	if !self.auto_compaction_enabled(cx) { return none }
	capacity := self.input_token_capacity() or { return none }
	usage := self.context_usage or { return none }
	active := saturating_add(total_input_tokens(usage), usage.output_tokens)
	threshold := auto_compact_threshold_token_count(cx.settings.auto_compact_threshold, capacity)
	if active < threshold { return none }
	ix := if self.messages.len > 0 && self.messages.last().kind == .user {
		self.messages.len - 1
	} else {
		self.messages.len
	}
	if ix == 0 { return none }
	return ix
}

pub fn (self &Thread) forced_compaction_target_ix() ?int {
	return self.forced_compaction_target_ix_before(self.messages.len)
}

pub fn (self &Thread) forced_compaction_target_ix_before(end_index int) ?int {
	mut end := min(end_index, self.messages.len)
	for end > 0 && self.messages[end - 1].kind == .user && self.messages[end - 1].user.content.len == 0 {
		end--
	}
	if end == 0 || self.messages[end - 1].kind == .compaction { return none }
	return end
}

pub fn (self &Thread) compaction_model(cx &ThreadRuntime) ?LanguageModel {
	if model := cx.compaction_model { return model.clone() }
	return self.model()
}

pub fn (self &Thread) build_compaction_request(insertion_ix int, model &LanguageModel, cx &ThreadRuntime) CompletionRequest {
	same_model := if selected := self.model() {
		selected.provider == model.provider && selected.id == model.id
	} else {
		false
	}
	preserves := same_model && model.compaction_strategy == 'preserve_request_prefix'
	tools := if preserves && model.supports_tools && model.supports_tool_choice_none {
		self.enabled_tools(cx)
	} else {
		[]ToolSpec{}
	}
	request_tools := build_request_tools(tools, cx)
	mut request := CompletionRequest{
		thread_id:        self.thread_id.clone()
		prompt_id:        self.prompt_id.value.clone()
		intent:           .thread_context_summarization
		messages:         self.build_request_messages_until(tools.map(it.name.clone()), insertion_ix, cx)
		tools:            request_tools.clone()
		tool_choice:      if request_tools.len > 0 {
			'none'
		} else {
			''
		}
		temperature:      temperature_for_model(model, cx)
		thinking_enabled: preserves && (self.thinking_enabled_value || !model.supports_disabling_thinking)
		thinking_effort:  if preserves {
			self.thinking_effort_value
		} else {
			?string(none)
		}
		speed:            if preserves {
			valid_speed(self.speed_value, model)
		} else {
			?string(none)
		}
	}
	request.messages << RequestMessage{ role: .user, content: [RequestContent{ kind: .text, text: cx.compaction_prompt.clone() }] }
	return request
}

pub fn (self &Thread) build_compaction_telemetry(trigger string, compaction_model &LanguageModel, cx &ThreadRuntime) ?CompactionTelemetry {
	model := self.model() or { return none }
	capacity := self.input_token_capacity() or { return none }
	tokens := if usage := self.latest_request_token_usage() {
		?u64(saturating_add(total_input_tokens(usage), usage.output_tokens))
	} else {
		?u64(none)
	}
	return CompactionTelemetry{ trigger: trigger, thread_id: self.thread_id.clone(), parent_thread_id: self.parent_thread_id(), prompt_id: self.prompt_id.value.clone(), model: model.telemetry_id.clone(), compaction_model: compaction_model.telemetry_id.clone(), thinking_effort: self.thinking_effort_value, max_tokens: model.max_tokens, tokens_before: tokens, auto_compact_enabled: cx.settings.auto_compact, auto_compact_threshold: cx.settings.auto_compact_threshold.str(), threshold_tokens: auto_compact_threshold_token_count(cx.settings.auto_compact_threshold, capacity) }
}

pub fn (telemetry &CompactionTelemetry) emit(status string, failure ?string, tokens_after ?u64, mut cx ThreadRuntime) {
	cx.effect(HostEffect{ kind: .compaction_telemetry, thread_id: telemetry.thread_id.clone(), target: status, text: failure or { '' }, json: json2.encode(CompactionTelemetryEvent{ snapshot: telemetry.clone(), error: failure, tokens_after: tokens_after }) })
}

pub struct CompactionTelemetryEvent implements IClone {
pub:
	snapshot     CompactionTelemetry
	error        ?string
	tokens_after ?u64
}

pub fn (mut self Thread) emit_compaction_telemetry_outcome(status string, failure ?string, mut cx ThreadRuntime) {
	if telemetry := self.pending_compaction_telemetry {
		self.pending_compaction_telemetry = none
		telemetry.emit(status, failure, none, mut cx)
	}
}

pub fn (mut self Thread) handle_completion_error(failure &CompletionError, attempt u8, cx &ThreadRuntime) !RetryStatus {
	model := self.model() or { return error(failure.message) }
	if model.provider == 'zed.dev' && cx.plan == none { return error(failure.message) }
	strategy := retry_strategy_for(failure) or { return error(failure.message) }
	delay := strategy.delay_after(failure, attempt) or { return error(failure.message) }
	return RetryStatus{ last_error: failure.message.clone(), attempt: int(attempt), max_attempts: int(strategy.max_attempts()), started_at: cx.now_ms, duration_ms: u64(f64(delay) * cx.retry_jitter_factor) }
}

pub struct SystemPromptInput implements IClone {
pub:
	project_context string
	available_tools []string
	model_name      ?string
	date            string
	user_agents_md  ?string
	sandboxing      bool
	is_linux        bool
	is_windows      bool
	shell           string
	templates_id    u64
}

pub interface PromptDependencies {
	render(input SystemPromptInput) !string
}

pub struct MissingPromptDependencies {}

pub fn (_ MissingPromptDependencies) render(input SystemPromptInput) !string {
	return error('missing SystemPromptTemplate renderer')
}

pub struct RenderedPromptDependencies implements IClone {
pub:
	rendered string
}

pub fn (adapter &RenderedPromptDependencies) render(input SystemPromptInput) !string {
	return adapter.rendered.clone()
}

pub fn (model &LanguageModel) supports_disabling_thinking_at_effort(effort ?string) bool {
	if value := effort {
		if enabled := model.disabling_thinking_by_effort[value] { return enabled }
	}
	return model.supports_disabling_thinking
}

pub fn temperature_for_model(model &LanguageModel, cx &ThreadRuntime) ?f32 {
	for value in cx.settings.temperature_overrides {
		if value.provider == model.provider && value.model == model.id { return value.temperature }
	}
	return model.default_temperature
}
