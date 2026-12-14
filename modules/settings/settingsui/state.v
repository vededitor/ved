// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.settings.settingspage

// Rust: settings_ui.rs:1785
pub fn new_settings_window(original_window ?u64, mut cx Host) SettingsWindow {
	$if !ownership ? {
		$compile_error('Build settingsui with V -ownership')
	}
	id := cx.local_object(.window)
	mut window := SettingsWindow{ id: id, original_window: original_window, current_file: SettingsUiFile{}, search_bar: cx.local_object(.editor), focus_handle: cx.local_object(.focus), navbar_focus_handle: new_non_focusable_handle(navbar_container_tab_index, false, mut cx), content_focus_handle: new_non_focusable_handle(content_container_tab_index, false, mut cx), files_focus_handle: cx.local_object(.focus), navbar_scroll_handle: cx.local_object(.scroll), llm_provider_add_focus_handle: cx.local_object(.focus), mcp_add_server_focus_handle: cx.local_object(.focus), external_agent_add_focus_handle: cx.local_object(.focus), observed_font_size: cx.font_size, observed_staff: cx.staff }
	if !cx.macos { window.title_bar = cx.local_object(.title_bar) }
	for object in [window.search_bar, window.focus_handle, window.navbar_focus_handle,
		window.content_focus_handle, window.files_focus_handle, window.navbar_scroll_handle,
		window.llm_provider_add_focus_handle, window.mcp_add_server_focus_handle,
		window.external_agent_add_focus_handle] {
		cx.attach(id, object)
		cx.drop_object(object)
	}
	if title := window.title_bar {
		cx.attach(id, u64(title))
		cx.drop_object(window.title_bar or { u64(0) })
	}
	cx.request(NativeRequest{ operation: .prefetch_fonts, owner: window.weak(), callback: 'font_prefetch_completed' })
	cx.request(NativeRequest{
		operation: .configure_object
		object_id: window.search_bar
		text:      'single_line'
		fields:    {
			'placeholder': 'Search settings…'
		}
	})
	cx.request(NativeRequest{ operation: .subscribe, owner: window.weak(), object_id: window.search_bar, callback: 'search_edited' })
	for callback in ['settings_store_changed', 'feature_flags_changed', 'skill_index_changed',
		'language_model_registry_changed', 'window_closed', 'project_created', 'workspace_created'] {
		cx.request(NativeRequest{ operation: .observe, owner: window.weak(), callback: callback })
	}
	for workspace_id in cx.workspace_order {
		workspace := cx.workspaces[workspace_id] or { continue }
		if !workspace.alive { continue }
		window.observe_project(workspace.project, mut cx)
		cx.request(NativeRequest{ operation: .observe, owner: window.weak(), object_id: workspace.id, callback: 'workspace_released' })
	}
	window.list_state.remeasure_all = true
	window.fetch_files(mut cx)
	window.build_ui(mut cx)
	window.build_search_index()
	cx.focus(window.search_bar)
	return window
}

pub fn (window &SettingsWindow) observe_project(id u64, mut cx Host) {
	cx.request(NativeRequest{ operation: .observe, owner: window.weak(), object_id: id, callback: 'project_released' })
	cx.request(NativeRequest{ operation: .subscribe, owner: window.weak(), object_id: id, callback: 'project_event' })
}

pub fn (mut window SettingsWindow) search_edited(text string, mut cx Host) {
	window.search_text = text
	if window.opening_link {
		window.opening_link = false
		return
	}
	window.update_matches(mut cx)
}

pub fn (mut window SettingsWindow) settings_store_changed(mut cx Host) {
	window.fetch_files(mut cx)
	if cx.font_size != window.observed_font_size {
		window.list_state.remeasure_all = true
		window.observed_font_size = cx.font_size
		cx.request(NativeRequest{ operation: .remeasure, object_id: window.id })
	}
	cx.notify(window.id)
}

