// SPDX-License-Identifier: GPL-3.0-or-later
// Explicit release of actual fields makes native ownership observable under -gc none.
module multiworkspace

pub fn (mut value Query) drop() {
	value.native.drop()
	for i in 0 .. value.reply.len { value.reply[i].drop() }
	value.reply.clear()
	unsafe { value.reply.free() }
	value.reply = []PollReply{}
}

pub fn (mut value FindRequest) drop() {
	value.paths.drop()
	for i in 0 .. value.host.len { value.host[i].drop() }
	value.host.clear()
	unsafe { value.host.free() }
	value.host = []RemoteOptions{}
	for i in 0 .. value.provisional.len { value.provisional[i].drop() }
	value.provisional.clear()
	unsafe { value.provisional.free() }
	value.provisional = []ProjectGroupKey{}
	for i in 0 .. value.connect_remote.len { value.connect_remote[i].drop() }
	value.connect_remote.clear()
	unsafe { value.connect_remote.free() }
	value.connect_remote = []Native{}
	for i in 0 .. value.init.len { value.init[i].drop() }
	value.init.clear()
	unsafe { value.init.free() }
	value.init = []Native{}
	for i in 0 .. value.source_workspace.len { value.source_workspace[i].drop() }
	value.source_workspace.clear()
	unsafe { value.source_workspace.free() }
	value.source_workspace = []WeakNative{}
}

pub fn (mut value Task) drop() {
	value.clear_inputs()
	unsafe { value.error_message.free() }
	value.error_message = ''
	for i in 0 .. value.result_workspace.len { value.result_workspace[i].drop() }
	value.result_workspace.clear()
	unsafe { value.result_workspace.free() }
	value.result_workspace = []Native{}
}

pub fn (mut value Call) drop() {
	for i in 0 .. value.objects.len { value.objects[i].drop() }
	value.objects.clear()
	unsafe { value.objects.free() }
	value.objects = []Native{}
	for i in 0 .. value.paths.len { value.paths[i].drop() }
	value.paths.clear()
	unsafe { value.paths.free() }
	value.paths = []Path{}
	for i in 0 .. value.path_lists.len { value.path_lists[i].drop() }
	value.path_lists.clear()
	unsafe { value.path_lists.free() }
	value.path_lists = []PathList{}
	for i in 0 .. value.groups.len { value.groups[i].drop() }
	value.groups.clear()
	unsafe { value.groups.free() }
	value.groups = []ProjectGroupKey{}
	for i in 0 .. value.remote.len { value.remote[i].drop() }
	value.remote.clear()
	unsafe { value.remote.free() }
	value.remote = []RemoteOptions{}
	for i in 0 .. value.weak_workspaces.len { value.weak_workspaces[i].drop() }
	value.weak_workspaces.clear()
	unsafe { value.weak_workspaces.free() }
	value.weak_workspaces = []WeakNative{}
	for i in 0 .. value.owners.len { value.owners[i].drop() }
	value.owners.clear()
	unsafe { value.owners.free() }
	value.owners = []WeakMultiWorkspace{}
	for i in 0 .. value.active_ids.len { value.active_ids[i].drop() }
	value.active_ids.clear()
	unsafe { value.active_ids.free() }
	value.active_ids = []Shared[u64]{}
	for i in 0 .. value.serialization.len { value.serialization[i].drop() }
	value.serialization.clear()
	unsafe { value.serialization.free() }
	value.serialization = []SerializedState{}
	unsafe { value.text.free() }
	value.text = ''
	unsafe { value.type_key.free() }
	value.type_key = ''
	unsafe { value.action.free() }
	value.action = ''
}

