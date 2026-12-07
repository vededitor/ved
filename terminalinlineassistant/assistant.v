module terminalinlineassistant

import sync.arc

pub const default_context_lines = 50
pub const prompt_history_max_len = 20

// Typed external entities; Arc and Weak preserve GPUI handle ownership.
pub struct Fs {
pub:
	id u64
}

pub struct PromptBuilder {
pub:
	id u64
}

pub struct Workspace {
pub:
	id u64
}

pub struct Project {
pub:
	id u64
}

pub struct ThreadStore {
pub:
	id u64
}

pub struct NativeTerminal {
pub:
	id u64
}

pub struct TerminalView {
pub:
	id       u64
	terminal arc.Arc[NativeTerminal] = arc.new(NativeTerminal{})
}

pub struct PromptBuffer {
pub:
	text string
}

pub struct TerminalCodegen {
pub:
	id         u64
	terminal   arc.Arc[NativeTerminal]
	session_id string
}

pub struct PromptEditorConfig implements Owned {
pub:
	assist_id    u64
	history      []string
	buffer       arc.Arc[PromptBuffer]
	codegen      arc.Arc[TerminalCodegen]
	session_id   string
	fs           arc.Arc[Fs]
	thread_store arc.Arc[ThreadStore]
	project      arc.Weak[Project]
	workspace    arc.Weak[Workspace]
}

pub struct PromptEditor {
pub:
	config PromptEditorConfig
}

pub struct TerminalBlock implements Owned {
pub:
	height        u8
	prompt_editor arc.Arc[PromptEditor]
}

pub struct Subscription implements Drop {
pub:
	id     u64
	cancel fn (u64) = no_cancel
}

fn (mut subscription Subscription) drop() { subscription.cancel(subscription.id) }

fn no_cancel(id u64) { _ = id }

pub struct TerminalInlineAssist implements Owned {
	assist_id     u64
	terminal      arc.Weak[TerminalView]
	codegen       arc.Arc[TerminalCodegen]
	workspace     arc.Weak[Workspace]
	subscriptions []Subscription
mut:
	// A zero/one owner slot allows V array.pop to transfer an optional owner.
	prompt_editor []arc.Arc[PromptEditor]
}

pub struct AssistSnapshot implements Owned {
	terminal      arc.Weak[TerminalView]
	codegen       arc.Arc[TerminalCodegen]
	workspace     arc.Weak[Workspace]
	prompt_editor []arc.Arc[PromptEditor]
}

pub struct TerminalInlineAssistant implements Owned {
	fs             arc.Arc[Fs]
	prompt_builder arc.Arc[PromptBuilder]
pub mut:
	next_assist_id u64
	prompt_history []string
mut:
	// Owned assists are indexed by their stable id; extraction transfers owners
	// with pop rather than copying a value out of a V map projection.
	assists []TerminalInlineAssist
}

pub enum PromptEventKind {
	start
	stop
	confirm
	cancel
	resized
}

pub struct PromptEditorEvent implements Copy {
pub:
	kind            PromptEventKind
	execute         bool
	height_in_lines u8
}

pub struct Model {
pub:
	telemetry_id string
	provider_id  string
}

pub struct TerminalContext implements IClone {
pub:
	latest_output     []string
	working_directory ?string
}

pub struct MentionSet implements Owned {
pub:
	items []string
}

pub struct ContextLoadTask implements Owned {
pub:
	mentions MentionSet
}

pub enum ContentKind {
	text
	image
	resource
}

pub struct RequestContent implements IClone {
pub:
	kind ContentKind
	text string
}

pub struct RequestMessage implements Owned {
pub:
	role              string = 'user'
	cache             bool
	reasoning_details ?string
	content           []RequestContent
}

pub struct LanguageModelRequest implements Owned {
pub:
	thread_id         ?string
	prompt_cache_key  ?string
	prompt_id         ?string
	intent            ?string
	messages          []RequestMessage
	tools             []string
	tool_choice       ?string
	stop              []string
	temperature       ?f32
	thinking_allowed  bool
	thinking_effort   ?string
	speed             ?string
	compact_at_tokens ?u64
	max_output_tokens ?u64
}

pub struct RequestTask implements Owned {
pub:
	prompt       string
	session_id   string
	temperature  ?f32
	context_task ContextLoadTask
}

pub struct CodegenSnapshot implements IClone {
pub:
	session_id    string
	message_id    ?string
	error_message ?string
}

pub struct TelemetryEvent implements IClone {
pub:
	event_type     string
	kind           string = 'inline_terminal'
	phase          string
	model          string
	model_provider string
	message_id     ?string
	session_id     string
}

