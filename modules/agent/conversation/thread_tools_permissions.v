// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import modules.agent.unicodeconfusables

fn (view &ThreadView) te_sandbox_docs_url(section ?string, cx &ViewContext) string {
	if slug := section { return '${cx.thread_entries.sandbox_docs_url}#${slug}' }
	return cx.thread_entries.sandbox_docs_url.clone()
}

pub fn (view &ThreadView) render_sandbox_docs_link(id string, section ?string, cx &ViewContext) UiElement {
	url := view.te_sandbox_docs_url(section, cx)
	mut button := te_button(id, 'View Sandboxing Docs', 'open_url', {
		'url': url.clone()
	}, false)
	button.style['color'] = 'muted'
	button.tooltip = 'Open Docs\n${url}'
	button.children << te_icon('arrow_up_right', 'muted')
	return button
}

pub fn (view &ThreadView) render_sandbox_authorization_details(entry_ix int, tool_call_id string, details &acpthread.SandboxAuthorizationDetails, window &Window, cx &ViewContext) UiElement {
	has_network := details.network_all_hosts || details.network_hosts.len > 0
	has_write := details.allow_fs_write_all || details.write_paths.len > 0
	if !has_network && !has_write && !details.unsandboxed && details.reason == '' {
		return UiElement{ kind: 'empty' }
	}
	mut children := []UiElement{}
	if ThreadView.confusable_warning_enabled(cx) {
		findings := ThreadView.sandbox_confusable_findings(details, cx)
		if findings.len > 0 {
			children << view.render_sandbox_confusable_warning(tool_call_id, findings, window, cx)
		}
	}
	if has_network {
		summary := if details.network_all_hosts {
			'any host'
		} else {
			'${details.network_hosts.len} ${if details.network_hosts.len == 1 {
				'host'
			} else {
				'hosts'
			}}'
		}
		has_list := !details.network_all_hosts && details.network_hosts.len > 0
		open := !view.collapsed_sandbox_network_details[tool_call_id]
		mut header := te_wrapped('row', 'sandbox-network-details-header-${entry_ix}', {
			'padding_x': '8'
			'padding_y': '4'
			'justify':   'between'
		}, [te_label('Network access'), te_label('•'), te_label(summary)])
		if has_list {
			header.actions << UiAction{
				kind:    'thread_entry.toggle_sandbox_network'
				payload: {
					'tool_call_id': tool_call_id.clone()
				}
			}
			header.style['cursor'] = 'pointer'
			header.style['hover_background'] = 'element_hover'
			header.children << te_icon(if open { 'chevron_up' } else { 'chevron_down' }, 'muted')
		}
		mut section := [header]
		if has_list && open {
			mut hosts := details.network_hosts.clone()
			hosts.sort()
			for index, host in hosts {
				section << te_wrapped('row', '', {
					'min_width':     '0'
					'padding_x':     '8'
					'padding_y':     '6'
					'background':    'editor_background'
					'border_bottom': (index < hosts.len - 1).str()
					'border_color':  'border'
					'font':          'buffer'
					'text_size':     'xsmall'
				}, [te_label(host)])
			}
		}
		children << te_node('column', '', '', section)
	}
	if has_write {
		summary := if details.allow_fs_write_all {
			'unrestricted except Git metadata'
		} else {
			'${details.write_paths.len} ${if details.write_paths.len == 1 {
				'path'
			} else {
				'paths'
			}}'
		}
		has_list := !details.allow_fs_write_all && details.write_paths.len > 0
		open := !view.collapsed_sandbox_authorization_details[tool_call_id]
		mut header := te_wrapped('row', 'sandbox-authorization-details-header-${entry_ix}', {
			'padding_x': '8'
			'padding_y': '4'
			'justify':   'between'
		}, [te_label('Write Access'), te_label('•'), te_label(summary)])
		if has_list {
			header.actions << UiAction{
				kind:    'thread_entry.toggle_sandbox_paths'
				payload: {
					'tool_call_id': tool_call_id.clone()
				}
			}
			header.style['cursor'] = 'pointer'
			header.style['hover_background'] = 'element_hover'
			header.children << te_icon(if open { 'chevron_up' } else { 'chevron_down' }, 'muted')
		}
		mut section := [header]
		if has_list && open {
			mut paths := details.write_paths.clone()
			paths.sort_with_compare(fn (a &acpthread.GrantedWritePath, b &acpthread.GrantedWritePath) int {
				av := a.resolved or { a.requested }
				bv := b.resolved or { b.requested }
				return compare_strings(av, bv)
			})
			for index, path in paths {
				section << view.render_sandbox_authorization_path_row(entry_ix, index, &path, cx)
			}
		}
		children << te_node('column', '', '', section)
	}
	if details.unsandboxed {
		children << te_wrapped('row', '', {
			'padding_x': '8'
			'padding_y': '4'
			'gap':       '6'
		}, [te_icon('warning', 'warning'), te_label('Runs without the OS sandbox')])
	}
	if details.reason != '' {
		children << te_wrapped('column', '', {
			'padding_x': '8'
			'padding_y': '4'
			'gap':       '2'
		}, [te_label('Reason'), UiElement{
			kind:  'label'
			text:  details.reason.clone()
			style: {
				'size': 'small'
			}
		}])
	}
	children << te_wrapped('row', '', {
		'padding_x': '4'
		'padding_y': '2'
	}, [view.render_sandbox_docs_link('sandbox-authorization-docs-link', none, cx)])
	return te_wrapped('column', '', {
		'border_top':   '1'
		'border_color': view.tool_card_border_color(cx)
	}, children)
}

