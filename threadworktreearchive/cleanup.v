// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

pub fn cleanup_archived_worktree_record(row &ArchiveRow, remote &RemoteConnection, ctx &Context) {
	if mut pair := find_or_create_repository(&row.main_repo_path, remote, ctx) {
		if reply := ctx.request(&pair.repository, Request{ kind: .delete_ref, text: archived_worktree_ref_name(row.id) }) {
			if reply.get().canceled {
				ctx.log(.warning, 'Archive ref deletion was canceled')
			} else if reply.get().failed {
				ctx.log(.warning, 'Failed to delete archive ref: ${reply.get().error_message}')
			}
			drop_owned(reply)
		} else {
			ctx.log(.warning, 'Failed to delete archive ref: ${err.msg().clone()}')
		}
		pair.project.drop()
		drop_owned(pair)
	}
	h := ctx.host()
	store := h.metadata_store(&h.native)
	defer { drop_owned(store) }
	reply := ctx.request(&store, Request{ kind: .delete_archive_record, id: row.id }) or {
		ctx.log(.error, err.msg().clone())
		return
	}
	log_reply(ctx, &reply, 'archive record deletion canceled', '')
	drop_owned(reply)
}

pub fn cleanup_thread_archived_worktrees(thread_id i64, ctx &Context) {
	h := ctx.host()
	store := h.metadata_store(&h.native)
	defer { drop_owned(store) }
	entries := h.thread_entries(&h.native, &store)
	mut remote := RemoteConnection{}
	for i in 0 .. entries.len {
		if entries[i].id == thread_id {
			remote = entries[i].remote_connection.clone()
			break
		}
	}
	drop_owned(entries)
	rows := ctx.request(&store, Request{ kind: .fetch_archives, thread_id: thread_id }) or {
		ctx.log(.error, 'Failed to fetch archived worktrees for thread ${thread_id}: ${err.msg().clone()}')
		return
	}
	defer { drop_owned(rows) }
	checked(&rows, 'archive fetch canceled', '') or {
		ctx.log(.error, 'Failed to fetch archived worktrees for thread ${thread_id}: ${err.msg().clone()}')
		return
	}
	if rows.get().rows.len == 0 { return }
	unlinked := ctx.request(&store, Request{ kind: .unlink_all, thread_id: thread_id }) or {
		ctx.log(.error, 'Failed to unlink thread ${thread_id} from archived worktrees: ${err.msg().clone()}')
		return
	}
	mut unlink_error := ''
	checked(&unlinked, 'archive unlink canceled', '') or { unlink_error = err.msg().clone() }
	drop_owned(unlinked)
	if unlink_error.len > 0 {
		ctx.log(.error, 'Failed to unlink thread ${thread_id} from archived worktrees: ${unlink_error}')
		return
	}
	for i in 0 .. rows.get().rows.len {
		row := &rows.get().rows[i]
		referenced := ctx.request(&store, Request{ kind: .is_referenced, id: row.id }) or {
			ctx.log(.error, 'Failed to check if archived worktree ${row.id} is still referenced: ${err.msg().clone()}')
			continue
		}
		mut failure := ''
		checked(&referenced, 'archive reference check canceled', '') or { failure = err.msg().clone() }
		still_referenced := referenced.get().flag
		drop_owned(referenced)
		if failure.len > 0 {
			ctx.log(.error, 'Failed to check if archived worktree ${row.id} is still referenced: ${failure}')
		} else if !still_referenced {
			cleanup_archived_worktree_record(row, &remote, ctx)
		}
	}
}
