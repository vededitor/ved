// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

pub fn restore_worktree_via_git(row &ArchiveRow, remote &RemoteConnection, ctx &Context) !string {
	main := find_or_create_repository(&row.main_repo_path, remote, ctx)!
	defer { drop_owned(main) }
	app := current_app_state(ctx) or { return error('no app state available') }
	defer { drop_owned(app) }
	metadata := ctx.request(&app, Request{ kind: .metadata, path: row.worktree_path.clone() })!
	defer { drop_owned(metadata) }
	checked(&metadata, 'filesystem metadata task canceled', '')!
	created_new := !metadata.get().flag
	if metadata.get().flag {
		resolved := ctx.request(&app, Request{ kind: .resolve_worktree, path: row.worktree_path.clone() })!
		is_worktree := resolved.get().flag
		drop_owned(resolved)
		if !is_worktree {
			repaired := ctx.request(&main.repository, Request{ kind: .repair_worktrees })!
			defer { drop_owned(repaired) }
			checked(&repaired, 'worktree repair was canceled', 'failed to repair worktrees')!
		}
	} else {
		created := ctx.request(&main.repository, Request{ kind: .create_detached, path: row.worktree_path.clone(), text: row.original_commit_hash.clone() })!
		defer { drop_owned(created) }
		checked(&created, 'worktree creation was canceled', 'failed to create worktree')!
	}
	worktree := find_or_create_repository(&row.worktree_path, remote, ctx) or {
		remove_new_worktree_on_error(created_new, &main.repository, &row.worktree_path, ctx)
		return err
	}
	defer { drop_owned(worktree) }
	if row.branch_name.present { restore_branch(row, &main.repository, &worktree.repository, ctx) }
	restored := ctx.request(&worktree.repository, Request{ kind: .restore_checkpoint, text: row.staged_commit_hash.clone(), second_text: row.unstaged_commit_hash.clone() })!
	mut restore_error := ''
	checked(&restored, 'restore_archive_checkpoint canceled', '') or { restore_error = err.msg().clone() }
	drop_owned(restored)
	if restore_error.len > 0 {
		remove_new_worktree_on_error(created_new, &main.repository, &row.worktree_path, ctx)
		return error('failed to restore archive checkpoint: ${restore_error}')
	}
	if created_new {
		recorded := ctx.request(&worktree.repository, Request{ kind: .record_created, path: row.worktree_path.clone(), remote: remote.clone() })!
		drop_owned(recorded)
	}
	return row.worktree_path.clone()
}

fn restore_branch(row &ArchiveRow, main &Entity, worktree &Entity, ctx &Context) {
	checkout := ctx.request(worktree, Request{ kind: .change_branch, text: row.branch_name.value.clone() }) or {
		restore_missing_branch(row, worktree, err.msg().clone(), ctx)
		return
	}
	mut checkout_error := ''
	checked(&checkout, 'branch checkout canceled', '') or { checkout_error = err.msg().clone() }
	drop_owned(checkout)
	if checkout_error.len > 0 {
		restore_missing_branch(row, worktree, checkout_error, ctx)
		return
	}
	head := ctx.request(worktree, Request{ kind: .head_sha }) or {
		ctx.log(.warning, 'Failed to read HEAD after checking out "${row.branch_name.value}": ${err.msg().clone()}')
		return
	}
	defer { drop_owned(head) }
	checked(&head, 'HEAD read canceled', '') or {
		ctx.log(.warning, 'Failed to read HEAD after checking out "${row.branch_name.value}": ${err.msg().clone()}')
		return
	}
	if !head.get().text.present {
		ctx.log(.warning, 'head_sha unexpectedly returned None after checking out "${row.branch_name.value}"; proceeding in current HEAD state.')
		return
	}
	if head.get().text.value == row.original_commit_hash { return }
	ctx.log(.info, "Branch '${row.branch_name.value}' has moved since archival (now at ${head.get().text.value}); restoring worktree in detached HEAD at ${row.original_commit_hash}")
	detached := ctx.request(main, Request{ kind: .checkout_in_worktree, path: row.worktree_path.clone(), text: row.original_commit_hash.clone(), flag: false }) or {
		ctx.log(.warning, 'Failed to detach HEAD at ${row.original_commit_hash}: ${err.msg().clone()}')
		return
	}
	checked(&detached, 'detached HEAD checkout canceled', '') or { ctx.log(.warning, 'Failed to detach HEAD at ${row.original_commit_hash}: ${err.msg().clone()}') }
	drop_owned(detached)
}

fn restore_missing_branch(row &ArchiveRow, worktree &Entity, reason string, ctx &Context) {
	ctx.log(.debug, "change_branch('${row.branch_name.value}') failed: ${reason}, trying create_branch")
	created := ctx.request(worktree, Request{ kind: .create_branch, text: row.branch_name.value.clone() }) or {
		ctx.log(.warning, "Failed to create branch '${row.branch_name.value}': ${err.msg().clone()}; restored worktree will be in detached HEAD state.")
		return
	}
	checked(&created, 'branch creation canceled', '') or { ctx.log(.warning, "Failed to create branch '${row.branch_name.value}': ${err.msg().clone()}; restored worktree will be in detached HEAD state.") }
	drop_owned(created)
}

pub fn remove_new_worktree_on_error(created_new bool, main &Entity, path &string, ctx &Context) {
	if !created_new { return }
	if reply := ctx.request(main, Request{ kind: .remove_worktree, path: path.clone(), flag: true }) {
		if !reply.get().canceled { log_reply(ctx, &reply, '', '') }
		drop_owned(reply)
	} else {
		ctx.log(.error, err.msg().clone())
	}
}