// Pending results stay blocked until the render action scans the exact input.
fn te_confusable_scan(kind string, value string, cx &ViewContext) ?ConfusableFinding {
	key := '${kind}:${value}'
	if cx.thread_entries.confusable_scans[key].available {
		return te_cached_confusable_finding(cx.thread_entries.confusable_scans[key])
	}
	if value.bytes().any(it >= 128) || (kind == 'host' && value.to_lower().contains('xn--')) {
		return ConfusableFinding{ display: value, pending: true }
	}
	return none
}

fn te_cached_confusable_finding(scan &ConfusableScan) ?ConfusableFinding {
	if scan.characters.len == 0 { return none }
	mut characters := []SuspiciousCharacter{cap: scan.characters.len}
	for item in scan.characters {
		characters << SuspiciousCharacter{codepoint: item.codepoint, description: item.description.clone()}
	}
	return ConfusableFinding{display: scan.display.clone(), characters: characters}
}

pub fn ThreadView.sandbox_confusable_findings(details &acpthread.SandboxAuthorizationDetails, cx &ViewContext) []ConfusableFinding {
	mut findings := []ConfusableFinding{}
	for host in details.network_hosts {
		if finding := te_confusable_scan('host', host.clone(), cx) { findings << finding }
	}
	for granted in details.write_paths {
		mut displays := [granted.requested.clone()]
		resolved := granted.resolved or { granted.requested }
		if resolved != granted.requested { displays << resolved }
		displays.sort()
		for display in displays {
			if finding := te_confusable_scan('path', display.clone(), cx) { findings << finding }
		}
	}
	return findings
}

pub fn ThreadView.confusable_warning_enabled(cx &ViewContext) bool {
	return cx.thread_entries.warn_confusable_unicode
}

pub fn (view &ThreadView) sandbox_confusables_block_allow(tool_call &acpthread.ToolCall, cx &ViewContext) bool {
	if !ThreadView.confusable_warning_enabled(cx) {
		return false
	}
	details := tool_call.sandbox_authorization_details or { return false }
	findings := ThreadView.sandbox_confusable_findings(&details, cx)
	return findings.any(it.pending) || (!view.acknowledged_confusable_warnings[tool_call.id] && findings.len > 0)
}

