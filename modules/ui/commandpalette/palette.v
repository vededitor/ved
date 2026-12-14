// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

import sync
import sync.arc

pub struct RegistrationObserver implements Owned {
	host HostOwner
}

pub struct ToggleAction implements Owned {
	host HostOwner
}

pub struct PaletteFactory implements Owned {
	host      HostOwner
	focus     Entity
	query     string
	workspace WeakEntity
}

pub fn init(host &HostOwner) {
	h := host.get()
	h.register_settings(&h.native)
	h.init_hooks(&h.native)
	h.detach_subscription(h.observe_new(&h.native, RegistrationObserver{ host: host.clone() }))
}

pub fn (observer &RegistrationObserver) invoke(workspace &Entity) {
	register(workspace, &observer.host)
}

pub fn register(workspace &Entity, host &HostOwner) {
	h := host.get()
	h.register_toggle(&h.native, workspace, ToggleAction{ host: host.clone() })
}

pub fn (action &ToggleAction) invoke(workspace &Entity) {
	query := ''
	toggle(workspace, &query, &action.host)
}

pub fn toggle(workspace &Entity, query &string, host &HostOwner) {
	h := host.get()
	status := h.modal_status(&h.native, workspace)
	if status.palette_active {
		h.hide_modal(&h.native, workspace)
		return
	}
	if status.any_active && !h.hide_modal(&h.native, workspace) { return }
	mut focused := h.focused(&h.native)
	if focused.len == 0 { return }
	focus := focused.pop()
	h.show_modal(&h.native, workspace, PaletteFactory{ host: host.clone(), focus: focus, query: query.clone(), workspace: workspace.downgrade() })
}

pub fn build_palette(factory PaletteFactory) Palette {
	defer { drop_owned(factory) }
	return new_palette(factory.focus.clone(), &factory.query, factory.workspace.clone(), &factory.host)
}

fn new_delegate(commands []Command, focus Entity, workspace WeakEntity) DelegateData {
	return DelegateData{ all_commands: clone_commands(&commands), commands: commands, previous_focus: focus, workspace: workspace }
}

pub fn new_palette(focus Entity, query &string, workspace WeakEntity, host &HostOwner) Palette {
	h := host.get()
	mut actions := h.available_actions(&h.native)
	mut commands := []Command{}
	for actions.len > 0 {
		action := actions.pop_left()
		if h.is_hidden(&h.native, &action) {
			drop_owned(action)
			continue
		}
		name := humanize_action_name(&action.name)
		commands << new_command(name, action, none)
	}
	delegate := new_delegate(commands, focus, workspace)
	// One-shot action; there's nothing to reopen.
	native_picker := h.create_picker(&h.native, PickerConfig{})
	owner := arc.new(PickerCell{ host: host.clone(), native: native_picker, data: delegate })
	mut cell := unsafe { owner.get() }
	cell.mutex.value = sync.new_mutex()
	cell.mutex.initialized = true
	picker := Picker{ owner: owner }
	palette := Palette{ owner: arc.new(PaletteData{ native: h.create_palette(&h.native), picker: picker.clone() }) }
	mut guard := picker.owner.get().borrow_mut()
	guard.data.palettes << palette.downgrade()
	drop_owned(guard)
	h.bind_picker(&h.native, picker.downgrade())
	h.set_query(&h.native, &picker.owner.get().native, query)
	drop_owned(picker)
	return palette
}

pub fn (palette &Palette) set_query(query &string) {
	picker := &palette.owner.get().picker
	h := picker.owner.get().host.get()
	h.set_query(&h.native, &picker.owner.get().native, query)
}

pub fn (palette &Palette) focus_handle() Entity {
	picker := &palette.owner.get().picker
	h := picker.owner.get().host.get()
	return h.focus_handle(&h.native, &picker.owner.get().native)
}

pub fn (palette &Palette) remove_selected() {
	picker := &palette.owner.get().picker
	guard := picker.owner.get().borrow_mut()
	mut name := ?string(none)
	if command := guard.data.selected_command() {
		if command.usage != none { name = command.name.clone() }
	}
	drop_owned(guard)
	if command_name := name {
		task := picker.remove_command_history(command_name)
		picker.owner.get().host.get().detach(task)
	}
}

fn (data &'a DelegateData) selected_command['a]() ?&'a Command {
	if data.matches.len == 0 { return none }
	index := if data.selected_ix >= 0 && data.selected_ix < data.matches.len {
		data.matches[data.selected_ix].candidate_id
	} else {
		data.selected_ix
	}
	// this gets called in headless tests where there are no commands loaded
	// so we need to return an Option here
	if index < 0 || index >= data.commands.len { return none }
	return &data.commands[index]
}

pub fn (picker &Picker) match_count() int {
	guard := picker.owner.get().borrow_mut()
	count := guard.data.matches.len
	drop_owned(guard)
	return count
}

pub fn (picker &Picker) selected_index() int {
	guard := picker.owner.get().borrow_mut()
	index := guard.data.selected_ix
	drop_owned(guard)
	return index
}

pub fn (picker &Picker) set_selected_index(index int) {
	assert index >= 0
	mut guard := picker.owner.get().borrow_mut()
	guard.data.selected_ix = index
	drop_owned(guard)
}

fn (picker &Picker) ensure_history() {
	guard := picker.owner.get().borrow_mut()
	loaded := guard.data.query_history.loaded
	drop_owned(guard)
	if loaded { return }
	h := picker.owner.get().host.get()
	queries := h.recent_queries(&h.native) or { []string{} }
	mut update := picker.owner.get().borrow_mut()
	if !update.data.query_history.loaded {
		update.data.query_history.values = queries
		update.data.query_history.loaded = true
	}
	drop_owned(update)
}

pub fn (picker &Picker) select_history(direction Direction, query &string) ?string {
	initial := picker.owner.get().borrow_mut()
	use_history := if direction == .up {
		initial.data.selected_ix == 0 || initial.data.query_history.is_navigating()
	} else {
		initial.data.query_history.is_navigating()
	}
	drop_owned(initial)
	if !use_history { return none }
	picker.ensure_history()
	mut guard := picker.owner.get().borrow_mut()
	mut result := ?string(none)
	if direction == .up {
		if guard.data.selected_ix == 0 || guard.data.query_history.is_navigating() {
			if index := guard.data.query_history.previous(query) {
				result = guard.data.query_history.values[index].clone()
			}
		}
	} else if guard.data.query_history.is_navigating() {
		if index := guard.data.query_history.next(query) {
			result = guard.data.query_history.values[index].clone()
		} else {
			result = if guard.data.query_history.has_prefix {
				guard.data.query_history.prefix.clone()
			} else {
				''.clone()
			}
			guard.data.query_history.reset_cursor()
		}
	}
	drop_owned(guard)
	return result
}

pub fn (picker &Picker) dismissed() {
	guard := picker.owner.get().borrow_mut()
	mut parents := []WeakPalette{}
	if guard.data.palettes.len > 0 { parents << guard.data.palettes[0].clone() }
	drop_owned(guard)
	if parents.len > 0 {
		weak := parents.pop()
		if parent := weak.upgrade() {
			h := picker.owner.get().host.get()
			h.emit_dismiss(&h.native, &parent.owner.get().native)
			drop_owned(parent)
		}
		drop_owned(weak)
	}
}

pub fn (picker &Picker) command_usage() []UsageEntry {
	h := picker.owner.get().host.get()
	if !h.use_history(&h.native) { return []UsageEntry{} }
	return h.command_usage(&h.native) or { []UsageEntry{} }
}