pub struct AnthropicEvent implements IClone {
pub:
	completion_type string = 'terminal'
	event           string
	language_name   ?string
	message_id      ?string
}

// Missing sibling/UI services have typed contracts; callers supply the actual
// scheduler, renderer, terminal, prompt loader, models and telemetry adapters.
pub interface UiHost {
mut:
	set_global(assistant TerminalInlineAssistant)
	new_session_id() string
	new_codegen(terminal arc.Arc[NativeTerminal], session_id string) arc.Arc[TerminalCodegen]
	new_prompt_editor(config PromptEditorConfig) arc.Arc[PromptEditor]
	set_block(terminal &arc.Arc[TerminalView], block TerminalBlock)
	clear_block(terminal &arc.Arc[TerminalView])
	focus_terminal(terminal &arc.Arc[TerminalView])
	focus_and_select_all(editor &arc.Arc[PromptEditor])
	prompt(editor &arc.Arc[PromptEditor]) string
	clear_terminal_input(terminal &arc.Arc[TerminalView]) !
	start_codegen(codegen &arc.Arc[TerminalCodegen], request RequestTask)
	stop_codegen(codegen &arc.Arc[TerminalCodegen])
	undo_codegen(codegen &arc.Arc[TerminalCodegen])
	complete_codegen(codegen &arc.Arc[TerminalCodegen])
	active_model() ?arc.Arc[Model]
	shell() ?string
	terminal_context(terminal &arc.Arc[TerminalView], lines int) !TerminalContext
	generate_prompt(builder &arc.Arc[PromptBuilder], user_prompt &string, shell ?string, working_directory ?string, latest_output &[]string) !string
	temperature(model &arc.Arc[Model]) ?f32
	mention_set(editor &arc.Arc[PromptEditor]) MentionSet
	load_context(mentions MentionSet) ContextLoadTask
	await_context(task ContextLoadTask) ?[]RequestContent
	codegen_snapshot(codegen &arc.Arc[TerminalCodegen]) CodegenSnapshot
	zed_telemetry(event &TelemetryEvent)
	anthropic_telemetry(model &arc.Arc[Model], event AnthropicEvent)
	subscribe_prompt(editor &arc.Arc[PromptEditor], assist_id u64) Subscription
	subscribe_codegen(codegen &arc.Arc[TerminalCodegen], assist_id u64) Subscription
	show_error_toast(workspace &arc.Arc[Workspace], assist_id u64, message string)
	log_error(message string)
}

pub fn init(fs arc.Arc[Fs], prompt_builder arc.Arc[PromptBuilder], mut host UiHost) {
	host.set_global(new_assistant(fs, prompt_builder))
}

pub fn new_assistant(fs arc.Arc[Fs], prompt_builder arc.Arc[PromptBuilder]) TerminalInlineAssistant {
	return TerminalInlineAssistant{ fs: fs, prompt_builder: prompt_builder }
}

pub fn (mut assistant TerminalInlineAssistant) assist(terminal_view &arc.Arc[TerminalView], workspace arc.Weak[Workspace], project arc.Weak[Project], thread_store arc.Arc[ThreadStore], initial_prompt ?string, mut host UiHost) u64 {
	terminal := terminal_view.get().terminal.clone()
	assist_id := assistant.next_assist_id
	assistant.next_assist_id++
	session_id := host.new_session_id()
	prompt_buffer := arc.new(PromptBuffer{ text: initial_prompt or { '' } })
	codegen := host.new_codegen(terminal, session_id.clone())
	prompt_editor := host.new_prompt_editor(PromptEditorConfig{
		assist_id:    assist_id
		history:      assistant.prompt_history.clone()
		buffer:       prompt_buffer
		codegen:      codegen
		session_id:   session_id
		fs:           assistant.fs.clone()
		thread_store: thread_store
		project:      project
		workspace:    workspace.clone()
	})
	host.set_block(terminal_view, TerminalBlock{ height: 4, prompt_editor: prompt_editor.clone() })
	terminal_assist := new_assist(assist_id, terminal_view, prompt_editor, workspace, mut host)
	assistant.assists << terminal_assist
	assistant.focus_assist(assist_id, mut host)
	return assist_id
}

fn (assistant &TerminalInlineAssistant) snapshot(assist_id u64) ?AssistSnapshot {
	for i in 0 .. assistant.assists.len {
		assist := &assistant.assists[i]
		if assist.assist_id != assist_id { continue }
		mut editor := []arc.Arc[PromptEditor]{}
		if assist.prompt_editor.len > 0 { editor << assist.prompt_editor[0].clone() }
		return AssistSnapshot{ terminal: assist.terminal.clone(), codegen: assist.codegen.clone(), workspace: assist.workspace.clone(), prompt_editor: editor }
	}
	return none
}

