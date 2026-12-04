module agentconfigoptions

import sync.arc

pub fn toolbar_category(option &SessionConfigOption) ?Category {
	category := option.category or { return none }
	if option.kind == .select && category in [.model, .thought_level, .mode] && count_config_options(option) > 0 {
		return category
	}
	if option.kind == .boolean && category == .speed { return category }
	return none
}

pub fn split_config_options(options []SessionConfigOption, read_only bool) ([]SessionConfigOption, []SessionConfigOption) {
	mut remaining := []SessionConfigOption{}
	for option in options {
		if option.kind == .boolean || (option.kind == .select && (read_only || count_config_options(&option) > 0)) {
			remaining << option.clone()
		}
	}
	if read_only {
		remaining.reverse_in_place()
		return remaining, []SessionConfigOption{}
	}
	mut toolbar := []SessionConfigOption{}
	for category in [Category.speed, .thought_level, .mode, .model] {
		for index in 0 .. remaining.len {
			snapshot := remaining[index].clone()
			if toolbar_category(&snapshot) == ?Category(category) {
				toolbar << remaining[index].clone()
				remaining.delete(index)
				break
			}
		}
	}
	return toolbar, remaining
}

pub fn count_config_options(option &SessionConfigOption) int {
	if option.kind != .select { return 0 }
	return match option.options.kind {
		.ungrouped { option.options.options.len }
		.grouped {
			mut count := 0
			for group in option.options.groups { count += group.options.len }
			count
		}
		.unsupported { 0 }
	}
}

pub fn find_option_name(options &SelectOptions, value_id &string) ?string {
	if options.kind == .ungrouped {
		for option in options.options {
			if option.value == *value_id { return option.name.clone() }
		}
	} else if options.kind == .grouped {
		for group in options.groups {
			for option in group.options {
				if option.value == *value_id { return option.name.clone() }
			}
		}
	}
	return none
}

pub fn extract_options(runtime &Runtime, config_id &string) []ConfigOptionValue {
	option := runtime.options_for_id(config_id) or { return []ConfigOptionValue{} }
	if option.kind != .select { return []ConfigOptionValue{} }
	mut result := []ConfigOptionValue{}
	if option.options.kind == .ungrouped {
		for item in option.options.options {
			result << ConfigOptionValue{ value: item.value.clone(), name: item.name.clone(), description: if borrowed := item.description {
				?string(borrowed.clone())
			} else {
				none
			} }
		}
	} else if option.options.kind == .grouped {
		for group in option.options.groups {
			for item in group.options {
				result << ConfigOptionValue{ value: item.value.clone(), name: item.name.clone(), description: if borrowed := item.description {
					?string(borrowed.clone())
				} else {
					none
				}, group: group.name.clone() }
			}
		}
	}
	return result
}

pub fn get_current_select_value(runtime &Runtime, config_id &string) ?string {
	option := runtime.options_for_id(config_id) or { return none }
	if option.kind != .select { return none }
	return option.current_value.clone()
}

pub fn setting_value_for_config_option(option &SessionConfigOption) ?ConfigValue {
	if option.kind == .boolean {
		return ConfigValue{ kind: .boolean, boolean: option.current_boolean }
	}
	if option.kind == .select {
		if _ := find_option_name(&option.options, &option.current_value) {
			return ConfigValue{ kind: .value_id, id: option.current_value.clone() }
		}
	}
	return none
}

pub fn options_to_picker_entries(options &[]ConfigOptionValue, favorites &[]string) []PickerEntry {
	mut entries := []PickerEntry{}
	mut preferred := []ConfigOptionValue{}
	for option in options { if option.value in *favorites { preferred << option.clone() } }
	if preferred.len > 0 {
		entries << PickerEntry{ kind: .separator, title: 'Favorites' }
		for option in preferred { entries << PickerEntry{ kind: .option, option: option.clone() } }
		// If the remaining list would start ungrouped (group == None), insert a separator so
		// Favorites doesn't visually run into the main list.
		if options.len > 0 && (*options)[0].group == none {
			entries << PickerEntry{ kind: .separator, title: 'All Options' }
		}
	}
	mut current_group := ?string(none)
	for option in options {
		if option.group != current_group {
			if group := option.group {
				entries << PickerEntry{ kind: .separator, title: group.clone() }
			}
			current_group = if borrowed := option.group { ?string(borrowed.clone()) } else { none }
		}
		entries << PickerEntry{ kind: .option, option: option.clone() }
	}
	return entries.clone()
}

pub fn fuzzy_search_options(options []ConfigOptionValue, query &string, owner &arc.Arc[Backend]) ![]ConfigOptionValue {
	mut candidates := []SearchCandidate{}
	for index, option in options {
		group := option.group or { '' }
		description := option.description or { '' }
		candidates << SearchCandidate{ index: index, name: option.name.clone(), text: '${option.name} ${group} ${description} ${option.value}' }
	}
	search := owner.get().search
	indices := search(SearchRequest{ candidates: candidates, query: query.clone() })!
	mut result := []ConfigOptionValue{}
	for index in indices {
		if index < 0 || index >= options.len {
			return error('model_search adapter returned invalid candidate index ${index}')
		}
		result << options[index].clone()
	}
	return result
}

pub fn set_config_option_and_default(owner arc.Arc[Backend], config_id string, value ConfigValue, mut runtime Runtime) ! {
	if runtime.read_only { return error('Session configuration is read-only') }
	set_option := owner.get().set_option
	options := set_option(ConfigRequest{ session_id: owner.get().session_id.clone(), config_id: config_id.clone(), value: value }) or {
		if runtime.workspace_alive { runtime.errors << 'Could not change agent option: ${err}' }
		return err
	}
	runtime.options = options.clone()
	// Saving the request would make rejected or normalized choices future defaults.
	for option in options {
		if option.config_id == config_id {
			if accepted := setting_value_for_config_option(&option) {
				save := owner.get().save_default
				request := DefaultRequest{ server_id: owner.get().server_id.clone(), filesystem_id: owner.get().filesystem_id.clone(), config_id: config_id.clone(), value: accepted }
				save(request.clone())!
				runtime.default_updates << request
			}
			break
		}
	}
}

pub fn toggle_boolean_config_option(owner arc.Arc[Backend], config_id string, mut runtime Runtime) {
	if runtime.read_only { return }
	option := runtime.options_for_id(&config_id) or { return }
	if option.kind != .boolean { return }
	set_config_option_and_default(owner, config_id, ConfigValue{ kind: .boolean, boolean: !option.current_boolean }, mut runtime) or { runtime.errors << err.msg() }
}