pub fn (mut value Reply) drop() {
	for i in 0 .. value.native.len { value.native[i].drop() }
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
	for i in 0 .. value.snapshots.len { value.snapshots[i].drop() }
	value.snapshots.clear()
	unsafe { value.snapshots.free() }
	value.snapshots = []WorkspaceSnapshot{}
	for i in 0 .. value.path_lists.len { value.path_lists[i].drop() }
	value.path_lists.clear()
	unsafe { value.path_lists.free() }
	value.path_lists = []PathList{}
	unsafe { value.text.free() }
	value.text = ''
}

pub fn (mut value PollReply) drop() {
	for i in 0 .. value.native.len { value.native[i].drop() }
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
	value.errors.clear()
	unsafe { value.errors.free() }
	value.errors = []string{}
	unsafe { value.error_message.free() }
	value.error_message = ''
}

pub fn (mut value Backend) drop() {
	value.resource.drop()
}

pub fn (mut value SidebarHandle) drop() {
	value.native.drop()
	value.host.drop()
}

pub fn (mut value Deferred) drop() {
	for i in 0 .. value.owners.len { value.owners[i].drop() }
	value.owners.clear()
	unsafe { value.owners.free() }
	value.owners = []MultiWorkspace{}
	for i in 0 .. value.sidebars.len { value.sidebars[i].drop() }
	value.sidebars.clear()
	unsafe { value.sidebars.free() }
	value.sidebars = []SidebarHandle{}
	for i in 0 .. value.workspaces.len { value.workspaces[i].drop() }
	value.workspaces.clear()
	unsafe { value.workspaces.free() }
	value.workspaces = []Native{}
}

pub fn (mut value Binding) drop() {
	value.owner.drop()
	for i in 0 .. value.workspace.len { value.workspace[i].drop() }
	value.workspace.clear()
	unsafe { value.workspace.free() }
	value.workspace = []WeakNative{}
	for i in 0 .. value.object.len { value.object[i].drop() }
	value.object.clear()
	unsafe { value.object.free() }
	value.object = []Native{}
}

pub fn (mut value SideContextMenu) drop() {
	unsafe { value.id.free() }
	value.id = ''
	value.host.drop()
}

pub fn (mut value SideMenuEntry) drop() {
	unsafe { value.label.free() }
	value.label = ''
}

pub fn (mut value SideMenu) drop() {
	for i in 0 .. value.entries.len { value.entries[i].drop() }
	value.entries.clear()
	unsafe { value.entries.free() }
	value.entries = []SideMenuEntry{}
	value.fs.drop()
	value.host.drop()
}

pub fn (mut value SidebarView) drop() {
	value.handle.drop()
	value.view.drop()
	unsafe { value.container_id.free() }
	value.container_id = ''
	unsafe { value.resize_id.free() }
	value.resize_id = ''
}

pub fn (mut value RenderView) drop() {
	value.owner.drop()
	value.host.drop()
	value.root.drop()
	value.font.drop()
	value.text_color.drop()
	unsafe { value.key_context.free() }
	value.key_context = ''
	value.workspace.drop()
	for i in 0 .. value.sidebar.len { value.sidebar[i].drop() }
	value.sidebar.clear()
	unsafe { value.sidebar.free() }
	value.sidebar = []SidebarView{}
	for i in 0 .. value.modal_layer.len { value.modal_layer[i].drop() }
	value.modal_layer.clear()
	unsafe { value.modal_layer.free() }
	value.modal_layer = []Native{}
	for i in 0 .. value.overlay.len { value.overlay[i].drop() }
	value.overlay.clear()
	unsafe { value.overlay.free() }
	value.overlay = []Native{}
	for i in 0 .. value.pending_popup.len { value.pending_popup[i].drop() }
	value.pending_popup.clear()
	unsafe { value.pending_popup.free() }
	value.pending_popup = []Native{}
	value.registered_actions.clear()
	unsafe { value.registered_actions.free() }
	value.registered_actions = []ActionKind{}
}

pub fn (mut value Path) drop() {
	unsafe { value.identity.free() }
	value.identity = ''
	unsafe { value.display.free() }
	value.display = ''
	for i in 0 .. value.native.len { value.native[i].drop() }
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
}

