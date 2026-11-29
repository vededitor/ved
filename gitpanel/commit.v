// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from git_panel.rs:3965-4080,4187-4565,9778-9857,9933-9938.
module gitpanel

pub fn (mut p GitPanel) stash_pop(mut cx PanelContext) { p.stash_operation('stash pop', mut cx) }

pub fn (mut p GitPanel) stash_apply(mut cx PanelContext) {
	p.stash_operation('stash apply', mut cx)
}

fn (mut p GitPanel) stash_operation(operation string, mut cx PanelContext) {
	repo := p.active_repository or { return }
	p.queue_operation(OperationContinuation{ kind: 'stash', message: operation.clone(), repo_id: repo.id }, HostEffect{ kind: 'repository.' + operation.replace(' ', '_'), repo_id: repo.id }, mut cx)
}

pub fn (mut p GitPanel) stash_all(mut cx PanelContext) { p.prompt_for_stash_message(.all, mut cx) }

pub fn (mut p GitPanel) stash_tracked(mut cx PanelContext) {
	p.prompt_for_stash_message(.tracked, mut cx)
}

pub fn (mut p GitPanel) stash_staged(mut cx PanelContext) {
	p.prompt_for_stash_message(.staged, mut cx)
}

pub fn (mut p GitPanel) prompt_for_stash_message(kind StashKind, mut cx PanelContext) {
	if p.active_repository == none { return }
	// StashAll can be dispatched while Workspace is leased. Defer opening the
	// modal to avoid re-entering that update.
	cx.emit(HostEffect{ kind: 'workspace.defer_stash_message_modal', workspace_id: p.workspace.id, message: kind.str() })
}

pub fn (mut p GitPanel) perform_stash(kind StashKind, message ?string, mut cx PanelContext) {
	repo := p.active_repository or { return }
	p.queue_operation(OperationContinuation{ kind: 'stash', message: kind.error_action(), repo_id: repo.id }, HostEffect{
		kind:    'repository.stash_' + kind.str()
		repo_id: repo.id
		message: message or { '' }
		flag:    message != none
	}, mut cx)
}

pub fn (mut p GitPanel) complete_stash(request_id u64, failure ?string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'stash' { return }
	p.ops.requests.delete(request_id)
	if message := failure { p.show_error_toast(request.message.clone(), message.clone(), mut cx) }
	cx.notify()
}

// The editor owns its singleton buffer. Reading returns an owned text snapshot;
// external buffer identities are carried by commit_editor.id in host requests.
pub fn (p &GitPanel) commit_message_buffer() string { return p.commit_editor.text.clone() }

pub fn (mut p GitPanel) on_commit(mut cx PanelContext) {
	amend := p.amend_pending
	if p.commit(cx.contains_focus(p.commit_editor.focus_handle), mut cx) {
		cx.emit(HostEffect{
			kind:    'telemetry'
			message: if amend {
				'Git Amended'
			} else {
				'Git Committed'
			}
			detail:  'Git Panel'
		})
	}
}

// Commits staged changes with the current message, or amends when requested.
// The return value means the command was accepted by the focused editor, as in
// the source; operation completion is separately delivered by the host.
pub fn (mut p GitPanel) commit(editor_focused bool, mut cx PanelContext) bool {
	if editor_focused {
		p.commit_changes(p.commit_options(), mut cx)
		return true
	}
	cx.propagate()
	return false
}

pub fn (mut p GitPanel) on_amend(mut cx PanelContext) {
	if p.amend(cx.contains_focus(p.commit_editor.focus_handle), mut cx) {
		cx.emit(HostEffect{ kind: 'telemetry', message: 'Git Amended', detail: 'Git Panel' })
	}
}

// First invocation loads the last message; the second commits the amend.
pub fn (mut p GitPanel) amend(editor_focused bool, mut cx PanelContext) bool {
	if !editor_focused {
		cx.propagate()
		return false
	}
	if p.head_commit() != none {
		if !p.amend_pending {
			p.toggle_amend_pending(mut cx)
		} else {
			return p.commit(editor_focused, mut cx)
		}
	}
	return false
}

