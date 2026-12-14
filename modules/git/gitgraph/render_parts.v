// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.devcontainer

fn label(text string) UiElement { return UiElement{ kind: 'label', text: text.clone() } }

fn muted_label(text string) UiElement {
	return UiElement{
		kind:   'label'
		text:   text.clone()
		styles: {
			'color': 'muted'
			'size':  'small'
		}
	}
}

fn (graph &GitGraph) binding(event string, action string) UiBinding {
	return UiBinding{ event: event.clone(), action: action.clone(), weak: WeakEntity{ id: graph.id, kind: .graph } }
}

fn (graph &GitGraph) button(id string, text string, icon string, action string) UiElement {
	return UiElement{ kind: 'button', id: id.clone(), text: text.clone(), icon: icon.clone(), bindings: [graph.binding('click', action)] }
}

// Rust: git_graph.rs:1926 GitGraph::render_ref_chip
pub fn (graph &GitGraph) render_ref_chip(name string, accent_color Color, is_head bool, commit_idx int, background Color) UiElement {
	chip := UiElement{
		kind:       'chip'
		text:       name.clone()
		icon:       if is_head { 'check' } else { 'git_branch' }
		color:      accent_color
		background: background.blend(accent_color.opacity(if is_head { 0.25 } else { 0.08 }))
		border:     accent_color.opacity(if is_head { 0.5 } else { 0.25 })
		styles:     {
			'label_size': 'small'
			'truncate':   'true'
		}
	}
	return UiElement{
		kind:     'div'
		id:       'git-graph-ref-chip-${commit_idx}-${name}'
		styles:   {
			'min_width': '0'
			'overflow':  'hidden'
		}
		tooltip:  name.clone()
		children: [chip]
		bindings: [UiBinding{ event: 'right_mouse_down', action: 'ref_context_menu', weak: WeakEntity{ id: graph.id, kind: .graph }, text: name.clone(), index: commit_idx }]
	}
}

// Rust: git_graph.rs:1982 GitGraph::render_ref_count_chip
pub fn (graph &GitGraph) render_ref_count_chip(hidden_refs []string, accent_color Color, commit_idx int) UiElement {
	mut tooltip_lines := []string{}
	for name in hidden_refs { tooltip_lines << '- ${name}' }
	return UiElement{
		kind:     'div'
		id:       'git-graph-ref-count-chip-${commit_idx}'
		styles:   {
			'flex':   'none'
			'cursor': 'pointer'
		}
		tooltip:  tooltip_lines.join('\n')
		children: [UiElement{
			kind:   'chip'
			text:   '+${hidden_refs.len}'
			border: accent_color.opacity(0.25)
			styles: {
				'label_size':  'small'
				'label_color': 'muted'
			}
		}]
		bindings: [UiBinding{ event: 'right_mouse_down', action: 'hidden_refs_context_menu', weak: WeakEntity{ id: graph.id, kind: .graph }, strings: hidden_refs.clone(), index: commit_idx }]
	}
}

fn char_boundary(text string, offset int) bool {
	return offset == text.len || (offset >= 0 && offset < text.len && (text[offset] & u8(0xc0)) != u8(0x80))
}

pub fn highlight_ranges(subject string, query string, case_sensitive bool) []TextRange {
	mut ranges := []TextRange{}
	if query == '' { return ranges }
	haystack := if case_sensitive {
		subject.clone()
	} else {
		devcontainer.unicode_lowercase(subject)
	}
	needle := if case_sensitive { query.clone() } else { devcontainer.unicode_lowercase(query) }
	mut offset := 0
	for offset <= haystack.len {
		relative := haystack[offset..].index(needle) or { break }
		start := offset + relative
		end := start + needle.len
		if case_sensitive || (char_boundary(subject, start) && char_boundary(subject, end)) {
			ranges << TextRange{start, end}
		}
		offset = end
	}
	return ranges
}