pub fn (mut value PathList) drop() {
	for i in 0 .. value.paths.len { value.paths[i].drop() }
	value.paths.clear()
	unsafe { value.paths.free() }
	value.paths = []Path{}
	value.order.clear()
	unsafe { value.order.free() }
	value.order = []int{}
}

pub fn (mut value RemoteOptions) drop() {
	unsafe { value.identity.free() }
	value.identity = ''
	for i in 0 .. value.native.len { value.native[i].drop() }
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
}

pub fn (mut value ProjectGroupKey) drop() {
	value.paths.drop()
	for i in 0 .. value.host.len { value.host[i].drop() }
	value.host.clear()
	unsafe { value.host.free() }
	value.host = []RemoteOptions{}
}

pub fn (mut value WorktreePaths) drop() {
	value.main.drop()
	for i in 0 .. value.native.len { value.native[i].drop() }
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
}

pub fn (mut value ProjectGroupState) drop() {
	value.key.drop()
}

pub fn (mut value SerializedProjectGroupState) drop() {
	value.key.drop()
}

pub fn (mut value ProjectGroup) drop() {
	value.key.drop()
	for i in 0 .. value.workspaces.len { value.workspaces[i].drop() }
	value.workspaces.clear()
	unsafe { value.workspaces.free() }
	value.workspaces = []Native{}
}

pub fn (mut value HeldWorkspace) drop() {
	value.workspace.drop()
}

pub fn (mut value SerializedState) drop() {
	for i in 0 .. value.project_groups.len { value.project_groups[i].drop() }
	value.project_groups.clear()
	unsafe { value.project_groups.free() }
	value.project_groups = []SerializedProjectGroupState{}
	value.sidebar_state.clear()
	unsafe { value.sidebar_state.free() }
	value.sidebar_state = []string{}
}

pub fn (mut value WorkspaceSnapshot) drop() {
	value.project.drop()
	value.key.drop()
	value.root_paths.drop()
	for i in 0 .. value.remote.len { value.remote[i].drop() }
	value.remote.clear()
	unsafe { value.remote.free() }
	value.remote = []RemoteOptions{}
	value.git_paths.drop()
	value.app_state.drop()
	for i in 0 .. value.modal_layer.len { value.modal_layer[i].drop() }
	value.modal_layer.clear()
	unsafe { value.modal_layer.free() }
	value.modal_layer = []Native{}
	unsafe { value.key_context.free() }
	value.key_context = ''
}

pub fn (mut value State) drop() {
	for i in 0 .. value.held.len { value.held[i].drop() }
	value.held.clear()
	unsafe { value.held.free() }
	value.held = []HeldWorkspace{}
	for i in 0 .. value.project_groups.len { value.project_groups[i].drop() }
	value.project_groups.clear()
	unsafe { value.project_groups.free() }
	value.project_groups = []ProjectGroupState{}
	for i in 0 .. value.sidebar.len { value.sidebar[i].drop() }
	value.sidebar.clear()
	unsafe { value.sidebar.free() }
	value.sidebar = []SidebarHandle{}
	for i in 0 .. value.sidebar_overlay.len { value.sidebar_overlay[i].drop() }
	value.sidebar_overlay.clear()
	unsafe { value.sidebar_overlay.free() }
	value.sidebar_overlay = []Native{}
	for i in 0 .. value.pending_bindings_popup.len { value.pending_bindings_popup[i].drop() }
	value.pending_bindings_popup.clear()
	unsafe { value.pending_bindings_popup.free() }
	value.pending_bindings_popup = []Native{}
	for i in 0 .. value.pending_removal_tasks.len { value.pending_removal_tasks[i].drop() }
	value.pending_removal_tasks.clear()
	unsafe { value.pending_removal_tasks.free() }
	value.pending_removal_tasks = []Native{}
	for i in 0 .. value.serialize_task.len { value.serialize_task[i].drop() }
	value.serialize_task.clear()
	unsafe { value.serialize_task.free() }
	value.serialize_task = []Native{}
	for i in 0 .. value.subscriptions.len { value.subscriptions[i].drop() }
	value.subscriptions.clear()
	unsafe { value.subscriptions.free() }
	value.subscriptions = []Native{}
	for i in 0 .. value.previous_focus_handle.len { value.previous_focus_handle[i].drop() }
	value.previous_focus_handle.clear()
	unsafe { value.previous_focus_handle.free() }
	value.previous_focus_handle = []Native{}
}

