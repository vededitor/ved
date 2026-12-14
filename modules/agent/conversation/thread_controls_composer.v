// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

fn ctrl_editor_empty(editor &MessageEditor) bool {
	return editor.text == '' && editor.draft.len == 0 && editor.selections.len == 0 && editor.dragged_files.len == 0
}

pub fn (mut view ThreadView) render_message_editor(mut window Window, mut cx ViewContext) UiElement {
	if view.is_subagent() {
		mut children := []UiElement{}
		if view.config_options_view && view.controls.config_options_read_only {
			children << UiElement{
				kind:  'config_options'
				style: {
					'read_only': 'true'
				}
			}
		}
		return UiElement{
			kind:     'h_flex'
			children: children
			style:    {
				'padding_x': '2'
				'padding_y': '1'
			}
		}
	}
	has_messages := view.has_visible_conversation(&cx)
	fills_container := !has_messages || view.editor_expanded
	mut editor_children := [UiElement{
		kind:  'message_editor'
		id:    view.message_editor.focus_handle.clone()
		text:  view.message_editor.text.clone()
		style: {
			'read_only': view.message_editor.read_only.str()
		}
	}]
	if has_messages {
		mut expand := ctrl_button('toggle-height', if view.editor_expanded {
			'Minimize Message Editor'
		} else {
			'Expand Message Editor'
		}, 'expand_editor', {})
		expand.style['icon'] = if view.editor_expanded { 'minimize' } else { 'maximize' }
		expand.style['position'] = 'top-right'
		editor_children << expand
	}
	mut left := [view.render_add_context_button(&cx), view.render_follow_toggle(&cx)]
	if view.config_options_view {
		left << view.controls.config_response_controls.clone()
	} else {
		if fast := view.render_fast_mode_control(&cx) { left << fast }
		if thinking := view.render_thinking_control(&cx) { left << thinking }
	}
	mut right := []UiElement{}
	if status := view.render_activity_status_label(&cx) { right << status }
	if view.message_editor.read_only {
		right << ctrl_button('discard-protected-draft', 'Discard draft', 'discard_draft', {})
	}
	if usage := view.render_token_usage(&cx) { right << usage }
	if indicator := view.render_thread_only_indicator(&cx) { right << indicator }
	if view.profile_selector { right << UiElement{ kind: 'profile_selector' } }
	if view.config_options_view {
		right << UiElement{ kind: 'config_options' }
	} else {
		if view.mode_selector { right << UiElement{ kind: 'mode_selector' } }
		if view.model_selector { right << UiElement{ kind: 'model_selector' } }
	}
	right << view.render_send_button(&cx)
	mut body_style := ctrl_bound_style(&cx)
	body_style['height_full'] = fills_container.str()
	body_style['justify'] = 'between'
	body_style['gap'] = '2'
	return UiElement{
		kind:     'h_flex'
		id:       'thread-message-composer'
		style:    {
			'background': cx.ui.theme.editor_background.clone()
			'padding_y':  '2'
			'border_top': has_messages.str()
			'height':     if !has_messages {
				'full'
			} else if view.editor_expanded {
				'80vh'
			} else {
				'auto'
			}
		}
		actions:  [ctrl_action('editor_move_up', {}), ctrl_action('expand_editor', {})]
		children: [UiElement{
			kind:     'v_flex'
			style:    body_style
			children: [
				UiElement{
					kind:     'v_flex'
					children: editor_children
					style:    {
						'flex_1':   fills_container.str()
						'position': 'relative'
					}
				},
				UiElement{
					kind:     'h_flex'
					style:    {
						'wrap':    'true'
						'justify': 'between'
					}
					children: [UiElement{
						kind:     'h_flex'
						children: left
						style:    {
							'wrap': 'true'
						}
					}, UiElement{
						kind:     'h_flex'
						children: right
						style:    {
							'wrap': 'true'
						}
					}]
				},
			]
		}]
	}
}