// Rust: git_graph.rs:2046 GitGraph::render_table_rows
pub fn (graph &GitGraph) render_table_rows(start int, end int, mut cx Host) [][]UiElement {
	repository := graph.get_repository(cx)
	height := row_height(cx)
	// Prefetch outside the viewport to avoid fetches while scrolling.
	if repo := repository {
		lo := imax(start - 100, 0)
		hi := imin(end + 100, imax(graph.graph_data.commits.len - 1, 0))
		if lo <= hi {
			for commit in graph.graph_data.commits[lo..hi] {
				cx.fetch_commit(repo.id, commit.data.sha, false)
			}
		}
	}
	mut rows := [][]UiElement{}
	for idx in start .. end {
		if idx < 0 || idx >= graph.graph_data.commits.len || graph.get_repository(cx) == none {
			rows << [UiElement{ kind: 'div', bounds: Bounds{ height: height } },
				UiElement{ kind: 'div', bounds: Bounds{ height: height } },
				UiElement{ kind: 'div', bounds: Bounds{ height: height } },
				UiElement{ kind: 'div', bounds: Bounds{ height: height } }]
			continue
		}
		repo := graph.get_repository(cx) or { continue }
		commit := graph.graph_data.commits[idx].clone()
		data := cx.fetch_commit(repo.id, commit.data.sha, false)
		short_sha := commit.data.sha[..imin(7, commit.data.sha.len)].clone()
		mut formatted := ''
		mut subject := 'Loading…'
		mut author_name := ''
		mut author_email := ''
		if data.kind == .loaded {
			subject = data.data.subject.clone()
			author_name = data.data.author_name.clone()
			author_email = data.data.author_email.clone()
			formatted = format_timestamp(data.data.commit_timestamp, cx.settings.date_style, cx)
		}
		selected := index_is(graph.selected_entry_idx, idx)
		matched := commit.data.sha in graph.search_state.matches
		mut subject_label := table_column_label(subject.clone(), selected)
		if matched {
			subject_label.kind = 'highlighted_label'
			if graph.search_state.state.kind == .confirmed {
				subject_label.ranges = highlight_ranges(subject, graph.search_state.state.query, graph.search_state.case_sensitive)
			}
		}
		mut avatar := UiElement{
			kind:   'commit_avatar'
			text:   commit.data.sha.clone()
			styles: {
				'size':  '16'
				'email': author_email.clone()
			}
		}
		if remote := repo.remote {
			avatar.styles['provider'] = remote.provider.clone()
			avatar.styles['owner'] = remote.owner.clone()
			avatar.styles['repo'] = remote.repo.clone()
		}
		rows << [
			UiElement{
				kind:     'div'
				id:       'commit-subject-${idx}'
				styles:   {
					'overflow': 'hidden'
				}
				children: [UiElement{
					kind:     'h_flex'
					styles:   {
						'gap':      '2'
						'overflow': 'hidden'
					}
					children: [subject_label]
				}]
			},
			table_column_label(formatted, selected),
			UiElement{
				kind:     'h_flex'
				id:       'commit-author-${idx}'
				styles:   {
					'items':    'center'
					'gap':      '1.5'
					'overflow': 'hidden'
				}
				children: [
					avatar,
					table_column_label(author_name, selected),
				]
			},
			table_column_label(short_sha, selected),
		]
	}
	return rows
}

fn table_column_label(text string, selected bool) UiElement {
	mut result := UiElement{
		kind:   'label'
		text:   text.clone()
		styles: {
			'truncate': 'true'
		}
	}
	if !selected { result.styles['color'] = 'muted' }
	return result
}

