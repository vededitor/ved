// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.settings.settingspage

fn action_button(window &SettingsWindow, id string, text string, kind CallbackKind, mut cx Host) UiElement {
	mut node := element('Button', id, text)
	node.prop('style', 'OutlinedGhost')
	node.prop('size', 'Medium')
	node.bind(UiBinding{ kind: kind, owner: window.weak() }, mut cx)
	return node
}

// Rust: settings_ui.rs:1547
pub fn render_settings_item_link(id string, path ?string, sub_field bool, window &SettingsWindow, mut cx Host) UiElement {
	copied := path != none && path == window.last_copied_link_path
	mut node := element('IconButton', id + '-copy-link-btn', '')
	node.label = 'Copy Link'
	node.prop('tooltip', 'Copy Link')
	node.prop('icon', if copied { 'Check' } else { 'Link' })
	node.prop('color', if copied { 'Success' } else { 'Muted' })
	node.prop('size', 'Small')
	node.prop('shape', 'Square')
	node.prop('position', 'absolute')
	node.prop('top_px', '18')
	node.prop('left_px', if sub_field { '-8.5' } else { '-22' })
	node.prop('visible_on_hover', if sub_field { 'setting-sub-item' } else { 'setting-item' })
	if value := path {
		node.bind(UiBinding{ kind: .copy_link, owner: window.weak(), text: value }, mut cx)
	}
	return node
}

// Rust: settings_ui.rs:1409
pub fn render_settings_item_layout(window &SettingsWindow, title string, description string, control UiElement, reset ?UiBinding, modified ?string, path ?string, sub_field bool, mut cx Host) UiElement {
	mut row := element('h_flex', title.clone(), '')
	row.prop('min_width', '0')
	row.prop('justify', 'between')
	mut left := element('v_flex', 'setting-labels', '')
	left.prop('position', 'relative')
	left.prop('width', '100%')
	left.prop('max_width', '66.666%')
	left.prop('min_width', '0')
	mut heading := element('h_flex', 'setting-title', '')
	heading.prop('gap', '1')
	heading.add(element('Label', 'title', title.clone()))
	if callback := reset {
		mut reset_button := element('IconButton', 'reset-to-default-btn', '')
		reset_button.label = 'Reset to Default'
		reset_button.prop('tooltip', 'Reset to Default')
		reset_button.prop('icon', 'Undo')
		reset_button.prop('icon_color', 'Muted')
		reset_button.prop('icon_size', 'Small')
		mut binding := callback.clone()
		binding.owner = window.weak()
		reset_button.bind(binding, mut cx)
		heading.add(reset_button)
	}
	if name := modified {
		mut label := element('Label', 'modified-in', '—  Modified in ' + name)
		label.prop('color', 'Muted')
		label.prop('size', 'Small')
		heading.add(label)
	}
	left.add(heading)
	mut desc := element('Label', 'description', description)
	desc.prop('size', 'Small')
	desc.prop('color', 'Muted')
	desc.prop('render_code_spans', 'true')
	left.add(desc)
	row.add(left)
	row.add(control)
	if window.sub_page_stack.len == 0 {
		row.add(render_settings_item_link(description, path, sub_field, window, mut cx))
	}
	return row
}

// Rust: settings_ui.rs:1482
pub fn render_settings_item(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, control UiElement, sub_field bool, mut cx Host) UiElement {
	source, _ := file_set_in(&item.field, file, &cx)
	reset := if sub_field {
		?UiBinding(none)
	} else {
		reset_to_default_fn(&item.field, file, source, &cx)
	}
	mut modified := ?string(none)
	if location := file_from_settings(source.clone()) {
		if location != file { modified = window.display_name(&location, &cx) }
	}
	mut wrapped := control.clone()
	if is_overridden_by_organization(&item.field, &cx) {
		wrapped = element('h_flex', 'organization-override', '')
		wrapped.prop('gap', '2')
		mut warning := element('Icon', item.title + '-organization-configuration-warning', 'Warning')
		warning.prop('color', 'Warning')
		warning.prop('size', 'Small')
		warning.prop('tooltip', 'Overridden by Organization')
		warning.prop('tooltip_meta', 'Contact your organization admins to adjust this setting.')
		wrapped.add(warning)
		wrapped.add(control)
	}
	return render_settings_item_layout(window, item.title, item.description, wrapped, reset, modified, item.field.json_path, sub_field, mut cx)
}

