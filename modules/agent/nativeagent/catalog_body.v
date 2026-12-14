// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub fn skill_body_resolver_for_project(project Project, fs_id u64) SkillBodyResolver {
	return SkillBodyResolver{ project: project.clone(), project_id: project.id, fs_id: fs_id }
}

pub fn (resolver &SkillBodyResolver) start(skill Skill, mut agent NativeAgent, mut cx NativeContext) u64 {
	id := cx.allocate_id()
	mut task := SkillBodyTask{ id: id, project: resolver.project.clone(), project_id: resolver.project_id, fs_id: resolver.fs_id, skill: skill.clone() }
	if skill.source.kind == .project_local {
		task.expansion = SkillExpansion{ worktree_id: skill.source.worktree_id }
	} else if skill.source.kind == .global && current_project(resolver.project.clone(), cx).remote_global_skills {
		task.stage = 4
	} else {
		task.stage = 6
	}
	agent.catalog.bodies[id] = task.clone()
	agent.advance_skill_body(id, mut cx)
	return id
}

fn worktree_relative_skill_path(worktree Worktree, skill_path string) !string {
	mut root := worktree.abs_path.clone()
	mut path := skill_path.clone()
	if worktree.path_style == 'windows' {
		root = root.replace('\\', '/')
		path = path.replace('\\', '/')
	}
	root = root.trim_right('/')
	if path.len <= root.len || path[root.len] != `/` {
		return error('skill file is not inside its worktree')
	}
	mut matches := path[..root.len] == root
	// PathStyle normal components compare exactly. Windows normalizes the
	// drive letter in its parsed prefix, not the case of every path component.
	if worktree.path_style == 'windows' && root.len >= 2 && root[1] == `:`
		&& path.len >= 2 && path[1] == `:` {
		matches = path[..1].to_upper() == root[..1].to_upper()
			&& path[1..root.len] == root[1..]
	}
	if !matches { return error('skill file is not inside its worktree') }
	relative := path[root.len + 1..].clone()
	// RelPath::new normalizes separators, dot components and in-root parents;
	// only a parent that escapes the resulting relative path is an error.
	mut components := []string{}
	for component in relative.split('/') {
		if component.len == 0 || component == '.' { continue }
		if component == '..' {
			if components.len == 0 { return error('skill file is not inside its worktree') }
			components.delete_last()
		} else {
			components << component.clone()
		}
	}
	return components.join('/')
}

fn (mut agent NativeAgent) advance_skill_body(id u64, mut cx NativeContext) {
	mut task := agent.catalog.bodies[id] or { return }
	task = task.clone()
	if task.done || task.request_id != 0 { return }
	if task.stage == 0 {
		if project_worktree(task.project.clone(), task.skill.source.worktree_id, cx) == none {
			task.error = 'no such worktree'
			task.done = true
		} else if !expand_project_skills_directories(task.project.clone(), mut task.expansion, agent.id, mut cx) {
			task.request_id = task.expansion.request_id
			agent.catalog.pending[task.request_id] = CatalogPending{ owner: .body, task_id: id, purpose: 'body_expand' }
		} else if failure := task.expansion.error {
			task.error = failure.clone()
			task.done = true
		} else {
			task.stage = 1
		}
	}
	if task.stage == 1 && !task.done {
		worktree := project_worktree(task.project.clone(), task.skill.source.worktree_id, cx) or { Worktree{} }
		path := worktree_relative_skill_path(worktree.clone(), task.skill.skill_file_path.clone()) or {
			task.error = err.msg()
			task.done = true
			agent.catalog.bodies[id] = task.clone()
			return
		}
		task.request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .open_buffer, project_id: task.project_id, worktree_id: worktree.id, path: path.clone() })
		agent.catalog.pending[task.request_id] = CatalogPending{ owner: .body, task_id: id, purpose: 'body_buffer' }
		task.stage = 2
	} else if task.stage == 4 {
		task.request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .load_remote_skill_file, project_id: task.project_id, path: task.skill.skill_file_path.clone() })
		agent.catalog.pending[task.request_id] = CatalogPending{ owner: .body, task_id: id, purpose: 'body_remote' }
		task.stage = 5
	} else if task.stage == 6 {
		task.request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .read_local_skill_body, fs_id: task.fs_id, path: task.skill.skill_file_path.clone() })
		agent.catalog.pending[task.request_id] = CatalogPending{ owner: .body, task_id: id, purpose: 'body_read' }
		task.stage = 7
	}
	agent.catalog.bodies[id] = task.clone()
}

fn (mut agent NativeAgent) complete_skill_body_request(pending CatalogPending, completion CatalogCompletion, mut cx NativeContext) {
	mut task := agent.catalog.bodies[pending.task_id] or { return }
	task = task.clone()
	if task.done { return }
	task.request_id = 0
	if failure := completion.error {
		task.error = failure.clone()
		task.done = true
	} else {
		match pending.purpose {
			'body_expand' { task.expansion.request_id = 0 }
			'body_buffer', 'body_remote' {
				if pending.purpose == 'body_buffer' && cx.catalog_host.trusted_worktrees_available {
					// A retry can retain a skill after its worktree leaves the catalog.
					// Recheck current trust after the buffer await, before reading it.
					worktree := project_worktree(task.project.clone(), task.skill.source.worktree_id, cx) or { Worktree{ trusted: false } }
					if !worktree.trusted {
						task.error = 'Cannot load a skill from a restricted worktree'
						task.done = true
					}
				}
				if !task.done {
					content := if pending.purpose == 'body_buffer' {
						completion.buffer.text.clone()
					} else {
						completion.text.clone()
					}
					task.request_id = cx.catalog_request(CatalogRequest{ agent_id: agent.id, operation: .parse_skill_body, project_id: task.project_id, path: task.skill.skill_file_path.clone(), content: content.clone() })
					agent.catalog.pending[task.request_id] = CatalogPending{ owner: .body, task_id: task.id, purpose: 'body_parse' }
				}
			}
			'body_read', 'body_parse' {
				task.result = completion.text.clone()
				task.done = true
			}
			else {}
		}
	}
	agent.catalog.bodies[pending.task_id] = task.clone()
	if !task.done && task.request_id == 0 { agent.advance_skill_body(task.id, mut cx) }
}

pub fn (mut agent NativeAgent) take_skill_body(id u64) ?SkillBodyTask {
	task := agent.catalog.bodies[id] or { return none }
	if !task.done { return none }
	agent.catalog.bodies.delete(id)
	return task.clone()
}
