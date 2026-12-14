// SPDX-License-Identifier: GPL-3.0-or-later
module titlebar

import sync.arc

// Returns the worktree to display in the title bar.
// - Prefer the worktree owning the project's active repository
// - Fall back to the first visible worktree
pub fn (bar &TitleBar) effective_active_worktree(host &Host) ?arc.Arc[titlebar.Resource] {
	project := host.project_snapshot(bar.project.get())
	defer { drop_owned(project) }
	index := preferred_worktree_index(&project, host)
	if index >= 0 { return project.worktrees[index].entity.clone() }
	return none
}

fn preferred_worktree_index(project &ProjectSnapshot, host &Host) int {
	if project.active_repository.len > 0 {
		repo_path := &project.active_repository[0].work_directory_abs_path
		for index in 0 .. project.worktrees.len {
			worktree := &project.worktrees[index]
			if worktree.abs_path == *repo_path || host.native_starts_with(&worktree.abs_path, repo_path) {
				return index
			}
		}
	}
	return if project.worktrees.len > 0 { 0 } else { -1 }
}

pub fn (bar &TitleBar) get_repository_for_worktree(worktree &Resource, style PathStyle, host &Host) ?arc.Arc[titlebar.Resource] {
	project := host.project_snapshot(bar.project.get())
	defer { drop_owned(project) }
	tree := host.worktree_snapshot(worktree)
	defer { drop_owned(tree) }
	mut best := -1
	for index in 0 .. project.repositories.len {
		repo := &project.repositories[index]
		if tree.abs_path == repo.work_directory_abs_path || host.path_starts_with(&tree.abs_path, &repo.work_directory_abs_path, style) {
			if best < 0 || repo.path_os_len >= project.repositories[best].path_os_len {
				best = index
			}
		}
	}
	if best >= 0 { return project.repositories[best].entity.clone() }
	return none
}

pub fn (bar &TitleBar) visible_worktrees_in_repository(repository &Repository, style PathStyle, host &Host) int {
	project := host.project_snapshot(bar.project.get())
	defer { drop_owned(project) }
	mut count := 0
	for index in 0 .. project.worktrees.len {
		tree := &project.worktrees[index]
		if tree.abs_path == repository.work_directory_abs_path || host.path_starts_with(&tree.abs_path, &repository.work_directory_abs_path, style) {
			count++
		}
	}
	return count
}

pub fn delta_checkout_identity['a](paths &'a WorktreePaths, folder_path &string, style PathStyle, host &Host) ?DeltaIdentity['a] {
	clone := host.delta_clone(paths, folder_path) or { return none }
	defer { drop_owned(clone) }
	name := host.delta_short_name(&clone, folder_path, style)
	if !name.present { return none }
	for index in 0 .. paths.ordered_pairs.len {
		if paths.ordered_pairs[index].folder_path == *folder_path {
			return DeltaIdentity{ source_path: &paths.ordered_pairs[index].source_path, worktree_name: name.text }
		}
	}
	return none
}

pub fn (bar &TitleBar) project_identity(host &Host) ProjectIdentity {
	mut name := OptionalText{}
	mut linked := OptionalText{}
	mut repositories := []arc.Arc[titlebar.Resource]{}
	if worktree := bar.effective_active_worktree(host) {
		defer { drop_owned(worktree) }
		tree := host.worktree_snapshot(worktree.get())
		defer { drop_owned(tree) }
		style := tree.path_style
		name = host.path_file_name(&tree.root_name, style)
		if repository := bar.get_repository_for_worktree(worktree.get(), style, host) {
			defer { drop_owned(repository) }
			repositories << repository.clone()
			repo := host.repository_snapshot(repository.get())
			defer { drop_owned(repo) }
			project := host.project_snapshot(bar.project.get())
			defer { drop_owned(project) }
			mut identity := ''
			if delta := delta_checkout_identity(&project.worktree_paths, &tree.abs_path, style, host) {
				identity = delta.source_path.clone()
				linked = some_text(delta.worktree_name)
			} else {
				identity = host.repo_identity_path(&repo.common_dir_abs_path, style)
			}
			if !linked.present { linked = host.linked_short_name(&repo, style) }
			if !linked.present && repo.linked { linked = name.clone() }
			ext := host.path_extension(&identity, style)
			display := if ext.present && ext.text == 'git' {
				host.path_file_stem(&identity, style)
			} else {
				host.path_file_name(&identity, style)
			}
			if display.present {
				mut result := display.text.clone()
				if bar.visible_worktrees_in_repository(&repo, style, host) == 1 {
					relative := host.path_strip_prefix(&tree.abs_path, &repo.work_directory_abs_path, style)
					if relative.present && relative.text.len > 0 {
						result = '${display.text}${host.path_separator(style)}${relative.text}'
					}
				}
				name = some_text(result)
			}
		}
	}
	return ProjectIdentity{ name: name, linked_worktree_name: linked, repository: repositories }
}

pub fn branch_status_icon(status RepositoryStatus) IconInfo {
	if status.conflict > 0 { return IconInfo{ icon: .warning, color: .vc_conflict } }
	if status.index_modified + status.worktree_modified > 0 {
		return IconInfo{ icon: .square_dot, color: .vc_modified }
	}
	if status.index_added + status.worktree_added > 0 || status.untracked > 0 {
		return IconInfo{ icon: .square_plus, color: .vc_added }
	}
	if status.index_deleted + status.worktree_deleted > 0 {
		return IconInfo{ icon: .square_minus, color: .vc_deleted }
	}
	return IconInfo{ icon: .git_branch, color: .muted }
}
