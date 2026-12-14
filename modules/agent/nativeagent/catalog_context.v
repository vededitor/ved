// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

fn (mut cx NativeContext) catalog_request(input CatalogRequest) u64 {
	mut request := input.clone()
	if request.id == 0 { request.id = cx.allocate_id() }
	id := request.id
	cx.catalog_host.requests << request.clone()
	return id
}

// Rust agent.rs:614. An already expanded or absent directory has no task.
pub fn expand_worktree_directory(worktree Worktree, path string, project_id u64, agent_id u64, mut cx NativeContext) ?u64 {
	entry := worktree.entry_for_path(path) or { return none }
	if !entry.is_dir || !entry.expansion_required { return none }
	return cx.catalog_request(CatalogRequest{ operation: .expand_worktree_directory, agent_id: agent_id, project_id: project_id, worktree_id: worktree.id, entry_id: entry.id, path: path.clone() })
}

// Rust agent.rs:637. Await the parent directories before taking the child
// snapshot, then expand each skill directory in that captured order.
pub fn expand_project_skills_directories(project Project, mut expansion SkillExpansion, agent_id u64, mut cx NativeContext) bool {
	if expansion.done { return true }
	if expansion.request_id != 0 { return false }
	if !valid_relative_path(agents_dir_name) {
		expansion.error = 'invalid agents directory path'
		expansion.done = true
		return true
	}
	if !valid_relative_path(skills_prefix) {
		expansion.done = true
		return true
	}
	for {
		worktree := project_worktree(project.clone(), expansion.worktree_id, cx) or {
			expansion.error = 'no such worktree'
			expansion.done = true
			return true
		}
		mut path := ''
		match expansion.stage {
			0 {
				path = agents_dir_name
				expansion.stage = 1
			}
			1 {
				path = skills_prefix
				expansion.stage = 2
			}
			2 {
				for entry in worktree.entries {
					if entry.is_dir && direct_child(entry.path, skills_prefix) {
						expansion.paths << entry.path.clone()
					}
				}
				expansion.stage = 3
				continue
			}
			else {
				if expansion.path_index >= expansion.paths.len {
					expansion.done = true
					return true
				}
				path = expansion.paths[expansion.path_index].clone()
				expansion.path_index++
			}
		}
		if request := expand_worktree_directory(worktree.clone(), path.clone(), project.id, agent_id, mut cx) {
			expansion.request_id = request
			return false
		}
	}
	return false
}

pub fn (mut agent NativeAgent) get_or_create_project_state(project Project, mut cx NativeContext) u64 {
	project_id := project.id
	if project_id in agent.projects { return project_id }
	context := new_project_context([]WorktreeContext{}, cx)
	agent.register_project_with_initial_context(project.clone(), context.clone(), mut cx)
	agent.request_project_refresh(project_id, mut cx)
	return project_id
}

pub fn (mut agent NativeAgent) register_project_with_initial_context(project Project, context ProjectContext, mut cx NativeContext) {
	project_id := project.id
	if project_id !in cx.catalog_host.projects {
		cx.catalog_host.projects[project_id] = project.clone()
	}
	registry_id := cx.allocate_id()
	mut registry := ContextServerRegistry{ id: registry_id, server_store_id: project.context_server_store_id }
	if supplied := cx.catalog_host.registries[project.context_server_store_id] {
		registry = supplied.clone()
	}
	mut subscriptions := ['project', 'context_server_store', 'context_server_registry']
	for operation in [CatalogOperation.subscribe_project, .subscribe_context_server_store,
		.subscribe_context_server_registry] {
		cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: operation, project_id: project_id, entry_id: registry.id })
	}
	// Trust events for any worktree invalidate this project's eligible skills.
	if cx.catalog_host.trusted_worktrees_available {
		subscriptions << 'trusted_worktrees'
		cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .subscribe_trusted_worktrees, project_id: project_id })
	}
	agent.projects[project_id] = ProjectState{ project: project.clone(), project_context: context.clone(), context_server_registry: registry.clone(), subscriptions: subscriptions.clone() }
}

