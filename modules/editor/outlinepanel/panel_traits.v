// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2

// The native settings adapter retains unrelated fields as their original JSON.
// The translated closures create the outline_panel section only when invoked
// and write only their selected field, matching get_or_insert_default().
pub struct OutlineSettingsContent implements IClone {
pub mut:
	dock         ?DockSide
	button       ?bool
	other_fields map[string]string
}

pub struct OutlineSettingsDocument implements IClone {
pub mut:
	outline_panel ?OutlineSettingsContent
	other_fields  map[string]string
}

pub struct OutlineSettingsMutation {
pub mut:
	dock   ?DockSide
	button ?bool
}

pub fn (mutation &OutlineSettingsMutation) apply(mut document OutlineSettingsDocument) {
	mut content := if current := (&document).outline_panel {
		current.clone()
	} else {
		OutlineSettingsContent{}
	}
	if dock := mutation.dock { content.dock = dock }
	if button := mutation.button { content.button = button }
	document.outline_panel = content
}

pub struct HideStatusItem {
pub mut:
	mutation OutlineSettingsMutation
}

pub fn (panel &OutlinePanel) activation_focus_handle(cx &OutlineContext) ?u64 {
	editor := cx.editor(panel.filter_editor) or { return none }
	return editor.focus_handle
}

pub fn OutlinePanel.persistent_name() string { return 'Outline Panel' }

pub fn OutlinePanel.panel_key() string { return outline_panel_key }

pub fn (panel &OutlinePanel) position(_window &Window, cx &OutlineContext) DockPosition {
	return match cx.settings.dock {
		.left { .left }
		.right { .right }
	}
}

pub fn (panel &OutlinePanel) position_is_valid(position DockPosition) bool {
	return position == .left || position == .right
}

pub fn (mut panel OutlinePanel) set_position(position DockPosition, mut _window Window, mut cx OutlineContext) {
	dock := match position {
		.left, .bottom { DockSide.left }
		.right { DockSide.right }
	}
	cx.emit(HostEffect{ kind: 'settings.update_file', fs_id: panel.fs_id, panel_id: panel.id, payload: json2.encode(OutlineSettingsMutation{ dock: dock }) })
}

pub fn (panel &OutlinePanel) default_size(_window &Window, cx &OutlineContext) f64 {
	return cx.settings.default_width
}

pub fn (panel &OutlinePanel) icon(_window &Window, cx &OutlineContext) ?string {
	return if cx.settings.button { ?string('ListTree') } else { none }
}

pub fn (panel &OutlinePanel) icon_tooltip(_window &Window, _cx &OutlineContext) ?string {
	return 'Outline Panel'
}

pub fn (panel &OutlinePanel) toggle_action() string { return 'ToggleFocus' }

pub fn (panel &OutlinePanel) starts_open(_window &Window, _cx &OutlineContext) bool {
	return panel.active
}

pub fn (mut panel OutlinePanel) set_active(active bool, mut window Window, mut cx OutlineContext) {
	id := panel.defer_root('set_active', 0, mut window, mut cx)
	mut operation := panel.root_operation(id) or { return }
	operation.active = active
	panel.root_operations[id] = operation
}

pub fn (mut panel OutlinePanel) finish_set_active(active bool, mut window Window, mut cx OutlineContext) {
	old_active := panel.active
	panel.active = active
	if old_active != active {
		panel.cancel_root_task(panel.lsp_outline_refresh_task, mut cx)
		panel.lsp_outline_refresh_task = none
		panel.cancel_outline_fetches(mut cx)
		if active && cx.workspace.id == panel.workspace_id {
			if editor := workspace_active_editor(&cx.workspace, &cx) {
				if panel.should_replace_active_item(editor.item_id) {
					panel.replace_active_editor(editor.item_id, editor.editor_id, mut window, mut cx)
				} else {
					panel.update_fs_entries(editor.editor_id, none, mut window, mut cx)
				}
				// The Rust closure returns here, before serialization, even when
				// update_fs_entries itself only schedules later work.
				return
			}
		}
		if !panel.pinned { panel.clear_previous(mut window, mut cx) }
	}
	panel.serialize(mut cx)
}

pub fn (panel &OutlinePanel) activation_priority() u32 { return 6 }

pub fn (panel &OutlinePanel) hide_button_setting(_cx &OutlineContext) ?HideStatusItem {
	return HideStatusItem{ mutation: OutlineSettingsMutation{ button: false } }
}

pub fn (panel &OutlinePanel) focus_handle_value(_cx &OutlineContext) u64 {
	return panel.focus_handle
}