// Rust: git_graph.rs:2920 GitGraph::render_search_bar
pub fn (graph &GitGraph) render_search_bar(mut cx Host) UiElement {
	mut editor := UiElement{ kind: 'editor', entity_id: graph.search_state.editor, text: graph.search_state.text.clone(), bindings: [graph.binding('text_changed', 'search_text_changed')] }
	if lease := cx.retain(graph.search_state.editor) { editor.strong_dependencies << lease }
	mut case_button := graph.button('git-graph-search-case-sensitive', '', 'case_sensitive', 'click_case_sensitive')
	if lease := cx.retain(graph.search_state.focus_id) { case_button.strong_dependencies << lease }
	case_button.selected = graph.search_state.case_sensitive
	case_button.tooltip = 'Match Case Sensitivity'
	case_button.styles = {
		'shape':         'square'
		'action':        'ToggleCaseSensitive'
		'tooltip_focus': '${graph.search_state.focus_id}'
	}
	mut previous := graph.button('git-graph-search-prev', '', 'chevron_left', 'select_previous_match')
	if lease := cx.retain(graph.focus_id) { previous.strong_dependencies << lease }
	previous.disabled = graph.search_state.matches.len == 0
	previous.tooltip = 'Select Previous Match'
	previous.styles = {
		'shape':         'square'
		'icon_size':     'small'
		'action':        'SelectPreviousMatch'
		'tooltip_focus': '${graph.focus_id}'
	}
	mut next := graph.button('git-graph-search-next', '', 'chevron_right', 'select_next_match')
	if lease := cx.retain(graph.focus_id) { next.strong_dependencies << lease }
	next.disabled = graph.search_state.matches.len == 0
	next.tooltip = 'Select Next Match'
	next.styles = {
		'shape':         'square'
		'icon_size':     'small'
		'action':        'SelectNextMatch'
		'tooltip_focus': '${graph.focus_id}'
	}
	selected := if index := graph.search_state.selected_index { index + 1 } else { 0 }
	mut counter := UiElement{
		kind:     'h_flex'
		styles:   {
			'gap': '1.5'
		}
		children: [UiElement{
			kind:   'label'
			text:   '${selected}/${graph.search_state.matches.len}'
			styles: {
				'size':  'small'
				'color': if graph.search_state.matches.len == 0 { 'disabled' } else { 'default' }
			}
		}]
	}
	if graph.search_state.state.kind == .confirmed && !graph.search_state.state.ready {
		counter.children << UiElement{
			kind:   'icon'
			icon:   'arrow_circle'
			styles: {
				'color':          'accent'
				'size':           'small'
				'rotate_seconds': '2'
			}
		}
	}
	return UiElement{
		kind:     'h_flex'
		styles:   {
			'key_context':   'GitGraphSearchBar'
			'tab_index':     '1'
			'tab_group':     'true'
			'tab_stop':      'false'
			'width':         'full'
			'padding':       '1.5'
			'gap':           '1.5'
			'border_bottom': '1'
		}
		border:   cx.border_variant
		children: [
			UiElement{
				kind:       'h_flex'
				entity_id:  graph.search_state.focus_id
				styles:     {
					'height':    '8'
					'flex':      '1'
					'min_width': '0'
					'padding_x': '1.5'
					'gap':       '1'
					'border':    '1'
					'rounded':   'md'
					'tab_index': '1'
					'tab_stop':  'true'
				}
				background: cx.toolbar_background
				border:     cx.border_variant
				bindings:   [graph.binding('action:Confirm', 'confirm_search')]
				children:   [
					editor,
					case_button,
				]
			},
			UiElement{
				kind:     'h_flex'
				styles:   {
					'min_width': '64'
					'gap':       '1'
				}
				children: [
					previous,
					next,
					counter,
				]
			},
		]
	}
}

// Rust: git_graph.rs:3063 GitGraph::render_loading_spinner
pub fn (graph &GitGraph) render_loading_spinner() UiElement {
	return UiElement{
		kind:   'icon'
		icon:   'load_circle'
		styles: {
			'size':           'text_large_rems'
			'color':          'accent'
			'rotate_seconds': '3'
		}
	}
}

fn status_rank(status FileChangeStatus) int {
	return match status {
		.added { 0 }
		.modified { 1 }
		.deleted { 2 }
	}
}

fn (graph &GitGraph) copy_feedback_button(id string, key string, text string, initial_icon string, initial_tooltip string, copied_tooltip string, cx &Host) UiElement {
	copied := graph.copied_states[key] or { CopiedState{} }
	is_copied := copied.is_copied(cx.now_ms)
	return UiElement{
		kind:         'button'
		id:           id.clone()
		text:         text.clone()
		icon:         if is_copied { 'check' } else { initial_icon.clone() }
		tooltip:      if is_copied { copied_tooltip.clone() } else { initial_tooltip.clone() }
		tooltip_meta: text.clone()
		styles:       {
			'icon_size':  'small'
			'icon_color': if is_copied { 'success' } else { 'muted' }
			'label_size': 'small'
			'truncate':   'true'
			'color':      'muted'
		}
		bindings:     [UiBinding{ event: 'click', action: 'copy_feedback', path: key.clone(), text: text.clone(), weak: WeakEntity{ id: graph.id, kind: .graph } }]
	}
}

