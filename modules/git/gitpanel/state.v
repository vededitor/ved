// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

import json2

pub fn GitPanel.serialization_key(workspace &Workspace) ?string {
	mut identifier := ''
	if id := workspace.database_id {
		identifier = id.str()
	} else if id := workspace.session_id {
		identifier = id.clone()
	} else {
		return none
	}
	// Rust's debug formatting of a string uses JSON-compatible quoted strings.
	return '${git_panel_key}-${json2.encode(identifier)}'
}

pub fn (mut p GitPanel) serialize(mut cx PanelContext) {
	mut collapsed := ?bool(none)
	if p.commit_editor_toggled { collapsed = p.commit_editor_collapsed }
	serialized := SerializedGitPanel{ signoff_enabled: p.signoff_enabled, commit_messages: p.serialized_commit_messages(), commit_editor_collapsed: collapsed }
	if p.pending_serialization != 0 { cx.cancel_task(p.pending_serialization) }
	p.pending_serialization = cx.emit(HostEffect{ kind: 'gitpanel.serialize_after_delay', text: json2.encode(serialized), delay_ms: 200 })
}

// The Rust task resolves the workspace's database/session key after its delay.
// It may have acquired a persistent database identity while the task waited.
pub fn (mut p GitPanel) complete_serialization(task u64, mut cx PanelContext) {
	if task != p.pending_serialization || !p.workspace.alive || !cx.workspace_alive { return }
	mut payload := ?string(none)
	for effect in cx.effects {
		if effect.id == task && effect.kind == 'gitpanel.serialize_after_delay' && !effect.cancelled {
			payload = effect.text.clone()
			break
		}
	}
	text := payload or { return }
	p.pending_serialization = 0
	key := GitPanel.serialization_key(&p.workspace) or { return }
	cx.emit(HostEffect{
		kind:     'kvp.write'
		text:     text.clone()
		metadata: {
			'key': key
		}
	})
}

pub fn (p &GitPanel) serialized_commit_messages() map[string]SerializedCommitMessage {
	mut active_path := ''
	mut has_active_path := false
	if repo := p.repository_snapshot() {
		active_path = repo.work_directory_abs_path.clone()
		has_active_path = true
	}
	mut messages := p.pending_commit_message_restores.clone()
	for repo in p.project.repositories {
		path := repo.work_directory_abs_path.clone()
		if has_active_path && active_path == path { continue }
		if text := repo.commit_message {
			if text.trim_space().len == 0 {
				messages.delete(path)
			} else {
				messages[path] = SerializedCommitMessage{ message: text.clone() }
			}
		}
	}
	if has_active_path {
		path := active_path.clone()
		text := p.commit_editor.text.clone()
		trimmed := text.trim_space()
		mut use_text := trimmed.len > 0
		if template := p.commit_template_snapshot() {
			if template.template.trim_space() == trimmed { use_text = false }
		}
		message := if use_text { ?string(text.clone()) } else { none }
		if message != none || p.original_commit_message != none || p.amend_pending {
			messages[path] = SerializedCommitMessage{ message: message, original_message: p.original_commit_message, amend_pending: p.amend_pending }
		} else {
			messages.delete(path)
		}
	}
	return messages.clone()
}

pub fn (mut p GitPanel) load_local_committer(mut cx PanelContext) {
	if p.local_committer_task == none {
		p.local_committer_task = cx.emit(HostEffect{ kind: 'get_git_committer' })
	}
}

pub fn (mut p GitPanel) complete_local_committer(task u64, committer GitCommitter, mut cx PanelContext) {
	if current := p.local_committer_task {
		if current == task {
			p.local_committer = committer.clone()
			cx.notify()
		}
	}
}