pub fn (view &ThreadView) render_thread_only_indicator(cx &ViewContext) ?UiElement {
	native := ctrl_native(view, cx) or { return none }
	if !native.thread_only { return none }
	mut children := [ctrl_label('Thread-Only Mode'),
		ctrl_label("Changes to the model, profile and other options in this thread aren't saved as your defaults."),
		ctrl_divider()]
	if native.can_reset_to_defaults {
		children << ctrl_button('reset-defaults', 'Reset to Defaults', 'reset_defaults', {})
	}
	children << ctrl_button('save-defaults', 'Save as Default', 'save_defaults', {})
	return UiElement{
		kind:     'popover'
		id:       'thread-only-menu'
		tooltip:  'Thread-Only Mode'
		style:    {
			'anchor':           'bottom_right'
			'trigger':          'accent_dot'
			'trigger_width_px': '24'
			'offset_y':         '-2'
		}
		children: children
	}
}

pub fn (view &ThreadView) render_activity_status_label(cx &ViewContext) ?UiElement {
	mut id := ''
	mut label := ''
	mut tooltip := ''
	match view.thread.foreground_activity() {
		.unconfirmed {
			id = 'activity-unconfirmed'
			label = 'Activity unconfirmed'
			tooltip = 'The session is attached, but the agent has not reported its activity. You can send manually; automatic sends wait for confirmed Idle.'
		}
		.unknown {
			id = 'activity-unknown'
			label = 'Activity unknown'
			tooltip = "The agent can't currently tell whether it is working. You can send manually; automatic sends wait for confirmed Idle."
		}
		.idle {
			background := view.thread.background_work() or { []acpthread.AcpBackgroundWork{} }
			if background.len == 0 { return none }
			id = 'activity-background'
			label = if background.len == 1 {
				'1 task in background'
			} else {
				'${background.len} tasks in background'
			}
			tooltip = 'The agent finished responding, but work it started keeps running in the background, such as a dev server or a scheduled task.'
		}
		.running, .requires_action { return none }
	}
	return UiElement{
		kind:    'label'
		id:      id
		text:    label
		tooltip: tooltip
		style:   {
			'color': 'muted'
			'size':  'small'
		}
	}
}

pub fn (view &ThreadView) render_queue_steer_button(entry_id u64, index int, is_next bool, steer_on bool, cx &ViewContext) UiElement {
	mut button := ctrl_button('steer:${index}', 'Steer', 'queue_steer', {
		'entry_id': entry_id.str()
	})
	button.tooltip = 'Interrupt the agent at its next step to send this message. When off, queued messages wait for the agent to finish.'
	button.style['selected'] = steer_on.str()
	button.style['selected_style'] = 'tinted_accent'
	if is_next {
		button.style['keybinding'] = 'ToggleSteerFirstQueuedMessage'
		button.style['focus'] = view.message_editor.focus_handle.clone()
	}
	return button
}

