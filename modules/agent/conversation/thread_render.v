// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

// thread_view.rs:14141. The host renders this retained tree and delivers each
// UiAction to dispatch_thread_ui_action with the captured payload unchanged.
pub fn (mut view ThreadView) render(mut window Window, mut cx ViewContext) UiElement {
	view.sync_local_commands(mut cx)
	has_messages := view.has_visible_conversation(cx)
	mut body := UiElement{ kind: 'v_flex' }
	if view.resumed_without_history { body.children << render_resume_notice(cx) }
	if has_messages {
		body.style = {
			'flex':                   '1'
			'size':                   'full'
			'vertical_scrollbar_for': view.session_id.clone()
		}
		body.children << view.render_entries(&window, cx)
	}
	mut children := []UiElement{}
	if titlebar := view.render_subagent_titlebar(cx) { children << titlebar }
	if view.thread_search_visible {
		if bar := view.thread_search_bar {
			children << UiElement{ kind: 'thread_search_bar', id: bar.id.clone(), style: {
				'focus_handle': bar.focus_handle.clone()
			} }
		}
	}
	children << body
	if callout := view.render_multi_root_callout(cx) { children << callout }
	if activity := view.render_activity_bar(&window, cx) { children << activity }
	if submissions := view.render_recoverable_submissions(cx) { children << submissions }
	if notices := view.render_session_notices(cx) { children << notices }
	if view.show_external_source_prompt_warning {
		children << view.render_external_source_prompt_warning(cx)
	}
	if view.show_codex_windows_warning { children << view.render_codex_windows_warning(cx) }
	children << view.render_skill_loading_issues(cx)
	if retry := view.render_thread_retry_status_callout(cx) { children << retry }
	if failure := view.render_thread_error(mut window, mut cx) { children << failure }
	if !has_messages {
		if version := view.new_server_version_available {
			children << view.render_new_version_callout(version, cx)
		}
	}
	if callout := view.render_token_limit_callout(cx) { children << callout }
	children << view.render_request_elicitations(cx)
	children << view.render_message_editor(mut window, mut cx)
	mut actions := []UiAction{}
	for name in thread_keyboard_action_names() {
		actions << UiAction{ kind: 'thread_keyboard.' + name, payload: {
			'view_session_id': view.session_id.clone()
		} }
	}
	return UiElement{ kind: 'v_flex', id: 'thread-view:${view.session_id}', style: {
		'key_context': 'AcpThread'
		'track_focus': view.focus_handle.clone()
		'size':        'full'
	}, children: children, actions: actions }
}

fn thread_keyboard_action_names() []string {
	return ['menu_cancel', 'dismiss_search', 'editor_cancel', 'search_next', 'search_previous',
		'search_case_sensitive', 'search_whole_word', 'search_regex', 'focus_search', 'go_back',
		'keep_all', 'reject_all', 'undo_last_reject', 'allow_always', 'allow_once', 'reject_once',
		'authorize_tool_call', 'select_permission_granularity', 'toggle_command_pattern',
		'open_permission_dropdown', 'open_add_context_menu', 'scroll_page_up', 'scroll_page_down',
		'scroll_line_up', 'scroll_line_down', 'scroll_top', 'scroll_end', 'scroll_previous_message',
		'scroll_next_message', 'toggle_search', 'toggle_fast_mode', 'cycle_response_speed',
		'reset_defaults', 'save_defaults', 'toggle_thinking_mode', 'cycle_thinking_effort',
		'toggle_thinking_effort_menu', 'send_next_queued_message', 'remove_first_queued_message',
		'edit_first_queued_message', 'toggle_steer_first_queued_message', 'clear_message_queue',
		'toggle_profile_selector', 'cycle_mode_selector', 'toggle_model_selector',
		'cycle_favorite_models']
}

