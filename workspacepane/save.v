// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

const conflict_message = 'This file has changed on disk since you started editing it. Do you want to overwrite it?'
const deleted_message = 'This file has been deleted on disk since you started editing it. Do you want to recreate it?'

pub enum SavePhase {
	initialize
	deleted_prompt
	conflict_prompt
	dirty_prompt
	reload_skip
	reload_discard
	reload_dont_save
	saving
	deleted_saving
	new_path
	new_worktree
	save_as
	save_as_format
}

pub struct SaveJob implements IClone {
pub mut:
	task          Task
	project       Project
	pane          StrongHandle
	item          Item
	intent        SaveIntent
	window_id     u64
	phase         SavePhase
	request_id    u64
	item_index    int
	can_save      bool
	can_save_as   bool
	is_singleton  bool
	should_format bool
	force_format  bool
	new_path      ?ProjectPath
}

pub fn save_item(project &Project, pane &StrongHandle, item &Item, intent SaveIntent, window &Window, mut cx Context) Task {
	task := cx.new_task()
	cx.save_jobs[task.id] = SaveJob{ task: task, project: project.clone(), pane: pane.clone(), item: item.clone(), intent: intent, window_id: window.id }
	return task
}

fn (mut cx Context) finish_save(job &SaveJob, success bool) {
	cx.finish(job.task, success)
	cx.save_jobs.delete(job.task.id)
}

fn (mut cx Context) fail_save(job &SaveJob, message string) {
	cx.fail(job.task, message)
	cx.save_jobs.delete(job.task.id)
}

fn (mut job SaveJob) native(operation NativeOperation, phase SavePhase, mut cx Context) {
	job.request_id = cx.request(NativeRequest{
		operation:    operation
		retained:     [job.project.handle.clone(), job.pane.clone(), job.item.handle.clone()]
		item:         job.item.clone()
		project_id:   job.project.id
		pane_id:      job.pane.id
		window_id:    job.window_id
		project_path: job.new_path
		save_options: SaveOptions{ format: job.should_format, force_format: job.force_format, autosave: false }
	})
	job.phase = phase
}

fn (mut job SaveJob) prompt(message string, choices []string, phase SavePhase, mut pane Pane, mut window Window, mut cx Context) {
	pane.activate_item(job.item_index, true, true, mut window, mut cx)
	job.request_id = cx.request(NativeRequest{ operation: .prompt, pane_id: pane.id, window_id: job.window_id, message: message.clone(), choices: choices.clone() })
	job.phase = phase
}

fn (mut cx Context) emit_saved(job &SaveJob) {
	if job.pane.id !in cx.panes {
		cx.fail_save(job, 'Pane was released')
		return
	}
	cx.emit(job.pane.id, Event{ kind: .user_saved_item, weak_item: WeakHandle{ id: job.item.id }, save_intent: job.intent })
	cx.finish_save(job, true)
}

fn (mut job SaveJob) save_dirty(mut pane Pane, mut window Window, mut cx Context) ! {
	if job.can_save {
		pane.unpreview_item_if_preview(job.item.id, mut cx)
		job.native(.item_save, .saving, mut cx)
	} else if job.can_save_as && job.is_singleton {
		workspace := cx.workspace(pane.workspace.id) or { return error('Workspace was released') }
		project := cx.project(workspace.project_id) or { return error('Workspace project was released') }
		pane.activate_item(job.item_index, true, true, mut window, mut cx)
		mut lister_leases := [project.handle.clone()]
		if project.is_local { lister_leases << project.fs.clone() }
		job.request_id = cx.request(NativeRequest{
			operation:    .prompt_new_path
			retained:     lister_leases.clone()
			workspace_id: workspace.id
			project_id:   project.id
			pane_id:      pane.id
			window_id:    job.window_id
			path:         job.item.suggested_filename.clone()
			local_lister: project.is_local
		})
		job.phase = .new_path
	} else {
		cx.emit_saved(job)
	}
}