pub fn (view &ThreadView) render_sandbox_confusable_warning(tool_call_id string, findings []ConfusableFinding, window &Window, cx &ViewContext) UiElement {
	pending := findings.any(it.pending)
	mut rows := []UiElement{}
	for finding in findings {
		mut characters := []UiElement{}
		for character in finding.characters {
			characters << te_label('• ${character.description}')
		}
		rows << te_wrapped('column', '', {
			'min_width': '0'
			'gap':       '2'
		}, [
			UiElement{
				kind:  'label'
				text:  if finding.pending {
					'Unicode check pending for “${finding.display}”'
				} else {
					'“${finding.display}” contains potentially surprising Unicode characters'
				}
				style: {
					'size':  'small'
					'color': 'error'
				}
			},
			te_wrapped('column', '', {
				'min_width':    '0'
				'padding_left': '8'
				'text_size':    'xsmall'
				'font':         'buffer'
			}, characters),
		])
	}
	mut settings := te_button('configure-confusable-warning', '', 'configure_sandbox', {}, false)
	settings.style['icon'] = 'settings'
	settings.tooltip = 'Configure unicode confusables warning'
	mut checkbox := te_button('confusable-ack-${tool_call_id}', 'I understand and wish to proceed', 'acknowledge_confusable', {
		'tool_call_id': tool_call_id.clone()
	}, pending)
	checkbox.kind = 'checkbox'
	checkbox.style['selected'] = view.acknowledged_confusable_warnings[tool_call_id].str()
	mut result := te_wrapped('column', '', {
		'width':        'full'
		'padding':      '8'
		'gap':          '8'
		'border_top':   '1'
		'border_color': 'error_border'
		'background':   'error_background@0.15'
	}, [
		te_wrapped('row', '', {
			'width': 'full'
			'gap':   '6'
			'align': 'start'
		}, [
			te_wrapped('row', '', {
				'height':  cx.thread_entries.line_height.str()
				'flex':    'none'
				'justify': 'center'
			}, [te_icon('warning', 'error')]),
			te_wrapped('column', '', {
				'min_width': '0'
				'flex':      '1'
				'gap':       '4'
			}, rows),
			settings,
		]),
		checkbox,
	])
	if pending {
		result.actions << UiAction{
			kind:    'thread_entry.request_confusable_scan'
			payload: {
				'tool_call_id': tool_call_id
				'on':           'render'
			}
		}
	}
	return result
}

pub fn (view &ThreadView) render_sandbox_fallback_authorization_details(details &acpthread.SandboxFallbackAuthorizationDetails, cx &ViewContext) UiElement {
	if details.reason == '' { return UiElement{ kind: 'empty' } }
	return te_wrapped('row', '', {
		'padding':      '6'
		'gap':          '6'
		'align':        'start'
		'border_top':   '1'
		'border_color': view.tool_card_border_color(cx)
	}, [te_icon('warning', 'warning'), te_wrapped('column', '', {
		'min_width': '0'
		'gap':       '2'
	}, [te_label("Couldn't create a sandbox"), UiElement{
		kind:  'label'
		text:  details.reason.clone()
		style: {
			'size': 'small'
		}
	}, view.render_sandbox_docs_link('sandbox-fallback-docs-link', details.docs_section, cx)])])
}

pub fn (view &ThreadView) render_sandbox_authorization_path_row(entry_ix int, path_ix int, granted &acpthread.GrantedWritePath, cx &ViewContext) UiElement {
	actual := granted.resolved or { granted.requested }
	redirected := granted.resolved != none && actual != granted.requested
	mut children := []UiElement{}
	if redirected {
		children << te_captioned_path('Source', granted.requested.clone())
		children << te_icon('arrow_down', 'muted')
		children << te_captioned_path('Target', actual)
	} else {
		children << te_captioned_path('Write Path', granted.requested.clone())
	}
	children << UiElement{
		kind:  'divider'
		style: {
			'direction': 'horizontal'
		}
	}
	return te_wrapped('column', 'sandbox-authorization-path-${entry_ix}-${path_ix}', {
		'min_width':  '0'
		'gap':        '4'
		'padding_x':  '8'
		'padding_y':  '6'
		'background': 'editor_background'
	}, children)
}

