// SPDX-License-Identifier: GPL-3.0-or-later
module toolchainselector

pub enum PersistStage {
	write
	activate
	done
}

pub struct PersistTask implements Owned {
pub:
	workspace    WeakEntity @[required]
	workspace_id u64
	worktree_id  u64
pub mut:
	stage            PersistStage
	roots            []AbsPath
	db_paths         []RelPath
	activation_paths []RelPath
	toolchains       []Toolchain
	dbs              []Entity
	tasks            []Entity
}

fn (mut task PersistTask) finish() bool {
	task.tasks = []Entity{}
	task.dbs = []Entity{}
	task.roots = []AbsPath{}
	task.db_paths = []RelPath{}
	task.activation_paths = []RelPath{}
	task.toolchains = []Toolchain{}
	task.stage = .done
	return true
}

pub fn (mut task PersistTask) poll(mut host Host) bool {
	if task.stage == .done { return true }
	if task.stage == .write {
		if task.tasks.len == 0 {
			task.tasks = [host.begin_set_toolchain(&task.dbs[0], task.workspace_id, task.roots.pop(), task.db_paths.pop(), task.toolchains[0].clone())]
		}
		result := host.poll_set_toolchain(&task.tasks[0])
		if result.state == .pending { return false }
		if result.state == .failed { host.log_error(result.error.clone()) }
		mut workspace := task.workspace.upgrade() or { return task.finish() }
		defer { workspace.drop() }
		mut project := host.project_for_workspace(workspace.get())
		defer { project.drop() }
		task.tasks = [host.begin_activate_toolchain(&project, ProjectPath{ worktree_id: task.worktree_id, path: task.activation_paths.pop() }, task.toolchains.pop())]
		task.stage = .activate
	}
	if !host.poll_activation(&task.tasks[0]) { return false }
	return task.finish()
}
