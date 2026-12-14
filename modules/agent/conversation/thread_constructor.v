// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

// thread_view.rs:1022. Shared entity references preserve Rust Entity/WeakEntity
// identity; owned snapshots are cloned at the boundary in ownership mode.
pub fn ThreadView.new(options &ThreadViewOptions, mut window Window, mut cx ViewContext) &ThreadView {
	session := options.thread
	session_id := session.session_id()
	if old := cx.thread_entries.thread_views[session_id] { old.release_thread_view(mut cx) }
	mut subscriptions := options.subscriptions.clone()
	subscriptions << ['observe_thread', 'observe_conversation', 'tool_authorization_row_measurements']
	mut editor := &MessageEditor{
		focus_handle: 'message_editor:${session_id}'
		buffer_id:    'message_editor_buffer:${session_id}'
		placeholder:  placeholder_text(options.agent_display_name.clone(), options.session_capabilities.has_slash_completions())
	}
	cx.effect(HostEffect{
		kind:       'message_editor.new'
		session_id: session_id.clone()
		payload:    {
			'editor':       editor.focus_handle.clone()
			'workspace':    options.workspace.clone()
			'project_id':   options.project_id.clone()
			'agent_id':     options.agent_id.clone()
			'mode':         'auto_height'
			'placeholder':  editor.placeholder.clone()
			'min_lines':    cx.thread_runtime.constructor_settings.message_editor_min_lines.str()
			'max_lines':    cx.thread_runtime.constructor_settings.message_editor_max_lines.str()
			'thread_store': if store := options.thread_store { store.id.clone() } else { '' }
		}
	})
	mut should_auto_submit := false
	mut external_source_warning := false
	mut content_blocks := ?[]acpthread.AcpContentBlock(none)
	if initial := options.initial_content {
		match initial.kind {
			.thread_summary {
				cx.effect(HostEffect{
					kind:       'message_editor.insert_thread_summary'
					session_id: session_id.clone()
					payload:    {
						'editor':     editor.focus_handle.clone()
						'session_id': initial.session_id.clone()
						'title':      initial.title or { '' }
					}
				})
			}
			.content_block {
				content_blocks = initial.content.clone()
				should_auto_submit = initial.auto_submit
			}
			.from_external_source {
				external_source_warning = true
				// External-source prompts must never be submitted automatically.
				should_auto_submit = false
				content_blocks = [acpthread.acp_text(initial.external_source_prompt.clone())]
			}
		}
	} else {
		content_blocks = session.draft_prompt()
	}
	if blocks := content_blocks {
		if thread_content_editable(&blocks) {
			editor.set_thread_message(blocks.clone())
		} else {
			should_auto_submit = false
			mut active_thread := session
			active_thread.set_draft_prompt(blocks.clone(), mut cx.acp)
			editor.read_only = true
			editor.set_thread_message(blocks.clone())
			cx.effect(HostEffect{
				kind:       'message_editor.set_source_message'
				session_id: session_id.clone()
				payload:    {
					'editor':    editor.focus_handle.clone()
					'read_only': 'true'
				}
			})
		}
	}
	mut title := session.title() or { default_thread_title }
	if session.parent_session_id == none {
		if override := cx.title_overrides[options.root_thread_id] { title = override.clone() }
	}
	mut title_editor := &MessageEditor{ focus_handle: 'thread_title:${session_id}', buffer_id: 'thread_title_buffer:${session_id}' }
	title_editor.set_thread_message([acpthread.acp_text(title.clone())])
	cx.effect(HostEffect{
		kind:       'editor.new_title'
		session_id: session_id.clone()
		payload:    {
			'editor':    title_editor.focus_handle.clone()
			'buffer_id': title_editor.buffer_id.clone()
			'text':      title
			'mode':      'single_line'
		}
	})
	subscriptions << ['title_editor_events', 'entry_view_events', 'message_editor_events',
		'observe_message_editor_draft']
	if options.project_available { subscriptions << 'project_worktree_events' }
	if options.config_options_view { subscriptions << 'observe_config_options' }
	if options.connection.native {
		subscriptions << 'native_skill_loading_issues'
		if session_id in options.connection.native_threads {
			subscriptions << ['native_model_changed', 'observe_native_thread']
		}
	}
	mut revealed := map[u64]bool{}
	for submission in session.recoverable_submissions() { revealed[submission.id] = true }
	mut view := &ThreadView{
		thread_id:                           options.root_thread_id.clone()
		session_id:                          session_id.clone()
		thread:                              session
		conversation:                        options.conversation
		parent_session_id:                   session.parent_session_id
		server_view_id:                      options.server_view_id.clone()
		focus_handle:                        'acp_thread:${session_id}'
		activation_focus:                    editor.focus_handle.clone()
		message_editor:                      editor
		workspace:                           options.workspace.clone()
		project_id:                          options.project_id.clone()
		entry_view_state_id:                 options.entry_view_state_id.clone()
		entry_view_state:                    options.entry_view_state.clone()
		list_state:                          options.list_state.clone()
		session_capabilities:                options.session_capabilities.clone()
		config_options_view:                 options.config_options_view
		mode_selector:                       options.mode_selector
		model_selector:                      options.model_selector
		profile_selector:                    options.profile_selector
		agent_display_name:                  options.agent_display_name.clone()
		agent_id:                            options.agent_id.clone()
		agent_icon:                          options.agent_icon.clone()
		agent_icon_from_external_svg:        options.agent_icon_from_external_svg
		resumed_without_history:             options.resumed_without_history
		code_span_resolver:                  options.code_span_resolver
		initial_content:                     options.initial_content
		subscriptions:                       subscriptions.clone()
		active_model_name:                   options.active_model_name
		current_submission:                  session.latest_submission_id()
		queue_expanded:                      true
		show_external_source_prompt_warning: external_source_warning
		show_codex_windows_warning:          cx.thread_runtime.constructor_settings.windows && options.project_available && options.project_local && options.agent_id == 'Codex'
		core:                                ThreadCoreState{
			connection:                     options.connection
			workspace:                      options.workspace.clone()
			workspace_available:            options.workspace_available
			project_available:              options.project_available
			title_editor:                   title_editor
			title_editor_sync_version:      ThreadView.title_editor_version(title_editor)
			revealed_unsettled_submissions: revealed
		}
	}
	cx.thread_entries.thread_views[session_id.clone()] = view
	if options.workspace !in cx.thread_runtime.link_workspaces {
		cx.register_thread_link_workspace(options.workspace.clone(), options.project_id.clone(), session.project.path_style, &options.code_span_resolver, options.workspace_available, options.project_available)
	}
	view.sync_reported_activity(mut cx)
	view.sync_generating_indicator(cx)
	view.sync_editor_mode(mut cx)
	view.sync_existing_elicitation_states(mut window, mut cx)
	cx.effect(HostEffect{
		kind:       'thread_view.subscribe'
		session_id: session_id.clone()
		payload:    {
			'subscriptions': subscriptions.join(',')
			'project_id':    options.project_id.clone()
			'parent_view':   options.server_view_id.clone()
		}
	})
	cx.effect(HostEffect{
		kind:       'list_state.set_scroll_handler'
		session_id: session_id
		payload:    {
			'callback': 'defer_thread_scroll'
			'deferred': 'true'
		}
	})
	if should_auto_submit { view.send(mut window, mut cx) }
	return view
}