pub fn (mut view ThreadView) dispatch_thread_ui_action(action &UiAction, mut window Window, mut cx ViewContext) bool {
	if target := action.payload['view_session_id'] {
		if target != view.session_id {
			mut child := cx.thread_entries.thread_views[target] or { return false }
			return child.dispatch_thread_ui_action(action, mut window, mut cx)
		}
	}
	if view.dispatch_thread_core_action(action, mut window, mut cx) { return true }
	if view.dispatch_thread_control_action(action, mut window, mut cx) { return true }
	if view.handle_thread_entry_action(action, mut window, mut cx) { return true }
	if view.dispatch_thread_model_selector_action(action, mut window, mut cx) { return true }
	if action.kind == 'copy_text' {
		cx.effect(HostEffect{ kind: 'write_clipboard', payload: {
			'text': action.value.clone()
		} })
		return true
	}
	if !action.kind.starts_with('thread_keyboard.') { return false }
	kind := action.kind.all_after('thread_keyboard.')
	match kind {
		'menu_cancel' {
			if view.parent_session_id == none { view.cancel_generation(mut cx) }
		}
		'dismiss_search' { view.close_thread_search(mut window, mut cx) }
		'editor_cancel' {
			if !view.close_thread_search(mut window, mut cx) {
				view.operation('propagate_action', {
					'action': action.kind.clone()
				}, mut cx)
			}
		}
		'search_next', 'search_previous', 'search_case_sensitive', 'search_whole_word',
		'search_regex', 'focus_search' {
			if !view.thread_search_visible {
				view.operation('propagate_action', {
					'action': action.kind.clone()
				}, mut cx)
				return true
			}
			if bar := view.thread_search_bar {
				method := match kind {
					'search_next' { 'select_next_match' }
					'search_previous' { 'select_prev_match' }
					'search_case_sensitive' { 'toggle_case_sensitive' }
					'search_whole_word' { 'toggle_whole_word' }
					'search_regex' { 'toggle_regex' }
					else { 'focus_search' }
				}
				mut payload := action.payload.clone()
				payload['search_bar'] = bar.id.clone()
				payload['window'] = window.id.clone()
				view.operation('thread_search_bar.' + method, payload, mut cx)
			}
		}
		'go_back' {
			if parent := view.thread.parent_session_id {
				view.dispatch_parent_thread_action('navigate_thread', {
					'session_id': parent.clone()
				}, mut window, mut cx)
			}
		}
		'keep_all' { view.keep_all(mut window, mut cx) }
		'reject_all' { view.reject_all(mut window, mut cx) }
		'undo_last_reject' { view.undo_last_reject(mut window, mut cx) }
		'allow_always' { view.allow_always(mut window, mut cx) }
		'allow_once' { view.allow_once(mut window, mut cx) }
		'reject_once' { view.reject_once(mut window, mut cx) }
		'authorize_tool_call', 'select_permission_granularity', 'toggle_command_pattern' {
			mut permission := ThreadPermissionAction{ tool_call_id: action.payload['tool_call_id'], option_id: action.payload['option_id'], option_kind: action.payload['option_kind'], index: action.payload['index'].int(), pattern_index: action.payload['pattern_index'].int() }
			if session := action.payload['session_id'] { permission.session_id = session.clone() }
			if request := action.payload['request_id'] {
				permission.request_id = acpthread.PermissionRequestId(request.clone())
			}
			match kind {
				'authorize_tool_call' {
					view.handle_authorize_tool_call(&permission, mut window, mut cx)
				}
				'select_permission_granularity' {
					view.handle_select_permission_granularity(&permission, mut window, mut cx)
				}
				else { view.handle_toggle_command_pattern(&permission, mut window, mut cx) }
			}
		}
		'open_permission_dropdown' { view.open_permission_dropdown(mut window, mut cx) }
		'open_add_context_menu' { view.open_add_context_menu(mut window, mut cx) }
		'scroll_page_up', 'scroll_page_down', 'scroll_line_up', 'scroll_line_down', 'scroll_top',
		'scroll_end', 'scroll_previous_message', 'scroll_next_message', 'toggle_search' {
			view.handle_thread_entry_action(&UiAction{ ...action, kind: 'thread_entry.' + kind }, mut window, mut cx)
		}
		'toggle_fast_mode' { view.toggle_fast_mode(mut window, mut cx) }
		'cycle_response_speed' { view.cycle_response_speed(mut cx) }
		'reset_defaults' { view.reset_thread_to_defaults(mut window, mut cx) }
		'save_defaults' { view.save_thread_as_defaults(mut window, mut cx) }
		'send_next_queued_message' {
			if id := view.message_queue.first_id() {
				view.send_queued_message_now(id, mut window, mut cx)
			}
		}
		'remove_first_queued_message' {
			if id := view.message_queue.first_id() {
				view.remove_from_queue(id, mut cx)
				cx.notify()
			}
		}
		'edit_first_queued_message' {
			if id := view.message_queue.first_id() {
				view.move_queued_message_to_main_editor(id, none, none, mut window, mut cx)
			}
		}
		'toggle_steer_first_queued_message' {
			if view.as_native_thread(cx) != none {
				if id := view.message_queue.first_id() { view.toggle_queue_entry_steer(id, mut cx) }
			}
		}
		'clear_message_queue' { view.clear_queue(mut cx) }
		else { return false }
	}
	return true
}