fn te_captioned_path(caption string, path string) UiElement {
	return te_wrapped('column', '', {
		'min_width': '0'
		'gap':       '2'
	}, [UiElement{
		kind:  'label'
		text:  caption
		style: {
			'size':  'xsmall'
			'color': 'muted'
		}
	}, UiElement{
		kind:  'label'
		text:  path
		style: {
			'size': 'small'
			'font': 'buffer'
		}
	}])
}

pub fn (view &ThreadView) request_thread_confusable_scans(tool_call_id string, mut cx ViewContext) {
	_, call := view.thread.tool_call(tool_call_id) or { return }
	details := call.sandbox_authorization_details or { return }
	for host in details.network_hosts { te_request_confusable_scan('host', host.clone(), mut cx) }
	for granted in details.write_paths {
		te_request_confusable_scan('path', granted.requested.clone(), mut cx)
		if resolved := granted.resolved {
			if resolved != granted.requested {
				te_request_confusable_scan('path', resolved.clone(), mut cx)
			}
		}
	}
}

fn te_request_confusable_scan(kind string, value string, mut cx ViewContext) {
	key := '${kind}:${value}'
	if cx.thread_entries.confusable_scan_requests[key] { return }
	if cx.thread_entries.confusable_scans[key].available { return }
	if !value.bytes().any(it >= 128) && !(kind == 'host' && value.to_lower().contains('xn--')) {
		return
	}
	mut display := value.clone()
	mut findings := []unicodeconfusables.SuspiciousChar{}
	if kind == 'host' {
		decoded, characters := unicodeconfusables.scan_host(&value) or {
			// Keep the check pending if the local ICU service is unavailable.
			cx.thread_entries.confusable_scan_requests[key] = true
			cx.effect(HostEffect{
				kind: 'unicode_confusables.scan'
				payload: {
					'kind': kind
					'value': value
					'completion': 'complete_thread_confusable_scan'
				}
			})
			return
		}
		display = decoded
		findings << characters
	} else {
		findings = unicodeconfusables.scan(&value)
	}
	mut characters := []SuspiciousCharacter{cap: findings.len}
	for finding in findings {
		characters << SuspiciousCharacter{codepoint: finding.character, description: finding.description()}
	}
	complete_thread_confusable_scan(kind, value, ConfusableScan{
		available: true
		display: display
		characters: characters
	}, mut cx)
}

pub fn complete_thread_confusable_scan(kind string, value string, scan ConfusableScan, mut cx ViewContext) {
	key := '${kind}:${value}'
	cx.thread_entries.confusable_scan_requests.delete(key.clone())
	cx.thread_entries.confusable_scans[key] = scan
	cx.notify()
}

pub fn (view &ThreadView) render_permission_buttons(session_id string, is_first bool, request &acpthread.PermissionRequest, entry_ix int, focus_handle string, allow_disabled bool, cx &ViewContext) UiElement {
	options := request.legacy_options() or { return UiElement{ kind: 'column' } }
	tool_id := request.legacy_tool_call_id() or { return UiElement{ kind: 'column' } }
	if options.kind == .flat {
		return view.render_permission_buttons_flat(session_id, is_first, options.options, entry_ix, request.id, focus_handle, allow_disabled, cx)
	}
	return view.render_permission_buttons_with_dropdown(is_first, &options, entry_ix, session_id, request.id, tool_id, focus_handle, allow_disabled, cx)
}

