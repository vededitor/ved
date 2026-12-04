module agentconfigoptions

fn category_bindings(category ?Category) []Binding {
	if value := category {
		return match value {
			.mode {
				[Binding{ label: 'Change Mode', action: 'ToggleProfileSelector' },
					Binding{ label: 'Cycle Through Modes', action: 'CycleModeSelector' }]
			}
			.model {
				[Binding{ label: 'Change Model', action: 'ToggleModelSelector' },
					Binding{ label: 'Cycle Favorite Models', action: 'CycleFavoriteModels' }]
			}
			.thought_level {
				[
					Binding{ label: 'Change Thinking Effort', action: 'ToggleThinkingEffortMenu' },
					Binding{ label: 'Cycle Thinking Effort', action: 'CycleThinkingEffort' },
				]
			}
			else { []Binding{} }
		}
	}
	return []Binding{}
}

pub fn (selector &ConfigOptionSelector) render_selector(runtime &Runtime) UiNode {
	option := selector.current_option(runtime) or { return UiNode{ kind: 'empty' } }
	id := 'config-option-${option.config_id}'
	if runtime.read_only {
		mut value := ''.to_owned()
		if option.kind == .select {
			value = find_option_name(&option.options, &option.current_value) or { 'Unknown'.to_owned() }
		} else if option.kind == .boolean {
			value = '${option.name}: ' + if option.current_boolean { 'On' } else { 'Off' }
		} else {
			return UiNode{ kind: 'empty' }
		}
		return UiNode{ kind: 'read_only_label', id: id, label: value, description: if borrowed := option.description {
			?string(borrowed.clone())
		} else {
			none
		}, description_format: runtime.description_format.clone(), tooltip: option.description or { option.name.clone() }, properties: {
			'padding_x':  '1'
			'label_size': 'small'
			'color':      'muted'
		} }
	}
	if option.kind == .select {
		if selector.pickers.len == 0 { return UiNode{ kind: 'empty' } }
		value := find_option_name(&option.options, &option.current_value) or { option.name.clone() }
		label := truncate_value_name(&value)
		mut properties := {
			'label_size':                  'small'
			'selected_style':              'tinted_accent'
			'color':                       if selector.menu_open { 'accent' } else { 'muted' }
			'chevron':                     if selector.menu_open {
				'chevron_up'
			} else {
				'chevron_down'
			}
			'icon_size':                   'xsmall'
			'anchor':                      if selector.is_response_control {
				'bottom_left'
			} else {
				'bottom_right'
			}
			'tooltip_layout':              'vertical_gap_1'
			'tooltip_description_size':    'small'
			'tooltip_description_color':   'muted'
			'tooltip_action_layout':       'horizontal_gap_2_justify_between'
			'tooltip_action_padding_top':  '1'
			'tooltip_action_border_top':   '1'
			'tooltip_action_border_color': 'border_variant'
		}
		if selector.is_response_control {
			properties['trigger'] = 'thinking_effort'
			properties['enabled'] = 'true'
		} else {
			properties['trigger'] = 'button'
		}
		return UiNode{ kind: 'picker_popover', id: id, label: label, aria_label: '${option.name}: ${value}', description: if borrowed := option.description {
			?string(borrowed.clone())
		} else {
			none
		}, description_format: runtime.description_format.clone(), tooltip: option.name.clone(), bindings: category_bindings(option.category), properties: properties, selected: selector.menu_open, action: UiAction{ kind: .toggle_picker, config_id: option.config_id.clone() } }
	}
	if option.kind == .boolean {
		action := if option.current_boolean { 'Disable' } else { 'Enable' }
		state := if option.current_boolean { 'On' } else { 'Off' }
		return UiNode{ kind: 'fast_mode_button', id: id, aria_label: '${option.name}: ${state}', tooltip: '${action} ${option.name}', description: if borrowed := option.description {
			?string(borrowed.clone())
		} else {
			none
		}, description_format: runtime.description_format.clone(), checked: option.current_boolean, bindings: [Binding{ action: 'ToggleFastMode' }], properties: {
			'tooltip_layout':            'vertical_gap_1'
			'tooltip_heading_layout':    'horizontal_gap_2_justify_between'
			'tooltip_description_size':  'small'
			'tooltip_description_color': 'muted'
		}, action: UiAction{ kind: .toggle_boolean, config_id: option.config_id.clone() } }
	}
	return UiNode{ kind: 'empty' }
}

// Route the callbacks stored in render projections through the same local
// validation paths as keyboard actions, including stale-value checks.
pub fn (mut view ConfigOptionsView) dispatch(action UiAction, mut runtime Runtime) ! {
	match action.kind {
		.toggle_boolean {
			toggle_boolean_config_option(view.owner.clone(), action.config_id.clone(), mut runtime)
		}
		.toggle_picker {
			if index := view.selector_for_config_id(&action.config_id) {
				view.selectors[index].toggle_picker(runtime)
			}
		}
		.open_overflow { view.overflow_open = !view.overflow_open }
		else { return error('action must be handled by the picker or submenu host') }
	}
}

pub fn (mut picker ConfigOptionPickerDelegate) dispatch(action UiAction, mut runtime Runtime) ! {
	match action.kind {
		.choose_option {
			picker.set_selected_index(action.index, mut runtime)
			picker.confirm(false, mut runtime)
		}
		.toggle_favorite { picker.toggle_favorite(&action.value_id, action.desired, mut runtime)! }
		else { return error('action does not target a configuration picker') }
	}
}