// Rust: git_graph.rs:3072 GitGraph::render_commit_detail_panel
pub fn (graph &GitGraph) render_commit_detail_panel(mut cx Host) UiElement {
	selected := graph.selected_entry_idx or { return UiElement{ kind: 'empty' } }
	if selected < 0 || selected >= graph.graph_data.commits.len {
		return UiElement{ kind: 'empty' }
	}
	commit := graph.graph_data.commits[selected].clone()
	repo := graph.get_repository(cx) or { return UiElement{ kind: 'empty' } }
	data := cx.fetch_commit(repo.id, commit.data.sha, false)
	full_sha := commit.data.sha.clone()
	short_sha := full_sha[..imin(7, full_sha.len)].clone()
	color := if commit.color_idx >= 0 && commit.color_idx < cx.accents.len {
		cx.accents[commit.color_idx]
	} else if cx.accents.len > 0 {
		cx.accents[0]
	} else {
		Color{ a: 0 }
	}
	author_name := if data.kind == .loaded { data.data.author_name.clone() } else { 'Loading…' }
	author_email := if data.kind == .loaded { data.data.author_email.clone() } else { '' }
	date := if data.kind == .loaded {
		format_timestamp(data.data.commit_timestamp, .absolute, cx)
	} else {
		''
	}
	mut avatar := UiElement{
		kind:   'commit_avatar'
		text:   full_sha.clone()
		styles: {
			'size':  '32'
			'email': author_email.clone()
		}
	}
	if remote := repo.remote {
		avatar.styles['provider'] = remote.provider.clone()
		avatar.styles['owner'] = remote.owner.clone()
		avatar.styles['repo'] = remote.repo.clone()
	}
	mut changed := []ChangedFileEntry{}
	if diff := graph.selected_commit_diff {
		for file in diff.files { changed << changed_file_from_commit_file(&file) }
	}
	if !graph.changed_files_view_mode.is_tree() {
		// Stable insertion ordering matches Rust sort_by_key for equal statuses.
		for index in 1 .. changed.len {
			mut j := index
			for j > 0 && status_rank(changed[j].status) < status_rank(changed[j - 1].status) {
				tmp := changed[j - 1].clone()
				changed[j - 1] = changed[j].clone()
				changed[j] = tmp
				j--
			}
		}
	}
	tree := if graph.changed_files_view_mode.is_tree() {
		build_changed_file_tree_entries(changed.clone(), graph.changed_files_expanded_dirs)
	} else {
		[]ChangedFileTreeEntry{}
	}
	snapshot := ChangedFilesListSnapshot{ is_tree: graph.changed_files_view_mode.is_tree(), flat: changed.clone(), tree: tree.clone(), commit_sha: full_sha.clone(), repository: WeakEntity{ id: repo.native_id, kind: .repository }, workspace: graph.workspace, graph: WeakEntity{ id: graph.id, kind: .graph } }
	count := changed.len
	stats := graph.selected_commit_diff_stats or { DiffStats{} }
	mut toggle := graph.button('toggle-changed-files-view', '', 'list_tree', 'toggle_changed_files_view')
	toggle.selected = graph.changed_files_view_mode.is_tree()
	toggle.tooltip = if toggle.selected { 'Show Flat View' } else { 'Show Tree View' }
	toggle.styles = {
		'icon_size': 'small'
		'action':    'ToggleChangedFilesView'
	}
	mut close := graph.button('close-detail', '', 'close', 'close_detail')
	if lease := cx.retain(graph.focus_id) { close.strong_dependencies << lease }
	close.tooltip = 'Close Details Panel'
	close.styles = {
		'position':      'absolute'
		'top':           '2'
		'right':         '2'
		'icon_size':     'small'
		'action':        'Cancel'
		'tooltip_focus': '${graph.focus_id}'
	}
	mut disclosure := graph.button('toggle-commit-metadata', '', 'disclosure', 'toggle_commit_metadata')
	disclosure.selected = !graph.commit_details_metadata_collapsed
	disclosure.tooltip = if graph.commit_details_metadata_collapsed {
		'Show Commit Details'
	} else {
		'Hide Commit Details'
	}
	disclosure.styles = {
		'position': 'absolute'
		'top':      '2'
		'left':     '2'
	}
	mut metadata := UiElement{
		kind:     'v_flex'
		styles:   {
			'position': 'relative'
			'width':    'full'
			'padding':  '2'
			'gap':      '2'
		}
		children: [close, disclosure]
	}
	if graph.commit_details_metadata_collapsed {
		metadata.children << UiElement{
			kind:     'h_flex'
			styles:   {
				'width':     'full'
				'padding_x': '6'
				'gap':       '1'
				'justify':   'center'
				'overflow':  'hidden'
			}
			children: [
				UiElement{
					kind:   'label'
					text:   author_name
					styles: {
						'size':     'small'
						'truncate': 'true'
					}
				},
				muted_label(short_sha),
			]
		}
	} else {
		metadata.children << UiElement{
			kind:     'v_flex'
			styles:   {
				'padding_y': '1'
				'width':     'full'
				'items':     'center'
			}
			children: [avatar, UiElement{
				kind:   'label'
				text:   author_name
				styles: {
					'margin_top': '1.5'
				}
			}, muted_label(date)]
		}
		if commit.data.ref_names.len > 0 {
			mut refs := UiElement{
				kind:   'h_flex'
				styles: {
					'gap':     '1'
					'wrap':    'true'
					'justify': 'center'
				}
			}
			for name in commit.data.ref_names {
				refs.children << graph.render_ref_chip(name, color, is_head_ref(name.clone(), repo.branch_name), selected, cx.editor_background)
			}
			metadata.children << refs
		}
		mut actions := UiElement{
			kind:   'v_flex'
			styles: {
				'margin_left': '-1'
				'gap':         '1.5'
			}
		}
		if author_email != '' {
			actions.children << graph.copy_feedback_button('author-email-copy', 'author-email-copy', author_email, 'envelope', 'Copy Email', 'Email Copied!', cx)
		}
		actions.children << graph.copy_feedback_button('sha-button', 'sha-copy', full_sha.clone(), 'hash', 'Copy Commit SHA', 'Commit SHA Copied!', cx)
		if remote := repo.remote {
			// URL building belongs to the native hosting provider. No guessed URL is emitted.
			if url := remote.permalink_by_sha[full_sha] {
				actions.children << UiElement{
					kind:     'button'
					id:       'view-on-provider'
					text:     'View on ${remote.provider}'
					icon:     remote.icon.clone()
					tooltip:  'Open In Browser'
					styles:   {
						'icon_size':  'small'
						'icon_color': 'muted'
						'label_size': 'small'
						'truncate':   'true'
						'color':      'muted'
					}
					bindings: [UiBinding{ event: 'click', action: 'open_url', text: url.clone() }]
				}
			}
		}
		metadata.children << actions
	}
	mut list := UiElement{
		kind:          'uniform_list'
		id:            'changed-files-list'
		entity_id:     graph.changed_files_scroll_handle
		index:         if snapshot.is_tree {
			tree.len
		} else {
			changed.len
		}
		styles:        {
			'size':      'full'
			'scrollbar': 'vertical'
		}
		list_snapshot: snapshot
	}
	if lease := cx.retain(graph.changed_files_scroll_handle) { list.strong_dependencies << lease }
	if graph.changed_files_view_mode.is_tree() {
		list.styles['indent_guides'] = 'panel'
		list.styles['indent_step'] = '${tree_indent}'
		list.styles['indent_left_offset'] = 'LIST_ITEM_INDENT_GUIDE_LEFT_OFFSET - 2px'
	}
	changed_label := '${count} Changed ' + if count == 1 { 'File' } else { 'Files' }
	mut view := graph.button('view-commit', 'View Commit', 'git_commit', 'open_selected_commit_view')
	view.styles = {
		'width':        'full'
		'icon_size':    'small'
		'icon_color':   'muted'
		'button_style': 'outlined_ghost'
	}
	return UiElement{
		kind:       'v_flex'
		styles:     {
			'min_width':  '300'
			'height':     'full'
			'flex_basis': '${graph.commit_details_split_state.right_ratio()}'
		}
		background: cx.editor_background
		children:   [
			metadata,
			UiElement{
				kind:   'divider'
				styles: {
					'orientation': 'horizontal'
				}
			},
			graph.render_commit_message(mut cx),
			UiElement{
				kind:   'divider'
				styles: {
					'orientation': 'horizontal'
				}
			},
			UiElement{
				kind:     'v_flex'
				styles:   {
					'min_width': '0'
					'flex':      '1'
					'overflow':  'hidden'
				}
				children: [
					UiElement{
						kind:     'h_flex'
						styles:   {
							'padding':        '2'
							'padding_right':  '3'
							'padding_bottom': '1'
							'gap':            '1'
							'width':          'full'
							'justify':        'between'
						}
						children: [
							UiElement{
								kind:     'h_flex'
								styles:   {
									'gap': '1'
								}
								children: [muted_label(changed_label), UiElement{
									kind:   'divider'
									styles: {
										'orientation': 'vertical'
									}
								}, toggle]
							},
							UiElement{
								kind:   'diff_stat'
								id:     'commit-diff-stat'
								styles: {
									'added':   '${stats.added}'
									'removed': '${stats.removed}'
								}
							},
						]
					},
					UiElement{
						kind:      'div'
						id:        'changed-files-container'
						styles:    {
							'flex':       '1'
							'min_height': '0'
							'scrollbar':  'vertical'
						}
						entity_id: graph.changed_files_scroll_handle
						children:  [list]
					},
				]
			},
			UiElement{
				kind:   'divider'
				styles: {
					'orientation': 'horizontal'
				}
			},
			UiElement{
				kind:     'h_flex'
				styles:   {
					'padding': '1.5'
					'width':   'full'
				}
				children: [view]
			},
		]
	}
}

