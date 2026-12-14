// SPDX-License-Identifier: GPL-3.0-or-later
module acpterminal

import sync.arc

struct ExitState {
mut:
	completed bool
	values    []TerminalExitStatus
}

struct SharedExitState {
mut:
	state shared ExitState
}

pub struct SharedExit implements IClone {
	state arc.Arc[SharedExitState] @[required]
	task  Entity                   @[required]
}

pub fn (value &SharedExit) clone() SharedExit {
	return SharedExit{ state: value.state.clone(), task: value.task.clone() }
}

pub struct ExitPoll {
pub:
	ready  bool
	values []TerminalExitStatus
}

pub fn (value &SharedExit) poll() ExitPoll {
	state := value.state.get()
	rlock state.state {
		return ExitPoll{ ready: state.state.completed, values: state.state.values.clone() }
	}
}

pub struct CompletionTask {
	host    Host
	owner   WeakEntity               @[required]
	state   arc.Arc[SharedExitState] @[required]
	request Entity                   @[required]
mut:
	complete bool
}

pub fn (mut task CompletionTask) poll() !bool {
	if task.complete { return true }
	result := task.host.poll_completed(&task.request)!
	if !result.ready { return false }
	status := completed_status(result, task.host.clone())
	task.host.update_terminal(&task.owner, CompletionUpdate{ status: status.clone() })
	state := task.state.get()
	lock state.state {
		state.state.values = [status]
		state.state.completed = true
	}
	task.complete = true
	return true
}

fn completed_status(result ProcessExitPoll, host Host) TerminalExitStatus {
	if result.values.len == 0 { return TerminalExitStatus{} }
	code, signal := transform_exit_status(result.values[0], host)
	return TerminalExitStatus{ exit_code: code, signal: signal }
}

pub struct CompletionUpdate {
pub:
	status TerminalExitStatus
}

pub fn (update CompletionUpdate) apply(mut value Terminal) {
	value.cache_output(update.status, value.host.now())
	value.host.release_pty_resources(&value.renderer)
	// Free the sandbox (and its network proxy) as soon as
	// the command finishes, rather than holding it until
	// this entity is released. The proxy's teardown joins a
	// listener thread, so run it on the background executor
	// to keep it off the foreground thread.
	value.release_sandbox()
}

pub struct ReleaseHandler {}

pub fn (_ &ReleaseHandler) handle(mut value Terminal) { value.release_sandbox() }

pub struct Terminal {
	host           Host
	identity       WeakEntity @[required]
	id_value       string
	command_entity Entity @[required]
	renderer       Entity @[required]
	started        i64
	/// Flag indicating whether this terminal was stopped by explicit user action
	/// (e.g., clicking the Stop button). This is set before kill() is called
	/// so that code awaiting wait_for_exit() can check it deterministically.
	user_stopped arc.Atomic[bool] @[required]
mut:
	working_directory []string
	cached_output     []TerminalOutput
	output_byte_limit ?u64
	process_tasks     []SharedExit
	display           []DisplayTerminalState
	/// The live sandbox (Seatbelt policy file and/or network proxy) kept alive
	/// until the sandboxed command exits. `None` when the command isn't
	/// sandboxed or after it finishes. Dropping it tears down the proxy on a
	/// background thread (see `sandbox::Sandbox`'s `Drop`).
	sandboxes []Entity
}

pub fn new_terminal(id string, command_label string, working_dir ?string, output_byte_limit ?u64, renderer Entity, language_registry Entity, sandbox []Entity, owner &Entity, host Host) Terminal {
	assert sandbox.len <= 1
	command_task := host.wait_completed(&renderer)
	// Tear the sandbox down on a GPUI background thread when this entity is
	// released, rather than relying on `Sandbox`'s `Drop` (which would spawn
	// a throwaway thread) on whatever thread releases us. `on_release` hands
	// us an `App`, so we can drive the teardown through the background
	// executor with `drop_on_current_thread`.
	host.register_release(owner, ReleaseHandler{})
	command := host.new_markdown('```\n${command_label}\n```', language_registry)
	started := host.now()
	state := arc.new(SharedExitState{})
	completion := host.spawn_completion(CompletionTask{ host: host.clone(), owner: owner.downgrade(), state: state.clone(), request: command_task })
	return Terminal{
		host:              host
		identity:          owner.downgrade()
		id_value:          id
		command_entity:    command
		renderer:          renderer
		started:           started
		working_directory: optional_working_directory(working_dir)
		output_byte_limit: output_byte_limit
		process_tasks:     [SharedExit{ state: state, task: completion }]
		sandboxes:         sandbox
		user_stopped:      arc.new_atomic(false)
	}
}

