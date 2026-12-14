module toolpermissionssetup

import sync.arc

fn label(text string, attrs []string) Element {
	return Element{ kind: 'label', text: text, attrs: attrs }
}

fn icon(name string, attrs []string) Element {
	return Element{ kind: 'icon', text: name, attrs: attrs }
}

fn divider(faded bool) Element {
	return Element{
		kind:  'divider'
		attrs: if faded {
			['horizontal', 'border-faded']
		} else {
			['horizontal']
		}
	}
}

fn flex(kind string, attrs []string, children []Element) Element {
	return Element{ kind: kind, attrs: attrs, children: children }
}

fn mode_menu(tool_id string, current_mode ToolPermissionMode, global bool) Element {
	mut entries := []Element{}
	for mode in [ToolPermissionMode.confirm, .allow, .deny] {
		entries << Element{
			kind:    'entry'
			text:    mode_display_label(mode)
			action:  if global {
				'global-default'
			} else {
				'tool-default'
			}
			tool_id: tool_id.clone()
			mode:    mode
		}
	}
	return Element{
		kind:     'popover'
		id:       if global {
			'global-default-mode'
		} else {
			'default-mode-${tool_id}'
		}
		attrs:    ['anchor:top-right']
		children: [
			Element{
				kind:  'button'
				id:    if global {
					'global-mode-trigger'
				} else {
					'mode-trigger-${tool_id}'
				}
				text:  mode_display_label(current_mode)
				attrs: ['tab-index:0', 'style:outlined', 'size:medium', 'end-icon:ChevronDown',
					'icon-size:small']
			},
			Element{ kind: 'context-menu', children: entries },
		]
	}
}

/// Renders the main tool permissions setup page showing a list of tools
pub fn render_tool_permissions_setup_page(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	mut items := []Element{}
	for i in 0 .. tools.len {
		items << render_tool_list_item(window, &tools[i], i, mut host)
		if i + 1 < tools.len { items << divider(false) }
	}
	settings := host.permissions()
	mut content := [render_global_default_mode_section(settings.get().default_mode), divider(false)]
	items.reverse_in_place()
	for items.len > 0 { content << items.pop() }
	return Element{
		kind:        'v-flex'
		id:          'tool-permissions-page'
		attrs:       ['min-w:0', 'size-full', 'pt:2.5', 'px:8', 'pb:16', 'overflow-y-scroll',
			'track-scroll', 'on:SelectNext', 'on:SelectPrevious']
		owners:      [scroll.clone(), scroll.clone(), scroll.clone()]
		scroll_step: 40
		children:    [
			Element{
				kind:     'banner'
				children: [label(settings_disclaimer, ['size:small', 'color:muted', 'mt:0.5'])]
			},
			flex('v-flex', []string{}, content),
		]
	}
}

pub fn render_tool_list_item(window &SettingsWindow, tool &ToolInfo, index int, mut host Host) Element {
	rules := get_tool_rules(&tool.id, mut host)
	count := rules.always_allow.len + rules.always_deny.len + rules.always_confirm.len
	invalid := rules.invalid_patterns.len
	mut name := [label(tool.name.clone(), []string{})]
	if count > 0 || invalid > 0 {
		mut parts := []string{}
		if count > 0 { parts << if count == 1 { '1 rule' } else { '${count} rules' } }
		if invalid > 0 { parts << '${invalid} invalid' }
		name << label(parts.join(', '), ['size:small', 'color:muted'])
	}
	return flex('h-flex', ['w-full', 'min-w:0', 'py:3', 'justify-between'], [
		flex('v-flex', ['w-full', 'min-w:0'], [flex('h-flex', ['gap:1'], name),
			label(tool.description.clone(), ['size:small', 'color:muted'])]),
		Element{
			kind:    'button'
			id:      'configure-${tool.id}'
			text:    'Configure'
			attrs:   ['tab-index:${index}', 'style:outlined-ghost', 'size:medium',
				'end-icon:ChevronRight', 'icon-size:small', 'icon-color:muted']
			action:  'configure'
			tool_id: tool.id.clone()
			windows: [window.identity.downgrade()]
		},
	])
}

