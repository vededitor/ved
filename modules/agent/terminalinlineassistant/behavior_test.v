// vtest vflags: -ownership
module terminalinlineassistant

import sync.arc

struct FakeHost {
mut:
	ids              u64
	global_owners    []TerminalInlineAssistant
	blocks           map[u64][]TerminalBlock
	editors          []arc.Arc[PromptEditor]
	requests         []RequestTask
	logs             []string
	events           []TelemetryEvent
	anthropic_events []AnthropicEvent
	toasts           []string
	clears           int
	focuses          int
	selected         int
	stops            int
	undos            int
	completed        int
	model_enabled    bool = true
	pending_error    ?string
	cancelled        arc.Atomic[int] = arc.new_atomic(0)
}

fn (mut h FakeHost) set_global(assistant TerminalInlineAssistant) { h.global_owners = [assistant] }

fn (mut h FakeHost) new_session_id() string {
	h.ids++
	return 'session-${h.ids}'
}

fn (mut h FakeHost) new_codegen(terminal arc.Arc[NativeTerminal], session_id string) arc.Arc[TerminalCodegen] {
	h.ids++
	return arc.new(TerminalCodegen{ id: h.ids, terminal: terminal, session_id: session_id })
}

fn (mut h FakeHost) new_prompt_editor(config PromptEditorConfig) arc.Arc[PromptEditor] {
	editor := arc.new(PromptEditor{ config: config })
	h.editors << editor.clone()
	return editor
}

fn (mut h FakeHost) set_block(terminal &arc.Arc[TerminalView], block TerminalBlock) {
	h.blocks[terminal.get().id] = [block]
}

fn (mut h FakeHost) clear_block(terminal &arc.Arc[TerminalView]) {
	h.blocks.delete(terminal.get().id)
	h.clears++
}

fn (mut h FakeHost) focus_terminal(terminal &arc.Arc[TerminalView]) { h.focuses++ }

fn (mut h FakeHost) focus_and_select_all(editor &arc.Arc[PromptEditor]) { h.selected++ }

fn (mut h FakeHost) prompt(editor &arc.Arc[PromptEditor]) string {
	return editor.get().config.buffer.get().text.clone()
}

fn (mut h FakeHost) clear_terminal_input(terminal &arc.Arc[TerminalView]) ! {
	h.logs << 'clear_input'
}

fn (mut h FakeHost) start_codegen(codegen &arc.Arc[TerminalCodegen], request RequestTask) {
	h.requests << request
}

fn (mut h FakeHost) stop_codegen(codegen &arc.Arc[TerminalCodegen]) { h.stops++ }

fn (mut h FakeHost) undo_codegen(codegen &arc.Arc[TerminalCodegen]) { h.undos++ }

fn (mut h FakeHost) complete_codegen(codegen &arc.Arc[TerminalCodegen]) { h.completed++ }

fn (mut h FakeHost) active_model() ?arc.Arc[Model] {
	if !h.model_enabled { return none }
	return arc.new(Model{ telemetry_id: 'model', provider_id: 'provider' })
}

fn (mut h FakeHost) shell() ?string { return '/bin/sh'.to_owned() }

fn (mut h FakeHost) terminal_context(terminal &arc.Arc[TerminalView], lines int) !TerminalContext {
	assert lines == 50
	return TerminalContext{ latest_output: ['previous output'], working_directory: '/work' }
}

fn (mut h FakeHost) generate_prompt(builder &arc.Arc[PromptBuilder], user_prompt &string, shell ?string, working_directory ?string, latest_output &[]string) !string {
	return user_prompt.clone() + ' generated'
}

fn (mut h FakeHost) temperature(model &arc.Arc[Model]) ?f32 { return f32(0.25) }

fn (mut h FakeHost) mention_set(editor &arc.Arc[PromptEditor]) MentionSet {
	return MentionSet{ items: ['file'] }
}

fn (mut h FakeHost) load_context(mentions MentionSet) ContextLoadTask {
	return ContextLoadTask{ mentions: mentions }
}

fn (mut h FakeHost) await_context(task ContextLoadTask) ?[]RequestContent {
	assert task.mentions.items == ['file']
	return [RequestContent{ kind: .text, text: 'attached context' }]
}

fn (mut h FakeHost) codegen_snapshot(codegen &arc.Arc[TerminalCodegen]) CodegenSnapshot {
	issue := if value := h.pending_error { ?string(value.clone()) } else { ?string(none) }
	return CodegenSnapshot{ session_id: codegen.get().session_id.clone(), message_id: 'message', error_message: issue }
}

fn (mut h FakeHost) zed_telemetry(event &TelemetryEvent) { h.events << event.clone() }

fn (mut h FakeHost) anthropic_telemetry(model &arc.Arc[Model], event AnthropicEvent) {
	h.anthropic_events << event
}

fn (mut h FakeHost) subscribe_prompt(editor &arc.Arc[PromptEditor], assist_id u64) Subscription {
	return subscription(assist_id, h.cancelled.clone())
}

fn (mut h FakeHost) subscribe_codegen(codegen &arc.Arc[TerminalCodegen], assist_id u64) Subscription {
	return subscription(assist_id, h.cancelled.clone())
}

fn (mut h FakeHost) show_error_toast(workspace &arc.Arc[Workspace], assist_id u64, message string) {
	h.toasts << '${assist_id}: ${message}'
}

fn (mut h FakeHost) log_error(message string) { h.logs << message }

fn subscription(id u64, counter arc.Atomic[int]) Subscription {
	return Subscription{
		id:     id
		cancel: fn [counter] (value u64) {
			_ = value
			counter.add(1)
		}
	}
}

