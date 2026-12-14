module agentconfigoptions

import sync.arc

pub fn new_view(owner arc.Arc[Backend], mut runtime Runtime) ConfigOptionsView {
	selectors, overflow := build_selectors(&owner, mut runtime)
	return ConfigOptionsView{ owner: owner, selectors: selectors, has_overflow: overflow, watch_revision: runtime.watch_revision }
}

pub fn (view &ConfigOptionsView) is_read_only(runtime &Runtime) bool { return runtime.read_only }

pub fn (view &ConfigOptionsView) response_controls(runtime &Runtime) []UiNode {
	mut result := []UiNode{}
	for selector in view.selectors {
		if selector.is_response_control { result << selector.render_selector(runtime) }
	}
	return result
}

pub fn (mut view ConfigOptionsView) toggle_category_picker(category Category, runtime &Runtime) bool {
	for option in runtime.options {
		if toolbar_category(&option) == ?Category(category) && option.kind == .select {
			index := view.selector_for_config_id(&option.config_id) or { return false }
			return view.selectors[index].toggle_picker(runtime)
		}
	}
	return false
}

pub fn (view &ConfigOptionsView) toggle_fast_mode(mut runtime Runtime) {
	options := runtime.options.clone()
	for option in options {
		if toolbar_category(&option) == ?Category(.speed) {
			toggle_boolean_config_option(view.owner.clone(), option.config_id.clone(), mut runtime)
			return
		}
	}
}

pub fn (mut view ConfigOptionsView) cycle_category_option(category Category, favorites_only bool, mut runtime Runtime) bool {
	if runtime.read_only { return false }
	mut selected := -1
	mut selected_is_toolbar := false
	for index, option in runtime.options {
		if option.category != ?Category(category) { continue }
		if !((option.kind == .select && count_config_options(&option) > 0) || (option.kind == .boolean && !favorites_only)) {
			continue
		}
		is_toolbar := toolbar_category(&option) != none
		if selected < 0 || (!selected_is_toolbar && is_toolbar) {
			selected = index
			selected_is_toolbar = is_toolbar
		}
	}
	if selected < 0 { return false }
	id := runtime.options[selected].config_id.clone()
	value := view.next_value_for_config(&id, favorites_only, runtime) or { return false }
	set_config_option_and_default(view.owner.clone(), id, value, mut runtime) or { runtime.errors << err.msg() }
	return true
}

pub fn (view &ConfigOptionsView) selector_for_config_id(id &string) ?int {
	for index in 0 .. view.selectors.len {
		if *view.selectors[index].config_id() == *id { return index }
	}
	return none
}

pub fn (view &ConfigOptionsView) next_value_for_config(id &string, favorites_only bool, runtime &Runtime) ?ConfigValue {
	option := runtime.options_for_id(id) or { return none }
	if option.kind == .boolean {
		if favorites_only { return none }
		return ConfigValue{ kind: .boolean, boolean: !option.current_boolean }
	}
	if option.kind != .select { return none }
	mut options := extract_options(runtime, id)
	if favorites_only {
		favorites := runtime.favorites_for(id)
		mut retained := []ConfigOptionValue{}
		for item in options { if item.value in favorites { retained << item.clone() } }
		options = retained.clone()
	}
	if options.len == 0 { return none }
	current := get_current_select_value(runtime, id)
	mut next := 0
	if value := current {
		for index, item in options {
			if item.value == value {
				next = (index + 1) % options.len
				break
			}
		}
	}
	return ConfigValue{ kind: .value_id, id: options[next].value.clone() }
}

pub fn (mut view ConfigOptionsView) rebuild_selectors(mut runtime Runtime) {
	// Config option updates can mutate option values for existing IDs (for example,
	// reasoning levels after a model switch). Rebuild to refresh cached picker entries.
	view.overflow_open = false
	for mut selector in view.selectors { selector.menu_open = false }
	selectors, overflow := build_selectors(&view.owner, mut runtime)
	view.selectors = selectors
	view.has_overflow = overflow
	view.watch_revision = runtime.watch_revision
	runtime.notifications++
}

pub fn (mut view ConfigOptionsView) watch_changed(mut runtime Runtime) {
	if view.watch_revision != runtime.watch_revision { view.rebuild_selectors(mut runtime) }
}

