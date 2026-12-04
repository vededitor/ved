// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

pub enum JobKind {
	deferred_start
	start_session
	restart_session
	child_session
	close_session
}

pub struct Job {
	session       ?Handle
	worktree      ?Handle
	buffer        ?Handle
	shutdown_task ?Handle
	binary        ?Binary
	scenario      ?Scenario
	context       ?TaskContext
	creation      ?CreateSession
pub:
	kind          JobKind
	panel         WeakPanel
	host          Host
	worktree_id   ?u64
	entity_id     u64
	should_prompt bool
mut:
	started bool
}

fn (job &Job) shutdown_task_clone() ?Handle {
	if value := job.shutdown_task { return value.clone() }
	return none
}

fn (job &Job) session_clone() !Handle {
	if value := job.session { return value.clone() }
	return error('debuggerpanel: job is missing session')
}

fn (job &Job) worktree_clone() !Handle {
	if value := job.worktree { return value.clone() }
	return error('debuggerpanel: job is missing worktree')
}

fn (job &Job) buffer_clone() ?Handle {
	if value := job.buffer { return value.clone() }
	return none
}

fn (job &Job) binary_clone() !Binary {
	if value := job.binary { return value.clone() }
	return error('debuggerpanel: job is missing binary')
}

fn (job &Job) scenario_clone() !Scenario {
	if value := job.scenario { return value.clone() }
	return error('debuggerpanel: job is missing scenario')
}

fn (job &Job) context_clone() !TaskContext {
	if value := job.context { return value.clone() }
	return error('debuggerpanel: job is missing task context')
}

fn (job &Job) creation_clone() !CreateSession {
	if value := job.creation { return value.clone() }
	return error('debuggerpanel: job is missing captured session metadata')
}

pub struct LoadJob {
	workspace WeakHandle
	host      Host
}

pub fn load(workspace WeakHandle, host Host) LoadJob {
	return LoadJob{ workspace: workspace, host: host }
}

pub fn (job &LoadJob) run() !DebugPanel {
	workspace := job.workspace.upgrade() or { return error('debuggerpanel: workspace was dropped') }
	defer { drop_owned(workspace) }
	panel := new_panel(&workspace, job.host.clone())!
	job.host.emit(Command{ action: .register_clear_breakpoints, target: workspace.clone() })!
	job.host.emit(Command{ action: .install_provider, target: workspace.clone(), provider: DebuggerProvider{ panel: panel.clone() } })!
	return panel
}

pub fn (panel &DebugPanel) start_session(scenario Scenario, context TaskContext, active_buffer ?Handle, worktree_id ?u64) ! {
	host := panel.host()
	defer {
		drop_owned(host)
		drop_owned(scenario)
		drop_owned(context)
		drop_owned(active_buffer)
	}
	adapter := host.adapter(host.resource.get(), &scenario.adapter, &StartRequest{})!
	defer { drop_owned(adapter) }
	if !adapter.found { return }
	session := host.make_session(CreateSession{ label: scenario.label.clone(), has_label: true, adapter: scenario.adapter.clone(), task_context: context.clone(), quirks: adapter.quirks })!
	mut chosen := worktree_id
	if chosen == none {
		if buffer := optional_handle_clone(&active_buffer) {
			chosen = host.buffer_worktree(host.resource.get(), &buffer)!.value
			drop_owned(buffer)
		}
	}
	project := host.project_info(host.resource.get(), panel.project())!
	defer {
		drop_owned(project)
		drop_owned(session)
	}
	mut worktree := ?Handle(none)
	if id := chosen {
		for index in 0 .. project.worktrees.len {
			if project.worktrees[index].id == id {
				worktree = project.worktrees[index].clone()
				break
			}
		}
	}
	if worktree == none && project.visible_worktree_ids.len > 0 {
		for index in 0 .. project.worktrees.len {
			if project.worktrees[index].id == project.visible_worktree_ids[0] {
				worktree = project.worktrees[index].clone()
				break
			}
		}
	}
	selected := worktree or {
		host.report('Could not find a worktree to spawn the debug session in')
		return
	}
	panel.set_scheduled_last(true)
	if project.has_task_inventory {
		mut weak_buffer := ?WeakHandle(none)
		if buffer := optional_handle_clone(&active_buffer) {
			weak_buffer = buffer.downgrade()
			drop_owned(buffer)
		}
		host.emit(Command{ action: .record_scheduled, scenario: scenario.clone(), context: scenario_context(context.clone(), worktree_id, weak_buffer) })!
	}
	mut cloned_buffer := ?Handle(none)
	cloned_buffer = optional_handle_clone(&active_buffer)
	task := host.schedule(host.resource.get(), Job{ kind: .start_session, panel: panel.downgrade(), host: host.clone(), session: session.clone(), scenario: scenario.clone(), context: context.clone(), buffer: cloned_buffer, worktree_id: worktree_id, worktree: selected })!
	info := host.session_info(host.resource.get(), &session)!
	booting := info.booting
	drop_owned(info)
	assert booting, 'Session state should be in building because we are just starting it'
	host.emit(Command{ action: .set_boot_task, target: session.clone(), task: task })!
}

