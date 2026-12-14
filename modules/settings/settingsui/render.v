// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.settings.settingspage

fn file_button(window &SettingsWindow, index int, scope bool, mut cx Host) UiElement {
	entry := window.files[index]
	mut control := element('Button', 'file-' + index.str(), window.display_name(&entry.file, &cx) or { entry.file.setting_type() })
	control.selected = entry.file == window.current_file
	control.focus = entry.focus
	control.prop('selected_style', 'Tinted(Accent)')
	control.bind(UiBinding{ kind: if scope { .change_scope } else { .change_file }, owner: window.weak(), index: index, focus: entry.focus }, mut cx)
	return control
}

// Rust: settings_ui.rs:2842
pub fn (window &SettingsWindow) render_files_header(mut cx Host) UiElement {
	mut header := element('h_flex', 'settings-ui-files-header', '')
	header.role = 'Group'
	header.label = 'Settings File'
	header.focus = window.files_focus_handle
	header.tab_index = header_group_tab_index
	header.prop('tab_group', 'true')
	header.prop('width', '100%')
	header.prop('gap', '1')
	header.prop('justify', 'between')
	mut files := element('h_flex', 'files', '')
	files.prop('gap', '1')
	mut selected := 1
	for i, entry in window.files {
		if i >= 1 && entry.file == window.current_file {
			selected = i
			break
		}
	}
	if window.files.len > 0 { files.add(file_button(window, 0, false, mut cx)) }
	if window.files.len > 1 { files.add(file_button(window, selected, false, mut cx)) }
	if window.files.len > 2 {
		mut menu := element('DropdownMenu', 'more-files', '+${window.files.len - 2}')
		menu.prop('style', 'Subtle')
		menu.prop('tooltip', 'View Other Projects')
		menu.prop('trigger_icon', 'ChevronDown')
		menu.prop('anchor', 'BottomLeft')
		menu.prop('offset_y', '2')
		for i in 2 .. window.files.len {
			index := if i == selected { 1 } else { i }
			mut item := file_button(window, index, false, mut cx)
			for mut binding in item.callbacks {
				if lease := cx.retain(window.id) {
					binding.leases << lease
					cx.bindings[binding.id] = binding.clone()
				}
			}
			menu.add(item)
		}
		files.add(menu)
	}
	header.add(files)
	mut edit := action_button(window, 'edit-in-json-' + selected.str(), 'Edit in settings.json', .open_current_file, mut cx)
	edit.prop('tooltip_action', 'OpenCurrentFile')
	header.add(edit)
	return header
}

// Rust: settings_ui.rs:3003
pub fn (window &SettingsWindow) render_search(mut cx Host) UiElement {
	mut search := element('h_flex', 'settings-ui-search', '')
	search.role = 'SearchInput'
	search.label = 'Search Settings'
	search.value = settingspage.sv_text(window.search_text)
	search.focus = window.search_bar
	search.prop('synthetic_children', 'native editor text runs')
	search.prop('padding_y', '1')
	search.prop('padding_left', '1.5')
	search.prop('padding_right', '0.5')
	search.prop('height', '7')
	search.prop('margin_bottom', '3')
	search.prop('gap', '1.5')
	search.prop('rounded', 'sm')
	search.prop('background', 'editor_background')
	search.prop('border', '1')
	search.add(element('Icon', 'search-icon', 'MagnifyingGlass'))
	mut editor := element('Editor', 'search-editor', '')
	editor.focus = window.search_bar
	search.add(editor)
	if window.search_text != '' {
		mut clear := action_button(window, 'clear-btn', '', .clear_search, mut cx)
		clear.kind = 'IconButton'
		clear.prop('icon', 'Close')
		clear.prop('color', 'Muted')
		clear.prop('size', 'Small')
		clear.prop('tooltip', 'Clear')
		search.add(clear)
	}
	return search
}

