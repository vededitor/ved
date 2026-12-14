// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/debugger_ui/src/dropdown_menus.rs.
module debuggerdropdownmenus

import sync.arc
import modules.foundation.utilcore

pub struct Entity implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

pub fn (mut entity Entity) drop() { entity.release(entity.id) }

pub fn entity(id u64, release fn (u64)) arc.Arc[Entity] {
	return arc.new(Entity{ id: id, release: release })
}

pub enum ThreadStatus {
	running
	stopped
	stepping
}

pub struct SessionSnapshot {
pub:
	id            u64
	parent_id     ?u64
	label         ?string
	compact       bool
	terminated    bool
	started       bool
	thread_status ?ThreadStatus
}

pub struct RunningSnapshot implements Copy {
pub:
	session_id    u64
	thread_id     ?i64
	terminated    bool
	thread_status ?ThreadStatus
}

pub struct Host implements Copy {
pub:
	session          fn (u64) !SessionSnapshot   = missing_session
	running          fn (u64) !RunningSnapshot   = missing_running
	new_context_menu fn () !arc.Arc[Entity]      = missing_menu
	activate_session fn (u64, arc.Arc[Entity]) ! = missing_activate
	close_session    fn (u64, u64) !             = missing_close
	cancel_menu      fn (u64) !                  = missing_cancel
	select_thread    fn (u64, i64) !             = missing_thread
}

fn missing_session(_ u64) !SessionSnapshot {
	return error('DebugSession reader adapter is unavailable')
}

fn missing_running(_ u64) !RunningSnapshot {
	return error('RunningState reader adapter is unavailable')
}

fn missing_menu() !arc.Arc[Entity] { return error('ContextMenu creation adapter is unavailable') }

fn missing_activate(_ u64, _ arc.Arc[Entity]) ! {
	return error('DebugPanel activate_session adapter is unavailable')
}

fn missing_close(_ u64, _ u64) ! { return error('DebugPanel close_session adapter is unavailable') }

fn missing_cancel(_ u64) ! { return error('ContextMenu cancellation adapter is unavailable') }

fn missing_thread(_ u64, _ i64) ! {
	return error('RunningState select_thread adapter is unavailable')
}

pub struct SessionTree implements Owned, Drop {
pub mut:
	root     arc.Arc[Entity]
	children []arc.Weak[Entity]
}

pub struct DebugPanel implements Owned, Drop {
pub mut:
	owner                  arc.Arc[Entity]
	sessions_with_children []SessionTree
	session_picker_handle  arc.Arc[Entity]
	thread_picker_handle   arc.Arc[Entity]
}

pub struct SessionListEntry implements Owned, Drop {
pub mut:
	ancestors []arc.Arc[Entity]
	leaf      arc.Arc[Entity]
}

pub enum Indicator {
	error
	conflict
	success
	loading
}

pub struct LabelElement {
pub:
	id              string = 'session-label'
	text            string
	margin_left_px  f32
	gap_rems        f32  = 0.5
	justify_between bool = true
	small           bool = true
	strikethrough   bool
	indicator       Indicator
}

pub fn (entry &SessionListEntry) label_element(depth u64, host &Host) !LabelElement {
	return label_element(entry, depth, host)
}

fn label_element(entry &SessionListEntry, depth u64, host &Host) !LabelElement {
	mut label := ''
	for ancestor in entry.ancestors {
		state := host.session(ancestor.get().id)!
		name := state.label or { '(child)'.clone() }
		label += name + ' » '
	}
	leaf := host.session(entry.leaf.get().id)!
	name := leaf.label or { '(child)'.clone() }
	label += name
	indicator := if leaf.terminated {
		Indicator.error
	} else if (leaf.thread_status or { ThreadStatus.running }) == .stopped {
		Indicator.conflict
	} else {
		Indicator.success
	}
	return LabelElement{
		text:           utilcore.truncate_and_trailoff(&label, 150)
		margin_left_px: f32(depth) * 16
		strikethrough:  leaf.terminated
		indicator:      indicator
	}
}

