// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

import sync.arc

pub enum Element {
	empty
}

pub fn (mut vim Vim) render() Element { return .empty }

pub fn new_vim(editor &Handle, globals &Globals, host &Host) !SharedVim {
	initial := globals.settings.default_mode
	initial_mode := if globals.helix_enabled {
		match initial {
			.normal { Mode.helix_normal }
			.insert { Mode.insert }
			else { panic('Invalid default mode') }
		}
	} else {
		initial
	}
	previous := if globals.helix_enabled { Mode.helix_normal } else { Mode.normal }
	state := Vim{ id: host.allocate_vim_id(host.runtime.resource())!, mode: initial_mode, last_mode: previous, editor_ref: editor.downgrade() }
	value := SharedVim{ owner: arc.new(VimCell{ values: [state] }) }
	mut cell := unsafe { value.owner.get() }
	cell.values[0].self_ref = [value.downgrade()]
	for kind in [RequestKind.observe_keystrokes, .subscribe_editor] {
		mut reply := host.editor_call(editor, Request{ kind: kind, vim_id: value.id(), listeners: [value.downgrade()] })!
		defer { reply.drop() }
		if reply.handles.len == 0 {
			return error('vimcore: event adapter returned no owned subscription')
		}
		cell.values[0].subscriptions << reply.handles.clone()
	}
	return value
}

pub fn (vim &Vim) editor() ?Handle { return vim.editor_ref.upgrade() }

pub fn (vim &Vim) workspace(host &Host) !OptionalHandle {
	mut reply := host.call(Request{ kind: .workspace_for_window, window_id: host.window_id })!
	defer { reply.drop() }
	if reply.handles.len == 0 { return OptionalHandle{} }
	return OptionalHandle{ values: [reply.handles[0].clone()] }
}

pub fn pane_with_focus(workspace &Handle, host &Host) !OptionalHandle {
	mut reply := host.call(Request{ kind: .focused_pane, target_id: workspace.id(), window_id: host.window_id })!
	defer { reply.drop() }
	if reply.handles.len == 0 { return OptionalHandle{} }
	mut pane := reply.handles[0].clone()
	defer { pane.drop() }
	mut response := host.call(Request{ kind: .pane_contains_focus, target_id: pane.id(), window_id: host.window_id })!
	defer { response.drop() }
	if !response.flag { return OptionalHandle{} }
	return OptionalHandle{ values: [pane.clone()] }
}

pub fn (vim &Vim) pane(host &Host) !OptionalHandle {
	mut workspace := vim.workspace(host)!
	defer { workspace.drop() }
	if workspace.values.len == 0 { return OptionalHandle{} }
	return pane_with_focus(&workspace.values[0], host)!
}

pub fn (mut vim Vim) update_editor(request Request, host &Host) !Reply {
	return vim.call_editor(request, host)!
}

pub fn (mut vim Vim) editor_selections(host &Host) ![]AnchorRange {
	mut editor := vim.editor() or { return []AnchorRange{} }
	defer { editor.drop() }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	mut ranges := []AnchorRange{}
	for selection in snap.data().anchors {
		ranges << AnchorRange{ start: selection.tail(), end: selection.head() }
	}
	return ranges
}

pub fn deactivate(editor &Handle, mut globals Globals, host &Host) ! {
	host.editor_call_void(editor, Request{ kind: .set_cursor, count: u64(globals.editor_cursor or { CursorShape.bar }) })!
	for flag in [SettingFlag{ kind: .set_clip, value: false },
		SettingFlag{ kind: .set_collapse_matches, value: false },
		SettingFlag{ kind: .set_input_enabled, value: true },
		SettingFlag{ kind: .set_expects_character_input, value: true },
		SettingFlag{ kind: .set_autoindent, value: true },
		SettingFlag{ kind: .set_line_mode, value: false }] {
		host.editor_call_void(editor, Request{ kind: flag.kind, flag: flag.value })!
	}
	host.editor_call_void(editor, Request{ kind: .remove_addon })!
	host.editor_call_void(editor, Request{ kind: .set_relative_lines, optional_flag: none })!
	if globals.focused.len > 0 {
		if mut focused := globals.focused[0].upgrade() {
			defer { focused.drop() }
			if focused.id() == editor.id() { globals.focused = []WeakVim{} }
		}
	}
}

pub fn (value &SharedVim) action(editor &Handle, kind ActionKind, host &Host) ! {
	mut reply := host.editor_call(editor, Request{ kind: .register_action, vim_id: value.id(), action_kind: kind, bindings: [ActionBinding{ vim: value.downgrade(), kind: kind }] })!
	defer { reply.drop() }
	if reply.handles.len == 0 {
		return error('vimcore: action adapter returned no owned subscription')
	}
	mut cell := unsafe { value.owner.get() }
	cell.values[0].subscriptions << reply.handles.clone()
}

struct SettingsObserverState implements Owned, Drop {
mut:
	editor            WeakHandle
	was_enabled       bool
	was_helix_enabled bool
	was_toggle        bool
}

pub struct SettingsObserver implements Owned, IClone, Drop {
	owner arc.Arc[SettingsObserverState]
}

pub fn (s &SettingsObserver) clone() SettingsObserver {
	return SettingsObserver{ owner: s.owner.clone() }
}

@[markused]
pub fn (mut s SettingsObserver) drop() { s.owner.drop() }

@[markused]
fn (mut s SettingsObserverState) drop() { s.editor.drop() }

pub fn register(editor &Handle, window_present bool, mut globals Globals, host &Host) !SettingsRegistration {
	if !window_present { return SettingsRegistration{} }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	if !snap.data().use_modal_editing { return SettingsRegistration{} }
	observer := SettingsObserver{ owner: arc.new(SettingsObserverState{ editor: editor.downgrade(), was_enabled: enabled(globals), was_helix_enabled: globals.helix_enabled, was_toggle: globals.settings.toggle_relative_line_numbers }) }
	host.editor_call_void(editor, Request{ kind: .observe_settings, observers: [observer.clone()] })!
	if enabled(globals) {
		mut value := activate(editor, mut globals, host)!
		value.drop()
	}
	return SettingsRegistration{ observers: [observer] }
}

pub fn (observer &SettingsObserver) settings_changed(mut globals Globals, host &Host) ! {
	mut state := unsafe { observer.owner.get() }
	mut editor := state.editor.upgrade() or { return }
	defer { editor.drop() }
	now_enabled := enabled(globals)
	helix_enabled := globals.helix_enabled
	toggle := globals.settings.toggle_relative_line_numbers
	if now_enabled && state.was_enabled && toggle != state.was_toggle {
		mut relative := ?bool(none)
		if toggle {
			mut addon := host.editor_call(&editor, Request{ kind: .editor_addon })!
			defer { addon.drop() }
			if addon.vims.len > 0 { relative = addon.vims[0].mode() != .insert }
		}
		host.editor_call_void(&editor, Request{ kind: .set_relative_lines, optional_flag: relative })!
	}
	helix_changed := state.was_helix_enabled != helix_enabled
	state.was_toggle = toggle
	state.was_helix_enabled = helix_enabled
	changed := state.was_enabled != now_enabled || (state.was_enabled && helix_changed)
	if !changed { return }
	if state.was_enabled { deactivate(&editor, mut globals, host)! }
	state.was_enabled = now_enabled
	if now_enabled {
		mut value := activate(&editor, mut globals, host)!
		value.drop()
	}
}
