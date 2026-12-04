// SPDX-License-Identifier: GPL-3.0-or-later
module editoreditprediction

import sync.arc

// Task owns its workspace, native future and continuation target. Dropping an
// unpolled task cancels/releases native work through NativeResource::drop.
pub fn open_editor_at_anchor(snapshot &BufferSnapshot, target Anchor, workspace &arc.Arc[NativeResource], host &Host) OpenEditorTask {
	if snapshot.has_file {
		if path := host.find_project_path(workspace.get(), &snapshot.file_path) {
			point := host.buffer_anchor_point(snapshot, target)
			task := host.open_path(workspace.get(), &path) or {
				return OpenEditorTask{ workspace: workspace.clone(), error_text: err.msg(), host: *host }
			}
			return OpenEditorTask{ workspace: workspace.clone(), task: task, target: point, host: *host }
		}
	}
	path_debug := if snapshot.has_file {
		host.debug_path(snapshot)
	} else {
		'None'.to_owned()
	}
	return OpenEditorTask{ workspace: workspace.clone(), error_text: 'project path not found for edit prediction target ${path_debug}', host: *host }
}

pub fn (task OpenEditorTask) wait() ! { wait_open_editor(task)! }

fn wait_open_editor(task OpenEditorTask) ! {
	if task.error_text.len > 0 { return error(task.error_text.clone()) }
	item := task.host.await_open(&task.task)!
	if item.is_editor { task.host.navigate(&item.editor, task.target) or {} }
}
