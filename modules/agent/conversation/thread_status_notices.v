// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import json2
import modules.agent.sessionnotice
import modules.ui.uicallout

pub fn render_resume_notice(cx &ViewContext) UiElement {
	return ctrl_with_border(ctrl_callout('Resumed Session', 'This agent does not support viewing previous messages. However, your session will still continue from where you last left off.', 'info', []UiElement{}), 'bottom')
}

pub fn (view &ThreadView) render_codex_windows_warning(cx &ViewContext) UiElement {
	return ctrl_with_border(ctrl_callout('Codex on Windows', 'For best performance, run Codex in Windows Subsystem for Linux (WSL2)', 'warning', [
		ctrl_button('open-wsl-modal', 'Open in WSL', 'open_wsl', {}),
		ctrl_button('dismiss', 'Dismiss Warning', 'dismiss_codex_warning', {}),
	]), view.callout_border_position())
}

// Lower the callout tree to the conversation renderer, binding the action
// only to its button so the rest of the notice remains selectable.
fn callout_element(node &uicallout.Element, focus ?string) UiElement {
	mut result := UiElement{
		kind: node.kind.clone()
		id: node.id.clone()
		style: node.attributes.clone()
	}
	for style in node.styles { result.style[style] = 'true' }
	if text := node.text { result.text = text.get().clone() }
	if node.icon != '' { result.style['icon'] = node.icon.clone() }
	if node.color != '' { result.style['color'] = node.color.clone() }
	if node.height != 0 { result.style['height_px'] = node.height.str() }
	if node.min_height != 0 { result.style['min_height_px'] = node.min_height.str() }
	if node.border_color != '' { result.style['border_color'] = node.border_color.clone() }
	if node.background != '' {
		result.style['background'] = node.background.clone()
		result.style['background_opacity'] = node.background_opacity.str()
	}
	if tooltip := node.attributes['tooltip'] { result.tooltip = tooltip.clone() }
	if token := node.attributes['dismiss'] {
		if token != '' && focus != none {
			result.actions << ctrl_action('dismiss_notice', {
				'id': token.clone()
				'focus_handle': focus.clone()
			})
		}
	}
	for child in node.children { result.children << callout_element(&child, focus) }
	return result
}

pub fn (view &ThreadView) render_session_notices(cx &ViewContext) ?UiElement {
	if view.thread.notices.len == 0 { return none }
	focus := view.activation_focus_handle()
	list := sessionnotice.session_notice_list('session-notices')
	mut style := list.attributes.clone()
	for flag in list.styles { style[flag] = 'true' }
	style['direction'] = 'column'
	mut rows := []UiElement{}
	for entry in view.thread.notices {
		title := if entry.notice.title == '' { entry.notice.message.clone() } else { entry.notice.title.clone() }
		mut detail := ?string(none)
		if text := entry.notice.description { detail = text.clone() }
		notice := sessionnotice.Notice{
			severity: entry.notice.severity.clone()
			title: title
			description: detail
		}
		tree := sessionnotice.new('session-notice:${entry.id}', &notice, entry.id.str()).render(f32(cx.thread_entries.line_height))
		mut row := callout_element(&tree, focus)
		row.kind = 'session_notice'
		row.style['notice'] = json2.encode(entry.notice)
		rows << row
	}
	return UiElement{kind: 'session_notice_list', id: list.id.clone(), style: style, children: rows}
}

// Skill subscriptions compare the entire issue, including its error message.
// A changed issue becomes visible; a dismissal survives only while that same
// issue is present in the source's latest issue list.
pub fn (mut view ThreadView) replace_skill_loading_issues(issues []SkillLoadingIssue, mut cx ViewContext) {
	mut dismissed := []SkillLoadingIssue{}
	for issue in view.controls.dismissed_skill_loading_issues {
		if issue in issues { dismissed << issue.clone() }
	}
	view.controls.dismissed_skill_loading_issues = dismissed
	mut visible := []SkillLoadingIssue{}
	for issue in issues {
		if issue !in view.controls.dismissed_skill_loading_issues { visible << issue.clone() }
	}
	view.controls.skill_loading_issues = visible
	cx.notify()
}