// Rust: git_graph.rs:4289 GitGraph::render_commit_view_resize_handle
pub fn (graph &GitGraph) render_commit_view_resize_handle(cx &Host) UiElement {
	return UiElement{
		kind:       'div'
		id:         'commit-view-split-resize-container'
		background: cx.border_variant
		styles:     {
			'position':    'relative'
			'height':      'full'
			'flex_shrink': '0'
			'width':       '1'
		}
		children:   [UiElement{
			kind:     'div'
			id:       'commit-view-split-resize-handle'
			styles:   {
				'position':                  'absolute'
				'left':                      '${-resize_handle_width / 2}'
				'width':                     '${resize_handle_width}'
				'height':                    'full'
				'cursor':                    'col_resize'
				'block_mouse_except_scroll': 'true'
			}
			bindings: [graph.binding('click', 'split_double_click'),
				graph.binding('drag:DraggedSplitHandle', 'split_drag')]
		}]
	}
}

// Rust: git_graph.rs:4323 GitGraph::render_commit_message
pub fn (graph &GitGraph) render_commit_message(mut cx Host) UiElement {
	message := graph.selected_commit_message or { return UiElement{ kind: 'empty' } }
	collapsed := graph.commit_details_message_collapsed
	mut disclosure := graph.button('toggle-commit-message', '', 'disclosure', 'toggle_commit_message')
	disclosure.selected = !collapsed
	disclosure.tooltip = if collapsed { 'Show Commit Message' } else { 'Hide Commit Message' }
	// Grid gives Taffy a concrete width for text reflow in this side panel.
	mut result := UiElement{
		kind:     'grid'
		styles:   {
			'width':        'full'
			'padding_y':    '2'
			'padding_left': '2'
			'columns':      '1'
			'gap':          '1'
		}
		children: [UiElement{
			kind:     'h_flex'
			styles:   {
				'width': 'full'
				'gap':   '1'
			}
			children: [disclosure, muted_label('Message')]
		}]
	}
	if !collapsed {
		mut markdown := UiElement{
			kind:      'markdown'
			entity_id: message.markdown
			text:      message.message.clone()
			styles:    {
				'markdown_style': 'editor_hover'
			}
		}
		for id in [message.markdown, message.scroll_handle] {
			if lease := cx.retain(id) { markdown.strong_dependencies << lease }
		}
		result.children << UiElement{
			kind:      'div'
			styles:    {
				'position':  'relative'
				'width':     'full'
				'scrollbar': 'vertical'
			}
			entity_id: message.scroll_handle
			children:  [UiElement{
				kind:      'div'
				id:        'commit-message'
				entity_id: message.scroll_handle
				styles:    {
					'text_size':  'small'
					'width':      'full'
					'max_height': '${cx.markdown_line_height * 12}'
					'overflow_y': 'scroll'
				}
				children:  [markdown]
			}]
		}
	}
	return result
}
