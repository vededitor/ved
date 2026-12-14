// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2

pub fn (view &ConversationView) render_auth_required_state(connection &AgentConnection, description ?string, pending_auth_method ?string, mut window Window, cx &ViewContext) UiElement {
	mut methods := []AuthMethod{}
	for method in connection.auth_methods {
		if method.supported { methods << method.clone() }
	}
	agent_name := view.agent_server_store.display_names[view.agent.id] or { view.agent.id.clone() }
	show_fallback := methods.len > 1 && description == none && pending_auth_method == none
	if pending_auth_method != none {
		return UiElement{
			kind:     'callout'
			text:     'Authenticating to ${agent_name}…'
			style:    {
				'icon': 'info'
			}
			children: [UiElement{
				kind:     'actions_slot'
				children: [UiElement{
					kind:  'icon'
					text:  'arrow_circle'
					style: {
						'size':           'small'
						'color':          'muted'
						'rotate_seconds': '2'
					}
				}]
			}]
		}
	}
	mut buttons := UiElement{
		kind:  'h_flex'
		style: {
			'justify': 'end'
			'wrap':    'true'
			'gap':     '1'
		}
	}
	for index := methods.len - 1; index >= 0; index-- {
		method := methods[index]
		buttons.children << UiElement{
			kind:    'button'
			id:      method.id.clone()
			text:    method.name.clone()
			tooltip: method.description or { '' }
			style:   {
				'label_size':                 'small'
				'button_style':               if index == 0 { 'tinted_accent' } else { 'outlined' }
				'tooltip_description_format': connection.description_format.clone()
			}
			actions: [UiAction{
				kind:    'authenticate'
				id:      method.id.clone()
				payload: {
					'agent_telemetry_id': connection.telemetry_id.clone()
				}
			}]
		}
	}
	mut callout_children := []UiElement{}
	if methods.len == 1 {
		callout_children << UiElement{ kind: 'actions_slot', children: [buttons.clone()] }
	}
	mut description_slot := UiElement{
		kind:  'v_flex'
		style: {
			'text': 'ui'
		}
	}
	if show_fallback {
		description_slot.children << UiElement{
			kind:  'label'
			text:  'Choose one of the following authentication options:'
			style: {
				'size':  'small'
				'color': 'muted'
			}
		}
	} else if text := description {
		description_slot.children << view.render_markdown(acpthread.new_markdown(text.clone()), themed_markdown_style(&window, cx), cx)
	}
	if methods.len > 1 {
		description_slot.style['gap'] = '1'
		description_slot.children << buttons
	}
	callout_children << UiElement{ kind: 'description_slot', children: [description_slot] }
	return UiElement{
		kind:     'callout'
		text:     'Authenticate to ${agent_name}'
		style:    {
			'icon': 'info'
		}
		children: callout_children
	}
}

pub fn (mut view ConversationView) sync_request_elicitation_states(mut window Window, mut cx ViewContext) {
	store := view.request_elicitation_store() or {
		view.request_elicitation_form_states.clear()
		return
	}
	mut known_ids := map[string]bool{}
	for elicitation in store.entries { known_ids[elicitation.id] = true }
	for id in view.request_elicitation_form_states.keys() {
		if id !in known_ids { view.request_elicitation_form_states.delete(id) }
	}
	for elicitation in store.entries {
		if elicitation.status == .pending && elicitation.request.mode == .form
			&& elicitation.id !in view.request_elicitation_form_states {
			view.request_elicitation_form_states[elicitation.id] = new_elicitation_form_state(elicitation.request.requested_schema.clone(), elicitation.v1_string_patterns.clone())
		} else if elicitation.status != .pending {
			view.request_elicitation_form_states.delete(elicitation.id)
		}
	}
}

pub fn (view &ConversationView) render_request_elicitations(connection &AgentConnection, view_id string, cx &ViewContext) []UiElement {
	store := connection.request_elicitations or { return []UiElement{} }
	handlers := request_elicitation_card_handlers(view_id)
	agent_name := view.agent_server_store.display_names[view.agent.id] or { view.agent.id.clone() }
	mut result := []UiElement{}
	for index, elicitation in store.entries {
		if !should_render_elicitation(&elicitation) { continue }
		mut form := ?ElicitationFormState(none)
		if value := view.request_elicitation_form_states[elicitation.id] { form = value.clone() }
		result << render_elicitation_card(index, &elicitation, agent_name.clone(), form, &handlers)
	}
	return result
}

