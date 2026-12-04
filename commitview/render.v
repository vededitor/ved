module commitview

import encoding.utf8
import math

fn trim_unicode(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && utf8.is_space(runes[start]) { start++ }
	for end > start && utf8.is_space(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

pub fn (view &CommitView) render_shallow_boundary_notice() UiNode {
	repository := view.core.get().repository.snapshot()
	can_fetch := !view.core.get().project.get().via_collab && repository.unshallow_state != .unshallowed
	fetch_in_flight := repository.unshallow_state == .in_progress
	mut buttons := []UiNode{}
	if can_fetch {
		buttons << UiNode{
			kind:       'button'
			id:         'fetch-unshallow'
			label:      if fetch_in_flight {
				'Fetching…'
			} else {
				'Fetch Missing History'
			}
			tooltip:    "Run `git fetch --unshallow` to download the full history, then show this commit's changes."
			action:     'FetchMissingHistory'
			disabled:   fetch_in_flight
			properties: {
				'style': 'filled'
			}
		}
	}
	filtered := view.core.get().options.file_filter != none
	buttons << UiNode{
		kind:       'button'
		id:         'load-shallow-snapshot'
		label:      if filtered {
			'Load File Snapshot'
		} else {
			'Load Full Snapshot'
		}
		tooltip:    if filtered {
			"Show this file's full contents at this commit as added."
		} else {
			'Show every file at this commit as added. This can be slow in large repositories.'
		}
		action:     'LoadShallowSnapshot'
		properties: {
			'style': 'outlined'
		}
	}
	return UiNode{
		kind:       'v_flex'
		properties: {
			'flex_grow': '1'
			'items':     'center'
			'justify':   'center'
			'gap':       '2'
		}
		children:   [
			UiNode{
				kind:       'label'
				label:      'This commit is at the boundary of a shallow clone.'
				properties: {
					'color': 'muted'
				}
			},
			UiNode{
				kind:       'label'
				label:      'Its parent history was not fetched, so the changes it introduced cannot be shown.'
				properties: {
					'color': 'muted'
				}
			},
			UiNode{
				kind:       'h_flex'
				properties: {
					'gap': '2'
				}
				children:   buttons
			},
		]
	}
}

pub fn (view &CommitView) render_commit_avatar(sha &string, size f64) !UiNode {
	render := view.owner.get().avatar
	return render(AvatarRequest{ sha: sha.clone(), email: view.core.get().commit.get().author_email.clone(), remotes: view.core.get().remotes.clone(), size: size })
}

pub fn (view &CommitView) render_header(runtime &Runtime) !UiNode {
	commit := view.core.get().commit.get()
	unix_seconds := if commit.commit_timestamp < i64(-377705116800) || commit.commit_timestamp > i64(253402300799) {
		runtime.now_utc or { return error('UTC clock snapshot unavailable') }
	} else {
		commit.commit_timestamp
	}
	format_timestamp := view.owner.get().timestamp
	date_string := format_timestamp(TimestampRequest{ unix_seconds: unix_seconds, format: 'medium_absolute' })!
	gutter := view.owner.get().gutter
	gutter_width := gutter(GutterRequest{ view_id: view.core.get().id, editor_id: view.editor_core.get().id })!
	avatar_size := 40.0 / 16.0 * runtime.rem_size
	avatar_min_padding := 6.0 / 16.0 * runtime.rem_size
	avatar_container_width := math.max(gutter_width, avatar_size + avatar_min_padding)
	mut clipboard_has_sha := false
	if text := runtime.clipboard { clipboard_has_sha = trim_unicode(&text) == commit.sha }
	message := trim_unicode(&commit.message)
	has_more := message.contains('\n')
	mut author_row := [UiNode{ kind: 'label', label: commit.author_name.clone() }]
	if has_more {
		author_row << UiNode{
			kind:       'disclosure'
			id:         'commit-message-disclosure'
			selected:   view.message_expanded
			tooltip:    if view.message_expanded {
				'Fold Commit Description'
			} else {
				'Expand Commit Description'
			}
			action:     'ToggleCommitDescription'
			properties: {
				'closed_icon': 'expand_vertical'
				'opened_icon': 'fold_vertical'
			}
		}
	}
	avatar := view.render_commit_avatar(&commit.sha, avatar_size)!
	mut header_row := [UiNode{
		kind:     'h_flex'
		children: [
			UiNode{
				kind:       'h_flex'
				properties: {
					'flex':    'none'
					'width':   avatar_container_width.str()
					'justify': 'center'
				}
				children:   [avatar]
			},
			UiNode{
				kind:     'v_flex'
				children: [UiNode{
					kind:       'h_flex'
					properties: {
						'gap': '1'
					}
					children:   author_row
				}, UiNode{
					kind:       'h_flex'
					properties: {
						'gap': '1.5'
					}
					children:   [
						UiNode{
							kind:       'label'
							label:      date_string
							properties: {
								'color': 'muted'
								'size':  'small'
							}
						},
						UiNode{
							kind:       'label'
							label:      '•'
							properties: {
								'color': 'muted'
								'size':  'small'
								'alpha': '0.5'
							}
						},
						UiNode{
							kind:       'label'
							label:      commit.author_email.clone()
							properties: {
								'color': 'muted'
								'size':  'small'
							}
						},
					]
				}]
			},
		]
	}]
	if view.core.get().options.stash == none {
		header_row << UiNode{
			kind:       'button'
			id:         'sha'
			label:      'Commit SHA'
			tooltip:    'Copy Commit SHA'
			metadata:   commit.sha.clone()
			action:     'CopyCommitSha'
			payload:    commit.sha.clone()
			properties: {
				'start_icon':       if clipboard_has_sha { 'check' } else { 'copy' }
				'icon_color':       if clipboard_has_sha { 'success' } else { 'muted' }
				'icon_size':        'small'
				'stop_propagation': 'true'
			}
		}
	}
	mut children := [UiNode{
		kind:       'h_flex'
		properties: {
			'padding_right': '2.5'
			'width':         'full'
			'flex_wrap':     'true'
			'justify':       'between'
		}
		children:   header_row
	}]
	if message_node := view.render_commit_message(avatar_container_width, runtime) {
		children << message_node
	}
	return UiNode{
		kind:       'v_flex'
		properties: {
			'width':         'full'
			'padding_y':     '2.5'
			'gap':           '2'
			'border_bottom': '1'
			'border_color':  'border_variant'
		}
		children:   children
	}
}

pub fn (view &CommitView) render_commit_message(avatar_spacer f64, runtime &Runtime) ?UiNode {
	message := trim_unicode(&view.core.get().commit.get().message)
	if message.len == 0 { return none }
	collapsed := message.contains('\n') && !view.message_expanded
	mut properties := {
		'size':                     'full'
		'text_size':                'small'
		'soft_break_as_hard_break': 'true'
		'markdown_style':           'hover'
	}
	if collapsed {
		properties['height'] = runtime.line_height.str()
		properties['overflow'] = 'hidden'
	} else {
		properties['max_height'] = (runtime.line_height * 12).str()
		properties['overflow_y'] = 'scroll'
		properties['track_scroll'] = view.message_scroll_id.str()
	}
	return UiNode{
		kind:       'h_flex'
		properties: {
			'width':         'full'
			'padding_right': '2.5'
		}
		children:   [
			UiNode{
				kind:       'h_flex'
				properties: {
					'flex':  'none'
					'width': avatar_spacer.str()
				}
			},
			UiNode{
				kind:       'div'
				properties: {
					'relative':               'true'
					'flex':                   '1'
					'min_width':              '0'
					'vertical_scrollbar_for': view.message_scroll_id.str()
				}
				children:   [UiNode{ kind: 'markdown', id: 'commit-message', label: view.message.clone(), properties: properties }]
			},
		]
	}
}

pub fn (view &CommitView) render_view(runtime &Runtime) !UiNode {
	mut children := [view.render_header(runtime)!]
	snapshot := view.core.get().multibuffer.snapshot()
	if snapshot.files.len > 0 {
		children << UiNode{
			kind:       'div'
			properties: {
				'flex_grow': '1'
			}
			children:   [UiNode{
				kind:       'splittable_editor'
				id:         view.editor_core.get().id.str()
				properties: {
					'style':                     view.editor.style.str()
					'hidden_diff_hunk_renderer': 'true'
					'rhs_bookmarks':             'false'
					'rhs_breakpoints':           'false'
					'rhs_diff_review_button':    'true'
				}
			}]
		}
	}
	if view.core.get().is_shallow_boundary { children << view.render_shallow_boundary_notice() }
	return UiNode{
		kind:       'v_flex'
		properties: {
			'key_context': if view.core.get().options.stash != none {
				'StashDiff'
			} else {
				'CommitDiff'
			}
			'action':      'OpenFileAtHead'
			'size':        'full'
			'background':  'editor_background'
		}
		children:   children
	}
}

pub fn (toolbar &CommitViewToolbar) render_toolbar() !UiNode {
	if toolbar.views.len == 0 { return UiNode{ kind: 'div' } }
	mut core := toolbar.views[0].upgrade() or { return UiNode{ kind: 'div' } }
	defer { core.drop() }
	is_stash := core.get().options.stash != none
	additions, deletions := changed_lines(&core)
	mut remote_links := []Permalink{}
	if core.get().remotes.len > 0 {
		permalink := core.get().owner.get().permalink
		remote_links << permalink(PermalinkRequest{ remote: core.get().remotes[0].clone(), sha: core.get().commit.get().sha.clone() })!
	}
	mut children := []UiNode{}
	if additions > 0 || deletions > 0 {
		children << UiNode{
			kind:       'h_flex'
			properties: {
				'gap': '2'
			}
			children:   [
				UiNode{
					kind:       'diff_stat'
					id:         'toolbar-diff-stat'
					properties: {
						'additions': additions.str()
						'deletions': deletions.str()
					}
				},
				UiNode{
					kind:       'divider'
					properties: {
						'orientation': 'vertical'
					}
				},
			]
		}
	}
	children << UiNode{
		kind:       'icon_button'
		id:         'buffer-search'
		tooltip:    'Buffer Search'
		action:     'BufferSearchFind'
		properties: {
			'icon':               'magnifying_glass'
			'icon_size':          'small'
			'tooltip_keybinding': 'BufferSearchFind'
		}
	}
	if !is_stash {
		children << UiNode{
			kind:       'icon_button'
			id:         'show-in-git-graph'
			tooltip:    'Show in Git Graph'
			action:     'OpenGitGraphAtCommit'
			payload:    core.get().commit.get().sha.clone()
			properties: {
				'icon':      'git_graph'
				'icon_size': 'small'
			}
		}
		if remote_links.len > 0 {
			link := remote_links[0].clone()
			children << UiNode{
				kind:       'icon_button'
				id:         'view_on_provider'
				tooltip:    'View on ${link.provider}'
				action:     'OpenUrl'
				payload:    link.url.clone()
				properties: {
					'icon':      link.icon.clone()
					'icon_size': 'small'
				}
			}
		}
	}
	return UiNode{
		kind:       'h_flex'
		properties: {
			'gap': '1'
		}
		children:   children
	}
}

pub fn (mut view CommitView) dispatch(node UiNode, mut runtime Runtime) ! {
	match node.action {
		'ToggleCommitDescription' {
			view.message_expanded = !view.message_expanded
			runtime.notifications++
		}
		'CopyCommitSha' {
			runtime.stopped_propagation = true
			runtime.clipboard = view.commit_sha().clone()
		}
		'OpenFileAtHead' {
			if node.payload.len == 0 {
				view.open_file_at_head_action(mut runtime)
			} else {
				snapshot := view.core.get().multibuffer.snapshot()
				for file in snapshot.files {
					if file.path == node.payload {
						view.open_file_at_head(file.buffer.get().blob.get(), mut runtime)
						break
					}
				}
			}
		}
		'FetchMissingHistory' {
			if node.disabled { return }
			fetch := view.owner.get().fetch_unshallow
			fetch(view.core.get().repository.clone())!
			open_with_options(view.commit_sha().clone(), view.core.get().repository.clone(), view.core.get().options.clone(), false, view.owner.clone(), mut runtime)
		}
		'LoadShallowSnapshot' {
			open_with_options(view.commit_sha().clone(), view.core.get().repository.clone(), view.core.get().options.clone(), true, view.owner.clone(), mut runtime)
		}
		'BufferSearchFind' { runtime.dispatched_actions << 'BufferSearchFind' }
		'OpenGitGraphAtCommit' { runtime.dispatched_actions << 'OpenAtCommit:${node.payload}' }
		'OpenUrl' { runtime.opened_urls << node.payload.clone() }
		else { return error('Unknown commit view action: ${node.action}') }
	}
}
