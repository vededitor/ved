// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub struct StateErasedEditorHandle implements IClone {
pub:
	editor_id u64
}

// editor.rs:1821-1939. Shared Rust entities become explicit IDs plus owned
// snapshots. Cloning an editor preserves its buffer ID, as an Arc clone does.
pub fn Editor.single_line(mut window EditorWindow, mut cx EditorContext) Editor {
	return Editor.new_editor(EditorMode{ kind: .single_line }, BufferSnapshot{}, none, mut window, mut cx)
}

pub fn (editor &Editor) erased() StateErasedEditorHandle {
	return StateErasedEditorHandle{ editor_id: editor.id }
}

pub fn Editor.multi_line(mut window EditorWindow, mut cx EditorContext) Editor {
	return Editor.new_editor(EditorMode{ kind: .full }, BufferSnapshot{}, none, mut window, mut cx)
}

pub fn Editor.auto_height(min_lines int, max_lines int, mut window EditorWindow, mut cx EditorContext) Editor {
	return Editor.new_editor(EditorMode{ kind: .auto_height, min_lines: min_lines, max_lines: max_lines }, BufferSnapshot{}, none, mut window, mut cx)
}

pub fn Editor.auto_height_unbounded(min_lines int, mut window EditorWindow, mut cx EditorContext) Editor {
	return Editor.new_editor(EditorMode{ kind: .auto_height, min_lines: min_lines }, BufferSnapshot{}, none, mut window, mut cx)
}

pub fn Editor.for_buffer(buffer BufferSnapshot, project ?u64, mut window EditorWindow, mut cx EditorContext) Editor {
	return Editor.new_editor(EditorMode{ kind: .full }, BufferSnapshot{ ...buffer, singleton: true }, project, mut window, mut cx)
}

pub fn Editor.for_multibuffer(buffer BufferSnapshot, project ?u64, mut window EditorWindow, mut cx EditorContext) Editor {
	return Editor.new_editor(EditorMode{ kind: .full }, buffer, project, mut window, mut cx)
}

pub fn (editor &Editor) clone_editor(mut window EditorWindow, mut cx EditorContext) Editor {
	mut cloned := Editor.new_editor(editor.mode, editor.buffer.snapshot(), editor.project_id, mut window, mut cx)
	cloned.display = DisplaySnapshot{ ...editor.display, buffer: cloned.buffer.snapshot() }
	cloned.state_request('editor.folds_did_change', {}, mut cx)
	cloned.selections = editor.selections.clone()
	cloned.scroll = editor.scroll
	cloned.state.searchable = editor.state.searchable
	cloned.read_only = editor.read_only
	cloned.events.enable_mouse_wheel_zoom = editor.events.enable_mouse_wheel_zoom
	cloned.events.enable_lsp_data = editor.events.enable_lsp_data
	cloned.events.needs_initial_lsp_refresh = editor.events.enable_lsp_data
	cloned.events.enable_runnables = editor.events.enable_runnables
	cloned.events.enable_code_lens = editor.events.enable_code_lens
	if tab_state := editor.state.bookmarks_tab_state {
		cloned.state.bookmarks_tab_state = tab_state
		cloned.state_request('bookmarks.set_tab_state', {
			'tab_state': tab_state.str()
		}, mut cx)
	}
	return cloned
}

pub fn Editor.new_editor(mode EditorMode, buffer BufferSnapshot, project ?u64, mut window EditorWindow, mut cx EditorContext) Editor {
	return Editor.new_internal(mode, buffer, project, none, mut window, mut cx)
}