pub fn (agent &NativeAgent) session_project_state(session_id string) ?ProjectState {
	if session := agent.sessions[session_id] {
		if state := agent.projects[session.project_id] { return state.clone() }
	}
	return none
}

pub fn (mut agent NativeAgent) request_project_refresh(project_id u64, mut cx NativeContext) {
	mut state := agent.projects[project_id] or { return }
	state = state.clone()
	state.needs_refresh = true
	state.refresh_generation++
	agent.projects[project_id] = state.clone()
	agent.maintain_project_context(project_id, mut cx)
}

// Rust agent.rs:1123. A refresh arriving during an await is coalesced into the
// next iteration; an older completed build is still published first.
pub fn (mut agent NativeAgent) maintain_project_context(project_id u64, mut cx NativeContext) {
	mut state := agent.projects[project_id] or { return }
	state = state.clone()
	if state.maintain_task != none || !state.needs_refresh { return }
	state.needs_refresh = false
	task_id := agent.start_project_context_build(state.project.clone(), true, mut cx)
	state.maintain_task = task_id
	agent.projects[project_id] = state.clone()
	agent.advance_project_context_build(task_id, mut cx)
}

pub fn (mut agent NativeAgent) build_project_context(project Project, mut cx NativeContext) u64 {
	id := agent.start_project_context_build(project.clone(), false, mut cx)
	agent.advance_project_context_build(id, mut cx)
	return id
}

fn (mut agent NativeAgent) start_project_context_build(project Project, maintain bool, mut cx NativeContext) u64 {
	project_snapshot := current_project(project.clone(), cx)
	id := cx.allocate_id()
	mut build := ProjectContextBuild{ id: id, project: project_snapshot.clone(), maintain: maintain }
	for worktree in project_snapshot.worktrees {
		if !worktree.visible { continue }
		build.worktree_tasks << agent.load_worktree_info_for_system_prompt(worktree.clone(), project_snapshot.clone(), mut cx)
		if !cx.catalog_host.trusted_worktrees_available || worktree.trusted {
			build.trusted_worktree_ids << worktree.id
			build.trusted_root_names << worktree.root_name.clone()
		}
	}
	agent.catalog.builds[id] = build.clone()
	return id
}

pub fn (mut agent NativeAgent) load_worktree_info_for_system_prompt(worktree Worktree, project Project, mut cx NativeContext) WorktreeRulesTask {
	mut task := WorktreeRulesTask{ worktree_id: worktree.id, context: WorktreeContext{ root_name: worktree.root_name.clone(), abs_path: worktree.abs_path.clone() } }
	if worktree.local && !worktree.scan_complete {
		task.stage = 1
		task.request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .wait_worktree_scan, project_id: project.id, worktree_id: worktree.id })
	} else {
		task.stage = 2
	}
	return task
}

pub fn (mut agent NativeAgent) load_worktree_rules_file(worktree Worktree, project Project, mut cx NativeContext) ?CatalogRequest {
	mut selected_path := ''
	for path in rules_file_rel_paths {
		if entry := worktree.entry_for_path(path) {
			if entry.is_file && !entry.is_fifo {
				selected_path = entry.path.clone()
				break
			}
		}
	}
	// A .clinerules directory is intentionally not selected: this source only
	// supports a regular rules file, even though Cline supports a directory.
	if selected_path.len == 0 { return none }
	request := CatalogRequest{ id: cx.allocate_id(), agent_id: agent.id, operation: .open_buffer, project_id: project.id, worktree_id: worktree.id, path: selected_path.clone() }
	cx.catalog_request(request.clone())
	return request
}