pub fn (p &GitPanel) head_commit() ?CommitData {
	repo := p.active_repository or { return none }
	if commit := repo.head_commit { return commit.clone() }
	return none
}

pub fn (mut p GitPanel) load_last_commit_message(mut cx PanelContext) {
	commit := p.head_commit() or { return }
	repo := p.active_repository or { return }
	p.queue_operation(OperationContinuation{ kind: 'last_commit_message', repo_id: repo.id }, HostEffect{ kind: 'repository.commit_details', repo_id: repo.id, message: commit.sha.clone() }, mut cx)
}

pub fn (mut p GitPanel) complete_last_commit_message(request_id u64, commit ?CommitData, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'last_commit_message' { return }
	p.ops.requests.delete(request_id)
	if details := commit {
		p.commit_editor.text = details.message.clone()
		cx.notify()
	}
}

// Editor::rewrap belongs to another module. Return an explicit preparation
// descriptor so its result can resume the translated commit pipeline.
pub fn (p &GitPanel) custom_or_suggested_commit_message() ?CommitMessagePreparation {
	message := p.commit_editor.text.clone()
	if message.len == 0 {
		suggested := p.suggest_commit_message() or { return none }
		if suggested.trim_space().len == 0 { return none }
		return CommitMessagePreparation{ message: suggested.clone() }
	}
	if message.trim_space().len == 0 { return none }
	return CommitMessagePreparation{ message: message, needs_rewrap: true }
}

pub fn (p &GitPanel) has_commit_message() bool {
	text := p.commit_editor.text.clone()
	if text.trim_space().len > 0 { return true }
	if text.len == 0 {
		if suggestion := p.suggest_commit_message() { return suggestion.trim_space().len > 0 }
	}
	return false
}

pub fn (p &GitPanel) commit_options() CommitOptions {
	return CommitOptions{ amend: p.amend_pending, signoff: p.signoff_enabled, allow_empty: false, no_verify: p.skip_hooks_enabled }
}

pub fn (mut p GitPanel) commit_changes(options CommitOptions, mut cx PanelContext) {
	repo := p.active_repository or { return }
	if p.has_unstaged_conflicts() {
		cx.emit(HostEffect{ kind: 'window.prompt', detail: 'warning', message: 'There are still conflicts. You must stage these before committing', choices: ['OK'] })
		return
	}
	preparation := p.custom_or_suggested_commit_message() or {
		cx.focus(p.commit_editor.focus_handle)
		return
	}
	mut changed_paths := []string{}
	for entry in p.change_entries {
		if !entry.status.is_created() { changed_paths << entry.repo_path.clone() }
	}
	request := OperationContinuation{ kind: 'commit', phase: 'rewrap', repo_id: repo.id, opts: options, message: preparation.message.clone(), stage: p.has_staged_changes(), paths: changed_paths, add_coauthors: p.add_coauthors, co_authors: p.potential_co_authors(&cx) }
	if preparation.needs_rewrap {
		id := p.queue_operation(request, HostEffect{
			kind:     'editor.rewrap_commit_message'
			message:  preparation.message.clone()
			metadata: {
				'override_language_settings':   'false'
				'preserve_existing_whitespace': 'true'
				'line_length':                  'language_default'
				'buffer_id':                    (if p.commit_editor.buffer_id == 0 {
					p.commit_editor.id
				} else {
					p.commit_editor.buffer_id
				}).str()
			}
		}, mut cx)
		p.set_pending_commit_task(id, mut cx)
	} else {
		p.begin_commit(request, mut cx)
	}
}