// editor.rs:2012-2758
pub fn Editor.new_internal(mode EditorMode, buffer BufferSnapshot, project ?u64, display_map ?DisplaySnapshot, mut window EditorWindow, mut cx EditorContext) Editor {
	assert display_map == none || mode.kind == .minimap, 'Providing a display map for a new editor is only intended for the minimap and might have unintended side effects otherwise!'
	has_display_map := display_map != none
	full := mode.kind == .full
	minimap := mode.kind == .minimap
	single := mode.kind == .single_line
	settings := cx.state_host.settings
	id := cx.allocate_id()
	focus_handle := cx.allocate_id()
	mut owned_buffer := buffer.snapshot()
	if owned_buffer.id == 0 { owned_buffer.id = id }
	mut state := StateState{
		completion_provider_id:         project
		semantics_provider_id:          project
		collaboration_hub_id:           project
		diagnostics_max_severity:       if full { settings.diagnostics_max_severity } else { 'off' }
		show_inline_diagnostics:        settings.inline_diagnostics_enabled
		show_local_selections:          true
		show_horizontal_scrollbar:      full
		show_vertical_scrollbar:        full
		offset_content:                 !single
		breadcrumbs_visibility:         BreadcrumbsVisibility.from_settings(cx)
		show_gutter:                    full
		disable_expand_excerpt_buttons: !full
		searchable:                     !minimap
		cursor_visible:                 true
		cursor_shape:                   settings.cursor_shape
		cursor_blink_enabled:           settings.cursor_blink && !minimap
		autoindent_mode:                StateAutoindent{ kind: .each_line }
		input_enabled:                  !minimap
		expects_character_input:        !minimap
		use_modal_editing:              full
		use_autoclose:                  true
		use_auto_surround:              true
		use_selection_highlight:        true
		menu_edit_predictions_policy:   'by_provider'
		edit_prediction_settings:       'disabled'
		git_blame_inline_enabled:       full && settings.inline_blame_enabled
	}
	if single { state.soft_wrap_mode_override = 'none' }
	if !full { state.show_line_numbers = false }
	if single || minimap { state.show_indent_guides = false }
	if !minimap {
		state.buffer_serialization = StateSerialization{ restore_unsaved_buffers: settings.restore_unsaved_buffers }
	}
	if project_id := project {
		state.code_action_providers << project_id
		if full {
			state.bookmark_store_id = project_id
			state.breakpoint_store_id = project_id
		}
	}
	anchor := owned_buffer.anchor_before(0)
	mut editor := Editor{
		id:           id
		mode:         mode
		buffer:       owned_buffer
		display:      display_map or { DisplaySnapshot{ buffer: owned_buffer.snapshot() } }
		selections:   [Selection{ id: 0, start: anchor, end: anchor }]
		project_id:   project
		focus_handle: focus_handle
		read_only:    minimap
		state:        state
	}
	editor.initialize_events()
	editor.initialize_events_settings(cx)
	editor.events.navigation_history_enabled = false
	if !has_display_map {
		editor.state_request('display.create', {
			'font_family':                      window.text_style.font_family
			'font_size':                        window.text_style.font_size.str()
			'wrap_width':                       'none'
			'file_header_height':               '2'
			'excerpt_header_height':            '1'
			'fold_placeholder_text':            '⋯'
			'fold_placeholder_constrain_width': 'false'
			'fold_placeholder_merge_adjacent':  'true'
			'fold_placeholder_callback':        'state_activate_fold_placeholder'
			'diagnostics_max_severity':         editor.state.diagnostics_max_severity
		}, mut cx)
	}
	editor.state_request('blink.create', {
		'interval_ms': '500'
		'enabled':     editor.state.cursor_blink_enabled.str()
	}, mut cx)
	editor.state_request('focus.create', {
		'retained': single.str()
		'handle':   focus_handle.str()
	}, mut cx)
	if full && project != none {
		editor.state.subscriptions << ['project:state_on_project_event',
			'task_inventory:state_task_inventory_changed', 'breakpoint_store:state_on_breakpoint_event',
			'bookmark_store:notify', 'git_store:state_on_git_event']
	}
	if !minimap {
		editor.state.subscriptions << ['focus:handle_focus', 'focus_in:handle_focus_in',
			'focus_out:handle_focus_out', 'blur:handle_blur', 'pending_input:observe_pending_input',
			'buffer:observe', 'buffer:event', 'display:observe', 'blink:notify',
			'settings:settings_changed', 'theme:theme_changed', 'font_size:notify']
	}
	if project != none {
		editor.state.load_diff_task = editor.state_request('git.update_uncommitted_diff', {
			'buffers': editor.state_all_buffer_ids().map(it.str()).join(',')
		}, mut cx)
	}
	if minimap {
		editor.state.initialization_ready = true
		return editor
	}
	editor.events.applicable_language_settings = editor.fetch_applicable_language_settings()
	editor.events.accent_data = editor.fetch_accent_data(cx)
	if editor.state.breakpoint_store_id != none {
		editor.state.subscriptions << 'breakpoint_store:notify'
	}
	editor.state.subscriptions << 'editor:state_on_editor_event'
	if project != none {
		editor.state.subscriptions << 'debug_sessions:state_on_new_debug_session'
		for session in cx.state_host.debug_sessions {
			editor.state.subscriptions << 'debug_session:${session}:on_debug_session_event'
		}
	}
	// skip adding the initial selection to selection history
	editor.selection_history.mode = .skipping
	editor.state.pending_selection = none
	editor.state_request('editor.end_initial_selection', {
		'history': 'skipping'
	}, mut cx)
	editor.selection_history.mode = .normal
	editor.state_request('scroll.show_scrollbars', {}, mut cx)
	editor.state_request('jsx.refresh_enabled_in_any_buffer', {}, mut cx)
	if full {
		editor.state_request('scroll.set_global_auto_hide', {
			'value': cx.state_host.should_auto_hide_scrollbars.str()
		}, mut cx)
		if editor.state.git_blame_inline_enabled {
			editor.state_request('git_blame.start_inline', {
				'force': 'false'
			}, mut cx)
		}
		editor.go_to_active_debug_line(mut window, mut cx)
		editor.create_minimap(mut window, mut cx)
		editor.events.colors_enabled = true
		editor.events.use_document_folding_ranges = true
		editor.events.inlay_hints_enabled = true
		editor.events.code_lens_inline = editor.events.enable_code_lens && settings.inline_code_lens
		if editor.buffer.singleton { editor.register_buffer(editor.buffer.id, mut cx) }
		editor.report_editor_event(EventReport{ kind: .opened }, none, mut cx)
	}
	for subscription in editor.state.subscriptions {
		editor.state_request('host.subscribe', {
			'subscription': subscription
		}, mut cx)
	}
	editor.state.initialization_ready = true
	return editor
}

