// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Rust: git_panel.rs:7873 GitPanel::render_history_tab
pub fn (p &GitPanel) render_history_tab(mut cx PanelContext) UiElement {
	mut body := UiElement{
		kind:   'column'
		id:     'history-tab-content'
		styles: {
			'flex':     '1'
			'size':     'full'
			'overflow': 'hidden'
		}
	}
	if p.active_repository == none {
		body.children << render_history_placeholder('No repository found')
	} else {
		match p.commit_history.kind {
			.error { body.children << render_history_placeholder('Failed to load commit history') }
			.loading { body.children << render_history_placeholder('Loading Commit History…') }
			.loaded {
				if p.commit_history.entries.len == 0 {
					body.children << render_history_placeholder('No commits yet')
				} else if history := p.render_commit_history(0, p.commit_history.entries.len, mut cx) {
					body.children << history
				} else {
					body.children << render_history_placeholder('Failed to load commits')
				}
			}
		}
	}
	return body
}

// Rust: git_panel.rs:7897 GitPanel::render_history_placeholder
pub fn render_history_placeholder(message string) UiElement {
	return UiElement{
		kind:   'row'
		text:   message
		styles: {
			'flex':    '1'
			'justify': 'center'
			'color':   'muted'
		}
	}
}

// Rust: git_panel.rs:7904 GitPanel::commit_history_entries
pub fn (p &GitPanel) commit_history_entries() []CommitHistoryEntry {
	return if p.commit_history.kind == .loaded {
		p.commit_history.entries.clone()
	} else {
		[]CommitHistoryEntry{}
	}
}

// Rust: git_panel.rs:7911 GitPanel::active_history_entry_index
pub fn (p &GitPanel) active_history_entry_index() ?int {
	sha := p.active_history_sha or { return none }
	if p.commit_history.kind != .loaded { return none }
	for index, entry in p.commit_history.entries { if entry.sha == sha { return index } }
	return none
}

fn valid_git_oid(sha string) bool {
	if sha.len != 40 { return false }
	for ch in sha {
		if !((ch >= `0` && ch <= `9`) || (ch >= `a` && ch <= `f`) || (ch >= `A` && ch <= `F`)) {
			return false
		}
	}
	return true
}

// Rust: git_panel.rs:7918 GitPanel::update_active_history_sha
pub fn (mut p GitPanel) update_active_history_sha(mut cx PanelContext) {
	mut sha := ?string(none)
	if repo := operation_repository_snapshot(&p) {
		if p.workspace.alive && p.workspace.active_item_kind == 'commit' && p.workspace.active_repo_id == ?u64(repo.id) {
			if active := ui_workspace_commit_sha_snapshot(&p) {
				if valid_git_oid(active.clone()) { sha = active.clone() }
			}
		}
	}
	if p.active_history_sha == sha { return }
	p.active_history_sha = sha
	if index := p.active_history_entry_index() { p.focused_history_entry = index }
	cx.notify()
}

// Rust: git_panel.rs:7942 GitPanel::select_next_history_entry
pub fn (mut p GitPanel) select_next_history_entry(mut cx PanelContext) {
	count := if p.commit_history.kind == .loaded { p.commit_history.entries.len } else { 0 }
	if count == 0 { return }
	index := if old := p.focused_history_entry { int_min(old + 1, count - 1) } else { 0 }
	p.focused_history_entry = index
	p.history_keyboard_nav = true
	p.commit_history_scroll_handle.index = index
	cx.emit(HostEffect{ kind: 'scroll_history', index: index, message: 'top' })
	cx.notify()
}

// Rust: git_panel.rs:7958 GitPanel::select_previous_history_entry
pub fn (mut p GitPanel) select_previous_history_entry(mut cx PanelContext) {
	count := if p.commit_history.kind == .loaded { p.commit_history.entries.len } else { 0 }
	if count == 0 { return }
	index := if old := p.focused_history_entry { int_max(old - 1, 0) } else { 0 }
	p.focused_history_entry = index
	p.history_keyboard_nav = true
	p.commit_history_scroll_handle.index = index
	cx.emit(HostEffect{ kind: 'scroll_history', index: index, message: 'top' })
	cx.notify()
}

