// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/tabular_data_preview/src/tabular_data_preview.rs.
module tabulardatapreview

import sync.arc

pub enum NavigationDirection {
	up
	down
	left
	right
}

pub enum MoveUnit {
	/// Move one cell. Default when `unit` is omitted in JSON keybindings.
	cell
	/// Move by one visible page (vertical only; horizontal degrades to `Cell`).
	page
	/// Jump to the first or last cell on the axis.
	edge
}

pub struct MoveFocusedCell implements Owned {
pub:
	direction NavigationDirection
	unit      MoveUnit
}

pub struct ExtendSelection implements Owned {
pub:
	direction NavigationDirection
	unit      MoveUnit
}

pub struct EditorToken {
pub:
	id u64
}

pub struct TableToken {
pub:
	id           u64
	focus_handle u64
}

pub struct EditorInfo {
pub:
	tabular_format bool
	singleton      bool
	local_file     bool
	file_name      ?string
}

pub type EditorLookup = fn (id u64) !EditorInfo
pub type Cancel = fn (id u64)

pub fn noop_cancel(_ u64) {}

pub struct Subscription implements Drop {
	id     u64
	cancel Cancel = noop_cancel
mut:
	cancellations arc.Atomic[int]
}

pub fn new_subscription(id u64, cancel Cancel) Subscription {
	return Subscription{ id: id, cancel: cancel, cancellations: arc.new_atomic(0) }
}

pub fn (s &Subscription) cancellation_counter() arc.Atomic[int] { return s.cancellations.clone() }

pub fn (mut s Subscription) drop() {
	s.cancel(s.id)
	s.cancellations.add(1)
	s.cancellations.drop()
}

pub struct ParseTask implements Drop {
	id     u64
	cancel Cancel = noop_cancel
mut:
	cancellations arc.Atomic[int]
}

pub fn new_parse_task(id u64, cancel Cancel) ParseTask {
	return ParseTask{ id: id, cancel: cancel, cancellations: arc.new_atomic(0) }
}

pub fn (task &ParseTask) cancellation_counter() arc.Atomic[int] {
	return task.cancellations.clone()
}

pub fn (mut task ParseTask) drop() {
	task.cancel(task.id)
	task.cancellations.add(1)
	task.cancellations.drop()
}

pub type Subscribe = fn (entity_id u64, table_notification bool) !Subscription
pub type CreateTable = fn () !arc.Arc[TableToken]
pub type Parse = fn (editor_id u64, smart_debounce bool) !ParseTask

pub struct Host {
pub:
	lookup       EditorLookup = unavailable_lookup
	subscribe    Subscribe    = unavailable_subscribe
	create_table CreateTable  = unavailable_table
	parse        Parse        = unavailable_parse
}

pub fn unavailable_lookup(_ u64) !EditorInfo {
	return error('Editor snapshot adapter is not connected')
}

pub fn unavailable_subscribe(_ u64, _ bool) !Subscription {
	return error('GPUI subscribe/observe adapter is not connected')
}

pub fn unavailable_table() !arc.Arc[TableToken] {
	return error('TableView::new adapter is not connected')
}

pub fn unavailable_parse(_ u64, _ bool) !ParseTask {
	return error('parser::parse_from_active_editor adapter is not connected')
}

pub struct EditorState {
pub:
	editor       arc.Arc[EditorToken]
	subscription Subscription
}

/// Editor-backed adapter: watches an [`Editor`], parses its buffer into a [`crate::types::TableLikeContent`],
/// and feeds the result to an embedded [`TableView`] that owns all grid rendering.
pub struct Preview {
mut:
	/// The reusable tabular viewer this adapter drives.
	table               arc.Arc[TableToken]
	active_editor_state EditorState
	parsing_task        ?ParseTask
	is_parsing          bool
	parse_error         ?string
	/// Time when the last parsing operation ended, used for smart debouncing
	last_parse_end_time ?i64
	/// Forwards the table's notifications so observers of this pane (e.g. `cx.condition` in
	/// tests, or anything watching for the mapping/list-state to settle) see them too.
	table_subscription Subscription
}

pub struct Pane {
pub:
	id u64
pub mut:
	previews      []Preview
	active_index  int = -1
	focused       bool
	activated     bool
	notifications int
}

pub struct Workspace {
pub mut:
	panes              []Pane
	active_pane        int
	active_editor      ?arc.Arc[EditorToken]
	adjacent_pane      int
	editor_focused     bool
	notifications      int
	actions_registered bool
}

pub struct Registration {
pub:
	actions []string
}

pub fn register_application() Registration {
	return Registration{['OpenPreview', 'OpenPreviewToTheSide', 'ClearSelection']}
}

pub fn register(mut workspace Workspace) { workspace.actions_registered = true }

pub fn open_preview_in_pane(editor arc.Arc[EditorToken], mut pane Pane, host &Host) ! {
	activate_or_add_preview(editor, mut pane, true, host)!
}

pub fn open_preview_to_the_side_of_pane(mut workspace Workspace, editor arc.Arc[EditorToken], host &Host) ! {
	if workspace.adjacent_pane < 0 || workspace.adjacent_pane >= workspace.panes.len {
		return error('workspace adjacent pane adapter returned an invalid pane')
	}
	activate_or_add_preview(editor.clone(), mut workspace.panes[workspace.adjacent_pane], false, host)!
	workspace.editor_focused = true
	workspace.notifications++
}