pub fn new_display(id string, command_label ?string, working_dir ?string, output_byte_limit ?u64, renderer Entity, language_registry Entity, owner &Entity, host Host) Terminal {
	mut display := DisplayTerminalState{}
	if label := command_label {
		display.command_kind = .legacy_caption
		display.command_text = [label.clone()]
	}
	label := command_label or { 'Terminal' }
	command := host.new_markdown('```\n${label}\n```', language_registry)
	return Terminal{
		host:              host
		identity:          owner.downgrade()
		id_value:          id
		command_entity:    command
		renderer:          renderer
		started:           host.now()
		working_directory: optional_working_directory(working_dir)
		output_byte_limit: output_byte_limit
		display:           [display]
		user_stopped:      arc.new_atomic(false)
	}
}

pub fn (value &'a Terminal) id['a]() TerminalStringBorrow['a] {
	return TerminalStringBorrow{ source: value, slots: [&value.id_value] }
}

/// Ownership is independent of the renderer's PTY: headless tasks still own a process.
pub fn (value &Terminal) is_process_backed() bool { return value.process_tasks.len > 0 }

pub fn (value &Terminal) wait_for_exit() !SharedExit {
	if value.process_tasks.len > 0 { return value.process_tasks[0].clone() }
	return error('Agent-provided terminals have no client-owned process to wait for')
}

pub fn (mut value Terminal) kill() {
	if !value.is_process_backed() { return }
	value.host.kill_active_task(&value.renderer)
}

/// Marks this terminal as stopped by user action and then kills it.
/// This should be called when the user explicitly clicks a Stop button.
pub fn (mut value Terminal) stop_by_user() {
	if !value.is_process_backed() { return }
	value.user_stopped.store(true)
	value.kill()
}

/// Returns whether this terminal was stopped by explicit user action.
pub fn (value &Terminal) was_stopped_by_user() bool { return value.user_stopped.load() }

pub fn new_process_output(output string, truncated bool) ProcessOutput {
	return ProcessOutput{ output: output, truncated: truncated }
}

pub fn (value ProcessOutput) with_exit_status(status TerminalExitStatus) ProcessOutput {
	return ProcessOutput{ output: value.output, truncated: value.truncated, exit_status: [status] }
}

pub fn (value &'a ProcessOutput) text['a]() StringBorrow['a] {
	return StringBorrow{ source: value, slots: [&value.output] }
}

pub fn (value &Terminal) current_output() ProcessOutput {
	if value.cached_output.len > 0 {
		output := &value.cached_output[0]
		return new_process_output(output.content.clone(), output.original_content_len > output.content.len).with_exit_status(output.exit_status.clone())
	}
	content, original_len := value.truncated_output()
	truncated := content.len < original_len
	return new_process_output(content, truncated)
}

pub fn (mut value Terminal) write_display_output(data &[]u8) {
	if value.is_process_backed() { return }
	value.host.write_output(&value.renderer, data)
	value.refresh_output()
}

// A process may exit before its final output arrives. Refresh the
// cached content without changing its completion time or status.
fn (mut value Terminal) refresh_output() {
	if value.cached_output.len > 0 {
		status := value.cached_output[0].exit_status.clone()
		ended := value.cached_output[0].ended_at
		value.cache_output(status, ended)
	}
}