pub fn (mut window SettingsWindow) feature_flags_changed(mut cx Host) {
	if window.observed_staff != cx.staff {
		window.observed_staff = cx.staff
		window.rebuild_pages(mut cx)
	}
}

pub fn (mut window SettingsWindow) skill_index_changed(mut cx Host) {
	if global := cx.global_skills {
		mut retained := []DeletedSkill{}
		for skill in window.hidden_deleted_skills {
			paths := if skill.project {
				(cx.project_skills[skill.tree_id] or { []string{} }).clone()
			} else {
				global.clone()
			}
			if skill.directory_path in paths { retained << skill.clone() }
		}
		window.hidden_deleted_skills = retained
	} else {
		window.hidden_deleted_skills.clear()
	}
	cx.notify(window.id)
}

pub fn window_closed(mut cx Host) {
	if cx.native_window_count != 1 { return }
	for id, _ in cx.windows {
		cx.request(NativeRequest{ operation: .remove_window, window_id: id })
		cx.telemetry('Settings Closed', {})
		return
	}
}

pub fn (mut window SettingsWindow) project_created(project_id u64, has_window bool, mut cx Host) {
	if !has_window { return }
	window.observe_project(project_id, mut cx)
	cx.request(NativeRequest{ operation: .defer, owner: window.weak(), window_id: window.id, callback: 'fetch_files' })
}

pub fn (mut window SettingsWindow) workspace_created(workspace_id u64, mut cx Host) {
	workspace := cx.workspaces[workspace_id] or { return }
	cx.request(NativeRequest{ operation: .defer, owner: window.weak(), window_id: window.id, object_id: workspace.project, callback: 'fetch_files_and_observe_release' })
}

pub fn (mut window SettingsWindow) complete_observer(callback string, object_id u64, mut cx Host) {
	match callback {
		'fetch_files', 'project_released', 'workspace_released' { window.fetch_files(mut cx) }
		'fetch_files_and_observe_release' {
			window.fetch_files(mut cx)
			cx.request(NativeRequest{ operation: .observe, owner: window.weak(), object_id: object_id, callback: 'project_released' })
		}
		'non_focusable_focus' { cx.step_focus(1) }
		else { cx.notify(window.id) }
	}
}

// Rust: settings_ui.rs:2061
pub fn (mut window SettingsWindow) clear_search(mut cx Host) {
	if window.search_text != '' {
		window.search_text = ''
		cx.request(NativeRequest{ operation: .set_editor_text, object_id: window.search_bar, text: '' })
	}
}

// Rust: settings_ui.rs:2069
pub fn (window &SettingsWindow) handle_project_event(event string, mut cx Host) {
	if event in ['WorktreeRemoved', 'WorktreeAdded'] {
		cx.request(NativeRequest{ operation: .defer, owner: window.weak(), window_id: window.id, callback: 'fetch_files' })
	}
}

// Rust: settings_ui.rs:2086
pub fn (mut window SettingsWindow) toggle_navbar_entry(index int) {
	if index < 0 || index >= window.navbar_entries.len || !window.navbar_entries[index].is_root {
		return
	}
	window.navbar_entries[index].expanded = !window.navbar_entries[index].expanded
	window.navbar_entry = index
	window.reset_list_state()
}

// Rust: settings_ui.rs:2098
pub fn (mut window SettingsWindow) toggle_and_focus_navbar_entry(index int, mut cx Host) {
	window.toggle_navbar_entry(index)
	if index >= 0 && index < window.navbar_entries.len {
		cx.focus(window.navbar_entries[index].focus)
	}
	cx.notify(window.id)
}

// Rust: settings_ui.rs:2109
pub fn (mut window SettingsWindow) toggle_navbar_entry_on_double_click(index int, clicks int, mut cx Host) bool {
	if index < 0 || index >= window.navbar_entries.len || !window.navbar_entries[index].is_root || clicks != 2 {
		return false
	}
	window.toggle_and_focus_navbar_entry(index, mut cx)
	return true
}

