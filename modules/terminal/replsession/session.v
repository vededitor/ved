// SPDX-License-Identifier: GPL-3.0-or-later
module replsession

import sync.arc

pub fn new_session(editor WeakEntity, fs Entity, specification KernelSpecification, owner &Entity, api NativeApi) Session {
	mut subscriptions := []Entity{}
	subscriptions << subscribe_to_editor(&editor, owner, &api)
	setup_editor_actions(&editor, &api)
	mut session := Session{ api: api, fs: fs, identity: owner.downgrade(), editor: editor, kernel_specification: specification, kernel_state: Kernel{ kind: .starting }, subscriptions: subscriptions }
	session.start_kernel()
	return session
}

fn subscribe_to_editor(weak &WeakEntity, owner &Entity, api &NativeApi) Entity {
	mut editor := weak.upgrade() or { return api.empty_subscription() }
	defer { editor.release() }
	buffer := api.editor_buffer(&editor)
	weak_owner := owner.downgrade()
	return api.subscribe_buffer(&buffer, &weak_owner, BufferEventHandler{})
}

fn setup_editor_actions(weak &WeakEntity, api &NativeApi) {
	mut editor := weak.upgrade() or { return }
	defer { editor.release() }
	api.setup_editor_actions(&editor, weak.clone())
}

fn working_directory(session &Session, remote bool) string {
	mut editor := session.editor.upgrade() or { return session.api.temporary_directory() }
	defer { editor.release() }
	// For WSL Remote kernels, use project root instead of potentially temporary working directory
	// which causes .venv/bin/python checks to fail
	if remote { return remote_working_directory(&editor, &session.api) }
	return session.api.editor_working_directory(&editor) or { session.api.temporary_directory() }
}

fn current_project(session &Session) ?Entity {
	mut editor := session.editor.upgrade() or { return none }
	defer { editor.release() }
	return session.api.editor_project(&editor)
}

pub fn (mut session Session) start_kernel() {
	// For WSL Remote kernels, use project root instead of potentially temporary working directory
	// which causes .venv/bin/python checks to fail
	remote := session.kernel_specification.kind in [.wsl_remote, .ssh_remote]
	directory := working_directory(session, remote)
	session.api.telemetry(session.kernel_specification.language.clone(), 'Starting', session.identity.id.str())
	mut specification := session.kernel_specification.clone()
	mut kind := LaunchKind.native
	mut filesystem := []Entity{}
	mut projects := []Entity{}
	mut errors := []string{}
	match specification.kind {
		.jupyter { filesystem << session.fs.clone() }
		.python_env {
			specification = session.api.python_env_local_spec(&specification)
			filesystem << session.fs.clone()
		}
		.jupyter_server { kind = .remote }
		.ssh_remote {
			kind = .ssh
			if project := current_project(session) {
				projects << project
			} else {
				errors = ['No project associated with editor']
			}
		}
		.wsl_remote {
			kind = .wsl
			filesystem << session.fs.clone()
		}
	}
	mut requests := []Entity{}
	if errors.len == 0 {
		owner := session.identity.upgrade() or { return }
		launch := LaunchRequest{ kind: kind, specification: specification, editor_id: session.editor.id, working_directory: directory, fs: filesystem, project: projects, session: owner }
		requests = begin_launch(&session.api, launch, mut errors)
	}
	state := arc.new(StartState{})
	task := session.api.spawn_start(KernelStartTask{ api: session.api.clone(), session: session.identity.clone(), state: state.clone(), request: requests, initial_error: errors })
	session.set_kernel(Kernel{ kind: .starting, starting: [SharedStart{ state: state, task: task }] })
	session.api.notify(&session.identity)
}

fn begin_launch(api &NativeApi, request LaunchRequest, mut errors []string) []Entity {
	result := api.begin_kernel_launch(request) or {
		errors << err.msg()
		return []Entity{}
	}
	return [result]
}

pub fn (mut session Session) kernel_errored(message string) {
	session.set_kernel(Kernel{ kind: .errored, error: message.clone() })
	for id in session.blocks.keys() {
		mark_block_errored(session.blocks[id] or { continue }, message.clone(), &session.api)
	}
}