pub fn dropdown_label(label string) string { return utilcore.truncate_and_trailoff(&label, 50) }

pub struct SessionMenuEntry implements Owned, Drop {
pub mut:
	depth u64
mut:
	ancestors    []arc.Weak[Entity]
	leaf         arc.Arc[Entity]
	panel        arc.Weak[Entity]
	context_menu arc.Weak[Entity]
}

// The native menu can retain its render closure independently of the activation
// closure. Only activation owns a strong leaf; rendering upgrades weak handles.
pub struct SessionRenderTarget implements Owned, Drop {
pub:
	depth u64
mut:
	ancestors    []arc.Weak[Entity]
	leaf         arc.Weak[Entity]
	panel        arc.Weak[Entity]
	context_menu arc.Weak[Entity]
}

pub fn (entry &SessionMenuEntry) render_target() SessionRenderTarget {
	return session_render_target(entry)
}

fn session_render_target(entry &SessionMenuEntry) SessionRenderTarget {
	mut ancestors := []arc.Weak[Entity]{}
	for ancestor in entry.ancestors { ancestors << ancestor.clone() }
	return SessionRenderTarget{
		depth:        entry.depth
		ancestors:    ancestors
		leaf:         entry.leaf.downgrade()
		panel:        entry.panel.clone()
		context_menu: entry.context_menu.clone()
	}
}

pub struct Trigger {
pub:
	label            string
	small            bool = true
	strikethrough    bool
	indicator        Indicator
	gap_rems         f32 = 0.5
	rotation_seconds u32
	loading_icon     string
	loading_muted    bool
}

pub struct SessionMenu implements Owned, Drop {
pub mut:
	id                 string = 'debugger-session-list'
	trigger            Trigger
	entries            []SessionMenuEntry
	attach_bottom_left bool   = true
	tooltip            string = 'Select a Debug Session'
	handle             arc.Arc[Entity]
	context_menu       arc.Arc[Entity]
}

fn entries_for_panel(panel &DebugPanel, host &Host) ![]SessionListEntry {
	mut entries := []SessionListEntry{cap: panel.sessions_with_children.len * 3}
	mut position := 0
	for position < panel.sessions_with_children.len {
		tree := &panel.sessions_with_children[position]
		position++
		mut ancestors := []arc.Arc[Entity]{}
		mut leaves := []arc.Arc[Entity]{}
		if tree.children.len == 1 {
			if child := tree.children[0].upgrade() {
				state := host.session(child.get().id)!
				if state.compact {
					// Rust intentionally advances the underlying iterator again.
					position++
					ancestors << tree.root.clone()
					leaves << child.clone()
				}
			}
		}
		if leaves.len == 0 { leaves << tree.root.clone() }
		leaf := leaves.pop()
		entries << SessionListEntry{ ancestors: ancestors, leaf: leaf }
	}
	return entries
}

pub fn (panel &DebugPanel) render_session_menu(active_sessions []arc.Arc[Entity], running_states []arc.Arc[Entity], host &Host) ![]SessionMenu {
	return render_session_menu(panel, active_sessions, running_states, host)
}