// Rust: settings_ui.rs:2127
pub fn (mut window SettingsWindow) build_navbar(mut cx Host) {
	for entry in window.navbar_entries { cx.detach(window.id, entry.focus) }
	window.navbar_entries.clear()
	for page_index, page in window.pages {
		focus := cx.local_object(.focus)
		cx.focus_parents[focus] = window.navbar_focus_handle
		cx.attach(window.id, focus)
		cx.drop_object(focus)
		window.navbar_entries << NavBarEntry{ title: page.title, is_root: true, page_index: page_index, focus: focus }
		for item_index, item in page.items {
			if item.kind != .section_header { continue }
			child_focus := cx.local_object(.focus)
			cx.focus_parents[child_focus] = window.navbar_focus_handle
			cx.attach(window.id, child_focus)
			cx.drop_object(child_focus)
			window.navbar_entries << NavBarEntry{ title: item.header, page_index: page_index, item_index: item_index, focus: child_focus }
		}
	}
}

// Rust: settings_ui.rs:2158
pub fn (mut window SettingsWindow) setup_navbar_focus_subscriptions(mut cx Host) {
	for id in window.navbar_focus_subscriptions {
		cx.request(NativeRequest{ operation: .unsubscribe, other_id: id })
	}
	window.navbar_focus_subscriptions.clear()
	for i, entry in window.navbar_entries {
		window.navbar_focus_subscriptions << cx.request(NativeRequest{ operation: .observe, owner: window.weak(), object_id: entry.focus, index: i, callback: 'nav_focus' })
	}
}

pub fn (mut window SettingsWindow) nav_focus(index int, mut cx Host) {
	if window.sub_page_stack.len == 0 {
		window.open_and_scroll_to_navbar_entry(index, none, false, mut cx)
	}
}

// Rust: settings_ui.rs:2525
pub fn (mut window SettingsWindow) build_content_handles(mut cx Host) {
	for row in window.content_handles {
		for focus in row { cx.detach(window.id, focus) }
	}
	window.content_handles.clear()
	for page in window.pages {
		mut handles := []u64{}
		for _ in page.items {
			focus := new_non_focusable_handle(0, false, mut cx)
			cx.focus_parents[focus] = window.content_focus_handle
			cx.attach(window.id, focus)
			cx.drop_object(focus)
			handles << focus
		}
		window.content_handles << handles
	}
}

// Rust: settings_ui.rs:2537
pub fn (mut window SettingsWindow) reset_list_state() {
	count := window.visible_page_items().len
	window.list_state.count = if count > 0 { count + 2 } else { 0 }
	window.list_state.logical_top = 0
	window.list_state.offset = 0
	window.list_state.item_bounds.clear()
}

pub fn (mut window SettingsWindow) clear_sub_pages(mut cx Host) {
	for mut page in window.sub_page_stack { page.drop(mut cx) }
	window.sub_page_stack.clear()
}

// Rust: settings_ui.rs:2548
pub fn (mut window SettingsWindow) build_ui(mut cx Host) {
	if window.pages.len == 0 {
		window.pages = settingspage.settings_data(&cx.page_context)
		window.build_navbar(mut cx)
		window.setup_navbar_focus_subscriptions(mut cx)
		window.build_content_handles(mut cx)
	}
	window.clear_sub_pages(mut cx)
	window.build_filter_table()
	window.reset_list_state()
	window.update_matches(mut cx)
	cx.notify(window.id)
}

// Rust: settings_ui.rs:2564
pub fn (mut window SettingsWindow) rebuild_pages(mut cx Host) {
	for entry in window.navbar_entries { cx.detach(window.id, entry.focus) }
	for row in window.content_handles {
		for focus in row { cx.detach(window.id, focus) }
	}
	window.pages.clear()
	window.navbar_entries.clear()
	for id in window.navbar_focus_subscriptions {
		cx.request(NativeRequest{ operation: .unsubscribe, other_id: id })
	}
	window.navbar_focus_subscriptions.clear()
	window.content_handles.clear()
	window.build_ui(mut cx)
	window.build_search_index()
}