pub fn (mut value Terminal) finish_display(status V1ExitStatus) {
	if value.display.len == 0 { return }
	already_exited := value.display[0].legacy_exited
	value.display[0].legacy_exited = true
	if already_exited || value.cached_output.len > 0 { return }
	value.host.shrink_to_used(&value.renderer)
	value.cache_output(exit_status_from_v1(status), value.host.now())
}

pub fn exit_status_from_v1(status V1ExitStatus) TerminalExitStatus {
	mut exit_code := ?i64(none)
	if code := status.exit_code { exit_code = i64(code) }
	return TerminalExitStatus{ exit_code: exit_code, signal: status.signal, meta: status.meta }
}

pub fn (value &'a Terminal) display_state['a]() ?DisplayBorrow['a] {
	if value.display.len == 0 { return none }
	return DisplayBorrow{ source: value, slots: [&value.display[0]] }
}

pub fn (state &'a DisplayTerminalState) command['a]() ?DisplayCommandBorrow['a] {
	if state.command_kind == .unknown || state.command_text.len == 0 { return none }
	return DisplayCommandBorrow{ source: state, slots: [&state.command_text[0]] }
}

/// Whether Zed may stop this agent-run terminal with `terminal/cancel`: the agent
/// advertises it and hasn't reported an exit status.
pub fn (value &Terminal) can_cancel() bool {
	return value.cached_output.len == 0 && value.display.len > 0 && value.display[0].can_cancel
}

pub fn (mut value Terminal) initialize_legacy_display(command string, cwd ?string, output_byte_limit ?u64) {
	if value.display.len == 0 { return }
	already_created := value.display[0].legacy_created
	value.display[0].legacy_created = true
	if already_created { return }
	value.update_command_label(command)
	value.working_directory = optional_working_directory(cwd)
	if value.output_byte_limit != output_byte_limit {
		value.output_byte_limit = output_byte_limit
		value.refresh_output()
	}
	value.host.notify(&value.identity)
}

pub fn (mut value Terminal) append_display_bytes(data &[]u8) ! {
	if value.is_process_backed() { return error('Cannot patch a client-owned terminal') }
	value.host.write_output(&value.renderer, data)
	value.refresh_output()
	value.host.notify(&value.identity)
}

struct OutputMetadataUpdate {
	changed bool
	meta    []Metadata
}

fn replace_display_patch_output(patch Patch[DisplayTerminalOutput], renderer &Entity, host Host) !OutputMetadataUpdate {
	match patch.kind {
		.undefined { return OutputMetadataUpdate{} }
		.null_value {
			empty := []u8{}
			host.replace_output(renderer, &empty)!
			return OutputMetadataUpdate{ changed: true }
		}
		.value {
			assert patch.values.len == 1
			host.replace_output(renderer, &patch.values[0].data)!
			return OutputMetadataUpdate{ changed: true, meta: patch.values[0].meta.clone() }
		}
	}
}

pub fn (mut value Terminal) apply_display_patch(patch DisplayTerminalPatch) ! {
	if value.is_process_backed() { return error('Cannot patch a client-owned terminal') }
	output_changed := patch.output.kind != .undefined
	output_meta := replace_display_patch_output(patch.output, &value.renderer, value.host.clone())!
	if value.display.len > 0 {
		if patch.command.kind != .undefined {
			value.display[0].command_kind = .reported
			value.display[0].command_text = if patch.command.kind == .value {
				assert patch.command.values.len == 1
				[patch.command.values[0].clone()]
			} else {
				[]string{}
			}
			label := if value.display[0].command_text.len > 0 {
				value.display[0].command_text[0]
			} else {
				'Terminal'
			}
			value.host.replace_markdown(&value.command_entity, '```\n${label}\n```')
		}
		value.display[0].meta = value.host.update_metadata(&value.display[0].meta, patch.meta)
		if output_meta.changed { value.display[0].output_meta = output_meta.meta }
		if patch.capabilities.kind != .undefined {
			value.display[0].can_cancel = patch.capabilities.kind == .value && patch.capabilities.values.len > 0 && patch.capabilities.values[0].cancel_present
		}
	}
	if patch.cwd.kind != .undefined {
		value.working_directory = if patch.cwd.kind == .value {
			assert patch.cwd.values.len == 1
			[patch.cwd.values[0].clone()]
		} else {
			[]string{}
		}
	}
	match patch.exit_status.kind {
		.undefined {
			if output_changed { value.refresh_output() }
		}
		.null_value { value.cached_output = []TerminalOutput{} }
		.value {
			assert patch.exit_status.values.len == 1
			ended := if value.cached_output.len > 0 {
				value.cached_output[0].ended_at
			} else {
				value.host.now()
			}
			value.host.shrink_to_used(&value.renderer)
			value.cache_output(patch.exit_status.values[0].clone(), ended)
		}
	}
	value.host.notify(&value.identity)
}