pub fn (view &ThreadView) render_permission_buttons_with_dropdown(is_first bool, options &acpthread.PermissionOptions, entry_ix int, session_id string, request_id acpthread.PermissionRequestId, tool_call_id string, focus_handle string, allow_disabled bool, cx &ViewContext) UiElement {
	default_index := if options.choices.len > 0 { options.choices.len - 1 } else { 0 }
	selection := view.conversation.permission_selections[string(request_id)] or { PermissionSelection{ kind: .choice, index: default_index } }
	selected_index := selection.choice_index() or { default_index }
	mut label := 'Only this time'
	if selection.kind == .selected_patterns {
		label = 'Always for selected commands'
	} else if options.choices.len > 0 {
		index := if selected_index >= 0 && selected_index < options.choices.len {
			selected_index
		} else {
			options.choices.len - 1
		}
		label = options.choices[index].label()
	}
	dropdown := if options.kind == .dropdown_with_patterns {
		view.render_permission_granularity_dropdown_with_patterns(options.choices, options.patterns, options.tool_name, label.clone(), entry_ix, session_id.clone(), request_id, is_first, cx)
	} else {
		view.render_permission_granularity_dropdown(options.choices, label.clone(), entry_ix, session_id.clone(), request_id, tool_call_id, selected_index, is_first, cx)
	}
	mut allow := te_button('allow-btn-${entry_ix}', 'Allow', 'authorize_granularity', {
		'session_id': session_id.clone()
		'request_id': string(request_id)
		'allow':      'true'
	}, allow_disabled)
	allow.children << te_icon('check', 'success')
	if is_first && !allow_disabled {
		allow.style['key_binding'] = 'AllowOnce'
		allow.style['focus_handle'] = focus_handle.clone()
	}
	mut deny := te_button('deny-btn-${entry_ix}', 'Deny', 'authorize_granularity', {
		'session_id': session_id.clone()
		'request_id': string(request_id)
		'allow':      'false'
	}, false)
	deny.children << te_icon('close', 'error')
	if is_first {
		deny.style['key_binding'] = 'RejectOnce'
		deny.style['focus_handle'] = focus_handle
	}
	return te_wrapped('row', 'PERMISSION_BUTTONS-${session_id}-${label}', {
		'width':        'full'
		'padding':      '4'
		'gap':          '8'
		'justify':      'between'
		'border_top':   '1'
		'border_color': view.tool_card_border_color(cx)
	}, [te_wrapped('row', '', {
		'gap': '2'
	}, [allow, deny]), dropdown])
}

fn (view &ThreadView) te_granularity_trigger(entry_ix int, label string, is_first bool) UiElement {
	mut trigger := te_button('granularity-trigger-${entry_ix}', label, 'open_permission_dropdown', {}, false)
	trigger.children << te_icon('chevron_down', 'muted')
	if is_first {
		trigger.style['key_binding'] = 'OpenPermissionDropdown'
		trigger.style['focus_handle'] = view.focus_handle.clone()
	}
	return trigger
}

pub fn (view &ThreadView) render_permission_granularity_dropdown(choices []acpthread.PermissionOptionChoice, current_label string, entry_ix int, session_id string, request_id acpthread.PermissionRequestId, tool_call_id string, selected_index int, is_first bool, cx &ViewContext) UiElement {
	mut rows := []UiElement{}
	for index, choice in choices {
		mut item := te_button('permission-choice-${index}', choice.label(), 'select_permission_choice', {
			'session_id':   session_id.clone()
			'request_id':   string(request_id)
			'tool_call_id': tool_call_id.clone()
			'index':        index.str()
		}, false)
		item.kind = 'toggle_menu_item'
		item.style['selected'] = (index == selected_index).str()
		item.style['icon_position'] = 'end'
		rows << item
	}
	return te_wrapped('popover', 'permission-granularity-${entry_ix}', {
		'handle':          'permission_dropdown'
		'menu_evaluation': 'on_open'
	}, [view.te_granularity_trigger(entry_ix, current_label, is_first),
		te_node('context_menu', '', '', rows)])
}

