// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2
import modules.project.gitstore

pub struct ActionRegistration implements IClone {
pub mut:
	action   string
	handler  string
	deferred bool
}

pub fn outline_actions() []string {
	return ['CollapseAllEntries', 'CollapseSelectedEntry', 'ExpandAllEntries', 'ExpandSelectedEntry',
		'FoldDirectory', 'OpenSelectedEntry', 'RevealInFileManager', 'ScrollUp', 'ScrollDown',
		'ScrollCursorCenter', 'ScrollCursorTop', 'ScrollCursorBottom', 'SelectParent',
		'ToggleActiveEditorPin', 'ToggleSymbols', 'UnfoldDirectory', 'Toggle', 'ToggleFocus']
}

pub fn init(mut cx OutlineContext) []ActionRegistration {
	cx.emit(HostEffect{ kind: 'actions.register', message: 'outline_panel', payload: json2.encode(outline_actions()) })
	bindings := [
		ActionRegistration{ action: 'outline_panel::ToggleFocus', handler: 'toggle_focus' },
		ActionRegistration{ action: 'outline_panel::Toggle', handler: 'toggle' },
		ActionRegistration{ action: 'outline_panel::ToggleSymbols', handler: 'toggle_symbols', deferred: true },
	]
	cx.emit(HostEffect{ kind: 'workspace.observe_new', payload: json2.encode(bindings.clone()) })
	return bindings
}

pub fn OutlinePanel.load(workspace WorkspaceSnapshot, mut window Window, mut cx OutlineContext) !Pending[OutlinePanel] {
	if !workspace.alive { return error('workspace was released') }
	cx.workspace = workspace.clone()
	id := cx.allocate_id()
	mut operation := PanelLoadOperation{ id: id, workspace: workspace.clone() }
	if key := OutlinePanel.serialization_key(&workspace) {
		operation.waiting = cx.request(HostRequest{ kind: 'kvp.read', workspace_id: workspace.id, window_id: window.id, text: key })
	} else {
		operation.result = OutlinePanel.new(workspace, none, mut window, mut cx)
		operation.complete = true
		cx.notify()
	}
	cx.loads[id] = operation.clone()
	return OutlinePanel.finish_load(id, mut window, mut cx)
}

pub fn OutlinePanel.finish_load(id u64, mut window Window, mut cx OutlineContext) !Pending[OutlinePanel] {
	stored := (&cx).loads[id] or { return error('outline panel load no longer exists') }
	mut operation := stored.clone()
	if !operation.complete {
		request_id := operation.waiting or { return Pending[OutlinePanel]{ request_id: id } }
		reply := cx.take_reply(request_id) or { return Pending[OutlinePanel]{ request_id: id } }
		mut serialized := ?SerializedOutlinePanel(none)
		if reply.cancelled {
			return error('outline panel load cancelled')
		} else if failure := reply.failure {
			cx.emit(HostEffect{ kind: 'log.error', message: 'loading outline panel: ' + failure })
		} else {
			read := json2.decode[KeyValueRead](reply.payload) or {
				cx.emit(HostEffect{ kind: 'log.error', message: 'loading outline panel: ' + err.msg() })
				KeyValueRead{}
			}
			if value := read.value {
				serialized = json2.decode[SerializedOutlinePanel](value) or {
					cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
					none
				}
			}
		}
		if !cx.workspace.alive || cx.workspace.id != operation.workspace.id {
			return error('workspace was released while loading outline panel')
		}
		operation.result = OutlinePanel.new(cx.workspace.clone(), serialized, mut window, mut cx)
		operation.complete = true
		operation.waiting = none
		cx.notify()
		cx.loads[id] = operation.clone()
	}
	return Pending[OutlinePanel]{ request_id: id, value: operation.result }
}

pub fn OutlinePanel.new(workspace WorkspaceSnapshot, serialized ?SerializedOutlinePanel, mut window Window, mut cx OutlineContext) OutlinePanel {
	$if !ownership ? {
		$compile_error('Build the OutlinePanel translation with V -ownership')
	}
	id := cx.allocate_id()
	cx.panel_id = id
	cx.workspace = workspace.clone()
	filter_editor := cx.allocate_id()
	filter_focus := cx.allocate_id()
	focus := cx.allocate_id()
	scroll := cx.allocate_id()
	cx.editors[filter_editor] = EditorSnapshot{ id: filter_editor, full_mode: false, focus_handle: filter_focus, buffer: MultiBufferSnapshot{ singleton: true } }
	cx.emit(HostEffect{ kind: 'editor.create_single_line', id: filter_editor, editor_id: filter_editor, window_id: window.id, text: 'Search buffer symbols…', ids: [filter_focus] })
	cx.emit(HostEffect{ kind: 'focus_handle.create', id: focus, window_id: window.id })
	cx.emit(HostEffect{ kind: 'uniform_list_scroll_handle.create', id: scroll })
	mut panel := OutlinePanel{
		id:                 id
		fs_id:              workspace.fs_id
		project_id:         workspace.project_id
		workspace_id:       workspace.id
		active:             if saved := serialized { saved.active or { false } } else { false }
		focus_handle:       focus
		filter_editor:      filter_editor
		scroll_handle:      ScrollHandle{ id: scroll }
		observed_settings:  cx.settings.clone()
		observed_theme_key: cx.theme_settings_key.clone()
	}
	for kind in ['global.theme', 'global.settings', 'global.file_icons', 'focus',
		'workspace.active_item', 'filter.buffer_edited'] {
		subscription := cx.allocate_id()
		panel.subscriptions << subscription
		cx.emit(HostEffect{ kind: 'subscribe', id: subscription, panel_id: id, editor_id: filter_editor, workspace_id: workspace.id, window_id: window.id, message: kind })
	}
	if active := workspace_active_editor(&workspace, &cx) {
		panel.replace_active_editor(active.item_id, active.editor_id, mut window, mut cx)
	}
	return panel
}

