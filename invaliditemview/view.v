// Zed crates/workspace/src/invalid_item_view.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module invaliditemview

import os
import ui

pub struct ProjectIdentity {
pub:
	worktree u64
	path string
}

// A view to display when a certain buffer/image/other item fails to open.
pub struct InvalidItemView {
pub:
	// Which path was attempted to open.
	abs_path string
	// An error message, happened when opening the item.
	error_message string
	is_local bool
	focus u64
mut:
	project_identity ?ProjectIdentity
	nav_history ?u64
}

// Native workspace services; handles are resolved by the V UI application.
pub interface ItemHost {
	history_path_is_removed(worktree u64, path &string) bool
mut:
	new_focus() u64
	push_path(history u64, identity &ProjectIdentity, abs_path &string)
	open_with_system(path &string)
}
pub fn new(abs_path &string, is_local bool, root_cause &string, mut host ItemHost) InvalidItemView {
	return InvalidItemView{abs_path: abs_path.clone(), error_message: root_cause.clone(), is_local: is_local, focus: host.new_focus()}
}
pub fn (mut view InvalidItemView) with_project_path(worktree u64, project_path string) {
	view.project_identity = ProjectIdentity{worktree: worktree, path: project_path}
}
pub fn (view &InvalidItemView) has_deleted_file(host &ItemHost) bool {
	if id := view.project_identity { return host.history_path_is_removed(id.worktree, &id.path) }
	return false
}
pub fn (view &InvalidItemView) str() string {
	return 'InvalidItemView{ abs_path: ${view.abs_path}, error: ${view.error_message}, ... }'
}
pub fn (view &InvalidItemView) tab_content_text(detail int) string {
	// Ensure we always render at least the filename.
	mut remaining := detail + 1
	mut prefix := view.abs_path.clone()
	for remaining > 0 {
		parent := os.dir(prefix.clone())
		if parent == prefix || prefix == '' || parent == '.' { break }
		prefix = parent
		remaining--
	}
	if remaining > 0 { return view.abs_path.clone() }
	if view.abs_path.starts_with(prefix) {
		return view.abs_path[prefix.len..].trim_left('/\\')
	}
	return view.abs_path.clone()
}
pub fn (view &InvalidItemView) active_project_path() ?string {
	if id := view.project_identity { return id.path.clone() }
	return none
}
pub fn (mut view InvalidItemView) set_nav_history(history u64) { view.nav_history = history }
pub fn (view &InvalidItemView) deactivated(mut host ItemHost) {
	if id := view.project_identity {
		if history := view.nav_history { host.push_path(history, &id, &view.abs_path) }
	}
}
pub fn (view &InvalidItemView) focus_handle() u64 { return view.focus }
pub fn (view &InvalidItemView) open_with_system(mut host ItemHost) {
	if view.is_local { host.open_with_system(&view.abs_path) }
}
pub fn (view &InvalidItemView) render(frame ui.Rect) ui.Element {
	mut children := []ui.Element{}
	top := (frame.height - 100) / 2
	children << ui.label('', 'Could not open file', ui.rect(0, top, frame.width, 24), ui.TextStyle{align: .center})
	children << ui.label('', view.error_message.clone(), ui.rect(0, top + 28, frame.width, 24), ui.TextStyle{size: 12, align: .center})
	if view.is_local {
		children << ui.view('open-with-system', ui.rect((frame.width - 200) / 2, top + 56, 200, 30), ui.BoxStyle{border_color: 0x888888, border_left: 1, border_right: 1, border_top: 1, border_bottom: 1}, [
			ui.label('', 'Open in Default App', ui.rect(0, 0, 200, 30), ui.TextStyle{align: .center})
		])
	}
	return ui.view('InvalidItem', frame, ui.BoxStyle{transparent: true}, children)
}
// The host registers the OpenWithSystem key binding and dispatches clicks.
