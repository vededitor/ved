// SPDX-License-Identifier: GPL-3.0-or-later
module skillcreatorpage

import modules.extensions.wasmhostv080 as api

fn (page &SkillCreatorPage) resolve_save_location(mut host PageHost) SkillLocation {
	window := page.settings_window.upgrade() or { return SkillLocation{ kind: .local } }
	mut remote := []api.Handle{}
	if project := host.remote_global_project(&window) { remote << project }
	location := location_for_settings_file(&window, remote, mut host)
	drop_owned(window)
	return location
}

pub fn (mut page SkillCreatorPage) save_skill(mut host PageHost, mut worktrees WorktreeHost) {
	page.recompute_name_error(mut host)
	page.recompute_description_error(mut host)
	page.recompute_body_error(mut host)
	if !page.is_valid(mut host) || page.saving {
		host.notify()
		return
	}
	// Resolve the scope at save time so the skill is written to whichever
	// settings file is selected at the moment the user clicks Save.
	location := page.resolve_save_location(mut host)
	fields := SkillFields{ name: page.current_name(mut host), description: page.current_description(mut host), body: page.current_body(mut host), disable_model_invocation: page.disable_model_invocation }
	page.saving = true
	page.save_error = none
	host.notify()
	match location.kind {
		.local {
			page.save_jobs << host.begin_write_disk(page.fs.clone(), host.global_skills_dir(), fields.clone())
		}
		.remote_global {
			job := host.begin_remote_global(location.projects[0].clone(), fields.clone()) or {
				page.save_errors << api.failure_from(err)
				page.save_captures << SaveCapture{ fs: page.fs.clone(), location: location, fields: fields }
				host.schedule_page_poll()
				return
			}
			page.save_jobs << job
		}
		.project {
			page.worktree_tasks << write_skill_to_worktree(location.projects[0].clone(), location.worktrees[0].clone(), fields.name.clone(), fields.description.clone(), fields.body.clone(), fields.disable_model_invocation, mut worktrees)
		}
	}
	page.save_captures << SaveCapture{ fs: page.fs.clone(), location: location, fields: fields }
	host.schedule_page_poll()
}

// The native page-wake registration resumes this continuation on GPUI's UI
// thread. Pending jobs retain their captures, and replacing a task cancels it.
pub fn (mut page SkillCreatorPage) poll_pending(mut host PageHost, mut imports ImportHost, mut worktrees WorktreeHost) {
	if page.debounce_jobs.len > 0 {
		result := page.debounce_jobs[0].poll()
		if result.state != .pending {
			assert result.state == .ready
			page.debounce_jobs = []
			page.start_url_import(mut host, mut imports)
		}
	}
	if page.import_tasks.len > 0 {
		mut result := page.import_tasks[0].poll(mut imports)
		if result.state != .pending {
			page.debounce_jobs = []
			page.import_tasks = []
			if result.state == .ready {
				page.apply_imported_skill(result.take(), mut host)
			} else {
				failure := result.take_error()
				page.url_import_status = UrlImportStatus{ kind: .error, error: failure.display.clone() }
				drop_owned(failure)
				host.notify()
			}
		}
	}
	if page.saving {
		mut result := api.native_pending[ImportedSkillPath]()
		if page.save_errors.len > 0 {
			result = api.native_failed[ImportedSkillPath](page.save_errors.pop())
		} else if page.worktree_tasks.len > 0 {
			result = page.worktree_tasks[0].poll(mut worktrees)
		} else {
			assert page.save_jobs.len == 1
			result = page.save_jobs[0].poll()
		}
		if result.state == .pending { return }
		page.saving = false
		page.save_jobs = []
		page.worktree_tasks = []
		page.save_captures = []
		if result.state == .ready {
			path := result.take()
			drop_owned(path)
			// Rescan skill directories so new skills show up in Settings page right away
			if hook := host.skills_updated_hook() { host.invoke_skills_updated(hook) }
			host.emit(.saved)
		} else {
			failure := result.take_error()
			page.save_error = failure.display.clone()
			drop_owned(failure)
			host.notify()
		}
	}
}

// Native subscription bridges call the same translated event handlers.
pub fn (mut page SkillCreatorPage) handle_editor_event(kind PageEventKind, event EditorEvent, mut host PageHost) {
	match kind {
		.url { page.handle_url_input_event(event, mut host) }
		.name { page.handle_name_input_event(event, mut host) }
		.description { page.handle_description_input_event(event, mut host) }
		.body { page.handle_body_editor_event(event, mut host) }
	}
}
