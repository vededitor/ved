// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

fn back_row(modal &Modal, name IconName, text string, action UiAction) !Element {
	selected := modal.host().contains_focused(&modal.owner.get().back)!
	return Element{ kind: .div, focus: [modal.owner.get().back.clone()], callbacks: [modal_callback(modal, .confirm, action, []TemplateEntry{}, false)], children: [Element{ kind: .list_item, id: 'li-goback'.clone(), style: Style{ inset: true, sparse: true }, selected: toggle(selected), callbacks: [modal_callback(modal, .click, action, []TemplateEntry{}, true)], children: [
		icon(name, .muted),
		label(text),
	] }] }
}

pub fn (modal &Modal) render_initial() !Element {
	selected := modal.host().contains_focused(&modal.owner.get().confirm)!
	item := Element{ kind: .list_item, id: 'li-search-containers'.clone(), style: Style{ inset: true, sparse: true }, selected: toggle(selected), callbacks: [modal_callback(modal, .click, .search_templates, []TemplateEntry{}, true)], children: [
		icon(.magnifying_glass, .muted),
		label('Search for Dev Container Templates'.clone()),
	] }
	row := Element{ kind: .div, focus: [modal.owner.get().confirm.clone()], callbacks: [modal_callback(modal, .confirm, .search_templates, []TemplateEntry{}, false)], children: [item] }
	content := Element{ kind: .div, style: Style{ padding_scale: 1 }, children: [
		header(modal, 'Create Dev Container'.clone()),
		separator(),
		row,
	] }
	return Element{ kind: .navigable, entries: [modal.owner.get().confirm.clone()], children: [content] }
}

pub fn (modal &Modal) render_error(title string, message string) Element {
	return Element{ kind: .vertical, style: Style{ padding_scale: 1 }, children: [
		header(modal, title),
		separator(),
		Element{ kind: .vertical, style: Style{ whitespace_normal: true }, children: [label(message)] },
	] }
}

pub fn (modal &Modal) render_retrieved_templates() !Element {
	picker := modal.template_picker() or { return Element{} }
	defer { drop_owned(picker) }
	element := Element{ kind: .div, focus: [modal.focus_handle()], children: [Element{ kind: .picker, pickers: [picker.clone()] }] }
	focus := picker.focus_handle()
	modal.host().focus(&focus)!
	drop_owned(focus)
	return element
}

pub fn (modal &Modal) render_features_query_returned() !Element {
	picker := modal.feature_picker() or { return Element{} }
	defer { drop_owned(picker) }
	element := Element{ kind: .div, focus: [modal.focus_handle()], children: [Element{ kind: .picker, pickers: [picker.clone()] }] }
	focus := picker.focus_handle()
	modal.host().focus(&focus)!
	drop_owned(focus)
	return element
}

pub fn (modal &Modal) render_user_options_specifying(entry TemplateEntry) !Element {
	defer { drop_owned(entry) }
	return modal.render_options_borrowed(&entry)
}

fn (modal &Modal) render_options_borrowed(entry &TemplateEntry) !Element {
	if entry.current_option.len == 0 { return Element{} }
	current := &entry.current_option[0]
	title := Element{ kind: .div, id: 'title'.clone(), tooltip: [current.description.clone()], focus: [modal.focus_handle()], children: [Element{ kind: .header, children: [
		headline('Template Option: '.clone()),
		headline(current.option_name.clone()),
	] }] }
	mut children := [title, separator()]
	mut entries := []Object{}
	for i in 0 .. current.navigable_options.len {
		option := &current.navigable_options[i]
		mut action_entry := entry.clone()
		action_entry.options_selected[current.option_name.clone()] = option.value.clone()
		mut click_entry := entry.clone()
		click_entry.options_selected[current.option_name.clone()] = option.value.clone()
		selected := modal.host().contains_focused(&option.focus)!
		item := Element{ kind: .list_item, id: 'li-option-${option.value}', style: Style{ inset: true, sparse: true }, selected: toggle(selected), callbacks: [modal_callback(modal, .click, .option_selected, [click_entry], true)], children: [label(option.value.clone())] }
		children << Element{ kind: .div, id: 'li-parent-${option.value}', focus: [option.focus.clone()], callbacks: [modal_callback(modal, .confirm, .option_selected, [action_entry], false)], children: [item] }
		entries << option.focus.clone()
	}
	children << separator()
	children << back_row(modal, .return_icon, 'Go Back'.clone(), .go_back)!
	entries << modal.owner.get().back.clone()
	return Element{ kind: .navigable, entries: entries, children: [Element{ kind: .div, children: children }] }
}