pub fn activate_or_add_preview(editor arc.Arc[EditorToken], mut pane Pane, focus bool, host &Host) ! {
	if index := find_existing_preview_item_idx(&pane, &editor) {
		pane.active_index = index
	} else {
		preview := new_preview(&editor, host)!
		pane.previews << preview
		pane.active_index = pane.previews.len - 1
	}
	pane.focused = focus
	pane.activated = focus
	pane.notifications++
}

pub fn find_existing_preview_item_idx(pane &Pane, editor &arc.Arc[EditorToken]) ?int {
	for index in 0 .. pane.previews.len {
		if pane.previews[index].active_editor_state.editor.get().id == editor.get().id {
			return index
		}
	}
	return none
}

pub fn new_preview(editor &arc.Arc[EditorToken], host &Host) !Preview {
	subscription := host.subscribe(editor.get().id, false)!
	table := host.create_table()!
	table_subscription := host.subscribe(table.get().id, true)!
	mut preview := Preview{ table: table, active_editor_state: EditorState{editor.clone(), subscription}, table_subscription: table_subscription }
	preview.parsing_task = host.parse(editor.get().id, false)!
	preview.is_parsing = true
	return preview
}

pub struct EditorView {
pub:
	editor arc.Arc[EditorToken]
}

// The retained view owns its editor handle, so moving/dropping the pane cannot
// invalidate a returned getter result on the current ownership compiler.
pub fn (preview &Preview) editor_state() EditorView {
	return EditorView{preview.active_editor_state.editor.clone()}
}

pub struct ResolvedEditor {
pub:
	editor ?arc.Arc[EditorToken]
}

pub fn resolve_active_item_as_tabular_data_editor(workspace &Workspace, host &Host) !ResolvedEditor {
	if editor := workspace.active_editor_owner() {
		if is_tabular_data_file(&editor, host)! { return ResolvedEditor{editor.clone()} }
	}
	return ResolvedEditor{}
}

pub fn is_tabular_data_file(editor &arc.Arc[EditorToken], host &Host) !bool {
	return host.lookup(editor.get().id)!.tabular_format
}

pub fn (preview &Preview) focus_handle() u64 { return preview.table.get().focus_handle }

pub enum RenderKind {
	table
	error
}

pub struct RenderPlan {
pub:
	kind        RenderKind
	table_id    u64
	message     string
	full_size   bool = true
	centered    bool
	padding     int
	error_color bool
}

pub fn (preview &Preview) render() RenderPlan {
	if message := preview.parse_error {
		return RenderPlan{ kind: .error, message: message.clone(), centered: true, padding: 4, error_color: true }
	}
	return RenderPlan{ table_id: preview.table.get().id }
}

pub fn (preview &Preview) tab_icon() string { return 'Table' }

pub fn (preview &Preview) tab_content_text(host &Host) string {
	info := host.lookup(preview.active_editor_state.editor.get().id) or { return 'Tabular Data Preview'.to_owned() }
	if info.singleton && info.local_file {
		if name := info.file_name { return 'Preview ${name}' }
	}
	return 'Tabular Data Preview'.to_owned()
}

pub enum EditorEvent {
	edited
	dirty_changed
	other
}

pub fn (mut preview Preview) on_editor_event(event EditorEvent, host &Host) ! {
	if event in [.edited, .dirty_changed] {
		preview.parsing_task = host.parse(preview.active_editor_state.editor.get().id, true)!
		preview.is_parsing = true
	}
}

pub fn (mut preview Preview) parse_finished(message ?string, time_millis i64) {
	preview.parsing_task = none
	preview.is_parsing = false
	preview.parse_error = message
	preview.last_parse_end_time = time_millis
}

pub fn on_table_notification(mut workspace Workspace) { workspace.notifications++ }

pub fn (workspace &Workspace) active_editor_owner() ?arc.Arc[EditorToken] {
	return workspace.active_editor?.clone()
}

pub fn (preview &Preview) pending_cancellations() ?arc.Atomic[int] {
	return preview.parsing_task?.cancellation_counter()
}

pub enum Action {
	open_preview
	open_preview_to_the_side
	clear_selection
}

// These are the two action-listener bodies installed by register(). The
// ClearSelection action belongs to the sibling table-view implementation.
pub fn dispatch(action Action, mut workspace Workspace, host &Host) !bool {
	if !workspace.actions_registered || action == .clear_selection { return false }
	resolved := resolve_active_item_as_tabular_data_editor(&workspace, host)!
	editor := resolved.owner() or { return false }
	if action == .open_preview {
		if workspace.active_pane < 0 || workspace.active_pane >= workspace.panes.len {
			return error('workspace active pane adapter returned an invalid pane')
		}
		open_preview_in_pane(editor, mut workspace.panes[workspace.active_pane], host)!
		workspace.editor_focused = false
		workspace.notifications++
	} else {
		open_preview_to_the_side_of_pane(mut workspace, editor, host)!
	}
	return true
}

pub fn (resolved &ResolvedEditor) owner() ?arc.Arc[EditorToken] {
	return resolved.editor?.clone()
}