// Constructor subscription callbacks remain local; the host only delivers
// external entity events and schedules deferred callbacks.
pub fn (mut view ThreadView) handle_thread_constructor_acp_event(event &acpthread.AcpThreadEvent, mut cx ViewContext) {
	if event.kind in [.tool_authorization_requested, .tool_authorization_received] {
		view.list_state.pending_measurements = []int{len: view.list_state.count, init: index}
		view.operation('list_state.remeasure_items', {
			'start': '0'
			'end':   view.list_state.count.str()
		}, mut cx)
		cx.notify()
	}
}

pub fn (view &ThreadView) handle_thread_project_event(kind string, mut cx ViewContext) {
	if kind in ['worktree_added', 'worktree_removed', 'worktree_updated_entries'] {
		view.code_span_resolver.clear_cache()
		cx.notify()
	}
}

pub fn (mut view ThreadView) handle_thread_skill_loading_issues(project_id string, issues []SkillLoadingIssue, mut cx ViewContext) {
	if project_id != view.project_id || !view.core.connection.native { return }
	view.replace_skill_loading_issues(issues, mut cx)
}

pub fn (mut view ThreadView) handle_thread_native_model_changed(mut window Window, mut cx ViewContext) {
	if failure := view.thread_error {
		if failure.kind == .no_model_selected { view.clear_thread_error(mut cx) }
	}
	if view.model_selector {
		view.operation('model_selector.refresh_selected_model', {
			'window': window.id.clone()
		}, mut cx)
	}
}

