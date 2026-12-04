// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

import sync.arc

struct ContextMenuState implements IClone {
	menu         Handle
	node         Node
	position     Point
	subscription Handle
}

struct PanelState {
mut:
	active         ?DebugSession
	sessions       []SessionEntry
	context_menu   ?ContextMenuState
	scheduled_last bool = true
	zoomed         bool
	subscriptions  []Handle
}

struct PanelCore {
	host      Host
	init      PanelInit
	workspace WeakHandle
mut:
	gate  Gate
	state PanelState
}

pub struct DebugPanel implements IClone {
	inner arc.Arc[PanelCore]
}

pub struct WeakPanel implements IClone {
	inner arc.Weak[PanelCore]
}

pub fn (panel &DebugPanel) downgrade() WeakPanel {
	return WeakPanel{ inner: panel.inner.downgrade() }
}

pub fn (weak &WeakPanel) upgrade() ?DebugPanel {
	if inner := weak.inner.upgrade() { return DebugPanel{ inner: inner } }
	return none
}

pub fn (panel &DebugPanel) strong_count() u64 { return u64(panel.inner.strong_count()) }

pub fn new_panel(workspace &Handle, host Host) !DebugPanel {
	assert workspace.kind == .workspace
	init := host.initialize(host.resource.get(), workspace)!
	panel := panel_from_init(workspace.downgrade(), host, init)
	core := panel.inner.get()
	focus := core.host.listen(SubscriptionRequest{ kind: .focus, target: core.init.focus.downgrade(), panel: panel.downgrade() })!
	breakpoints := core.host.listen(SubscriptionRequest{ kind: .breakpoint_store, target: core.init.project.downgrade(), panel: panel.downgrade() })!
	mut state := unsafe { panel.inner.get() }
	state.gate.mutex.lock()
	state.state.subscriptions << focus
	state.state.subscriptions << breakpoints
	state.gate.mutex.unlock()
	return panel
}

// Construct the local owning state after the host has created its native entities.
pub fn panel_from_init(workspace WeakHandle, host Host, init PanelInit) DebugPanel {
	return DebugPanel{ inner: arc.new(PanelCore{ host: host, init: init, workspace: workspace, gate: new_gate() }) }
}

pub fn (panel &DebugPanel) host() Host { return panel.inner.get().host.clone() }

pub fn (panel &'a DebugPanel) project['a]() &'a Handle { return &panel.inner.get().init.project }

pub fn (panel &DebugPanel) focus_handle() Handle { return panel.inner.get().init.focus.clone() }

fn (state &PanelState) active_clone() ?DebugSession {
	if value := state.active { return value.clone() }
	return none
}

pub fn (panel &DebugPanel) active_session() ?DebugSession {
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	return core.state.active_clone()
}

pub fn (panel &DebugPanel) running_state() ?Handle {
	if session := panel.active_session() {
		running := session.data.get().running.clone()
		drop_owned(session)
		return running
	}
	return none
}

pub fn (panel &DebugPanel) entries() []SessionEntry {
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	return core.state.sessions.clone()
}

fn (panel &DebugPanel) replace_entries(entries []SessionEntry) {
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	core.state.sessions = entries
	core.gate.mutex.unlock()
}

pub fn (panel &DebugPanel) focus_active_item() ! {
	if session := panel.active_session() {
		host := panel.host()
		running := host.running_info(host.resource.get(), &session.data.get().running)!
		host.emit(Command{ action: .focus_active_item, target: running.active_pane.clone() })!
		drop_owned(running)
		drop_owned(session)
		drop_owned(host)
	}
}

pub fn (panel &DebugPanel) activate_pane_in_direction(direction Direction) ! {
	if running := panel.running_state() {
		host := panel.host()
		host.emit(Command{ action: .activate_pane, target: running, direction: direction })!
		drop_owned(host)
	}
}

pub fn (panel &DebugPanel) activate_item(item PaneItem) ! {
	if running := panel.running_state() {
		host := panel.host()
		host.emit(Command{ action: .activate_item, target: running, item: item })!
		drop_owned(host)
	}
}

