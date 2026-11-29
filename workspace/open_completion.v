// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

// An entity survives while an external load is outstanding, as a Rust Entity
// held by the window does. IDs identify it; all owned state stays in Context.
pub fn retain_workspace_state(view &Workspace, window &Window, mut cx WorkspaceContext) {
	wi := cx.workspace_index(view.id)
	if wi < 0 { cx.workspaces << view.clone() } else { cx.workspaces[wi] = view.clone() }
	window_index := cx.window_index(window.id)
	if window_index < 0 {
		cx.windows << window.clone()
	} else {
		cx.windows[window_index] = window.clone()
	}
	if view.id !in cx.persistence.window_workspace_ids[window.id] {
		cx.persistence.window_workspace_ids[window.id] << view.id
	}
	if window.workspace_id != 0 {
		cx.persistence.active_workspace_ids[window.id] = window.workspace_id
	}
}

pub fn retain_workspace_open(view &Workspace, window &Window, spec PendingWorkspaceOpen, mut cx WorkspaceContext) {
	retain_workspace_state(view, window, mut cx)
	cx.persistence.pending_workspace_opens[view.id] = spec.clone()
}

pub fn complete_workspace_open(workspace_id u64, mut cx WorkspaceContext) !OpenResult {
	spec := cx.persistence.pending_workspace_opens[workspace_id] or { return error('workspace open continuation not found') }
	wi := cx.workspace_index(workspace_id)
	window_index := cx.window_index(spec.window_id)
	if wi < 0 || window_index < 0 { return error('workspace or window closed while opening') }
	mut view := cx.workspaces[wi].clone()
	mut window := cx.windows[window_index].clone()
	opened := view.resume_open_items(mut window, mut cx) or {
		retain_workspace_open(view, window, spec.clone(), mut cx)
		return error(err.msg())
	}
	if opened.any(it.pending) {
		retain_workspace_open(view, window, spec.clone(), mut cx)
		return OpenResult{ workspace_id: view.id, window_id: window.id, opened_items: opened }
	}
	match spec.kind {
		'local' { view.finish_new_local_open(spec.clone(), opened.clone(), mut window, mut cx) }
		'saved' { view.serialize_workspace(mut window, mut cx) }
		'remote' {
			finish_remote_workspace_open(mut view, spec, opened.clone(), mut window, mut cx)
		}
		else {}
	}
	cx.persistence.pending_workspace_opens.delete(workspace_id)
	retain_workspace_state(view, window, mut cx)
	cx.emit('workspace_open.complete', workspace_id, {
		'window_id': window.id.str()
	})
	return OpenResult{ workspace_id: view.id, window_id: window.id, opened_items: opened }
}

fn finish_remote_workspace_open(mut view Workspace, spec PendingWorkspaceOpen, opened []PathOpenResult, mut window Window, mut cx WorkspaceContext) {
	if spec.remote_errors.len == 0 && opened.all(it.item == none && !it.pending) {
		view.open_readme(mut window, mut cx)
	}
	for path, message in spec.remote_errors {
		if message == 'DevServerProjectPathDoesNotExist' {
			cx.emit('notification.error', view.id, {
				'message': "'${path}' does not exist"
			})
		} else {
			cx.emit('notification.error', view.id, {
				'message': message
			})
		}
	}
}
