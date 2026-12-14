// SPDX-License-Identifier: GPL-3.0-or-later
module workspacedock

import math
import json2

pub struct DockRestoreState implements Owned, Drop {
mut:
	finished bool
	data     []DockData
}

fn (r &'a DockRestoreState) pending['a]() ?&'a DockData {
	if r.finished || r.data.len == 0 { return none }
	return &r.data[0]
}

fn (mut r DockRestoreState) discard_pending() {
	if !r.finished {
		for r.data.len > 0 {
			data := r.data.pop()
			_ = data
		}
	}
}

@[markused]
fn (mut r DockRestoreState) drop() {
	for r.data.len > 0 {
		data := r.data.pop()
		_ = data
	}
	unsafe { r.data.free() }
}

pub struct PanelEntry implements Owned, Drop {
mut:
	panel             PanelHandle
	size_state        PanelSizeState
	subscriptions     []Subscription
	last_default_size f32
}

@[markused]
fn (mut entry PanelEntry) drop() {
	for entry.subscriptions.len > 0 {
		mut sub := entry.subscriptions.pop()
		sub.drop()
	}
	unsafe { entry.subscriptions.free() }
	entry.panel.drop()
}

// All mutable Dock methods run in one GPUI update. A DockHandle serializes those
// updates and its lifetime-bound view keeps the read guard alive for references.
pub struct Dock implements Owned, Drop {
mut:
	dock_position   DockPosition
	panel_entries   []PanelEntry
	workspace       WeakWorkspace
	opened          bool
	active_index    ?int
	focus           FocusHandle
	restoration     DockRestoreState
	zoom_layer_open bool
	modal_layer     NativeResource
	subscriptions   []Subscription
	environment     Environment
	entity_id       u64
	released        bool
}

@[markused]
fn (mut d Dock) drop() {
	if d.released { return }
	d.released = true
	for d.panel_entries.len > 0 {
		mut entry := d.panel_entries.pop()
		entry.drop()
	}
	for d.subscriptions.len > 0 {
		mut sub := d.subscriptions.pop()
		sub.drop()
	}
	unsafe {
		d.panel_entries.free()
		d.subscriptions.free()
	}
	d.workspace.drop()
	d.restoration.drop()
	d.modal_layer.drop()
	d.environment.drop()
}

fn new_dock_state(position DockPosition, modal_layer NativeResource, workspace &WorkspaceHandle, environment Environment) Dock {
	env := environment.owner.get()
	id := env.api.entity_id(&env.resource)
	focus := env.api.focus_handle(&env.resource)
	mut subscriptions := []Subscription{}
	subscriptions << environment.subscribe(.dock_focus, id, []PanelHandle{})
	subscriptions << environment.subscribe(.workspace_zoom, id, []PanelHandle{})
	return Dock{ dock_position: position, workspace: workspace.downgrade(), focus: focus, modal_layer: modal_layer, subscriptions: subscriptions, environment: environment, entity_id: id }
}

pub fn new_dock(position DockPosition, modal_layer NativeResource, workspace &WorkspaceHandle, environment Environment) DockHandle {
	env := environment.clone()
	handle := dock_handle(new_dock_state(position, modal_layer, workspace, environment))
	host := env.owner.get()
	mut subscriptions := []Subscription{}
	subscriptions << env.subscribe(.workspace_focus_in, handle.owner.get().dock.entity_id, []PanelHandle{})
	subscriptions << env.subscribe(.dock_observe, handle.owner.get().dock.entity_id, []PanelHandle{})
	host.api.bind_dock(&host.resource, DockListeners{ dock: handle.downgrade(), subscriptions: subscriptions })
	return handle
}

pub fn (d &Dock) focus_handle() FocusHandle { return d.focus }

pub fn (d &Dock) position() DockPosition { return d.dock_position }

pub fn (d &Dock) is_open() bool { return d.opened }

fn (d &Dock) resizable() bool {
	env := d.environment.owner.get()
	return !(d.zoom_layer_open || env.api.modal_active(&env.resource, d.modal_layer.handle))
}

pub fn (d &Dock) panel(type_key &string) ?PanelHandle {
	index := d.panel_index_for_type(type_key) or { return none }
	return d.panel_entries[index].panel.clone()
}

pub fn (d &Dock) panel_index_for_type(type_key &string) ?int {
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if entry.panel.is_type(type_key) { return i }
	}
	return none
}

pub fn (d &Dock) panel_index_for_persistent_name(name &string) ?int {
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if entry.panel.persistent_name() == *name { return i }
	}
	return none
}

