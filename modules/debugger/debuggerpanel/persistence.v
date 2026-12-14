// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

pub enum DocumentOperation {
	go_to_definition
	save
}

pub struct DocumentJob {
	panel       WeakPanel
	workspace   WeakHandle
	host        Host
	project     Handle
	source      TaskSource
	scenario    Scenario
	worktree_id u64
	operation   DocumentOperation
}

pub fn (panel &DebugPanel) go_to_scenario_definition(source TaskSource, scenario Scenario, worktree_id u64) DocumentJob {
	return DocumentJob{ panel: panel.downgrade(), workspace: panel.inner.get().workspace.clone(), host: panel.host(), project: panel.project().clone(), source: source, scenario: scenario, worktree_id: worktree_id, operation: .go_to_definition }
}

pub fn (panel &DebugPanel) save_scenario(scenario Scenario, worktree_id u64) DocumentJob {
	return DocumentJob{ panel: panel.downgrade(), workspace: panel.inner.get().workspace.clone(), host: panel.host(), project: panel.project().clone(), scenario: scenario, worktree_id: worktree_id, operation: .save }
}

fn reply_handle(reply &PersistReply) !Handle {
	value := reply.handle_clone() or { return error('expected editor') }
	return value
}

fn reply_path(reply &PersistReply, message string) !ProjectPath {
	defer { drop_owned(message) }
	value := reply.project_path_clone() or { return error(message.clone()) }
	return value
}

fn relative_join(parent &string, child &string) string {
	return if parent.len == 0 { child.clone() } else { parent.trim_right('/') + '/' + *child }
}

fn relative_ends_vscode(path &string) bool {
	parts := path.split('/')
	defer { drop_owned(parts) }
	mut index := parts.len - 1
	for index >= 0 {
		if parts[index] != '' && parts[index] != '.' { return parts[index] == '.vscode' }
		index--
	}
	return false
}

pub fn (job &DocumentJob) run() ! {
	workspace := job.workspace.upgrade() or {
		if job.operation == .go_to_definition { return }
		return error('debuggerpanel: workspace was dropped')
	}
	defer { drop_owned(workspace) }
	if job.operation == .save || job.source.kind == .other {
		job.run_save(&workspace)!
		return
	}
	mut path := ProjectPath{}
	if job.source.kind == .absolute {
		reply := job.host.persisted(PersistRequest{ operation: .path_for_absolute, target: workspace.clone(), path: job.source.absolute_path.clone() })!
		path = reply_path(&reply, 'no abs path')!
		drop_owned(reply)
	} else {
		name := if relative_ends_vscode(&job.source.directory) {
			'launch.json'
		} else {
			'debug.json'
		}
		path = ProjectPath{ worktree_id: job.source.worktree_id, path: relative_join(&job.source.directory, &name) }
	}
	opened := job.host.persisted(PersistRequest{ operation: .open_editor, target: workspace.clone(), project_path: path })!
	editor := reply_handle(&opened)!
	drop_owned(opened)
	defer { drop_owned(editor) }
	text := job.host.persisted(PersistRequest{ operation: .editor_text, target: editor.clone() })!
	defer { drop_owned(text) }
	// The source comment describes reverse search, but its code uses forward
	// enumerate().find_map(). Preserve the first matching row.
	lines := text.text.split_into_lines()
	defer { drop_owned(lines) }
	for row in 0 .. lines.len {
		if lines[row].contains(job.scenario.label) && lines[row].contains('"label": ') {
			result := job.host.persisted(PersistRequest{ operation: .go_to_point, target: editor.clone(), row: u32(row), column: 4 })!
			drop_owned(result)
			break
		}
	}
}

fn (job &DocumentJob) run_save(workspace &Handle) ! {
	root := job.host.persisted(PersistRequest{ operation: .worktree_absolute_path, target: workspace.clone(), worktree_id: job.worktree_id })!
	defer { drop_owned(root) }
	if !root.found { return error("Couldn't get worktree path") }
	serialized := job.host.persisted(PersistRequest{ operation: .serialize_scenario, scenario: job.scenario.clone() })!
	defer { drop_owned(serialized) }
	settings := job.host.settings(job.host.resource.get())!
	defer { drop_owned(settings) }
	folder := job.host.join_path(job.host.resource.get(), &root.text, &settings.local_settings_folder)!
	defer { drop_owned(folder) }
	directory := job.host.persisted(PersistRequest{ operation: .is_dir, path: folder.clone() })!
	exists_dir := directory.flag
	drop_owned(directory)
	if !exists_dir {
		made := job.host.persisted(PersistRequest{ operation: .create_dir, path: folder.clone() })!
		drop_owned(made)
	}
	path := job.host.join_path(job.host.resource.get(), &root.text, &settings.local_debug_relative_path)!
	defer { drop_owned(path) }
	file := job.host.persisted(PersistRequest{ operation: .is_file, path: path.clone() })!
	exists_file := file.flag
	drop_owned(file)
	if !exists_file {
		created := job.host.persisted(PersistRequest{ operation: .create_file, path: path.clone() })!
		drop_owned(created)
		written := job.host.persisted(PersistRequest{ operation: .write_file, path: path.clone(), text: settings.initial_debug_content.clone() })!
		drop_owned(written)
	}
	project_path := job.host.persisted(PersistRequest{ operation: .path_for_absolute, target: workspace.clone(), path: path.clone() })!
	relative := reply_path(&project_path, "Couldn't get project path for .zed/debug.json in active worktree")!
	drop_owned(project_path)
	// Re-enter through the weak panel before opening, matching the source update.
	panel := job.panel.upgrade() or { return error('debuggerpanel: panel was dropped') }
	drop_owned(panel)
	opened := job.host.persisted(PersistRequest{ operation: .open_editor, target: workspace.clone(), project_path: relative })!
	editor := reply_handle(&opened)!
	drop_owned(opened)
	defer { drop_owned(editor) }
	lines := serialized.text.split_into_lines()
	mut indented := []string{cap: lines.len}
	for index in 0 .. lines.len { indented << '  ${lines[index]}' }
	drop_owned(lines)
	new_scenario := (&indented).join('\n')
	drop_owned(indented)
	insert_task_into_editor(&job.host, &editor, new_scenario, &job.project)!
}

pub fn insert_task_into_editor(host &Host, editor &Handle, new_scenario string, project &Handle) ! {
	inserted := host.persisted(PersistRequest{ operation: .insert_task, target: editor.clone(), text: new_scenario })!
	drop_owned(inserted)
	saved := host.persisted(PersistRequest{ operation: .save_editor, target: editor.clone(), project: project.clone() })!
	drop_owned(saved)
}

pub fn (panel &DebugPanel) copy_debug_adapter_arguments() ! {
	active := panel.active_session() or { return }
	host := panel.host()
	mut session := active.data.get().session.clone()
	drop_owned(active)
	defer {
		drop_owned(host)
		drop_owned(session)
	}
	for {
		info := host.session_info(host.resource.get(), &session)!
		parent := info.parent_clone()
		drop_owned(info)
		if value := parent { session = value } else { break }
	}
	info := host.session_info(host.resource.get(), &session)!
	binary := info.binary_clone() or {
		drop_owned(info)
		return
	}
	drop_owned(info)
	if encoded := host.persisted(PersistRequest{ operation: .serialize_binary, binary: binary }) {
		host.emit(Command{ action: .write_clipboard, text: encoded.text.clone() })!
		drop_owned(encoded)
	}
}
