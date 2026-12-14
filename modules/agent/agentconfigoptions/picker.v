module agentconfigoptions

import sync.arc

pub fn build_config_option_picker(owner arc.Arc[Backend], option &SessionConfigOption, embedded bool, mut runtime Runtime) ConfigOptionPicker {
	mut delegate := new_picker_delegate(owner, option.config_id.clone(), mut runtime)
	// Overflow pickers have no toolbar trigger to show the option's description.
	if embedded {
		delegate.option_description = if borrowed := option.description {
			?string(borrowed.clone())
		} else {
			none
		}
	}
	return ConfigOptionPicker{ delegate: delegate, searchable: count_config_options(option) >= picker_threshold, embedded: embedded, reopenable: !embedded }
}

pub fn new_picker_delegate(owner arc.Arc[Backend], config_id string, mut runtime Runtime) ConfigOptionPickerDelegate {
	favorites := runtime.favorites_for(&config_id)
	options := extract_options(runtime, &config_id)
	entries := options_to_picker_entries(&options, &favorites)
	index := selected_entry(&entries, get_current_select_value(runtime, &config_id))
	runtime.notifications++
	return ConfigOptionPickerDelegate{ owner: owner, id: arc.new(config_id), filtered_entries: entries, all_options: options, selection: index, favorites: favorites, settings_revision: runtime.settings_revision }
}

fn selected_entry(entries &[]PickerEntry, current ?string) int {
	if value := current {
		for index, entry in entries {
			if entry.kind == .option && entry.option.value == value { return index }
		}
	}
	return 0
}

pub fn (picker &ConfigOptionPickerDelegate) current_value(runtime &Runtime) ?string {
	return get_current_select_value(runtime, picker.id.get())
}

pub fn picker_name() string { return 'config options' }

pub fn (picker &ConfigOptionPickerDelegate) match_count() int { return picker.filtered_entries.len }

pub fn (picker &ConfigOptionPickerDelegate) selected_index() int { return picker.selection }

pub fn (mut picker ConfigOptionPickerDelegate) set_selected_index(index int, mut runtime Runtime) {
	picker.selection = if picker.filtered_entries.len == 0 {
		0
	} else {
		if index < 0 {
			0
		} else if index >= picker.filtered_entries.len {
			picker.filtered_entries.len - 1
		} else {
			index
		}
	}
	runtime.notifications++
}

pub fn (picker &ConfigOptionPickerDelegate) can_select(index int, runtime &Runtime) bool {
	if index < 0 || index >= picker.filtered_entries.len || picker.filtered_entries[index].kind != .option {
		return false
	}
	id := &picker.filtered_entries[index].option.value
	for option in extract_options(runtime, picker.id.get()) {
		if option.value == *id { return true }
	}
	return false
}

pub fn (picker &ConfigOptionPickerDelegate) placeholder_text() string {
	return 'Select an option…'
}

pub fn (picker &ConfigOptionPickerDelegate) render_header(runtime &Runtime) ?UiNode {
	description := picker.option_description or { return none }
	return UiNode{ kind: 'description', id: 'config-option-description', description: description.clone(), description_format: runtime.description_format.clone(), tooltip: description.clone(), properties: {
		'debug_selector': 'config-option-description'
		'padding_x':      '2'
		'padding_y':      '1'
		'label_size':     'small'
		'color':          'muted'
		'line_clamp':     '3'
	} }
}

pub fn (mut picker ConfigOptionPickerDelegate) update_matches(query string, mut runtime Runtime) ! {
	options := if query.len == 0 {
		picker.all_options.clone()
	} else {
		fuzzy_search_options(picker.all_options.clone(), &query, &picker.owner)!
	}
	picker.query = query
	picker.filtered_entries = options_to_picker_entries(&options, &picker.favorites)
	index := selected_entry(&picker.filtered_entries, picker.current_value(runtime))
	picker.set_selected_index(index, mut runtime)
	runtime.notifications++
}

pub fn (mut picker ConfigOptionPickerDelegate) settings_changed(mut runtime Runtime) ! {
	if picker.settings_revision == runtime.settings_revision { return }
	picker.settings_revision = runtime.settings_revision
	favorites := runtime.favorites_for(picker.id.get())
	mut changed := favorites.len != picker.favorites.len
	for favorite in favorites { if favorite !in picker.favorites { changed = true } }
	if changed {
		picker.favorites = favorites
		picker.update_matches(picker.query.clone(), mut runtime)!
	}
}