pub fn (panel &DebugPanel) rerun_last_session() ! {
	host := panel.host()
	defer { drop_owned(host) }
	project := host.project_info(host.resource.get(), panel.project())!
	has_inventory := project.has_task_inventory
	drop_owned(project)
	if !has_inventory { return }
	last := host.last_scenario(host.resource.get(), panel.project())!
	defer { drop_owned(last) }
	if scheduled := last.get_clone() {
		mut buffer := ?Handle(none)
		if weak := scheduled.context.active_buffer_clone() {
			buffer = weak.upgrade()
			drop_owned(weak)
		}
		panel.start_session(scheduled.scenario.clone(), scheduled.context.task_context.clone(), buffer, scheduled.context.worktree_id)!
		drop_owned(scheduled)
	} else {
		if workspace := panel.inner.get().workspace.upgrade() {
			host.emit(Command{ action: .defer_new_process_modal, target: workspace, text: 'Debug' })!
		}
	}
}

pub fn register_session(weak &WeakPanel, session Handle, focus bool) !DebugSession {
	debug := register_session_inner(weak, session)!
	panel := weak.upgrade() or { return error('debuggerpanel: panel was dropped') }
	if focus { panel.activate_session(debug.clone())! }
	workspace := panel.inner.get().workspace.clone()
	host := panel.host()
	drop_owned(panel)
	if target := workspace.upgrade() {
		host.emit(Command{ action: .focus_panel, target: target })!
	} else {
		drop_owned(workspace)
		drop_owned(host)
		return error('debuggerpanel: workspace was dropped')
	}
	drop_owned(workspace)
	drop_owned(host)
	return debug
}

pub fn register_session_inner(weak &WeakPanel, session Handle) !DebugSession {
	panel := weak.upgrade() or { return error('debuggerpanel: panel was dropped') }
	host := panel.host()
	defer {
		drop_owned(panel)
		drop_owned(host)
		drop_owned(session)
	}
	info := host.session_info(host.resource.get(), &session)!
	subscription := host.listen(SubscriptionRequest{ kind: .session_events, target: session.downgrade(), panel: weak.clone() })!
	host.emit(Command{ action: .detach_subscription, target: subscription })!
	mut layout := ?string(none)
	if saved := host.persisted(PersistRequest{ operation: .get_layout, text: info.adapter.clone() }) {
		if saved.found { layout = saved.text.clone() }
		drop_owned(saved)
	}
	mut parent_id := ?u64(none)
	if parent := info.parent_clone() {
		parent_info := host.session_info(host.resource.get(), &parent)!
		parent_id = parent_info.session_id
		drop_owned(parent_info)
		drop_owned(parent)
	}
	drop_owned(info)
	entries := panel.entries()
	mut parent := ?DebugSession(none)
	for index in 0 .. entries.len {
		candidate := host.session_info(host.resource.get(), &entries[index].session.data.get().session)!
		matches := parent_id == ?u64(candidate.session_id)
		drop_owned(candidate)
		if matches {
			parent = entries[index].session.clone()
			break
		}
	}
	drop_owned(entries)
	panel.retain_sessions(.live, 0)!
	mut terminal := ?Handle(none)
	if candidate := optional_debug_clone(&parent) {
		defer { drop_owned(candidate) }
		running := host.running_info(host.resource.get(), &candidate.data.get().running)!
		terminal = running.terminal.clone()
		drop_owned(running)
	}
	debug := host.make_debug_session(CreateDebugSession{ project: panel.project().clone(), workspace: panel.inner.get().workspace.clone(), parent_terminal: terminal, session: session.clone(), serialized_layout: layout, axis: panel.position()!.axis() })!
	observer := host.listen(SubscriptionRequest{ kind: .running_state, target: debug.data.get().running.downgrade(), panel: weak.clone() })!
	host.emit(Command{ action: .detach_subscription, target: observer })!
	current := panel.entries()
	mut updated := []SessionEntry{cap: current.len + 1}
	mut inserted := false
	mut parent_entity := ?u64(none)
	if candidate := optional_debug_clone(&parent) {
		parent_entity = candidate.id()
		drop_owned(candidate)
	}
	for index in 0 .. current.len {
		assert current[index].session.id() != debug.id()
		mut children := current[index].children.clone()
		if parent_entity == ?u64(current[index].session.id()) { children << debug.downgrade() }
		updated << SessionEntry{ session: current[index].session.clone(), children: children }
		if parent_entity == ?u64(current[index].session.id()) {
			updated << SessionEntry{ session: debug.clone() }
			inserted = true
		}
	}
	if !inserted { updated << SessionEntry{ session: debug.clone() } }
	drop_owned(current)
	panel.replace_entries(updated)
	drop_owned(parent)
	return debug
}