pub fn (panel &DebugPanel) activate_session_by_id(id u64) ! {
	host := panel.host()
	entries := panel.entries()
	defer {
		drop_owned(entries)
		drop_owned(host)
	}
	for index in 0 .. entries.len {
		info := host.session_info(host.resource.get(), &entries[index].session.data.get().session)!
		matches := info.session_id == id
		drop_owned(info)
		if matches {
			panel.activate_session(entries[index].session.clone())!
			return
		}
	}
}

pub fn (panel &DebugPanel) activate_session(session DebugSession) ! {
	entries := panel.entries()
	mut found := false
	for index in 0 .. entries.len {
		if entries[index].session.id() == session.id() {
			found = true
			break
		}
	}
	drop_owned(entries)
	assert found
	host := panel.host()
	host.emit(Command{ action: .focus, target: session.data.get().focus.clone() })!
	host.emit(Command{ action: .go_to_stack_frame, target: session.data.get().running.clone() })!
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	core.state.active = session
	core.gate.mutex.unlock()
	host.emit(Command{ action: .notify })!
	drop_owned(host)
}

pub enum SessionFilter {
	live
	exclude_entity
	exclude_session_id
}

pub fn (panel &DebugPanel) retain_sessions(filter SessionFilter, id u64) ! {
	host := panel.host()
	entries := panel.entries()
	mut kept := []SessionEntry{}
	defer {
		drop_owned(entries)
		drop_owned(host)
	}
	for index in 0 .. entries.len {
		if !keep_session(&host, &entries[index].session, filter, id)! { continue }
		mut children := []WeakDebugSession{}
		for child_index in 0 .. entries[index].children.len {
			if child := entries[index].children[child_index].upgrade() {
				keep := keep_session(&host, &child, filter, id)!
				drop_owned(child)
				if keep { children << entries[index].children[child_index].clone() }
			}
		}
		kept << SessionEntry{ session: entries[index].session.clone(), children: children }
	}
	panel.replace_entries(kept)
}

fn keep_session(host &Host, session &DebugSession, filter SessionFilter, id u64) !bool {
	if filter == .exclude_entity { return session.id() != id }
	info := host.session_info(host.resource.get(), &session.data.get().session)!
	keep := if filter == .live { !info.terminated } else { info.session_id != id }
	drop_owned(info)
	return keep
}

pub fn (panel &DebugPanel) toggle_thread_picker() ! {
	host := panel.host()
	host.emit(Command{ action: .toggle_popover, target: panel.inner.get().init.thread_picker.clone() })!
	drop_owned(host)
}

pub fn (panel &DebugPanel) toggle_session_picker() ! {
	host := panel.host()
	host.emit(Command{ action: .toggle_popover, target: panel.inner.get().init.session_picker.clone() })!
	drop_owned(host)
}

pub fn (panel &DebugPanel) toggle_zoom() ! {
	host := panel.host()
	defer { drop_owned(host) }
	if panel.is_zoomed() {
		host.emit(Command{ action: .emit_zoom_out })!
	} else {
		focus := panel.focus_handle()
		if !host.contains_focus(host.resource.get(), &focus)! {
			host.emit(Command{ action: .focus, target: focus.clone() })!
		}
		drop_owned(focus)
		host.emit(Command{ action: .emit_zoom_in })!
	}
}

pub fn persistent_name() string { return debug_panel_key.clone() }

pub fn panel_key() string { return debug_panel_key.clone() }

pub fn (panel &DebugPanel) position() !DockPosition {
	host := panel.host()
	settings := host.settings(host.resource.get())!
	position := settings.dock
	drop_owned(settings)
	drop_owned(host)
	return position
}

pub fn position_is_valid(_ DockPosition) bool { return true }

pub fn (panel &DebugPanel) set_position(position DockPosition) ! {
	host := panel.host()
	defer { drop_owned(host) }
	if position.axis() != panel.position()!.axis() {
		entries := panel.entries()
		for index in 0 .. entries.len {
			host.emit(Command{ action: .invert_axes, target: entries[index].session.data.get().running.clone() })!
		}
		drop_owned(entries)
	}
	host.emit(Command{ action: .set_dock, target: panel.inner.get().init.filesystem.clone(), dock: position })!
}

