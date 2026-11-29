// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

fn action_release_captures(mut job ActionJob, mut cx AppContext) {
	if job.buffer_captured != 0 {
		cx.emit(HostRequest{ operation: 'entity.release', subject_id: job.buffer_captured, text: 'buffer' })
		job.buffer_captured = 0
	}
	if job.project_captured {
		cx.emit(HostRequest{ operation: 'entity.release', subject_id: job.project_id, text: 'project' })
		job.project_captured = false
	}
}

fn action_failed(job &ActionJob, message string, mut cx AppContext) {
	cx.errors << message.clone()
	cx.fail_task(job.task, message)
}

fn action_native_type_error(job &ActionJob, mut cx AppContext) {
	action_failed(job, 'Native action adapter returned an incompatible result', mut cx)
}

fn action_create_buffer(mut job ActionJob, mut cx AppContext) {
	if _ := cx.project(job.project_id) {
		job.phase = .create_buffer
		job.request_id = cx.request(HostRequest{
			operation:  'project.create_buffer'
			project_id: job.project_id
			language:   job.language or { '' }
			flags:      {
				'language_present':   job.language != none
				'project_searchable': true
			}
		})
	} else {
		action_failed(&job, err.msg(), mut cx)
	}
}

// Native buffer creation returns a real identity. Local editor state and
// mutations are then owned by the V model, with explicit GPUI effects.
fn action_attach_editor(buffer_id u64, project_id u64, workspace_id u64, window_id u64,
	text string, language ?string, title string, breadcrumb string, read_only bool,
	select_end bool, mut cx AppContext) !u64 {
	mut workspace := cx.workspace(workspace_id)!
	_ = cx.window(window_id)!
	_ = cx.project(project_id)!
	buffer := BufferState{
		id:         buffer_id
		project_id: project_id
		text:       text.clone()
		language:   language
		capability: if read_only { 'read_only' } else { 'read_write' }
	}
	cx.buffers[buffer_id] = buffer.clone()
	if read_only {
		cx.emit(HostRequest{ operation: 'buffer.set_capability', subject_id: buffer_id, text: 'read_only' })
	}
	cx.emit(HostRequest{ operation: 'buffer.set_text', subject_id: buffer_id, text: text.clone() })
	editor_id := cx.alloc_id()
	editor := EditorState{
		id:                editor_id
		project_id:        project_id
		workspace_id:      workspace_id
		buffer_id:         buffer_id
		title:             title.clone()
		breadcrumb_header: breadcrumb.clone()
		read_only:         read_only
		selected_offset:   if select_end { text.len } else { 0 }
	}
	cx.editors[editor_id] = editor.clone()
	workspace.editor_ids << editor_id
	cx.workspaces[workspace_id] = workspace.clone()
	if existing_pane := cx.panes[workspace.active_pane_id] {
		mut pane := existing_pane.clone()
		pane.items << editor_id
		pane.active_item = editor_id
		cx.panes[pane.id] = pane.clone()
	}
	cx.emit(HostRequest{
		operation:    if title.len > 0 { 'editor.for_multibuffer' } else { 'editor.for_buffer' }
		subject_id:   editor_id
		project_id:   project_id
		workspace_id: workspace_id
		window_id:    window_id
		ids:          [buffer_id]
		title:        title.clone()
		data:         {
			'breadcrumb_header': breadcrumb.clone()
		}
		flags:        {
			'singleton': true
			'read_only': read_only
		}
	})
	if select_end {
		cx.emit(HostRequest{
			operation:  'editor.change_selections'
			subject_id: editor_id
			data:       {
				'start':   text.len.str()
				'end':     text.len.str()
				'options': 'default'
			}
		})
	}
	cx.emit(HostRequest{
		operation:    'workspace.add_item_to_active_pane'
		workspace_id: workspace_id
		window_id:    window_id
		subject_id:   editor_id
		flags:        {
			'focus': true
		}
	})
	return editor_id
}

fn clamp_action_font_size(value f32) f32 {
	// theme_settings::clamp_font_size uses the pinned 6px..100px range.
	return if value < 6 {
		f32(6)
	} else if value > 100 {
		f32(100)
	} else {
		value
	}
}