// Rust: settings_ui.rs:3067
pub fn (window &SettingsWindow) render_nav(mut cx Host) UiElement {
	mut nav := element('v_flex', 'settings-nav', '')
	nav.prop('key_context', if cx.focused == window.search_bar {
		'NavigationMenu menu search'
	} else {
		'NavigationMenu menu'
	})
	nav.prop('width_px', sidebar_width.str())
	nav.prop('height', '100%')
	nav.prop('padding', '2.5')
	if cx.macos { nav.prop('padding_top', '10') }
	nav.prop('flex', 'none')
	nav.prop('border_right', '1')
	nav.prop('background', 'panel_background')
	nav.prop('actions', 'CollapseNavEntry ExpandNavEntry FocusPreviousRootNavEntry FocusNextRootNavEntry FocusFirstNavEntry FocusLastNavEntry FocusNextNavEntry FocusPreviousNavEntry')
	nav.add(window.render_search(mut cx))
	mut tree := element('v_flex', 'settings-ui-nav', '')
	tree.role = 'Tree'
	tree.label = 'Settings Navigation'
	tree.focus = window.navbar_focus_handle
	tree.tab_index = navbar_group_tab_index
	tree.prop('tab_group', 'true')
	tree.prop('flex', '1')
	tree.prop('overflow', 'hidden')
	tree.prop('scrollbar', 'vertical')
	tree.prop('scroll_handle', window.navbar_scroll_handle.str())
	mut list := element('UniformList', 'settings-ui-nav-bar', '')
	list.prop('count', (window.visible_navbar_entries().len + 1).str())
	list.prop('size', 'full')
	for child in window.render_nav_range(0, window.visible_navbar_entries().len + 1, mut cx) {
		list.add(child)
	}
	tree.add(list)
	nav.add(tree)
	focused := cx.contains_focus(window.navbar_focus_handle) || window.visible_navbar_entries().any(window.navbar_entries[it].focus == cx.focused)
	mut hint := element('KeybindingHint', 'focus-nav-hint', if focused {
		'Focus Content'
	} else {
		'Focus Navbar'
	})
	hint.prop('action', 'ToggleFocusNav')
	hint.prop('height', '8')
	hint.prop('padding', '2')
	hint.prop('padding_bottom', '0.5')
	hint.prop('border_top', '1')
	hint.prop('background', 'surface_background@0.5')
	nav.add(hint)
	return nav
}

pub fn (window &SettingsWindow) render_nav_range(start int, end int, mut cx Host) []UiElement {
	visible := window.visible_navbar_entries()
	lo := max(0, start - 1)
	hi := min(visible.len, lo + max(0, end - start))
	mut items := []UiElement{}
	for logical in lo .. hi {
		index := visible[logical]
		entry := window.navbar_entries[index]
		mut item := element('TreeViewItem', 'settings-ui-navbar-entry-' + index.str(), entry.title)
		item.focus = entry.focus
		item.selected = window.is_navbar_entry_selected(index)
		item.prop('root', entry.is_root.str())
		if entry.is_root {
			item.prop('expanded', (entry.expanded || window.has_query).str())
			item.bind(UiBinding{ kind: .nav_toggle, owner: window.weak(), index: index }, mut cx)
		}
		item.bind(UiBinding{ kind: .nav_click, owner: window.weak(), index: index }, mut cx)
		item.bind(UiBinding{ kind: .nav_focus, event: .focus, owner: window.weak(), index: index }, mut cx)
		items << item
	}
	return items
}

// Rust: settings_ui.rs:3475
pub fn (window &SettingsWindow) render_sub_page_breadcrumbs(mut cx Host) UiElement {
	scope := window.display_name(&window.current_file, &cx) or { window.current_file.setting_type() }
	mut mask := settingspage.user | settingspage.project | settingspage.server
	for page in window.sub_page_stack { mask &= page.link.files }
	mut allowed := []int{}
	for i, entry in window.files { if file_mask_contains(mask, entry.file.mask()) { allowed << i } }
	mut breadcrumbs := element('h_flex', 'sub-page-breadcrumbs', '')
	breadcrumbs.prop('gap', '1')
	breadcrumbs.prop('min_width', '0')
	breadcrumbs.prop('overflow_x', 'hidden')
	if allowed.len > 1 {
		mut picker := element('DropdownMenu', 'sub-page-scope-picker', scope)
		picker.prop('style', 'Subtle')
		picker.prop('tooltip', 'Change Scope')
		picker.prop('anchor', 'BottomLeft')
		picker.prop('offset_y', '2')
		picker.add(element('MenuHeader', 'scope-header', 'Scope'))
		for index in allowed {
			mut item := file_button(window, index, true, mut cx)
			item.prop('icon_position', 'End')
			for mut binding in item.callbacks {
				if lease := cx.retain(window.id) {
					binding.leases << lease
					cx.bindings[binding.id] = binding.clone()
				}
			}
			picker.add(item)
		}
		breadcrumbs.add(picker)
	} else {
		mut label := element('Label', 'scope', scope)
		label.prop('color', 'Muted')
		breadcrumbs.add(label)
	}
	current_page := window.current_page() or { settingspage.SettingsPage{} }
	mut parts := [current_page.title.clone()]
	for i, page in window.sub_page_stack {
		if i == 0 { parts << page.section_header }
		parts << page.link.title
	}
	for i, part in parts {
		breadcrumbs.add(element('Label', 'separator-' + i.str(), '/'))
		mut label := element('Label', 'crumb-' + i.str(), part)
		label.prop('color', 'Muted')
		breadcrumbs.add(label)
	}
	return breadcrumbs
}