fn (editor &Editor) state_all_buffer_ids() []u64 {
	if editor.buffer.singleton { return [editor.buffer.id] }
	mut ids := []u64{}
	for excerpt in editor.buffer.excerpts {
		if excerpt.buffer_id !in ids { ids << excerpt.buffer_id }
	}
	return ids
}

pub fn (mut editor Editor) state_activate_fold_placeholder(range AnchorRange, mouse_down bool, mut cx EditorContext) {
	if !mouse_down {
		cx.request(EditorRequest{
			editor_id: editor.id
			kind:      'display.unfold_ranges'
			ranges:    [range]
			payload:   {
				'inclusive':  'true'
				'autoscroll': 'false'
			}
		})
	}
	editor.state_request('window.stop_propagation', {}, mut cx)
}

pub fn (mut editor Editor) state_on_new_debug_session(session_id u64, mut cx EditorContext) {
	editor.state.subscriptions << 'debug_session:${session_id}:on_debug_session_event'
	editor.state_request('host.subscribe', {
		'subscription': editor.state.subscriptions.last()
	}, mut cx)
}

pub fn (mut editor Editor) state_on_project_event(event StateProjectEvent, mut window EditorWindow, mut cx EditorContext) {
	match event.kind {
		'remote_id_changed', 'reshared', 'host_reshared' {
			if event.kind != 'remote_id_changed' || event.shared {
				editor.state_request('editor.republish_active_selections', {}, mut cx)
			}
		}
		'refresh_code_lens' { editor.state_request('lsp.refresh_code_lenses', {}, mut cx) }
		'refresh_document_colors' {
			editor.state_request('lsp.refresh_document_colors', {}, mut cx)
		}
		'refresh_document_links' { editor.state_request('lsp.refresh_document_links', {}, mut cx) }
		'refresh_document_highlights' {
			editor.refresh_document_highlights_for_server(event.server_id, mut cx)
		}
		'refresh_folding_ranges' { editor.state_request('lsp.refresh_folding_ranges', {}, mut cx) }
		'refresh_document_symbols' {
			editor.state_request('lsp.refresh_document_symbols', {}, mut cx)
		}
		'refresh_inlay_hints' {
			editor.state_request('lsp.refresh_inlay_hints', {
				'reason':    'refresh_requested'
				'server_id': (event.server_id or { 0 }).str()
			}, mut cx)
		}
		'refresh_semantic_tokens' {
			editor.state_request('lsp.refresh_semantic_tokens', {
				'force': 'true'
			}, mut cx)
		}
		'language_server_removed' {
			editor.events.registered_buffers.clear()
			editor.register_visible_buffers(mut cx)
			editor.state_request('lsp.invalidate_semantic_tokens', {}, mut cx)
			editor.state_request('lsp.refresh_runnables', {}, mut cx)
			editor.update_lsp_data(none, mut cx)
			editor.state_request('lsp.refresh_inlay_hints', {
				'reason': 'server_removed'
			}, mut cx)
			editor.refresh_document_highlights(mut cx)
		}
		'snippet_edit' {
			// todo(lw): Non singletons
			if editor.buffer.singleton && editor.buffer.id == event.buffer_id && (window.focused_handle or { 0 }) == editor.focus_handle {
				for edit in event.snippet_edits {
					range := OffsetRange{ start: state_lsp_point_to_offset(&editor.buffer, edit.range.start, .left), end: state_lsp_point_to_offset(&editor.buffer, edit.range.end, .right) }
					editor.insert_snippet([range], edit.snippet, mut window, mut cx) or { continue }
				}
			}
		}
		'language_server_buffer_registered' {
			if event.buffer_id in editor.state_all_buffer_ids() {
				editor.register_buffer(event.buffer_id, mut cx)
				editor.state_request('lsp.refresh_runnables', {
					'buffer_id': event.buffer_id.str()
				}, mut cx)
				editor.state_request('lsp.invalidate_semantic_tokens', {
					'buffer_id': event.buffer_id.str()
				}, mut cx)
				editor.update_lsp_data(event.buffer_id, mut cx)
				editor.state_request('lsp.refresh_inlay_hints', {
					'reason': 'language_server_registered'
				}, mut cx)
				editor.state_request('editor.refresh_linked_ranges', {}, mut cx)
				editor.state_request('code_actions.refresh_for_selection', {}, mut cx)
				editor.refresh_document_highlights(mut cx)
			}
		}
		'entry_renamed', 'workspace_edit_applied' {
			if workspace := editor.workspace_id {
				if (cx.state_host.active_editor_id or { 0 }) == editor.id {
					if event.kind == 'entry_renamed' {
						for pane in cx.state_host.workspace_editors {
							if pane.pane_id != editor.id {
								editor.state_request('workspace.rename_navigation_item', {
									'pane_id':       pane.pane_id.str()
									'project_path':  event.new_project_path
									'absolute_path': event.new_abs_path
								}, mut cx)
							}
						}
					}
					title := if event.kind == 'entry_renamed' { 'Rename' } else { 'LSP Edit' }
					editor.open_transaction_for_hidden_buffers(workspace, event.transaction, title, mut window, mut cx)
				}
			}
		}
		else {}
	}
}

