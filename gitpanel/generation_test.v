// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

fn generation_fixture() GitPanel {
	return GitPanel{
		active_repository: Repository{ id: 7, worktree_id: 3, work_directory_abs_path: '/project', branch: Branch{ name: 'feature' } }
		workspace:         Workspace{ id: 2 }
		commit_editor:     Editor{ text: 'Subject' }
		tracked_count:     1
		ops:               PanelOperations{ ai: AiConfiguration{ enabled: true, model: 'model', provider: 'provider' } }
	}
}

fn generation_effect(cx &PanelContext, kind string) HostEffect {
	for i := cx.effects.len - 1; i >= 0; i-- {
		if cx.effects[i].kind == kind { return cx.effects[i].clone() }
	}
	assert false, 'missing effect ${kind}'
	return HostEffect{}
}

// Auth, diff and all three history responses can finish in any order. Only
// then may the request start streaming; cancellation must reject late chunks.
fn test_commit_generation_joins_inputs_orders_history_and_rejects_cancelled_chunks() {
	mut p := generation_fixture()
	mut cx := PanelContext{}
	p.generate_commit_message(mut cx)
	task := p.generate_commit_message_task or { panic('missing generation task') }
	diff := generation_effect(&cx, 'repository.diff')
	assert diff.message == 'head_to_worktree'
	recent := cx.effects.filter(it.kind == 'repository.show')
	assert recent.len == 3
	assert recent[0].message == 'HEAD'
	assert recent[1].message == 'HEAD~1'
	assert recent[2].message == 'HEAD~2'
	p.complete_generation_recent(recent[2].id, CommitData{ message: 'third' }, none, mut cx)
	p.complete_generation_diff(diff.id, '--- a/file\n+++ b/file\n@@ -1 +1 @@\n-old\n+new\n', none, mut cx)
	p.complete_generation_recent(recent[0].id, CommitData{ message: 'first' }, none, mut cx)
	p.complete_generation_recent(recent[1].id, none, 'missing ancestor', mut cx)
	assert cx.effects.filter(it.kind == 'language_model.stream_completion_text').len == 0
	auth := generation_effect(&cx, 'language_model.authenticate')
	// Authentication errors are logged, then the streaming provider reports
	// the authoritative result (matching the source's .await.log_err()).
	p.complete_generation_authentication(auth.id, 'interactive authentication cancelled', mut cx)
	stream := generation_effect(&cx, 'language_model.stream_completion_text')
	assert stream.message.contains('Commit 1:\nfirst\n\n---\n\nCommit 2:\nthird')
	assert stream.metadata['thinking_allowed'] == 'false'
	assert stream.message.contains("Here is the user's subject line:\nSubject")
	assert p.commit_editor.text == 'Subject'
	p.complete_generation_stream_start(stream.id, none, mut cx)
	assert p.commit_editor.text == 'Subject\n'
	p.receive_generation_chunk(stream.id, 'body', none, mut cx)
	assert p.commit_editor.text == 'Subject\nbody'
	p.cancel_generated_commit_message(task, mut cx)
	assert p.generate_commit_message_task == none
	p.receive_generation_chunk(stream.id, 'late data', none, mut cx)
	assert p.commit_editor.text == 'Subject\nbody'
}

fn test_remote_picker_cancellation_and_transport_failure_release_operation_lock() {
	mut p := generation_fixture()
	mut cx := PanelContext{}
	p.push(false, false, mut cx)
	assert p.pending_remote_operation == ?RemoteOperationKind(.push)
	list := generation_effect(&cx, 'repository.get_remotes')
	before := cx.effects.len
	p.fetch(true, mut cx)
	assert cx.effects.len == before
	p.complete_remote_list(list.id, [Remote{ name: 'origin' }, Remote{ name: 'backup' }], none, mut cx)
	pick := generation_effect(&cx, 'picker.prompt')
	assert pick.choices == ['origin', 'backup']
	assert p.complete_remote_pick(pick.id, none, mut cx) == none
	assert p.pending_remote_operation == none
	assert cx.effects.filter(it.kind == 'repository.push').len == 0
	p.fetch(true, mut cx)
	fetch := generation_effect(&cx, 'repository.fetch')
	assert fetch.metadata['fetch_kind'] == 'all'
	p.complete_remote_operation(fetch.id, RemoteCommandOutput{}, 'transport failed', mut cx)
	assert p.pending_remote_operation == none
	assert cx.effects.filter(it.kind == 'workspace.toggle_status_toast').len == 0
	// Duplicate or late completion cannot overwrite a subsequent operation.
	assert p.start_remote_operation(.pull, mut cx)
	p.complete_remote_operation(fetch.id, RemoteCommandOutput{}, none, mut cx)
	assert p.pending_remote_operation == ?RemoteOperationKind(.pull)
}