// Rust: settings_ui.rs:3919
pub fn (mut window SettingsWindow) banner(label string, error string, mut cx Host) UiElement {
	if !window.shown_errors[error] {
		window.shown_errors[error] = true
		cx.telemetry('Settings Error Shown', {
			'label': label
			'error': error
		})
	}
	mut banner := element('Banner', 'settings-warning', '')
	banner.prop('severity', 'Warning')
	mut body := element('v_flex', 'warning-body', '')
	body.prop('margin_y', '0.5')
	body.prop('gap', '0.5')
	body.add(element('Label', 'label', label))
	mut detail := element('Label', 'error', error)
	detail.prop('size', 'Small')
	detail.prop('color', 'Muted')
	body.add(detail)
	banner.add(body)
	mut action := action_button(window, 'fix-in-json', 'Fix in settings.json', .open_current_file, mut cx)
	action.prop('style', 'Tinted(Warning)')
	banner.add(action)
	return banner
}

// Rust: settings_ui.rs:3823
pub fn (mut window SettingsWindow) render_page(mut cx Host) UiElement {
	mut header := UiElement{}
	mut content := UiElement{}
	if window.sub_page_stack.len > 0 {
		sub := window.sub_page_stack.last().clone()
		mut h := element('h_flex', 'sub-page-header', '')
		h.prop('width', '100%')
		h.prop('min_width', '0')
		h.prop('justify', 'between')
		mut navigation := element('h_flex', 'sub-page-navigation', '')
		navigation.prop('min_width', '0')
		navigation.prop('margin_left', '-1.5')
		navigation.prop('gap', '1')
		mut back := action_button(window, 'back-btn', '', .pop_subpage, mut cx)
		back.kind = 'IconButton'
		back.prop('icon', 'ArrowLeft')
		back.prop('shape', 'Square')
		back.prop('size', 'Small')
		navigation.add(back)
		navigation.add(window.render_sub_page_breadcrumbs(mut cx))
		h.add(navigation)
		mut actions := element('div', 'sub-page-actions', '')
		actions.prop('flex_shrink', '0')
		if sub.link.in_json {
			actions.add(action_button(window, 'open-in-settings-file', 'Edit in settings.json', .open_current_file, mut cx))
		}
		if sub.link.json_path == ?string(agent_skills_settings_path) {
			actions.add(action_button(window, 'open-skill-creator', 'Create Skill', .create_skill, mut cx))
		}
		external := if sub.link.json_path == ?string('llm_providers') && sub.link.title == 'LLM Providers' {
			'pages::render_add_llm_provider_popover'
		} else if sub.link.json_path == ?string('agent_servers') {
			'pages::render_add_agent_popover'
		} else if sub.link.json_path == ?string('context_servers') {
			'pages::render_add_server_popover'
		} else {
			''
		}
		if external != '' {
			cx.request(NativeRequest{ operation: .render_external, owner: window.weak(), text: external })
			mut slot := element('native_view', 'sub-page-add', '')
			slot.prop('renderer', external)
			actions.add(slot)
		}
		h.add(actions)
		header = h
		if build := sub.link.items_fn {
			items := build(&cx.page_context)
			content = window.render_sub_page_items(items, sub.scroll_handle, mut cx)
		} else {
			content = element('native_view', 'sub-page-content', '')
			content.prop('renderer', sub.link.renderer)
			content.prop('scroll_handle', sub.scroll_handle.str())
			cx.request(NativeRequest{ operation: .render_external, owner: window.weak(), object_id: sub.scroll_handle, text: sub.link.renderer })
		}
	} else {
		header = window.render_files_header(mut cx)
		content = window.render_current_page_items(mut cx)
	}
	mut warnings := element('v_flex', 'settings-warnings', '')
	warnings.prop('gap', '2')
	if error := cx.settings.errors[window.current_file.key()] {
		if parse := error.parse_error {
			warnings.add(window.banner('Failed to load your settings. Some values may be incorrect and changes may be lost.', parse, mut cx))
		}
		if error.migration == .succeeded {
			warnings.add(window.banner('Your settings are out of date, and need to be updated.', if window.current_file.kind == .user {
				'They can be automatically migrated to the latest version.'
			} else {
				'They must be manually migrated to the latest version.'
			}, mut cx))
		} else if error.migration == .failed && error.parse_error == none {
			warnings.add(window.banner('Your settings file is out of date, automatic migration failed', error.migration_error, mut cx))
		}
	}
	if window.current_file.kind == .project {
		if project, _ := project_for_tree(window.original_window, window.current_file.tree_id, &cx) {
			if project.restricted {
				mut restricted := element('Banner', 'restricted-mode', '')
				restricted.prop('severity', 'Warning')
				restricted.add(element('Label', 'title', 'Restricted Mode'))
				mut detail := element('Label', 'detail', 'This project is in restricted mode. Some project settings may not apply.')
				detail.prop('size', 'Small')
				detail.prop('color', 'Muted')
				restricted.add(detail)
				mut manage := action_button(window, 'manage-trust', 'Manage Trust', .manage_trust, mut cx)
				manage.prop('style', 'Tinted(Warning)')
				restricted.add(manage)
				warnings.add(restricted)
			}
		}
	}
	mut page := element('v_flex', 'settings-ui-page', '')
	page.focus = window.content_focus_handle
	page.prop('actions', 'SelectNext SelectPrevious')
	page.prop('padding_top', '6')
	page.prop('gap', '4')
	page.prop('flex', '1')
	page.prop('min_width', '0')
	page.prop('background', 'editor_background')
	mut top := element('v_flex', 'page-header', '')
	top.prop('padding_x', '8')
	top.prop('gap', '2')
	top.add(header)
	top.add(warnings)
	page.add(top)
	mut body := element('div', 'page-content', '')
	body.tab_index = content_group_tab_index
	body.prop('tab_group', 'true')
	body.prop('flex', '1')
	body.prop('min_height', '0')
	body.prop('size', 'full')
	body.add(content)
	page.add(body)
	page.prop('scrollbar', 'vertical')
	if sub := window.current_sub_page_scroll_handle() {
		page.prop('scroll_handle', sub.str())
		page.prop('scrollbar_id', window.sub_page_stack.last().link.title + ':42')
	} else {
		page.prop('scroll_handle', 'list_state')
	}
	return page
}

// Rust: settings_ui.rs:4657
pub fn (mut window SettingsWindow) render(mut cx Host) UiElement {
	mut root := element('client_side_decorations', 'settings-root', '')
	root.prop('size', 'full')
	root.prop('color', 'text')
	if title := window.title_bar {
		mut title_bar := element('PlatformTitleBar', 'settings-title-bar', '')
		title_bar.prop('entity', title.str())
		root.add(title_bar)
	}
	mut body := element('div', 'settings-window', '')
	body.focus = window.focus_handle
	body.prop('key_context', 'SettingsWindow')
	body.prop('actions', 'OpenCurrentFile Minimize FocusSearch ToggleFocusNav FocusFile FocusNextFile FocusPreviousFile SelectNext SelectPrevious')
	body.prop('display', 'flex')
	body.prop('direction', 'row')
	body.prop('flex', '1')
	body.prop('min_height', '0')
	body.prop('font', 'native setup_ui_font')
	body.prop('background', 'background')
	body.prop('color', 'text')
	if !cx.macos { body.prop('border_top', '1') }
	body.add(window.render_nav(mut cx))
	body.add(window.render_page(mut cx))
	root.add(body)
	return root
}