// Both Rust cfg branches share one explicit feature gate in the portable host.
pub fn (p &GitPanel) potential_co_authors(cx &PanelContext) []CoAuthor {
	if !cx.call_enabled { return []CoAuthor{} }
	room := cx.room or { return []CoAuthor{} }
	mut authors := []CoAuthor{}
	for collaborator in p.project.collaborators {
		if collaborator.is_host { continue }
		for participant in room.participants {
			if participant.peer_id != collaborator.peer_id || !participant.can_write { continue }
			if email := collaborator.committer_email {
				name := collaborator.committer_name or { participant.user.name or { participant.user.username.clone() } }
				authors << CoAuthor{ name: name.clone(), email: email.clone() }
			}
			break
		}
	}
	if !p.project.is_local && !p.project.read_only {
		if author := p.local_committer(&room) { authors << author.clone() }
	}
	return authors
}

pub fn (p &GitPanel) local_committer(room &Room) ?CoAuthor {
	user := room.local_user or { return none }
	committer := p.local_committer or { return none }
	email := committer.email or { return none }
	name := committer.name or { user.name or { user.username.clone() } }
	return CoAuthor{ name: name.clone(), email: email.clone() }
}

pub fn (mut p GitPanel) toggle_fill_co_authors(mut cx PanelContext) {
	p.add_coauthors = !p.add_coauthors
	cx.notify()
}

pub fn (mut p GitPanel) set_sort_by_path(mut cx PanelContext) {
	if p.workspace.alive {
		cx.emit(HostEffect{
			kind:     'update_settings'
			metadata: {
				'git_panel.sort_by': 'path'
			}
		})
	}
}

pub fn (mut p GitPanel) set_sort_by_name(mut cx PanelContext) {
	if p.workspace.alive {
		cx.emit(HostEffect{
			kind:     'update_settings'
			metadata: {
				'git_panel.sort_by': 'name'
			}
		})
	}
}

pub fn (mut p GitPanel) set_group_by_none(mut cx PanelContext) {
	if p.workspace.alive {
		cx.emit(HostEffect{
			kind:     'update_settings'
			metadata: {
				'git_panel.group_by': 'none'
			}
		})
	}
}

pub fn (mut p GitPanel) set_group_by_status(mut cx PanelContext) {
	if p.workspace.alive {
		cx.emit(HostEffect{
			kind:     'update_settings'
			metadata: {
				'git_panel.group_by': 'status'
			}
		})
	}
}

pub fn (mut p GitPanel) set_group_by_staging(mut cx PanelContext) {
	if p.workspace.alive {
		cx.emit(HostEffect{
			kind:     'update_settings'
			metadata: {
				'git_panel.group_by': 'staging'
			}
		})
	}
}

pub fn (mut p GitPanel) view_staged_changes(mut cx PanelContext) {
	p.deploy_staging_diff(.staged, mut cx)
}

pub fn (mut p GitPanel) view_unstaged_changes(mut cx PanelContext) {
	p.deploy_staging_diff(.unstaged, mut cx)
}

fn (mut p GitPanel) deploy_staging_diff(target DiffTarget, mut cx PanelContext) {
	if !p.workspace.alive { return }
	mut paths := []string{}
	if p.effective_status_entries().len <= 1 {
		if entry := p.get_selected_entry() {
			if status := entry.status_entry() { paths << status.repo_path.clone() }
		}
	}
	cx.emit(HostEffect{ kind: 'deploy_diff', text: target.str(), paths: paths.clone() })
}

pub fn (mut p GitPanel) toggle_tree_view(mut cx PanelContext) {
	if p.workspace.alive {
		cx.emit(HostEffect{
			kind:     'update_settings'
			metadata: {
				'git_panel.tree_view': (!cx.settings.tree_view).str()
			}
		})
	}
}

pub fn (mut p GitPanel) increase_font_size(persist bool, mut cx PanelContext) {
	p.handle_font_size_action(persist, 1, mut cx)
}

pub fn (mut p GitPanel) decrease_font_size(persist bool, mut cx PanelContext) {
	p.handle_font_size_action(persist, -1, mut cx)
}

pub fn (mut p GitPanel) handle_font_size_action(persist bool, delta f32, mut cx PanelContext) {
	cx.emit(HostEffect{
		kind:     if persist {
			'persist_commit_font_size_delta'
		} else {
			'adjust_commit_font_size'
		}
		metadata: {
			'delta': delta.str()
			'clamp': 'theme_settings.clamp_font_size'
		}
	})
}