pub fn (panel &DebugPanel) default_size() !f32 {
	host := panel.host()
	settings := host.settings(host.resource.get())!
	size := if settings.dock == .bottom { settings.default_height } else { settings.default_width }
	drop_owned(settings)
	drop_owned(host)
	return size
}

pub fn remote_id() ?string { return 'DebugPanel' }

pub fn (panel &DebugPanel) icon() !OptionalText {
	host := panel.host()
	settings := host.settings(host.resource.get())!
	show := settings.button
	drop_owned(settings)
	drop_owned(host)
	return OptionalText{ found: show, text: if show { 'Debug' } else { '' } }
}

pub fn (panel &DebugPanel) icon_tooltip() !OptionalText {
	host := panel.host()
	settings := host.settings(host.resource.get())!
	show := settings.button
	drop_owned(settings)
	drop_owned(host)
	return OptionalText{ found: show, text: if show { 'Debug Panel' } else { '' } }
}

pub fn toggle_action() string { return 'debug_panel.ToggleFocus' }

pub fn pane() ?Handle { return none }

pub fn activation_priority() u32 { return 7 }

pub fn (panel &DebugPanel) hide_button_setting() Command {
	return Command{ action: .hide_status_button, target: panel.inner.get().init.filesystem.clone() }
}

pub fn (panel &DebugPanel) set_active(_ bool) {}

pub fn (panel &DebugPanel) is_zoomed() bool {
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	value := core.state.zoomed
	core.gate.mutex.unlock()
	return value
}

pub fn (panel &DebugPanel) set_zoomed(zoomed bool) ! {
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	core.state.zoomed = zoomed
	core.gate.mutex.unlock()
	host := panel.host()
	host.emit(Command{ action: .notify })!
	drop_owned(host)
}

pub struct DebuggerProvider implements IClone {
pub:
	panel DebugPanel
}

pub fn (provider &DebuggerProvider) start_session(scenario Scenario, context TaskContext, buffer ?Handle, worktree ?u64) ! {
	host := provider.panel.host()
	host.detached(Job{ kind: .deferred_start, panel: provider.panel.downgrade(), host: host.clone(), scenario: scenario, context: context, buffer: buffer, worktree_id: worktree })!
	drop_owned(host)
}

pub fn (provider &DebuggerProvider) spawn_task_or_modal(action string) ! {
	host := provider.panel.host()
	host.emit(Command{ action: .spawn_task_or_modal, text: action })!
	drop_owned(host)
}

pub fn (provider &DebuggerProvider) debug_scenario_scheduled() {
	provider.panel.set_scheduled_last(true)
}

pub fn (provider &DebuggerProvider) task_scheduled() { provider.panel.set_scheduled_last(false) }

fn (panel &DebugPanel) set_scheduled_last(value bool) {
	mut core := unsafe { panel.inner.get() }
	core.gate.mutex.lock()
	core.state.scheduled_last = value
	core.gate.mutex.unlock()
}

pub fn (provider &DebuggerProvider) debug_scenario_scheduled_last() bool {
	mut core := unsafe { provider.panel.inner.get() }
	core.gate.mutex.lock()
	value := core.state.scheduled_last
	core.gate.mutex.unlock()
	return value
}

pub fn (provider &DebuggerProvider) active_thread_state() !OptionalThreadState {
	session := provider.panel.active_session() or { return OptionalThreadState{} }
	host := provider.panel.host()
	defer {
		drop_owned(session)
		drop_owned(host)
	}
	running := host.running_info(host.resource.get(), &session.data.get().running)!
	id := running.thread_id or {
		drop_owned(running)
		return OptionalThreadState{}
	}
	drop_owned(running)
	info := host.session_info(host.resource.get(), &session.data.get().session)!
	defer { drop_owned(info) }
	if id in info.thread_states { return OptionalThreadState{ value: info.thread_states[id] } }
	return OptionalThreadState{}
}