pub fn request_elicitation_card_handlers(view_id string) ElicitationCardHandlers {
	return ElicitationCardHandlers{
		view_id: view_id
		actions: ['submit_request_elicitation', 'decline_request_elicitation',
			'cancel_request_elicitation', 'dismiss_request_url_elicitation', 'open_url',
			'elicitation_set_boolean', 'elicitation_set_single_select', 'elicitation_set_multi_select']
	}
}

pub fn (mut view ConversationView) update_request_elicitation_form_state(id string, update FormUpdate, mut cx ViewContext) {
	if id in view.request_elicitation_form_states {
		view.request_elicitation_form_states[id].apply(&update)
		view.notify_request_elicitation_renderers(mut cx)
	}
}

pub fn (view &ConversationView) notify_request_elicitation_renderers(mut cx ViewContext) {
	if active := view.active_thread() {
		active.operation('notify', {}, mut cx)
	}
	cx.notify()
}

pub fn (mut view ConversationView) submit_request_elicitation(id string, mut window Window, mut cx ViewContext) {
	store := view.request_elicitation_store() or { return }
	_, elicitation := store.elicitation(id) or { return }
	match elicitation.request.mode {
		.form {
			if id !in view.request_elicitation_form_states { return }
			submission := view.request_elicitation_form_states[id].begin_submission() or { return }
			view.notify_request_elicitation_renderers(mut cx)
			cx.effect(HostEffect{
				kind:       'validate_elicitation_form'
				request_id: id.clone()
				payload:    {
					'generation':         submission.generation.str()
					'values':             json2.encode(submission.values.values)
					'schema':             json2.encode(elicitation.request.requested_schema)
					'v1_string_patterns': json2.encode(submission.v1_string_patterns)
				}
			})
		}
		.url {
			view.respond_to_request_elicitation(id.clone(), acpthread.AcpCreateElicitationResponse{ action: .accept }, mut cx)
		}
		.unknown {}
	}
}

// Completion of the source background validation closure. The generation and
// snapshot guard rejects a response for values that have since been edited.
pub fn (mut view ConversationView) complete_request_elicitation_validation(id string, generation u64, result FormValidationResult, mut cx ViewContext) {
	mut is_current := false
	if id in view.request_elicitation_form_states {
		is_current = view.request_elicitation_form_states[id].validation_matches_current_values(generation)
	}
	if !is_current {
		view.notify_request_elicitation_renderers(mut cx)
		return
	}
	if result.valid {
		view.respond_to_request_elicitation(id.clone(), acpthread.AcpCreateElicitationResponse{ action: .accept, content: result.content.clone() }, mut cx)
	} else {
		view.update_request_elicitation_form_state(id.clone(), FormUpdate{ kind: .errors, errors: result.errors.clone() }, mut cx)
	}
}

pub fn (mut view ConversationView) decline_request_elicitation(id string, mut window Window, mut cx ViewContext) {
	view.respond_to_request_elicitation(id, acpthread.AcpCreateElicitationResponse{ action: .decline }, mut cx)
}

pub fn (mut view ConversationView) cancel_request_elicitation(id string, mut window Window, mut cx ViewContext) {
	view.respond_to_request_elicitation(id, acpthread.AcpCreateElicitationResponse{ action: .cancel }, mut cx)
}

pub fn (mut view ConversationView) dismiss_request_url_elicitation(id string, mut cx ViewContext) {
	view.request_elicitation_form_states.delete(id.clone())
	if mut store := view.request_elicitation_store() {
		store.cancel_elicitation(id.clone(), mut cx.acp)
	}
	view.notify_request_elicitation_renderers(mut cx)
}

pub fn (mut view ConversationView) respond_to_request_elicitation(id string, response acpthread.AcpCreateElicitationResponse, mut cx ViewContext) {
	view.request_elicitation_form_states.delete(id.clone())
	if mut store := view.request_elicitation_store() {
		store.respond_to_elicitation(id.clone(), response.clone(), mut cx.acp)
	}
	cx.notify()
}

pub fn (mut view ConversationView) cancel_request_elicitations(mut cx ViewContext) {
	view.request_elicitation_form_states.clear()
	if mut store := view.request_elicitation_store() { store.clear(mut cx.acp) }
}