pub fn (view &ThreadView) render_skill_loading_issues(cx &ViewContext) []UiElement {
	mut descriptions := []SkillLoadingIssue{}
	for issue in view.controls.skill_loading_issues {
		if issue.kind == .description_too_long { descriptions << issue.clone() }
	}
	mut result := []UiElement{}
	if warning := view.render_skill_description_warnings(descriptions, cx) {
		result << ctrl_with_border(warning, view.callout_border_position())
	}
	mut index := 0
	for issue in view.controls.skill_loading_issues {
		if issue.kind == .description_too_long { continue }
		title := if issue.kind == .load_failed {
			'Skill Failed to Load'
		} else {
			'Skill Omitted from Model Catalog'
		}
		mut open := ctrl_button('open-skill-file:${index}', 'Open Skill', 'open_skill', {
			'path': issue.path.clone()
		})
		open.style['button_style'] = 'outlined'
		dismiss := ctrl_button('dismiss-skill-issue:${index}', 'Dismiss', 'dismiss_skill_issues', {
			'issues': json2.encode([issue.clone()])
		})
		result << ctrl_with_border(ctrl_callout(title, '${issue.message}\n${issue.path}', 'warning', [
			open,
			dismiss,
		]), view.callout_border_position())
		index++
	}
	return result
}

pub fn (view &ThreadView) render_skill_description_warnings(issues []SkillLoadingIssue, cx &ViewContext) ?UiElement {
	if issues.len == 0 { return none }
	title := if issues.len == 1 {
		'1 Skill Loaded with a Long Description'
	} else {
		'${issues.len} Skills Loaded with Long Descriptions'
	}
	mut rows := [ctrl_label('Ensure skill descriptions are at most 1024 characters; longer ones may consume more model-context tokens.')]
	for index, issue in issues {
		mut row := ctrl_button('skill-description:${index}', skill_issue_file_label(issue.path), 'open_skill', {
			'path': issue.path.clone()
		})
		row.tooltip = issue.path.clone()
		row.style['button_style'] = 'transparent'
		row.style['align'] = 'left'
		row.style['icon'] = 'file'
		rows << row
	}
	return ctrl_callout(title, '', 'warning', [
		UiElement{ kind: 'description_slot', children: rows },
		ctrl_button('dismiss-skill-description-warnings', 'Dismiss', 'dismiss_skill_issues', {
			'issues': json2.encode(issues)
		}),
	])
}

pub fn (view &ThreadView) render_external_source_prompt_warning(cx &ViewContext) UiElement {
	return ctrl_with_border(ctrl_callout('Review Before Sending', 'This prompt was pre-filled by an external link. Read it carefully before you submit it to the model.', 'warning', [ctrl_button('dismiss-external-source-prompt-warning', 'Dismiss Warning', 'dismiss_external_prompt', {})]), view.callout_border_position())
}

pub fn (view &ThreadView) render_multi_root_callout(cx &ViewContext) ?UiElement {
	if view.multi_root_callout_dismissed || view.as_native_connection(cx) != none { return none }
	if cx.thread_controls.supports_additional_directories[view.session_id] { return none }
	if !cx.ui.workspace.available { return none }
	count := cx.thread_controls.visible_worktree_counts[view.project_id] or { cx.ui.workspace.project_root_names.len }
	if count <= 1 { return none }
	dirs := view.thread.work_dirs() or { return none }
	mut active_dir := 'one folder'
	if dirs.len > 0 {
		component := ctrl_file_component(dirs[0], cx.thread_controls.platform == 'windows')
		if component != '' { active_dir = component }
	}
	return ctrl_with_border(ctrl_callout("This agent doesn't currently support multi-root workspaces", 'It currently only operates by default on "${active_dir}".', 'warning', [ctrl_button('dismiss-multi-root-callout', 'Dismiss', 'dismiss_multi_root', {})]), view.callout_border_position())
}

pub fn (view &ThreadView) render_new_version_callout(version string, cx &ViewContext) UiElement {
	has_version := version != ''
	mut button := ctrl_button('update-button', if has_version {
		'Update to v${version}'
	} else {
		'Reconnect'
	}, 'reset_server', {})
	button.style['button_style'] = 'tinted_accent'
	return UiElement{
		kind:     'v_flex'
		style:    {
			'width':   'full'
			'justify': 'end'
		}
		children: [UiElement{
			kind:     'h_flex'
			style:    {
				'padding':       '2'
				'padding_right': '3'
				'width':         'full'
				'gap':           '1.5'
				'border_bottom': '1'
				'background':    'element_background'
			}
			children: [
				UiElement{
					kind:     'h_flex'
					style:    {
						'flex': '1'
						'gap':  '1.5'
					}
					children: [
						UiElement{
							kind:  'icon'
							text:  'download'
							style: {
								'color': 'accent'
								'size':  'small'
							}
						},
						ctrl_label(if has_version {
							'New Version Available'
						} else {
							'Agent Update Available'
						}),
					]
				},
				button,
			]
		}]
	}
}