fn action_font_patch(action string, cx &AppContext) HostRecord {
	mut data := map[string]string{}
	mut flags := map[string]bool{}
	match action {
		'zed::IncreaseUiFontSize' {
			data['ui_font_size'] = clamp_action_font_size(cx.settings.ui_font_size + 1).str()
		}
		'zed::DecreaseUiFontSize' {
			data['ui_font_size'] = clamp_action_font_size(cx.settings.ui_font_size - 1).str()
		}
		'zed::ResetUiFontSize' { flags['remove_ui_font_size'] = true }
		'zed::IncreaseBufferFontSize' {
			data['buffer_font_size'] = clamp_action_font_size(cx.settings.buffer_font_size + 1).str()
		}
		'zed::DecreaseBufferFontSize' {
			data['buffer_font_size'] = clamp_action_font_size(cx.settings.buffer_font_size - 1).str()
		}
		'zed::ResetBufferFontSize' { flags['remove_buffer_font_size'] = true }
		else {
			flags['remove_ui_font_size'] = true
			flags['remove_buffer_font_size'] = true
			flags['remove_agent_ui_font_size'] = true
			flags['remove_agent_buffer_font_size'] = true
		}
	}
	return HostRecord{ data: data, flags: flags }
}

fn advance_registered_actions(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.actions_runtime.jobs.keys() {
		mut job := (cx.actions_runtime.jobs[id] or { continue }).clone()
		if job.phase == .child_task {
			result := cx.task_result(job.child_task) or { continue }
			if !result.ok { cx.errors << result.error.clone() }
			cx.finish_task(job.task, HostUnit{})
			action_release_captures(mut job, mut cx)
			cx.actions_runtime.jobs.delete(id)
			progressed = true
			continue
		}
		reply := cx.take_reply(job.request_id) or { continue }
		progressed = true
		match job.phase {
			.snapshot {
				if !reply.ok {
					action_failed(&job, reply.error, mut cx)
				} else if reply.value is HostId {
					job.phase = .format_report
					job.request_id = cx.request(HostRequest{ operation: 'input_latency.format_report', subject_id: reply.value.value })
				} else {
					action_native_type_error(&job, mut cx)
				}
			}
			.format_report {
				if !reply.ok {
					action_failed(&job, reply.error, mut cx)
				} else if reply.value is HostText {
					job.text = reply.value.value.clone()
					action_create_buffer(mut job, mut cx)
				} else {
					action_native_type_error(&job, mut cx)
				}
			}
			.language {
				if !reply.ok {
					cx.errors << reply.error.clone()
				} else if reply.value is HostText {
					job.language = reply.value.value.clone()
				} else if reply.value is HostOptionalText {
					if value := reply.value.value { job.language = value.clone() }
				} else {
					action_native_type_error(&job, mut cx)
				}
				if cx.task_result(job.task) == none { action_create_buffer(mut job, mut cx) }
			}
			.create_buffer {
				if !reply.ok {
					action_failed(&job, reply.error, mut cx)
				} else if reply.value is HostId {
					title := if job.kind == .accessibility { 'Accessibility Tree' } else { '' }
					if editor := action_attach_editor(reply.value.value, job.project_id, job.workspace_id,
						job.window_id, job.text.clone(), job.language, title.clone(), title.clone(), false, false, mut cx) {
						cx.finish_task(job.task, HostId{ value: editor })
					} else {
						action_failed(&job, err.msg(), mut cx)
					}
				} else {
					action_native_type_error(&job, mut cx)
				}
			}
			.parse_url {
				if !reply.ok {
					cx.emit(HostRequest{
						operation:    'workspace.show_error'
						workspace_id: job.workspace_id
						text:         'Opening this URL in a browser failed because the URL is invalid: ${job.text}\n\nError was: ${reply.error}'
					})
					cx.finish_task(job.task, HostUnit{})
				} else if reply.value is HostText {
					action_open_url(reply.value.value.clone(), mut cx)
					cx.finish_task(job.task, HostUnit{})
				} else {
					action_native_type_error(&job, mut cx)
				}
			}
			.remote_prompt {
				if !reply.ok {
					cx.errors << reply.error.clone()
					cx.finish_task(job.task, HostUnit{})
				} else if reply.value is HostOpenPathResult {
					if selected := reply.value.value {
						job.child_task = open_new_ssh_project_from_project(job.workspace_id,
							selected.paths.clone(), selected.open_in_new_window, job.window_id, mut cx)
						job.phase = .child_task
					} else {
						cx.finish_task(job.task, HostUnit{})
					}
				} else {
					action_native_type_error(&job, mut cx)
				}
			}
			.scheme_registration {
				if !reply.ok {
					cx.emit(HostRequest{
						operation: 'window.prompt_error'
						window_id: job.window_id
						title:     'Error registering zed:// scheme'
						text:      reply.error.clone()
					})
					cx.fail_task(job.task, reply.error)
				} else if _ := cx.workspace(job.workspace_id) {
					cx.emit(HostRequest{
						operation:    'workspace.show_toast'
						workspace_id: job.workspace_id
						text:         'zed:// links will now open in ${cx.release_channel_name}.'
						data:         {
							'id': 'RegisterZedScheme'
						}
					})
					cx.finish_task(job.task, HostUnit{})
				} else {
					action_failed(&job, err.msg(), mut cx)
				}
			}
			.open_window {
				if !reply.ok {
					if job.kind == .new_window {
						cx.fail_task(job.task, reply.error)
					} else {
						action_failed(&job, reply.error, mut cx)
					}
				} else if reply.value is HostRecord {
					if reply.value.ids.len < 2 {
						action_native_type_error(&job, mut cx)
					} else {
						workspace_id := reply.value.ids[0]
						window_id := reply.value.ids[1]
						if job.kind == .new_window {
							cx.emit(HostRequest{
								operation: 'app.activate'
								flags:     {
									'ignoring_other_apps': true
								}
							})
							initialize_new_window(workspace_id, window_id, mut cx)
						} else {
							cx.emit(HostRequest{ operation: 'editor.new_file', workspace_id: workspace_id, window_id: window_id })
						}
						cx.finish_task(job.task, HostUnit{})
					}
				} else {
					action_native_type_error(&job, mut cx)
				}
			}
			.remove_group, .server_path, .font_apply {
				if !reply.ok {
					action_failed(&job, reply.error, mut cx)
				} else {
					cx.finish_task(job.task, HostUnit{})
				}
			}
			.server_buffer {
				if !reply.ok {
					action_failed(&job, reply.error, mut cx)
				} else if reply.value is HostRecord {
					path := reply.value.data['path'] or { panic('Settings file must have a location') }
					// Return [worktree_id, buffer_id]. The source keeps the returned
					// Buffer entity alive until the subsequent open_path future ends.
					if reply.value.ids.len < 2 {
						action_native_type_error(&job, mut cx)
					} else if _ := cx.workspace(job.workspace_id) {
						job.buffer_captured = reply.value.ids[1]
						cx.emit(HostRequest{ operation: 'entity.retain', subject_id: job.buffer_captured, text: 'buffer' })
						job.phase = .server_path
						job.request_id = cx.request(HostRequest{
							operation:    'workspace.open_path'
							workspace_id: job.workspace_id
							window_id:    job.window_id
							project_id:   job.project_id
							subject_id:   reply.value.ids[0]
							path:         path.clone()
							flags:        {
								'focus': true
							}
						})
					} else {
						action_failed(&job, err.msg(), mut cx)
					}
				} else {
					action_native_type_error(&job, mut cx)
				}
			}
			.font_begin {
				if !reply.ok {
					action_failed(&job, reply.error, mut cx)
				} else if reply.value is HostId {
					// Read the effective font size when the native update callback is
					// ready, matching the callback's late ThemeSettings access.
					patch := action_font_patch(job.font_action.clone(), &cx)
					job.phase = .font_apply
					job.request_id = cx.request(HostRequest{
						operation:  'settings.update_file.apply'
						fs_id:      job.fs_id
						subject_id: reply.value.value
						data:       patch.data.clone()
						flags:      patch.flags.clone()
					})
				} else {
					action_native_type_error(&job, mut cx)
				}
			}
			.child_task {}
		}
		if cx.task_result(job.task) != none {
			action_release_captures(mut job, mut cx)
			cx.actions_runtime.jobs.delete(id)
		} else {
			cx.actions_runtime.jobs[id] = job.clone()
		}
	}
	return progressed
}

pub fn advance_action_tasks(mut cx AppContext) bool {
	mut progress := advance_registered_actions(mut cx)
	progress = advance_quit_tasks(mut cx) || progress
	progress = advance_log_tasks(mut cx) || progress
	progress = advance_about_tasks(mut cx) || progress
	return progress
}