pub fn (mut p GitPanel) reset_font_size(persist bool, mut cx PanelContext) {
	cx.emit(HostEffect{
		kind: if persist {
			'reset_persisted_commit_font_size'
		} else {
			'reset_commit_font_size'
		}
	})
}

pub fn (mut p GitPanel) toggle_directory(key &TreeKey, mut cx PanelContext) {
	if !p.view_mode.is_tree {
		cx.emit(HostEffect{ kind: 'debug_error', text: 'Attempted to toggle directory in flat Git Panel state' })
		return
	}
	current := p.view_mode.state.expanded_dirs[key.id()] or { true }
	p.view_mode.state.expanded_dirs[key.id()] = !current
	p.tree_expanded_dirs = p.view_mode.state.expanded_dirs.clone()
	p.update_visible_entries(mut cx)
}

pub fn (p &GitPanel) fill_co_authors(message string, cx &PanelContext) string {
	mut existing := []string{}
	mut ends_with_authors := false
	for raw in message.to_lower().split_into_lines() {
		line := raw.trim_space()
		if line.starts_with('co-authored-by: ') {
			ends_with_authors = true
			existing << line.clone()
		} else {
			ends_with_authors = false
		}
	}
	mut authors := []CoAuthor{}
	for author in p.potential_co_authors(cx) {
		mut present := false
		for line in existing {
			if line.contains(author.email) {
				present = true
				break
			}
		}
		if !present { authors << author.clone() }
	}
	if authors.len == 0 { return message.clone() }
	mut result := message.clone()
	if !ends_with_authors { result += '\n' }
	for author in authors { result += '\nCo-authored-by: ${author.name} <${author.email}>' }
	return result + '\n'
}

pub fn (mut p GitPanel) schedule_update(mut cx PanelContext) {
	new_repo := p.project.active_repository()
	old_id := if repo := p.repository_snapshot() { repo.id } else { u64(0) }
	new_id := p.project.active_repository_id or { u64(0) }
	changed := old_id != new_id
	if changed {
		p.clear_marks()
		p.set_skip_hooks_enabled(false, mut cx)
		if p.amend_pending {
			// Restore the old repository's pre-amend draft before asynchronously
			// replacing the editor buffer, preventing state leakage to a new repo.
			p.set_amend_pending(false, mut cx)
		}
		p.git_access = none
		p.repo_subscriptions.clear()
		if p.active_tab == .history {
			p.set_commit_history(CommitHistory{ kind: .loading }, mut cx)
		}
	}
	p.active_repository = new_repo
	if changed {
		p.update_active_history_sha(mut cx)
		p.reset_branch_state(mut cx)
	}
	p.reopen_commit_buffer(mut cx)
	p.preload_commit_history(mut cx)
	if p.active_tab == .history { p.load_commit_history(mut cx) }
	p.schedule_visible_entries_update(mut cx)
}

pub fn (mut p GitPanel) schedule_visible_entries_update(mut cx PanelContext) {
	if p.update_visible_entries_task != 0 {
		cx.emit(HostEffect{ kind: 'cancel_task', request_id: p.update_visible_entries_task })
	}
	p.update_visible_entries_task = cx.emit(HostEffect{
		kind:     'update_visible_entries_after_delay'
		metadata: {
			'delay_ms': update_debounce.str()
		}
	})
}

pub fn (mut p GitPanel) complete_visible_entries_update(task u64, mut cx PanelContext) {
	if task == p.update_visible_entries_task {
		p.update_visible_entries_task = 0
		p.update_visible_entries(mut cx)
	}
}

