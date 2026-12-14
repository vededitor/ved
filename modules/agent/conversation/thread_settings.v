// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

pub struct ResponseSpeedTooltip implements IClone {
pub mut:
	focus         string
	speed         ResponseSpeed
	supports_fast bool
}

pub fn (tooltip &ResponseSpeedTooltip) render(cx &ViewContext) UiElement {
	enabled := tooltip.speed != .standard
	mut children := []UiElement{}
	if tooltip.supports_fast {
		children << UiElement{
			kind:  'label'
			text:  'Cycle Response Speed'
			style: {
				'color':      if enabled { 'default' } else { 'muted' }
				'keybinding': 'CycleResponseSpeed'
				'focus':      tooltip.focus.clone()
			}
		}
		children << ctrl_divider()
	}
	children << UiElement{
		kind:  'label'
		text:  if enabled {
			'Disable Fast Mode'
		} else {
			'Enable Fast Mode'
		}
		style: {
			'keybinding': 'ToggleFastMode'
			'focus':      tooltip.focus.clone()
		}
	}
	return UiElement{ kind: 'tooltip', children: children }
}

pub fn (view &ThreadView) pending_fast_mode_confirmation(cx &ViewContext) ?PendingFastModeConfirmation {
	native := ctrl_native(view, cx) or { return none }
	model := native.model or { return none }
	for provider in cx.thread_controls.providers {
		if provider.id != model.provider_id { continue }
		confirmation := provider.fast_mode_confirmation or { return none }
		if cx.thread_controls.fast_mode_warning_dismissed[provider.id + '/' + model.id] {
			return none
		}
		return PendingFastModeConfirmation{ provider_id: provider.id.clone(), model_id: model.id.clone(), confirmation: confirmation.clone() }
	}
	return none
}

pub fn (view &ThreadView) render_fast_mode_control(cx &ViewContext) ?UiElement {
	native := ctrl_native(view, cx) or { return none }
	model := native.model or { return none }
	current := native.speed or { ResponseSpeed.standard }
	if model.supports_ultrafast {
		return view.render_response_speed_picker(model.supports_fast, if model.supports_speed(current) {
			current
		} else {
			.standard
		}, cx)
	}
	if !model.supports_fast { return none }
	is_fast := current == .fast
	mut button := ctrl_button('fast-mode', if is_fast {
		'Disable Fast Mode'
	} else {
		'Enable Fast Mode'
	}, 'apply_speed', {
		'speed': if is_fast { 'standard' } else { 'fast' }
	})
	button.style['selected'] = is_fast.str()
	button.style['icon'] = 'fast_forward'
	button.style['keybinding'] = 'ToggleFastMode'
	if !is_fast {
		if pending := view.pending_fast_mode_confirmation(cx) {
			button.actions = [ctrl_action('toggle_fast_menu', {})]
			return UiElement{
				kind:     'popover'
				id:       'fast-mode-warning'
				text:     button.text.clone()
				style:    {
					'anchor':           'bottom_left'
					'offset_y':         '-2'
					'trigger_selected': 'false'
				}
				children: [button, ctrl_label(pending.confirmation.title.clone()),
					ctrl_label(pending.confirmation.message.clone()), ctrl_divider(), ctrl_button('enable-fast-now', 'Enable Now', 'apply_speed', {
						'speed': 'fast'
					}), ctrl_button('enable-fast-dismiss', "Enable and Don't Show Again", 'enable_fast_dismiss', {
						'provider_id': pending.provider_id.clone()
						'model_id':    pending.model_id.clone()
					})]
			}
		}
	}
	return button
}

pub fn (view &ThreadView) render_response_speed_picker(supports_fast bool, speed ResponseSpeed, cx &ViewContext) UiElement {
	icon, label := match speed {
		.standard { 'fast_forward_off', 'Response Speed: Standard' }
		.fast { 'fast_forward', 'Response Speed: Fast' }
		.ultrafast { 'fast_forward_ultrafast', 'Response Speed: Ultrafast' }
	}
	mut choices := [ctrl_label('Speed')]
	for choice in [ResponseSpeed.standard, .fast, .ultrafast] {
		if choice == .fast && !supports_fast { continue }
		name, description := match choice {
			.standard { 'Standard', 'Default Speed and Usage' }
			.fast { 'Fast', 'Faster Responses  •  Higher Usage' }
			.ultrafast { 'Ultrafast', 'Fastest Responses  •  Highest Usage' }
		}
		mut row := ctrl_button('response-speed:${choice}', name, 'apply_speed', {
			'speed': choice.str()
		})
		row.tooltip = description
		row.style['selected'] = (choice == speed).str()
		choices << row
	}
	choices << ResponseSpeedTooltip{ focus: view.message_editor.focus_handle.clone(), speed: speed, supports_fast: supports_fast }.render(cx)
	return UiElement{
		kind:     'popover'
		id:       'response-speed-menu'
		text:     label
		style:    {
			'icon':           icon
			'color':          if speed == .standard { 'disabled' } else { 'accent' }
			'anchor':         'bottom_right'
			'offset_y':       '-2'
			'selected_style': 'tinted_accent'
		}
		children: choices
	}
}