fn render_control(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, kind RendererKind, mut cx Host) UiElement {
	return match kind {
		.unimplemented {
			mut control := action_button(window, 'open-in-settings-file', 'Edit in settings.json', .open_current_file, mut cx)
			control.prop('style', 'Outlined')
			control.prop('tooltip_action', 'OpenCurrentFile')
			control
		}
		.text { render_text_field(window, item, file, mut cx) }
		.toggle { render_toggle_button(window, item, file, mut cx) }
		.number { render_editable_number_field(window, item, file, mut cx) }
		.dropdown { render_dropdown(window, item, file, mut cx) }
		.font { render_font_picker(window, item, file, mut cx) }
		.theme { render_theme_picker(window, item, file, mut cx) }
		.icon_theme { render_icon_theme_picker(window, item, file, mut cx) }
		.ollama { render_ollama_model_picker(window, item, file, mut cx) }
		.audio_input, .audio_output, .custom {
			mut control := element('native_control', item.field.json_path or { item.title }, '')
			control.label = item.title
			control.description = item.description
			control.prop('renderer', kind.str())
			control.value = cx.settings.resolve(&item.field, file, false, &cx).value
			cx.request(NativeRequest{
				operation: .render_external
				owner:     window.weak()
				text:      kind.str()
				path:      item.field.path
				fields:    {
					'file': file.key()
				}
				callback:  'external_field_control'
			})
			control.bind(UiBinding{ kind: .write_picker, event: .change, owner: window.weak(), field: item.field.clone(), file: file.clone() }, mut cx)
			control
		}
	}
}

fn render_setting_inner(window &SettingsWindow, item &settingspage.SettingItem, padding bool, sub_field bool, extra_bottom bool, mut cx Host) (UiElement, bool) {
	file := window.current_file.clone()
	_, found := file_set_in(&item.field, file, &cx)
	type_id := field_type_id(&item.field, &cx)
	renderer := cx.renderers.renderers[type_id]
	registered := type_id in cx.renderers.renderers
	warning := if !registered {
		'NO RENDERER'
	} else if cx.debug_assertions && !found {
		'NO DEFAULT'
	} else {
		''
	}
	mut control := UiElement{}
	if warning == '' {
		control = render_control(window, item, file, renderer, mut cx)
	} else {
		control = element('Button', 'error-warning', warning)
		control.prop('style', 'Outlined')
		control.prop('size', 'Medium')
		control.prop('start_icon', 'Debug')
		control.prop('color', 'Error')
		control.prop('tooltip', field_type_name(&item.field, &cx))
	}
	mut field := render_settings_item(window, item, file, control, sub_field, mut cx)
	if padding {
		field.prop('padding_top', '4')
		field.prop('padding_bottom', if extra_bottom { '10' } else { '4' })
	}
	return field, warning == ''
}

fn divider() UiElement { return element('Divider', 'divider', 'horizontal') }