// Rust: git_panel.rs:7974 GitPanel::open_selected_history_commit
pub fn (p &GitPanel) open_selected_history_commit(mut cx PanelContext) {
	index := p.focused_history_entry or { return }
	if p.commit_history.kind != .loaded || index < 0 || index >= p.commit_history.entries.len {
		return
	}
	repo := p.active_repository or { return }
	cx.emit(HostEffect{ kind: 'open_commit', repo_id: repo.id, workspace_id: p.workspace.id, message: p.commit_history.entries[index].sha.clone() })
}

// Rust: git_panel.rs:7994 GitPanel::deploy_history_context_menu
pub fn (mut p GitPanel) deploy_history_context_menu(position UiPoint, index int, mut cx PanelContext) {
	if p.commit_history.kind != .loaded || index < 0 || index >= p.commit_history.entries.len {
		return
	}
	repo := operation_repository_snapshot(&p) or { return }
	entry := p.commit_history.entries[index].clone()
	// commit_context_menu belongs to another module. Preserve its complete input
	// so the host can create it and return a menu rather than inventing actions.
	menu := UiElement{
		kind: 'external_commit_context_menu'
		data: {
			'sha':          entry.sha.clone()
			'tag_names':    entry.tag_names.join('\n')
			'source':       'git_panel'
			'repo_id':      repo.id.str()
			'workspace_id': p.workspace.id.str()
			'focus_handle': p.focus_handle.str()
		}
	}
	p.focused_history_entry = index
	p.history_keyboard_nav = false
	p.set_context_menu(menu, position, index, mut cx)
}

// Rust: git_panel.rs:8025 GitPanel::activate_changes_tab
pub fn (mut p GitPanel) activate_changes_tab(mut cx PanelContext) {
	p.set_active_tab(.changes, mut cx)
}

// Rust: git_panel.rs:8034 GitPanel::activate_history_tab
pub fn (mut p GitPanel) activate_history_tab(mut cx PanelContext) {
	p.set_active_tab(.history, mut cx)
}

// Rust: git_panel.rs:8043 GitPanel::set_active_tab
pub fn (mut p GitPanel) set_active_tab(tab GitPanelTab, mut cx PanelContext) {
	if p.active_tab == tab { return }
	p.active_tab = tab
	cx.focus(p.activation_focus_handle())
	match tab {
		.history {
			p.cancel_pending_branch_changes(mut cx)
			p.load_commit_history(mut cx)
		}
		.changes {
			p.set_commit_history(CommitHistory{ kind: .loading }, mut cx)
			p.repo_subscriptions.clear()
		}
	}
	cx.notify()
}

// Rust: git_panel.rs:8062 GitPanel::preload_commit_history
pub fn (mut p GitPanel) preload_commit_history(mut cx PanelContext) {
	if !p.project.is_local { return }
	repo := operation_repository_snapshot(&p) or { return }
	source := commit_history_log_source(&repo) or { return }
	// Start the git log fetch before switching to History. The external graph_data
	// contract is idempotent: an already loading/loaded fetch does no further work.
	cx.emit(HostEffect{
		kind:     'repository.graph_data'
		repo_id:  repo.id
		message:  source.value.clone()
		detail:   source.kind.clone()
		metadata: {
			'order':      'date_order'
			'start':      '0'
			'end':        '0'
			'idempotent': 'true'
		}
	})
}

// Rust: git_panel.rs:8083 GitPanel::load_commit_history
pub fn (mut p GitPanel) load_commit_history(mut cx PanelContext) {
	repo := operation_repository_snapshot(&p) or { return }
	if p.repo_subscriptions.len == 0 {
		p.repo_subscriptions << cx.emit(HostEffect{ kind: 'subscribe_repository_history', repo_id: repo.id })
		p.repo_subscriptions << cx.emit(HostEffect{ kind: 'observe_repository', repo_id: repo.id })
	}
	p.fetch_commit_history_entries(mut cx)
}

