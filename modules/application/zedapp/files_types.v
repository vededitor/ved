// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

enum FileJobKind {
	local
	bundled
	settings
	remote
	worktree_setup
}

enum FileJobPhase {
	metadata
	create_parent
	create_file
	open_editor
	language
	create_buffer
	local_workspace
	config_path
	worktree
	settings_open
	remote_open
	child_task
	editor_text
	insert_example
}

struct FileJob implements IClone {
mut:
	task              Task
	kind              FileJobKind
	phase             FileJobPhase
	request_id        u64
	child_task        Task
	workspace_id      u64
	window_id         u64
	project_id        u64
	worktree_id       u64
	worktree_lease    u64
	project_captured  bool
	worktree_captured bool
	editor_id         u64
	path              string
	parent_path       string
	initial_content   string
	text              string
	title             string
	language          ?string
}

pub struct FileRuntime implements IClone {
pub mut:
	jobs map[u64]FileJob
}
