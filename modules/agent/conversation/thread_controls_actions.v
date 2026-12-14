// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2

fn (view &ThreadView) control_effect(kind string, payload map[string]string, mut cx ViewContext) {
	cx.effect(HostEffect{ kind: kind, session_id: view.session_id.clone(), payload: payload })
}

// UiAction captures source closure identities. `boolean` carries a hover state,
// keyboard activation, or the event's secondary modifier where requested by
// the rendered action. GUI dispatch supplies it without reevaluating identities.
pub fn (mut view ThreadView) dispatch_thread_control_action(action &UiAction, mut window Window, mut cx ViewContext) bool {
	if !action.kind.starts_with('thread_control.') { return false }
	kind := action.kind.all_after('thread_control.')
	match kind {
		'dismiss_retry' {
			view.thread_retry_status = none
			cx.notify()
		}
		'open_edited_buffer' {
			view.open_edited_buffer(action.payload['buffer_id'], mut window, mut cx)
		}
		'reject_file', 'keep_file' {
			view.control_effect(if kind == 'reject_file' {
				'action_log.reject_edits_in_ranges'
			} else {
				'action_log.keep_edits_in_range'
			}, {
				'buffer_id':            action.payload['buffer_id']
				'range':                'min_max'
				'telemetry_session':    action.payload['telemetry_session']
				'agent':                view.thread.connection.telemetry_id.clone()
				'detach_and_log_error': 'true'
			}, mut cx)
		}
		'hover_edited_file' {
			index := action.payload['index'].int()
			if action.boolean {
				view.hovered_edited_file_buttons = index
			} else if hovered := view.hovered_edited_file_buttons {
				if hovered == index { view.hovered_edited_file_buttons = none }
			}
			cx.notify()
		}
		'permission_option' {
			mut thread_conversation := view.conversation
			thread_conversation.select_permission_option(action.payload['session_id'], acpthread.PermissionRequestId(action.payload['request_id']), action.payload['option_id'], mut cx)
			cx.notify()
		}
		'permission_cancel' {
			mut thread_conversation := view.conversation
			thread_conversation.cancel_permission_request(action.payload['session_id'], acpthread.PermissionRequestId(action.payload['request_id']), mut cx)
			cx.notify()
		}
		'scroll_entry' { view.scroll_to_entry(action.payload['index'].int(), mut cx) }
		'toggle_queue' {
			view.queue_expanded = !view.queue_expanded
			cx.notify()
		}
		'clear_queue' { view.clear_queue(mut cx) }
		'open_plan' { view.open_plan_file(action.payload['path'], mut window, mut cx) }
		'clear_plan' {
			mut active_thread := view.thread
			active_thread.clear_plan(mut cx.acp)
			cx.notify()
		}
		'toggle_plan' {
			view.plan_expanded = !view.plan_expanded
			cx.notify()
		}
		'toggle_compaction' {
			view.toggle_compaction_expansion(action.payload['index'].int(), mut window, mut cx)
		}
		'collapse_compaction' {
			view.controls.compaction_expanded[action.payload['index'].int()] = false
			view.refresh_thread_search(mut window, mut cx)
			cx.notify()
		}
		'toggle_edits' {
			view.edits_expanded = !view.edits_expanded
			cx.notify()
		}
		'reject_all' { view.reject_all(mut window, mut cx) }
		'keep_all' { view.keep_all(mut window, mut cx) }
		'open_agent_diff' {
			view.control_effect('window.dispatch_action', {
				'action': 'OpenAgentDiff'
				'window': window.id.clone()
			}, mut cx)
		}
		'stop_subagent' {
			if target := view.conversation.threads[action.payload['session_id']] {
				view.cancel_thread(target, mut cx)
			}
		}
		'navigate_thread' {
			view.dispatch_parent_thread_action(kind, action.payload.clone(), mut window, mut cx)
		}
		'expand_editor' { view.expand_message_editor(mut cx) }
		'editor_move_up' { view.handle_message_editor_move_up(mut window, mut cx) }
		'discard_draft' {
			if task := cx.thread_runtime.draft_resolutions[view.session_id] {
				if mut request := cx.thread_runtime.requests[task.request_id] {
					request.cancelled = true
					cx.thread_runtime.requests[task.request_id] = request
				}
				cx.thread_runtime.draft_resolutions.delete(view.session_id)
			}
			view.message_editor.read_only = false
			view.message_editor.clear_thread_message()
			view.control_effect('message_editor.discard_draft', {
				'editor': view.message_editor.focus_handle.clone()
				'window': window.id.clone()
			}, mut cx)
			view.clear_thread_error(mut cx)
		}
		'queue_steer' { view.toggle_queue_entry_steer(action.payload['entry_id'].u64(), mut cx) }
		'queue_edit' {
			view.move_queued_message_to_main_editor(action.payload['entry_id'].u64(), none, none, mut window, mut cx)
		}
		'queue_remove' {
			view.remove_from_queue(action.payload['entry_id'].u64(), mut cx)
			cx.notify()
		}
		'queue_send' {
			view.send_queued_message_now(action.payload['entry_id'].u64(), mut window, mut cx)
		}
		'reset_defaults' { view.reset_thread_to_defaults(mut window, mut cx) }
		'save_defaults' { view.save_thread_as_defaults(mut window, mut cx) }
		'open_global_rules' {
			view.control_effect('workspace.open_global_agents_md', action.payload.clone(), mut cx)
		}
		'open_project_rules' {
			for id in action.payload['entry_ids'].split('\n') {
				if path := cx.thread_controls.project_entry_paths[id] {
					view.control_effect('workspace.open_path', {
						'path':      path.clone()
						'workspace': action.payload['workspace']
						'focus':     'true'
						'preview':   'true'
					}, mut cx)
				}
			}
		}
		'cancel_generation' { view.cancel_generation(mut cx) }
		'send' { view.send(mut window, mut cx) }
		'open_context_menu' { view.open_add_context_menu(mut window, mut cx) }
		'insert_context_type', 'add_images', 'insert_skill', 'add_branch_diff' {
			editor_focus := action.payload['editor_focus'] or { view.message_editor.focus_handle.clone() }
			if kind != 'add_branch_diff' { window.focus(editor_focus.clone(), mut cx) }
			mut payload := action.payload.clone()
			payload['editor'] = editor_focus
			payload['window'] = window.id.clone()
			method := match kind {
				'insert_context_type' { 'message_editor.insert_context_type' }
				'add_images' { 'message_editor.add_images_from_picker' }
				'insert_skill' { 'message_editor.insert_skill_crease' }
				else { 'message_editor.insert_branch_diff_crease' }
			}
			view.control_effect(method, payload, mut cx)
		}
		'add_selection' {
			view.control_effect('window.dispatch_action', {
				'action': 'AddSelectionToThread'
				'window': window.id.clone()
			}, mut cx)
		}
		'toggle_following' { view.toggle_following(mut window, mut cx) }
		'toggle_fast_menu' {
			view.control_effect('window.defer_toggle_menu', {
				'menu':   'fast_mode'
				'window': window.id.clone()
			}, mut cx)
		}
		'apply_speed' {
			view.apply_fast_mode_speed(ctrl_response_speed(action.payload['speed']), mut cx)
		}
		'enable_fast_dismiss' {
			view.apply_fast_mode_speed(.fast, mut cx)
			provider := action.payload['provider_id']
			model := action.payload['model_id']
			cx.thread_controls.fast_mode_warning_dismissed[provider + '/' + model] = true
			view.control_effect('settings.dismiss_fast_mode_warning', {
				'provider_id': provider
				'model_id':    model
			}, mut cx)
		}
		'toggle_thinking_button' { view.ctrl_toggle_thinking(false, mut cx) }
		'pick_effort' {
			view.pick_native_agent_thinking_effort(action.payload['effort'], action.payload['thread_only'] == 'true' || action.boolean, mut cx)
		}
		'open_sandbox_settings' {
			view.control_effect('window.dispatch_action', {
				'action': 'OpenSettingsAt'
				'path':   'agent.sandbox_permissions'
				'window': window.id.clone()
			}, mut cx)
		}
		'configure_provider' {
			view.clear_thread_error(mut cx)
			view.control_effect('window.dispatch_action', {
				'action': 'OpenSettingsAt'
				'path':   'llm_providers'
				'window': window.id.clone()
			}, mut cx)
		}
		'open_model_selector' {
			view.clear_thread_error(mut cx)
			view.dispatch_thread_model_selector_action(&UiAction{ kind: 'ToggleModelSelector' }, mut window, mut cx)
		}
		'retry_generation' { view.retry_generation(mut cx) }
		'new_thread' {
			view.clear_thread_error(mut cx)
			view.control_effect('window.dispatch_action', {
				'action': 'NewThread'
				'window': window.id.clone()
			}, mut cx)
		}
		'upgrade' {
			view.clear_thread_error(mut cx)
			view.control_effect('app.open_url', {
				'url': cx.thread_controls.upgrade_url.clone()
			}, mut cx)
		}
		'authenticate' { view.authenticate_failed_submission(mut window, mut cx) }
		'mermaid_zoom' { view.list_state.follow_tail = false }
		'copy_error' {
			view.control_effect('clipboard.write', {
				'text': action.payload['message']
			}, mut cx)
		}
		'dismiss_error' { view.clear_thread_error(mut cx) }
		'open_wsl' {
			$if windows {
				view.control_effect('window.dispatch_action', {
					'action': 'OpenWsl'
					'window': window.id.clone()
				}, mut cx)
			}
			cx.notify()
		}
		'dismiss_codex_warning' {
			view.show_codex_windows_warning = false
			cx.notify()
		}
		'dismiss_notice' {
			mut active_thread := view.thread
			active_thread.dismiss_notice(action.payload['id'].int(), mut cx.acp)
			if action.boolean || action.payload['keyboard'] == 'true' {
				window.focus(action.payload['focus_handle'], mut cx)
			}
		}
		'open_skill' {
			view.control_effect('workspace.open_abs_path', {
				'path':      action.payload['path']
				'workspace': view.workspace.clone()
				'options':   'default'
				'window':    window.id.clone()
			}, mut cx)
		}
		'dismiss_skill_issues' {
			targets := json2.decode[[]SkillLoadingIssue](action.payload['issues']) or {
				cx.log_error(err.msg())
				return true
			}
			mut visible := []SkillLoadingIssue{}
			for issue in view.controls.skill_loading_issues {
				if issue !in targets { visible << issue.clone() }
			}
			view.controls.skill_loading_issues = visible
			for issue in targets {
				if issue !in view.controls.dismissed_skill_loading_issues {
					view.controls.dismissed_skill_loading_issues << issue.clone()
				}
			}
			cx.notify()
		}
		'dismiss_external_prompt' {
			view.show_external_source_prompt_warning = false
			cx.notify()
		}
		'dismiss_multi_root' {
			view.multi_root_callout_dismissed = true
			cx.notify()
		}
		'reset_server' { view.dispatch_parent_thread_action('reset', {}, mut window, mut cx) }
		'new_thread_from_summary' {
			view.control_effect('window.dispatch_action', {
				'action':          'NewNativeAgentThreadFromSummary'
				'from_session_id': action.payload['session_id']
				'window':          window.id.clone()
			}, mut cx)
		}
		'open_url' { view.control_effect('app.open_url', action.payload.clone(), mut cx) }
		'switch_retention_fallback' { view.switch_to_data_retention_fallback_and_resend(mut cx) }
		'accept_retention' { view.accept_data_retention_and_resend(mut cx) }
		else { return false }
	}
	return true
}

fn ctrl_response_speed(value string) ResponseSpeed {
	return match value {
		'fast' { .fast }
		'ultrafast' { .ultrafast }
		else { .standard }
	}
}