pub fn (mut p GitPanel) complete_commit_rewrap(request_id u64, wrapped ?string, mut cx PanelContext) {
	original := operation_snapshot(&p, request_id) or { return }
	if original.kind != 'commit' || original.phase != 'rewrap' { return }
	p.ops.requests.delete(request_id)
	if repo := operation_repository_snapshot(&p) {
		if repo.id != original.repo_id {
			p.pending_commit = none
			return
		}
	} else {
		p.pending_commit = none
		return
	}
	p.pending_commit = none
	message := wrapped or {
		cx.focus(p.commit_editor.focus_handle)
		return
	}
	if message.trim_space().len == 0 {
		cx.focus(p.commit_editor.focus_handle)
		return
	}
	mut request := original.clone()
	request.message = message.clone()
	p.begin_commit(request, mut cx)
}

fn (mut p GitPanel) begin_commit(original OperationContinuation, mut cx PanelContext) {
	mut request := original.clone()
	if request.add_coauthors {
		request.message = append_snapshot_coauthors(request.message.clone(), request.co_authors)
	}
	if request.stage {
		// Repository serializes git operations; submit a commit immediately.
		p.dispatch_commit(request, mut cx)
		return
	}
	paths := request.paths.clone()
	if paths.len == 0 && !request.opts.amend {
		cx.emit(HostEffect{ kind: 'window.prompt', detail: 'warning', message: 'No changes to commit', choices: ['OK'] })
		return
	}
	request.phase = 'stage'
	id := p.queue_operation(request.clone(), HostEffect{ kind: 'repository.stage_entries', repo_id: request.repo_id, paths: paths }, mut cx)
	p.set_pending_commit_task(id, mut cx)
}

fn (mut p GitPanel) dispatch_commit(original OperationContinuation, mut cx PanelContext) {
	mut request := original.clone()
	request.phase = 'commit'
	delegate := p.askpass_delegate('git commit')
	id := p.queue_operation(request.clone(), HostEffect{
		kind:     'repository.commit'
		repo_id:  request.repo_id
		message:  request.message.clone()
		metadata: {
			'amend':             request.opts.amend.str()
			'signoff':           request.opts.signoff.str()
			'allow_empty':       request.opts.allow_empty.str()
			'no_verify':         request.opts.no_verify.str()
			'askpass_operation': delegate.operation.clone()
		}
	}, mut cx)
	p.set_pending_commit_task(id, mut cx)
}

pub fn (mut p GitPanel) complete_commit(request_id u64, failure ?string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'commit' || request.phase !in ['stage', 'commit'] { return }
	p.ops.requests.delete(request_id)
	if request.phase == 'stage' && failure == none {
		p.dispatch_commit(request.clone(), mut cx)
		return
	}
	p.pending_commit = none
	if message := failure {
		p.show_error_toast('commit', message.clone(), mut cx)
		return
	}
	p.set_skip_hooks_enabled(false, mut cx)
	if request.opts.amend {
		p.set_amend_pending(false, mut cx)
	} else {
		p.commit_editor.text = ''
		p.original_commit_message = none
		p.serialize(mut cx)
	}
	cx.notify()
}

pub fn (mut p GitPanel) uncommit(mut cx PanelContext) {
	repo := p.active_repository or { return }
	cx.emit(HostEffect{ kind: 'telemetry', message: 'Git Uncommitted' })
	// Both tasks start before awaiting confirmation. The retained continuation
	// waits for prior HEAD and the pushed-commit check before the soft reset.
	request := OperationContinuation{ kind: 'uncommit', repo_id: repo.id, phase: 'load' }
	id := p.queue_operation(request, HostEffect{
		kind:     'repository.prepare_uncommit'
		repo_id:  repo.id
		message:  'HEAD'
		metadata: {
			'check_pushed': 'true'
			'load_details': 'true'
		}
	}, mut cx)
	p.set_pending_commit_task(id, mut cx)
}