/// Renders an individual tool's permission configuration page
pub fn render_tool_config_page(tool &ToolInfo, window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	rules := get_tool_rules(&tool.id, mut host)
	mut children := [flex('v-flex', ['min-w:0'], [label('${tool.name} Tool', ['size:large']), label(tool.regex_explanation.clone(), [
		'size:small',
		'color:muted',
	])])]
	if tool.id == 'terminal' { children << render_hardcoded_security_banner() }
	children << render_verification_section(&tool.id, window, mut host)
	if window.regex_validation_error.len > 0 {
		children << Element{
			kind:     'banner'
			attrs:    ['severity:warning']
			children: [
				label(window.regex_validation_error[0].clone(), ['size:small']),
				Element{ kind: 'button', id: 'dismiss-regex-error', text: 'Dismiss', attrs: ['style:tinted-warning'], action: 'dismiss-error', windows: [window.identity.downgrade()] },
			]
		}
	}
	mut sections := [render_default_mode_section(&tool.id, rules.default_mode), divider(true),
		render_rule_section(&tool.id, 'Always Deny', 'If any of these regexes match, the tool action will be denied.', .deny, &rules.always_deny, window),
		divider(true),
		render_rule_section(&tool.id, 'Always Allow', 'If any of these regexes match, the action will be approved—unless an Always Confirm or Always Deny matches.', .allow, &rules.always_allow, window),
		divider(true),
		render_rule_section(&tool.id, 'Always Confirm', 'If any of these regexes match, a confirmation will be shown unless an Always Deny regex matches.', .confirm, &rules.always_confirm, window)]
	if rules.invalid_patterns.len > 0 {
		sections << divider(true)
		sections << render_invalid_patterns_section(&tool.id, &rules.invalid_patterns, window)
	}
	children << flex('v-flex', ['mt:6', 'min-w:0', 'w-full', 'gap:5'], sections)
	return Element{
		kind:        'v-flex'
		id:          'tool-config-page-${tool.id}'
		attrs:       [
			'min-w:0',
			'size-full',
			'pt:2.5',
			'px:8',
			'pb:16',
			'overflow-y-scroll',
			'track-scroll',
			'on:SelectNext',
			'on:SelectPrevious',
		]
		owners:      [scroll.clone(), scroll.clone(), scroll.clone()]
		scroll_step: 80
		children:    children
	}
}

pub fn render_hardcoded_rules(smaller bool) Element {
	styled := render_inline_code_markdown(&hardcoded_rules_description)
	return Element{ kind: 'div', attrs: [if smaller { 'text-xs' } else { 'text-sm' }, 'color:text_muted'], children: [Element{ kind: 'styled-text', text: styled.text, highlights: styled.highlights }] }
}

pub fn render_hardcoded_security_banner() Element {
	return Element{ kind: 'div', attrs: ['mt:3'], children: [Element{ kind: 'banner', children: [render_hardcoded_rules(false)] }] }
}

pub fn render_verification_section(tool_id &string, window &SettingsWindow, mut host Host) Element {
	editor := host.keyed_editor('${*tool_id}-verification-input', 'Enter a tool input to test your rules…', host.buffer_font_family(), 0.75)
	host.detach_subscription(host.observe_editor(editor.get(), window.identity.get()))
	text := host.editor_text(editor.get())
	mut matches := []MatchedPattern{}
	mut decisions := []Decision{}
	if text.len > 0 {
		matches = find_matched_patterns(tool_id, &text, mut host)
		decisions = [evaluate_test_input(tool_id, &text, mut host)]
	}
	default_mode := get_tool_rules(tool_id, mut host).default_mode
	hardcoded := decisions.len > 0 && decisions[0].mode == .deny && decisions[0].reason.contains('built-in security rule')
	mut reason := []string{}
	if decisions.len > 0 && decisions[0].mode == .deny && decisions[0].reason.len > 0 && !hardcoded {
		reason = [decisions[0].reason.clone()]
	}
	mut agrees := true
	if decisions.len > 0 {
		authoritative := decision_to_mode(decisions[0])
		implied := implied_mode_from_patterns(&matches, default_mode)
		agrees = authoritative == implied
		if !agrees {
			host.log_error("Tool permission verdict disagreement for '${*tool_id}': engine=${mode_display_label(authoritative)}, pattern_preview=${mode_display_label(implied)}. Showing authoritative verdict only.")
		}
	}
	mut box := [label('Test Your Rules', ['color:muted', 'size:small']), Element{
		kind:     'h-flex'
		attrs:    ['w-full', 'h:8', 'px:2', 'rounded:md', 'border:1', 'border-color:border',
			'bg:editor_background', 'track-focus', 'tab-index:0', 'tab-stop:true']
		owners:   [editor.clone()]
		children: [Element{ kind: 'editor', owners: [editor] }]
	}]
	if decisions.len > 0 {
		if agrees {
			if matches.len == 0 {
				box << label('No regex matches, using the default action.', [
					'size:small',
					'color:muted',
				])
			} else {
				box << render_matched_patterns(&matches)
			}
		} else if hardcoded {
			box << render_hardcoded_rules(true)
		} else if reason.len > 0 {
			box << label('Denied: ${reason[0]}', ['size:x-small', 'color:warning'])
		} else {
			box << label('Pattern preview differs from engine — showing authoritative result.', [
				'size:x-small',
				'color:warning',
			])
		}
		if hardcoded && agrees { box << render_hardcoded_rules(true) }
		box << render_verdict_label(decision_to_mode(decisions[0]))
		if reason.len > 0 && agrees && !hardcoded {
			box << label('Reason: ${reason[0]}', ['size:x-small', 'color:error'])
		}
	}
	return flex('v-flex', ['mt:3', 'min-w:0', 'gap:2'], [flex('v-flex', ['p:2.5', 'gap:1.5',
		'bg:surface_background/0.15', 'border:1', 'border-dashed', 'border-color:border_variant',
		'rounded:sm'], box)])
}

