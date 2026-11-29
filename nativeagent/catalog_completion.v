// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

// Dispatch through the weak entity registry so results arriving after release
// do not revive an agent or publish stale project context.
pub fn dispatch_catalog_completion(agent_id u64, completion CatalogCompletion, mut cx NativeContext) {
	mut agent := agent_handle(cx, agent_id) or { return }
	agent.complete_catalog_request(completion.clone(), mut cx)
}

pub fn (mut agent NativeAgent) complete_catalog_request(completion CatalogCompletion, mut cx NativeContext) {
	if scan := agent.catalog.global_scan_request {
		if scan == completion.request_id {
			agent.run_skills_scan(completion.directory_exists, mut cx)
			return
		}
	}
	mut request := CatalogRequest{}
	for entry in cx.catalog_host.requests {
		if entry.id == completion.request_id {
			request = entry.clone()
			break
		}
	}
	if request.agent_id != agent.id { return }
	if mut project := cx.catalog_host.projects[request.project_id] {
		project = project.clone()
		for index in 0 .. project.worktrees.len {
			if project.worktrees[index].id != request.worktree_id { continue }
			if worktree := completion.worktree {
				project.worktrees[index] = worktree.clone()
			} else if completion.error == none {
				if request.operation == .wait_worktree_scan {
					project.worktrees[index].scan_complete = true
				}
				if request.operation == .expand_worktree_directory {
					for entry_index in 0 .. project.worktrees[index].entries.len {
						if project.worktrees[index].entries[entry_index].path == request.path {
							project.worktrees[index].entries[entry_index].expansion_required = false
						}
					}
				}
			}
		}
		cx.catalog_host.projects[request.project_id] = project.clone()
	}
	pending := agent.catalog.pending[completion.request_id] or { return }
	agent.catalog.pending.delete(completion.request_id)
	if pending.owner == .body {
		agent.complete_skill_body_request(pending.clone(), completion.clone(), mut cx)
		agent.poll_execution(mut cx)
		return
	}
	mut build := agent.catalog.builds[pending.task_id] or { return }
	build = build.clone()
	if build.done { return }
	match pending.purpose {
		'rule_scan' {
			build.worktree_tasks[pending.worktree_index].stage = 2
			build.worktree_tasks[pending.worktree_index].request_id = 0
		}
		'rules' {
			mut task := build.worktree_tasks[pending.worktree_index].clone()
			if failure := completion.error {
				task.error = RulesLoadingError{ message: failure.clone() }
			} else if entry_id := completion.buffer.project_entry_id {
				start, end := whitespace_bounds(completion.buffer.text.clone())
				task.context.rules_file = RulesFileContext{ path_in_worktree: task.selected_path.clone(), text: completion.buffer.text[start..end].clone(), project_entry_id: entry_id }
			} else {
				task.error = RulesLoadingError{ message: 'buffer has no file' }
			}
			task.stage = 4
			task.request_id = 0
			build.worktree_tasks[pending.worktree_index] = task.clone()
		}
		'global_skills' {
			build.global_results = completion.skills.clone()
			if failure := completion.error {
				build.global_results << SkillLoadResult{ error: SkillLoadError{ path: cx.catalog_host.global_skills_dir.clone(), message: failure.clone() } }
			}
			build.global_done = true
		}
		'skill_scan' { build.project_request_id = 0 }
		'skill_expand' {
			build.project_request_id = 0
			build.expansion.request_id = 0
			if failure := completion.error {
				build.expansion.error = failure.clone()
				build.expansion.done = true
			}
		}
		'skill_buffer' {
			build.project_request_id = 0
			if failure := completion.error {
				file := build.skill_files[build.skill_file_index].clone()
				build.project_results << SkillLoadResult{ error: SkillLoadError{ path: file.display_path.clone(), message: 'Failed to read file: ${failure}' } }
				build.skill_file_index++
			} else {
				build.current_content = completion.buffer.text.clone()
				build.project_stage = 4
			}
		}
		'skill_parse' {
			build.project_request_id = 0
			if failure := completion.error {
				file := build.skill_files[build.skill_file_index].clone()
				build.project_results << SkillLoadResult{ error: SkillLoadError{ path: file.display_path.clone(), message: failure.clone() } }
			} else if skill := completion.skill {
				build.project_results << SkillLoadResult{ skill: skill.clone() }
			} else {
				file := build.skill_files[build.skill_file_index].clone()
				build.project_results << SkillLoadResult{ error: SkillLoadError{ path: file.display_path.clone(), message: 'Skill parser completed without a skill result' } }
			}
			build.skill_file_index++
			build.project_stage = 3
		}
		else { return }
	}
	agent.catalog.builds[pending.task_id] = build.clone()
	agent.advance_project_context_build(pending.task_id, mut cx)
}

pub fn (mut agent NativeAgent) ensure_skills_scan_started(mut cx NativeContext) {
	if agent.skills_state != .idle { return }
	agent.skills_state = .scanning
	agent.catalog.global_scan_request = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .is_global_skills_directory, fs_id: agent.fs_id, path: cx.catalog_host.global_skills_dir.clone() })
}

pub fn (mut agent NativeAgent) refresh_projects_with_local_global_skills(mut cx NativeContext) {
	mut project_ids := []u64{}
	for project_id, state in agent.projects {
		if !current_project(state.project.clone(), cx).remote_global_skills {
			project_ids << project_id
		}
	}
	for project_id in project_ids { agent.request_project_refresh(project_id, mut cx) }
}

// This is the continuation after Fs::is_dir, not an alternate discovery path.
pub fn (mut agent NativeAgent) run_skills_scan(directory_exists bool, mut cx NativeContext) {
	agent.catalog.global_scan_request = none
	if !directory_exists {
		// Directory absence returns to Idle so the next user interaction retries.
		agent.skills_state = .idle
		return
	}
	agent.catalog.global_watch_request = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .watch_global_skills_directory, fs_id: agent.fs_id, path: cx.catalog_host.global_skills_dir.clone() })
	agent.skills_state = .watching
	agent.refresh_projects_with_local_global_skills(mut cx)
}

// A watcher invokes this callback for each observed change. Returning false
// after release is handled by dispatch_catalog_watch_change's weak-ID lookup.
pub fn (mut agent NativeAgent) skills_watch_changed(mut cx NativeContext) bool {
	agent.refresh_projects_with_local_global_skills(mut cx)
	return true
}

pub fn dispatch_catalog_watch_change(agent_id u64, mut cx NativeContext) bool {
	mut agent := agent_handle(cx, agent_id) or { return false }
	return agent.skills_watch_changed(mut cx)
}

pub fn (mut agent NativeAgent) run_skills_watch(watched_root_removed bool, mut cx NativeContext) {
	_ = cx
	if watched_root_removed {
		// Recreated roots are rediscovered by the next user-triggered scan.
		agent.skills_state = .idle
		agent.catalog.global_watch_request = none
	}
}