fn (mut assistant TerminalInlineAssistant) take_assist(assist_id u64) []TerminalInlineAssist {
	mut remaining := []TerminalInlineAssist{}
	mut selected := []TerminalInlineAssist{}
	for assistant.assists.len > 0 {
		entry := assistant.assists.pop()
		if entry.assist_id == assist_id { selected << entry } else { remaining << entry }
	}
	assistant.assists = remaining
	return selected
}

pub fn (mut assistant TerminalInlineAssistant) focus_assist(assist_id u64, mut host UiHost) {
	assist := assistant.snapshot(assist_id) or { panic('invalid assist') }
	defer { drop_owned(assist) }
	if assist.prompt_editor.len > 0 { host.focus_and_select_all(&assist.prompt_editor[0]) }
}

pub fn (mut assistant TerminalInlineAssistant) handle_prompt_editor_event(prompt_editor arc.Arc[PromptEditor], event &PromptEditorEvent, mut host UiHost) {
	defer { drop_owned(prompt_editor) }
	assist_id := prompt_editor.get().config.assist_id
	match event.kind {
		.start { assistant.start_assist(assist_id, mut host) }
		.stop { assistant.stop_assist(assist_id, mut host) }
		.confirm { assistant.finish_assist(assist_id, false, event.execute, mut host) }
		.cancel { assistant.finish_assist(assist_id, true, false, mut host) }
		.resized {
			assistant.insert_prompt_editor_into_terminal(assist_id, event.height_in_lines, mut host)
		}
	}
}

pub fn (mut assistant TerminalInlineAssistant) start_assist(assist_id u64, mut host UiHost) {
	assist := assistant.snapshot(assist_id) or { return }
	defer { drop_owned(assist) }
	if assist.prompt_editor.len == 0 { return }
	user_prompt := host.prompt(&assist.prompt_editor[0])
	mut retained := []string{}
	for prompt in assistant.prompt_history {
		if prompt != user_prompt { retained << prompt.clone() }
	}
	retained << user_prompt
	assistant.prompt_history = retained
	if assistant.prompt_history.len > prompt_history_max_len { assistant.prompt_history.delete(0) }
	if terminal := assist.terminal.upgrade() {
		defer { drop_owned(terminal) }
		host.clear_terminal_input(&terminal) or { host.log_error(err.msg()) }
	} else {
		host.log_error('terminal view no longer exists')
	}
	request := assistant.request_for_inline_assist(assist_id, mut host) or {
		host.log_error(err.msg())
		return
	}
	host.start_codegen(&assist.codegen, request)
}

pub fn (mut assistant TerminalInlineAssistant) stop_assist(assist_id u64, mut host UiHost) {
	assist := assistant.snapshot(assist_id) or { return }
	defer { drop_owned(assist) }
	host.stop_codegen(&assist.codegen)
}

pub fn (assistant &TerminalInlineAssistant) request_for_inline_assist(assist_id u64, mut host UiHost) !RequestTask {
	model := host.active_model() or { return error('No inline assistant model') }
	defer { drop_owned(model) }
	assist := assistant.snapshot(assist_id) or { return error('invalid assist') }
	defer { drop_owned(assist) }
	shell := host.shell()
	context := if terminal := assist.terminal.upgrade() {
		defer { drop_owned(terminal) }
		host.terminal_context(&terminal, default_context_lines) or { TerminalContext{} }
	} else {
		TerminalContext{}
	}
	if assist.prompt_editor.len == 0 { return error('invalid assist') }
	editor := assist.prompt_editor[0].clone()
	defer { drop_owned(editor) }
	user_prompt := host.prompt(&editor)
	prompt := host.generate_prompt(&assistant.prompt_builder, &user_prompt, shell, context.working_directory, &context.latest_output)!
	temperature := host.temperature(&model)
	session_id := assist.codegen.get().session_id.clone()
	mentions := host.mention_set(&editor)
	context_task := host.load_context(mentions)
	return RequestTask{ prompt: prompt, session_id: session_id, temperature: temperature, context_task: context_task }
}

pub fn run_request(task RequestTask, mut host UiHost) LanguageModelRequest {
	mut content := host.await_context(task.context_task) or { []RequestContent{} }
	content << RequestContent{ kind: .text, text: task.prompt }
	return LanguageModelRequest{
		thread_id:        task.session_id
		intent:           'terminal_inline_assist'
		messages:         [RequestMessage{ role: 'user', content: content, cache: false }]
		temperature:      task.temperature
		thinking_allowed: false
	}
}

