// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn WorkspaceStore.new(client_id u64, mut cx WorkspaceContext) WorkspaceStore {
	cx.emit('client.add_request_handler', client_id, {
		'request': 'Follow'
		'handler': 'WorkspaceStore.handle_follow'
	})
	cx.emit('client.add_message_handler', client_id, {
		'message': 'UpdateFollowers'
		'handler': 'WorkspaceStore.handle_update_followers'
	})
	return WorkspaceStore{ client_id: client_id }
}

pub fn (self &WorkspaceStore) update_followers(project_id ?u64, update LeaderUpdate, mut cx WorkspaceContext) ?bool {
	call := cx.active_call or { return none }
	room_id := call.room_id or { return none }
	mut message := update.clone()
	message.project_id = project_id
	cx.persistence.sent_follower_updates << message.clone()
	cx.emit('client.send_update_followers', self.client_id, {
		'room_id':      room_id.str()
		'project_id':   (project_id or { u64(0) }).str()
		'update_index': (cx.persistence.sent_follower_updates.len - 1).str()
	})
	return true
}

pub fn (mut self WorkspaceStore) handle_follow(sender_id ?u64, project_id ?u64, mut cx WorkspaceContext) !FollowResponse {
	_ := sender_id or { return error('original sender is missing') }
	mut response := FollowResponse{}
	mut retained := []WorkspaceRegistration{}
	for registration in self.workspaces {
		wi := cx.workspace_index(registration.workspace_id)
		window_index := cx.window_index(registration.window_id)
		if wi < 0 || window_index < 0 || cx.windows[window_index].removed { continue }
		mut view := cx.workspaces[wi].clone()
		mut window := cx.windows[window_index].clone()
		handler_response := view.handle_follow(project_id, mut window, mut cx)
		if active := handler_response.active_view {
			if view.project.remote_id == project_id { response.active_view = active.clone() }
		}
		cx.workspaces[wi] = view.clone()
		cx.windows[window_index] = window.clone()
		retained << registration.clone()
	}
	self.workspaces = retained.clone()
	return response
}

pub fn (mut self WorkspaceStore) handle_update_followers(sender_id ?u64, update LeaderUpdate, mut cx WorkspaceContext) ! {
	leader := sender_id or { return error('original sender is missing') }
	mut retained := []WorkspaceRegistration{}
	for registration in self.workspaces {
		wi := cx.workspace_index(registration.workspace_id)
		window_index := cx.window_index(registration.window_id)
		if wi < 0 || window_index < 0 || cx.windows[window_index].removed { continue }
		mut view := cx.workspaces[wi].clone()
		mut window := cx.windows[window_index].clone()
		if update.project_id == none || update.project_id == view.project.remote_id {
			view.handle_update_followers(leader, update, mut window, mut cx)
		}
		cx.workspaces[wi] = view.clone()
		cx.windows[window_index] = window.clone()
		retained << registration.clone()
	}
	self.workspaces = retained.clone()
}

pub fn (self &WorkspaceStore) workspaces() []u64 {
	return self.workspaces.map(it.workspace_id)
}

pub fn (self &WorkspaceStore) workspaces_with_windows() []WorkspaceRegistration {
	return self.workspaces.clone()
}

pub interface WorkspaceHandle {
	file_project_paths() []ProjectPath
}

pub fn (self &Workspace) file_project_paths() []ProjectPath {
	mut paths := []ProjectPath{}
	for tree in self.project.worktrees {
		for entry in tree.entries {
			if !entry.is_dir {
				paths << ProjectPath{ worktree_id: tree.id, path: entry.path.clone() }
			}
		}
	}
	return paths
}