// Rust: settings_ui.rs:1126
pub fn render_page_item(window &SettingsWindow, item &settingspage.SettingsPageItem, index int, bottom_border bool, extra_bottom bool, mut cx Host) UiElement {
	if item.kind == .section_header {
		return element('SettingsSectionHeader', 'section-' + index.str(), item.header)
	}
	mut wrapper := element('v_flex', 'item-' + index.str(), '')
	wrapper.prop('group', 'setting-item')
	wrapper.prop('padding_x', '8')
	match item.kind {
		.setting {
			field, _ := render_setting_inner(window, &item.setting, true, false, extra_bottom, mut cx)
			wrapper.add(field)
		}
		.dynamic {
			field, ok := render_setting_inner(window, &item.dynamic.discriminant, true, false, extra_bottom, mut cx)
			mut discriminant := ?int(none)
			chain := cx.settings.value_chain(&window.current_file, false)
			for file in chain {
				if settings := cx.settings.contents[file.key()] {
					if value := item.dynamic.pick_discriminant(&settings, &cx.page_context) {
						discriminant = value
						break
					}
				}
			}
			mut has_subfields := false
			if d := discriminant {
				has_subfields = ok && d >= 0 && d < item.dynamic.fields.len && item.dynamic.fields[d].len > 0
			}
			mut main := field.clone()
			if has_subfields { main.prop('padding_bottom', '4') }
			wrapper.add(main)
			wrapper.prop('id', 'dynamic-item')
			if !has_subfields && bottom_border { wrapper.add(divider()) }
			if ok {
				if d := discriminant {
					if d >= 0 && d < item.dynamic.fields.len {
						fields := item.dynamic.fields[d]
						for i, subfield in fields {
							mut child, _ := render_setting_inner(window, &subfield, false, true, extra_bottom, mut cx)
							child.prop('group', 'setting-sub-item')
							child.prop('margin_x', '8')
							child.prop('padding', '4')
							child.prop('border_top', '1')
							child.prop('border_style', 'dashed')
							child.prop('border_color', 'border_variant')
							child.prop('background', 'element_background@0.2')
							if i == fields.len - 1 {
								child.prop('border_bottom', '1')
								if extra_bottom { child.prop('margin_bottom', '8') }
							}
							wrapper.add(child)
						}
					}
				} else {
					wrapper.prop('source_invariant_error', 'discriminant missing after renderer succeeded')
				}
			}
			return wrapper
		}
		.subpage, .action {
			title := if item.kind == .subpage { item.subpage.title } else { item.action.title }
			description := if item.kind == .subpage {
				item.subpage.description
			} else {
				item.action.description
			}
			mut row := element('h_flex', title.clone(), '')
			row.prop('justify', 'between')
			row.prop('min_width', '0')
			row.prop('width', '100%')
			row.prop('padding_top', '4')
			row.prop('padding_bottom', if extra_bottom { '10' } else { '4' })
			mut left := element('v_flex', 'link-title', '')
			left.prop('max_width', '50%')
			left.prop('width', '100%')
			left.prop('position', 'relative')
			left.add(element('Label', 'title', title.clone()))
			if text := description {
				mut desc := element('Label', 'description', text)
				desc.prop('size', 'Small')
				desc.prop('color', 'Muted')
				left.add(desc)
			}
			row.add(left)
			if item.kind == .subpage {
				mut configure := element('Button', 'sub-page-' + title, 'Configure')
				configure.label = 'Configure ' + title
				configure.prop('style', 'OutlinedGhost')
				configure.prop('size', 'Medium')
				configure.prop('end_icon', 'ChevronRight')
				configure.bind(UiBinding{ kind: .configure_subpage, owner: window.weak(), index: index, link: item.subpage.clone() }, mut cx)
				row.add(configure)
				row.add(render_settings_item_link(title, item.subpage.json_path, false, window, mut cx))
			} else {
				mut action := element('Button', 'action-link-' + title, item.action.button_text)
				action.prop('style', 'OutlinedGhost')
				action.prop('size', 'Medium')
				action.prop('end_icon', 'ArrowUpRight')
				action.bind(UiBinding{ kind: .invoke_page_action, owner: window.weak(), action: item.action.clone() }, mut cx)
				row.add(action)
			}
			wrapper.add(row)
		}
		else {}
	}
	if bottom_border { wrapper.add(divider()) }
	return wrapper
}

// Rust: settings_ui.rs:3575
pub fn (window &SettingsWindow) render_no_results() UiElement {
	mut content := element('v_flex', 'no-results', '')
	content.prop('size', 'full')
	content.prop('items', 'center')
	content.prop('justify', 'center')
	content.prop('gap', '1')
	content.add(element('Label', 'title', 'No Results'))
	mut message := element('Label', 'description', 'No settings match "${window.search_text}"')
	message.prop('size', 'Small')
	message.prop('color', 'Muted')
	content.add(message)
	return content
}

// Rust: settings_ui.rs:3591
pub fn (window &SettingsWindow) render_current_page_items(mut cx Host) UiElement {
	mut content := element('v_flex', 'settings-ui-page', '')
	content.role = 'Group'
	content.label = 'Settings Content'
	content.prop('size', 'full')
	content.bind(UiBinding{ kind: .prepaint, event: .children_prepainted, owner: window.weak() }, mut cx)
	visible := window.visible_page_items()
	if visible.len == 0 && window.search_text != '' {
		content.add(window.render_no_results())
		return content
	}
	mut list := element('List', 'settings-list', '')
	list.prop('count', window.list_state.count.str())
	list.prop('size', 'full')
	list.prop('virtualized', 'true')
	list.bind(UiBinding{ kind: .measure_list, event: .measure, owner: window.weak() }, mut cx)
	// The host may request only a visible range through render_list_range.
	for child in window.render_list_range(0, window.list_state.count, mut cx) { list.add(child) }
	content.add(list)
	return content
}