pub fn (view &ThreadView) render_message_queue_entries(window &Window, cx &ViewContext) UiElement {
	is_native := view.as_native_thread(cx) != none
	mut rows := []UiElement{}
	for index, entry in view.message_queue.entries {
		is_next := index == 0
		focused := window.is_focused(entry.editor.focus_handle.clone())
		mut actions := []UiElement{}
		if focused {
			actions << ctrl_button('edit:${index}', 'Edit Queued Message', 'queue_edit', {
				'entry_id': entry.id.str()
			})
		} else {
			mut remove := ctrl_button('delete:${index}', 'Remove Message from Queue', 'queue_remove', {
				'entry_id': entry.id.str()
			})
			if is_next { remove.style['keybinding'] = 'RemoveFirstQueuedMessage' }
			actions << remove
			mut edit := ctrl_button('edit:${index}', 'Edit', 'queue_edit', {
				'entry_id': entry.id.str()
			})
			edit.style['icon'] = 'pencil'
			if is_next {
				edit.style['keybinding'] = 'EditFirstQueuedMessage'
				edit.style['focus'] = view.message_editor.focus_handle.clone()
			}
			actions << edit
		}
		if is_native {
			actions << view.render_queue_steer_button(entry.id, index, is_next, entry.steer, cx)
		}
		mut send := ctrl_button(if focused {
			'send_now_focused:${index}'
		} else {
			'send_now:${index}'
		}, 'Send Now', 'queue_send', {
			'entry_id': entry.id.str()
		})
		if focused {
			send.style['keybinding'] = 'SendImmediately'
			send.style['focus'] = entry.editor.focus_handle.clone()
			send.style['button_style'] = 'outlined'
		} else if is_next {
			send.style['button_style'] = 'outlined'
			if ctrl_editor_empty(view.message_editor) {
				send.style['keybinding'] = if view.message_queue.can_fast_track() {
					'Chat'
				} else {
					'SendNextQueuedMessage'
				}
			}
		}
		actions << send
		rows << UiElement{
			kind:     'h_flex'
			id:       'queue-entry:${entry.id}'
			style:    {
				'group':         'queue_entry'
				'wrap':          'true'
				'border_bottom': (index < view.message_queue.entries.len - 1).str()
				'background':    cx.ui.theme.editor_background.clone()
			}
			children: [
				UiElement{
					kind:    'icon'
					id:      'next_in_queue'
					text:    'circle'
					tooltip: if is_next {
						'Next in Queue'
					} else {
						'In Queue'
					}
					style:   {
						'color': if is_next { 'accent' } else { 'muted' }
					}
				},
				UiElement{
					kind:  'message_editor'
					id:    entry.editor.focus_handle.clone()
					text:  entry.editor.text.clone()
					style: {
						'min_width_px': '120'
						'flex':         '1'
					}
				},
				UiElement{
					kind:     'h_flex'
					children: actions
					style:    {
						'visible_on_hover': if !focused && !is_next { 'queue_entry' } else { '' }
						'justify':          'end'
					}
				},
			]
		}
	}
	return UiElement{
		kind:     'v_flex'
		id:       'message_queue_list'
		style:    {
			'max_height': '40'
			'overflow_y': 'scroll'
		}
		children: rows
	}
}

pub fn (view &ThreadView) supports_split_token_display(cx &ViewContext) bool {
	native := ctrl_native(view, cx) or { return false }
	model := native.model or { return false }
	return model.split_token_display
}

pub struct TokenUsageTooltip implements IClone {
pub mut:
	percentage              string
	used                    string
	max                     string
	input_tokens            string
	output_tokens           string
	input_max               string
	output_max              string
	show_split              bool
	cost_label              ?string
	global_agents_md_loaded bool
	project_entry_ids       []string
	workspace               string
}

pub fn (tooltip &TokenUsageTooltip) render(cx &ViewContext) UiElement {
	mut children := [ctrl_label('Context')]
	if tooltip.show_split {
		children << ctrl_label('Input: ${tooltip.input_tokens} / ${tooltip.input_max}')
		children << ctrl_label('Output: ${tooltip.output_tokens} / ${tooltip.output_max}')
	} else {
		children << ctrl_label('${tooltip.percentage} • ${tooltip.used} / ${tooltip.max}')
	}
	if cost := tooltip.cost_label {
		children << ctrl_divider()
		children << ctrl_label('Cost')
		children << ctrl_label(cost.clone())
	}
	if tooltip.global_agents_md_loaded || tooltip.project_entry_ids.len > 0 {
		children << ctrl_divider()
		children << ctrl_label('Rules')
		if tooltip.global_agents_md_loaded {
			children << ctrl_button('open-global-agents-md', '1 global rule', 'open_global_rules', {
				'workspace': tooltip.workspace.clone()
			})
		}
		if tooltip.project_entry_ids.len > 0 {
			count := tooltip.project_entry_ids.len
			children << ctrl_button('open-project-rules', '${count} ' + if count == 1 {
				'project rule'
			} else {
				'project rules'
			}, 'open_project_rules', {
				'workspace': tooltip.workspace.clone()
				'entry_ids': tooltip.project_entry_ids.join('\n')
			})
		}
	}
	return UiElement{
		kind:     'tooltip'
		children: children
		style:    {
			'min_width':       '40'
			'separator_color': 'text_disabled/0.6'
		}
	}
}