pub fn (modal &Modal) render_confirming_write_dev_container(entry TemplateEntry) !Element {
	defer { drop_owned(entry) }
	title := Element{ kind: .div, focus: [modal.focus_handle()], children: [Element{ kind: .header, children: [
		icon(.warning, .warning),
		headline('Overwrite Existing Configuration?'.clone()),
	] }] }
	selected := modal.host().contains_focused(&modal.owner.get().confirm)!
	overwrite := Element{ kind: .list_item, id: 'li-search-containers'.clone(), style: Style{ inset: true, sparse: true }, selected: toggle(selected), callbacks: [modal_callback(modal, .click, .confirm_write, [entry.clone()], true)], children: [
		icon(.check, .muted),
		label('Overwrite'.clone()),
	] }
	row := Element{ kind: .div, focus: [modal.owner.get().confirm.clone()], callbacks: [modal_callback(modal, .confirm, .confirm_write, [entry.clone()], false)], children: [overwrite] }
	cancel := back_row(modal, .x_circle, 'Cancel'.clone(), .dismiss)!
	return Element{ kind: .navigable, entries: [modal.owner.get().confirm.clone(),
		modal.owner.get().back.clone()], children: [Element{ kind: .div, children: [
		title,
		row,
		cancel,
	] }] }
}

fn (modal &Modal) render_querying(message string) !Element {
	spinner := Element{ kind: .icon, icon: .arrow_circle, color: .muted, style: Style{ rotation_argument: 2 } }
	row := Element{ kind: .div, children: [Element{ kind: .list_item, id: 'li-querying'.clone(), style: Style{ inset: true, sparse: true }, children: [
		spinner,
		label(message),
	] }] }
	back := back_row(modal, .pencil, 'Go Back'.clone(), .go_back)!
	return Element{ kind: .navigable, entries: [modal.owner.get().back.clone()], children: [Element{ kind: .div, children: [
		header(modal, 'Create Dev Container'.clone()),
		separator(),
		row,
		separator(),
		back,
	] }] }
}

pub fn (modal &Modal) render_querying_templates() !Element {
	return modal.render_querying('Querying template registry...'.clone())
}

pub fn (modal &Modal) render_querying_features() !Element {
	return modal.render_querying('Querying features...'.clone())
}

pub fn (modal &Modal) render_for_state(input State) !Element {
	mut state := input
	defer { drop_owned(state) }
	return match state.kind {
		.initial { modal.render_initial()! }
		.querying_templates { modal.render_querying_templates()! }
		.template_query_returned {
			if state.query_errors.len == 0 {
				modal.render_retrieved_templates()!
			} else {
				modal.render_error('Error Retrieving Templates'.clone(), state.query_errors.pop())
			}
		}
		.user_options_specifying { modal.render_user_options_specifying(state.entries.pop())! }
		.querying_features { modal.render_querying_features()! }
		.features_query_returned { modal.render_features_query_returned()! }
		.confirming_write_dev_container {
			modal.render_confirming_write_dev_container(state.entries.pop())!
		}
		.template_write_failed {
			mut reply := modal.host().request(NativeRequest{ op: .format_devcontainer_error, errors: [state.write_errors.pop()] })!
			defer { drop_owned(reply) }
			if reply.strings.len != 1 {
				return error('DevContainerError::Display adapter must return one string')
			}
			modal.render_error('Error Creating Dev Container Definition'.clone(), reply.strings.pop())
		}
	}
}

pub fn (modal &Modal) render_inner() !Element {
	element := modal.render_for_state(modal.state())!
	return Element{ kind: .div, style: Style{ elevation: 3, width_rem: 34 }, key_context: 'ContainerModal'.clone(), callbacks: [modal_callback(modal, .cancel, .dismiss, []TemplateEntry{}, false)], children: [element] }
}

pub fn (modal &Modal) render() !Element { return modal.render_inner() }
