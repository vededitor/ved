// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

fn element(kind NodeKind, id string, styles []string) Node {
	mut style := []Style{cap: styles.len}
	for index in 0 .. styles.len { style << Style{ name: styles[index].clone() } }
	drop_owned(styles)
	return Node{ kind: kind, id: id, style: style }
}

fn divider(vertical bool) Node {
	return element(.divider, '', [if vertical { 'vertical' } else { 'horizontal' }])
}

fn control(panel &DebugPanel, id string, icon string, tooltip string, action_name string, action NativeAction, running ?Handle, disabled bool) Node {
	mut weak := ?WeakHandle(none)
	if target := optional_handle_clone(&running) {
		weak = target.downgrade()
		drop_owned(target)
	}
	drop_owned(running)
	mut focus := ?Handle(none)
	if action_name.len > 0 { focus = panel.focus_handle() }
	return Node{
		kind:           .icon_button
		id:             id
		icon:           icon
		tooltip:        tooltip
		tooltip_action: action_name
		disabled:       disabled
		focus:          focus
		style:          [Style{ name: 'icon_size', value: 'Small' }]
		bindings:       [Binding{
			kind:         .native
			panel:        panel.downgrade()
			host:         panel.host()
			weak_running: weak
			command:      Command{
				action: action
				text:   if action == .open_url {
					'https://zed.dev/docs/debugger'
				} else {
					''
				}
			}
		}]
	}
}

fn auxiliary_controls(panel &DebugPanel) []Node {
	return [
		control(panel, 'debug-new-session', 'Plus', 'Start Debug Session', 'Start', .dispatch_start, none, false),
		control(panel, 'debug-edit-debug-json', 'Code', 'Edit debug.json', '', .dispatch_open_debug_json, none, false),
		control(panel, 'debug-open-documentation', 'CircleHelp', 'Open Documentation', '', .open_url, none, false),
		control(panel, 'debug-open-logs', 'Notepad', 'Open Debug Adapter Logs', '', .dispatch_logs, none, false),
	]
}

pub fn (panel &DebugPanel) top_controls_strip() !Node {
	host := panel.host()
	settings := host.settings(host.resource.get())!
	side := settings.dock.axis() == .horizontal
	defer {
		drop_owned(host)
		drop_owned(settings)
	}
	mut outer := element(if side { .column } else { .row }, 'top-controls', ['w_full', 'py_1',
		'px_1p5', 'justify_between', 'border_b_1'])
	outer.style << Style{ name: 'border_color', value: 'theme.colors.border' }
	if side {
		outer.style << Style{ name: 'gap_1' }
		outer.style << Style{ name: 'height', value: settings.tab_height.str() }
	}
	mut left := element(.row, 'controls-primary', ['justify_between'])
	mut actions := element(.row, 'debug-actions', ['gap_1', 'w_full'])
	mut status := ThreadStatus.exited
	if running_handle := panel.running_state() {
		info := host.running_info(host.resource.get(), &running_handle)!
		session := host.session_info(host.resource.get(), &info.session)!
		status = info.status or { ThreadStatus.exited }
		if status == .running {
			actions.children << control(panel, 'debug-pause', 'DebugPause', 'Pause Program', 'Pause', .pause, running_handle.clone(), false)
		} else {
			actions.children << control(panel, 'debug-continue', 'DebugContinue', 'Continue Program', 'Continue', .continue_program, running_handle.clone(), status != .stopped)
			if info.capabilities.single_thread_execution {
				actions.children << control(panel, 'debug-continue-thread', 'DebugContinueThread', 'Continue Thread', 'ContinueThread', .continue_thread, running_handle.clone(), status != .stopped)
			}
		}
		actions.children << control(panel, 'step-over', 'DebugStepOver', 'Step Over', 'StepOver', .step_over, running_handle.clone(), status != .stopped)
		actions.children << control(panel, 'step-into', 'DebugStepInto', 'Step In', 'StepInto', .step_in, running_handle.clone(), status != .stopped)
		actions.children << control(panel, 'step-out', 'DebugStepOut', 'Step Out', 'StepOut', .step_out, running_handle.clone(), status != .stopped)
		actions.children << divider(true)
		actions.children << control(panel, 'debug-restart', 'RotateCcw', 'Rerun Session', 'RerunSession', .rerun_session, running_handle.clone(), false)
		actions.children << control(panel, 'debug-stop', 'Power', if info.capabilities.terminate_threads {
			'Terminate Thread'
		} else {
			'Terminate All Threads'
		}, 'Stop', .stop_thread, running_handle.clone(), session.terminated)
		if session.attached {
			actions.children << control(panel, 'debug-disconnect', 'DebugDetach', 'Detach', 'Detach', .detach_client, running_handle.clone(), status != .stopped && status != .running)
		}
		if settings.history_enabled {
			actions.children << divider(true)
			actions.children << Node{
				kind:     .split_button
				style:    [Style{ name: 'style', value: 'Outlined' }]
				children: [
					panel.render_history_button(&running_handle, status),
					panel.render_history_toggle_button(status, &running_handle),
				]
			}
		}
		drop_owned(info)
		drop_owned(session)
		drop_owned(running_handle)
	}
	left.children << actions
	if side { left.children << auxiliary_controls(panel) }
	outer.children << left
	mut right := element(.row, 'controls-secondary', ['gap_0p5'])
	if side { right.style << Style{ name: 'justify_between' } }
	mut threads := element(.row, 'thread-dropdown', []string{})
	if running_handle := panel.running_state() {
		info := host.running_info(host.resource.get(), &running_handle)!
		session := host.session_info(host.resource.get(), &info.session)!
		if session.started {
			widgets := host.render_widget(WidgetRequest{ widget: .thread_dropdown, running: running_handle.clone(), threads: info.threads.clone() })!
			if widgets.len > 0 {
				threads.children << widgets
				if !side {
					threads.style << Style{ name: 'gap_0p5' }
					threads.children << divider(true)
				}
			} else {
				drop_owned(widgets)
			}
		}
		drop_owned(info)
		drop_owned(session)
		drop_owned(running_handle)
	}
	right.children << threads
	mut sessions := element(.row, 'session-dropdown', ['gap_0p5'])
	sessions.children << host.render_widget(WidgetRequest{ widget: .session_menu, active_session: panel.active_session(), running: panel.running_state() })!
	if !side {
		sessions.children << auxiliary_controls(panel)
		mut close := element(.row, 'close-bottom-panel', ['pl_0p5', 'gap_1'])
		close.children << divider(true)
		close.children << control(panel, 'debug-close-panel', 'Close', 'Close Panel', '', .dispatch_toggle_bottom, none, false)
		sessions.children << close
	}
	right.children << sessions
	outer.children << right
	result := outer.clone()
	drop_owned(outer)
	return result
}

