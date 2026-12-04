// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

pub fn persist_worktree_state(root &RootPlan, ctx &Context) !i64 {
	h := ctx.host()
	head := ctx.request(&root.worktree_repo, Request{ kind: .head_sha })!
	defer { drop_owned(head) }
	checked(&head, 'head_sha canceled', 'failed to read original HEAD SHA')!
	if !head.get().text.present { return error('HEAD SHA is None') }
	checkpoint := ctx.request(&root.worktree_repo, Request{ kind: .archive_checkpoint })!
	defer { drop_owned(checkpoint) }
	checked(&checkpoint, 'create_archive_checkpoint canceled', 'failed to create archive checkpoint')!
	store := h.metadata_store(&h.native)
	defer { drop_owned(store) }
	mut branch := root.branch_name.clone()
	if !branch.present {
		snapshot := h.repository_snapshot(&h.native, &root.worktree_repo)
		branch = snapshot.branch_name.clone()
		drop_owned(snapshot)
	}
	row := ArchiveRow{ worktree_path: root.root_path.clone(), main_repo_path: root.main_repo_path.clone(), branch_name: branch, staged_commit_hash: checkpoint.get().checkpoint.staged.clone(), unstaged_commit_hash: checkpoint.get().checkpoint.unstaged.clone(), original_commit_hash: head.get().text.value.clone() }
	db := ctx.request(&store, Request{ kind: .create_archive_record, record: row })!
	defer { drop_owned(db) }
	checked(&db, 'failed to create archived worktree DB record: task canceled', 'failed to create archived worktree DB record')!
	id := db.get().id
	entries := h.thread_entries(&h.native, &store)
	defer { drop_owned(entries) }
	mut thread_ids := []i64{}
	for i in 0 .. entries.len {
		for j in 0 .. entries[i].folder_paths.len {
			if entries[i].folder_paths[j] == root.root_path {
				thread_ids << entries[i].id
				break
			}
		}
	}
	for thread_id in thread_ids {
		link := ctx.request(&store, Request{ kind: .link_thread, thread_id: thread_id, id: id })!
		mut failure := ''
		checked(&link, 'thread linkage canceled', '') or { failure = err.msg().clone() }
		drop_owned(link)
		if failure.len > 0 {
			delete_archive_on_link_error(&store, id, ctx)
			return error('failed to link thread to archived worktree: ${failure}')
		}
	}
	ref_name := archived_worktree_ref_name(id)
	mut pair := find_or_create_repository(&root.main_repo_path, &root.remote_connection, ctx) or { return error('could not open main repo to create archive ref: ${err.msg().clone()}') }
	defer { drop_owned(pair) }
	updated := ctx.request(&pair.repository, Request{ kind: .update_ref, text: ref_name.clone(), second_text: checkpoint.get().checkpoint.unstaged.clone() })!
	defer { drop_owned(updated) }
	checked(&updated, 'update_ref canceled', '') or { return error('failed to create ref ${ref_name} on main repo: ${err.msg().clone()}') }
	pair.project.drop()
	return id
}

fn delete_archive_on_link_error(store &Entity, id i64, ctx &Context) {
	reply := ctx.request(store, Request{ kind: .delete_archive_record, id: id }) or {
		ctx.log(.error, 'Failed to delete archived worktree DB record during link rollback: ${err.msg().clone()}')
		return
	}
	checked(&reply, 'archive record deletion canceled', '') or { ctx.log(.error, 'Failed to delete archived worktree DB record during link rollback: ${err.msg().clone()}') }
	drop_owned(reply)
}

pub fn rollback_persist(id i64, root &RootPlan, ctx &Context) {
	if mut pair := find_or_create_repository(&root.main_repo_path, &root.remote_connection, ctx) {
		if reply := ctx.request(&pair.repository, Request{ kind: .delete_ref, text: archived_worktree_ref_name(id) }) {
			if !reply.get().canceled { log_reply(ctx, &reply, '', '') }
			drop_owned(reply)
		} else {
			ctx.log(.error, err.msg().clone())
		}
		pair.project.drop()
		drop_owned(pair)
	}
	h := ctx.host()
	store := h.metadata_store(&h.native)
	defer { drop_owned(store) }
	reply := ctx.request(&store, Request{ kind: .delete_archive_record, id: id }) or {
		ctx.log(.error, 'Failed to delete archived worktree DB record during rollback: ${err.msg().clone()}')
		return
	}
	checked(&reply, 'archive record deletion canceled', '') or { ctx.log(.error, 'Failed to delete archived worktree DB record during rollback: ${err.msg().clone()}') }
	drop_owned(reply)
}