pub fn (view &ThreadView) render_permission_granularity_dropdown_with_patterns(choices []acpthread.PermissionOptionChoice, patterns []acpthread.PermissionPattern, tool_name string, current_label string, entry_ix int, session_id string, request_id acpthread.PermissionRequestId, is_first bool, cx &ViewContext) UiElement {
	default_index := if choices.len > 0 { choices.len - 1 } else { 0 }
	selection := view.conversation.permission_selections[string(request_id)] or { PermissionSelection{ kind: .choice, index: default_index } }
	pattern_mode := selection.kind == .selected_patterns
	selected_index := selection.choice_index() or { default_index }
	mut rows := []UiElement{}
	for index, choice in choices {
		mut item := te_button('permission-choice-${index}', choice.label(), 'select_permission_choice', {
			'session_id': session_id.clone()
			'request_id': string(request_id)
			'index':      index.str()
		}, false)
		item.kind = 'toggle_menu_item'
		item.style['selected'] = (!pattern_mode && selected_index == index).str()
		item.style['icon_position'] = 'end'
		rows << item
	}
	rows << UiElement{ kind: 'separator' }
	rows << UiElement{ kind: 'menu_header', text: 'Select Options…' }
	for index, pattern in patterns {
		mut item := te_button('permission-pattern-${index}', 'Always for `${pattern.display_name}` commands', 'toggle_permission_pattern', {
			'session_id': session_id.clone()
			'request_id': string(request_id)
			'index':      index.str()
		}, false)
		item.kind = 'toggle_menu_item'
		item.style['selected'] = selection.is_pattern_checked(index).str()
		item.style['icon_position'] = 'end'
		rows << item
	}
	mut apply := te_button('apply-patterns', 'Apply', 'apply_permission_patterns', {
		'request_id': string(request_id)
	}, !selection.has_any_checked_patterns())
	apply.style['width'] = 'full'
	apply.style['variant'] = 'outlined'
	rows << te_wrapped('column', '', {
		'padding_y': '4'
		'width':     'full'
	}, [apply])
	return te_wrapped('popover', 'permission-granularity-${entry_ix}', {
		'handle':                          'permission_dropdown'
		'anchor':                          'top_right'
		'attach':                          'bottom_right'
		'menu_evaluation':                 'persistent'
		'refresh_on_permission_selection': 'true'
		'request_id':                      string(request_id)
		'session_id':                      session_id
	}, [view.te_granularity_trigger(entry_ix, current_label, is_first),
		te_node('context_menu', '', '', rows)])
}

pub fn (view &ThreadView) render_permission_buttons_flat(session_id string, is_first bool, options []acpthread.PermissionOption, entry_ix int, request_id acpthread.PermissionRequestId, focus_handle string, allow_disabled bool, cx &ViewContext) UiElement {
	mut seen := []acpthread.PermissionOptionKind{}
	mut buttons := []UiElement{}
	for option in options {
		retry := option.id == acpthread.sandbox_fallback_retry_option_id
		is_allow := option.kind in [.allow_once, .allow_always] && !retry
		disabled := allow_disabled && is_allow
		mut action := ''
		mut icon := 'close'
		mut color := 'error'
		if retry {
			icon = 'rotate_ccw'
			color = 'muted'
		} else {
			match option.kind {
				.allow_once {
					icon = 'check'
					color = 'success'
					action = 'AllowOnce'
				}
				.allow_always {
					icon = 'check_double'
					color = 'success'
					if option.id != 'allow_thread' { action = 'AllowAlways' }
				}
				.reject_once { action = 'RejectOnce' }
				else {}
			}
		}
		mut button := te_button('${option.id}-${entry_ix}', option.name.clone(), 'authorize_option', {
			'session_id':  session_id.clone()
			'request_id':  string(request_id)
			'option_id':   option.id.clone()
			'option_kind': option.kind.str()
		}, disabled)
		button.children << te_icon(icon, color)
		if action != '' && is_first && !disabled && option.kind !in seen {
			seen << option.kind
			button.style['key_binding'] = action
			button.style['focus_handle'] = focus_handle.clone()
		}
		buttons << button
	}
	return te_wrapped('column', '', {
		'padding':      '4'
		'border_top':   '1'
		'border_color': view.tool_card_border_color(cx)
		'width':        'full'
		'gap':          '2'
	}, buttons)
}