pub fn (panel &DebugPanel) render_history_button(running &Handle, status ThreadStatus) Node {
	return Node{
		kind:     .button
		id:       'debug-back-in-history'
		icon:     'HistoryRerun'
		tooltip:  'Step Back in Session History'
		disabled: status == .running || status == .stepping
		style:    [
			Style{ name: 'rounded_left' },
			Style{ name: 'layer', value: 'ModalSurface' },
			Style{ name: 'icon_size', value: 'Small' },
		]
		bindings: [Binding{ kind: .history_back, panel: panel.downgrade(), host: panel.host(), weak_running: running.downgrade() }]
	}
}

pub fn (panel &DebugPanel) render_history_toggle_button(status ThreadStatus, running &Handle) Node {
	trigger := Node{
		kind:     .button
		id:       'debug-back-in-history-menu-trigger'
		icon:     'ChevronDown'
		disabled: status == .running || status == .stepping
		style:    [
			Style{ name: 'rounded_right' },
			Style{ name: 'layer', value: 'ModalSurface' },
			Style{ name: 'selected_style', value: 'Tinted(Accent)' },
			Style{ name: 'width', value: 'rems_from_px(20)' },
			Style{ name: 'height', value: 'rems_from_px(20)' },
			Style{ name: 'icon_size', value: 'XSmall' },
		]
	}
	return Node{ kind: .popover, id: 'debug-back-in-history-menu', children: [trigger], style: [Style{ name: 'anchor', value: 'TopRight' }], bindings: [Binding{ kind: .history_menu, panel: panel.downgrade(), host: panel.host(), running: running.clone() }] }
}

pub fn (binding &Binding) menu() !Node {
	assert binding.kind == .history_menu
	running := binding.running_clone() or { return error('debuggerpanel: missing history running state') }
	state := binding.host.running_info(binding.host.resource.get(), &running)!
	info := binding.host.session_info(binding.host.resource.get(), &state.session)!
	defer {
		drop_owned(state)
		drop_owned(info)
	}
	mut menu := element(.column, 'history-context-menu', []string{})
	menu.children << Node{ kind: .button, text: 'Current State', bindings: [Binding{ kind: .history_select, panel: binding.panel.clone(), host: binding.host.clone(), running: running.clone(), index: none }] }
	if info.history_length > 0 { menu.children << divider(false) }
	mut index := info.history_length - 1
	for index >= 0 {
		menu.children << Node{ kind: .button, text: 'history-${index + 1}', bindings: [Binding{ kind: .history_select, panel: binding.panel.clone(), host: binding.host.clone(), running: running.clone(), index: index }] }
		index--
	}
	result := menu.clone()
	drop_owned(menu)
	return result
}