fn render_session_menu(panel &DebugPanel, active_sessions []arc.Arc[Entity], running_states []arc.Arc[Entity], host &Host) ![]SessionMenu {
	defer { drop_owned(active_sessions) }
	defer { drop_owned(running_states) }
	if running_states.len == 0 { return []SessionMenu{} }
	sessions := entries_for_panel(panel, host)!
	defer { drop_owned(sessions) }
	mut trigger_label := 'Unknown Session'.clone()
	mut started := false
	if active_sessions.len > 0 {
		active := host.session(active_sessions[0].get().id)!
		trigger_label = active.label or { '(child)'.clone() }
		started = active.started
	}
	running := host.running(running_states[0].get().id)!
	indicator := if running.terminated {
		Indicator.error
	} else if !started {
		Indicator.loading
	} else if (running.thread_status or { ThreadStatus.running }) == .stopped {
		Indicator.conflict
	} else {
		Indicator.success
	}
	context_menu := host.new_context_menu()!
	mut depths := map[u64]u64{}
	defer { drop_owned(depths) }
	mut entries := []SessionMenuEntry{}
	for index in 0 .. sessions.len {
		entry := &sessions[index]
		leaf := host.session(entry.leaf.get().id)!
		parent_entity := if entry.ancestors.len > 0 {
			entry.ancestors[0].get().id
		} else {
			entry.leaf.get().id
		}
		parent_session := host.session(parent_entity)!
		mut depth := u64(0)
		if existing := depths[leaf.id] {
			depth = existing
		} else {
			if parent_id := parent_session.parent_id {
				if parent_depth := depths[parent_id] { depth = parent_depth + 1 }
			}
			depths[leaf.id] = depth
		}
		mut ancestors := []arc.Weak[Entity]{}
		for ancestor in entry.ancestors { ancestors << ancestor.downgrade() }
		entries << SessionMenuEntry{
			depth:        depth
			ancestors:    ancestors
			leaf:         entry.leaf.clone()
			panel:        panel.owner.downgrade()
			context_menu: context_menu.downgrade()
		}
	}
	trigger := Trigger{
		label:            dropdown_label(trigger_label)
		strikethrough:    running.terminated
		indicator:        indicator
		rotation_seconds: if indicator == .loading { u32(2) } else { u32(0) }
		loading_icon:     if indicator == .loading { 'LoadCircle' } else { '' }
		loading_muted:    indicator == .loading
	}
	menu := SessionMenu{ trigger: trigger, entries: entries, handle: panel.session_picker_handle.clone(), context_menu: context_menu }
	return [menu]
}

pub fn (entry &SessionMenuEntry) activate(host &Host) {
	panel := entry.panel.upgrade() or { return }
	host.activate_session(panel.get().id, entry.leaf.clone()) or {}
	drop_owned(panel)
}

pub struct CloseAction implements Owned, Drop {
mut:
	panel        arc.Weak[Entity]
	context_menu arc.Weak[Entity]
	entity_id    u64
}

pub fn (action &CloseAction) click(host &Host) {
	if panel := action.panel.upgrade() {
		host.close_session(panel.get().id, action.entity_id) or {}
		drop_owned(panel)
	}
	if menu := action.context_menu.upgrade() {
		host.cancel_menu(menu.get().id) or {}
		drop_owned(menu)
	}
}

pub struct RenderedEntry implements Owned, Drop {
pub mut:
	empty                  bool
	width_full             bool = true
	justify_between        bool = true
	group                  string
	label                  LabelElement
	close_id               string = 'close-debug-session'
	close_icon             string = 'Close'
	close_icon_small       bool   = true
	close_visible_on_hover string
	close_actions          []CloseAction
}

pub fn render_session_menu_entry(entry &SessionMenuEntry, host &Host) !RenderedEntry {
	target := entry.render_target()
	defer { drop_owned(target) }
	return render_session_target(&target, host)
}

pub fn render_session_target(target &SessionRenderTarget, host &Host) !RenderedEntry {
	mut ancestors := []arc.Arc[Entity]{}
	for weak in target.ancestors {
		ancestor := weak.upgrade() or {
			drop_owned(ancestors)
			return RenderedEntry{ empty: true }
		}
		ancestors << ancestor
	}
	leaf := target.leaf.upgrade() or {
		drop_owned(ancestors)
		return RenderedEntry{ empty: true }
	}
	session_entry := SessionListEntry{ ancestors: ancestors, leaf: leaf }
	defer { drop_owned(session_entry) }
	state := host.session(session_entry.leaf.get().id)!
	id := 'debug-session-${state.id}'
	entity_id := session_entry.leaf.get().id
	label := session_entry.label_element(target.depth, host)!
	close := CloseAction{ panel: target.panel.clone(), context_menu: target.context_menu.clone(), entity_id: entity_id }
	return RenderedEntry{ group: id.clone(), label: label, close_visible_on_hover: id, close_actions: [close] }
}