pub fn render_matched_patterns(patterns &[]MatchedPattern) Element {
	mut children := []Element{}
	for pattern in patterns {
		type_label := match pattern.rule_type {
			.deny { 'Always Deny' }
			.confirm { 'Always Confirm' }
			.allow { 'Always Allow' }
		}
		mut p_attrs := ['size:small', 'color:muted', 'buffer-font']
		mut type_attrs := ['size:x-small', if pattern.is_overridden {
			'color:muted'
		} else {
			'color:${verdict_color(pattern.rule_type)}'
		}]
		if pattern.is_overridden {
			p_attrs << 'strikethrough'
			type_attrs << 'strikethrough'
			type_attrs << 'alpha:0.5'
		}
		children << flex('h-flex', ['gap:1'], [
			label(pattern.pattern.clone(), p_attrs),
			icon('Dash', ['size:small', 'color:icon_muted/0.4']),
			label(type_label, type_attrs),
		])
	}
	return flex('v-flex', ['gap:1'], children)
}

pub fn render_verdict_label(mode ToolPermissionMode) Element {
	return flex('h-flex', ['gap:1'], [label('Result:', ['size:small', 'color:muted']),
		label(mode_display_label(mode), ['size:small', 'color:${verdict_color(mode)}'])])
}

pub fn render_invalid_patterns_section(tool_id &string, patterns &[]InvalidPatternView, window &SettingsWindow) Element {
	mut rows := []Element{}
	for invalid in patterns {
		type_label := match invalid.rule_type {
			'always_allow' { 'Always Allow' }
			'always_deny' { 'Always Deny' }
			'always_confirm' { 'Always Confirm' }
			else { invalid.rule_type.clone() }
		}
		rule_type := match invalid.rule_type {
			'always_allow' { ToolPermissionMode.allow }
			'always_deny' { ToolPermissionMode.deny }
			else { ToolPermissionMode.confirm }
		}
		rows << flex('v-flex', ['p:2', 'rounded:md', 'border:1', 'border-color:border_variant',
			'bg:surface_background/0.15', 'gap:1'], [
			flex('h-flex', ['justify-between'], [flex('h-flex', ['gap:1.5', 'min-w:0'], [label(invalid.pattern.clone(), [
				'size:small',
				'color:error',
				'buffer-font',
			]), label('(${type_label})', [
				'size:x-small',
				'color:muted',
			])]), Element{
				kind:    'icon-button'
				id:      '${*tool_id}-invalid-delete-${invalid.pattern}'
				text:    'Trash'
				attrs:   ['icon-size:small', 'icon-color:muted', 'tooltip:Delete Invalid Pattern']
				action:  'delete-pattern'
				tool_id: tool_id.clone()
				mode:    rule_type
				pattern: invalid.pattern.clone()
				windows: [window.identity.downgrade()]
			}]),
			label('Error: ${invalid.error}', ['size:x-small', 'color:muted']),
		])
	}
	return Element{
		kind:     'v-flex'
		id:       '${*tool_id}-invalid-patterns-section'
		children: [
			flex('h-flex', ['gap:1'], [icon('Warning', ['size:small', 'color:error']),
				label('Invalid Patterns', ['color:error'])]),
			label('These patterns failed to compile as regular expressions. The tool will be blocked until they are fixed or removed.', ['size:small',
				'color:muted']),
			flex('v-flex', ['mt:2', 'w-full', 'gap:1.5'], rows),
		]
	}
}