pub fn (panel &DebugPanel) deploy_context_menu(position Point) ! {
	running := panel.running_state() or { return }
	host := panel.host()
	info := host.running_info(host.resource.get(), &running)!
	defer {
		drop_owned(info)
		drop_owned(host)
		drop_owned(running)
	}
	mut node := element(.column, 'debug-context-menu', []string{})
	for index in 0 .. info.pane_items.len {
		item := info.pane_items[index]
		node.children << Node{
			kind:     .button
			text:     panel_item_label(item.item)
			style:    [
				Style{ name: 'toggleable', value: item.visible.str() },
				Style{ name: 'icon_position', value: 'End' },
			]
			bindings: [Binding{ kind: .context_item, panel: panel.downgrade(), host: host.clone(), item: item.item, was_visible: item.visible, position: position }]
		}
	}
	menu := host.create_menu(host.resource.get(), &node)!
	host.emit(Command{ action: .focus, target: menu.clone() })!
	subscription := host.listen(SubscriptionRequest{ kind: .dismiss_menu, target: menu.downgrade(), panel: panel.downgrade() })!
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	core.state.context_menu = ContextMenuState{ node: node, position: position, subscription: subscription, menu: menu }
	core.gate.mutex.unlock()
}

fn panel_item_label(item PaneItem) string {
	return match item {
		.console { 'Console' }
		.variables { 'Variables' }
		.breakpoint_list { 'Breakpoints' }
		.frames { 'Frames' }
		.modules { 'Modules' }
		.loaded_sources { 'Sources' }
		.terminal { 'Terminal' }
		.memory { 'Memory View' }
	}
}

fn (panel &DebugPanel) clear_context_menu() {
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	core.state.context_menu = none
	core.gate.mutex.unlock()
}

fn (panel &DebugPanel) context_clone() ?ContextMenuState {
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	return core.state.context_clone()
}

fn (state &PanelState) context_clone() ?ContextMenuState {
	if context := state.context_menu { return context.clone() }
	return none
}

pub fn (binding &Binding) invoke(position Point) ! {
	if binding.kind == .native {
		mut target := ?Handle(none)
		if weak := binding.weak_running_clone() {
			defer { drop_owned(weak) }
			target = weak.upgrade()
			if target == none { return }
		}
		if binding.command.action == .stop_thread {
			if running := optional_handle_clone(&target) {
				defer { drop_owned(running) }
				info := binding.host.running_info(binding.host.resource.get(), &running)!
				session := binding.host.session_info(binding.host.resource.get(), &info.session)!
				if session.building {
					task := binding.host.shutdown(binding.host.resource.get(), &info.session, false)!
					binding.host.emit(Command{ action: .detach_task, task: task })!
					drop_owned(info)
					drop_owned(session)
					drop_owned(target)
					return
				}
				drop_owned(info)
				drop_owned(session)
			}
		}
		binding.host.emit(Command{ action: binding.command.action, target: target, text: binding.command.text.clone() })!
		return
	}
	if binding.kind in [.history_back, .history_select] {
		mut running := ?Handle(none)
		if binding.kind == .history_back {
			if weak := binding.weak_running_clone() {
				defer { drop_owned(weak) }
				running = weak.upgrade()
			}
		} else {
			running = binding.running_clone()
		}
		target := running or { return }
		state := binding.host.running_info(binding.host.resource.get(), &target)!
		defer {
			drop_owned(target)
			drop_owned(state)
		}
		mut selected := binding.index
		if binding.kind == .history_back {
			info := binding.host.session_info(binding.host.resource.get(), &state.session)!
			index := info.active_history or { info.history_length }
			selected = if index > 0 { index - 1 } else { 0 }
			drop_owned(info)
		}
		binding.host.emit(Command{ action: .select_history, target: state.session.clone(), index: selected })!
		return
	}
	if binding.kind == .history_menu { return }
	panel := binding.panel.upgrade() or { return }
	defer { drop_owned(panel) }
	match binding.kind {
		.context_item {
			if running := panel.running_state() {
				binding.host.emit(Command{
					action:   if binding.was_visible {
						.remove_pane_item
					} else {
						.add_pane_item
					}
					target:   running
					item:     binding.item
					position: binding.position
				})!
			}
		}
		.dismiss_context {
			panel.clear_context_menu()
			binding.host.emit(Command{ action: .notify })!
		}
		.right_click {
			if running := panel.running_state() {
				if binding.host.has_pane_at(binding.host.resource.get(), &running, position)! {
					panel.deploy_context_menu(position)!
				}
				drop_owned(running)
			}
		}
		.panel_action { panel.dispatch_action(binding.panel_action)! }
		else {}
	}
}