pub fn (view &ThreadView) render_thinking_control(cx &ViewContext) ?UiElement {
	native := ctrl_native(view, cx) or { return none }
	model := native.model or { return none }
	if !model.supports_thinking { return none }
	allows := model.allows_disabling_thinking(native.thinking_effort)
	mut allows_any := allows
	for level in model.effort_levels {
		if model.allows_disabling_thinking(level.value) { allows_any = true }
	}
	if !allows_any {
		if model.effort_levels.len == 0 { return none }
		return view.render_effort_selector(model.effort_levels, native.thinking_effort, true, cx)
	}
	thinking := native.thinking_enabled || !allows
	mut toggle := ctrl_button('thinking-mode', if thinking {
		'Disable Thinking Mode'
	} else {
		'Enable Thinking Mode'
	}, 'toggle_thinking_button', {})
	toggle.style['icon'] = if thinking { 'thinking_mode' } else { 'thinking_mode_off' }
	toggle.style['color'] = if thinking { 'accent' } else { 'icon_disabled/0.8' }
	if !allows {
		toggle.tooltip = 'Thinking is always on at this effort level. Select a lower effort level to make it optional.'
		toggle.style['cursor'] = 'arrow'
		toggle.actions.clear()
	} else {
		toggle.tooltip = toggle.text.clone()
		toggle.style['keybinding'] = 'ToggleThinkingMode'
	}
	if model.effort_levels.len == 0 || !thinking { return toggle }
	return UiElement{
		kind:     'split_button'
		style:    {
			'button_style': 'transparent'
		}
		children: [toggle,
			view.render_effort_selector(model.effort_levels, native.thinking_effort, false, cx)]
	}
}

pub fn (view &ThreadView) render_effort_selector(levels []ThinkingEffortLevel, selected_effort ?string, standalone bool, cx &ViewContext) UiElement {
	has_requested := selected_effort != none
	requested := selected_effort or { '' }
	mut selected_value := ''
	mut selected_name := ''
	mut has_selected := false
	mut default_name := ''
	mut has_default := false
	for level in levels {
		if level.is_default && !has_default {
			default_name = level.name.clone()
			has_default = true
		}
		if has_requested && requested == level.value {
			selected_value = level.value.clone()
			selected_name = level.name.clone()
			has_selected = true
		}
	}
	label := if has_selected {
		selected_name.clone()
	} else if has_default {
		default_name.clone()
	} else {
		'Select Effort'
	}
	mut rows := [ctrl_label('Change Thinking Effort')]
	for level in levels {
		mut row := ctrl_button('effort:${level.value}', level.name.clone(), 'pick_effort', {
			'effort':                 level.value.clone()
			'use_secondary_modifier': 'true'
		})
		row.style['selected'] = (has_selected && selected_value == level.value).str()
		row.actions << ctrl_action('pick_effort', {
			'effort':            level.value.clone()
			'thread_only':       'true'
			'secondary_handler': 'true'
		})
		rows << row
	}
	mut tooltip := [ctrl_label('Change Thinking Effort')]
	if levels.len > 1 {
		tooltip << ctrl_divider()
		tooltip << ctrl_label('Cycle Thinking Effort')
	}
	rows << UiElement{
		kind:     'tooltip'
		children: tooltip
		style:    {
			'keybinding':       'ToggleThinkingEffortMenu'
			'cycle_keybinding': if levels.len > 1 { 'CycleThinkingEffort' } else { '' }
			'focus':            view.message_editor.focus_handle.clone()
		}
	}
	return UiElement{
		kind:     'popover'
		id:       'effort-selector'
		text:     label
		style:    {
			'standalone': standalone.str()
			'deployed':   view.controls.thinking_effort_menu_open.str()
			'anchor':     'bottom_left'
			'offset_y':   '-2'
		}
		children: rows
	}
}

pub fn (mut view ThreadView) open_permission_dropdown(mut window Window, mut cx ViewContext) {
	cx.effect(HostEffect{
		kind:       'window.defer_toggle_menu'
		session_id: view.session_id.clone()
		payload:    {
			'menu':   'permission'
			'window': window.id.clone()
		}
	})
}