pub fn (mut assistant TerminalInlineAssistant) finish_assist(assist_id u64, undo bool, execute bool, mut host UiHost) {
	assistant.dismiss_assist(assist_id, mut host)
	mut removed := assistant.take_assist(assist_id)
	if removed.len == 0 { return }
	// Clearing the owning slot runs the subscription destructors after all host
	// callbacks, matching Rust's removed-assist lifetime.
	defer { removed.clear() }
	for mut assist in removed {
		finish_removed_assist(&assist, undo, execute, mut host)
	}
}

fn finish_removed_assist(assist &TerminalInlineAssist, undo bool, execute bool, mut host UiHost) {
	if terminal := assist.terminal.upgrade() {
		defer { drop_owned(terminal) }
		host.clear_block(&terminal)
		host.focus_terminal(&terminal)
	} else {
		host.log_error('terminal view no longer exists')
	}
	if model := host.active_model() {
		defer { drop_owned(model) }
		codegen := host.codegen_snapshot(&assist.codegen)
		phase := if undo { 'rejected' } else { 'accepted' }
		event_type := if undo {
			'Assistant Response Rejected'
		} else {
			'Assistant Response Accepted'
		}
		anthropic_event := if undo { 'reject' } else { 'accept' }
		// Fire Zed telemetry
		event := TelemetryEvent{ event_type: event_type, phase: phase, model: model.get().telemetry_id.clone(), model_provider: model.get().provider_id.clone(), message_id: codegen.message_id, session_id: codegen.session_id }
		host.zed_telemetry(&event)
		message := if value := event.message_id { ?string(value.clone()) } else { ?string(none) }
		host.anthropic_telemetry(&model, AnthropicEvent{ event: anthropic_event, message_id: message })
	}
	if undo {
		host.undo_codegen(&assist.codegen)
	} else if execute {
		host.complete_codegen(&assist.codegen)
	}
}

pub fn (mut assistant TerminalInlineAssistant) dismiss_assist(assist_id u64, mut host UiHost) bool {
	for mut assist in assistant.assists {
		if assist.assist_id != assist_id { continue }
		if assist.prompt_editor.len == 0 { return false }
		assist.prompt_editor.clear()
		if terminal := assist.terminal.upgrade() {
			defer { drop_owned(terminal) }
			host.clear_block(&terminal)
			host.focus_terminal(&terminal)
			return true
		}
		return false
	}
	return false
}

pub fn (mut assistant TerminalInlineAssistant) insert_prompt_editor_into_terminal(assist_id u64, height u8, mut host UiHost) {
	assist := assistant.snapshot(assist_id) or { return }
	defer { drop_owned(assist) }
	if assist.prompt_editor.len == 0 { return }
	if terminal := assist.terminal.upgrade() {
		defer { drop_owned(terminal) }
		host.clear_block(&terminal)
		host.set_block(&terminal, TerminalBlock{ height: height, prompt_editor: assist.prompt_editor[0].clone() })
	} else {
		host.log_error('terminal view no longer exists')
	}
}

pub fn new_assist(assist_id u64, terminal &arc.Arc[TerminalView], prompt_editor arc.Arc[PromptEditor], workspace arc.Weak[Workspace], mut host UiHost) TerminalInlineAssist {
	codegen := prompt_editor.get().config.codegen.clone()
	prompt_subscription := host.subscribe_prompt(&prompt_editor, assist_id)
	codegen_subscription := host.subscribe_codegen(&codegen, assist_id)
	return TerminalInlineAssist{
		assist_id:     assist_id
		terminal:      terminal.downgrade()
		prompt_editor: [prompt_editor]
		codegen:       codegen
		workspace:     workspace
		subscriptions: [
			prompt_subscription,
			codegen_subscription,
		]
	}
}

// The CodegenEvent::Finished callback installed by new_assist.
pub fn (mut assistant TerminalInlineAssistant) handle_codegen_finished(assist_id u64, mut host UiHost) {
	assist := assistant.snapshot(assist_id) or { return }
	defer { drop_owned(assist) }
	if assist.prompt_editor.len > 0 { return }
	codegen := host.codegen_snapshot(&assist.codegen)
	if message := codegen.error_message {
		if workspace := assist.workspace.upgrade() {
			defer { drop_owned(workspace) }
			host.show_error_toast(&workspace, assist_id, 'Terminal inline assistant error: ${message}')
		}
	}
	assistant.finish_assist(assist_id, false, false, mut host)
}

pub fn (assistant &TerminalInlineAssistant) assist_count() int { return assistant.assists.len }
