// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

import sync.stdatomic

// V's sequentially consistent atomics are stronger than Rust's Acquire/Release
// loads/stores. Keep the source process-wide guard, not a per-workspace flag.
__global (
	waiting_quit_confirmation = u64(0)
)

pub fn quit(mut cx AppContext) Task {
	if stdatomic.load_u64(&waiting_quit_confirmation) != 0 {
		return cx.ready_task(HostUnit{})
	}
	should_confirm := cx.settings.confirm_quit
	mut first := []u64{}
	mut inactive := []u64{}
	// Stable partition equals sort_by_key(active == Some(false)); unknown
	// active status remains in the first group alongside the active window.
	for id in cx.window_order {
		if window := cx.windows[id] {
			if !window.alive || window.kind != 'multi_workspace' { continue }
			if active := window.active {
				if !active {
					inactive << id
					continue
				}
			}
			first << id
		}
	}
	first << inactive
	task := cx.new_task()
	mut job := QuitJob{ task: task, windows: first.clone() }
	if should_confirm && first.len > 0 {
		job.phase = .prompt_start
		job.request_id = cx.request(HostRequest{
			operation: 'window.prompt.start'
			window_id: first[0]
			title:     'Are you sure you want to quit?'
			arguments: ['Quit', 'Cancel']
			data:      {
				'level': 'info'
			}
		})
	} else {
		job.phase = .prepare
		job.request_id = cx.request(HostRequest{ operation: 'workspace.prepare_windows_to_quit', ids: first.clone() })
	}
	cx.actions_runtime.quit_jobs[task.id] = job.clone()
	cx.detach_task(task, '')
	return task
}

fn advance_quit_tasks(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.actions_runtime.quit_jobs.keys() {
		mut job := (cx.actions_runtime.quit_jobs[id] or { continue }).clone()
		reply := cx.take_reply(job.request_id) or { continue }
		progressed = true
		match job.phase {
			.prompt_start {
				if !reply.ok {
					// Failure to update the first native window is logged, but
					// does not prevent the source's prepare-windows phase.
					cx.errors << reply.error.clone()
					job.phase = .prepare
					job.request_id = cx.request(HostRequest{ operation: 'workspace.prepare_windows_to_quit', ids: job.windows.clone() })
				} else if reply.value is HostId {
					stdatomic.store_u64(&waiting_quit_confirmation, 1)
					job.phase = .prompt_answer
					job.request_id = cx.request(HostRequest{ operation: 'prompt.await', subject_id: reply.value.value })
				} else {
					cx.fail_task(job.task, 'Prompt creation adapter returned an incompatible result')
				}
			}
			.prompt_answer {
				stdatomic.store_u64(&waiting_quit_confirmation, 0)
				mut accepted := false
				if reply.ok {
					if reply.value is HostRecord {
						accepted = (reply.value.ints['answer'] or { -1 }) == 0
					}
				}
				if !accepted {
					cx.finish_task(job.task, HostUnit{})
				} else {
					job.phase = .prepare
					job.request_id = cx.request(HostRequest{ operation: 'workspace.prepare_windows_to_quit', ids: job.windows.clone() })
				}
			}
			.prepare {
				if !reply.ok {
					cx.fail_task(job.task, reply.error)
				} else if reply.value is HostBool {
					if reply.value.value { cx.emit(HostRequest{ operation: 'app.quit' }) }
					cx.finish_task(job.task, HostUnit{})
				} else {
					cx.fail_task(job.task, 'Quit preparation adapter returned an incompatible result')
				}
			}
		}
		if cx.task_result(job.task) != none {
			cx.actions_runtime.quit_jobs.delete(id)
		} else {
			cx.actions_runtime.quit_jobs[id] = job.clone()
		}
	}
	return progressed
}

pub fn open_log_file(workspace_id u64, window_id u64, mut cx AppContext) Task {
	workspace := cx.workspace(workspace_id) or { return cx.failed_task(err.msg()) }
	app := (cx.app_states[workspace.app_state_id] or { return cx.failed_task('App state was released') }).clone()
	task := cx.new_task()
	// Start all three independent futures before consuming any completion.
	old_request := cx.request(HostRequest{ operation: 'fs.load', fs_id: app.fs_id, path: cx.old_log_file.clone() })
	new_request := cx.request(HostRequest{ operation: 'fs.load', fs_id: app.fs_id, path: cx.log_file.clone() })
	language_request := cx.request(HostRequest{ operation: 'languages.language_for_name', languages_id: app.languages_id, language: 'log' })
	cx.actions_runtime.log_jobs[task.id] = LogJob{
		task:             task
		workspace_id:     workspace_id
		window_id:        window_id
		old_request:      old_request
		new_request:      new_request
		language_request: language_request
		path:             cx.log_file.clone()
	}
	cx.ignore_task(task)
	return task
}