pub fn (mut editor Editor) state_task_inventory_changed(mut window EditorWindow, mut cx EditorContext) {
	editor.state_request('lsp.refresh_runnables', {}, mut cx)
}

pub fn (mut editor Editor) state_on_breakpoint_event(kind string, mut window EditorWindow, mut cx EditorContext) {
	match kind {
		'clear_debug_lines' {
			editor.clear_row_highlights('active_debug_line')
			editor.refresh_inline_values(mut cx)
		}
		'set_debug_line' {
			if editor.go_to_active_debug_line(mut window, mut cx) {
				editor.state_request('window.stop_propagation', {}, mut cx)
			}
			editor.refresh_inline_values(mut cx)
		}
		else {}
	}
}

pub fn (mut editor Editor) state_on_git_event(kind string, repository_id ?u64, mut cx EditorContext) {
	if kind !in ['repository_added', 'diff_base_changed'] { return }
	mut buffers := editor.state_all_buffer_ids()
	if kind == 'diff_base_changed' {
		if id := repository_id {
			buffers = buffers.filter(cx.state_host.buffer_repositories[it] == id)
		}
	}
	if buffers.len == 0 { return }
	task := editor.state_request('git.update_uncommitted_diff', {
		'buffers': buffers.map(it.str()).join(',')
		'detach':  (kind == 'diff_base_changed' && repository_id != none).str()
	}, mut cx)
	if kind != 'diff_base_changed' || repository_id == none { editor.state.load_diff_task = task }
}

pub fn (mut editor Editor) state_on_editor_event(kind string, local bool, mut window EditorWindow, mut cx EditorContext) {
	if kind == 'scroll_position_changed' {
		if local {
			editor.state.signature_help_visible = false
			editor.state.inline_blame_popover = false
			editor.state_request('signature_help.hide', {
				'reason': 'escape'
			}, mut cx)
			editor.state_request('blame.hide_popover', {
				'cancel': 'true'
			}, mut cx)
			if mut serialization := editor.state.buffer_serialization {
				serialization.scroll_row = editor.buffer.offset_to_point(editor.buffer.resolve_anchor(editor.scroll.anchor)).row
				serialization.scroll_offset = StateSize{ width: editor.scroll.offset_x, height: editor.scroll.offset_y }
				editor.state.buffer_serialization = serialization
			}
		}
		editor.update_data_on_scroll(true, mut cx)
		display := editor.display_snapshot(mut cx)
		editor.refresh_sticky_headers(display, mut cx)
	} else if kind == 'edited' && !cx.state_host.settings.vim_mode {
		mut positions := []Anchor{}
		for selection in editor.selections {
			positions << editor.buffer.anchor_before(editor.buffer.resolve_anchor(selection.head()))
		}
		mut pop := false
		if editor.change_list.changes.len > 0 {
			previous := editor.change_list.changes.last().locations()
			pop = previous.len == positions.len
			if pop {
				for i, anchor in previous {
					if editor.display.display_point_for_anchor(anchor).row != editor.display.display_point_for_anchor(positions[i]).row {
						pop = false
						break
					}
				}
			}
		}
		editor.change_list.push_to_change_list(positions, pop)
	}
}