pub fn (mut p GitPanel) on_history_repository_event(repo_id u64, event string, mut cx PanelContext) {
	repo := operation_repository_snapshot(&p) or { return }
	if repo.id != repo_id { return }
	if event in ['graph', 'tags_changed'] && p.active_tab == .history {
		p.fetch_commit_history_entries(mut cx)
	} else if event == 'observed' {
		cx.notify()
	}
}

// Rust: git_panel.rs:8111 GitPanel::fetch_commit_history_entries
pub fn (mut p GitPanel) fetch_commit_history_entries(mut cx PanelContext) {
	repo := operation_repository_snapshot(&p) or { return }
	source := commit_history_log_source(&repo) or {
		// No HEAD commit at all (unborn/empty repository).
		p.set_commit_history(CommitHistory{ kind: .loaded }, mut cx)
		return
	}
	cx.emit(HostEffect{
		kind:     'repository.graph_data'
		repo_id:  repo.id
		message:  source.value.clone()
		detail:   source.kind.clone()
		metadata: {
			'order':      'date_order'
			'start':      '0'
			'end':        'unbounded'
			'idempotent': 'true'
		}
	})
	p.set_commit_history(commit_history_from_response(repo.history.clone(), repo.history_loading, repo.history_error), mut cx)
}

// Rust: git_panel.rs:8136 GitPanel::set_commit_history
pub fn (mut p GitPanel) set_commit_history(history CommitHistory, mut cx PanelContext) {
	changed := p.commit_history != history
	p.commit_history = history
	// Keep focus in range as history grows or clears, starting from the active
	// commit when nothing is focused yet.
	count := if p.commit_history.kind == .loaded { p.commit_history.entries.len } else { 0 }
	focused := if current := p.focused_history_entry {
		?int(current)
	} else {
		p.active_history_entry_index()
	}
	p.focused_history_entry = if count > 0 {
		if i := focused { ?int(int_min(i, count - 1)) } else { none }
	} else {
		none
	}
	if changed { cx.notify() }
}

// Rust: git_panel.rs:8152 GitPanel::commit_history_log_source
pub fn commit_history_log_source(repo &Repository) ?LogSource {
	head := repo.head_commit or { return none }
	if branch := repo.branch { return LogSource{ kind: 'branch', value: branch.name.clone() } }
	if !valid_git_oid(head.sha.clone()) { return none }
	return LogSource{ kind: 'sha', value: head.sha.clone() }
}

// Rust: git_panel.rs:8165 GitPanel::git_remote
pub fn (p &GitPanel) git_remote(cx &PanelContext) ?GitRemoteSnapshot {
	repo := p.active_repository or { return none }
	remote := repo.remote_origin_url or { repo.remote_upstream_url or { return none } }
	// GitHostingProviderRegistry and parse_git_remote_url are external. The host
	// supplies parsed results; an unknown URL or provider remains None, as in Rust.
	parsed := cx.ui.parsed_remotes[remote] or { return none }
	return parsed.clone()
}