pub fn (panel &DebugPanel) dispatch_action(action PanelAction) ! {
	match action {
		.pane_left { panel.activate_pane_in_direction(.left)! }
		.pane_right { panel.activate_pane_in_direction(.right)! }
		.pane_up { panel.activate_pane_in_direction(.up)! }
		.pane_down { panel.activate_pane_in_direction(.down)! }
		.focus_console { panel.activate_item(.console)! }
		.focus_variables { panel.activate_item(.variables)! }
		.focus_breakpoints { panel.activate_item(.breakpoint_list)! }
		.focus_frames { panel.activate_item(.frames)! }
		.focus_modules { panel.activate_item(.modules)! }
		.focus_sources { panel.activate_item(.loaded_sources)! }
		.focus_terminal { panel.activate_item(.terminal)! }
		.toggle_thread_picker { panel.toggle_thread_picker()! }
		.toggle_session_picker { panel.toggle_session_picker()! }
		.toggle_zoom { panel.toggle_zoom()! }
		.copy_arguments { panel.copy_debug_adapter_arguments()! }
		.toggle_expand {
			if running := panel.running_state() {
				host := panel.host()
				info := host.running_info(host.resource.get(), &running)!
				host.emit(Command{ action: .set_pane_zoomed, target: info.active_pane.clone(), flag: !info.pane_zoomed })!
				host.emit(Command{ action: .notify })!
				drop_owned(info)
				drop_owned(host)
				drop_owned(running)
			}
		}
	}
}

pub enum SessionEventKind {
	restart
	spawn_child
	other
}

pub struct SessionEvent implements IClone {
pub:
	kind    SessionEventKind
	request StartRequest
}

pub fn dispatch_subscription(subscription &SubscriptionRequest, event &SessionEvent) ! {
	panel := subscription.panel.upgrade() or { return }
	defer { drop_owned(panel) }
	match subscription.kind {
		.focus { panel.focus_active_item()! }
		.breakpoint_store, .running_state {
			host := panel.host()
			host.emit(Command{ action: .notify })!
			drop_owned(host)
		}
		.dismiss_menu {
			panel.clear_context_menu()
			host := panel.host()
			host.emit(Command{ action: .notify })!
			drop_owned(host)
		}
		.session_events {
			if session := subscription.target.upgrade() {
				match event.kind {
					.restart { panel.handle_restart_request(session)! }
					.spawn_child { panel.handle_start_debugging_request(&event.request, session)! }
					.other { drop_owned(session) }
				}
			}
		}
	}
}

fn welcome_button(panel &DebugPanel, id string, text string, icon string, action NativeAction) Node {
	return Node{
		kind:     .button
		id:       id
		text:     text
		icon:     icon
		style:    [
			Style{ name: 'icon_size', value: 'Small' },
			Style{ name: 'icon_color', value: 'Muted' },
		]
		bindings: [Binding{
			kind:    .native
			panel:   panel.downgrade()
			host:    panel.host()
			command: Command{
				action: action
				text:   if action == .open_url {
					'https://zed.dev/docs/debugger'
				} else {
					''
				}
			}
		}]
	}
}