fn test_assist_request_construction_and_confirm_lifecycle() {
	mut host := FakeHost{}
	mut assistant := new_assistant(arc.new(Fs{}), arc.new(PromptBuilder{}))
	terminal := arc.new(TerminalView{ id: 1 })
	workspace := arc.new(Workspace{})
	project := arc.new(Project{})
	id := assistant.assist(&terminal, workspace.downgrade(), project.downgrade(), arc.new(ThreadStore{}), 'list files', mut host)
	assert id == 0 && assistant.assist_count() == 1 && host.selected == 1
	assert host.blocks[1][0].height == 4
	assistant.start_assist(id, mut host)
	assert assistant.prompt_history == ['list files']
	assert host.logs[0] == 'clear_input'
	request := run_request(host.requests.pop(), mut host)
	assert request.intent or { '' } == 'terminal_inline_assist'
	assert request.messages[0].content[0].text == 'attached context'
	assert request.messages[0].content[1].text == 'list files generated'
	assert request.messages[0].role == 'user' && !request.messages[0].cache
	assert request.tools.len == 0 && request.stop.len == 0 && !request.thinking_allowed
	assert request.temperature or { f32(0) } == f32(0.25)
	assistant.insert_prompt_editor_into_terminal(id, 8, mut host)
	assert host.blocks[1][0].height == 8
	assistant.finish_assist(id, false, true, mut host)
	assert assistant.assist_count() == 0 && host.completed == 1 && host.undos == 0
	assert host.events[0].phase == 'accepted'
	assert host.anthropic_events[0].event == 'accept'
	assert host.cancelled.load() == 2
	assert host.editors[0].strong_count() == 1
	assert host.editors[0].get().config.buffer.strong_count() == 1
	assert host.editors[0].get().config.codegen.strong_count() == 1
	assert terminal.strong_count() == 1
	assistant.finish_assist(id, false, true, mut host)
	assert host.cancelled.load() == 2 && host.completed == 1
}

fn test_history_limit_dedup_stop_and_cancel() {
	mut host := FakeHost{}
	mut assistant := new_assistant(arc.new(Fs{}), arc.new(PromptBuilder{}))
	for index in 0 .. 20 { assistant.prompt_history << '${index}' }
	terminal := arc.new(TerminalView{ id: 2 })
	workspace := arc.new(Workspace{})
	project := arc.new(Project{})
	id := assistant.assist(&terminal, workspace.downgrade(), project.downgrade(), arc.new(ThreadStore{}), '20', mut host)
	assistant.start_assist(id, mut host)
	assistant.start_assist(id, mut host)
	assert assistant.prompt_history.len == 20 && assistant.prompt_history[0] == '1' && assistant.prompt_history.last() == '20'
	stop := PromptEditorEvent{ kind: .stop }
	assistant.handle_prompt_editor_event(host.editors[0].clone(), &stop, mut host)
	assert host.stops == 1
	cancel := PromptEditorEvent{ kind: .cancel }
	assistant.handle_prompt_editor_event(host.editors[0].clone(), &cancel, mut host)
	assert host.undos == 1 && host.completed == 0
	assert host.events[0].phase == 'rejected'
	assert host.cancelled.load() == 2
}

fn test_dismissed_codegen_error_toast_and_missing_model() {
	mut host := FakeHost{}
	mut assistant := new_assistant(arc.new(Fs{}), arc.new(PromptBuilder{}))
	terminal := arc.new(TerminalView{ id: 3 })
	workspace := arc.new(Workspace{})
	project := arc.new(Project{})
	id := assistant.assist(&terminal, workspace.downgrade(), project.downgrade(), arc.new(ThreadStore{}), 'run', mut host)
	assert assistant.dismiss_assist(id, mut host)
	assert !assistant.dismiss_assist(id, mut host)
	host.pending_error = 'model failed'
	assistant.handle_codegen_finished(id, mut host)
	assert assistant.assist_count() == 0
	assert host.toasts == ['0: Terminal inline assistant error: model failed']
	assert host.completed == 0 && host.undos == 0
	host.model_enabled = false
	assistant.request_for_inline_assist(999, mut host) or {
		assert err.msg() == 'No inline assistant model'
		return
	}
	assert false
}

fn pending_assistant_scope(mut host FakeHost) {
	mut assistant := new_assistant(arc.new(Fs{}), arc.new(PromptBuilder{}))
	terminal := arc.new(TerminalView{ id: 4 })
	workspace := arc.new(Workspace{})
	project := arc.new(Project{})
	assistant.assist(&terminal, workspace.downgrade(), project.downgrade(), arc.new(ThreadStore{}), none, mut host)
	assert host.cancelled.load() == 0
}

fn test_dropping_assistant_cancels_active_subscriptions() {
	mut host := FakeHost{}
	pending_assistant_scope(mut host)
	assert host.cancelled.load() == 2
}

fn test_removing_one_assist_preserves_other_subscriptions_and_ids() {
	mut host := FakeHost{}
	mut assistant := new_assistant(arc.new(Fs{}), arc.new(PromptBuilder{}))
	terminal := arc.new(TerminalView{ id: 5 })
	workspace := arc.new(Workspace{})
	project := arc.new(Project{})
	first := assistant.assist(&terminal, workspace.downgrade(), project.downgrade(), arc.new(ThreadStore{}), 'first', mut host)
	second := assistant.assist(&terminal, workspace.downgrade(), project.downgrade(), arc.new(ThreadStore{}), 'second', mut host)
	assert first == 0 && second == 1
	assistant.finish_assist(first, false, false, mut host)
	assert assistant.assist_count() == 1 && host.cancelled.load() == 2
	assistant.start_assist(second, mut host)
	assert assistant.prompt_history == ['second']
	assistant.finish_assist(second, false, false, mut host)
	assert assistant.assist_count() == 0 && host.cancelled.load() == 4
}