// editor.rs:2990-3094. Project creation is asynchronous; completion preserves
// the language-detection and pane insertion decisions made in the Rust closure.
pub fn Editor.new_file(workspace_id u64, project_id u64, mut window EditorWindow, mut cx EditorContext) u64 {
	return cx.request(EditorRequest{
		workspace_id: workspace_id
		project_id:   project_id
		kind:         'project.create_buffer'
		payload:      {
			'language':        'none'
			'create_untitled': 'true'
			'completion':      'state_complete_new_file'
			'prompt_errors':   'true'
			'direction':       ''
		}
	})
}

pub fn Editor.new_in_workspace(workspace_id u64, project_id u64, mut window EditorWindow, mut cx EditorContext) u64 {
	return cx.request(EditorRequest{
		workspace_id: workspace_id
		project_id:   project_id
		kind:         'project.create_buffer'
		payload:      {
			'language':        'none'
			'create_untitled': 'true'
			'completion':      'state_complete_new_file'
			'direction':       ''
			'prompt_errors':   'false'
		}
	})
}

pub fn Editor.new_file_vertical(workspace_id u64, project_id u64, mut window EditorWindow, mut cx EditorContext) u64 {
	return Editor.new_file_in_direction(workspace_id, project_id, cx.state_host.vertical_split_direction, mut window, mut cx)
}

pub fn Editor.new_file_horizontal(workspace_id u64, project_id u64, mut window EditorWindow, mut cx EditorContext) u64 {
	return Editor.new_file_in_direction(workspace_id, project_id, cx.state_host.horizontal_split_direction, mut window, mut cx)
}

pub fn Editor.new_file_split(workspace_id u64, project_id u64, direction string, mut window EditorWindow, mut cx EditorContext) u64 {
	return Editor.new_file_in_direction(workspace_id, project_id, direction, mut window, mut cx)
}

pub fn Editor.new_file_in_direction(workspace_id u64, project_id u64, direction string, mut window EditorWindow, mut cx EditorContext) u64 {
	return cx.request(EditorRequest{
		workspace_id: workspace_id
		project_id:   project_id
		kind:         'project.create_buffer'
		payload:      {
			'language':        'none'
			'create_untitled': 'true'
			'completion':      'state_complete_new_file'
			'prompt_errors':   'true'
			'direction':       direction
		}
	})
}

pub fn state_complete_new_file(buffer ?BufferSnapshot, workspace_id u64, project_id u64, direction string, error_code string, error_text string, required_version ?string, prompt_errors bool, mut window EditorWindow, mut cx EditorContext) ?Editor {
	if created := buffer {
		cx.request(EditorRequest{
			buffer_id: created.id
			kind:      'buffer.enable_language_detection'
			payload:   {
				'value': 'true'
			}
		})
		mut editor := Editor.for_buffer(created, project_id, mut window, mut cx)
		editor.workspace_id = workspace_id
		editor.state_request(if direction == '' {
			'workspace.add_to_active_pane'
		} else {
			'workspace.split_pane'
		}, {
			'direction': direction
		}, mut cx)
		return editor
	}
	if !prompt_errors { return none }
	required := required_version or { 'the latest version' }
	message := if error_code == 'remote_upgrade_required' {
		'The remote instance of Zed does not support this yet. It must be upgraded to ${required}'
	} else {
		error_text
	}
	cx.request(EditorRequest{
		workspace_id: workspace_id
		kind:         'window.prompt_error'
		text:         message
		payload:      {
			'title': 'Failed to create buffer'
		}
	})
	return none
}

// LSP positions count UTF-16 code units; Point columns elsewhere count UTF-8.
fn state_lsp_point_to_offset(buffer &BufferSnapshot, position Point, bias Bias) int {
	start := buffer.point_to_offset(Point{ row: position.row })
	line := buffer.line(position.row)
	mut bytes := 0
	mut units := 0
	for character in line.runes() {
		if units >= position.column { return start + bytes }
		size := if u32(character) > 0xffff { 2 } else { 1 }
		if units + size > position.column {
			return if bias == .left { start + bytes } else { start + bytes + character.str().len }
		}
		units += size
		bytes += character.str().len
	}
	return start + bytes
}