fn (mut value Terminal) cache_output(status TerminalExitStatus, ended_at i64) {
	content, original_len := value.truncated_output()
	lines := value.host.terminal_lines(&value.renderer)
	value.cached_output = [TerminalOutput{
		ended_at:             ended_at
		exit_status:          status
		content:              content
		original_content_len: original_len
		content_line_count:   lines
	}]
	value.host.notify(&value.identity)
}

pub fn (value &Terminal) truncated_output() (string, int) {
	mut content := value.host.terminal_content(&value.renderer)
	original_len := content.len
	if limit := value.output_byte_limit {
		if u64(content.len) > limit {
			mut end_index := int(limit)
			for end_index > 0 && end_index < content.len && content[end_index] & u8(0xc0) == u8(0x80) {
				end_index--
			}
			prefix := content[..end_index]
			// Don't truncate mid-line, clear the remainder of the last line
			end_index = prefix.last_index('\n') or { end_index }
			content = content[..end_index].clone()
		}
	}
	return content, original_len
}

pub fn (value &'a Terminal) command['a]() EntityBorrow['a] {
	return EntityBorrow{ source: value, slots: [&value.command_entity] }
}

pub fn (mut value Terminal) update_command_label(label string) {
	if value.display.len > 0 {
		if value.display[0].command_kind == .reported || (value.display[0].command_text.len > 0 && value.display[0].command_text[0] == label) {
			return
		}
		value.display[0].command_kind = .legacy_caption
		value.display[0].command_text = [label.clone()]
	}
	value.host.replace_markdown(&value.command_entity, '```\n${label}\n```')
}

pub fn (value &'a Terminal) working_dir['a]() ?TerminalStringBorrow['a] {
	if value.working_directory.len == 0 { return none }
	return TerminalStringBorrow{ source: value, slots: [&value.working_directory[0]] }
}

fn optional_working_directory(directory ?string) []string {
	if path := directory { return [path] }
	return []string{}
}

pub fn (value &Terminal) started_at() i64 { return value.started }

pub fn (value &'a Terminal) output['a]() ?OutputBorrow['a] {
	if value.cached_output.len == 0 { return none }
	return OutputBorrow{ source: value, slots: [&value.cached_output[0]] }
}

pub fn (value &'a Terminal) inner['a]() EntityBorrow['a] {
	return EntityBorrow{ source: value, slots: [&value.renderer] }
}

pub fn (value &Terminal) to_markdown() string {
	return 'Terminal:\n```\n${value.host.terminal_content(&value.renderer)}\n```\n'
}

fn (mut value Terminal) release_sandbox() {
	for value.sandboxes.len > 0 {
		sandbox := value.sandboxes.pop()
		value.host.drop_sandbox_background(sandbox)
	}
}

// This method is adapted from `portable_pty::ExitStatus::from`, version 0.9.0
pub fn transform_exit_status(status OsExitStatus, host Host) (i64, ?string) {
	if host.platform() == .unix {
		if signal := status.signal {
			fallback := 'Signal ${signal}'
			name := host.signal_name(signal) or { fallback }
			code := status.exit_code or { 1 }
			return i64(code), name
		}
	}
	code := status.exit_code or { if status.success { 0 } else { 1 } }
	return i64(code), none
}
