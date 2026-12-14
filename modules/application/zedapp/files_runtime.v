// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

import modules.project.devcontainer

fn file_worktree(project_id u64, tree_id u64, cx &AppContext) !WorktreeState {
	if retained := cx.worktrees[tree_id] {
		if retained.alive { return retained.clone() }
	}
	project := cx.project(project_id)!
	for tree in project.worktrees { if tree.id == tree_id && tree.alive { return tree.clone() } }
	return error('worktree was removed')
}

fn file_entry_created(job &FileJob, path string, mut cx AppContext) ! {
	mut updated := file_worktree(job.project_id, job.worktree_id, &cx)!
	if path !in updated.entries { updated.entries << path.clone() }
	cx.worktrees[updated.id] = updated.clone()
	if original := cx.projects[job.project_id] {
		mut project := original.clone()
		for index, tree in project.worktrees {
			if tree.id == job.worktree_id { project.worktrees[index] = updated.clone() }
		}
		cx.projects[project.id] = project.clone()
	}
}

fn file_request_open(mut job FileJob, mut cx AppContext) ! {
	_ := cx.workspace(job.workspace_id)!
	_ := cx.window(job.window_id)!
	job.request_id = cx.request(HostRequest{
		operation:    'workspace.open_path'
		workspace_id: job.workspace_id
		window_id:    job.window_id
		project_id:   job.project_id
		subject_id:   job.worktree_id
		path:         job.path.clone()
		flags:        {
			'focus': true
		}
	})
	job.phase = .open_editor
}

fn file_create_or_open(mut job FileJob, mut cx AppContext) ! {
	tree := file_worktree(job.project_id, job.worktree_id, &cx)!
	if job.path !in tree.entries {
		job.request_id = cx.request(HostRequest{
			operation:  'project.create_entry'
			project_id: job.project_id
			subject_id: job.worktree_id
			path:       job.path.clone()
			flags:      {
				'is_directory': false
			}
		})
		job.phase = .create_file
	} else {
		file_request_open(mut job, mut cx)!
	}
}

fn file_capture_project(mut job FileJob, mut cx AppContext) {
	if job.project_captured { return }
	cx.emit(HostRequest{ operation: 'entity.retain', subject_id: job.project_id, text: 'project' })
	job.project_captured = true
}

fn file_release_lease(mut job FileJob, mut cx AppContext) {
	if job.worktree_captured {
		cx.emit(HostRequest{ operation: 'entity.release', subject_id: job.worktree_id, text: 'worktree' })
		job.worktree_captured = false
	}
	if job.worktree_lease > 0 {
		cx.emit(HostRequest{ operation: 'worktree.release_lease', subject_id: job.worktree_lease, project_id: job.project_id })
		job.worktree_lease = 0
	}
	if job.project_captured {
		cx.emit(HostRequest{ operation: 'entity.release', subject_id: job.project_id, text: 'project' })
		job.project_captured = false
	}
}

fn file_fail(mut job FileJob, message string, mut cx AppContext) {
	if job.request_id > 0 { cx.cancel_request(job.request_id) }
	file_release_lease(mut job, mut cx)
	cx.fail_task(job.task, message)
	cx.file_runtime.jobs.delete(job.task.id)
}

fn file_finish(mut job FileJob, value HostValue, mut cx AppContext) {
	file_release_lease(mut job, mut cx)
	cx.finish_task(job.task, value)
	cx.file_runtime.jobs.delete(job.task.id)
}

fn file_reply_error(reply &HostReply, context string) string {
	return if context.len > 0 { '${context}: ${reply.error}' } else { reply.error.clone() }
}

fn file_install_editor(reply &HostReply, job &FileJob, mut cx AppContext) !u64 {
	if reply.value !is HostEditor { return error('unexpected item type: expected editor item') }
	mut editor := reply.value.editor.clone()
	mut buffer := reply.value.buffer.clone()
	if editor.id == 0 || (editor.singleton && buffer.id == 0) {
		return error('Editor adapter returned an invalid identity')
	}
	editor.workspace_id = job.workspace_id
	editor.project_id = job.project_id
	if buffer.id > 0 {
		buffer.project_id = job.project_id
		if editor.singleton { editor.buffer_id = buffer.id }
		// Seed only an empty singleton; an existing excluded file's contents
		// survive because the initial metadata check did not trust the index.
		if editor.singleton && buffer.text.len == 0 {
			buffer.text = job.initial_content.clone()
			cx.emit(HostRequest{
				operation:  'buffer.edit'
				subject_id: buffer.id
				text:       job.initial_content.clone()
				data:       {
					'start': '0'
					'end':   '0'
				}
			})
		}
		cx.buffers[buffer.id] = buffer.clone()
	}
	cx.editors[editor.id] = editor.clone()
	// workspace.open_path already added and focused the native item. Mirror
	// that snapshot without asking the native host to open it a second time.
	mut workspace := cx.workspace(job.workspace_id) or { return editor.id }
	if editor.id !in workspace.editor_ids { workspace.editor_ids << editor.id }
	if previous := cx.panes[workspace.active_pane_id] {
		mut pane := previous.clone()
		if editor.id !in pane.items { pane.items << editor.id }
		pane.active_item = editor.id
		cx.panes[pane.id] = pane.clone()
	}
	cx.workspaces[workspace.id] = workspace.clone()
	return editor.id
}

