// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

import modules.project.devcontainer
import json2

pub fn accessibility_tree_dump(window &WindowState) string {
	if tree_json := window.accessibility_tree_json { return tree_json.clone() }
	return 'No accessibility tree has been built yet. The tree is only produced once assistive technology (e.g. a screen reader) is active for this window.'
}

pub fn initialize_new_window(workspace_id u64, window_id u64, mut cx AppContext) {
	if cx.settings.on_new_window != 'empty_tab' { return }
	workspace := cx.workspace(workspace_id) or {
		cx.errors << err.msg()
		return
	}
	project := cx.project(workspace.project_id) or {
		cx.errors << err.msg()
		return
	}
	buffer_id := cx.alloc_id()
	cx.buffers[buffer_id] = BufferState{ id: buffer_id, project_id: project.id, content_language_detection_enabled: true }
	// The source creates this local, empty buffer synchronously to avoid flicker.
	cx.emit(HostRequest{
		operation:  'project.create_local_buffer'
		project_id: project.id
		subject_id: buffer_id
		flags:      {
			'project_searchable':                 true
			'content_language_detection_enabled': true
		}
	})
	editor := EditorState{ id: cx.alloc_id(), project_id: project.id, workspace_id: workspace_id, buffer_id: buffer_id }
	attach_editor_snapshot(editor, window_id, mut cx) or { cx.errors << err.msg() }
}

pub fn open_new_ssh_project_from_project(workspace_id u64, paths []string, create_new_window bool, window_id u64, mut cx AppContext) Task {
	workspace := cx.workspace(workspace_id) or { return cx.failed_task(err.msg()) }
	project := cx.project(workspace.project_id) or { return cx.failed_task(err.msg()) }
	connection := project.remote_client or { return cx.failed_task('Not an ssh project') }
	window := cx.window(window_id) or { return cx.failed_task(err.msg()) }
	has_requesting_window := !create_new_window && window.kind == 'multi_workspace'
	task := cx.new_task()
	request := cx.request(HostRequest{
		operation:    'recent_projects.open_remote_project'
		workspace_id: workspace_id
		window_id:    if has_requesting_window {
			window_id
		} else {
			0
		}
		subject_id:   connection.id
		arguments:    paths.clone()
		data:         {
			'connection_options': json2.encode(connection.options)
			'app_state_id':       workspace.app_state_id.str()
			'workspace_matching': 'none'
		}
		flags:        {
			'requesting_window_present': has_requesting_window
		}
	})
	cx.file_runtime.jobs[task.id] = FileJob{ task: task, kind: .remote, phase: .remote_open, request_id: request, workspace_id: workspace_id, window_id: window_id, project_id: project.id }
	return task
}

pub fn open_project_settings_file(workspace_id u64, window_id u64, mut cx AppContext) {
	open_project_config(workspace_id, '.zed/settings.json', 'initial_project_settings_content', window_id, mut cx)
}

pub fn open_project_tasks_file(workspace_id u64, window_id u64, mut cx AppContext) {
	open_project_config(workspace_id, '.zed/tasks.json', 'initial_tasks_content', window_id, mut cx)
}

pub fn open_project_debug_tasks_file(workspace_id u64, window_id u64, mut cx AppContext) {
	open_project_config(workspace_id, '.zed/debug.json', 'initial_local_debug_tasks_content', window_id, mut cx)
}

fn open_project_config(workspace_id u64, path string, asset string, window_id u64, mut cx AppContext) {
	content := cx.asset(asset) or {
		cx.errors << err.msg()
		return
	}
	if task := open_local_file(workspace_id, path, content, window_id, mut cx) {
		cx.detach_task(task, 'Opening project configuration')
	}
}

pub fn open_worktree_setup_tasks_file(workspace_id u64, window_id u64, mut cx AppContext) {
	content := cx.asset('initial_worktree_setup_tasks_content') or {
		cx.errors << err.msg()
		return
	}
	open_task := open_local_file(workspace_id, '.zed/tasks.json', content, window_id, mut cx) or { return }
	task := cx.new_task()
	cx.file_runtime.jobs[task.id] = FileJob{ task: task, kind: .worktree_setup, phase: .child_task, child_task: open_task, workspace_id: workspace_id, window_id: window_id }
	cx.detach_task(task, 'Opening worktree setup tasks')
}