pub fn build_selectors(owner &arc.Arc[Backend], mut runtime Runtime) ([]ConfigOptionSelector, bool) {
	toolbar, overflow := split_config_options(runtime.options.clone(), runtime.read_only)
	mut selectors := []ConfigOptionSelector{}
	for option in toolbar { selectors << new_selector(owner.clone(), option.clone(), mut runtime) }
	return selectors, overflow.len > 0
}

pub fn (view &ConfigOptionsView) build_overflow_menu(runtime &Runtime) ?UiNode {
	_, overflow := split_config_options(runtime.options.clone(), runtime.read_only)
	if overflow.len == 0 { return none }
	mut entries := []UiNode{}
	for option in overflow {
		if option.kind == .boolean {
			entries << UiNode{ kind: 'toggle_entry', label: option.name.clone(), checked: option.current_boolean, description: if borrowed := option.description {
				?string(borrowed.clone())
			} else {
				none
			}, description_format: runtime.description_format.clone(), properties: {
				'icon_position':      'end'
				'documentation_side': runtime.documentation_side.clone()
			}, action: UiAction{ kind: .toggle_boolean, config_id: option.config_id.clone() } }
		} else if option.kind == .select {
			mut label := option.name.clone()
			if name := find_option_name(&option.options, &option.current_value) {
				label = '${option.name}: ' + truncate_value_name(&name)
			}
			entries << UiNode{ kind: 'submenu', label: label, action: UiAction{ kind: .open_submenu, config_id: option.config_id.clone() } }
		}
	}
	return UiNode{ kind: 'context_menu', label: 'Agent Options', children: entries }
}

pub fn (view &ConfigOptionsView) open_overflow_submenu(id &string, mut runtime Runtime) ?ConfigOptionPicker {
	option := runtime.options_for_id(id) or { return none }
	if count_config_options(&option) == 0 { return none }
	return build_config_option_picker(view.owner.clone(), &option, true, mut runtime)
}

pub fn (view &ConfigOptionsView) render_overflow_menu() UiNode {
	return UiNode{ kind: 'popover_menu', id: 'agent-options-menu', label: 'Agent Options', aria_label: 'Agent Options', tooltip: 'Agent Options', properties: {
		'trigger_id':     'agent-options'
		'icon':           'filter'
		'icon_size':      'small'
		'icon_color':     'muted'
		'selected_style': 'tinted_accent'
		'anchor':         'bottom_right'
		'offset_x':       '0'
		'offset_y':       '-2'
	}, action: UiAction{ kind: .open_overflow } }
}

pub fn (view &ConfigOptionsView) render_view(runtime &Runtime) UiNode {
	mut children := []UiNode{}
	if view.has_overflow { children << view.render_overflow_menu() }
	for selector in view.selectors {
		if !selector.is_response_control { children << selector.render_selector(runtime) }
	}
	return UiNode{ kind: 'h_flex', properties: {
		'min_width': '0'
		'flex_wrap': 'true'
		'gap':       '1'
	}, children: children }
}

pub fn new_selector(owner arc.Arc[Backend], option SessionConfigOption, mut runtime Runtime) ConfigOptionSelector {
	category := toolbar_category(&option)
	response := !runtime.read_only && (category == ?Category(.speed) || category == ?Category(.thought_level))
	mut pickers := []ConfigOptionPicker{}
	if !runtime.read_only && option.kind == .select {
		pickers << build_config_option_picker(owner.clone(), &option, false, mut runtime)
	}
	return ConfigOptionSelector{ owner: owner, id: arc.new(option.config_id.clone()), is_response_control: response, pickers: pickers }
}

pub fn (selector &ConfigOptionSelector) current_option(runtime &Runtime) ?SessionConfigOption {
	return runtime.options_for_id(selector.config_id())
}

pub fn (selector &'a ConfigOptionSelector) config_id['a]() &'a string { return selector.id.get() }

pub fn (mut selector ConfigOptionSelector) toggle_picker(runtime &Runtime) bool {
	if runtime.read_only { return false }
	option := selector.current_option(runtime) or { return false }
	if count_config_options(&option) == 0 || selector.pickers.len == 0 { return false }
	selector.menu_open = !selector.menu_open
	return true
}
