// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

// Every callback emitted by this part of ThreadView is dispatched here. Entity
// operations from untranslated GPUI/editor modules are explicit host effects;
// callbacks into translated ThreadView and Conversation logic call it directly.
pub fn (mut view ThreadView) handle_thread_entry_action(action &UiAction, mut window Window, mut cx ViewContext) bool {
	if !action.kind.starts_with('thread_entry.') { return false }
	if owner := action.payload['view_session_id'] {
		if owner != view.session_id {
			if mut target := cx.thread_entries.thread_views[owner] {
				return target.handle_thread_entry_action(action, mut window, mut cx)
			}
			return true
		}
	}
	kind := action.kind.all_after('thread_entry.')
	entry_ix := if value := action.payload['entry_ix'] {
		value.int()
	} else {
		action.payload['entry'].int()
	}
	match kind {
		'cancel_editing' {
			if !view.is_loading_contents { view.cancel_editing(mut window, mut cx) }
		}
		'regenerate' {
			if !view.is_loading_contents {
				if editor := view.core.entry_editors[entry_ix] {
					view.regenerate(entry_ix, editor, mut window, mut cx)
				}
			}
		}
		'submit_elicitation' { view.submit_elicitation(action.id.clone(), mut window, mut cx) }
		'decline_elicitation' { view.decline_elicitation(action.id.clone(), mut window, mut cx) }
		'cancel_elicitation' { view.cancel_elicitation(action.id.clone(), mut window, mut cx) }
		'dismiss_url_elicitation' {
			view.dismiss_url_elicitation(action.id.clone(), mut window, mut cx)
		}
		'elicitation_boolean', 'elicitation_single_select', 'elicitation_multi_select' {
			if mut form := view.elicitation_form_states[action.id] {
				form.apply(&FormUpdate{
					kind:       match kind {
						'elicitation_boolean' { .boolean }
						'elicitation_single_select' { .single_select }
						else { .multi_select }
					}
					field_name: action.payload['field_name'].clone()
					value:      action.value.clone()
					boolean:    action.boolean
					selected:   action.selected
				})
				view.elicitation_form_states[action.id.clone()] = form
				cx.notify()
			}
		}
		'feedback' {
			view.handle_feedback_click(if action.payload['rating'] == 'positive' {
				.positive
			} else {
				.negative
			}, mut window, mut cx)
		}
		'dismiss_feedback' {
			view.thread_feedback.dismiss_comments()
			cx.notify()
		}
		'submit_feedback' { view.submit_feedback_message(mut cx) }
		'scroll_user' {
			index := action.payload['entry']
			view.scroll_to_user_message_index(if index == '' {
				?int(none)
			} else {
				?int(index.int())
			}, mut cx)
		}
		'scroll_top' { view.scroll_to_top(mut cx) }
		'scroll_end' { view.scroll_to_end(mut cx) }
		'scroll_page_up' { view.scroll_output_page_up(mut cx) }
		'scroll_page_down' { view.scroll_output_page_down(mut cx) }
		'scroll_line_up' { view.scroll_output_line_up(mut cx) }
		'scroll_line_down' { view.scroll_output_line_down(mut cx) }
		'scroll_previous_message' { view.scroll_output_to_previous_message(mut cx) }
		'scroll_next_message' { view.scroll_output_to_next_message(mut cx) }
		'toggle_search' { view.toggle_search(mut window, mut cx) }
		'search_activate_deferred' { view.activate_search_match(entry_ix, mut cx) }
		'flush_search_activation' { view.flush_search_activation(mut cx) }
		'search_dismiss' {
			view.thread_search_visible = false
			window.focus(view.message_editor.focus_handle.clone(), mut cx)
			cx.notify()
		}
		'copy_text', 'clipboard' {
			view.operation('clipboard.write', {
				'text': action.payload['text'].clone()
			}, mut cx)
		}
		'copy_response' {
			session_id := action.payload['session_id'] or { view.session_id.clone() }
			session := view.conversation.thread(session_id) or { view.thread }
			if text := ThreadView.get_agent_message_content(&session.entries, entry_ix, cx) {
				view.operation('clipboard.write', {
					'text': text
				}, mut cx)
			}
		}
		'open_markdown' { view.open_thread_as_markdown(view.workspace.clone(), mut window, mut cx) }
		'toggle_thought' {
			view.toggle_thinking_block_expansion(entry_ix, action.payload['chunk'].int(), mut window, mut cx)
		}
		'session_participant' {
			view.open_session_message_participant(entry_ix, action.payload['session_id'].clone(), mut window, mut cx)
		}
		'navigate_session' {
			view.dispatch_parent_thread_action('navigate_thread', {
				'session_id': action.payload['session_id'].clone()
			}, mut window, mut cx)
		}
		'open_url' {
			url := action.payload['url'] or { action.value.clone() }
			view.operation('app.open_url', {
				'url': url
			}, mut cx)
		}
		'open_link' {
			open_link(action.payload['url'].clone(), view.workspace.clone(), mut window, mut cx)
		}
		'open_tool_location' {
			view.open_tool_call_location(entry_ix, action.payload['location_ix'].int(), mut window, mut cx)
		}
		'toggle_tool' {
			id := action.payload['tool_call_id'].clone()
			view.entry_view_state.toggle_tool_call_expansion(id)
			view.materialize_tool_call_views(entry_ix, mut window, mut cx)
			view.refresh_thread_search(mut window, mut cx)
			cx.notify()
		}
		'collapse_tool' {
			view.entry_view_state.collapse_tool_call(action.payload['tool_call_id'].clone())
			view.refresh_thread_search(mut window, mut cx)
			cx.notify()
		}
		'toggle_raw_input' {
			id := action.payload['tool_call_id']
			view.expanded_tool_call_raw_inputs[id.clone()] = !view.expanded_tool_call_raw_inputs[id]
			cx.notify()
		}
		'toggle_sandbox_network' {
			id := action.payload['tool_call_id']
			view.collapsed_sandbox_network_details[id.clone()] = !view.collapsed_sandbox_network_details[id]
			cx.notify()
		}
		'toggle_sandbox_paths' {
			id := action.payload['tool_call_id']
			view.collapsed_sandbox_authorization_details[id.clone()] = !view.collapsed_sandbox_authorization_details[id]
			cx.notify()
		}
		'acknowledge_confusable' {
			view.acknowledged_confusable_warnings[action.payload['tool_call_id'].clone()] = action.selected
			cx.notify()
		}
		'request_confusable_scan' {
			view.request_thread_confusable_scans(action.payload['tool_call_id'].clone(), mut cx)
		}
		'configure_sandbox' {
			view.operation('window.dispatch_action', {
				'action': 'OpenSettingsAt'
				'path':   'agent.sandbox_permissions'
			}, mut cx)
		}
		'open_permission_dropdown' { view.open_permission_dropdown(mut window, mut cx) }
		'select_permission_choice' {
			view.handle_select_permission_granularity(&ThreadPermissionAction{ session_id: action.payload['session_id'].clone(), request_id: acpthread.PermissionRequestId(action.payload['request_id'].clone()), tool_call_id: action.payload['tool_call_id'].clone(), index: action.payload['index'].int() }, mut window, mut cx)
		}
		'toggle_permission_pattern' {
			view.handle_toggle_command_pattern(&ThreadPermissionAction{ session_id: action.payload['session_id'].clone(), request_id: acpthread.PermissionRequestId(action.payload['request_id'].clone()), tool_call_id: action.payload['tool_call_id'].clone(), pattern_index: action.payload['index'].int() }, mut window, mut cx)
		}
		'apply_permission_patterns' {
			if selection := view.conversation.permission_selections[action.payload['request_id']] {
				if selection.has_any_checked_patterns() {
					view.operation('popover.hide', {
						'handle': 'permission_dropdown'
					}, mut cx)
				}
			}
		}
		'authorize_granularity' {
			session_id := action.payload['session_id'].clone()
			request_id := acpthread.PermissionRequestId(action.payload['request_id'].clone())
			allow := action.payload['allow'] == 'true'
			if !allow || !view.te_request_allow_blocked(session_id.clone(), request_id, cx) {
				view.authorize_with_granularity(session_id, acpthread.PermissionRequestId(action.payload['request_id'].clone()), allow, mut window, mut cx)
			}
		}
		'authorize_option' {
			session_id := action.payload['session_id'].clone()
			request_id := acpthread.PermissionRequestId(action.payload['request_id'].clone())
			request := view.conversation.permission_request(session_id.clone(), acpthread.PermissionRequestId(string(request_id).clone()), cx) or { return true }
			options := request.legacy_options() or { return true }
			for option in options.options {
				if option.id != action.payload['option_id'] { continue }
				allow := option.kind in [.allow_once, .allow_always] && option.id != acpthread.sandbox_fallback_retry_option_id
				if !allow || !view.te_request_allow_blocked(session_id.clone(), acpthread.PermissionRequestId(string(request_id).clone()), cx) {
					view.authorize_permission_request(session_id, request_id, acpthread.new_selected_permission(option.id.clone(), option.kind), mut window, mut cx)
				}
				break
			}
		}
		'cancel_tool' { view.cancel_tool_call(action.payload['tool_call_id'].clone(), mut cx) }
		'cancel_terminal' { view.cancel_terminal(action.payload['terminal_id'].clone(), mut cx) }
		'stop_process_terminal' {
			if _, call := view.thread.tool_call(action.payload['tool_call_id'].clone()) {
				for terminal in call.terminals() {
					if terminal.id == action.payload['terminal_id'] && terminal.is_process_backed() {
						mut process := terminal
						process.stop_by_user(mut cx.acp)
						if cx.thread_entries.cancel_generation_on_terminal_stop {
							view.cancel_generation(mut cx)
						}
						break
					}
				}
			}
		}
		'terminal_new_thread' {
			view.operation('window.dispatch_action', {
				'action':           'NewThread'
				'stop_propagation': 'true'
			}, mut cx)
		}
		'open_excerpts' {
			view.operation('window.dispatch_action', {
				'action': 'OpenExcerpts'
			}, mut cx)
		}
		'discard_partial_edit' {
			id := action.payload['tool_call_id'].clone()
			if _, call := view.thread.tool_call(id.clone()) {
				if call.status() == .canceled && !view.discarded_partial_edits[id] {
					for diff in call.diffs() {
						if diff.path == action.payload['path'] {
							view.operation('diff.discard_partial_edit', {
								'tool_call_id': id.clone()
								'path':         diff.path.clone()
							}, mut cx)
							view.discarded_partial_edits[id] = true
							cx.notify()
							break
						}
					}
				}
			}
		}
		'toggle_subagent_card' {
			expanded := view.toggle_subagent_card_expansion(action.payload['card_id'].clone(), mut cx)
			view.materialize_tool_call_views(entry_ix, mut window, mut cx)
			view.refresh_thread_search(mut window, mut cx)
			view.operation('telemetry.event', {
				'event':    'Subagent Toggled'
				'expanded': expanded.str()
			}, mut cx)
			cx.notify()
		}
		'stop_subagent' {
			if session := view.conversation.thread(action.payload['session_id'].clone()) {
				view.operation('telemetry.event', {
					'event': 'Subagent Stopped'
				}, mut cx)
				view.cancel_thread(session, mut cx)
			}
		}
		'maximize_subagent' {
			id := action.payload['session_id'].clone()
			view.operation('telemetry.event', {
				'event': 'Subagent Maximized'
			}, mut cx)
			view.dispatch_parent_thread_action('navigate_thread', {
				'session_id': id.clone()
			}, mut window, mut cx)
			if target := action.payload['entry_ix'] {
				if mut other := cx.thread_entries.thread_views[id] {
					other.scroll_to_entry(target.int(), mut cx)
				}
			}
		}
		'subagent_scroll_bottom' {
			id := action.payload['session_id'].clone()
			handle := view.entry_state.subagent_scroll_handles[id] or { 'subagent-scroll-${id}' }
			view.entry_state.subagent_scroll_handles[id] = handle.clone()
			view.operation('scroll_handle.scroll_to_bottom', {
				'handle': handle
			}, mut cx)
		}
		'ensure_markdown_parsed' {
			if markdown := view.te_find_markdown(action.id.u64()) {
				ensure_thread_markdown_parsed(markdown, mut cx)
			}
		}
		else { return false }
	}
	return true
}