pub fn (panel &DebugPanel) handle_restart_request(session Handle) ! {
	host := panel.host()
	defer { drop_owned(host) }
	mut root := session
	for {
		info := host.session_info(host.resource.get(), &root)!
		parent := info.parent_clone()
		drop_owned(info)
		if next := parent { root = next } else { break }
	}
	info := host.session_info(host.resource.get(), &root)!
	defer {
		drop_owned(info)
		drop_owned(root)
	}
	worktree := info.worktree_clone() or {
		host.report('Attempted to restart a non-running session')
		return
	}
	binary := info.binary_clone() or { panic('running session must have a binary') }
	entries := panel.entries()
	mut retained := []SessionEntry{}
	for index in 0 .. entries.len {
		candidate := host.session_info(host.resource.get(), &entries[index].session.data.get().session)!
		if candidate.session_id != info.session_id { retained << entries[index].clone() }
		drop_owned(candidate)
	}
	drop_owned(entries)
	panel.replace_entries(retained)
	shutdown := host.shutdown(host.resource.get(), &root, true)!
	host.detached(Job{ kind: .restart_session, panel: panel.downgrade(), host: host.clone(), session: root.clone(), worktree: worktree, binary: binary, shutdown_task: shutdown, creation: CreateSession{ label: info.label.clone(), has_label: info.has_label, adapter: info.adapter.clone(), task_context: info.task_context.clone(), quirks: info.quirks } })!
}

pub fn (panel &DebugPanel) label_for_child_session(parent &Handle, request &StartRequest) !OptionalText {
	host := panel.host()
	info := host.session_info(host.resource.get(), parent)!
	adapter := host.adapter(host.resource.get(), &info.adapter, request)!
	defer {
		drop_owned(info)
		drop_owned(adapter)
		drop_owned(host)
	}
	if adapter.found && adapter.has_child_label {
		return OptionalText{ found: true, text: adapter.child_label.clone() }
	}
	return OptionalText{}
}

pub fn (panel &DebugPanel) handle_start_debugging_request(request &StartRequest, parent Handle) ! {
	host := panel.host()
	info := host.session_info(host.resource.get(), &parent)!
	defer {
		drop_owned(host)
		drop_owned(info)
		drop_owned(parent)
	}
	worktree := info.worktree_clone() or {
		host.report('Attempted to start a child-session from a non-running session')
		return
	}
	mut binary := info.binary_clone() or {
		drop_owned(worktree)
		host.report('Attempted to start a child-session without a binary')
		return
	}
	binary = Binary{ payload: binary.payload.clone(), request_args: request.clone() }
	label := panel.label_for_child_session(&parent, request)!
	mut label_text := ''
	if label.found { label_text = label.text.clone() }
	creation := CreateSession{ label: label_text, has_label: label.found, adapter: info.adapter.clone(), task_context: info.task_context.clone(), parent: parent.clone(), quirks: info.quirks }
	host.detached(Job{ kind: .child_session, panel: panel.downgrade(), host: host.clone(), session: parent.clone(), worktree: worktree, binary: binary, creation: creation })!
}

pub fn (panel &DebugPanel) close_session(entity_id u64) ! {
	host := panel.host()
	entries := panel.entries()
	defer {
		drop_owned(entries)
		drop_owned(host)
	}
	for index in 0 .. entries.len {
		if entries[index].session.id() != entity_id { continue }
		debug := entries[index].session.clone()
		host.emit(Command{ action: .serialize_layout, target: debug.data.get().running.clone() })!
		info := host.session_info(host.resource.get(), &debug.data.get().session)!
		exists := host.session_exists(host.resource.get(), panel.project(), info.session_id)!
		should_prompt := exists && !info.terminated
		drop_owned(info)
		host.detached(Job{ kind: .close_session, panel: panel.downgrade(), host: host.clone(), session: debug.data.get().entity.clone(), entity_id: entity_id, should_prompt: should_prompt })!
		drop_owned(debug)
		return
	}
}

pub fn (mut job Job) run() ! {
	assert !job.started, 'debuggerpanel: job already consumed'
	job.started = true
	match job.kind {
		.deferred_start {
			// Context.defer_in upgrades a weak view and ignores a dropped view.
			panel := job.panel.upgrade() or { return }
			defer { drop_owned(panel) }
			panel.start_session(job.scenario_clone()!, job.context_clone()!, job.buffer_clone(), job.worktree_id)!
		}
		.start_session { job.run_start()! }
		.restart_session { job.run_restart()! }
		.child_session { job.run_child()! }
		.close_session { job.run_close()! }
	}
}