// Native replies advance one original await at a time. Parallel operations in
// other sections are independently queued; this file's per-task order remains
// metadata -> directory/file creation -> editor opening -> optional seeding.
pub fn advance_file_tasks(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.file_runtime.jobs.keys() {
		mut job := (cx.file_runtime.jobs[id] or { continue }).clone()
		if job.phase == .child_task {
			result := cx.task_result(job.child_task) or { continue }
			progressed = true
			if !result.ok {
				file_fail(mut job, result.error.clone(), mut cx)
				continue
			}
			editor_id := result.value.id_value() or {
				file_fail(mut job, 'Editor task returned an incompatible result', mut cx)
				continue
			}
			editor := cx.editor(editor_id) or {
				file_fail(mut job, err.msg(), mut cx)
				continue
			}
			job.editor_id = editor.id
			// editor.text() also supports non-singleton multibuffers.
			if editor.singleton {
				buffer := cx.buffer(editor.buffer_id) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				file_check_worktree_example(mut job, buffer.text.clone(), mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
			} else if text := editor.text_projection {
				file_check_worktree_example(mut job, text.clone(), mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
			} else {
				_ := cx.window(job.window_id) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				job.request_id = cx.request(HostRequest{ operation: 'editor.text', subject_id: editor.id, window_id: job.window_id })
				job.phase = .editor_text
			}
			if cx.task_result(job.task) != none { continue }
			cx.file_runtime.jobs[id] = job.clone()
			continue
		}
		reply := cx.take_reply(job.request_id) or { continue }
		progressed = true
		match job.phase {
			.metadata {
				mut exists := false
				if reply.ok {
					if reply.value is HostMetadata {
						if metadata := reply.value.value {
							exists = !metadata.is_dir && !metadata.is_fifo
						}
					} else {
						file_fail(mut job, 'Filesystem metadata adapter returned an incompatible result', mut cx)
						continue
					}
				}
				if exists {
					file_request_open(mut job, mut cx) or {
						file_fail(mut job, err.msg(), mut cx)
						continue
					}
				} else {
					tree := file_worktree(job.project_id, job.worktree_id, &cx) or {
						file_fail(mut job, err.msg(), mut cx)
						continue
					}
					parent := devcontainer.path_parent(job.path.clone()) or { '' }
					if parent.len > 0 && parent !in tree.entries {
						job.parent_path = parent.clone()
						job.request_id = cx.request(HostRequest{
							operation:  'project.create_entry'
							project_id: job.project_id
							subject_id: job.worktree_id
							path:       parent.clone()
							flags:      {
								'is_directory': true
							}
						})
						job.phase = .create_parent
					} else {
						file_create_or_open(mut job, mut cx) or {
							file_fail(mut job, err.msg(), mut cx)
							continue
						}
					}
				}
			}
			.create_parent {
				if !reply.ok {
					file_fail(mut job, file_reply_error(&reply, 'worktree was removed'), mut cx)
					continue
				}
				file_entry_created(&job, job.parent_path.clone(), mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				file_create_or_open(mut job, mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
			}
			.create_file {
				if !reply.ok {
					file_fail(mut job, file_reply_error(&reply, 'worktree was removed'), mut cx)
					continue
				}
				file_entry_created(&job, job.path.clone(), mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				file_request_open(mut job, mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
			}
			.open_editor {
				if !reply.ok {
					file_fail(mut job, reply.error.clone(), mut cx)
					continue
				}
				editor_id := file_install_editor(&reply, &job, mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				file_finish(mut job, HostId{ value: editor_id }, mut cx)
				continue
			}
			.language {
				if reply.ok {
					match reply.value {
						HostText { job.language = reply.value.value.clone() }
						HostOptionalText {
							if value := reply.value.value { job.language = value.clone() }
						}
						else {
							file_fail(mut job, 'Language adapter returned an incompatible result', mut cx)
							continue
						}
					}
				} else {
					cx.errors << reply.error.clone()
				}
				workspace := cx.workspace(job.workspace_id) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				_ := cx.window(job.window_id) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				job.project_id = workspace.project_id
				// The source retains project.clone() across buffer creation and attachment.
				file_capture_project(mut job, mut cx)
				job.request_id = cx.request(HostRequest{
					operation:  'project.create_buffer'
					project_id: job.project_id
					language:   job.language or { '' }
					flags:      {
						'language_present':   job.language != none
						'project_searchable': false
					}
				})
				job.phase = .create_buffer
			}
			.create_buffer {
				if !reply.ok {
					file_fail(mut job, reply.error.clone(), mut cx)
					continue
				}
				buffer_id := reply.value.id_value() or {
					file_fail(mut job, 'Buffer adapter returned an incompatible result', mut cx)
					continue
				}
				if buffer_id == 0 {
					file_fail(mut job, 'Buffer adapter returned an incompatible result', mut cx)
					continue
				}
				cx.buffers[buffer_id] = BufferState{ id: buffer_id, project_id: job.project_id, text: job.text.clone(), language: job.language, capability: 'read_only' }
				cx.emit(HostRequest{ operation: 'buffer.set_text', subject_id: buffer_id, text: job.text.clone() })
				cx.emit(HostRequest{ operation: 'buffer.set_capability', subject_id: buffer_id, text: 'read_only' })
				editor := EditorState{ id: cx.alloc_id(), project_id: job.project_id, workspace_id: job.workspace_id, buffer_id: buffer_id, title: job.title.clone(), breadcrumb_header: job.title.clone(), read_only: true, should_serialize: false }
				attach_editor_snapshot(editor.clone(), job.window_id, mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				file_finish(mut job, HostId{ value: editor.id }, mut cx)
				continue
			}
			.local_workspace {
				if !reply.ok {
					file_fail(mut job, reply.error.clone(), mut cx)
					continue
				}
				match reply.value {
					HostId {
						job.workspace_id = reply.value.value
						workspace := cx.workspace(job.workspace_id) or {
							file_fail(mut job, err.msg(), mut cx)
							continue
						}
						job.window_id = workspace.window_id
						job.project_id = workspace.project_id
					}
					HostRecord {
						if reply.value.ids.len < 2 {
							file_fail(mut job, 'Local workspace adapter returned incomplete identities', mut cx)
							continue
						}
						job.workspace_id = reply.value.ids[0]
						job.window_id = reply.value.ids[1]
						workspace := cx.workspace(job.workspace_id) or {
							file_fail(mut job, err.msg(), mut cx)
							continue
						}
						job.project_id = workspace.project_id
					}
					else {
						file_fail(mut job, 'Local workspace adapter returned an incompatible result', mut cx)
						continue
					}
				}
				_ := cx.window(job.window_id) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				config_dir := cx.paths['config_dir'] or {
					file_fail(mut job, 'Config directory adapter is unavailable', mut cx)
					continue
				}
				// Hold the project through path conversion, worktree setup and opening.
				file_capture_project(mut job, mut cx)
				job.request_id = cx.request(HostRequest{ operation: 'project.try_windows_path_to_wsl', project_id: job.project_id, path: config_dir.clone() })
				job.phase = .config_path
			}
			.config_path {
				if !reply.ok {
					file_fail(mut job, reply.error.clone(), mut cx)
					continue
				}
				config_path := reply.value.text_value() or {
					file_fail(mut job, 'Config path adapter returned an incompatible result', mut cx)
					continue
				}
				job.request_id = cx.request(HostRequest{
					operation:  'project.find_or_create_worktree'
					project_id: job.project_id
					path:       config_path.clone()
					flags:      {
						'visible':              false
						'retain_until_release': true
					}
				})
				job.phase = .worktree
			}
			.worktree {
				if !reply.ok {
					file_fail(mut job, reply.error.clone(), mut cx)
					continue
				}
				worktree_lease := reply.value.id_value() or {
					file_fail(mut job, 'Worktree adapter returned an incompatible result', mut cx)
					continue
				}
				if worktree_lease == 0 {
					file_fail(mut job, 'Worktree adapter returned an incompatible result', mut cx)
					continue
				}
				// Retain the dedicated settings worktree across the final await.
				job.worktree_lease = worktree_lease
				_ := cx.workspace(job.workspace_id) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				_ := cx.window(job.window_id) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				job.request_id = cx.request(HostRequest{ operation: 'workspace.create_and_open_local_file', workspace_id: job.workspace_id, window_id: job.window_id, project_id: job.project_id, path: job.path.clone(), content: job.initial_content.clone() })
				job.phase = .settings_open
			}
			.settings_open, .remote_open, .insert_example {
				if !reply.ok {
					file_fail(mut job, reply.error.clone(), mut cx)
					continue
				}
				file_finish(mut job, HostUnit{}, mut cx)
				continue
			}
			.editor_text {
				if !reply.ok {
					file_fail(mut job, reply.error.clone(), mut cx)
					continue
				}
				text := reply.value.text_value() or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				file_check_worktree_example(mut job, text, mut cx) or {
					file_fail(mut job, err.msg(), mut cx)
					continue
				}
				if cx.task_result(job.task) != none { continue }
			}
			.child_task {}
		}
		cx.file_runtime.jobs[id] = job.clone()
	}
	return progressed
}

fn file_check_worktree_example(mut job FileJob, text string, mut cx AppContext) ! {
	_ := cx.window(job.window_id)!
	_ := cx.editor(job.editor_id)!
	// Even a comment or the old serde alias means the example already exists.
	if text.contains('create_worktree') || text.contains('create_git_worktree') {
		file_finish(mut job, HostUnit{}, mut cx)
		return
	}
	job.request_id = cx.request(HostRequest{ operation: 'tasks_ui.insert_task_json_into_editor', subject_id: job.editor_id, window_id: job.window_id, text: worktree_setup_task_example })
	job.phase = .insert_example
}