pub fn (d &Dock) panel_index_for_proto_id(id int) ?int {
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if remote := entry.panel.remote_id() {
			if remote == id { return i }
		}
	}
	return none
}

pub fn (d &'a Dock) panel_for_id['a](id u64) ?&'a PanelHandle {
	for i in 0 .. d.panel_entries.len {
		if d.panel_entries[i].panel.panel_id() == id { return &d.panel_entries[i].panel }
	}
	return none
}

pub fn (d &Dock) first_enabled_panel_idx() !int {
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if entry.panel.enabled() { return i }
	}
	return error("Couldn't find any enabled panel for the ${d.dock_position.label()} dock.")
}

fn (d &'a Dock) active_panel_entry['a]() ?&'a PanelEntry {
	index := d.active_index or { return none }
	if index < 0 || index >= d.panel_entries.len { return none }
	return &d.panel_entries[index]
}

fn (mut d Dock) active_panel_entry_mut() ?int {
	index := d.active_index or { return none }
	if index < 0 || index >= d.panel_entries.len { return none }
	return index
}

pub fn (d &Dock) active_panel_index() ?int { return d.active_index }

pub fn (mut d Dock) set_open(open bool) {
	if open != d.opened { d.restoration.discard_pending() }
	d.set_open_internal(open)
}

fn (mut d Dock) set_open_internal(open bool) {
	if open == d.opened { return }
	d.opened = open
	if entry := d.active_panel_entry() { entry.panel.set_active(open) }
	d.environment.notify()
}

pub fn (mut d Dock) set_panel_zoomed(panel &AnyView, zoomed bool) {
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if entry.panel.panel_id() == panel.panel.panel_id() {
			if zoomed != entry.panel.is_zoomed() { entry.panel.set_zoomed(zoomed) }
		} else if entry.panel.is_zoomed() {
			entry.panel.set_zoomed(false)
		}
	}
	d.serialize_workspace()
	d.environment.notify()
}

fn (d &Dock) serialize_workspace() {
	mut workspace := d.workspace.upgrade() or { return }
	defer { workspace.drop() }
	w := workspace.owner.get()
	w.api.serialize(&w.resource)
}

pub fn (d &Dock) zoom_out() {
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if entry.panel.is_zoomed() { entry.panel.set_zoomed(false) }
	}
}

pub fn (mut d Dock) add_panel(panel PanelHandle) int {
	priority := panel.activation_priority()
	mut low := 0
	mut high := d.panel_entries.len
	for low < high {
		middle := low + (high - low) / 2
		candidate := d.panel_entries[middle].panel.activation_priority()
		if candidate < priority { low = middle + 1 } else { high = middle }
	}
	index := low
	if index < d.panel_entries.len && d.panel_entries[index].panel.activation_priority() == priority {
		$if !prod {
			panic('Panels `${panel.panel_key()}` and `${d.panel_entries[index].panel.panel_key()}` have the same activation priority. Each panel must have a unique priority so the status bar order is deterministic.')
		}
	}
	if active := d.active_index {
		if active >= index { d.active_index = active + 1 }
	}
	size_state := panel.initial_size_state()
	default_size := panel.default_size()
	starts_open := panel.starts_open()
	mut subscriptions := []Subscription{}
	subscriptions << d.environment.subscribe(.panel_observe, panel.panel_id(), []PanelHandle{})
	subscriptions << d.environment.subscribe(.panel_position, panel.panel_id(), [panel.clone()])
	subscriptions << d.environment.subscribe(.panel_default_size, panel.panel_id(), [panel.clone()])
	subscriptions << d.environment.subscribe(.panel_event, panel.panel_id(), []PanelHandle{})
	new_entry := PanelEntry{ panel: panel, size_state: size_state, subscriptions: subscriptions, last_default_size: default_size }
	d.panel_entries.insert(index, new_entry)
	d.replay_pending_serialized_state()
	if starts_open {
		d.activate_panel_internal(index)
		d.set_open_internal(true)
	}
	d.environment.notify()
	return index
}

pub fn (mut d Dock) restore_serialized_state(serialized DockData) {
	if !d.restoration.finished {
		d.restoration.discard_pending()
		d.restoration.data << serialized
		d.replay_pending_serialized_state()
	} else if !d.waiting_for_active_panel(&serialized) {
		d.apply_serialized_state(&serialized)
	}
}

fn (d &Dock) waiting_for_active_panel(serialized &DockData) bool {
	if serialized.visible && serialized.active_panel.len > 0 {
		return d.panel_index_for_persistent_name(&serialized.active_panel[0]) == none
	}
	return false
}