// Rust: git_panel.rs:8177 GitPanel::render_commit_history
pub fn (p &GitPanel) render_commit_history(start int, end int, mut cx PanelContext) ?UiElement {
	if p.commit_history.kind != .loaded { return none }
	repo := p.active_repository or { return none }
	mut ahead_count := 0
	if branch := repo.branch {
		if upstream := branch.upstream {
			if upstream.tracking == .tracked { ahead_count = upstream.ahead }
		}
	}
	mut rows := []UiElement{}
	begin := int_max(0, start)
	stop := int_min(end, p.commit_history.entries.len)
	for index in begin .. int_max(begin, stop) {
		entry := p.commit_history.entries[index].clone()
		sha := entry.sha.clone()
		short := sha[..int_min(7, sha.len)].clone()
		mut subject := 'Loading…'
		mut author := ''
		mut email := ''
		mut timestamp := ''
		if data := repo.commit_details[sha] {
			subject = data.summary.clone()
			author = data.author_name.clone()
			email = data.author_email.clone()
			timestamp = cx.ui.formatted_dates[data.time.str()] or { '' }
		} else {
			cx.emit(HostEffect{ kind: 'repository.fetch_commit_data', repo_id: repo.id, message: sha.clone(), flag: false })
		}
		unpushed := index < ahead_count
		active := p.active_history_sha == ?string(sha.clone())
		focused := p.focused_history_entry == ?int(index)
		context_target := if menu := p.context_menu {
			menu.target_entry_index == ?int(index)
		} else {
			false
		}
		mut title := UiElement{ kind: 'row', children: [ui_label(subject)] }
		for tag in entry.tag_names[..int_min(max_history_tag_chips, entry.tag_names.len)] {
			title.children << UiElement{
				kind:    'chip'
				text:    tag.clone()
				tooltip: if p.context_menu == none {
					tag.clone()
				} else {
					''
				}
				styles:  {
					'truncate': 'true'
				}
			}
		}
		hidden := entry.tag_names.len - max_history_tag_chips
		if hidden > 0 {
			title.children << UiElement{
				kind:    'chip'
				text:    '+${hidden}'
				tooltip: if p.context_menu == none {
					entry.tag_names[max_history_tag_chips..].join(', ')
				} else {
					''
				}
				styles:  {
					'background': 'element_active'
					'opacity':    '0.8'
				}
			}
		}
		if unpushed {
			title.children << UiElement{
				kind:   'icon'
				icon:   'arrow_up'
				styles: {
					'border':     '1'
					'size':       '4'
					'background': 'element_background'
				}
			}
		}
		mut metadata := UiElement{
			kind:     'row'
			children: [UiElement{
				kind:   'commit_avatar'
				data:   {
					'sha':    sha.clone()
					'email':  email
					'remote': if remote := p.git_remote(&cx) { remote.host.clone() } else { '' }
				}
				styles: {
					'size_px': '14'
				}
			}]
		}
		if author != '' {
			metadata.children << ui_label(author)
			metadata.children << ui_label('•')
		}
		if timestamp != '' {
			metadata.children << ui_label(timestamp)
			metadata.children << ui_label('•')
		}
		metadata.children << ui_label(short.clone())
		tooltip := if p.context_menu != none {
			''
		} else if unpushed {
			'View Commit Diff\nContains Unpushed Changes — ${short}'
		} else {
			'View Commit Diff\n${short}'
		}
		rows << UiElement{
			kind:     'column'
			id:       'commit-history-item-${index}'
			action:   'open_history_commit'
			selected: active
			tooltip:  tooltip
			children: [title, metadata]
			data:     {
				'index':       index.str()
				'sha':         sha.clone()
				'mouse_down':  'focus_history_entry'
				'right_click': 'history_context_menu'
				'repo_id':     repo.id.str()
			}
			styles:   {
				'cursor':           'pointer'
				'padding_x':        '2'
				'padding_y':        '1'
				'border':           '1'
				'border_color':     if focused && cx.focused_handle == p.focus_handle && p.history_keyboard_nav {
					'panel_focused_border'
				} else {
					'transparent'
				}
				'background':       if active {
					'element_selected'
				} else if context_target {
					'element_hover'
				} else {
					'transparent'
				}
				'hover_background': 'element_hover'
			}
		}
	}
	return UiElement{
		kind:     'uniform_list'
		id:       'commit_history_list'
		children: rows
		styles:   {
			'size':               'full'
			'vertical_scrollbar': 'true'
		}
		data:     {
			'count':        p.commit_history.entries.len.str()
			'scroll_index': p.commit_history_scroll_handle.index.str()
			'range_start':  begin.str()
		}
	}
}

// Rust: git_panel.rs:8997 GitPanel::load_commit_details
pub fn (p &GitPanel) load_commit_details(sha string, mut cx PanelContext) !u64 {
	repo := p.active_repository or { return error('no active repo') }
	return cx.emit(HostEffect{ kind: 'repository.show_commit', repo_id: repo.id, message: sha })
}

// Rust: git_panel.rs:10036 GitPanel::selected_file_history_target
pub fn (p &GitPanel) selected_file_history_target() ?FileHistoryTarget {
	selected := p.get_selected_entry() or { return none }
	entry := selected.status_entry() or { return none }
	repo := p.active_repository or { return none }
	if !p.has_file_history(&entry) { return none }
	return FileHistoryTarget{ repository: repo.clone(), repo_path: entry.repo_path.clone() }
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }
