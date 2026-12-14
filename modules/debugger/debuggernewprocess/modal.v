module debuggernewprocess

import sync.arc

pub fn show(workspace &arc.Arc[Native], mode NewProcessMode, reveal_target []string, mut host Host, mut cx UiContext) ! {
	mut panel_reply := host.invoke(Request{ call: .panel, entity: workspace.get().id })!
	if panel_reply.handles.len == 0 { return }
	mut panel := panel_reply.handles.pop()
	defer { panel.drop() }
	task_store := allocate(Request{ call: .task_store, entity: workspace.get().id }, mut host)!
	languages := allocate(Request{ call: .languages, entity: workspace.get().id }, mut host)!
	project := allocate(Request{ call: .project, entity: workspace.get().id }, mut host)!
	// todo(debugger): get the buffer here (if the active item is an editor) and store it so we can pass it to start_session later
	operation := host.start(Request{ async_call: .task_contexts, entity: workspace.get().id })!
	identity := allocate(Request{ call: .new_entity, kind: .modal }, mut host)!
	attach := new_attach_mode([], workspace.downgrade(), project, mut host)!
	picker := allocate(Request{ call: .new_entity, kind: .picker, flag: true, text: 'embedded,list_measure_all' }, mut host)!
	configure := new_configure_mode(mut host)!
	task_modal := allocate(Request{ call: .new_entity, kind: .task_modal, entity: task_store.get().id, contexts: [arc.new(TaskContexts{})], texts: reveal_target, flag: false, weak: [workspace.downgrade()], retained: [task_store.clone()] }, mut host)!
	mut subscriptions := []arc.Arc[Native]{}
	for source in [picker.get().id, attach.attach_picker.get().id, task_modal.get().id] {
		subscriptions << allocate(Request{ call: .subscribe, entity: source, dismiss_listeners: [DismissListener{ target: identity.downgrade() }], text: 'DismissEvent' }, mut host)!
	}
	host.invoke(Request{ call: .toggle_modal, entity: workspace.get().id, other_entity: identity.get().id })!
	cx.detached << Work{ kind: .show, operation: [operation], target: [picker.downgrade()], workspace: [workspace.downgrade()], modal: [identity.downgrade()], configure: [configure.identity.downgrade()], cwd: [configure.cwd.downgrade()], task_modal: [task_modal.downgrade()], task_store: [task_store.clone()], languages: [languages] }
	cx.shown << NewProcessModal{
		identity:       identity
		workspace:      workspace.downgrade()
		debug_panel:    panel.downgrade()
		mode:           mode
		debug_picker:   new_debug_delegate(picker, panel.downgrade(), task_store)
		attach_mode:    attach
		configure_mode: configure
		task_mode:      TaskMode{ task_modal: task_modal }
		subscriptions:  subscriptions
	}
}

pub fn (modal &NewProcessModal) mode_focus_handle(mut host Host) !arc.Arc[Native] {
	entity := match modal.mode {
		.task { modal.task_mode.task_modal.get().id }
		.attach { modal.attach_mode.attach_picker.get().id }
		.launch { modal.configure_mode.program.get().id }
		.debug { modal.debug_picker.identity.get().id }
	}
	return allocate(Request{ call: .focus_handle, entity: entity }, mut host)
}

pub fn (modal &NewProcessModal) focus_handle(mut host Host) !arc.Arc[Native] {
	return modal.mode_focus_handle(mut host)
}

pub fn (modal &NewProcessModal) task_contexts() []arc.Arc[TaskContexts] {
	return modal.debug_picker.task_contexts.clone()
}

pub fn (modal &NewProcessModal) debug_scenario(debugger &string, mut host Host, cx &UiContext) !Work {
	if modal.mode !in [NewProcessMode.launch, .attach] { return Work{ kind: .convert, done: true } }
	request := if modal.mode == .launch {
		modal.configure_mode.debug_request(cx.windows, mut host)!
	} else {
		modal.attach_mode.debug_request()
	}
	label := suggested_label(&request, debugger, cx.windows)
	config := ZedDebugConfig{ adapter: debugger.clone(), label: label, request: request, stop_on_entry: if modal.mode == .launch {
		?bool(modal.configure_mode.stop_on_entry)
	} else {
		none
	} }
	mut adapter := host.invoke(Request{ call: .adapter, text: debugger.clone() })!
	if adapter.handles.len == 0 { return Work{ kind: .convert, done: true } }
	adapter_owner := adapter.handles.pop()
	operation := host.start(Request{ async_call: .convert_config, entity: adapter_owner.get().id, config: [config], retained: [adapter_owner] })!
	return Work{ kind: .convert, operation: [operation] }
}

pub fn (mut modal NewProcessModal) start_new_session(mut host Host, mut cx UiContext) ! {
	if modal.debugger.len == 0 { return }
	if modal.mode == .debug {
		modal.debug_picker.confirm(false, mut host, mut cx)!
		return
	}
	if modal.mode == .launch && modal.configure_mode.save_to_debug_json {
		modal.save_debug_scenario(mut host, mut cx)!
	}
	if modal.debug_picker.task_contexts.len == 0 { return }
	contexts := modal.debug_picker.task_contexts[0].get()
	context := if contexts.active.len > 0 { contexts.active[0].clone() } else { TaskContext{} }
	mut work := modal.debug_scenario(&modal.debugger[0], mut host, cx)!
	work.kind = .start
	work.mode = modal.mode
	work.context = [ScenarioContext{ task_context: context, worktree_id: contexts.worktree }]
	work.panel = [modal.debug_panel.clone()]
	work.modal = [modal.identity.downgrade()]
	work.done = false
	cx.detached << work
}

pub fn (mut modal NewProcessModal) save_debug_scenario(mut host Host, mut cx UiContext) ! {
	if modal.debugger.len == 0 { return }
	mut work := modal.debug_scenario(&modal.debugger[0], mut host, cx)!
	work.kind = .save
	work.contexts = modal.task_contexts()
	work.panel = [modal.debug_panel.clone()]
	work.modal = [modal.identity.downgrade()]
	work.done = false
	cx.detached << work
}

pub fn (mut modal NewProcessModal) set_mode(mode NewProcessMode, explicit_tab bool, mut host Host, mut cx UiContext) ! {
	modal.mode = mode
	if explicit_tab && mode == .attach && modal.debugger.len > 0 {
		update_attach_picker(mut modal.attach_mode, &modal.debugger[0], mut host, mut cx)!
	}
	mut focus := modal.mode_focus_handle(mut host)!
	defer { focus.drop() }
	host.invoke(Request{ call: .focus, entity: focus.get().id })!
	cx.focused = focus.get().id
	if explicit_tab { cx.notifications++ }
}

pub fn (mut modal NewProcessModal) select_adapter(adapter string, mut host Host, mut cx UiContext) ! {
	modal.debugger = [adapter]
	cx.notifications++
	if modal.mode == .attach {
		update_attach_picker(mut modal.attach_mode, &modal.debugger[0], mut host, mut cx)!
	}
}

pub fn (mut modal NewProcessModal) child_dismissed(mut cx UiContext) { cx.dismissed++ }