pub fn (window &SettingsWindow) render_list_range(start int, end int, mut cx Host) []UiElement {
	mut result := []UiElement{}
	visible := window.visible_page_items()
	page_index := window.current_page_index()
	if page_index >= window.pages.len { return result }
	page := window.pages[page_index]
	mut last := -1
	for id in visible { if page.items[id].kind != .section_header { last = id } }
	for index in max(0, start) .. min(end, window.list_state.count) {
		if index == 0 {
			mut title := element('div', 'page-title', '')
			title.prop('padding_x', '8')
			if window.sub_page_stack.len == 0 {
				mut label := element('Label', 'root-title', page.title)
				label.prop('size', 'Large')
				label.prop('margin_top', '2')
				label.prop('margin_bottom', '3')
				title.add(label)
			}
			result << title
			continue
		}
		if index > visible.len {
			mut spacer := element('div', 'bottom-spacer', '')
			spacer.prop('height_px', window.bottom_spacer_height.str())
			result << spacer
			continue
		}
		actual := visible[index - 1]
		item := page.items[actual].clone()
		next_header := index < visible.len && page.items[visible[index]].kind == .section_header
		last_in_section := next_header || actual == last
		mut wrapper := element('v_flex', 'settings-page-item-' + actual.str(), '')
		wrapper.focus = window.content_handles[page_index][actual]
		wrapper.prop('width', '100%')
		wrapper.prop('min_width', '0')
		wrapper.add(render_page_item(window, &item, actual, !last_in_section, last_in_section, mut cx))
		result << wrapper
	}
	return result
}

pub fn (mut window SettingsWindow) measure_last_item(viewport Rect, last Rect, mut cx Host) {
	window.list_state.viewport = viewport
	count := window.list_state.count
	if count < 2 { return }
	index := count - 2
	if previous := window.list_state.item_bounds[index] {
		if previous.width != last.width || previous.height != last.height {
			window.list_state.remeasure_ranges << IndexRange{ start: index, end: index + 1 }
			cx.request(NativeRequest{ operation: .remeasure, object_id: window.id, index: index, end: index + 1 })
		}
	}
	spacer := max(f32(0), viewport.height - last.height)
	if spacer != window.bottom_spacer_height {
		window.bottom_spacer_height = spacer
		window.list_state.remeasure_ranges << IndexRange{ start: count - 1, end: count }
		cx.request(NativeRequest{ operation: .remeasure, object_id: window.id, index: count - 1, end: count })
	}
}

// Rust: settings_ui.rs:3724
pub fn (window &SettingsWindow) render_sub_page_items(items []settingspage.SettingsPageItem, scroll u64, mut cx Host) UiElement {
	mut content := element('v_flex', 'settings-ui-page', '')
	content.prop('size', 'full')
	content.prop('overflow_y', 'scroll')
	content.prop('scroll_handle', scroll.str())
	return window.render_sub_page_items_in(content, items, false, mut cx)
}

// Rust: settings_ui.rs:3742
pub fn (window &SettingsWindow) render_sub_page_items_section(items []settingspage.SettingsPageItem, inline_section bool, mut cx Host) UiElement {
	return window.render_sub_page_items_in(element('v_flex', 'settings-ui-sub-page-section', ''), items, inline_section, mut cx)
}

// Rust: settings_ui.rs:3756
pub fn (window &SettingsWindow) render_sub_page_items_in(content UiElement, items []settingspage.SettingsPageItem, inline_section bool, mut cx Host) UiElement {
	mut result := content.clone()
	if items.len == 0 && window.search_text != '' {
		result.add(window.render_no_results())
		return result
	}
	mut last := -1
	for i, item in items { if item.kind != .section_header { last = i } }
	if window.sub_page_stack.len == 0 {
		if page := window.current_page() {
			mut title := element('Label', 'root-title', page.title)
			title.prop('size', 'Large')
			title.prop('margin_top', '2')
			title.prop('margin_bottom', '3')
			result.add(title)
		}
	}
	for i, item in items {
		next_header := i + 1 < items.len && items[i + 1].kind == .section_header
		bottom := !inline_section && !next_header && i != last
		extra := !inline_section && (next_header || i == last)
		mut row := element('v_flex', 'settings-page-item-' + i.str(), '')
		row.prop('width', '100%')
		row.prop('min_width', '0')
		row.add(render_page_item(window, &item, i, bottom, extra, mut cx))
		result.add(row)
	}
	return result
}