fn file_focus(file SettingsUiFile, previous &[]FileEntry, parent u64, mut cx Host) u64 {
	for old in previous { if old.file == file { return old.focus } }
	handle := cx.local_object(.focus)
	cx.focus_parents[handle] = parent
	return handle
}

// Rust: settings_ui.rs:2574
pub fn (mut window SettingsWindow) fetch_files(mut cx Host) {
	window.worktree_root_dirs.clear()
	previous := window.files.clone()
	mut files := cx.settings.files.clone()
	if !files.any(it.kind == .user) { files << SettingsUiFile{} }
	mut ui_files := []FileEntry{}
	for file in files {
		ui := file_from_settings(file) or { continue }
		if ui.is_server() { continue }
		if tree_id := ui.worktree_id() {
			_, tree := project_for_tree(window.original_window, tree_id, &cx) or {
				cx.log_error('No directory name found for settings file at worktree ID: ${tree_id}')
				continue
			}
			window.worktree_root_dirs[tree_id] = tree.root_name
		}
		ui_files << FileEntry{ file: ui.clone(), focus: file_focus(ui, previous, window.files_focus_handle, mut cx) }
	}
	ui_files.reverse_in_place()
	if window.original_window != none {
		for id in all_projects(window.original_window, &cx) {
			project := cx.projects[id] or { continue }
			for tree in project.worktrees {
				if !tree.visible || tree.id in window.worktree_root_dirs { continue }
				root := tree.root_dir or { continue }
				name := root.trim_right('/\\').replace('\\', '/').all_after_last('/')
				if name == '' { continue }
				window.worktree_root_dirs[tree.id] = name
				file := SettingsUiFile{ kind: .project, tree_id: tree.id }
				ui_files << FileEntry{ file: file.clone(), focus: file_focus(file, previous, window.files_focus_handle, mut cx) }
			}
		}
	}
	for entry in ui_files {
		if !previous.any(it.focus == entry.focus) {
			cx.attach(window.id, entry.focus)
			cx.drop_object(entry.focus)
		}
	}
	for entry in previous {
		if !ui_files.any(it.focus == entry.focus) { cx.detach(window.id, entry.focus) }
	}
	window.files = ui_files
	if !window.files.any(it.file == window.current_file) { window.change_file(0, mut cx) }
}

// Rust: settings_ui.rs:2663
pub fn (mut window SettingsWindow) open_navbar_entry_page(index int, mut cx Host) {
	if index < 0 || index >= window.navbar_entries.len { return }
	window.last_copied_skill_directory_path = none
	if !window.is_nav_entry_visible(index) {
		visible := window.visible_navbar_entries()
		if visible.len > 0 && visible[0] != index {
			window.open_navbar_entry_page(visible[0], mut cx)
		}
	}
	different := window.current_page_index() != window.navbar_entries[index].page_index
	window.navbar_entry = index
	if different { window.reset_list_state() }
	window.clear_sub_pages(mut cx)
}

// Rust: settings_ui.rs:2746
pub fn (mut window SettingsWindow) change_file(index int, mut cx Host) {
	if index < 0 || index >= window.files.len {
		window.current_file = SettingsUiFile{}
		window.build_ui(mut cx)
		return
	}
	if window.files[index].file == window.current_file { return }
	window.current_file = window.files[index].file.clone()
	if window.current_file.kind == .project { cx.telemetry('Setting Project Clicked', {}) }
	window.build_ui(mut cx)
	if window.is_nav_entry_visible(window.navbar_entry) {
		window.open_and_scroll_to_navbar_entry(window.navbar_entry, none, true, mut cx)
	} else {
		window.open_first_nav_page(mut cx)
	}
}