pub fn render_rule_section(tool_id &string, title string, description string, mode ToolPermissionMode, patterns &[]string, window &SettingsWindow) Element {
	mut children := []Element{}
	if patterns.len == 0 {
		children << render_pattern_empty_state()
	} else {
		mut rows := []Element{}
		for i in 0 .. patterns.len {
			rows << render_user_pattern_row(tool_id, mode, i, patterns[i].clone(), window)
		}
		children << flex('v-flex', ['gap:1.5'], rows)
	}
	children << render_add_pattern_input(tool_id, mode, window)
	return Element{
		kind:     'v-flex'
		id:       '${*tool_id}-${mode_display_label(mode)}-section'
		children: [
			label(title, []string{}),
			label(description, ['size:small', 'color:muted']),
			flex('v-flex', ['mt:2', 'w-full', 'gap:1.5'], children),
		]
	}
}

pub fn render_pattern_empty_state() Element {
	return flex('h-flex', ['p:2', 'rounded:md', 'border:1', 'border-dashed',
		'border-color:border_variant'], [label('No patterns configured', ['size:small', 'color:disabled'])])
}

pub fn render_user_pattern_row(tool_id &string, mode ToolPermissionMode, index int, pattern string, window &SettingsWindow) Element {
	pattern_delete := pattern.clone()
	pattern_update := pattern.clone()
	return Element{
		kind:           'settings-input-field'
		id:             '${*tool_id}-${mode_display_label(mode)}-pattern-${index}'
		text:           pattern
		attrs:          [
			'initial-text',
			'tab-index:0',
			'buffer-font',
			'color:default',
		]
		confirm_action: 'update-pattern'
		tool_id:        tool_id.clone()
		pattern:        pattern_update
		mode:           mode
		windows:        [window.identity.downgrade()]
		children:       [Element{
			kind:    'icon-button'
			id:      '${*tool_id}-${mode_display_label(mode)}-delete-${index}'
			text:    'Trash'
			attrs:   [
				'icon-size:small',
				'icon-color:muted',
				'tooltip:Delete Pattern',
			]
			action:  'delete-pattern'
			tool_id: tool_id.clone()
			pattern: pattern_delete
			mode:    mode
			windows: [window.identity.downgrade()]
		}]
	}
}

pub fn render_add_pattern_input(tool_id &string, mode ToolPermissionMode, window &SettingsWindow) Element {
	return Element{
		kind:           'settings-input-field'
		id:             '${*tool_id}-${mode_display_label(mode)}-new-pattern'
		text:           'Add regex pattern…'
		attrs:          [
			'placeholder',
			'tab-index:0',
			'buffer-font',
			'display-clear-button',
			'display-confirm-button',
			'clear-on-confirm',
		]
		confirm_action: 'save-pattern'
		tool_id:        tool_id.clone()
		mode:           mode
		windows:        [window.identity.downgrade()]
	}
}

pub fn render_global_default_mode_section(current_mode ToolPermissionMode) Element {
	return flex('h-flex', ['my:4', 'min-w:0', 'justify-between'], [
		flex('v-flex', ['w-full', 'min-w:0'], [label('Default Permission', []string{}), label('Controls the default behavior for all tool actions. Per-tool rules and patterns can override this.', [
			'size:small',
			'color:muted',
		])]),
		mode_menu(''.to_owned(), current_mode, true),
	])
}

pub fn render_default_mode_section(tool_id &string, current_mode ToolPermissionMode) Element {
	return flex('h-flex', ['min-w:0', 'justify-between'], [
		flex('v-flex', ['w-full', 'min-w:0'], [label('Default Action', []string{}),
			label('Action to take when no patterns match.', ['size:small', 'color:muted'])]),
		mode_menu(tool_id.clone(), current_mode, false),
	])
}