pub fn OutlinePanel.serialization_key(workspace &WorkspaceSnapshot) ?string {
	identifier := if id := workspace.database_id {
		id.str()
	} else {
		workspace.session_id or { return none }
	}
	// Rust Debug formatting of the identifier produces a quoted, escaped string.
	return outline_panel_key + '-' + rust_debug_string(identifier)
}

fn rust_debug_string(value string) string {
	mut result := '"'
	for c in value.runes() {
		result += match c {
			`"` { '\\"' }
			`\\` { '\\\\' }
			`\n` { '\\n' }
			`\r` { '\\r' }
			`\t` { '\\t' }
			0 { '\\0' }
			else {
				if c < 32 || (c >= 127 && c <= 159) { '\\u{' + u32(c).hex() + '}' } else { c.str() }
			}
		}
	}
	return result + '"'
}

pub fn (mut panel OutlinePanel) serialize(mut cx OutlineContext) {
	if !cx.workspace.alive || cx.workspace.id != panel.workspace_id { return }
	key := OutlinePanel.serialization_key(&cx.workspace) or { return }
	panel.cancel_root_task(panel.pending_serialization, mut cx)
	id := cx.allocate_id()
	// serde serializes Option::None as null; json2 omits absent optional fields.
	// Keep the persisted schema identical to SerializedOutlinePanel in Rust.
	value := if panel.active { '{"active":true}' } else { '{"active":null}' }
	waiting := cx.request(HostRequest{ kind: 'kvp.write', workspace_id: panel.workspace_id, payload: json2.encode(KeyValueWrite{ key: key, value: value }) })
	panel.root_operations[id] = RootOperation{ id: id, kind: 'serialize', waiting: waiting }
	panel.pending_serialization = id
}

pub fn (panel &OutlinePanel) dispatch_context(mut window Window, mut cx OutlineContext) []string {
	mut result := cx.platform_key_context.clone()
	result << 'OutlinePanel'
	result << 'menu'
	filter := cx.editor(panel.filter_editor) or { return result }
	result << if window.is_focused(filter.focus_handle) { 'editing' } else { 'not_editing' }
	return result
}

pub struct ActiveEditor {
pub mut:
	item_id   u64
	editor_id u64
}

pub fn workspace_active_editor(workspace &WorkspaceSnapshot, cx &OutlineContext) ?ActiveEditor {
	if !workspace.alive { return none }
	item_id := workspace.active_item_id?
	item := cx.item(item_id)?
	editor_id := item.editor_id?
	editor := cx.editor(editor_id)?
	if !editor.full_mode { return none }
	return ActiveEditor{ item_id: item_id, editor_id: editor_id }
}

pub fn (panel &OutlinePanel) active_editor() ?u64 {
	item := panel.active_item_state?
	if !item.editor_alive { return none }
	return item.editor_id
}

pub fn (panel &OutlinePanel) active_item() ?u64 {
	item := panel.active_item_state?
	if !item.item_alive { return none }
	return item.item_id
}

pub fn (panel &OutlinePanel) should_replace_active_item(id u64) bool {
	current := panel.active_item() or { return true }
	return !panel.pinned && current != id
}

pub fn (mut panel OutlinePanel) toggle_active_editor_pin(mut window Window, mut cx OutlineContext) {
	panel.pinned = !panel.pinned
	if !panel.pinned {
		if active := workspace_active_editor(&cx.workspace, &cx) {
			if panel.should_replace_active_item(active.item_id) {
				panel.replace_active_editor(active.item_id, active.editor_id, mut window, mut cx)
			}
		}
	}
	cx.notify()
}

pub fn (mut panel OutlinePanel) toggle_symbols(mut window Window, mut cx OutlineContext) {
	if !panel.multi_buffer_active(&cx) { return }
	panel.hide_symbols_override = !panel.hide_symbols_active(&cx)
	panel.update_non_fs_items(mut window, mut cx)
	panel.remap_selection_for_hidden_symbols(mut window, mut cx)
	panel.update_cached_entries(none, mut window, mut cx)
	cx.notify()
}

pub fn (panel &OutlinePanel) selected_entry() ?PanelEntry {
	if panel.selection.kind == .none { return none }
	if entry := panel.selection.entry { return entry.clone() }
	return none
}

pub fn (mut panel OutlinePanel) select_entry(entry PanelEntry, focus bool, mut window Window, mut cx OutlineContext) {
	if focus { cx.focus(panel.focus_handle, mut window) }
	mut index := 0
	for i, cached in panel.cached_entries {
		if cached.entry.equals(&entry) {
			index = i
			break
		}
	}
	panel.selection = SelectedEntry{ kind: .valid, entry: entry, index: index }
	panel.autoscroll(mut cx)
	cx.notify()
}

pub fn file_name(path string) string {
	style := gitstore.PathStyle.local()
	mut current := path.clone()
	for {
		if name := style.file_name(current.clone()) { return name }
		current = style.parent(current) or { return path.clone() }
	}
	return path.clone()
}