// Rust: settings_ui.rs:2774
pub fn (mut window SettingsWindow) change_file_in_sub_page(index int, mut cx Host) {
	if index < 0 || index >= window.files.len || window.files[index].file == window.current_file {
		return
	}
	window.current_file = window.files[index].file.clone()
	if window.current_file.kind == .project { cx.telemetry('Setting Project Clicked', {}) }
	window.last_copied_skill_directory_path = none
	mut saved := window.sub_page_stack.clone()
	window.sub_page_stack.clear()
	window.build_ui(mut cx)
	mask := window.current_file.mask()
	mut allowed := saved.len > 0
	for page in saved {
		if !file_mask_contains(page.link.files, mask) {
			allowed = false
			break
		}
	}
	if allowed {
		if !window.is_nav_entry_visible(window.navbar_entry) {
			mut page_index := -1
			for i, page in window.pages {
				if page.items.any(it.kind == .subpage && it.subpage.title == saved[0].link.title) {
					page_index = i
					break
				}
			}
			for i, entry in window.navbar_entries {
				if entry.is_root && entry.page_index == page_index && window.is_nav_entry_visible(i) {
					window.open_navbar_entry_page(i, mut cx)
					break
				}
			}
		}
		if window.is_nav_entry_visible(window.navbar_entry) {
			window.sub_page_stack = saved
			cx.notify(window.id)
			return
		}
	}
	for mut page in saved { page.drop(mut cx) }
	if window.is_nav_entry_visible(window.navbar_entry) {
		window.open_and_scroll_to_navbar_entry(window.navbar_entry, none, true, mut cx)
	} else {
		window.open_first_nav_page(mut cx)
	}
}

// Rust: settings_ui.rs:2980
pub fn (window &SettingsWindow) display_name(file &SettingsUiFile, cx &Host) ?string {
	return match file.kind {
		.user { 'User' }
		.server { file.server_name.clone() }
		.project {
			name := window.worktree_root_dirs[file.tree_id] or { return none }
			if file.path == '' {
				name.clone()
			} else {
				name + cx.path_separator + file.path.replace('/', cx.path_separator)
			}
		}
		else { none }
	}
}

// Rust: settings_ui.rs:3323
pub fn (mut window SettingsWindow) open_and_scroll_to_navbar_entry(index int, strategy ?string, focus_content bool, mut cx Host) {
	if index < 0 || index >= window.navbar_entries.len { return }
	window.open_navbar_entry_page(index, mut cx)
	cx.notify(window.id)
	mut focus := ?u64(none)
	if window.navbar_entries[index].is_root || !window.is_nav_entry_visible(index) {
		if scroll := window.current_sub_page_scroll_handle() {
			cx.request(NativeRequest{ operation: .scroll_top, object_id: scroll })
		}
		if focus_content {
			visible := window.visible_page_items()
			if visible.len == 0 { return }
			focus = window.focus_handle_for_content_element(visible[0])
		} else if !window.is_nav_entry_visible(index) {
			window.focus_and_scroll_to_first_visible_nav_entry(mut cx)
		} else {
			focus = window.navbar_entries[index].focus
		}
	} else {
		item := window.navbar_entries[index].item_index or { return }
		window.scroll_to_content_item(item, mut cx)
		focus = if focus_content {
			window.focus_handle_for_content_element(item)
		} else {
			window.navbar_entries[index].focus
		}
	}
	if scroll_strategy := strategy {
		position := window.visible_navbar_entries().index(index)
		if position >= 0 {
			cx.request(NativeRequest{ operation: .scroll_top, object_id: window.navbar_scroll_handle, index: position + 1, text: scroll_strategy })
		}
	}
	cx.frames << ScheduledFrame{ window: window.weak(), focus: focus, remaining: 2 }
	cx.request(NativeRequest{ operation: .next_frame, owner: window.weak(), callback: 'advance_frame' })
	cx.notify(window.id)
}

