// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

pub struct CompletionJob implements Owned {
pub:
	api            Api
	editor         WeakEditor
	buffer         Entity
	lsp_stores     []Entity
	command        ?CodeAction
	transaction_id ?u64
pub mut:
	apply_edits Operation
}

pub fn (mut job CompletionJob) run() ! {
	result := job.apply_edits.wait()!
	defer { drop_owned(result) }
	if job.lsp_stores.len > 0 {
		if command := job.command {
			title := command.command.title.clone()
			mut action := job.api.borrow().apply_code_action(&job.lsp_stores[0], job.buffer.clone(), command.clone(), false)
			defer { action.drop() }
			mut transaction := action.wait() or {
				message := err.msg().clone()
				drop_owned(err)
				return error('applying post-completion command: ${message}')
			}
			defer { drop_owned(transaction) }
			mut editor := job.editor.upgrade() or { return error('editor dropped') }
			mut guard := read_recover(&editor.cell)
			workspace := job.api.borrow().workspace(&guard.get().context)
			guard.drop()
			editor.drop()
			if mut owner := workspace {
				defer { owner.drop() }
				if transaction.project_transaction.len > 0 {
					mut opening := job.api.borrow().open_project_transaction(job.editor.clone(), owner.downgrade(), transaction.project_transaction.pop(), title)
					defer { opening.drop() }
					opened := opening.wait()!
					drop_owned(opened)
				}
			}
		}
	}
	if initial := job.transaction_id {
		if additional := result.transaction {
			mut editor := job.editor.upgrade() or { return error('merge transactions: editor dropped') }
			defer { editor.drop() }
			mut guard := write_recover(&editor.cell)
			defer { guard.drop() }
			job.api.borrow().merge_transactions(&guard.get().context, additional.id, initial)
		}
	}
}