pub fn (panel &DebugPanel) render() !Node {
	host := panel.host()
	settings := host.settings(host.resource.get())!
	defer {
		drop_owned(host)
		drop_owned(settings)
	}
	if running := panel.running_state() {
		info := host.running_info(host.resource.get(), &running)!
		if info.has_context_menu { panel.clear_context_menu() }
		drop_owned(info)
		drop_owned(running)
	}
	mut root := element(.column, 'debug-panel', ['size_full'])
	root.style << Style{ name: 'key_context', value: 'DebugPanel' }
	root.focus = panel.focus_handle()
	root.children << Node{ kind: .row, children: [panel.top_controls_strip()!] }
	for action in [PanelAction.pane_left, .pane_right, .pane_up, .pane_down, .focus_console,
		.focus_variables, .focus_breakpoints, .focus_frames, .focus_modules, .focus_sources,
		.focus_terminal, .toggle_thread_picker, .toggle_session_picker, .toggle_zoom, .toggle_expand,
		.copy_arguments] {
		root.bindings << Binding{ kind: .panel_action, panel: panel.downgrade(), host: host.clone(), panel_action: action }
	}
	if active := panel.active_session() {
		root.bindings << Binding{ kind: .right_click, panel: panel.downgrade(), host: host.clone() }
		if context := panel.context_clone() {
			root.children << Node{
				kind:     .deferred
				style:    [Style{ name: 'priority', value: '1' }]
				children: [Node{
					kind:     .anchor
					style:    [
						Style{ name: 'anchor', value: 'TopLeft' },
						Style{ name: 'x', value: context.position.x.str() },
						Style{ name: 'y', value: context.position.y.str() },
					]
					children: [Node{ kind: .entity, entity: context.menu.clone() }]
				}]
			}
			drop_owned(context)
		}
		root.children << Node{ kind: .entity, entity: active.data.get().entity.clone() }
		drop_owned(active)
		result := root.clone()
		drop_owned(root)
		return result
	}
	bottom := settings.dock == .bottom
	mut welcome := element(.column, 'debug-welcome', if bottom {
		['w_2_3', 'h_full', 'pr_8']
	} else {
		['w_full', 'h_1_3']
	})
	welcome.style << [Style{ name: 'items_center' }, Style{ name: 'justify_center' },
		Style{ name: 'gap_2' }]
	welcome.children << welcome_button(panel, 'spawn-new-session-empty-state', 'New Session', 'Plus', .dispatch_start)
	welcome.children << welcome_button(panel, 'edit-debug-settings', 'Edit debug.json', 'Code', .dispatch_open_debug_json)
	welcome.children << welcome_button(panel, 'open-debugger-docs', 'Debugger Docs', 'Book', .open_url)
	welcome.children << welcome_button(panel, 'spawn-new-session-install-extensions', 'Debugger Extensions', 'Blocks', .dispatch_extensions)
	project := host.project_info(host.resource.get(), panel.project())!
	has_breakpoints := project.has_breakpoints
	drop_owned(project)
	mut breakpoints := element(.column, 'base-breakpoint-list', if bottom {
		['min_w_1_3', 'h_full']
	} else {
		['size_full', 'h_2_3']
	})
	breakpoints.style << Style{ name: 'group', value: 'base-breakpoint-list' }
	mut header := element(.row, 'breakpoints-header', ['p_1p5', 'w_full', 'justify_between',
		'border_b_1'])
	header.style << [Style{ name: 'height', value: settings.tab_height.str() },
		Style{ name: 'border_color', value: 'theme.colors.border_variant' }]
	header.focus = panel.inner.get().init.breakpoint_list.clone()
	header.children << Node{ kind: .label, text: 'Breakpoints', style: [Style{ name: 'label_size', value: 'Small' }] }
	header.children << Node{ kind: .row, style: [Style{ name: 'visible_on_hover', value: 'base-breakpoint-list' }], children: host.render_widget(WidgetRequest{ widget: .breakpoint_controls, breakpoint_list: panel.inner.get().init.breakpoint_list.clone() })! }
	breakpoints.children << header
	if has_breakpoints {
		breakpoints.children << Node{ kind: .entity, entity: panel.inner.get().init.breakpoint_list.clone() }
	} else {
		breakpoints.children << Node{
			kind:     .column
			style:    [Style{ name: 'size_full' }, Style{ name: 'items_center' },
				Style{ name: 'justify_center' }]
			children: [Node{
				kind:  .label
				text:  'No Breakpoints Set'
				style: [
					Style{ name: 'label_size', value: 'Small' },
					Style{ name: 'color', value: 'Muted' },
				]
			}]
		}
	}
	mut content := element(.column, 'debug-empty-state', ['size_full', 'overflow_hidden', 'gap_1',
		'items_center', 'justify_center'])
	if bottom {
		mut row := element(.row, 'bottom-empty-state', ['size_full'])
		row.children << breakpoints
		mut first := divider(true)
		first.style << Style{ name: 'h_full' }
		row.children << first
		row.children << welcome
		mut last := divider(true)
		last.style << Style{ name: 'h_full' }
		row.children << last
		content.children << row
	} else {
		mut column := element(.column, 'side-empty-state', ['size_full'])
		column.children << welcome
		column.children << divider(false)
		column.children << breakpoints
		content.children << column
	}
	root.children << content
	result := root.clone()
	drop_owned(root)
	return result
}