pub fn advance_frames(mut cx Host) {
	frames := cx.frames.clone()
	cx.frames.clear()
	for frame in frames {
		if !cx.alive(frame.window) { continue }
		if focus := frame.focus { cx.focus(focus) }
		if frame.remaining > 1 {
			cx.frames << ScheduledFrame{ window: frame.window, remaining: frame.remaining - 1, direction: frame.direction }
			cx.request(NativeRequest{ operation: .next_frame, owner: frame.window, callback: 'advance_frame' })
		} else if frame.direction != 0 {
			cx.step_focus(frame.direction)
		}
		cx.notify(frame.window.id)
	}
}

// Rust: settings_ui.rs:3402
pub fn (mut window SettingsWindow) scroll_to_content_item(index int, mut cx Host) {
	position := max(0, window.visible_page_items().index(index))
	if position == 0 {
		if scroll := window.current_sub_page_scroll_handle() {
			cx.request(NativeRequest{ operation: .scroll_top, object_id: scroll })
		}
		window.list_state.logical_top = 0
		window.list_state.offset = 0
		cx.request(NativeRequest{ operation: .scroll_top, object_id: window.id })
		return
	}
	window.list_state.logical_top = position + 1
	window.list_state.offset = 0
	cx.request(NativeRequest{ operation: .scroll_top, object_id: window.id, index: position + 1 })
	cx.notify(window.id)
}

// Rust: settings_ui.rs:3427
pub fn (window &SettingsWindow) is_nav_entry_visible(index int) bool {
	return index in window.visible_navbar_entries()
}

// Rust: settings_ui.rs:3432
pub fn (window &SettingsWindow) focus_and_scroll_to_first_visible_nav_entry(mut cx Host) {
	visible := window.visible_navbar_entries()
	if visible.len > 0 { window.focus_and_scroll_to_nav_entry(visible[0], mut cx) }
}

// Rust: settings_ui.rs:3443
pub fn (window &SettingsWindow) focus_and_scroll_to_nav_entry(index int, mut cx Host) {
	position := window.visible_navbar_entries().index(index)
	if position < 0 { return }
	cx.request(NativeRequest{ operation: .scroll_top, object_id: window.navbar_scroll_handle, index: position })
	cx.focus(window.navbar_entries[index].focus)
	cx.notify(window.id)
}

// Rust: settings_ui.rs:3461
pub fn (window &SettingsWindow) current_sub_page_scroll_handle() ?u64 {
	if window.sub_page_stack.len == 0 { return none }
	return window.sub_page_stack.last().scroll_handle
}

// Rust: settings_ui.rs:4289
pub fn (window &SettingsWindow) current_page_index() int {
	if window.navbar_entries.len == 0 { return 0 }
	return window.navbar_entries[window.navbar_entry].page_index
}

// Rust: settings_ui.rs:4297
pub fn (window &SettingsWindow) current_page() ?settingspage.SettingsPage {
	index := window.current_page_index()
	if index >= window.pages.len { return none }
	return window.pages[index].clone()
}

// Rust: settings_ui.rs:4301
pub fn (window &SettingsWindow) is_navbar_entry_selected(index int) bool {
	return index == window.navbar_entry
}

// Rust: settings_ui.rs:4305
pub fn (mut window SettingsWindow) update_navbar_entry_from_scroll_position(cx &Host) {
	if window.navbar_entry >= window.navbar_entries.len || window.sub_page_stack.len > 0 { return }
	root := window.root_entry_containing(window.navbar_entry)
	if !window.navbar_entries[root].expanded && !window.has_query {
		window.navbar_entry = root
		return
	}
	top := max(0, window.list_state.logical_top - 1)
	mut section := ?int(none)
	page_index := window.current_page_index()
	for position, index in window.visible_page_items() {
		if window.pages[page_index].items[index].kind != .section_header { continue }
		mut near := position <= top
		if bounds := window.list_state.item_bounds[position + 1] {
			near = near || (bounds.intersects(window.list_state.viewport) && bounds.y <= window.list_state.viewport.y + cx.rem_size * 1.5)
		}
		if near { section = index }
	}
	window.navbar_entry = root
	if chosen := section {
		for i, entry in window.navbar_entries {
			if entry.page_index == page_index && entry.item_index == ?int(chosen) {
				window.navbar_entry = i
				break
			}
		}
	}
}