pub fn (view &ThreadView) render_token_limit_callout(cx &ViewContext) ?UiElement {
	if view.token_limit_callout_dismissed || view.as_native_thread(cx) == none { return none }
	usage := view.thread.token_usage() or { return none }
	if usage.max_tokens >= 80000 { return none }
	if usage.ratio() == .normal { return none }
	severity, title := if usage.ratio() == .warning {
		'warning', 'Thread reaching the token limit soon'
	} else {
		'error', 'Thread reached the token limit'
	}
	return ctrl_with_border(ctrl_callout(title, 'To continue, run /compact or start a new thread and @-mention this one', severity, [
		ctrl_button('start-new-thread', 'Start New Thread', 'new_thread_from_summary', {
			'session_id': view.session_id.clone()
		}),
		view.dismiss_error_button(cx),
	]), view.callout_border_position())
}

pub fn (view &ThreadView) data_retention_fallback_model(cx &ViewContext) ?LanguageModelSnapshot {
	native := ctrl_native(view, cx) or { return none }
	model := native.model or { return none }
	fallback := model.refusal_fallback_model_id or { return none }
	for candidate in cx.thread_controls.available_models {
		if candidate.provider_id == model.provider_id && candidate.id == fallback {
			return candidate.clone()
		}
	}
	return none
}

pub fn (view &ThreadView) render_data_retention_consent_error(cx &ViewContext) UiElement {
	mut children := [UiElement{
		kind:     'description_slot'
		children: [
			ctrl_label('Anthropic will retain inference logs.'),
			ctrl_button('data-retention-learn-more', 'Learn More', 'open_url', {
				'url': 'https://support.claude.com/en/articles/15425996-data-retention-practices-for-mythos-class-models'
			}),
		]
	}]
	if fallback := view.data_retention_fallback_model(cx) {
		children << ctrl_button('switch-data-retention-fallback', 'Switch to ${fallback.name}', 'switch_retention_fallback', {})
	}
	mut accept := ctrl_button('accept-data-retention', 'Accept', 'accept_retention', {})
	accept.style['button_style'] = 'tinted_warning'
	children << accept
	children << view.dismiss_error_button(cx)
	return ctrl_callout('Note: ${view.current_model_name(cx)} cannot be offered with Zero Data Retention.', '', 'warning', children)
}

pub fn (mut view ThreadView) accept_data_retention_and_resend(mut cx ViewContext) {
	id := cx.allocate_task_id()
	view.controls.pending_actions[id] = ThreadControlContinuation{ id: id, kind: 'retention_settings', session_id: view.session_id.clone() }
	cx.effect(HostEffect{
		kind:       'settings.update_with_completion'
		session_id: view.session_id.clone()
		task_id:    id
		payload:    {
			'telemetry.anthropic_retention': 'true'
			'require_in_memory_settings':    'true'
		}
	})
}

pub fn (mut view ThreadView) switch_to_data_retention_fallback_and_resend(mut cx ViewContext) {
	fallback := view.data_retention_fallback_model(&cx) or { return }
	native := ctrl_native(view, &cx) or { return }
	if !native.model_selector_available { return }
	id := cx.allocate_task_id()
	model_id := fallback.provider_id + '/' + fallback.id
	view.controls.pending_actions[id] = ThreadControlContinuation{ id: id, kind: 'retention_model', model_id: model_id.clone(), selected_model: fallback.clone(), session_id: view.session_id.clone() }
	cx.effect(HostEffect{
		kind:       'agent_model_selector.select'
		session_id: view.session_id.clone()
		task_id:    id
		payload:    {
			'model_id':         model_id
			'await_completion': 'true'
		}
	})
}

// The host calls this only after both settings persistence and the in-memory
// settings update (or model selection) have completed. Pending, stale and failed
// operations never resend a prompt.
pub fn (mut view ThreadView) complete_thread_control_action(id u64, error ?string, mut cx ViewContext) bool {
	mut continuation := view.controls.pending_actions[id] or { return false }
	if continuation.session_id != view.session_id || continuation.completed { return false }
	continuation.completed = true
	if message := error {
		continuation.error = message.clone()
		view.controls.pending_actions[id] = continuation
		cx.log_error(message.clone())
		return true
	}
	kind := continuation.kind.clone()
	if kind == 'retention_model' {
		view.core.model_id = continuation.model_id.clone()
		if model := continuation.selected_model {
			view.active_model_name = model.name.clone()
			view.core.connection.active_model_names[view.session_id.clone()] = model.name.clone()
			if mut native := ctrl_native(view, &cx) {
				native.model = model.clone()
				native.resolution = .ready
				native.selected_model_id = model.id.clone()
				native.selected_provider_id = model.provider_id.clone()
				cx.thread_controls.native_threads[view.session_id.clone()] = native
			}
		}
	}
	view.controls.pending_actions[id] = continuation
	if kind in ['retention_settings', 'retention_model'] { view.retry_generation(mut cx) }
	return true
}
