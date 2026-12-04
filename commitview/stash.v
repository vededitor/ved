module commitview

import sync.arc

pub fn stash_matches_index(sha &string, stash_index int, repo &Repository) bool {
	return stash_index >= 0 && stash_index < repo.stash_entries.len && repo.stash_entries[stash_index].oid == *sha
}

pub fn apply_stash(mut runtime Runtime) { stash_action(.apply, mut runtime) }

pub fn pop_stash(mut runtime Runtime) { stash_action(.pop, mut runtime) }

pub fn remove_stash(mut runtime Runtime) { stash_action(.drop, mut runtime) }

fn stash_action_label(kind StashAction) string {
	return match kind {
		.apply { 'Apply' }
		.pop { 'Pop' }
		.drop { 'Drop' }
	}
}

pub fn prepare_stash_action(kind StashAction, runtime &Runtime) ?PendingStashAction {
	if runtime.active_view < 0 || runtime.active_view >= runtime.views.len { return none }
	view := &runtime.views[runtime.active_view]
	index := view.core.get().options.stash or { return none }
	return PendingStashAction{ view_id: view.core.get().id, sha: arc.new(view.commit_sha().clone()), index: index, kind: kind, core: view.core.clone(), owner: view.owner.clone() }
}

pub fn stash_action(kind StashAction, mut runtime Runtime) {
	pending := prepare_stash_action(kind, &runtime) or { return }
	label := stash_action_label(kind)
	prompt := pending.owner.get().prompt
	answer := prompt(PromptRequest{
		level:   'info'
		message: '${label} stash@{${pending.index}}?'
		buttons: [
			label.clone(),
			'Cancel',
		]
	}) or { return }
	finish_stash_action(pending, answer, mut runtime) or { runtime.errors << err.msg() }
}

pub fn finish_stash_action(pending PendingStashAction, answer int, mut runtime Runtime) ! {
	if answer != 0 || !runtime.workspace_alive || runtime.active_repositories.len == 0 { return }
	repository := runtime.active_repositories[0].clone()
	snapshot := repository.snapshot()
	if !stash_matches_index(pending.sha.get(), pending.index, &snapshot) {
		close_commit_view(&pending.core, &pending.owner, mut runtime)!
		return error(match pending.kind {
			.apply { 'Stash has changed, not applying' }
			.pop { 'Stash has changed, pop aborted' }
			.drop { 'Stash has changed, drop aborted' }
		})
	}
	operation := pending.owner.get().stash
	operation(StashRequest{ repository: repository, sha: pending.sha.get().clone(), index: pending.index, action: pending.kind })!
	close_commit_view(&pending.core, &pending.owner, mut runtime)!
}

pub fn close_commit_view(core &arc.Arc[ViewCore], owner &arc.Arc[Backend], mut runtime Runtime) ! {
	if !runtime.workspace_alive { return error('workspace closed before closing commit view') }
	close := owner.get().close_view
	close(CloseRequest{ view_id: core.get().id })!
	for index, view in runtime.views {
		if view.core.get().id == core.get().id {
			runtime.views.delete(index)
			if runtime.active_view >= index { runtime.active_view-- }
			if runtime.active_view < 0 && runtime.views.len > 0 { runtime.active_view = 0 }
			break
		}
	}
	runtime.closed_views << core.get().id
}