pub fn (mut picker ConfigOptionPickerDelegate) confirm(_secondary bool, mut runtime Runtime) {
	if !picker.can_select(picker.selection, runtime) { return }
	// A deployed picker may outlive the option kind or choices that created it.
	value := picker.filtered_entries[picker.selection].option.value.clone()
	set_config_option_and_default(picker.owner.clone(), picker.id.get().clone(), ConfigValue{ kind: .value_id, id: value }, mut runtime) or { runtime.errors << err.msg() }
	runtime.dismiss_events++
}

pub fn (mut picker ConfigOptionPickerDelegate) dismissed() { picker.pending_query_reset = true }

pub fn (mut picker ConfigOptionPickerDelegate) flush_deferred(mut runtime Runtime) ! {
	if picker.pending_query_reset {
		picker.pending_query_reset = false
		picker.update_matches(''.to_owned(), mut runtime)!
	}
}

pub fn (mut picker ConfigOptionPickerDelegate) hover_entry(index int, hovered bool, mut runtime Runtime) {
	if index < 0 || index >= picker.filtered_entries.len || picker.filtered_entries[index].kind != .option {
		return
	}
	entry := picker.filtered_entries[index].clone()
	if description := entry.option.description {
		if hovered {
			picker.selected_description = HoverDescription{ index: index, description: description.clone() }
		} else {
			selected := picker.documentation_aside_index() or { -1 }
			if selected == index { picker.selected_description = none }
		}
		runtime.notifications++
	}
}

pub fn (picker &ConfigOptionPickerDelegate) toggle_favorite(value_id &string, desired bool, mut runtime Runtime) ! {
	mut exists := false
	for option in extract_options(runtime, picker.id.get()) {
		if option.value == *value_id {
			exists = true
			break
		}
	}
	if !exists { return }
	save := picker.owner.get().save_favorite
	request := FavoriteRequest{ server_id: picker.owner.get().server_id.clone(), filesystem_id: picker.owner.get().filesystem_id.clone(), config_id: picker.id.get().clone(), value_id: value_id.clone(), favorite: desired }
	save(request.clone())!
	runtime.favorite_updates << request
}

pub fn (picker &ConfigOptionPickerDelegate) render_match(index int, selected bool, runtime &Runtime) ?UiNode {
	if index < 0 || index >= picker.filtered_entries.len { return none }
	entry := &picker.filtered_entries[index]
	if entry.kind == .separator {
		return UiNode{ kind: 'separator', label: entry.title.clone(), properties: {
			'margin_top': if index > 0 { '1' } else { '0' }
			'padding_x':  '2'
			'padding_y':  '1'
			'text_size':  'xs'
			'color':      'muted'
		} }
	}
	option := &entry.option
	current := picker.current_value(runtime)
	favorite := option.value in picker.favorites
	star := UiNode{ kind: 'icon_button', id: 'toggle-favorite-config-option-${index}', tooltip: if favorite {
		'Unfavorite'
	} else {
		'Favorite'
	}, properties: {
		'icon':          if favorite { 'star_filled' } else { 'star' }
		'color':         if favorite { 'accent' } else { 'default' }
		'icon_size':     'small'
		'elevation':     'elevated_surface'
		'padding_right': '1.5'
	}, action: UiAction{ kind: .toggle_favorite, config_id: picker.id.get().clone(), value_id: option.value.clone(), desired: !favorite, index: index } }
	return UiNode{ kind: 'list_item', id: 'config-option-picker-item-${index}', label: option.name.clone(), description: if borrowed := option.description {
		?string(borrowed.clone())
	} else {
		none
	}, selected: selected, checked: current == ?string(option.value), properties: {
		'inset':               'true'
		'spacing':             'sparse'
		'label_truncate':      'true'
		'width':               'full'
		'check_icon':          'check'
		'check_color':         'accent'
		'check_padding_right': '2'
		'favorite_on_hover':   'true'
	}, children: [star], action: UiAction{ kind: .choose_option, config_id: picker.id.get().clone(), value_id: option.value.clone(), index: index } }
}

pub fn (picker &ConfigOptionPickerDelegate) documentation_aside(runtime &Runtime) ?DocumentationAside {
	description := picker.selected_description or { return none }
	return DocumentationAside{ index: description.index, text: description.description.clone(), format: runtime.description_format.clone(), side: runtime.documentation_side.clone() }
}

pub fn (picker &ConfigOptionPickerDelegate) documentation_aside_index() ?int {
	if description := picker.selected_description { return description.index }
	return none
}