pub fn (mut p GitPanel) check_for_pushed_commits(mut cx PanelContext) !u64 {
	repo := p.active_repository or { return error('No active repository') }
	return p.queue_operation(OperationContinuation{ kind: 'check_pushed', repo_id: repo.id }, HostEffect{ kind: 'repository.check_for_pushed_commits', repo_id: repo.id }, mut cx)
}

pub fn (mut p GitPanel) complete_pushed_check(request_id u64, pushed_to []string, prior_head ?CommitData, failure ?string, mut cx PanelContext) ?bool {
	original := operation_snapshot(&p, request_id) or { return none }
	if original.kind !in ['uncommit', 'check_pushed'] { return none }
	p.ops.requests.delete(request_id)
	if message := failure {
		p.pending_commit = none
		p.show_error_toast('reset', message.clone(), mut cx)
		return none
	}
	mut request := original.clone()
	if head := prior_head {
		request.prior_message = head.message.clone()
		request.prior_head_loaded = true
	}
	if pushed_to.len == 0 {
		if request.kind == 'uncommit' { p.dispatch_uncommit(request, mut cx) }
		return true
	}
	request.phase = 'confirm'
	id := p.queue_operation(request, HostEffect{
		kind:    'window.prompt'
		message: 'Are you sure?'
		detail:  'This commit was already pushed to ${pushed_to.join(', ')}.'
		choices: [
			'Uncommit',
			'Cancel',
		]
	}, mut cx)
	if original.kind == 'uncommit' { p.set_pending_commit_task(id, mut cx) }
	return none
}

pub fn (mut p GitPanel) complete_uncommit_prompt(request_id u64, selection ?int, mut cx PanelContext) ?bool {
	request := operation_snapshot(&p, request_id) or { return none }
	if request.kind !in ['uncommit', 'check_pushed'] || request.phase != 'confirm' { return none }
	p.ops.requests.delete(request_id)
	accepted := if choice := selection { choice == 0 } else { false }
	if request.kind == 'uncommit' {
		if accepted {
			p.dispatch_uncommit(request.clone(), mut cx)
		} else {
			p.pending_commit = none
		}
	}
	return accepted
}

fn (mut p GitPanel) dispatch_uncommit(original OperationContinuation, mut cx PanelContext) {
	if !original.prior_head_loaded {
		p.pending_commit = none
		p.show_error_toast('reset', 'Failed to load HEAD before uncommitting', mut cx)
		return
	}
	mut request := original.clone()
	request.phase = 'reset'
	id := p.queue_operation(request.clone(), HostEffect{ kind: 'repository.reset', repo_id: request.repo_id, message: 'HEAD^', detail: 'soft' }, mut cx)
	p.set_pending_commit_task(id, mut cx)
}

pub fn (mut p GitPanel) complete_uncommit(request_id u64, failure ?string, mut cx PanelContext) {
	request := operation_snapshot(&p, request_id) or { return }
	if request.kind != 'uncommit' || request.phase != 'reset' { return }
	p.ops.requests.delete(request_id)
	p.pending_commit = none
	if message := failure {
		p.show_error_toast('reset', message.clone(), mut cx)
	} else {
		p.commit_editor.text = request.prior_message.clone()
		cx.notify()
	}
}

// Suggest a commit message from the changed file and its status.
pub fn (p &GitPanel) suggest_commit_message() ?string {
	if repo := operation_repository_snapshot(p) {
		if message := repo.merge_message { return message.clone() }
	}
	mut chosen := ?GitStatusEntry(none)
	if staged := p.single_staged_entry {
		chosen = staged.clone()
	} else if p.total_staged_count() == 0 {
		if tracked := p.single_tracked_entry { chosen = tracked.clone() }
	}
	entry := chosen or { return none }
	action := if entry.status.is_deleted() {
		'Delete'
	} else if entry.status.is_created() {
		'Create'
	} else if entry.status.is_modified() {
		'Update'
	} else {
		return none
	}
	return '${action} ${entry.repo_path.all_after_last('/')}'
}