pub fn (mut cx Context) advance_saves(mut window Window) bool {
	mut progressed := false
	for id in cx.save_jobs.keys() {
		mut job := (cx.save_jobs[id] or { continue }).clone()
		if job.window_id != window.id { continue }
		// The async window context is checked at each source update phase. Native
		// futures already in flight finish independently of the weak window.
		if job.phase == .initialize {
			progressed = true
			if !window.alive {
				cx.fail_save(job, 'Window was released')
				continue
			}
			mut pane := cx.pane(job.pane.id) or {
				cx.fail_save(job, 'Pane was released')
				continue
			}
			job.item = cx.upgrade_item(WeakHandle{ id: job.item.id }) or { job.item.clone() }
			if job.intent == .skip {
				if job.item.can_save && job.item.buffer_kind == .singleton {
					job.native(.item_reload, .reload_skip, mut cx)
				} else {
					cx.finish_save(job, true)
					continue
				}
				cx.save_jobs[id] = job.clone()
				continue
			}
			job.item_index = pane.index_for_item(job.item) or {
				cx.finish_save(job, true)
				continue
			}
			explicit_save := job.intent in [.save, .format_and_save, .save_without_format]
			if explicit_save && job.item.capability != .read_write {
				cx.finish_save(job, true)
				continue
			}
			mut has_conflict := job.item.conflict
			mut dirty := job.item.dirty
			job.can_save = job.item.can_save
			job.can_save_as = job.item.can_save_as
			job.is_singleton = job.item.buffer_kind == .singleton
			// Explicit saves ignore the dirty flag; Overwrite only disables conflict.
			if explicit_save { dirty = true }
			if job.intent == .save_as {
				dirty = true
				has_conflict = false
				job.can_save = false
			}
			if job.intent == .overwrite { has_conflict = false }
			job.should_format = job.intent != .save_without_format
			job.force_format = job.intent == .format_and_save
			if has_conflict && job.can_save {
				if job.item.has_deleted_file && job.is_singleton {
					job.prompt(deleted_message, ['Save', 'Close', 'Cancel'], .deleted_prompt, mut pane, mut window, mut cx)
				} else {
					job.prompt(conflict_message, ['Overwrite', 'Discard Edits', 'Cancel'], .conflict_prompt, mut pane, mut window, mut cx)
				}
			} else if dirty && (job.can_save || job.can_save_as) {
				will_autosave := job.item.can_autosave && job.item.autosave != .off
				if job.intent == .close && !will_autosave {
					if job.item.id in pane.save_modals_spawned {
						cx.finish_save(job, false)
						continue
					}
					pane.save_modals_spawned << job.item.id
					job.prompt(dirty_message_for(job.item.project_path, job.project.path_style), [
						'Save',
						"Don't Save",
						'Cancel',
					], .dirty_prompt, mut pane, mut window, mut cx)
				} else {
					job.save_dirty(mut pane, mut window, mut cx) or {
						cx.fail_save(job, err.msg())
						continue
					}
				}
			} else {
				cx.emit_saved(job)
				continue
			}
			cx.install_pane(pane)
			if id in cx.save_jobs { cx.save_jobs[id] = job.clone() }
			continue
		}
		reply := cx.take_reply(job.request_id) or { continue }
		progressed = true
		match job.phase {
			.initialize {}
			.reload_skip, .reload_dont_save {
				// These two reloads discard edits best-effort; their errors are logged.
				require_reply_unit(reply) or { cx.log_error(err.msg()) }
				cx.finish_save(job, true)
				continue
			}
			.deleted_prompt {
				answer := reply_choice(reply) or {
					cx.finish_save(job, false)
					continue
				}
				if answer == 0 {
					if !window.alive || job.pane.id !in cx.panes {
						cx.fail_save(job, 'Pane or window was released')
						continue
					}
					job.native(.item_save, .deleted_saving, mut cx)
				} else if answer == 1 {
					if !window.alive {
						cx.fail_save(job, 'Window was released')
						continue
					}
					mut pane := cx.pane(job.pane.id) or {
						cx.fail_save(job, 'Pane was released')
						continue
					}
					pane.remove_item(job.item.id, false, true, mut window, mut cx)
					cx.install_pane(pane)
					cx.finish_save(job, true)
					continue
				} else {
					cx.finish_save(job, false)
					continue
				}
			}
			.conflict_prompt {
				answer := reply_choice(reply) or {
					cx.finish_save(job, false)
					continue
				}
				if answer !in [0, 1] {
					cx.finish_save(job, false)
					continue
				}
				if !window.alive || job.pane.id !in cx.panes {
					cx.fail_save(job, 'Pane or window was released')
					continue
				}
				if answer == 0 {
					job.native(.item_save, .saving, mut cx)
				} else {
					job.native(.item_reload, .reload_discard, mut cx)
				}
			}
			.dirty_prompt {
				// Remove the modal guard for every answer, including cancellation and
				// failed prompt futures, before inspecting the answer.
				if mut pane := cx.pane(job.pane.id) {
					if job.item.id !in pane.save_modals_spawned {
						cx.debug_panic('save modal was not present in spawned modals after awaiting for its answer')
					}
					pane.save_modals_spawned = pane.save_modals_spawned.filter(it != job.item.id)
					cx.install_pane(pane)
				}
				answer := reply_choice(reply) or {
					cx.finish_save(job, false)
					continue
				}
				if answer == 1 {
					if !window.alive {
						cx.log_error('Window was released')
					} else if mut pane := cx.pane(job.pane.id) {
						current := cx.upgrade_item(WeakHandle{ id: job.item.id }) or { job.item.clone() }
						if pane.is_tab_pinned(job.item_index) && !current.can_save {
							pane.pinned_tab_count--
						}
						cx.install_pane(pane)
					} else {
						cx.log_error('Pane was released')
					}
					if job.can_save && job.is_singleton {
						if !window.alive || job.pane.id !in cx.panes {
							cx.fail_save(job, 'Pane or window was released')
							continue
						}
						job.native(.item_reload, .reload_dont_save, mut cx)
					} else {
						cx.finish_save(job, true)
						continue
					}
				} else if answer == 0 {
					if !window.alive {
						cx.fail_save(job, 'Window was released')
						continue
					}
					mut pane := cx.pane(job.pane.id) or {
						cx.fail_save(job, 'Pane was released')
						continue
					}
					job.save_dirty(mut pane, mut window, mut cx) or {
						cx.fail_save(job, err.msg())
						continue
					}
					cx.install_pane(pane)
				} else {
					cx.finish_save(job, false)
					continue
				}
			}
			.saving, .reload_discard {
				// Conflict's Discard Edits reload propagates errors, unlike Skip.
				require_reply_unit(reply) or {
					cx.fail_save(job, err.msg())
					continue
				}
				cx.emit_saved(job)
				continue
			}
			.deleted_saving {
				require_reply_unit(reply) or {
					cx.fail_save(job, err.msg())
					continue
				}
				cx.finish_save(job, true)
				continue
			}
			.new_path {
				if !reply.ok {
					cx.finish_save(job, false)
					continue
				}
				if reply.value !is NativePaths {
					cx.fail_save(job, 'Path prompt returned an incompatible result')
					continue
				}
				paths := (reply.value as NativePaths).paths or {
					cx.finish_save(job, false)
					continue
				}
				if paths.len == 0 {
					cx.finish_save(job, false)
					continue
				}
				pane := cx.pane(job.pane.id) or {
					cx.fail_save(job, 'Pane was released')
					continue
				}
				project := cx.project(pane.project.id) or {
					cx.finish_save(job, false)
					continue
				}
				job.request_id = cx.request(NativeRequest{ operation: .find_or_create_worktree, worktree_visible: true, project_id: project.id, path: paths[0].clone(), retained: [project.handle.clone()] })
				job.phase = .new_worktree
			}
			.new_worktree {
				if !reply.ok {
					cx.fail_save(job, reply.error)
					continue
				}
				if reply.value !is NativeWorktree {
					cx.fail_save(job, 'Worktree creation returned an incompatible result')
					continue
				}
				if !window.alive {
					cx.fail_save(job, 'Window was released')
					continue
				}
				mut pane := cx.pane(job.pane.id) or {
					cx.fail_save(job, 'Pane was released')
					continue
				}
				new_path := ProjectPath{ worktree_id: (reply.value as NativeWorktree).worktree.id, path: (reply.value as NativeWorktree).relative_path.clone() }
				if existing := pane.item_for_path(new_path) {
					pane.remove_item(existing.id, false, false, mut window, mut cx)
				}
				job.new_path = new_path.clone()
				job.native(.item_save_as, .save_as, mut cx)
				cx.install_pane(pane)
			}
			.save_as {
				require_reply_unit(reply) or {
					cx.fail_save(job, err.msg())
					continue
				}
				if job.should_format {
					if !window.alive {
						cx.fail_save(job, 'Window was released')
						continue
					}
					mut pane := cx.pane(job.pane.id) or {
						cx.fail_save(job, 'Pane was released')
						continue
					}
					pane.unpreview_item_if_preview(job.item.id, mut cx)
					job.native(.item_save, .save_as_format, mut cx)
					cx.install_pane(pane)
				} else {
					cx.finish_save(job, true)
					continue
				}
			}
			.save_as_format {
				require_reply_unit(reply) or {
					cx.fail_save(job, err.msg())
					continue
				}
				// SaveAs deliberately returns before the final UserSavedItem emission.
				cx.finish_save(job, true)
				continue
			}
		}
		if id in cx.save_jobs { cx.save_jobs[id] = job.clone() }
	}
	return progressed
}

