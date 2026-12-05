// SPDX-License-Identifier: GPL-3.0-or-later
module imageviewer

pub const database_domain = 'ImageViewerDb'
pub const database_dependencies = ['WorkspaceDb']
pub const migrations = [
	'CREATE TABLE image_viewers (\n workspace_id INTEGER,\n item_id INTEGER UNIQUE,\n image_path BLOB,\n PRIMARY KEY(workspace_id, item_id),\n FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id)\n ON DELETE CASCADE\n) STRICT;',
]
pub const save_image_path_sql = 'INSERT OR REPLACE INTO image_viewers(item_id, workspace_id, image_path)\nVALUES (?, ?, ?)'
pub const get_image_path_sql = 'SELECT image_path\nFROM image_viewers\nWHERE item_id = ? AND workspace_id = ?'

pub struct SaveTask implements Drop {
pub mut:
	db           ImageViewerDb @[required]
	item_id      u64
	workspace_id u64
	image_path   FilePath
	started      bool
	state        AsyncState
	requests     []NativeRequest
	message      string
}

fn (mut task SaveTask) drop() {
	task.requests = []NativeRequest{}
	task.db.drop()
	task.image_path = FilePath{}
	task.message = ''
}

pub fn (db &ImageViewerDb) save_image_path(item_id u64, workspace_id u64, image_path FilePath) SaveTask {
	return SaveTask{ db: ImageViewerDb{ native: db.native.clone() }, item_id: item_id, workspace_id: workspace_id, image_path: image_path }
}

pub fn (db &ImageViewerDb) get_image_path(item_id u64, workspace_id u64, mut host Host) ![]FilePath {
	return host.db_get_blob(&db.native, get_image_path_sql, item_id, workspace_id)
}

pub fn (mut task SaveTask) poll(mut host Host) AsyncState {
	if task.state != .pending { return task.state }
	if !task.started {
		host.log_debug('Saving image at path ${task.image_path.bytes}')
		task.requests << host.db_begin_save(&task.db.native, save_image_path_sql, task.item_id, task.workspace_id, &task.image_path)
		task.started = true
	}
	result := poll_unit_request(&task.requests, mut host)
	if result.state == .pending { return .pending }
	task.requests[0].pending = false
	task.requests = []NativeRequest{}
	task.state = result.state
	task.message = result.message.clone()
	task.db.drop()
	task.image_path = FilePath{}
	return task.state
}

fn poll_unit_request(requests &[]NativeRequest, mut host Host) UnitPoll {
	mut native := requests[0].native.clone()
	defer { native.release() }
	return host.poll_unit(&native)
}

pub fn (view &ImageView) serialize(workspace &Entity, item_id u64, mut host Host) ?SaveTask {
	workspace_id := host.workspace_database_id(workspace) or { return none }
	mut snapshot := host.image_snapshot(&view.image_item)
	defer { snapshot.drop() }
	if snapshot.absolute_path.len == 0 { return none }
	mut db := host.global_db()
	defer { db.drop() }
	return db.save_image_path(item_id, workspace_id, snapshot.absolute_path[0].clone())
}

pub fn cleanup(workspace_id u64, alive_items []u64, mut host Host) NativeRequest {
	return host.delete_unloaded_items(host.global_db(), 'image_viewers', workspace_id, alive_items)
}

pub enum DeserializeStage {
	path
	worktree
	image
	complete
	failed
}

pub struct DeserializeTask implements Drop {
pub mut:
	project      Entity        @[required]
	db           ImageViewerDb @[required]
	workspace_id u64
	item_id      u64
	stage        DeserializeStage
	requests     []NativeRequest
	image_paths  []FilePath
	worktrees    []Entity
	result       []Entity
	message      string
}

fn (mut task DeserializeTask) drop() {
	task.requests = []NativeRequest{}
	task.project.release()
	task.db.drop()
	task.image_paths = []FilePath{}
	task.worktrees = []Entity{}
	task.result = []Entity{}
	task.message = ''
}

pub fn deserialize(project Entity, workspace_id u64, item_id u64, mut host Host) DeserializeTask {
	return DeserializeTask{ project: project, db: host.global_db(), workspace_id: workspace_id, item_id: item_id }
}

fn (mut task DeserializeTask) fail(message string) AsyncState {
	task.requests = []NativeRequest{}
	task.project.release()
	task.db.drop()
	task.image_paths = []FilePath{}
	task.worktrees = []Entity{}
	task.message = message
	task.stage = .failed
	return .failed
}

fn (task &DeserializeTask) begin_worktree(mut host Host) NativeRequest {
	return host.begin_find_worktree(&task.project, &task.image_paths[0], false)
}

fn (task &DeserializeTask) poll_worktree(mut host Host) WorktreePoll {
	mut native := task.requests[0].native.clone()
	defer { native.release() }
	return host.poll_worktree(&native)
}

fn (task &DeserializeTask) poll_image(mut host Host) ImagePoll {
	mut native := task.requests[0].native.clone()
	defer { native.release() }
	return host.poll_image(&native)
}

pub fn (task &DeserializeTask) image_view() ?Entity {
	if task.result.len == 0 { return none }
	return task.result[0].clone()
}

pub fn (mut task DeserializeTask) poll(mut host Host) AsyncState {
	for {
		match task.stage {
			.path {
				paths := task.db.get_image_path(task.item_id, task.workspace_id, mut host) or { return task.fail(err.msg()) }
				if paths.len == 0 { return task.fail('No image path found') }
				task.image_paths = paths
				task.requests << task.begin_worktree(mut host)
				task.stage = .worktree
			}
			.worktree {
				mut result := task.poll_worktree(mut host)
				defer { result.drop() }
				if result.state == .pending { return .pending }
				task.requests[0].pending = false
				task.requests = []NativeRequest{}
				if result.state == .failed { return task.fail('Path not found: ${result.message}') }
				if result.worktree.len > 0 { task.worktrees << result.worktree.pop() }
				project_path := ProjectPath{ worktree_id: result.worktree_id, path: result.relative_path.clone() }
				task.requests << host.begin_open_image(&task.project, &project_path)
				task.stage = .image
			}
			.image {
				mut result := task.poll_image(mut host)
				defer { result.drop() }
				if result.state == .pending { return .pending }
				task.requests[0].pending = false
				task.requests = []NativeRequest{}
				if result.state == .failed { return task.fail(result.message.clone()) }
				if result.image_item.len == 0 {
					return task.fail('open_image completed without an image item')
				}
				mut window := host.enter_window() or { return task.fail(err.msg()) }
				defer { window.release() }
				identity := host.allocate_view_identity()
				item := result.image_item.pop()
				view := new_image_view(&identity, item, task.project.clone(), mut host)
				task.result << host.store_new_view(identity, view)
				task.project.release()
				task.db.drop()
				task.image_paths = []FilePath{}
				task.worktrees = []Entity{}
				task.stage = .complete
				return .ready
			}
			.complete { return .ready }
			.failed { return .failed }
		}
	}
	return .pending
}
