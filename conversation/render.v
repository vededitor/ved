// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

pub fn (mut view ConversationView) render(mut window Window, mut cx ViewContext) UiElement {
	view.sync_request_elicitation_states(mut window, mut cx)
	request_connection := view.request_elicitation_connection()
	active_renders_elicitations := view.active_thread_renders_request_elicitations()
	mut content := UiElement{ kind: 'div' }
	match view.server_state.kind {
		.loading {
			content = UiElement{
				kind:     'v_flex'
				style:    {
					'flex':        '1'
					'size':        'full'
					'align_items': 'center'
					'justify':     'center'
				}
				children: [
					UiElement{
						kind:  'label'
						text:  view.loading_status or { 'Loading…' }
						style: {
							'color':             'muted'
							'animation_id':      'loading-agent-label'
							'animation_seconds': '2'
							'animation_repeat':  'true'
							'pulsating_min':     '0.3'
							'pulsating_max':     '0.7'
						}
					},
				]
			}
		}
		.load_error {
			content = UiElement{
				kind:     'v_flex'
				style:    {
					'flex':        '1'
					'size':        'full'
					'align_items': 'center'
					'justify':     'end'
				}
				children: [view.render_load_error(&view.server_state.error, mut window, mut cx)]
			}
		}
		.connected {
			if connected := view.as_connected() {
				if connected.auth_state.kind == .unauthenticated {
					content = UiElement{
						kind:     'v_flex'
						style:    {
							'flex':    '1'
							'size':    'full'
							'justify': 'end'
						}
						children: [
							view.render_auth_required_state(connected.connection, connected.auth_state.description, connected.auth_state.pending_auth_method, mut window, cx),
						]
					}
				} else if mut active := connected.active_view() {
					content = active.render(mut window, mut cx)
				} else {
					cx.log_error('This state should never be reached')
				}
			}
		}
	}
	mut result := UiElement{
		kind:     'v_flex'
		style:    {
			'track_focus': view.focus_handle.clone()
			'size':        'full'
			'background':  cx.ui.theme.panel_background.clone()
		}
		children: [
			UiElement{
				kind:     'v_flex'
				style:    {
					'flex':       '1'
					'min_height': '0'
				}
				children: [content]
			},
		]
	}
	if view.has_saved_input() {
		mut unconfirmed := false
		mut has_submissions := view.saved_submissions.len > 0
		for submission in view.saved_submissions {
			if submission.state == .disconnected && submission.receipt == none {
				unconfirmed = true
			}
		}
		if recovery := view.recovery {
			if recovery.submissions.len > 0 { has_submissions = true }
			for submission in recovery.submissions {
				if submission.state == .disconnected && submission.receipt == none {
					unconfirmed = true
				}
			}
		}
		mut saved_input := UiElement{
			kind:  'h_flex'
			style: {
				'padding': '2'
				'gap':     '2'
				'wrap':    'true'
			}
		}
		if unconfirmed {
			saved_input.children << UiElement{
				kind:     'div'
				id:       'saved-input-outcome-unknown'
				children: [UiElement{
					kind:  'label'
					text:  'Some messages were not confirmed. The agent may already have acted on them. Zed has not sent them again.'
					style: {
						'size': 'small'
					}
				}]
			}
		}
		saved_input.children << view.copy_saved_input_button(mut cx)
		if has_submissions {
			saved_input.children << UiElement{
				kind:     'div'
				id:       'discard-saved-agent-submissions'
				children: [UiElement{
					kind:    'button'
					id:      'discard-saved-agent-submissions'
					text:    'Discard Saved Submissions'
					tooltip: 'Discard local copies only; does not cancel agent work'
					actions: [UiAction{ kind: 'discard_saved_submissions' }]
				}]
			}
		}
		result.children << saved_input
	}
	if !active_renders_elicitations {
		if connection := request_connection {
			result.children << view.render_request_elicitations(connection, view.entity_id.clone(), cx)
		}
	}
	return result
}

// Typed delivery for the closures retained in UiElement.actions. The host routes
// callbacks to the original weak view; a mismatched view ID is rejected.
pub fn (mut view ConversationView) dispatch_ui_action(action UiAction, mut window Window, mut cx ViewContext) {
	if target := action.payload['view'] {
		if target != view.entity_id { return }
	}
	match action.kind {
		'authenticate' {
			cx.effect(HostEffect{
				kind:    'telemetry'
				payload: {
					'event':  'Authenticate Agent Started'
					'agent':  action.payload['agent_telemetry_id'] or { '' }
					'method': action.id.clone()
				}
			})
			view.authenticate(action.id.clone(), mut window, mut cx)
		}
		'submit_request_elicitation' {
			view.submit_request_elicitation(action.id.clone(), mut window, mut cx)
		}
		'decline_request_elicitation' {
			view.decline_request_elicitation(action.id.clone(), mut window, mut cx)
		}
		'cancel_request_elicitation' {
			view.cancel_request_elicitation(action.id.clone(), mut window, mut cx)
		}
		'dismiss_request_url_elicitation' {
			view.dismiss_request_url_elicitation(action.id.clone(), mut cx)
		}
		'elicitation_set_boolean' {
			view.update_request_elicitation_form_state(action.id.clone(), FormUpdate{ kind: .boolean, field_name: action.payload['field'] or { '' }, boolean: action.boolean }, mut cx)
		}
		'elicitation_set_single_select' {
			view.update_request_elicitation_form_state(action.id.clone(), FormUpdate{ kind: .single_select, field_name: action.payload['field'] or { '' }, value: action.value.clone() }, mut cx)
		}
		'elicitation_set_multi_select' {
			view.update_request_elicitation_form_state(action.id.clone(), FormUpdate{ kind: .multi_select, field_name: action.payload['field'] or { '' }, value: action.value.clone(), selected: action.selected }, mut cx)
		}
		'open_url' {
			cx.effect(HostEffect{
				kind:    'open_url'
				payload: {
					'url': action.value.clone()
				}
			})
		}
		'copy_saved_input' { view.request_copy_saved_input(mut window, mut cx) }
		'copy_text' {
			cx.effect(HostEffect{
				kind:    'write_clipboard'
				payload: {
					'text': action.value.clone()
				}
			})
		}
		'retry_connection' { view.retry_connection(mut window, mut cx) }
		'discard_saved_submissions' {
			view.saved_submissions.clear()
			if mut recovery := view.recovery {
				recovery.submissions.clear()
				view.recovery = recovery
			}
			cx.notify()
		}
		'open_link' {
			workspace_id := action.payload['workspace'] or { view.workspace.clone() }
			open_link(action.value.clone(), workspace_id, mut window, mut cx)
		}
		'resolve_agent_image' {
			mut payload := action.payload.clone()
			payload['text'] = action.value.clone()
			if 'workspace' !in payload { payload['workspace'] = view.workspace.clone() }
			cx.effect(HostEffect{ kind: action.kind.clone(), payload: payload })
		}
		'resolve_code_span' {
			if url := view.code_span_resolver.try_resolve(action.value.clone(), cx) {
				cx.emit(ViewEvent{
					kind:    'code_span_resolved'
					payload: {
						'text': action.value.clone()
						'url':  url
					}
				})
			}
		}
		else {
			if mut active := view.active_thread() {
				if active.dispatch_thread_ui_action(action, mut window, mut cx) { return }
			}
			cx.log_error('Unknown UI action: ${action.kind}')
		}
	}
}