pub fn autosave_item(item &Item, project &Project, window &Window, mut cx Context) Task {
	if !item.can_autosave { return cx.ready(true) }
	task := cx.new_task()
	request := cx.request(NativeRequest{
		operation:    .item_save
		retained:     [
			item.handle.clone(),
			project.handle.clone(),
		]
		item:         item.clone()
		project_id:   project.id
		window_id:    window.id
		save_options: SaveOptions{ format: item.autosave != .after_delay, force_format: false, autosave: true }
	})
	cx.autosave_requests[request] = task
	return task
}

// The external MarkdownInlineCode helper is represented here by its formatting
// contract: whitespace normalization, sufficient backticks, and edge padding.
fn inline_code(input string) string {
	mut normalized := []rune{}
	mut all_space := true
	for ch in input.runes() {
		if ch in [` `, `\t`, `\n`, `\r`, `\v`, `\f`, rune(0x85), rune(0xa0), rune(0x1680),
			rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a) {
			normalized << ` `
		} else {
			normalized << ch
			all_space = false
		}
	}
	text := normalized.clone().string()
	if all_space { return '`' + text + '`' }
	mut run := 0
	mut longest := 0
	for ch in normalized {
		if ch == `\`` {
			run++
			longest = int_max(longest, run)
		} else {
			run = 0
		}
	}
	backticks := '`'.repeat(longest + 1)
	pad := if text.starts_with('`') || text.ends_with('`') || (text.starts_with(' ') && text.ends_with(' ')) {
		' '
	} else {
		''
	}
	return backticks + pad + text + pad + backticks
}

pub fn dirty_message_for(buffer_path ?ProjectPath, style PathStyle) string {
	if path := buffer_path {
		display := display_path(path.path, style)
		if display.len > 0 {
			runes := display.runes()
			truncated := if runes.len > 80 {
				'…' + runes[runes.len - 80..].string()
			} else {
				display.clone()
			}
			return inline_code(truncated) + ' contains unsaved edits. Do you want to save it?'
		}
	}
	return 'This buffer contains unsaved edits. Do you want to save it?'
}
