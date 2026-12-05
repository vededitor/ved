// SPDX-License-Identifier: GPL-3.0-or-later
module editsession

import sync.arc
import lsplogstore as native

pub fn resolve_path(mode Mode, path &string, project &native.Entity, mut host Host) !ProjectPath {
	if mode == .edit {
		project_path := host.find_project_path(project, path) or { return error("Can't edit file: path not found") }
		entry := host.entry_for_path(project, &project_path) or { return error("Can't edit file: path not found") }
		if entry.is_file { return project_path }
		return error("Can't edit file: path is a directory")
	}
	if project_path := host.find_project_path(project, path) {
		if entry := host.entry_for_path(project, &project_path) {
			if entry.is_file { return project_path }
			return error("Can't write to file: path is a directory")
		}
	}
	style := host.native_path_style()
	parent := host.parent_path(path, style) or { return error("Can't create file: incorrect path") }
	parent_project := host.find_project_path(project, &parent) or { return error("Can't create file: parent directory doesn't exist") }
	entry := host.entry_for_path(project, &parent_project) or { return error("Can't create file: parent directory doesn't exist") }
	if !entry.is_dir { return error("Can't create file: parent is not a directory") }
	name := host.file_name(path, style) or { return error("Can't create file: invalid filename") }
	if name.len == 0 || name in ['.', '..'] || name.contains('/') || name.contains('\x00') {
		return error("Can't create file: invalid filename")
	}
	joined := if parent_project.path == '' {
		name.clone()
	} else {
		parent_project.path.trim_right('/') + '/' + name
	}
	return ProjectPath{ worktree_id: parent_project.worktree_id, path: joined }
}

pub struct GlobalPathTask implements Owned {
	context    arc.Arc[EditSessionContext] @[required]
	mode       Mode
	input_path string
mut:
	stage    int
	request  []native.Entity
	abs_path []string
	parent   string
	done     bool
	failure  string
}

pub fn resolve_global_skill_path_for_edit_session(mode Mode, path string, context arc.Arc[EditSessionContext]) GlobalPathTask {
	return GlobalPathTask{ mode: mode, input_path: path, context: context }
}

pub fn (mut task GlobalPathTask) poll(mut host Host) !PollState {
	return task.poll_inner(mut host) or {
		task.request = []native.Entity{}
		task.done = true
		task.failure = err.msg()
		return err
	}
}

fn (mut task GlobalPathTask) poll_inner(mut host Host) !PollState {
	if task.done {
		if task.failure != '' { return error(task.failure) }
		return .ready
	}
	context := task.context.get()
	for {
		match task.stage {
			0 {
				task.request = [host.begin(GlobalPathRequest{ project: context.project.clone(), path: task.input_path.clone() })]
				task.stage = 1
			}
			1 {
				response := host.poll(&task.request[0])!
				if response.state == .pending { return .pending }
				task.abs_path = take_path(response)!
				task.request = []native.Entity{}
				if task.abs_path.len == 0 {
					task.done = true
					return .ready
				}
				if task.abs_path.len != 1 {
					return error('global skill resolver returned more than one path')
				}
				task.request = [host.begin(GlobalDirectoryRequest{ project: context.project.clone(), path: task.abs_path[0].clone() })]
				task.stage = 2
			}
			2 {
				response := host.poll(&task.request[0]) or {
					return error(if task.mode == .edit {
						"Can't edit file: ${err.msg()}"
					} else {
						"Can't write to file: ${err.msg()}"
					})
				}
				if response.state == .pending { return .pending }
				is_dir := take_bool(response)!
				task.request = []native.Entity{}
				if task.mode == .edit {
					if is_dir.len == 0 { return error("Can't edit file: path not found") }
					if is_dir[0] { return error("Can't edit file: path is a directory") }
					task.done = true
					return .ready
				}
				if is_dir.len > 0 {
					if is_dir[0] { return error("Can't write to file: path is a directory") }
					task.done = true
					return .ready
				}
				// The skills are on a machine whose path style may differ
				// from this one's, so the parent isn't `Path::parent`.
				style := host.global_path_style(&context.project)
				task.parent = host.parent_path(&task.abs_path[0], style) or { return error("Can't create file: incorrect path") }
				task.request = [host.begin(GlobalDirectoryRequest{ project: context.project.clone(), path: task.parent.clone() })]
				task.stage = 3
			}
			3 {
				response := host.poll(&task.request[0]) or { return error("Can't create file: ${err.msg()}") }
				if response.state == .pending { return .pending }
				is_dir := take_bool(response)!
				task.request = []native.Entity{}
				if is_dir.len == 0 {
					return error("Can't create file: parent directory doesn't exist")
				}
				if !is_dir[0] { return error("Can't create file: parent is not a directory") }
				task.done = true
				return .ready
			}
			else { return error('invalid global path state') }
		}
	}
	return .pending
}

pub fn take_global_path(task GlobalPathTask) ![]string {
	if !task.done { return error('global path request is pending') }
	if task.failure != '' { return error(task.failure) }
	return task.abs_path.clone()
}