fn (view &ThreadView) te_request_allow_blocked(session_id string, request_id acpthread.PermissionRequestId, cx &ViewContext) bool {
	request := view.conversation.permission_request(session_id.clone(), request_id, cx) or { return true }
	tool_id := request.legacy_tool_call_id() or { return false }
	session := view.conversation.thread(session_id.clone()) or { return true }
	_, call := session.tool_call(tool_id) or { return true }
	if session_id == view.session_id { return view.sandbox_confusables_block_allow(call, cx) }
	if other := cx.thread_entries.thread_views[session_id] {
		return other.sandbox_confusables_block_allow(call, cx)
	}
	return ThreadView.confusable_warning_enabled(cx) && call.sandbox_authorization_details != none
}

fn (view &ThreadView) te_find_markdown(id u64) ?&acpthread.Markdown {
	for entry in view.thread.entries {
		if entry.kind == .tool_call {
			call := &entry.tool_call
			if markdown := call.raw_input_markdown {
				if markdown.id == id { return markdown }
			}
			for content in call.content() {
				if content.kind in [.text, .other] && content.markdown_handle.id == id {
					return content.markdown_handle
				}
				if content.kind == .content_block {
					if markdown := content.block.markdown() {
						if markdown.id == id { return markdown }
					}
				}
				if content.kind == .diff_patch {
					if markdown := content.render.fallback {
						if markdown.id == id { return markdown }
					}
				}
			}
		}
	}
	return none
}