pub fn (mut value NativeList) drop() {
	for i in 0 .. value.values.len { value.values[i].drop() }
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Native{}
}

pub fn (mut value KeyList) drop() {
	for i in 0 .. value.values.len { value.values[i].drop() }
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []ProjectGroupKey{}
}

pub fn (mut value TaskList) drop() {
	for i in 0 .. value.values.len { value.values[i].drop() }
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Task{}
}

pub fn (mut value PathBatch) drop() {
	for i in 0 .. value.values.len { value.values[i].drop() }
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Path{}
}

fn (mut value Task) clear_inputs() {
	value.host.drop()
	for i in 0 .. value.owner.len { value.owner[i].drop() }
	value.owner.clear()
	unsafe { value.owner.free() }
	value.owner = []WeakMultiWorkspace{}
	for i in 0 .. value.queries.len { value.queries[i].drop() }
	value.queries.clear()
	unsafe { value.queries.free() }
	value.queries = []Query{}
	for i in 0 .. value.children.len { value.children[i].drop() }
	value.children.clear()
	unsafe { value.children.free() }
	value.children = []Task{}
	for i in 0 .. value.workspaces.len { value.workspaces[i].drop() }
	value.workspaces.clear()
	unsafe { value.workspaces.free() }
	value.workspaces = []Native{}
	for i in 0 .. value.original.len { value.original[i].drop() }
	value.original.clear()
	unsafe { value.original.free() }
	value.original = []Native{}
	for i in 0 .. value.objects.len { value.objects[i].drop() }
	value.objects.clear()
	unsafe { value.objects.free() }
	value.objects = []Native{}
	for i in 0 .. value.app_state.len { value.app_state[i].drop() }
	value.app_state.clear()
	unsafe { value.app_state.free() }
	value.app_state = []Native{}
	for i in 0 .. value.fs.len { value.fs[i].drop() }
	value.fs.clear()
	unsafe { value.fs.free() }
	value.fs = []Native{}
	for i in 0 .. value.project.len { value.project[i].drop() }
	value.project.clear()
	unsafe { value.project.free() }
	value.project = []Native{}
	for i in 0 .. value.paths.len { value.paths[i].drop() }
	value.paths.clear()
	unsafe { value.paths.free() }
	value.paths = []Path{}
	value.effective.drop()
	value.request.drop()
	for i in 0 .. value.original_key.len { value.original_key[i].drop() }
	value.original_key.clear()
	unsafe { value.original_key.free() }
	value.original_key = []ProjectGroupKey{}
	for i in 0 .. value.neighbors.len { value.neighbors[i].drop() }
	value.neighbors.clear()
	unsafe { value.neighbors.free() }
	value.neighbors = []ProjectGroupKey{}
	for i in 0 .. value.adjacent.len { value.adjacent[i].drop() }
	value.adjacent.clear()
	unsafe { value.adjacent.free() }
	value.adjacent = []ProjectGroupKey{}
	for i in 0 .. value.reopen.len { value.reopen[i].drop() }
	value.reopen.clear()
	unsafe { value.reopen.free() }
	value.reopen = []ProjectGroupKey{}
	for i in 0 .. value.serialization.len { value.serialization[i].drop() }
	value.serialization.clear()
	unsafe { value.serialization.free() }
	value.serialization = []SerializedState{}
}