pub fn (mut view ConversationView) clear_resolved_request_elicitations(mut cx ViewContext) {
	if connection := view.request_elicitation_connection() {
		view.clear_resolved_request_elicitations_for_connection(connection, mut cx)
	}
}

pub fn (mut view ConversationView) clear_resolved_request_elicitations_for_connection(connection &AgentConnection, mut cx ViewContext) {
	mut store := connection.request_elicitations or { return }
	for id in store.clear_resolved(mut cx.acp) { view.request_elicitation_form_states.delete(id) }
}

pub fn (view &ConversationView) emit_load_error_telemetry(load_error &acpthread.LoadError, mut cx ViewContext) {
	kind := match load_error.kind {
		.unsupported { 'unsupported' }
		.failed_to_install { 'failed_to_install' }
		.exited { 'exited' }
		.other { 'other' }
	}
	cx.effect(HostEffect{
		kind:    'telemetry'
		payload: {
			'event':   'Agent Panel Error Shown'
			'agent':   view.agent.id.clone()
			'kind':    kind
			'message': load_error.str()
		}
	})
}

pub fn (view &ConversationView) copy_saved_input_button(mut cx ViewContext) UiElement {
	return UiElement{
		kind:     'div'
		id:       'copy-saved-agent-input'
		children: [UiElement{
			kind:    'button'
			id:      'copy-saved-agent-input'
			text:    'Copy Saved Input'
			tooltip: 'Copy the original content and receipt evidence as JSON'
			actions: [UiAction{ kind: 'copy_saved_input' }]
		}]
	}
}

pub fn (mut view ConversationView) request_copy_saved_input(mut window Window, mut cx ViewContext) {
	saved := ThreadRecovery.to_json(view.root_session_id, view.recovery, view.saved_submissions.clone()) or {
		view.complete_copy_saved_input(none, err.msg(), mut window, mut cx)
		return
	}
	view.complete_copy_saved_input(saved, none, mut window, mut cx)
}

pub fn (mut view ConversationView) complete_copy_saved_input(saved ?string, failure ?string, mut window Window, mut cx ViewContext) {
	if message := failure {
		view.handle_load_error(acpthread.LoadError{ kind: .other, message: 'Failed to copy saved input: ${message}' }, mut window, mut cx)
	} else if content := saved {
		cx.effect(HostEffect{
			kind:    'write_clipboard'
			payload: {
				'text': content.clone()
			}
		})
	}
}

pub fn (view &ConversationView) render_load_error(load_error &acpthread.LoadError, mut window Window, mut cx ViewContext) UiElement {
	if load_error.kind == .unsupported {
		return view.render_unsupported(load_error.command, load_error.current_version, load_error.minimum_version, mut window, mut cx)
	}
	mut title := 'Failed to Launch'
	mut message := load_error.message.clone()
	match load_error.kind {
		.failed_to_install { title = 'Failed to Install' }
		.exited {
			message = 'Server exited with status ${load_error.status}'
			if stderr := load_error.stderr { message += '\n' + stderr }
		}
		else {}
	}
	return UiElement{
		kind:     'callout'
		text:     title
		style:    {
			'severity': 'error'
			'icon':     'x_circle_filled'
		}
		children: [
			UiElement{ kind: 'description', text: message.clone() },
			UiElement{
				kind:     'actions_slot'
				children: [UiElement{
					kind:     'h_flex'
					style:    {
						'gap': '1'
					}
					children: [
						UiElement{ kind: 'button', id: 'retry-agent-launch', text: 'Retry', tooltip: 'Try to restart the agent', actions: [UiAction{ kind: 'retry_connection' }] },
						view.create_copy_button(message.clone()),
					]
				}]
			},
		]
	}
}

