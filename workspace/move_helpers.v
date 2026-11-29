// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn join_pane_into_active(mut view Workspace, active_id u64, pane_id u64, mut window Window, mut cx WorkspaceContext) {
	if pane_id == active_id { return }
	index := view.pane_index(pane_id) or { return }
	if view.panes[index].items.len == 0 {
		view.remove_pane(pane_id, none, mut window, mut cx)
	} else {
		move_all_items(mut view, pane_id, active_id, mut window, mut cx)
	}
}

pub fn move_all_items(mut view Workspace, source_id u64, destination_id u64, mut window Window, mut cx WorkspaceContext) {
	source := view.pane_index(source_id) or { return }
	view.pane_index(destination_id) or { return }
	items := view.panes[source].items.clone()
	for item in items {
		if source_id != destination_id {
			view.detach_item_from_pane(source_id, item.id, false, true, destination_id, mut window, mut cx) or { continue }
		}
		// Adding an item deduplicates it in the destination pane.
		view.add_item(destination_id, item.clone(), none, true, true, mut window, mut cx)
		if destination := view.pane_index(destination_id) {
			window.focus(view.panes[destination].focus_id)
		}
	}
}

pub fn move_item(mut view Workspace, source_id u64, destination_id u64, item_id u64, destination_index int, activate bool, mut window Window, mut cx WorkspaceContext) {
	source := view.pane_index(source_id) or { return }
	view.pane_index(destination_id) or { return }
	index := view.panes[source].item_index(item_id) or { return } // Tab closed during drag.
	item := view.panes[source].items[index].clone()
	if source_id != destination_id {
		view.detach_item_from_pane(source_id, item.id, false, true, destination_id, mut window, mut cx) or { return }
	}
	view.add_item_inner(destination_id, item, destination_index, activate, activate, activate, mut window, mut cx)
	if activate {
		if destination := view.pane_index(destination_id) {
			window.focus(view.panes[destination].focus_id)
		}
	}
}

pub fn move_active_item(mut view Workspace, source_id u64, destination_id u64, focus_destination bool, close_if_empty bool, mut window Window, mut cx WorkspaceContext) {
	if source_id == destination_id { return }
	source := view.pane_index(source_id) or { return }
	destination := view.pane_index(destination_id) or { return }
	item := view.panes[source].active_item() or { return }
	end := view.panes[destination].items.len
	view.detach_item_from_pane(source_id, item.id, false, close_if_empty, none, mut window, mut cx) or { return }
	view.add_item(destination_id, item, end, focus_destination, focus_destination, mut window, mut cx)
}

pub fn clone_active_item(mut view Workspace, source_id u64, destination_id u64, focus_destination bool, mut window Window, mut cx WorkspaceContext) {
	if source_id == destination_id { return }
	source := view.pane_index(source_id) or { return }
	view.pane_index(destination_id) or { return }
	item := view.panes[source].active_item() or { return }
	if !item.can_split { return }
	task := cx.allocate_id()
	view.ui.clone_requests[task] = CloneItemRequest{ source_item_id: item.id, destination_pane_id: destination_id, focus_destination: focus_destination }
	cx.emit('item.clone_on_split', item.id, {
		'task_id':     task.str()
		'database_id': if id := view.database_id { id.value.str() } else { '' }
	})
}

pub fn (mut self Workspace) complete_clone_active_item(task_id u64, item ?Item, mut window Window, mut cx WorkspaceContext) {
	request := self.ui.clone_requests[task_id] or { return }
	self.ui.clone_requests.delete(task_id)
	clone := item or { return }
	// A weak destination can disappear while the external clone task runs.
	index := self.pane_index(request.destination_pane_id) or { return }
	end := self.panes[index].items.len
	self.add_item(request.destination_pane_id, clone.clone(), end, request.focus_destination, request.focus_destination, mut window, mut cx)
}