// Rust: settings_ui.rs:4352
pub fn (mut window SettingsWindow) push_sub_page(link settingspage.SubPageLink, section string, mut cx Host) {
	window.sandbox_host_validation_error = none
	window.sub_page_stack << new_sub_page(link, section, mut cx)
	window.retry_llm_provider_authentication(mut cx)
	cx.focus(window.content_focus_handle)
	cx.notify(window.id)
}

// Rust: settings_ui.rs:4367
pub fn (mut window SettingsWindow) push_dynamic_sub_page(title string, section string, path ?string, in_json bool, renderer string, mut cx Host) {
	window.regex_validation_error = none
	window.push_sub_page(settingspage.SubPageLink{ title: title, json_path: path, in_json: in_json, files: settingspage.user, renderer: renderer }, section, mut cx)
}

// Rust: settings_ui.rs:4398
pub fn (window &SettingsWindow) skill_creator_page() ?u64 {
	if page := window.skill_creator { return page.entity }
	return none
}

// Rust: settings_ui.rs:4404
pub fn (mut window SettingsWindow) open_skill_creator_sub_page(mode SkillOpenMode, mut cx Host) {
	active := window.sub_page_stack.len > 0 && window.sub_page_stack.last().link.page_type == .skill_creator
	if active {
		if page := window.skill_creator {
			cx.request(NativeRequest{ operation: .apply_skill_mode, object_id: page.entity, skill_mode: mode })
			return
		}
	}
	entity := cx.local_object(.skill_creator)
	subscription := cx.request(NativeRequest{ operation: .subscribe, owner: window.weak(), object_id: entity, callback: 'skill_creator_event' })
	window.skill_creator = SkillCreator{ entity: entity, subscription: subscription }
	cx.request(NativeRequest{ operation: .create_skill_creator, owner: window.weak(), object_id: entity, callback: 'skill_creator_created', flag: mode.kind != .url })
	window.push_sub_page(settingspage.SubPageLink{ title: 'Create Skill', page_type: .skill_creator, in_json: false, files: settingspage.user | settingspage.project, renderer: 'pages::render_skill_creator_page' }, 'Agent', mut cx)
	cx.request(NativeRequest{ operation: .apply_skill_mode, object_id: entity, skill_mode: mode })
}

pub fn (mut window SettingsWindow) skill_creator_created(entity u64, name_focus u64, focus_name bool, mut cx Host) {
	mut page := (window.skill_creator or { return }).clone()
	if page.entity != entity { return }
	page.name_focus = name_focus
	window.skill_creator = page
	if focus_name { cx.focus(name_focus) }
}

pub fn (mut window SettingsWindow) skill_creator_event(event string, mut cx Host) {
	if event in ['Dismissed', 'Saved'] && window.sub_page_stack.len > 0 && window.sub_page_stack.last().link.page_type == .skill_creator {
		window.pop_sub_page(mut cx)
	}
}

// Rust: settings_ui.rs:4466
pub fn (mut window SettingsWindow) navigate_to_skill_creator(mode SkillOpenMode, mut cx Host) {
	window.clear_sub_pages(mut cx)
	mut index := -1
	for i, page in window.pages {
		if page.items.any(it.kind == .subpage && it.subpage.json_path == ?string(agent_skills_settings_path)) {
			index = i
			break
		}
	}
	for i, entry in window.navbar_entries {
		if entry.page_index == index && entry.is_root {
			window.open_navbar_entry_page(i, mut cx)
			break
		}
	}
	window.navigate_to_sub_page(agent_skills_settings_path, mut cx)
	window.open_skill_creator_sub_page(mode, mut cx)
}