pub fn (mut session Session) send(message Message) ! {
	if session.kernel_state.kind == .running {
		session.api.send_request(&session.kernel_state.running[0].request_tx, message) or {}
	} else {
		discard_message(message)
	}
}

fn discard_message(message Message) {
	assert message.id.len >= 0
}

pub fn (mut session Session) send_stdin_reply(value string, parent &Message) {
	if session.kernel_state.kind != .running { return }
	content := MessageContent{ kind: .input_reply, input_value: value, reply_ok: true }
	message := session.api.new_child_message(content, parent)
	session.api.send_stdin(&session.kernel_state.running[0].stdin_tx, message) or { session.api.log_error(err.msg()) }
}

fn execution_status(kernel &Kernel) ExecutionStatus {
	return match kernel.kind {
		.restarting { ExecutionStatus{ kind: .restarting } }
		.running { ExecutionStatus{ kind: .queued } }
		.starting { ExecutionStatus{ kind: .connecting } }
		.errored { ExecutionStatus{ kind: .kernel_errored, message: kernel.error.clone() } }
		.shutting_down { ExecutionStatus{ kind: .shutting_down } }
		.shutdown { ExecutionStatus{ kind: .shutdown } }
	}
}

pub fn (mut session Session) execute(code string, range AnchorRange, next_cell ?Anchor, move_down bool) {
	mut editor := session.editor.upgrade() or { return }
	defer { editor.release() }
	if code.len == 0 { return }
	message := session.api.new_message(MessageContent{ kind: .execute_request, code: code, allow_stdin: true })
	mut block_ids := []u64{}
	mut inlays := []u64{}
	mut gutter_ranges := []AnchorRange{}
	buffer := session.api.editor_buffer(&editor)
	snapshot := session.api.buffer_snapshot(&buffer)
	mut remove_blocks := []string{}
	for id in session.blocks.keys() {
		metadata := block_metadata(session.blocks[id] or { continue })
		if session.api.range_overlaps(range, metadata.code_range, &snapshot) {
			if metadata.block_id !in block_ids { block_ids << metadata.block_id }
			remove_blocks << id.clone()
		}
	}
	for id in remove_blocks { session.blocks.delete(id) }
	mut remove_inlays := []string{}
	for id, inlay in session.result_inlays {
		if session.api.range_overlaps(range, inlay.code_range, &snapshot) {
			inlays << inlay.id
			gutter_ranges << inlay.code_range
			remove_inlays << id.clone()
		}
	}
	for id in remove_inlays { session.result_inlays.delete(id) }
	block_removal_effects(session, block_ids, inlays, gutter_ranges, true)
	closer := arc.new(CloseBlockAction{ api: session.api.clone(), session: session.identity.clone(), editor: session.editor.clone(), message_id: message.id.clone(), code_range: range })
	block := new_editor_block(session.editor.clone(), range, execution_status(&session.kernel_state), closer, &session.api) or { return }
	session.api.insert_gutter_highlight(&editor, range)
	cursor := next_cell or { block.invalidation_anchor }
	session.subscriptions << session.api.subscribe_execution(&block.execution_view, &session.identity, ExecutionSubscription{ kind: .finished_empty, message_id: message.id.clone() })
	session.subscriptions << session.api.subscribe_execution(&block.execution_view, &session.identity, ExecutionSubscription{ kind: .finished_small, message_id: message.id.clone() })
	session.subscriptions << session.api.subscribe_execution(&block.execution_view, &session.identity, ExecutionSubscription{ kind: .input_reply })
	session.blocks[message.id.clone()] = block
	match session.kernel_state.kind {
		.running { session.send(message) or {} }
		.starting {
			if session.kernel_state.starting.len > 0 {
				// Queue up the execution as a task to run after the kernel starts
				session.api.detach_execution(QueuedExecutionTask{ api: session.api.clone(), session: session.identity.clone(), starting: session.kernel_state.starting[0].clone(), messages: [message] })
			} else {
				discard_message(message)
			}
		}
		else { discard_message(message) }
	}
	if move_down { session.api.move_selection(&editor, cursor, 8.0) }
}

pub fn (mut session Session) interrupt() {
	match session.kernel_state.kind {
		.running {
			message := session.api.new_message(MessageContent{ kind: .interrupt_request })
			session.send(message) or {}
		}
		// NOTE: If we switch to a literal queue instead of chaining on to the task, clear all queued executions
		.starting {}
		else {}
	}
}