fn (mut d Dock) replay_pending_serialized_state() {
	pending := d.restoration.pending() or { return }
	serialized := pending.clone()
	if d.waiting_for_active_panel(&serialized) {
		d.set_open_internal(serialized.visible)
	} else {
		d.apply_serialized_state(&serialized)
		d.restoration.discard_pending()
	}
}

fn (mut d Dock) apply_serialized_state(serialized &DockData) {
	if serialized.visible {
		if serialized.active_panel.len > 0 {
			if index := d.panel_index_for_persistent_name(&serialized.active_panel[0]) {
				d.activate_panel_internal(index)
			}
		}
	}
	if serialized.zoom {
		if panel := d.active_panel() { panel.set_zoomed(true) }
	}
	d.set_open_internal(serialized.visible)
}

pub fn (mut d Dock) finish_restoration() {
	d.restoration.discard_pending()
	d.restoration.finished = true
}

pub fn (mut d Dock) remove_panel(id u64) bool {
	mut index := -1
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if entry.panel.panel_id() == id {
			index = i
			break
		}
	}
	if index < 0 { return false }
	if active := d.active_index {
		if index < active {
			d.active_index = active - 1
		} else if index == active {
			d.active_index = none
			d.set_open(false)
		}
	}
	d.panel_entries.delete(index)
	d.environment.notify()
	return true
}

pub fn (d &Dock) panels_len() int { return d.panel_entries.len }

pub fn (mut d Dock) activate_panel(index int) {
	if d.active_index != ?int(index) { d.restoration.discard_pending() }
	d.activate_panel_internal(index)
}

fn (mut d Dock) activate_panel_internal(index int) {
	if d.active_index == ?int(index) { return }
	if entry := d.active_panel_entry() { entry.panel.set_active(false) }
	d.active_index = index
	if entry := d.active_panel_entry() { entry.panel.set_active(true) }
	d.environment.notify()
}

pub fn (d &'a Dock) visible_panel['a]() ?&'a PanelHandle {
	entry := d.visible_entry() or { return none }
	return &entry.panel
}

pub fn (d &'a Dock) active_panel['a]() ?&'a PanelHandle {
	entry := d.active_panel_entry() or { return none }
	return &entry.panel
}

fn (d &'a Dock) visible_entry['a]() ?&'a PanelEntry {
	if !d.opened { return none }
	return d.active_panel_entry()
}

pub fn (d &Dock) zoomed_panel() ?PanelHandle {
	entry := d.visible_entry() or { return none }
	if entry.panel.is_zoomed() { return entry.panel.clone() }
	return none
}

pub fn (d &Dock) panel_button_focus_handle() FocusHandle {
	mut panel := d.zoomed_panel() or { return d.focus }
	defer { panel.drop() }
	return panel.panel_focus_handle()
}

pub fn (d &Dock) active_panel_size() ?PanelSizeState {
	if !d.opened { return none }
	entry := d.active_panel_entry() or { return none }
	return entry.size_state.copy()
}

pub fn (d &Dock) stored_panel_size(panel &PanelHandle) ?f32 {
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if entry.panel.panel_id() == panel.panel_id() {
			return entry.size_state.copy().size or { entry.panel.default_size() }
		}
	}
	return none
}

pub fn (d &Dock) stored_panel_size_state(panel &PanelHandle) ?PanelSizeState {
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		if entry.panel.panel_id() == panel.panel_id() { return entry.size_state.copy() }
	}
	return none
}

pub fn (d &Dock) stored_active_panel_size() ?f32 {
	if !d.opened { return none }
	entry := d.active_panel_entry() or { return none }
	return entry.size_state.copy().size or { entry.panel.default_size() }
}

pub fn (mut d Dock) set_panel_size_state(panel &PanelHandle, state PanelSizeState) bool {
	for mut entry in d.panel_entries {
		if entry.panel.panel_id() == panel.panel_id() {
			entry.size_state = state
			d.environment.notify()
			return true
		}
	}
	return false
}

pub fn (mut d Dock) toggle_panel_flexible_size(panel &PanelHandle, size ?f32, flex ?f32) {
	for mut entry in d.panel_entries {
		if entry.panel.panel_id() != panel.panel_id() { continue }
		currently_flexible := entry.panel.has_flexible_size()
		if currently_flexible { entry.size_state.size = size } else { entry.size_state.flex = flex }
		key := entry.panel.panel_key()
		state := entry.size_state.copy()
		entry.panel.set_flexible_size(!currently_flexible)
		entry.panel.size_state_changed()
		d.environment.defer_persist(PersistTask{ workspace: d.workspace.clone(), entries: [PersistEntry{ key: key, state: state }] })
		d.environment.notify()
		return
	}
}