// Rust str::lines splits LF and strips the preceding CR only for CRLF.
// A final line terminator creates no extra empty line, and a lone CR is kept.
fn action_rust_lines(text string) []string {
	if text.len == 0 { return []string{} }
	mut lines := text.split('\n')
	if text.ends_with('\n') { lines.delete_last() }
	for index in 0 .. lines.len {
		if lines[index].ends_with('\r') && (index < lines.len - 1 || text.ends_with('\n')) {
			lines[index] = lines[index][..lines[index].len - 1].clone()
		}
	}
	return lines
}

fn log_tail(old_log string, new_log string) string {
	mut lines := []string{cap: 1000}
	for text in [old_log, new_log] {
		for line in action_rust_lines(text) {
			if lines.len == 1000 { lines.delete(0) }
			lines << line.clone()
		}
	}
	mut output := ''
	for line in lines { output += line + '\n' }
	return output
}

fn log_text_reply(reply &HostReply) !string {
	if !reply.ok { return error(reply.error) }
	if reply.value is HostText { return reply.value.value.clone() }
	return error('Log-file adapter returned an incompatible result')
}

fn log_release_project(mut job LogJob, mut cx AppContext) {
	if job.project_captured {
		cx.emit(HostRequest{ operation: 'entity.release', subject_id: job.project_id, text: 'project' })
		job.project_captured = false
	}
}

fn advance_log_tasks(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.actions_runtime.log_jobs.keys() {
		mut job := (cx.actions_runtime.log_jobs[id] or { continue }).clone()
		if job.buffer_request != 0 {
			reply := cx.take_reply(job.buffer_request) or { continue }
			progressed = true
			if reply.ok {
				if reply.value is HostId {
					if _ := action_attach_editor(reply.value.value, job.project_id, job.workspace_id,
						job.window_id, job.text.clone(), job.language, 'Log',
						'Last 1000 lines in ${job.path}', true, true, mut cx) {
						// maybe!(async...) deliberately drops native editor/update errors.
					}
				}
			}
			cx.finish_task(job.task, HostUnit{})
			log_release_project(mut job, mut cx)
			cx.actions_runtime.log_jobs.delete(id)
			continue
		}
		if job.old_reply == none {
			if reply := cx.take_reply(job.old_request) {
				job.old_reply = reply.clone()
				progressed = true
			}
		}
		if job.new_reply == none {
			if reply := cx.take_reply(job.new_request) {
				job.new_reply = reply.clone()
				progressed = true
			}
		}
		if job.language_reply == none {
			if reply := cx.take_reply(job.language_request) {
				job.language_reply = reply.clone()
				progressed = true
			}
		}
		replies := job.clone()
		if old_reply := replies.old_reply {
			if new_reply := replies.new_reply {
				if language_reply := replies.language_reply {
					mut old_loaded := true
					mut new_loaded := true
					mut new_error := ''
					old_text := log_text_reply(&old_reply) or {
						old_loaded = false
						''
					}
					new_text := log_text_reply(&new_reply) or {
						new_loaded = false
						new_error = err.msg()
						''
					}
					if !old_loaded && !new_loaded {
						cx.show_notification(Notification{
							id:           'OpenLogError'
							workspace_id: job.workspace_id
							body:         'Unable to access/open log file at path ${job.path}: ${new_error}'
						})
						cx.finish_task(job.task, HostUnit{})
					} else {
						job.text = log_tail(old_text, new_text)
						if language_reply.ok {
							if language_reply.value is HostText {
								job.language = language_reply.value.value.clone()
							} else if language_reply.value is HostOptionalText {
								if language := language_reply.value.value {
									job.language = language.clone()
								}
							}
						}
						if workspace := cx.workspace(job.workspace_id) {
							job.project_id = workspace.project_id
							// The weak workspace yields a strong Project clone here,
							// immediately before the source's create_buffer await.
							cx.emit(HostRequest{ operation: 'entity.retain', subject_id: job.project_id, text: 'project' })
							job.project_captured = true
							job.buffer_request = cx.request(HostRequest{
								operation:  'project.create_buffer'
								project_id: job.project_id
								language:   job.language or { '' }
								flags:      {
									'language_present':   job.language != none
									'project_searchable': false
								}
							})
						} else {
							cx.finish_task(job.task, HostUnit{})
						}
					}
				}
			}
		}
		if cx.task_result(job.task) != none {
			log_release_project(mut job, mut cx)
			cx.actions_runtime.log_jobs.delete(id)
		} else {
			cx.actions_runtime.log_jobs[id] = job.clone()
		}
	}
	return progressed
}