// Rust: settings_ui.rs:4494
pub fn (mut window SettingsWindow) navigate_to_sub_page(path string, mut cx Host) bool {
	for page in window.pages {
		mut section := 'Settings'
		for item in page.items {
			if item.kind == .section_header { section = item.header }
			if item.kind == .subpage && item.subpage.json_path == ?string(path) {
				link := item.subpage.clone()
				window.push_sub_page(link, section, mut cx)
				return true
			}
		}
	}
	return false
}

// Rust: settings_ui.rs:4523
pub fn (mut window SettingsWindow) navigate_to_setting(path string, mut cx Host) bool {
	window.clear_sub_pages(mut cx)
	for page_index, page in window.pages {
		for item_index, item in page.items {
			value := match item.kind {
				.setting { item.setting.field.json_path }
				.dynamic { item.dynamic.discriminant.field.json_path }
				else { none }
			}
			if value == ?string(path) {
				for nav_index, entry in window.navbar_entries {
					if entry.page_index == page_index && entry.is_root {
						window.open_and_scroll_to_navbar_entry(nav_index, none, false, mut cx)
						window.scroll_to_content_item(item_index, mut cx)
						return true
					}
				}
			}
		}
	}
	return false
}

// Rust: settings_ui.rs:4565
pub fn (mut window SettingsWindow) pop_sub_page(mut cx Host) {
	window.regex_validation_error = none
	window.sandbox_host_validation_error = none
	if window.sub_page_stack.len > 0 {
		mut popped := window.sub_page_stack.pop()
		popped.drop(mut cx)
		if popped.link.page_type == .skill_creator {
			if page := window.skill_creator {
				cx.request(NativeRequest{ operation: .unsubscribe, other_id: page.subscription })
				cx.drop_object(page.entity)
			}
			window.skill_creator = none
		}
	}
	window.retry_llm_provider_authentication(mut cx)
	cx.focus(window.content_focus_handle)
	cx.notify(window.id)
}

// Rust: settings_ui.rs:4578
pub fn (window &SettingsWindow) retry_llm_provider_authentication(mut cx Host) {
	if window.sub_page_stack.len > 0 {
		link := window.sub_page_stack.last().link
		if link.json_path == ?string('llm_providers') && link.title == 'LLM Providers' && !cx.disable_ai {
			cx.request(NativeRequest{ operation: .retry_authentication })
		}
	}
}

// Rust: settings_ui.rs:4589
pub fn (window &SettingsWindow) active_project(cx &Host) ?u64 {
	original := window.original_window or { return none }
	multi := cx.multi_workspaces[original] or { return none }
	if !multi.readable { return none }
	workspace := cx.workspaces[multi.active_workspace] or { return none }
	return workspace.project
}

// Rust: settings_ui.rs:4595
pub fn (window &SettingsWindow) focus_file_at_index(index int, mut cx Host) {
	if index >= 0 && index < window.files.len { cx.focus(window.files[index].focus) }
}

// Rust: settings_ui.rs:4601
pub fn (window &SettingsWindow) focused_file_index(cx &Host) int {
	if cx.contains_focus(window.files_focus_handle) {
		for i, entry in window.files { if entry.focus == cx.focused { return i } }
	}
	for i, entry in window.files { if entry.file == window.current_file { return i } }
	return 0
}

// Rust: settings_ui.rs:4620
pub fn (window &SettingsWindow) focus_handle_for_content_element(index int) u64 {
	return window.content_handles[window.current_page_index()][index]
}

// Rust: settings_ui.rs:4629
pub fn (window &SettingsWindow) focused_nav_entry(cx &Host) ?int {
	if !cx.contains_focus(window.navbar_focus_handle) { return none }
	for i, entry in window.navbar_entries { if entry.focus == cx.focused { return i } }
	return none
}

// Rust: settings_ui.rs:4645
pub fn (window &SettingsWindow) root_entry_containing(index int) int {
	mut root := index
	for root >= 0 {
		if window.navbar_entries[root].is_root { return root }
		root--
	}
	panic('No root entry found')
}