pub fn panel_uses_flexible_width(position DockPosition, panel &PanelHandle) bool {
	return position.axis() == .horizontal && panel.has_flexible_size()
}

fn resize_panel_entry(position DockPosition, mut entry PanelEntry, size ?f32, flex ?f32) PersistEntry {
	mut normalized := ?f32(none)
	if value := size { normalized = f32(math.round(math.max(value, resize_handle_size))) }
	if panel_uses_flexible_width(position, &entry.panel) {
		entry.size_state.flex = flex
	} else {
		entry.size_state.size = normalized
	}
	entry.panel.size_state_changed()
	return PersistEntry{ key: entry.panel.panel_key(), state: entry.size_state.copy() }
}

fn (mut d Dock) resize_active_panel(size ?f32, flex ?f32) {
	index := d.active_panel_entry_mut() or { return }
	state := resize_panel_entry(d.dock_position, mut d.panel_entries[index], size, flex)
	d.environment.defer_persist(PersistTask{ workspace: d.workspace.clone(), entries: [state] })
	d.environment.notify()
}

pub fn (mut d Dock) resize_panel_sizes(size ?f32, flex ?f32) {
	if d.should_resize_all_panels() {
		d.resize_all_panels(size, flex)
	} else {
		d.resize_active_panel(size, flex)
	}
}

pub fn (mut d Dock) reset_panel_sizes() {
	if d.should_resize_all_panels() {
		d.reset_all_panel_sizes()
	} else {
		d.reset_active_panel_size()
	}
}

fn (mut d Dock) reset_active_panel_size() { d.resize_active_panel(none, none) }

fn (mut d Dock) reset_all_panel_sizes() {
	entry := d.active_panel_entry() or { return }
	mut size := ?f32(none)
	if !panel_uses_flexible_width(d.dock_position, &entry.panel) {
		size = entry.panel.default_size()
	}
	d.resize_all_panels(size, none)
}

fn (d &Dock) should_resize_all_panels() bool {
	return d.environment.settings().resize_all_panels_in_dock[int(d.dock_position)]
}

fn (mut d Dock) resize_all_panels(size ?f32, flex ?f32) {
	index := d.active_index or { return }
	if index < 0 || index >= d.panel_entries.len { return }
	flexible := panel_uses_flexible_width(d.dock_position, &d.panel_entries[index].panel)
	mut entries := []PersistEntry{}
	for mut entry in d.panel_entries {
		if panel_uses_flexible_width(d.dock_position, &entry.panel) == flexible {
			entries << resize_panel_entry(d.dock_position, mut entry, size, flex)
		}
	}
	d.environment.defer_persist(PersistTask{ workspace: d.workspace.clone(), entries: entries })
	d.environment.notify()
}

pub fn (d &Dock) toggle_action() Action {
	return Action{
		name: match d.dock_position {
			.left { 'workspace::ToggleLeftDock' }
			.bottom { 'workspace::ToggleBottomDock' }
			.right { 'workspace::ToggleRightDock' }
		}
	}
}

fn (d &Dock) dispatch_context() KeyContext {
	env := d.environment.owner.get()
	return KeyContext{ platform_os: env.api.platform_os(&env.resource), identifiers: ['Dock'] }
}

pub fn (mut d Dock) clamp_panel_size(maximum f32) {
	limit := f32(math.abs(maximum - resize_handle_size))
	mut clamped := false
	for mut entry in d.panel_entries {
		if panel_uses_flexible_width(d.dock_position, &entry.panel) { continue }
		size := entry.size_state.size or { entry.panel.default_size() }
		if size > limit {
			entry.size_state.size = f32(math.max(limit, resize_handle_size))
			clamped = true
		}
	}
	if clamped { d.environment.notify() }
}

pub fn load_persisted_size_state(workspace &WorkspaceHandle, panel_key &string, environment &Environment) ?PanelSizeState {
	w := workspace.owner.get()
	mut workspace_id := ''
	if id := w.api.database_id(&w.resource) {
		workspace_id = id.str()
	} else {
		workspace_id = w.api.session_id(&w.resource) or { return none }
	}
	key := '${workspace_id}:${*panel_key}'
	raw := w.api.read_persisted(&w.resource, &panel_size_state_key, &key) or {
		message := err.msg()
		environment.log_error(&message)
		return none
	}
	if raw.values.len == 0 { return none }
	data := raw.values[0].clone()
	state := json2.decode[PanelSizeState](data, strict: true) or {
		message := err.msg()
		environment.log_error(&message)
		return none
	}
	return state
}
