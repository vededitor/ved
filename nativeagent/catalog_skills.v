// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

// Rust agent.rs:4196. Strings in V report their UTF-8 byte length, matching
// Rust str::len rather than a count of Unicode characters.
pub fn select_catalog_skills(skills []Skill) ([]SkillSummary, []SkillLoadingIssueData) {
	mut kept := []SkillSummary{}
	mut issues := []SkillLoadingIssueData{}
	mut dropped := []int{}
	mut total_size := 0
	mut budget_exceeded := false
	for index, skill in skills {
		if skill.disable_model_invocation { continue }
		entry_size := u64(skill.name.len) + u64(skill.description.len)
		if !budget_exceeded && entry_size <= u64(max_skill_descriptions_size - total_size) {
			total_size += int(entry_size)
			kept << SkillSummary{ name: skill.name.clone(), description: skill.description.clone(), location: skill.skill_file_path.clone() }
		} else {
			// Once any model-invocable skill overflows the budget, stop packing
			// entirely so the cutoff follows source order even if later entries fit.
			budget_exceeded = true
			dropped << index
		}
	}
	if dropped.len > 0 {
		first := skills[dropped[0]].clone()
		budget_kb := max_skill_descriptions_size / 1024
		mut message := ''
		if dropped.len == 1 {
			entry_kb := (f64(first.name.len) + f64(first.description.len)) / 1024.0
			message = "Skill '${first.name}' (${entry_kb:.1f}KB description) was dropped from the catalog because the previous skills already used the entire ${budget_kb}KB description budget."
		} else {
			message = '${dropped.len} skills were dropped from the catalog because they exceeded the ${budget_kb}KB description budget:'
			for index in dropped {
				skill := skills[index].clone()
				entry_kb := (f64(skill.name.len) + f64(skill.description.len)) / 1024.0
				message += '\n- ${skill.name} (${entry_kb:.1f}KB description)'
			}
		}
		issues << SkillLoadingIssueData.catalog_budget_exceeded(first.skill_file_path.clone(), message.clone())
	}
	return kept, issues
}

// Rust agent.rs:4274. Capture identities, and resolve the live catalog when
// invoked. This preserves the weak-agent and late-binding closure semantics.
pub fn skills_resolver_for_project(agent_id u64, project_id u64) SkillsResolver {
	return SkillsResolver{ agent_id: agent_id, project_id: project_id }
}

pub fn (resolver &SkillsResolver) resolve(cx &NativeContext) []Skill {
	agent := agent_handle(cx, resolver.agent_id) or { return []Skill{} }
	if state := agent.projects[resolver.project_id] {
		return apply_skill_overrides(state.skills.clone())
	}
	return []Skill{}
}

// Rust agent.rs:4370. The complete list remains available to slash completion;
// override projection is applied only at model-facing boundaries.
pub fn combine_skills(global []SkillLoadResult, project []SkillLoadResult, mut cx NativeContext) ([]Skill, []SkillLoadError) {
	mut skills := cx.catalog_host.built_in_skills.clone()
	mut errors := []SkillLoadError{}
	mut results := global.clone()
	results << project.clone()
	for result in results {
		if skill := result.skill {
			skills << skill.clone()
		} else if load_error := result.error {
			errors << load_error.clone()
		}
	}
	log_skill_conflicts(skills.clone(), mut cx)
	return skills, errors
}

pub fn log_skill_conflicts(skills []Skill, mut cx NativeContext) {
	mut by_name := map[string]int{}
	for index, skill in skills {
		if previous_index := by_name[skill.name] {
			existing := skills[previous_index].clone()
			if skill.source.precedence() > existing.source.precedence() {
				cx.catalog_host.warnings << "Skill '${skill.name}' at '${skill.skill_file_path}' overrides skill at '${existing.skill_file_path}' for the model; both appear in the slash-command popup with their source"
				by_name[skill.name] = index
			} else {
				cx.catalog_host.warnings << "Skill '${skill.name}' at '${skill.skill_file_path}' conflicts with skill at '${existing.skill_file_path}'; the model will see the first one, but both appear in the slash-command popup with their source"
			}
		} else {
			by_name[skill.name] = index
		}
	}
}

pub fn apply_skill_overrides(skills []Skill) []Skill {
	mut result := []Skill{}
	mut indices := map[string]int{}
	for skill in skills {
		if index := indices[skill.name] {
			if skill.source.precedence() > result[index].source.precedence() {
				result[index] = skill.clone()
			}
		} else {
			indices[skill.name] = result.len
			result << skill.clone()
		}
	}
	return result
}

fn valid_relative_path(path string) bool {
	if path.len == 0 || path.starts_with('/') || path.contains('\\') { return false }
	for component in path.split('/') { if component == '..' || component == '' { return false } }
	return true
}

fn relative_path_has_prefix(path string, prefix string) bool {
	return path == prefix || path.starts_with(prefix + '/')
}

fn direct_child(path string, parent string) bool {
	if !path.starts_with(parent + '/') { return false }
	return !path[parent.len + 1..].contains('/')
}

fn (worktree &Worktree) entry_for_path(path string) ?WorktreeEntry {
	for entry in worktree.entries { if entry.path == path { return entry.clone() } }
	return none
}

fn (worktree &Worktree) absolutize(path string) string {
	separator := if worktree.path_style == 'windows' { '\\' } else { '/' }
	return worktree.abs_path.trim_right('/\\') + separator + path.replace('/', separator)
}

pub fn catalog_project(project_id u64, cx &NativeContext) !Project {
	if project := cx.catalog_host.projects[project_id] { return project.clone() }
	return error('project not found')
}

pub fn get_project_paths(project_id u64, cx &NativeContext) []string {
	project := catalog_project(project_id, cx) or { return []string{} }
	mut paths := []string{}
	for worktree in project.worktrees { if worktree.visible { paths << worktree.abs_path.clone() } }
	return paths
}

fn current_project(project Project, cx &NativeContext) Project {
	if live := cx.catalog_host.projects[project.id] { return live.clone() }
	return project.clone()
}

fn project_worktree(project Project, worktree_id u64, cx &NativeContext) ?Worktree {
	live := current_project(project, cx)
	for worktree in live.worktrees { if worktree.id == worktree_id { return worktree.clone() } }
	return none
}

pub fn project_skill_files_from_worktree(worktree &Worktree) []ProjectSkillFile {
	if !valid_relative_path(skills_prefix) || !valid_relative_path(skill_file_name) {
		return []ProjectSkillFile{}
	}
	mut files := []ProjectSkillFile{}
	for entry in worktree.entries {
		if !entry.is_dir || !direct_child(entry.path, skills_prefix) { continue }
		relative_path := entry.path + '/' + skill_file_name
		file := worktree.entry_for_path(relative_path) or { continue }
		if !file.is_file || file.is_fifo { continue }
		files << ProjectSkillFile{ relative_path: relative_path.clone(), display_path: worktree.absolutize(relative_path.clone()), size: file.size }
	}
	files.sort(a.relative_path < b.relative_path)
	return files
}