fn (mut agent NativeAgent) advance_project_context_build(id u64, mut cx NativeContext) {
	mut build := agent.catalog.builds[id] or { return }
	build = build.clone()
	if build.done { return }
	// Worktree rules jobs are independent, like join_all over their tasks.
	for index in 0 .. build.worktree_tasks.len {
		mut task := build.worktree_tasks[index].clone()
		if task.stage == 1 {
			agent.catalog.pending[task.request_id] = CatalogPending{ task_id: id, worktree_index: index, purpose: 'rule_scan' }
		} else if task.stage == 2 {
			if worktree := project_worktree(build.project.clone(), task.worktree_id, cx) {
				if request := agent.load_worktree_rules_file(worktree.clone(), build.project.clone(), mut cx) {
					task.stage = 3
					task.request_id = request.id
					task.selected_path = request.path.clone()
					agent.catalog.pending[request.id] = CatalogPending{ task_id: id, worktree_index: index, purpose: 'rules' }
				} else {
					task.stage = 4
				}
			} else {
				task.stage = 4
			}
		}
		build.worktree_tasks[index] = task.clone()
	}
	if !build.global_done && build.global_request_id == 0 {
		operation := if build.project.remote_global_skills {
			CatalogOperation.load_remote_global_skills
		} else {
			CatalogOperation.load_global_skills
		}
		build.global_request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: operation, project_id: build.project.id, fs_id: agent.fs_id, path: cx.catalog_host.global_skills_dir.clone(), source: SkillSource{ kind: .global } })
		agent.catalog.pending[build.global_request_id] = CatalogPending{ task_id: id, purpose: 'global_skills' }
	}
	agent.advance_project_skill_loading(mut build, mut cx)
	mut rules_done := true
	for task in build.worktree_tasks { if task.stage != 4 { rules_done = false } }
	if rules_done && build.global_done && build.project_done {
		mut worktrees := []WorktreeContext{}
		for task in build.worktree_tasks {
			// TODO from the source: display rules errors. The context retains the
			// successfully loaded worktree metadata regardless of a rules error.
			worktrees << task.context.clone()
		}
		skills, skill_errors := combine_skills(build.global_results.clone(), build.project_results.clone(), mut cx)
		mut issues := []SkillLoadingIssueData{}
		for load_error in skill_errors {
			issues << SkillLoadingIssueData.from_load_error(load_error.clone())
		}
		for skill in skills {
			for warning in skill.load_warnings {
				issues << SkillLoadingIssueData.from_load_warning(&skill, &warning)
			}
		}
		// The popup keeps every loaded skill; only the model catalog applies
		// precedence, visibility and its total description-byte budget.
		overridden := apply_skill_overrides(skills.clone())
		catalog_skills, budget_issues := select_catalog_skills(overridden.clone())
		issues << budget_issues.clone()
		context := new_project_context(worktrees.clone(), cx).with_skills(catalog_skills.clone())
		build.result = ProjectContextBuildResult{ project_context: context.clone(), skills: skills.clone(), issues: issues.clone() }
		build.done = true
	}
	agent.catalog.builds[id] = build.clone()
	if build.done && build.maintain { agent.publish_project_context_build(id, mut cx) }
}