pub fn (mut p GitPanel) reopen_commit_buffer(mut cx PanelContext) {
	if p.reopen_commit_buffer_task != 0 { cx.cancel_task(p.reopen_commit_buffer_task) }
	if p.buffer_load.template_task != 0 { cx.cancel_task(p.buffer_load.template_task) }
	p.buffer_load = CommitBufferLoadState{}
	repo := p.repository_snapshot() or {
		p.reopen_commit_buffer_task = 0
		return
	}
	p.reopen_commit_buffer_task = cx.emit(HostEffect{ kind: 'open_commit_buffer', repo_id: repo.id, text: repo.work_directory_abs_path.clone() })
	// Start both external loads together. Do not wait for a template before
	// attaching a shared buffer; older collaboration hosts may never respond.
	template_task := p.load_commit_template(mut cx) or { 0 }
	p.buffer_load = CommitBufferLoadState{ repo_id: repo.id, buffer_task: p.reopen_commit_buffer_task, template_task: template_task }
}

pub fn (mut p GitPanel) complete_commit_buffer(task u64, repo_id u64, buffer Editor, mut cx PanelContext) {
	if task != p.reopen_commit_buffer_task || task != p.buffer_load.buffer_task || p.buffer_load.buffer_ready {
		return
	}
	repo := p.repository_snapshot() or { return }
	if repo.id != repo_id || repo_id != p.buffer_load.repo_id { return }
	buffer_id := if buffer.buffer_id != 0 { buffer.buffer_id } else { buffer.id }
	if p.commit_editor.buffer_id != buffer_id {
		p.commit_editor = commit_message_editor(buffer.text.clone(), p.suggest_commit_message(), &p.project, true, mut cx)
		p.commit_editor.buffer_id = buffer_id
	} else {
		p.commit_editor.text = buffer.text.clone()
	}
	p.commit_message_buffer_subscription = cx.emit(HostEffect{ kind: 'subscribe_commit_buffer_edits', request_id: buffer_id })
	// Restore once and only into an empty buffer, preserving already edited text.
	path := repo.work_directory_abs_path.clone()
	if restored := p.saved_commit_message_snapshot(path.clone()) {
		p.pending_commit_message_restores.delete(path)
		p.amend_pending = restored.amend_pending
		p.original_commit_message = restored.original_message
		if message := restored.message {
			if p.commit_editor.text.trim_space().len == 0 { p.commit_editor.text = message.clone() }
		}
		cx.notify()
	}
	p.buffer_load.buffer_ready = true
	p.apply_pending_commit_template(mut cx)
}

pub fn (mut p GitPanel) fail_commit_buffer(task u64, message string, mut cx PanelContext) {
	if task != p.reopen_commit_buffer_task { return }
	cx.cancel_task(p.buffer_load.template_task)
	p.reopen_commit_buffer_task = 0
	p.buffer_load = CommitBufferLoadState{}
	cx.emit(HostEffect{ kind: 'log.error', message: message })
}

pub fn (mut p GitPanel) receive_commit_template(task u64, repo_id u64, template ?GitCommitTemplate, failure ?string, mut cx PanelContext) {
	if task != p.buffer_load.template_task || repo_id != p.buffer_load.repo_id { return }
	if p.buffer_load.template_applied { return }
	p.buffer_load.template = template
	p.buffer_load.failure = failure
	p.buffer_load.template_ready = true
	p.apply_pending_commit_template(mut cx)
}

fn (mut p GitPanel) apply_pending_commit_template(mut cx PanelContext) {
	if !p.buffer_load.buffer_ready || !p.buffer_load.template_ready || p.buffer_load.template_applied {
		return
	}
	p.buffer_load.template_applied = true
	load := p.buffer_load.clone()
	if message := load.failure {
		// A failed await leaves the preceding template unchanged and only logs.
		cx.emit(HostEffect{ kind: 'log.error', message: message.clone() })
		return
	}
	p.commit_template = load.template
	p.apply_loaded_commit_template()
}

pub fn (mut p GitPanel) apply_loaded_commit_template() {
	if template := p.commit_template_snapshot() {
		if template.template.len > 0 && p.commit_editor.text.trim_space().len == 0 {
			p.commit_editor.text = template.template.clone()
		}
	}
}
