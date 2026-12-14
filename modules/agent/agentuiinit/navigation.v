// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

import modules.foundation.utilcore

pub struct ResolvePoll implements Owned, Drop {
pub:
	pending bool
	paths   []Handle
}

pub fn (mut response ResolvePoll) drop() {
	unsafe { response.paths.free() }
}

pub struct OpenPoll implements Owned, Drop {
pub:
	pending bool
	items   []Handle
}

pub fn (mut response OpenPoll) drop() {
	unsafe { response.items.free() }
}

pub interface ResolveFuture {
mut:
	poll() !ResolvePoll
	drop()
}

pub interface OpenFuture {
mut:
	poll() !OpenPoll
	drop()
}

pub interface NavigationHost {
	PathHost
mut:
	workspace_project(workspace &Handle) Handle
	open_project_path(workspace &Handle, path &ProjectPath, activate bool) !OpenFuture
	resolve_abs_file_link(project &Handle, path &string) !ResolveFuture
	open_resolved_path(workspace &Handle, path &Handle) !OpenFuture
	item_editor(item &Handle) []Handle
	editor_singleton_buffer(editor &Handle) ![]Handle
	point_from_external_input(buffer &Handle, point Point) Point
	go_to_singleton_buffer_point(editor &Handle, point Point)
	request_center_autoscroll(editor &Handle)
	debug_path(path &Path) string
	log_warning(message string)
	detach_open_task(task OpenPathTask)
}

enum OpenStage {
	start
	resolving
	opening
	done
}

pub struct OpenPathTask implements Owned, Drop {
	workspace WeakHandle @[required]
	project   WeakHandle @[required]
	point     ?Point
mut:
	abs_path      Path
	project_paths []ProjectPath
	resolve       []ResolveFuture
	open          []OpenFuture
	stage         OpenStage
}

pub fn (mut task OpenPathTask) drop() {
	task.workspace.drop()
	task.project.drop()
	task.abs_path.drop()
	unsafe {
		task.project_paths.free()
		task.resolve.free()
		task.open.free()
	}
}

/// Opens `abs_path` in the workspace, moving the cursor to `point` when one
/// is given. Paths outside every worktree are only opened when a file exists
/// there, so broken agent links don't create empty buffers.
pub fn open_abs_path_at_point(workspace &Handle, abs_path Path, point ?Point, mut host NavigationHost) {
	mut project := host.workspace_project(workspace)
	defer { project.drop() }
	paths := project_path_for_file_link(&project, &abs_path, mut host)
	host.detach_open_task(OpenPathTask{ workspace: workspace.downgrade(), project: project.downgrade(), point: point, abs_path: abs_path, project_paths: paths })
}

pub fn (mut task OpenPathTask) poll(mut host NavigationHost) !bool {
	if task.stage == .done { return true }
	if task.stage == .start {
		if task.project_paths.len > 0 {
			mut workspace := task.workspace.upgrade() or {
				task.stage = .done
				return true
			}
			defer { workspace.drop() }
			future := host.open_project_path(&workspace, &task.project_paths[0], true) or {
				task.stage = .done
				return true
			}
			task.open << future
			task.stage = .opening
		} else {
			path := host.path_utf8(&task.abs_path) or {
				task.stage = .done
				return error('file link path is not valid UTF-8')
			}
			mut project := task.project.upgrade() or {
				task.stage = .done
				return true
			}
			defer { project.drop() }
			future := host.resolve_abs_file_link(&project, &path) or {
				task.stage = .done
				return true
			}
			task.resolve << future
			task.stage = .resolving
		}
	}
	if task.stage == .resolving {
		mut response := task.resolve[0].poll() or {
			task.stage = .done
			return utilcore.ContextError{ context: 'resolving agent file link ${host.debug_path(&task.abs_path)}', cause: err.msg() }
		}
		defer { response.drop() }
		if response.pending { return false }
		unsafe { task.resolve.free() }
		if response.paths.len == 0 {
			host.log_warning('Could not resolve agent file link to ${host.debug_path(&task.abs_path)}: no matching file')
			task.stage = .done
			return true
		}
		mut workspace := task.workspace.upgrade() or {
			task.stage = .done
			return true
		}
		defer { workspace.drop() }
		future := host.open_resolved_path(&workspace, &response.paths[0]) or {
			task.stage = .done
			return true
		}
		task.open << future
		task.stage = .opening
	}
	if task.stage == .opening {
		mut response := task.open[0].poll() or {
			task.stage = .done
			return err
		}
		defer { response.drop() }
		if response.pending { return false }
		unsafe { task.open.free() }
		task.stage = .done
		point := task.point or { return true }
		if response.items.len == 0 { return error('native open task returned no item') }
		mut editors := host.item_editor(&response.items[0])
		defer { unsafe { editors.free() } }
		if editors.len == 0 { return true }
		mut editor := editors[0].clone()
		defer { editor.drop() }
		mut buffers := host.editor_singleton_buffer(&editor) or { return true }
		defer { unsafe { buffers.free() } }
		if buffers.len == 0 { return true }
		mut buffer := buffers[0].clone()
		defer { buffer.drop() }
		clipped := host.point_from_external_input(&buffer, point)
		host.go_to_singleton_buffer_point(&editor, clipped)
		host.request_center_autoscroll(&editor)
	}
	return true
}