fn (mut agent NativeAgent) advance_project_skill_loading(mut build ProjectContextBuild, mut cx NativeContext) {
	for !build.project_done {
		if build.project_request_id != 0 { return }
		if build.trusted_worktree_index >= build.trusted_worktree_ids.len {
			build.project_done = true
			return
		}
		worktree_id := build.trusted_worktree_ids[build.trusted_worktree_index]
		worktree := project_worktree(build.project.clone(), worktree_id, cx) or {
			build.project_results << SkillLoadResult{ error: SkillLoadError{ path: skills_prefix, message: 'Failed to scan project skills: no such worktree' } }
			build.trusted_worktree_index++
			build.project_stage = 0
			continue
		}
		match build.project_stage {
			0 {
				build.project_stage = 1
				if worktree.local && !worktree.scan_complete {
					build.project_request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .wait_worktree_scan, project_id: build.project.id, worktree_id: worktree_id })
					agent.catalog.pending[build.project_request_id] = CatalogPending{ task_id: build.id, purpose: 'skill_scan' }
					return
				}
			}
			1 {
				build.expansion = SkillExpansion{ worktree_id: worktree_id }
				build.project_stage = 2
			}
			2 {
				if !expand_project_skills_directories(build.project.clone(), mut build.expansion, agent.id, mut cx) {
					build.project_request_id = build.expansion.request_id
					agent.catalog.pending[build.project_request_id] = CatalogPending{ task_id: build.id, purpose: 'skill_expand' }
					return
				}
				if failure := build.expansion.error {
					build.project_results << SkillLoadResult{ error: SkillLoadError{ path: skills_prefix, message: 'Failed to scan project skills: ${failure}' } }
					build.project_stage = 0
					build.trusted_worktree_index++
					continue
				}
				latest := project_worktree(build.project.clone(), worktree_id, cx) or { worktree.clone() }
				build.skill_files = project_skill_files_from_worktree(latest.clone())
				build.skill_file_index = 0
				build.project_stage = 3
			}
			3 {
				if build.skill_file_index >= build.skill_files.len {
					build.project_stage = 0
					build.trusted_worktree_index++
					continue
				}
				file := build.skill_files[build.skill_file_index].clone()
				if file.size > max_skill_file_size {
					build.project_results << SkillLoadResult{ error: SkillLoadError{ path: file.display_path.clone(), message: 'SKILL.md file exceeds maximum size of ${max_skill_file_size / 1024}KB' } }
					build.skill_file_index++
					continue
				}
				build.project_request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .open_buffer, project_id: build.project.id, worktree_id: worktree_id, path: file.relative_path.clone() })
				agent.catalog.pending[build.project_request_id] = CatalogPending{ task_id: build.id, purpose: 'skill_buffer' }
				return
			}
			4 {
				file := build.skill_files[build.skill_file_index].clone()
				source := SkillSource{ kind: .project_local, worktree_id: worktree_id, worktree_root_name: build.trusted_root_names[build.trusted_worktree_index].clone() }
				build.project_request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .parse_skill_frontmatter, project_id: build.project.id, worktree_id: worktree_id, path: file.display_path.clone(), content: build.current_content.clone(), source: source.clone() })
				agent.catalog.pending[build.project_request_id] = CatalogPending{ task_id: build.id, purpose: 'skill_parse' }
				return
			}
			else { return }
		}
	}
}

pub fn (mut agent NativeAgent) take_project_context_build(id u64) ?ProjectContextBuildResult {
	build := agent.catalog.builds[id] or { return none }
	if result := build.result {
		agent.catalog.builds.delete(id)
		return result.clone()
	}
	return none
}

fn (mut agent NativeAgent) publish_project_context_build(id u64, mut cx NativeContext) {
	build := agent.catalog.builds[id] or { return }
	result := build.result or { return }
	project_id := build.project.id
	mut issues := []SkillLoadingIssue{}
	for issue in result.issues {
		issues << SkillLoadingIssue{ project_id: project_id, path: issue.path.clone(), message: issue.message.clone(), kind: issue.kind }
	}
	mut issues_changed := true
	if mut state := agent.projects[project_id] {
		state = state.clone()
		issues_changed = state.skill_loading_issues != issues
		state.skills = result.skills.clone()
		state.skill_loading_issues = issues.clone()
		if state.project_context != result.project_context {
			state.project_context = result.project_context.clone()
			cx.catalog_host.context_notifications << project_id
			cx.notify(project_id)
		}
		state.maintain_task = none
		agent.projects[project_id] = state.clone()
	}
	// An empty replacement clears previously displayed issues; an unchanged
	// replacement does not redisplay issues the user already dismissed.
	if issues_changed {
		cx.catalog_host.issues_updated << SkillLoadingIssuesUpdated{ project_id: project_id, issues: issues.clone() }
		cx.emit(NativeEvent{ kind: 'skill_loading_issues_updated', agent_id: agent.id, project_id: project_id, skill_issues: issues.clone() })
	}
	agent.update_available_commands_for_project(project_id, mut cx)
	agent.publish_skill_index(mut cx)
	agent.catalog.builds.delete(id)
	agent.maintain_project_context(project_id, mut cx)
}
