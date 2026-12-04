// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub fn (modal &Modal) accept_message(input Message) ! {
	mut message := input
	defer { drop_owned(message) }
	mut next := []State{}
	match message.kind {
		.search_templates {
			modal.host().spawn(new_registry_job(.templates, modal.downgrade(), modal.host()))!
			next << State{ kind: .querying_templates }
		}
		.error_retrieving_templates {
			next << State{ kind: .template_query_returned, query_errors: [take_string(mut message.errors)] }
		}
		.go_back {
			state := modal.state()
			defer { drop_owned(state) }
			match state.kind {
				.initial, .querying_templates { next << State{ kind: .initial } }
				.user_options_specifying {
					if state.entries[0].current_option_index <= 1 {
						modal.accept_message(Message{ kind: .search_templates })!
					} else {
						mut entry := state.entries[0].clone()
						entry.current_option_index = int_max(entry.current_option_index - 2, 0)
						modal.accept_message(Message{ kind: .template_options_specified, entries: [entry] })!
					}
				}
				else { next << State{ kind: .initial } }
			}
		}
		.templates_retrieved {
			mut entries := []TemplateEntry{}
			for message.templates.len > 0 { entries << new_template_entry(message.templates.pop()) }
			entries.reverse_in_place()
			state := modal.state()
			accepted := state.kind == .querying_templates
			drop_owned(state)
			if accepted {
				mut candidates := []TemplateEntry{}
				for i in 0 .. entries.len { candidates << entries[i].clone() }
				delegate := new_template_picker_delegate('Select a template'.clone(), modal.downgrade(), candidates, .template_selected)
				picker := new_template_picker(delegate, modal.host())!
				mut guard := modal.borrow_mut()
				release_pickers(mut guard.data.template_pickers)
				guard.data.template_pickers << picker
				drop_owned(guard)
				next << State{ kind: .template_query_returned, entries: entries }
			} else {
				release_template_entries(mut entries)
			}
		}
		.template_selected, .template_options_specified {
			mut entry := take_template_entry(mut message.entries)
			if entry.template.options.len == 0 || entry.current_option_index < 0 || entry.current_option_index >= entry.template.options[0].entries.len {
				return modal.accept_message(Message{ kind: .template_options_completed, entries: [entry] })
			}
			option := entry.template.options[0].entries[entry.current_option_index].clone()
			values := option.option.possible_values()
			mut navigable := []NavigableOption{}
			for i in 0 .. values.len {
				focus := modal.host().object(NativeRequest{ op: .new_navigable_entry })!
				navigable << NavigableOption{ value: values[i].clone(), focus: focus }
			}
			drop_owned(values)
			selection := TemplateOptionSelection{ option_name: option.name.clone(), description: if option.option.description.len > 0 {
				option.option.description[0].clone()
			} else {
				''.clone()
			}, navigable_options: navigable }
			drop_owned(option)
			entry.current_option_index++
			for entry.current_option.len > 0 {
				previous := entry.current_option.pop()
				drop_owned(previous)
			}
			entry.current_option << selection
			next << State{ kind: .user_options_specifying, entries: [entry] }
		}
		.template_options_completed {
			modal.host().spawn(new_registry_job(.features, modal.downgrade(), modal.host()))!
			next << State{ kind: .querying_features, entries: [take_template_entry(mut message.entries)] }
		}
		.features_retrieved {
			state := modal.state()
			defer { drop_owned(state) }
			if state.kind == .querying_features {
				mut candidates := []FeatureEntry{}
				for i in 0 .. message.features.len {
					candidates << FeatureEntry{ feature: message.features[i].clone(), toggle_state: .unselected }
				}
				delegate := new_feature_picker_delegate('Select features to add'.clone(), modal.downgrade(), candidates, state.entries[0].clone(), .features_selected)
				picker := new_feature_picker(delegate, modal.host())!
				mut guard := modal.borrow_mut()
				release_pickers(mut guard.data.feature_pickers)
				guard.data.feature_pickers << picker
				drop_owned(guard)
				next << State{ kind: .features_query_returned, entries: [state.entries[0].clone()] }
			}
		}
		.features_selected, .confirm_write_dev_container {
			if workspace := modal.owner.get().workspace.upgrade() {
				dispatch_apply_templates(take_template_entry(mut message.entries), workspace, message.kind == .features_selected, modal)!
			}
		}
		.need_confirm_write_dev_container {
			next << State{ kind: .confirming_write_dev_container, entries: [take_template_entry(mut message.entries)] }
		}
		.failed_to_write_template {
			next << State{ kind: .template_write_failed, write_errors: [take_dev_error(mut message.write_errors)] }
		}
	}
	if next.len > 0 { modal.replace_state(take_state(mut next))! }
	drop_owned(next)
	modal.host().notify()!
}

fn release_pickers(mut values []Picker) {
	for values.len > 0 {
		mut picker := values.pop()
		picker.drop()
	}
	unsafe { values.free() }
}

pub fn (modal &Modal) template_picker() ?Picker {
	guard := modal.borrow_mut()
	if guard.data.template_pickers.len == 0 {
		drop_owned(guard)
		return none
	}
	result := guard.data.template_pickers[0].clone()
	drop_owned(guard)
	return result
}

pub fn (modal &Modal) feature_picker() ?Picker {
	guard := modal.borrow_mut()
	if guard.data.feature_pickers.len == 0 {
		drop_owned(guard)
		return none
	}
	result := guard.data.feature_pickers[0].clone()
	drop_owned(guard)
	return result
}