pub fn (view &ThreadView) render_token_usage(cx &ViewContext) ?UiElement {
	usage := view.thread.token_usage() or { return none }
	show_split := view.supports_split_token_display(cx)
	cost_label := if cost := view.thread.cost() {
		?string(if cost.amount > 0.0 && cost.amount < 0.01 {
			'${cost.amount:.4f} ${cost.currency}'
		} else {
			'${cost.amount:.2f} ${cost.currency}'
		})
	} else {
		?string(none)
	}
	ratio := if usage.max_tokens > 0 {
		f32(usage.used_tokens) / f32(usage.max_tokens)
	} else {
		f32(0)
	}
	mut max_input := usage.max_tokens
	mut max_output := u64(0)
	mut project_entries := []string{}
	if native := ctrl_native(view, cx) {
		max_input = native.input_token_capacity or { usage.max_tokens }
		if model := native.model { max_output = model.max_output_tokens or { u64(0) } }
		project_entries = native.project_rule_entry_ids.clone()
	}
	tooltip := TokenUsageTooltip{ percentage: '${u32(f64(ratio) * 100.0 + 0.5)}%', used: ctrl_humanize_tokens(usage.used_tokens), max: ctrl_humanize_tokens(usage.max_tokens), input_tokens: ctrl_humanize_tokens(usage.input_tokens), output_tokens: ctrl_humanize_tokens(usage.output_tokens), input_max: ctrl_humanize_tokens(max_input), output_max: ctrl_humanize_tokens(max_output), show_split: show_split, cost_label: cost_label, global_agents_md_loaded: cx.thread_controls.global_agents_md_loaded, project_entry_ids: project_entries, workspace: view.workspace.clone() }
	mut rings := []UiElement{}
	if show_split {
		for ring in [
			TokenRing{ direction: 'up', value: usage.input_tokens, maximum: max_input },
			TokenRing{ direction: 'down', value: usage.output_tokens, maximum: max_output },
		] {
			progress := if ring.maximum > 0 { f32(ring.value) / f32(ring.maximum) } else { f32(0) }
			rings << UiElement{
				kind:  'circular_progress'
				style: {
					'icon':      'arrow_' + ring.direction
					'value':     ring.value.str()
					'max':       ring.maximum.str()
					'size_px':   '16'
					'stroke_px': '2'
					'color':     if progress >= 0.85 { 'warning' } else { 'text_muted' }
				}
			}
		}
	} else {
		rings << UiElement{
			kind:  'circular_progress'
			style: {
				'value':     usage.used_tokens.str()
				'max':       usage.max_tokens.str()
				'size_px':   '16'
				'stroke_px': '2'
				'color':     if ratio >= 0.85 { 'warning' } else { 'text_muted' }
			}
		}
	}
	rings << tooltip.render(cx)
	return UiElement{
		kind:     'h_flex'
		id:       if show_split {
			'split_token_usage'
		} else {
			'circular_progress_tokens'
		}
		children: rings
		style:    {
			'hoverable_tooltip': 'true'
			'margin_right':      '1'
		}
	}
}

struct TokenRing {
	direction string
	value     u64
	maximum   u64
}

pub fn (view &ThreadView) render_send_button(cx &ViewContext) UiElement {
	empty := ctrl_editor_empty(view.message_editor)
	status := view.thread.status()
	generating := status == .generating
	unconfirmed := status == .unconfirmed
	if view.is_loading_contents {
		return UiElement{ kind: 'div', id: 'loading-message-content', tooltip: 'Loading Added Context…', children: [loading_contents_spinner('default')] }
	}
	if (generating || unconfirmed) && empty {
		mut stop := ctrl_button('stop-generation', 'Stop', 'cancel_generation', {})
		stop.tooltip = if unconfirmed {
			'Request Stop (Activity Unconfirmed)'
		} else {
			'Stop Generation'
		}
		stop.style['icon'] = 'stop'
		stop.style['color'] = 'error'
		stop.style['button_style'] = 'tinted_error'
		stop.style['keybinding'] = 'Cancel'
		return stop
	}
	mut send := ctrl_disabled(ctrl_button('send-message', 'Send', 'send', {}), empty && !generating)
	send.style['icon'] = if generating { 'queue_message' } else { 'send' }
	send.style['button_style'] = 'filled'
	send.style['color'] = if empty && !generating { 'muted' } else { 'accent' }
	send.style['keybinding'] = 'Chat'
	send.tooltip = if empty && !generating {
		'Type to Send'
	} else if generating {
		'Queue and Send; Send Immediately'
	} else {
		'Send Message'
	}
	if generating {
		send.style['secondary_keybinding'] = 'SendImmediately'
		send.style['focus'] = view.message_editor.focus_handle.clone()
	}
	return send
}