pub struct Thread implements IClone {
pub:
	id     i64
	name   string
	status ThreadStatus
}

pub struct ThreadMenuEntry implements Owned, Drop {
pub mut:
	label     string
	thread_id i64
mut:
	running_state arc.Arc[Entity]
}

pub fn (entry &ThreadMenuEntry) activate(host &Host) ! {
	host.select_thread(entry.running_state.get().id, entry.thread_id)!
}

pub struct ThreadMenu implements Owned, Drop {
pub mut:
	id_prefix          string = 'thread-list'
	session_id         u64
	trigger            string
	trigger_small      bool = true
	attach_bottom_left bool = true
	disabled           bool
	entries            []ThreadMenuEntry
	handle             arc.Arc[Entity]
}

pub fn (panel &DebugPanel) render_thread_dropdown(running_state &arc.Arc[Entity], threads []Thread, host &Host) ![]ThreadMenu {
	return render_thread_dropdown(panel, running_state, threads, host)
}

fn render_thread_dropdown(panel &DebugPanel, running_state &arc.Arc[Entity], threads []Thread, host &Host) ![]ThreadMenu {
	running := host.running(running_state.get().id)!
	mut selected := []string{}
	for item in threads {
		if id := running.thread_id {
			if id == item.id {
				selected << if item.name.len == 0 {
					'Tid: ${item.id}'
				} else {
					item.name.clone()
				}
				break
			}
		}
	}
	if selected.len == 0 { return []ThreadMenu{} }
	trigger := dropdown_label(selected.pop())
	mut entries := []ThreadMenuEntry{}
	for item in threads {
		name := if item.name.len == 0 { 'Tid: ${item.id}' } else { item.name.clone() }
		entries << ThreadMenuEntry{ label: utilcore.truncate_and_trailoff(&name, 150), thread_id: item.id, running_state: running_state.clone() }
	}
	menu := ThreadMenu{
		session_id: running.session_id
		trigger:    trigger
		disabled:   running.terminated
		entries:    entries
		handle:     panel.thread_picker_handle.clone()
	}
	return [menu]
}

// Explicit destruction of nested shared-owner collections also documents the
// Rust aggregate drop order at the missing native entity boundary.
pub fn (mut panel DebugPanel) drop() {
	panel.sessions_with_children.clear()
	panel.owner.drop()
	panel.session_picker_handle.drop()
	panel.thread_picker_handle.drop()
}

pub fn (mut entry SessionListEntry) drop() {
	entry.ancestors.clear()
	entry.leaf.drop()
}

pub fn (mut entry SessionMenuEntry) drop() {
	entry.ancestors.clear()
	entry.leaf.drop()
	entry.panel.drop()
	entry.context_menu.drop()
}

pub fn (mut target SessionRenderTarget) drop() {
	target.ancestors.clear()
	target.leaf.drop()
	target.panel.drop()
	target.context_menu.drop()
}

pub fn (mut menu SessionMenu) drop() {
	menu.entries.clear()
	menu.handle.drop()
	menu.context_menu.drop()
}

pub fn (mut action CloseAction) drop() {
	action.panel.drop()
	action.context_menu.drop()
}

pub fn (mut entry RenderedEntry) drop() { entry.close_actions.clear() }

pub fn (mut entry ThreadMenuEntry) drop() { entry.running_state.drop() }

pub fn (mut menu ThreadMenu) drop() {
	menu.entries.clear()
	menu.handle.drop()
}

pub fn (mut tree SessionTree) drop() {
	tree.root.drop()
	tree.children.clear()
}