pub fn (mut view ThreadView) observe_thread_message_editor(mut cx ViewContext) {
	if old := cx.thread_runtime.draft_resolutions[view.session_id] {
		cx.cancel_thread_request(old.request_id)
		cx.thread_runtime.requests.delete(old.request_id)
	}
	cx.thread_runtime.draft_resolutions.delete(view.session_id)
	if view.message_editor.read_only { return }
	cx.thread_runtime.draft_generation++
	mut resolution := ThreadDraftResolution{ generation: cx.thread_runtime.draft_generation, ready: view.message_editor.contents_text() == '' }
	if !resolution.ready {
		resolution.request_id = cx.begin_thread_request('message_editor.draft_contents', {
			'editor':     view.message_editor.focus_handle.clone()
			'session_id': view.session_id.clone()
			'generation': resolution.generation.str()
		})
	}
	cx.thread_runtime.draft_resolutions[view.session_id.clone()] = resolution
}

pub fn (mut cx ViewContext) complete_thread_draft_contents(session_id string, request_id u64, generation u64, blocks ?[]acpthread.AcpContentBlock, failure ?string) ! {
	mut resolution := cx.thread_runtime.draft_resolutions[session_id] or { return error('Draft resolution was cancelled or its view released') }
	if resolution.request_id != request_id || resolution.generation != generation || resolution.ready {
		return error('Draft resolution completion is stale')
	}
	cx.complete_thread_request(request_id, '', none)!
	resolution.ready = true
	resolution.content = blocks
	resolution.failure = failure
	cx.thread_runtime.draft_resolutions[session_id.clone()] = resolution
}

pub fn (mut view ThreadView) poll_thread_draft(mut cx ViewContext) {
	resolution := cx.thread_runtime.draft_resolutions[view.session_id] or { return }
	if !resolution.ready { return }
	cx.thread_runtime.draft_resolutions.delete(view.session_id)
	cx.thread_runtime.requests.delete(resolution.request_id)
	if view.message_editor.read_only { return }
	mut draft := ?[]acpthread.AcpContentBlock(none)
	if resolution.failure == none {
		if blocks := resolution.content {
			if blocks.len > 0 { draft = blocks.clone() }
		}
	}
	mut active_thread := view.thread
	active_thread.set_draft_prompt(draft, mut cx.acp)
	view.schedule_save(mut cx)
}

pub fn (view &ThreadView) defer_thread_scroll(mut cx ViewContext) {
	cx.thread_runtime.deferred_scroll[view.session_id.clone()] = true
	view.operation('defer_thread_scroll', {}, mut cx)
}

pub fn (mut view ThreadView) flush_deferred_thread_scroll(mut cx ViewContext) {
	if !cx.thread_runtime.deferred_scroll[view.session_id] { return }
	cx.thread_runtime.deferred_scroll.delete(view.session_id)
	// Read the current offset after the ListState mutation has released its borrow.
	if view.as_native_thread(cx) != none {
		if offset := view.list_state.scroll_position {
			mut active_thread := view.thread
			active_thread.set_ui_scroll_position(offset)
			view.operation('native_thread.set_ui_scroll_position', {
				'item_ix':        offset.item_ix.str()
				'offset_in_item': offset.offset_in_item.str()
			}, mut cx)
		}
	}
	view.schedule_save(mut cx)
}

pub fn (view &ThreadView) dispatch_parent_thread_action(kind string, payload map[string]string, mut window Window, mut cx ViewContext) bool {
	mut parent := cx.thread_runtime.parents[view.server_view_id] or { return false }
	match kind {
		'authenticate' {
			cx.thread_core.deferred_auth << DeferredThreadAuthentication{ parent_id: view.server_view_id.clone(), connection: view.core.connection }
		}
		'reset' { parent.reset(mut window, mut cx) }
		'navigate_thread' { parent.navigate_to_thread(payload['session_id'], mut window, mut cx) }
		else { return false }
	}
	return true
}

pub fn (view &ThreadView) release_thread_view(mut cx ViewContext) {
	current := cx.thread_entries.thread_views[view.session_id] or { return }
	if current != view { return }
	if resolution := cx.thread_runtime.draft_resolutions[view.session_id] {
		cx.cancel_thread_request(resolution.request_id)
		cx.thread_runtime.requests.delete(resolution.request_id)
	}
	view.release_thread_core_observers(mut cx)
	cx.thread_runtime.draft_resolutions.delete(view.session_id)
	cx.thread_runtime.deferred_scroll.delete(view.session_id)
	cx.thread_entries.thread_views.delete(view.session_id)
}
