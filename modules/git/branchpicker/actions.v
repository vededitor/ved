// SPDX-License-Identifier: GPL-3.0-or-later
module branchpicker

pub fn (list &BranchList) create_branch(from_branch Text, new_branch_name string) ! {
	if list.repositories.len == 0 { return }
	core := list.host.core.get()
	name := core.api.normalize_branch_name(core.id, &new_branch_name)!
	mut repository := list.repositories[0].clone()
	defer { repository.drop() }
	mut task := start_task(&list.host, &repository, Operation{ kind: .create_branch, repository: repository.id(), branch: name, base: from_branch })!
	defer { task.drop() }
	title := 'Failed to create branch'
	task.detach(&title, true)!
	notice(&list.host, list.id, Notice{ kind: .dismiss })!
}

pub fn (list &BranchList) create_remote(remote_name string, remote_url string) ! {
	if list.repositories.len == 0 { return }
	mut repository := list.repositories[0].clone()
	defer { repository.drop() }
	mut task := start_task(&list.host, &repository, Operation{ kind: .create_remote, repository: repository.id(), branch: remote_name, url: remote_url })!
	defer { task.drop() }
	title := 'Failed to create remote'
	task.detach(&title, true)!
	notice(&list.host, list.id, Notice{ kind: .dismiss })!
}

pub fn (mut list BranchList) handle_delete() ! {
	if !list.delegate.is_select_only() { list.delete_at(list.delegate.selected, false)! }
}

pub fn (mut list BranchList) handle_force_delete() ! {
	if !list.delegate.is_select_only() { list.delete_at(list.delegate.selected, true)! }
}

pub fn (mut list BranchList) delete_at(index int, force bool) ! {
	if index < 0 || index >= list.delegate.matches.len || list.repositories.len == 0 { return }
	entry := list.delegate.matches[index].clone()
	if entry.kind != .branch {
		notice(&list.host, list.id, Notice{ kind: .log_error, message: 'Failed to delete entry: wrong entry to delete' })!
		return
	}
	if entry.branch.is_head { return }
	mut repository := list.repositories[0].clone()
	defer { repository.drop() }
	mut workspace := list.workspace.clone()
	defer { workspace.drop() }
	core := list.host.core.get()
	remote := entry.branch.is_remote()
	name := entry.branch.name()
	mut task := start_task(&list.host, &repository, Operation{ kind: .delete_branch, repository: repository.id(), branch: name.clone(), force: force, is_remote: remote })!
	defer { task.drop() }
	initial := task.wait()!
	mut failure := initial.error_text.clone()
	mut attempted_force := force
	if failure.present {
		label := if remote { 'Failed to delete remote branch' } else { 'Failed to delete branch' }
		notice(&list.host, list.id, Notice{ kind: .log_error, message: '${label}: ${failure.value}' })!
		prompt := if force {
			Text{}
		} else {
			force_delete_prompt_for_branch_delete_error(&failure.value, &name)
		}
		if prompt.present {
			answer := core.api.prompt(core.id, &prompt.value, &['Force Delete', 'Cancel']) or { return }
			if answer != 0 { return }
			mut retry := start_task(&list.host, &repository, Operation{ kind: .delete_branch, repository: repository.id(), branch: name.clone(), force: true, is_remote: remote })!
			defer { retry.drop() }
			reply := retry.wait()!
			failure = reply.error_text.clone()
			attempted_force = true
			if failure.present {
				notice(&list.host, list.id, Notice{ kind: .log_error, message: 'Failed to force delete branch: ${failure.value}' })!
			}
		}
	}
	if failure.present {
		if upgraded := workspace.upgrade() {
			mut strong := upgraded
			defer { strong.drop() }
			notice(&list.host, list.id, Notice{ kind: .error_toast, target: strong.id(), title: delete_branch_command(remote, &name, attempted_force), message: failure.value.clone() })!
		}
		return
	}
	mut remaining_matches := []Entry{}
	for candidate in list.delegate.matches {
		if candidate != entry { remaining_matches << candidate.clone() }
	}
	mut remaining_branches := []Branch{}
	for branch in list.delegate.all_branches {
		if branch.ref_name != entry.branch.ref_name { remaining_branches << branch.clone() }
	}
	list.delegate.matches = remaining_matches
	list.delegate.all_branches = remaining_branches
	if list.delegate.matches.len == 0 {
		list.delegate.selected = 0
	} else if list.delegate.selected >= list.delegate.matches.len {
		list.delegate.selected = list.delegate.matches.len - 1
	}
	list.delegate.hovered_delete_index = -1
	notice(&list.host, list.id, Notice{ kind: .notify })!
}

pub fn (mut list BranchList) confirm(secondary bool) ! {
	index := list.delegate.selected
	if index < 0 || index >= list.delegate.matches.len { return }
	entry := list.delegate.matches[index].clone()
	core := list.host.core.get()
	match entry.kind {
		.branch {
			if list.delegate.is_select_only() {
				if list.delegate.behavior.callback.len != 1 {
					return error('select behavior requires one retained callback')
				}
				core.api.select_branch(core.id, list.delegate.behavior.callback[0].id(), entry.branch.clone())!
				notice(&list.host, list.id, Notice{ kind: .dismiss })!
				return
			}
			if list.repositories.len == 0 { return }
			mut repository := list.repositories[0].clone()
			defer { repository.drop() }
			snapshot := core.api.repository_snapshot(core.id, repository.id())!
			if snapshot.active.len > 0 && snapshot.active[0].ref_name == entry.branch.ref_name {
				notice(&list.host, list.id, Notice{ kind: .dismiss })!
				return
			}
			mut task := start_task(&list.host, &repository, Operation{ kind: .change_branch, repository: repository.id(), branch: entry.branch.name() })!
			defer { task.drop() }
			title := 'Failed to change branch'
			task.detach(&title, false)!
		}
		.new_url {
			list.delegate.state = .create_remote
			list.delegate.remote_url = entry.text.clone()
			list.delegate.matches = []Entry{}
			list.delegate.selected = 0
			// Keep the modal and its focus so the user can name the remote first.
			// The native host defers this three-step continuation until after the
			// current mutable picker update; clear_query triggers update_matches("").
			notice(&list.host, list.id, Notice{ kind: .refresh_placeholder })!
			notice(&list.host, list.id, Notice{ kind: .clear_query })!
			notice(&list.host, list.id, Notice{ kind: .notify })!
			return
		}
		.new_remote_name { list.create_remote(entry.text.clone(), entry.url.clone())! }
		.new_branch {
			base := if secondary { list.delegate.default_branch.clone() } else { Text{} }
			list.create_branch(base, entry.text.clone())!
		}
	}
	// create_branch/create_remote emit once internally and confirm emits again,
	// preserving the upstream event sequence for hosts that observe each event.
	notice(&list.host, list.id, Notice{ kind: .dismiss })!
}