fn (job &Job) run_start() ! {
	session := job.session_clone()!
	defer { drop_owned(session) }
	job.start_pipeline(&session) or {
		message := err.msg()
		redacted := job.host.redact(job.host.resource.get(), &message) or {
			// A missing redactor must not expose the command or prevent shutdown.
			failure := 'debuggerpanel: redaction unavailable: ${err.msg()}'
			shutdown := job.host.shutdown(job.host.resource.get(), &session, false)!
			job.host.await_task(shutdown)!
			return error(failure)
		}
		job.host.report(redacted.clone())
		job.host.emit(Command{ action: .console_output, target: session.clone(), text: 'error: ${redacted}' }) or {}
		shutdown := job.host.shutdown(job.host.resource.get(), &session, false)!
		job.host.await_task(shutdown)!
		drop_owned(redacted)
		drop_owned(message)
	}
}

fn (job &Job) start_pipeline(session &Handle) ! {
	debug := register_session(&job.panel, session.clone(), true)!
	scenario := job.scenario_clone()!
	context := job.context_clone()!
	buffer := job.buffer_clone()
	defer {
		drop_owned(debug)
		drop_owned(scenario)
		drop_owned(context)
		drop_owned(buffer)
	}
	if scenario.has_build {
		mut weak := ?WeakHandle(none)
		if active := optional_handle_clone(&buffer) {
			weak = active.downgrade()
			drop_owned(active)
		}
		job.host.emit(Command{ action: .set_scenario, target: debug.data.get().running.clone(), scenario: scenario.clone(), context: scenario_context(context.clone(), job.worktree_id, weak) })!
	}
	definition := job.host.resolve_scenario(ResolveScenario{ running: debug.data.get().running.clone(), scenario: scenario.clone(), context: context.clone(), active_buffer: job.buffer_clone(), worktree_id: job.worktree_id })!
	worktree := job.worktree_clone()!
	task := job.host.start_boot(BootSession{ session: session.clone(), definition: definition, worktree: worktree, via_store: true })!
	job.host.await_task(task)!
}

fn (job &Job) run_restart() ! {
	if shutdown := job.shutdown_task_clone() {
		defer { drop_owned(shutdown) }
		job.host.await_task(shutdown.clone()) or { job.host.report(err.msg()) }
	}
	creation := job.creation_clone()!
	session := job.host.create_session(job.host.resource.get(), &creation)!
	drop_owned(creation)
	defer { drop_owned(session) }
	boot := job.host.start_boot(BootSession{ session: session.clone(), binary: job.binary_clone()!, worktree: job.worktree_clone()! })!
	debug := register_session(&job.panel, session.clone(), true)!
	drop_owned(debug)
	job.host.await_task(boot) or {
		message := err.msg()
		job.host.emit(Command{ action: .console_output, target: session.clone(), text: 'Session failed to restart with error: ${message}' }) or {}
		shutdown := job.host.shutdown(job.host.resource.get(), &session, false)!
		job.host.await_task(shutdown)!
		return error(message)
	}
}

fn (job &Job) run_child() ! {
	parent := job.session_clone()!
	creation := job.creation_clone()!
	defer {
		drop_owned(parent)
		drop_owned(creation)
	}
	session := job.host.create_session(job.host.resource.get(), &creation)!
	defer { drop_owned(session) }
	boot := job.host.start_boot(BootSession{ session: session.clone(), binary: job.binary_clone()!, worktree: job.worktree_clone()! })!
	// Read at registration time, after starting the child boot operation.
	current := job.host.session_info(job.host.resource.get(), &parent)!
	focus := !current.ever_stopped
	drop_owned(current)
	debug := register_session(&job.panel, session.clone(), focus)!
	drop_owned(debug)
	job.host.await_task(boot)!
}

fn (job &Job) run_close() ! {
	if job.should_prompt {
		message := 'This Debug Session is still running. Are you sure you want to terminate it?'
		options := ['Yes', 'No']
		answer := job.host.prompt(job.host.resource.get(), &message, &options) or { -1 }
		if answer == 1 { return }
	}
	view := job.session_clone()!
	job.host.emit(Command{ action: .shutdown_debug_view, target: view })!
	if panel := job.panel.upgrade() {
		panel.retain_sessions(.exclude_entity, job.entity_id)!
		mut core := unsafe { panel.inner.get() }
		core.gate.mutex.lock()
		if active := core.state.active_clone() {
			defer { drop_owned(active) }
			if active.id() == job.entity_id {
				core.state.active = if core.state.sessions.len > 0 {
					?DebugSession(core.state.sessions[0].session.clone())
				} else {
					?DebugSession(none)
				}
			}
		}
		core.gate.mutex.unlock()
		job.host.emit(Command{ action: .notify })!
		drop_owned(panel)
	}
}