pub fn (view &ThreadView) render_add_context_button(cx &ViewContext) UiElement {
	return UiElement{
		kind:     'popover'
		id:       'add-context-menu'
		text:     'Add Context'
		style:    {
			'icon':     'plus'
			'anchor':   'bottom_left'
			'offset_y': '-2'
			'focus':    view.message_editor.focus_handle.clone()
		}
		actions:  [ctrl_action('open_context_menu', {})]
		children: [view.build_add_context_menu(&Window{}, cx)]
	}
}

pub fn (view &ThreadView) build_add_context_menu(window &Window, cx &ViewContext) UiElement {
	mut items := []UiElement{}
	for label, kind in {
		'Files & Directories': 'file'
		'Symbols':             'symbol'
		'Threads':             'thread'
	} {
		items << ctrl_button('add-context:${kind}', label, 'insert_context_type', {
			'kind': kind.clone()
		})
	}
	if view.session_capabilities.available_skills.len > 0 {
		mut skills := []UiElement{}
		for skill in view.session_capabilities.available_skills {
			skills << skill_menu_entry(&skill, view.message_editor)
		}
		items << UiElement{
			kind:     'submenu'
			text:     'Skills'
			children: skills
			style:    {
				'icon': 'sparkle'
			}
		}
	}
	items << ctrl_disabled(ctrl_button('add-context:image', 'Image', 'add_images', {}), !view.session_capabilities.prompt_capabilities.image)
	items << ctrl_disabled(ctrl_button('add-context:selection', 'Selection', 'add_selection', {}), !cx.thread_controls.has_editor_selection && !cx.thread_controls.has_terminal_selection)
	items << ctrl_disabled(ctrl_button('add-context:branch', 'Branch Diff', 'add_branch_diff', {}), !view.session_capabilities.prompt_capabilities.embedded_context)
	return UiElement{
		kind:     'context_menu'
		id:       'thread-add-context'
		children: items
		style:    {
			'key_context': 'AddContextMenu'
		}
	}
}

pub fn skill_menu_entry(skill &AvailableSkill, editor &MessageEditor) UiElement {
	mut button := ctrl_button('skill:${skill.skill_file_path}', '${skill.name} (${skill.source})', 'insert_skill', {
		'name':         skill.name.clone()
		'source':       skill.source.clone()
		'path':         skill.skill_file_path.clone()
		'description':  skill.description.clone()
		'editor_focus': editor.focus_handle.clone()
	})
	button.style['icon'] = 'sparkle'
	return button
}

pub fn (view &ThreadView) render_follow_toggle(cx &ViewContext) UiElement {
	following := view.is_following(cx)
	name := if view.agent_id == 'zed' || view.agent_id == 'Zed Agent' {
		'the ' + view.agent_id
	} else {
		view.agent_id.clone()
	}
	mut button := ctrl_button('follow-agent', if following {
		'Stop Following ${name}'
	} else {
		'Follow ${name}'
	}, 'toggle_following', {})
	button.tooltip = if following {
		button.text.clone()
	} else {
		button.text + "; Track the agent's location as it reads and edits files."
	}
	button.style['icon'] = 'crosshair'
	button.style['selected'] = following.str()
	button.style['selected_icon_color'] = 'agent_cursor'
	return button
}