pub fn (view &ConversationView) render_unsupported(path string, version string, minimum_version string, mut window Window, mut cx ViewContext) UiElement {
	heading := 'Upgrade ${view.agent.id} to work with Zed'
	description := if version == '' {
		'Currently using ${path}, which does not report a valid --version'
	} else {
		'Currently using ${path}, which is only version ${version} (need at least ${minimum_version})'
	}
	return UiElement{
		kind:     'v_flex'
		style:    {
			'width':                  'full'
			'padding':                '3.5'
			'gap':                    '2.5'
			'border_top':             '1'
			'border_color':           cx.ui.theme.border.clone()
			'gradient_angle':         '180'
			'gradient_start':         cx.ui.theme.editor_background.clone()
			'gradient_start_opacity': '0.4'
			'gradient_start_stop':    '4'
			'gradient_end':           cx.ui.theme.info_background.clone()
			'gradient_end_opacity':   '0'
			'gradient_end_stop':      '0'
		}
		children: [UiElement{
			kind:     'v_flex'
			style:    {
				'gap': '0.5'
			}
			children: [
				UiElement{ kind: 'label', text: heading },
				UiElement{
					kind:  'label'
					text:  description
					style: {
						'size':  'small'
						'color': 'muted'
					}
				},
			]
		}]
	}
}

pub fn (view &ConversationView) render_markdown(markdown &acpthread.Markdown, style MarkdownStyle, cx &ViewContext) UiElement {
	return render_agent_markdown(markdown, style, view.workspace.clone(), &view.code_span_resolver, cx)
}

pub fn loading_contents_spinner(size string) UiElement {
	return UiElement{
		kind:  'icon'
		text:  'load_circle'
		style: {
			'size':           size
			'color':          'accent'
			'rotate_seconds': '3'
		}
	}
}

pub fn native_available_skills(connection &AgentConnection, session_id string, cx &ViewContext) []AvailableSkill {
	mut skills := []AvailableSkill{}
	if available := connection.available_skills[session_id] {
		for skill in available {
			skills << AvailableSkill{ name: skill.name.clone(), description: skill.description.clone(), source: skill.source.clone(), skill_file_path: skill.skill_file_path.clone(), warning: skill.warning }
		}
	}
	return skills
}

pub fn placeholder_text(agent_name string, has_commands bool) string {
	if agent_name == 'Zed Agent' {
		return 'Message the ${agent_name}, @ to include context, / for commands'
	}
	if has_commands { return 'Message ${agent_name} — @ to include context, / for commands' }
	return 'Message ${agent_name} — @ to include context'
}

pub fn (view &ConversationView) focus_handle(cx &ViewContext) string {
	if active := view.active_thread() { return active.focus_handle.clone() }
	return view.focus_handle.clone()
}

pub fn (view &ConversationView) activation_focus_handle(cx &ViewContext) string {
	if active := view.active_thread() { return active.activation_focus.clone() }
	return view.focus_handle.clone()
}

pub fn render_agent_markdown(markdown &acpthread.Markdown, style MarkdownStyle, workspace string, resolver &AgentCodeSpanResolver, cx &ViewContext) UiElement {
	return UiElement{
		kind:               'markdown'
		text:               markdown.text.clone()
		markdown:           markdown
		markdown_style:     style
		code_span_resolver: resolver.clone()
		style:              {
			'code_block_renderer':    'default'
			'copy_button_visibility': 'visible_on_hover'
			'wrap_button_visibility': 'visible_on_hover'
			'border':                 'false'
			'image_worktree_roots':   json2.encode(resolver.worktree_roots(cx))
		}
		actions:            [
			UiAction{
				kind:    'open_link'
				payload: {
					'workspace': workspace
				}
			},
			UiAction{ kind: 'resolve_code_span' },
			UiAction{
				kind:    'resolve_agent_image'
				payload: {
					'worktree_roots': json2.encode(resolver.worktree_roots(cx))
				}
			},
		]
	}
}

pub fn plan_summary_label(stats &acpthread.PlanStats, entry_count int) string {
	if stats.pending == 0 {
		if stats.cancelled == 0 { return 'All Done' }
		if stats.completed == 0 { return 'Cancelled' }
		return 'Finished'
	}
	if stats.completed == 0 { return '${entry_count} Tasks' }
	return '${stats.completed}/${entry_count}'
}

pub fn plan_label_markdown_style(status acpthread.AcpPlanEntryStatus, window &Window, cx &ViewContext) MarkdownStyle {
	mut style := themed_markdown_style(window, cx)
	style.text_color = cx.ui.theme.text_muted.clone()
	if status == .completed {
		style.strikethrough = true
		style.strikethrough_thickness = 1.0
		style.strikethrough_color = cx.ui.theme.text_muted.clone()
		style.strikethrough_opacity = 0.8
	} else {
		style.strikethrough = false
	}
	return style
}
