// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub enum StateKind {
	initial
	querying_templates
	template_query_returned
	querying_features
	features_query_returned
	user_options_specifying
	confirming_write_dev_container
	template_write_failed
}

pub struct State implements Owned, IClone, Drop {
pub mut:
	kind         StateKind
	entries      []TemplateEntry
	query_errors []string
	write_errors []DevContainerError
mut:
	released bool
}

pub fn (state &State) clone() State {
	mut entries := []TemplateEntry{}
	for i in 0 .. state.entries.len { entries << state.entries[i].clone() }
	mut errors := []DevContainerError{}
	for i in 0 .. state.write_errors.len { errors << state.write_errors[i].clone() }
	return State{ kind: state.kind, entries: entries, query_errors: state.query_errors.clone(), write_errors: errors }
}

@[markused]
pub fn (mut state State) drop() {
	if state.released { return }
	state.released = true
	release_template_entries(mut state.entries)
	release_strings(mut state.query_errors)
	for state.write_errors.len > 0 {
		value := state.write_errors.pop()
		drop_owned(value)
	}
	unsafe { state.write_errors.free() }
}

pub enum MessageKind {
	search_templates
	templates_retrieved
	error_retrieving_templates
	template_selected
	template_options_specified
	template_options_completed
	features_retrieved
	features_selected
	need_confirm_write_dev_container
	confirm_write_dev_container
	failed_to_write_template
	go_back
}

pub struct Message implements Owned, Drop {
pub mut:
	kind         MessageKind
	entries      []TemplateEntry
	templates    []DevContainerTemplate
	features     []DevContainerFeature
	errors       []string
	write_errors []DevContainerError
mut:
	released bool
}

@[markused]
pub fn (mut message Message) drop() {
	if message.released { return }
	message.released = true
	release_template_entries(mut message.entries)
	for message.templates.len > 0 {
		value := message.templates.pop()
		drop_owned(value)
	}
	for message.features.len > 0 {
		value := message.features.pop()
		drop_owned(value)
	}
	for message.write_errors.len > 0 {
		value := message.write_errors.pop()
		drop_owned(value)
	}
	release_strings(mut message.errors)
	unsafe {
		message.templates.free()
		message.features.free()
		message.write_errors.free()
	}
}

fn release_template_entries(mut values []TemplateEntry) {
	for values.len > 0 {
		value := values.pop()
		drop_owned(value)
	}
	unsafe { values.free() }
}