pub fn (mut session Session) set_kernel(kernel Kernel) {
	if kernel.kind == .shutdown {
		session.api.emit_shutdown(&session.identity, session.editor.clone())
	}
	status := session.api.kernel_status(&kernel)
	session.api.telemetry(session.kernel_specification.language.clone(), status, session.identity.id.str())
	session.kernel_state = kernel
}

fn take_kernel(mut session Session, replacement KernelKind) Kernel {
	mut running := []RunningKernel{}
	for session.kernel_state.running.len > 0 { running << session.kernel_state.running.pop() }
	mut starting := []SharedStart{}
	for session.kernel_state.starting.len > 0 { starting << session.kernel_state.starting.pop() }
	previous := Kernel{ kind: session.kernel_state.kind, running: running, starting: starting, error: session.kernel_state.error.clone() }
	session.kernel_state = Kernel{ kind: replacement }
	return previous
}

pub fn (mut session Session) shutdown() {
	mut old := take_kernel(mut session, .shutting_down)
	shutdown_previous(mut session, mut old)
	session.api.notify(&session.identity)
}

fn shutdown_previous(mut session Session, mut previous Kernel) {
	if previous.kind == .running {
		begin_lifecycle(mut session, mut previous, false)
	} else {
		session.set_kernel(Kernel{ kind: .shutdown })
	}
}

pub fn (mut session Session) restart() {
	mut previous := take_kernel(mut session, .restarting)
	restart_previous(mut session, mut previous)
	session.api.notify(&session.identity)
}

fn restart_previous(mut session Session, mut previous Kernel) {
	match previous.kind {
		// Do nothing if already restarting
		.restarting {}
		.running { begin_lifecycle(mut session, mut previous, true) }
		else {
			session.clear_outputs()
			session.start_kernel()
		}
	}
}

fn begin_lifecycle(mut session Session, mut previous Kernel, restart bool) {
	mut running := previous.running.pop()
	sender := running.request_tx.clone()
	forced := session.api.force_shutdown(mut running)
	session.api.detach_lifecycle(LifecycleTask{ api: session.api.clone(), session: session.identity.clone(), request_tx: sender, restart: restart, forced: [forced] })
}

pub fn (mut session Session) route(message &Message) {
	parent := message.parent_id or { return }
	match message.content.kind {
		.status {
			if session.kernel_state.kind == .running {
				session.api.set_kernel_execution_state(mut session.kernel_state.running[0], message.content.execution_state)
			}
			session.api.telemetry(session.kernel_specification.language.clone(), session.api.kernel_status(&session.kernel_state), session.identity.id.str())
			session.api.notify(&session.identity)
		}
		.kernel_info_reply {
			if session.kernel_state.kind == .running && message.content.kernel_info.len > 0 {
				session.api.set_kernel_info(mut session.kernel_state.running[0], &message.content.kernel_info[0])
			}
			session.api.notify(&session.identity)
		}
		.update_display_data {
			id := message.content.display_id or { return }
			for key in session.blocks.keys() {
				update_block_display(session.blocks[key] or { continue }, &message.content, id.clone(), &session.api)
			}
			return
		}
		else {}
	}
	if parent in session.blocks { session.blocks[parent].handle_message(message, &session.api) }
}

pub fn (mut session Session) route_kernel_error(message string) { session.kernel_errored(message) }

fn mark_block_errored(block EditorBlock, message string, api &NativeApi) {
	// Do nothing when the output was good
	status := api.execution_status(&block.execution_view)
	// All other cases, set the status to errored
	if status.kind != .finished {
		api.set_execution_status(&block.execution_view, ExecutionStatus{ kind: .kernel_errored, message: message.clone() })
	}
	api.notify_execution(&block.execution_view)
}

fn update_block_display(block EditorBlock, content &MessageContent, id string, api &NativeApi) {
	api.update_display_data(&block.execution_view, &content.data, id)
}

fn remote_working_directory(editor &Entity, api &NativeApi) string {
	mut project := api.editor_project(editor) or { return api.temporary_directory() }
	defer { project.release() }
	return api.project_first_root(&project) or { api.temporary_directory() }
}