pub fn open_local_file(workspace_id u64, settings_relative_path string, initial_contents string, window_id u64, mut cx AppContext) ?Task {
	workspace := cx.workspace(workspace_id) or { return cx.failed_task(err.msg()) }
	project := cx.project(workspace.project_id) or { return cx.failed_task(err.msg()) }
	for tree in project.worktrees {
		if !tree.alive || !tree.visible || !tree.root_is_dir { continue }
		task := cx.new_task()
		cx.worktrees[tree.id] = tree.clone()
		cx.emit(HostRequest{ operation: 'entity.retain', subject_id: project.id, text: 'project' })
		cx.emit(HostRequest{ operation: 'entity.retain', subject_id: tree.id, text: 'worktree' })
		path := devcontainer.path_join(tree.abs_path.clone(), settings_relative_path.clone())
		request := cx.request(HostRequest{ operation: 'fs.metadata', fs_id: project.fs_id, path: path, project_id: project.id })
		cx.file_runtime.jobs[task.id] = FileJob{ task: task, kind: .local, phase: .metadata, request_id: request, workspace_id: workspace_id, window_id: window_id, project_id: project.id, worktree_id: tree.id, path: settings_relative_path.clone(), initial_content: initial_contents.clone(), project_captured: true, worktree_captured: true }
		return task
	}
	cx.show_notification(Notification{ id: 'NoOpenFolders', workspace_id: workspace_id, body: 'This project has no folders open.' })
	return none
}

pub fn open_bundled_file(workspace_id u64, text string, title string, language string, window_id u64, mut cx AppContext) Task {
	workspace := cx.workspace(workspace_id) or { return cx.failed_task(err.msg()) }
	for id in workspace.editor_ids {
		editor := cx.editor(id) or { continue }
		if !editor.read_only || editor.title != title || !editor.singleton { continue }
		buffer := cx.buffer(editor.buffer_id) or { continue }
		if buffer.file_path != none { continue }
		activate_editor_snapshot(editor.id, workspace_id, window_id, mut cx) or { return cx.failed_task(err.msg()) }
		return cx.ready_task(HostId{ value: editor.id })
	}
	app_state := cx.app_states[workspace.app_state_id] or { return cx.failed_task('AppState adapter is unavailable') }
	task := cx.new_task()
	request := cx.request(HostRequest{ operation: 'languages.language_for_name', languages_id: app_state.languages_id, text: language.clone() })
	cx.file_runtime.jobs[task.id] = FileJob{ task: task, kind: .bundled, phase: .language, request_id: request, workspace_id: workspace_id, window_id: window_id, text: text.clone(), title: title.clone() }
	return task
}

pub fn open_settings_file(abs_path string, default_content string, window_id u64, mut cx AppContext) Task {
	window := cx.window(window_id) or { return cx.failed_task(err.msg()) }
	workspace := cx.workspace(window.workspace_id) or { return cx.failed_task(err.msg()) }
	task := cx.new_task()
	request := cx.request(HostRequest{ operation: 'workspace.with_local_or_wsl_workspace', workspace_id: workspace.id, window_id: window_id })
	cx.file_runtime.jobs[task.id] = FileJob{ task: task, kind: .settings, phase: .local_workspace, request_id: request, workspace_id: workspace.id, window_id: window_id, path: abs_path.clone(), initial_content: default_content.clone() }
	return task
}

pub fn attach_editor_snapshot(editor EditorState, window_id u64, mut cx AppContext) ! {
	mut workspace := cx.workspace(editor.workspace_id)!
	_ := cx.window(window_id)!
	if editor.id !in workspace.editor_ids { workspace.editor_ids << editor.id }
	cx.editors[editor.id] = editor.clone()
	if mut pane := cx.panes[workspace.active_pane_id] {
		if editor.id !in pane.items { pane.items << editor.id }
		pane.active_item = editor.id
		cx.panes[pane.id] = pane.clone()
	}
	cx.workspaces[workspace.id] = workspace.clone()
	cx.emit(HostRequest{
		operation:    'workspace.add_editor'
		workspace_id: workspace.id
		window_id:    window_id
		project_id:   editor.project_id
		subject_id:   editor.id
		title:        editor.title.clone()
		ids:          [editor.buffer_id]
		data:         {
			'breadcrumb_header': editor.breadcrumb_header.clone()
			'selected_offset':   editor.selected_offset.str()
		}
		flags:        {
			'read_only':        editor.read_only
			'should_serialize': editor.should_serialize
			'focus':            true
			'activate':         true
		}
	})
}

pub fn activate_editor_snapshot(editor_id u64, workspace_id u64, window_id u64, mut cx AppContext) ! {
	mut workspace := cx.workspace(workspace_id)!
	_ := cx.window(window_id)!
	// Activate the owning pane, which need not be the currently active pane.
	for pane_id in cx.panes.keys() {
		mut pane := (cx.panes[pane_id] or { continue }).clone()
		if pane.workspace_id == workspace_id && editor_id in pane.items {
			pane.active_item = editor_id
			workspace.active_pane_id = pane.id
			cx.panes[pane.id] = pane.clone()
			cx.workspaces[workspace.id] = workspace.clone()
			break
		}
	}
	cx.emit(HostRequest{
		operation:    'workspace.activate_item'
		workspace_id: workspace_id
		window_id:    window_id
		subject_id:   editor_id
		flags:        {
			'focus':    true
			'activate': true
		}
	})
}