pub fn (mut view ThreadView) open_add_context_menu(mut window Window, mut cx ViewContext) {
	cx.effect(HostEffect{
		kind:       'window.defer_toggle_menu'
		session_id: view.session_id.clone()
		payload:    {
			'menu':   'add_context'
			'window': window.id.clone()
		}
	})
}

pub fn (mut view ThreadView) toggle_fast_mode(mut window Window, mut cx ViewContext) {
	if view.config_options_view {
		cx.effect(HostEffect{
			kind:       'config_options.toggle_fast_mode'
			session_id: view.session_id.clone()
			payload:    {
				'window': window.id.clone()
			}
		})
		return
	}
	native := ctrl_native(view, &cx) or { return }
	model := native.model or { return }
	current_value := native.speed or { ResponseSpeed.standard }
	current := if model.supports_speed(current_value) {
		current_value
	} else {
		ResponseSpeed.standard
	}
	new_speed := if current != .standard {
		ResponseSpeed.standard
	} else if model.supports_fast {
		ResponseSpeed.fast
	} else if model.supports_ultrafast {
		ResponseSpeed.ultrafast
	} else {
		return
	}
	if new_speed == .fast && !model.supports_ultrafast && view.pending_fast_mode_confirmation(&cx) != none {
		cx.effect(HostEffect{
			kind:       'window.defer_toggle_menu'
			session_id: view.session_id.clone()
			payload:    {
				'menu':   'fast_mode'
				'window': window.id.clone()
			}
		})
		return
	}
	view.apply_fast_mode_speed(new_speed, mut cx)
}

pub fn (mut view ThreadView) cycle_response_speed(mut cx ViewContext) {
	native := ctrl_native(view, &cx) or { return }
	model := native.model or { return }
	if !model.supports_fast || !model.supports_ultrafast { return }
	if current := native.speed {
		match current {
			.fast { view.apply_fast_mode_speed(.ultrafast, mut cx) }
			.ultrafast { view.apply_fast_mode_speed(.fast, mut cx) }
			.standard {}
		}
	}
}

pub fn (mut view ThreadView) apply_fast_mode_speed(speed ResponseSpeed, mut cx ViewContext) {
	mut native := ctrl_native(view, &cx) or { return }
	model := native.model or { return }
	if native.speed == ?ResponseSpeed(speed) || !model.supports_speed(speed) { return }
	native.speed = speed
	cx.thread_controls.native_threads[view.session_id.clone()] = native
	cx.effect(HostEffect{
		kind:       'native.set_speed'
		session_id: view.session_id.clone()
		payload:    {
			'speed': speed.str()
		}
	})
	cx.effect(HostEffect{
		kind:       'native.save_model_options'
		session_id: view.session_id.clone()
		payload:    {
			'speed': speed.str()
		}
	})
}

pub fn (mut view ThreadView) reset_thread_to_defaults(mut window Window, mut cx ViewContext) {
	view.as_native_thread(&cx) or { return }
	cx.effect(HostEffect{ kind: 'native.reset_to_defaults', session_id: view.session_id.clone() })
}

pub fn (mut view ThreadView) save_thread_as_defaults(mut window Window, mut cx ViewContext) {
	view.as_native_thread(&cx) or { return }
	cx.effect(HostEffect{ kind: 'native.save_as_defaults', session_id: view.session_id.clone() })
}

pub fn (mut view ThreadView) pick_native_agent_thinking_effort(effort string, thread_only bool, mut cx ViewContext) {
	mut native := ctrl_native(view, &cx) or { return }
	if thread_only {
		native.thread_only = true
		if mut profile := view.as_native_thread(&cx) { profile.thread_only = true }
		cx.effect(HostEffect{ kind: 'native.mark_thread_only', session_id: view.session_id.clone() })
	}
	native.thinking_effort = effort.clone()
	cx.thread_controls.native_threads[view.session_id.clone()] = native
	cx.effect(HostEffect{
		kind:       'native.set_thinking_effort'
		session_id: view.session_id.clone()
		payload:    {
			'effort': effort.clone()
		}
	})
	cx.effect(HostEffect{
		kind:       'native.save_model_options'
		session_id: view.session_id.clone()
		payload:    {
			'effort': effort.clone()
		}
	})
}

pub fn (mut view ThreadView) cycle_native_agent_thinking_effort(mut cx ViewContext) {
	native := ctrl_native(view, &cx) or { return }
	model := native.model or { return }
	thinking := native.thinking_enabled || !model.allows_disabling_thinking(native.thinking_effort)
	if !model.supports_thinking || !thinking || model.effort_levels.len == 0 { return }
	mut current_index := -1
	if current := native.thinking_effort {
		for index, level in model.effort_levels {
			if level.value == current {
				current_index = index
				break
			}
		}
	}
	next := if current_index >= 0 { (current_index + 1) % model.effort_levels.len } else { 0 }
	view.pick_native_agent_thinking_effort(model.effort_levels[next].value.clone(), false, mut cx)
}