pub fn (p &GitPanel) load_commit_template(mut cx PanelContext) !u64 {
	repo := p.active_repository or { return error('no active repo') }
	return cx.emit(HostEffect{ kind: 'repository.load_commit_template_text', repo_id: repo.id })
}

pub fn (p &GitPanel) amend_pending() bool { return p.amend_pending }

// Save the original message on entry, and restore it when leaving amend mode.
pub fn (mut p GitPanel) set_amend_pending(value bool, mut cx PanelContext) {
	if value && !p.amend_pending {
		message := p.commit_message_buffer()
		p.original_commit_message = if message.trim_space().len == 0 {
			?string(none)
		} else {
			message.clone()
		}
	} else if !value && p.amend_pending {
		p.commit_editor.text = p.original_commit_message or { '' }
		p.original_commit_message = none
	}
	p.amend_pending = value
	p.serialize(mut cx)
	cx.notify()
}

pub fn (p &GitPanel) signoff_enabled() bool { return p.signoff_enabled }

pub fn (p &GitPanel) skip_hooks_enabled() bool { return p.skip_hooks_enabled }

pub fn (mut p GitPanel) set_skip_hooks_enabled(value bool, mut cx PanelContext) {
	if p.skip_hooks_enabled != value {
		p.skip_hooks_enabled = value
		cx.notify()
	}
}

pub fn (mut p GitPanel) toggle_skip_hooks(mut cx PanelContext) {
	p.set_skip_hooks_enabled(!p.skip_hooks_enabled, mut cx)
}

pub fn (mut p GitPanel) set_signoff_enabled(value bool, mut cx PanelContext) {
	p.signoff_enabled = value
	p.serialize(mut cx)
	cx.notify()
}

pub fn (mut p GitPanel) toggle_signoff_enabled(mut cx PanelContext) {
	p.set_signoff_enabled(!p.signoff_enabled, mut cx)
}

pub fn (mut p GitPanel) toggle_amend_pending(mut cx PanelContext) {
	p.set_amend_pending(!p.amend_pending, mut cx)
	if p.amend_pending { p.load_last_commit_message(mut cx) }
}

fn append_snapshot_coauthors(message string, authors []CoAuthor) string {
	mut existing := []string{}
	mut ends_with_authors := false
	for raw in message.to_lower().split_into_lines() {
		line := raw.trim_space()
		ends_with_authors = line.starts_with('co-authored-by: ')
		if ends_with_authors { existing << line.clone() }
	}
	mut additional := []CoAuthor{}
	for author in authors {
		mut present := false
		for line in existing {
			if line.contains(author.email) {
				present = true
				break
			}
		}
		if !present { additional << author.clone() }
	}
	if additional.len == 0 { return message.clone() }
	mut result := message.clone()
	if !ends_with_authors { result += '\n' }
	for author in additional { result += '\nCo-authored-by: ${author.name} <${author.email}>' }
	return result + '\n'
}

pub fn (mut p GitPanel) complete_commit_template(request_id u64, template ?GitCommitTemplate, failure ?string, mut cx PanelContext) {
	mut requested_repo_id := u64(0)
	for effect in cx.effects {
		if effect.id == request_id && effect.kind == 'repository.load_commit_template_text' {
			requested_repo_id = effect.repo_id
			break
		}
	}
	repo := p.active_repository or { return }
	if requested_repo_id == 0 || requested_repo_id != repo.id { return }
	p.receive_commit_template(request_id, requested_repo_id, template, failure, mut cx)
}

// Assigning an owning Rust Task cancels its previous continuation. Stable IDs
// keep that drop behavior explicit without sharing a mutable panel borrow.
fn (mut p GitPanel) set_pending_commit_task(id u64, mut cx PanelContext) {
	if previous := p.pending_commit {
		if previous != id && previous in p.ops.requests {
			p.ops.requests.delete(previous)
			cx.cancel_task(previous)
		}
	}
	p.pending_commit = id
}