fn (mut view ThreadView) ctrl_toggle_thinking(require_idle bool, mut cx ViewContext) {
	if require_idle && view.thread.status() != .idle { return }
	mut native := ctrl_native(view, &cx) or { return }
	if require_idle {
		if model := native.model {
			if !model.allows_disabling_thinking(native.thinking_effort) { return }
		}
	}
	enabled := !native.thinking_enabled
	native.thinking_enabled = enabled
	cx.thread_controls.native_threads[view.session_id.clone()] = native
	cx.effect(HostEffect{
		kind:       'native.set_thinking_enabled'
		session_id: view.session_id.clone()
		payload:    {
			'enabled': enabled.str()
		}
	})
	cx.effect(HostEffect{
		kind:       'native.save_model_options'
		session_id: view.session_id.clone()
		payload:    {
			'enable_thinking': enabled.str()
		}
	})
}

fn (view &ThreadView) ctrl_config_action(category string, operation string, favorites bool, window &Window, mut cx ViewContext) bool {
	if !view.config_options_view { return false }
	key := category + '.' + operation
	cx.effect(HostEffect{
		kind:       'config_options.' + operation
		session_id: view.session_id.clone()
		payload:    {
			'category':       category
			'favorites_only': favorites.str()
			'window':         window.id.clone()
		}
	})
	return view.controls.config_actions_handled[key]
}

// Inline action closures owned by ThreadView::render use the same selector and
// model snapshots as the controls themselves; fallback occurs only when the
// host's config-options projection reports that the category was not handled.
pub fn (mut view ThreadView) dispatch_thread_model_selector_action(action &UiAction, mut window Window, mut cx ViewContext) bool {
	kind := action.kind.all_after_last('.')
	match kind {
		'ToggleThinkingMode', 'toggle_thinking_mode' { view.ctrl_toggle_thinking(true, mut cx) }
		'CycleThinkingEffort', 'cycle_thinking_effort' {
			if view.thread.status() != .idle { return true }
			if !view.ctrl_config_action('thought_level', 'cycle_category_option', false, &window, mut cx) {
				view.cycle_native_agent_thinking_effort(mut cx)
			}
		}
		'ToggleThinkingEffortMenu', 'toggle_thinking_effort_menu' {
			if view.thread.status() != .idle { return true }
			if !view.ctrl_config_action('thought_level', 'toggle_category_picker', false, &window, mut cx) {
				cx.effect(HostEffect{
					kind:       'window.defer_toggle_menu'
					session_id: view.session_id.clone()
					payload:    {
						'menu':   'thinking_effort'
						'window': window.id.clone()
					}
				})
			}
		}
		'ToggleProfileSelector', 'toggle_profile_selector' {
			if !view.ctrl_config_action('mode', 'toggle_category_picker', false, &window, mut cx) {
				if view.profile_selector {
					cx.effect(HostEffect{ kind: 'profile_selector.toggle', session_id: view.session_id.clone() })
				} else if view.mode_selector {
					cx.effect(HostEffect{ kind: 'mode_selector.toggle', session_id: view.session_id.clone() })
				}
			}
		}
		'CycleModeSelector', 'cycle_mode_selector' {
			if view.thread.status() != .idle { return true }
			if !view.ctrl_config_action('mode', 'cycle_category_option', false, &window, mut cx) {
				if view.profile_selector {
					cx.effect(HostEffect{ kind: 'profile_selector.cycle_profile', session_id: view.session_id.clone() })
				} else if view.mode_selector {
					cx.effect(HostEffect{ kind: 'mode_selector.cycle_mode', session_id: view.session_id.clone() })
				}
			}
		}
		'ToggleModelSelector', 'toggle_model_selector' {
			if view.thread.status() != .idle { return true }
			if !view.ctrl_config_action('model', 'toggle_category_picker', false, &window, mut cx) && view.model_selector {
				cx.effect(HostEffect{ kind: 'model_selector.toggle', session_id: view.session_id.clone() })
			}
		}
		'CycleFavoriteModels', 'cycle_favorite_models' {
			if view.thread.status() != .idle { return true }
			if !view.ctrl_config_action('model', 'cycle_category_option', true, &window, mut cx) && view.model_selector {
				cx.effect(HostEffect{ kind: 'model_selector.cycle_favorite_models', session_id: view.session_id.clone() })
			}
		}
		else { return false }
	}
	return true
}
