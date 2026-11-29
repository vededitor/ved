// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

pub fn (pane &Pane) tab_icon_element(item &Item, active bool) ?Element {
	icon_name := item.tab_icon or { return none }
	icon := Element{
		kind:       'icon'
		attributes: {
			'name':  icon_name.clone()
			'size':  'small'
			'color': 'muted'
		}
	}
	path := item.project_path or { return icon }
	diagnostic := pane.diagnostics[path_key(path)] or { return icon }
	return Element{
		kind:     'decorated_icon'
		children: [icon.clone(), Element{
			kind:       'icon_decoration'
			attributes: {
				'kind':     if diagnostic == .error { 'x' } else { 'triangle' }
				'color':    if diagnostic == .error { 'error' } else { 'warning' }
				'knockout': if active {
					'theme.tab_active_background'
				} else {
					'theme.tab_bar_background'
				}
			}
			styles:     {
				'x': '-2px'
				'y': '-2px'
			}
		}]
	}
}

pub fn render_item_indicator(item &Item) ?Element {
	color := if item.conflict {
		'warning'
	} else if item.dirty {
		'accent'
	} else {
		return none
	}
	return Element{
		kind:       'indicator'
		attributes: {
			'shape': 'dot'
			'color': color
		}
	}
}

fn item_tab_text(item &Item, detail int) string {
	if item.tab_texts.len == 0 { return '' }
	return item.tab_texts[int_min(detail, item.tab_texts.len - 1)].clone()
}

pub fn tab_details(items []Item) []int {
	// The sibling disambiguation helper reaches a fixed point for identical
	// labels; these text observations must include every change of detail.
	mut details := []int{len: items.len}
	mut current := items.map(item_tab_text(it, 0))
	for {
		mut descriptions := map[string][]int{}
		for index, item in items {
			if details[index] > 0 {
				text := item_tab_text(item, details[index])
				if text == current[index] { continue }
				current[index] = text.clone()
			}
			descriptions[current[index]] << index
		}
		mut collisions := false
		for _, indices in descriptions {
			if indices.len > 1 {
				collisions = true
				for index in indices { details[index]++ }
			}
		}
		if !collisions { break }
	}
	return details
}

fn read_only_toggle(index int, toggleable bool) Element {
	mut button := icon_button('toggle_read_only', 'FileLock', UiBinding{ event: 'click', callback: .toggle_read_only, index: index }, Tooltip{
		text: if toggleable {
			'Unlock Tab'
		} else {
			'Locked Tab'
		}
		meta: if toggleable { 'This will make this tab editable' } else { 'This tab is read-only' }
	})
	button.attributes['size'] = 'none'
	button.attributes['shape'] = 'square'
	button.attributes['icon_color'] = 'muted'
	button.attributes['disabled'] = (!toggleable).str()
	return button
}

pub fn (pane &Pane) render_tab(index int, item &Item, detail int, focus &StrongHandle, window &Window, cx &Context) Element {
	active := index == pane.active_index
	preview := pane.preview_id == ?u64(item.id)
	pinned := pane.is_tab_pinned(index)
	label := Element{ kind: 'item_tab_content', item: item.clone(), content_params: ContentParams{ detail: detail, selected: active, preview: preview, deemphasized: !pane.has_focus(window) } }
	icon := pane.tab_icon_element(item, active)
	has_file_icon := icon != none
	mut tab := Element{
		kind:        'tab'
		id:          index.str()
		attributes:  {
			'position':   if index == 0 {
				'first'
			} else if index == pane.item_list.len - 1 {
				'last'
			} else if index < pane.active_index {
				'middle:less'
			} else if index > pane.active_index {
				'middle:greater'
			} else {
				'middle:equal'
			}
			'close_side': if cx.settings.close_position == .left { 'start' } else { 'end' }
			'selected':   active.str()
		}
		bindings:    [
			UiBinding{ event: 'click', callback: .tab_click, index: index, item_id: item.id, item: item.clone() },
			UiBinding{ event: 'aux_click', callback: .tab_aux_click, item_id: item.id, is_pinned: pinned },
			UiBinding{ event: 'drop:DraggedTab', callback: .drop_tab, index: index, clear_split: true },
			UiBinding{ event: 'drop:DraggedSelection', callback: .drop_selection, optional_target: index, clear_split: true },
			UiBinding{ event: 'drop:ExternalPaths', callback: .drop_paths, clear_split: true },
		]
		dragged_tab: DraggedTab{ pane: pane.handle.clone(), item: item.clone(), ix: index, detail: detail, is_active: active }
		drag_rules:  [
			DragRule{
				payload_kind: 'DraggedTab'
				tab_index:    index
				styles:       {
					'background':   'theme.drop_target_background'
					'border_color': 'theme.drop_target_border'
				}
			},
			DragRule{
				payload_kind: 'DraggedSelection'
				styles:       {
					'background': 'theme.drop_target_background'
				}
			},
		]
		can_drop:    pane.can_drop_predicate
	}
	if indicator := render_item_indicator(item) { tab.start_children << indicator.clone() }
	if pinned || cx.settings.show_close_button != .hidden {
		name := if pinned { 'Unpin Tab' } else { 'Close Tab' }
		action := Action{ name: if pinned { 'pane::TogglePinTab' } else { 'pane::CloseActiveItem' } }
		tooltip := if active {
			Tooltip{ text: name, action: action.clone(), fallback_focus: focus.clone(), use_current_focus: true }
		} else {
			Tooltip{ text: name }
		}
		mut button := icon_button(if pinned { 'unpin tab' } else { 'close tab' }, if pinned {
			'Pin'
		} else {
			'Close'
		}, UiBinding{ event: 'click', callback: if pinned { .unpin_item } else { .close_item }, item_id: item.id, index: index }, tooltip)
		button.attributes['shape'] = 'square'
		button.attributes['icon_color'] = 'muted'
		button.attributes['size'] = 'none'
		if !pinned && cx.settings.show_close_button == .hover {
			button.attributes['visible_on_hover'] = ''
		}
		tab.end_children << button
	}
	mut content := Element{
		kind:   'h_flex'
		id:     'pane-tab-content:${index}'
		styles: {
			'gap': '1'
		}
	}
	if image := icon {
		content.children << image.clone()
	} else if item.read_only_toggle_buffer && item.capability != .read_write {
		content.children << read_only_toggle(index, item.capability == .read)
	}
	content.children << label.clone()
	if text := item.tab_tooltip {
		content.tooltip = Tooltip{
			text: text.clone()
			meta: if item.capability == .read_write {
				''
			} else {
				'Read-Only Tab'
			}
		}
	} else if custom := item.custom_tooltip {
		content.tooltip = Tooltip{ custom: custom.clone() }
	}
	if item.read_only_toggle_buffer && item.capability == .read && has_file_icon {
		content.children << read_only_toggle(index, true)
	}
	tab.children << content
	mut single_entry := ?u64(none)
	if item.buffer_kind == .singleton && item.project_entry_ids.len > 0 {
		single_entry = item.project_entry_ids[0]
	}
	return Element{
		kind:         'right_click_menu'
		id:           index.str()
		children:     [tab.clone()]
		context_menu: TabMenuSpec{ pane: WeakHandle{ id: pane.id }, item: item.clone(), index: index, item_id: item.id, total_items: pane.item_list.len, has_multibuffers: pane.multibuffer_item_ids().len > 0, has_left: index > 0, has_right: index < pane.item_list.len - 1, has_clean: pane.clean_item_ids().len > 0, is_pinned: pinned, single_entry: single_entry, can_toggle_read_only: item.read_only_toggle_buffer, capability: item.capability, menu_context: item.focus.clone() }
	}
}

fn menu_binding(op MenuOperation, spec &TabMenuSpec) UiBinding {
	return UiBinding{ callback: .menu_operation, op: op, item_id: spec.item_id, index: spec.index }
}

fn add_pin_menu(mut menu Menu, spec &TabMenuSpec) {
	menu.separator()
	menu.entry(if spec.is_pinned { 'Unpin Tab' } else { 'Pin Tab' }, Action{ name: 'pane::TogglePinTab' }, menu_binding(if spec.is_pinned {
		.unpin
	} else {
		.pin
	}, spec), false)
}

pub fn build_tab_menu(spec &TabMenuSpec, cx &Context) Menu {
	mut menu := Menu{ context: spec.menu_context.clone() }
	// Extra item actions are evaluated when the menu is opened, not at render.
	item := cx.upgrade_item(WeakHandle{ id: spec.item.id }) or { spec.item.clone() }
	if pane := cx.pane(spec.pane.id) {
		menu.entry('Close', Action{ name: 'pane::CloseActiveItem', close_pinned: true }, menu_binding(.close, spec), false)
		menu.entry('Close Others', Action{ name: 'pane::CloseOtherItems' }, menu_binding(.close_others, spec), spec.total_items == 1)
		if spec.has_multibuffers {
			menu.entry('Close Multibuffers', Action{ name: 'pane::CloseMultibufferItems' }, menu_binding(.close_multibuffers, spec), false)
		}
		menu.separator()
		menu.entry('Close Left', Action{ name: 'pane::CloseItemsToTheLeft' }, menu_binding(.close_left, spec), !spec.has_left)
		menu.entry('Close Right', Action{ name: 'pane::CloseItemsToTheRight' }, menu_binding(.close_right, spec), !spec.has_right)
		menu.separator()
		menu.entry('Close Clean', Action{ name: 'pane::CloseCleanItems' }, menu_binding(.close_clean, spec), !spec.has_clean)
		menu.entry('Close All', Action{ name: 'pane::CloseAllItems' }, menu_binding(.close_all, spec), false)
		if spec.can_toggle_read_only && spec.capability != .read_only {
			menu.separator()
			menu.entry(if spec.capability == .read_write {
				'Make Tab Read-Only'
			} else {
				'Make Tab Editable'
			}, none, menu_binding(.toggle_read_only, spec), false)
		}
		if entry := spec.single_entry {
			mut path_option := ?ProjectPath(none)
			if entry_item := pane.item_for_entry(entry) { path_option = entry_item.project_path }
			has_path := path_option != none
			path := path_option or { ProjectPath{} }
			project_option := cx.project(pane.project.id)
			has_project := project_option != none
			project := project_option or { Project{} }
			mut tree_option := ?Worktree(none)
			if has_path && has_project { tree_option = project.worktree(path.worktree_id) }
			has_tree := tree_option != none
			tree := tree_option or { Worktree{} }
			has_relative := has_path && has_tree && tree.root_is_dir
			absolute_option := pane.entry_abs_path(entry, cx)
			has_absolute := absolute_option != none
			absolute := absolute_option or { '' }
			parent := if has_absolute { parent_path(absolute.clone()) } else { none }
			has_git := has_project && has_path && path in project.git_paths
			local := has_project && (project.is_local || project.is_via_wsl_with_host_interop)
			remote := has_project && project.is_remote
			visible := has_relative && tree.visible
			menu.separator()
			if has_absolute {
				p := absolute.clone()
				menu.entry('Copy Path', Action{ name: 'workspace::CopyPath' }, UiBinding{ callback: .menu_operation, op: .copy_path, text: p.clone() }, false)
			}
			if has_relative {
				p := path.path.clone()
				menu.entry('Copy Relative Path', Action{ name: 'workspace::CopyRelativePath' }, UiBinding{ callback: .menu_operation, op: .copy_relative_path, text: p.clone() }, false)
			}
			if has_git {
				menu.separator()
				if has_path {
					p := path.clone()
					menu.entry('Open File Permalink', Action{ name: 'git::OpenFilePermalink' }, UiBinding{ callback: .menu_operation, op: .open_permalink, path: p.clone() }, false)
					menu.entry('Copy File Permalink', Action{ name: 'git::CopyFilePermalink' }, UiBinding{ callback: .menu_operation, op: .copy_permalink, path: p.clone() }, false)
				}
			}
			if local {
				if has_absolute {
					p := absolute.clone()
					menu.separator()
					menu.entry(file_manager_label(remote, cx.platform), Action{ name: 'editor::RevealInFileManager' }, UiBinding{ callback: .menu_operation, op: .reveal_file, text: p.clone() }, false)
				}
			}
			add_pin_menu(mut menu, spec)
			if visible {
				menu.entry('Reveal In Project Panel', Action{ name: 'pane::RevealInProjectPanel' }, UiBinding{ callback: .menu_operation, op: .reveal_project, entry_id: entry }, false)
			}
			if p := parent {
				menu.entry('Open in Terminal', Action{ name: 'workspace::OpenInTerminal' }, UiBinding{ callback: .menu_operation, op: .open_terminal, text: p.clone() }, false)
			}
		} else {
			add_pin_menu(mut menu, spec)
		}
	}
	if item.extra_actions.len > 0 {
		menu.separator()
		for extra in item.extra_actions {
			menu.entry(extra.label, extra.action, UiBinding{ callback: .menu_operation, op: .extra, action: extra.action.clone(), menu_context: spec.menu_context.clone() }, false)
		}
	}
	return menu
}

pub fn (mut pane Pane) dispatch_ui(binding &UiBinding, input &UiInput, mut window Window, mut cx Context) {
	match binding.callback {
		.action {
			if action := input.action {
				pane.dispatch_action(action, mut window, mut cx)
			} else if action := binding.action {
				pane.dispatch_action(action, mut window, mut cx)
			}
		}
		.tab_click {
			if input.click_count > 1 {
				pane.unpreview_item_if_preview(binding.item_id, mut cx)
				if captured := binding.item {
					item := cx.upgrade_item(WeakHandle{ id: captured.id }) or { captured.clone() }
					for extra in item.extra_actions {
						if extra.label == 'Rename' {
							// Direct focus-handle dispatch avoids an intermediate focus step.
							cx.effect(Effect{ window_id: window.id, kind: .dispatch_item_action, handle: item.focus.clone(), action: extra.action.clone(), item: item.clone() })
							return
						}
					}
				}
			}
			pane.activate_item(binding.index, true, true, mut window, mut cx)
		}
		.tab_aux_click {
			if input.middle_click && !binding.is_pinned {
				_ = pane.close_item_by_id(binding.item_id, .close, window, mut cx)
				cx.effect(Effect{ window_id: window.id, kind: .stop_propagation })
			}
		}
		.toggle_read_only {
			if item := pane.item_for_index(binding.index) {
				cx.effect(Effect{ kind: .item_toggle_read_only, item: item.clone(), item_id: item.id, window_id: window.id })
			}
		}
		.close_item { _ = pane.close_item_by_id(binding.item_id, .close, window, mut cx) }
		.pin_item { pane.pin_tab_at(binding.index, mut window, mut cx) }
		.unpin_item { pane.unpin_tab_at(binding.index, mut window, mut cx) }
		.drop_tab {
			if payload := input.payload {
				if payload is DraggedTab {
					if binding.clear_split { pane.drag_direction = none }
					if binding.use_pinned_count {
						pane.handle_pinned_tab_bar_drop(payload, mut window, mut cx)
					} else {
						index := if binding.use_current_length {
							pane.item_list.len
						} else if binding.use_active_index {
							pane.active_index
						} else {
							binding.index
						}
						pane.handle_tab_drop(payload, index, binding.pane_target, mut window, mut cx)
					}
				}
			}
		}
		.drop_selection {
			if payload := input.payload {
				if payload is DraggedSelection {
					if binding.clear_split { pane.drag_direction = none }
					pane.handle_dragged_selection_drop(payload, binding.optional_target, mut window, mut cx)
				}
			}
		}
		.drop_entry {
			if payload := input.payload {
				if payload is DraggedSelection {
					if binding.clear_split { pane.drag_direction = none }
					target := if binding.use_pinned_count {
						pane.pinned_tab_count
					} else {
						binding.index
					}
					pane.handle_project_entry_drop(payload.active_selection.entry_id, target, mut window, mut cx)
				}
			}
		}
		.drop_paths {
			if payload := input.payload {
				if payload is ExternalPaths {
					if binding.clear_split { pane.drag_direction = none }
					pane.handle_external_paths_drop(payload, mut window, mut cx)
				}
			}
		}
		.double_click {
			if input.click_count == 2 {
				cx.effect(Effect{ kind: .dispatch_action, action: pane.double_click_action.clone(), window_id: window.id })
			}
		}
		.scroll { pane.suppress_scroll = true }
		.drag_move {
			if event := input.drag_move { pane.handle_drag_move(event, mut window, mut cx) }
		}
		.navigate_back { pane.navigate_backward(window, mut cx) }
		.navigate_forward { pane.navigate_forward(window, mut cx) }
		.menu_operation { pane.dispatch_menu_operation(binding, mut window, mut cx) }
	}
}

pub fn (mut pane Pane) dispatch_menu_operation(binding &UiBinding, mut window Window, mut cx Context) {
	match binding.op {
		.close { _ = pane.close_item_by_id(binding.item_id, .close, window, mut cx) }
		.close_others {
			_ = pane.close_other_items(CloseOtherItems{}, binding.item_id, window, mut cx)
		}
		.close_multibuffers {
			_ = pane.close_multibuffer_items(CloseMultibufferItems{}, window, mut cx)
		}
		.close_left {
			_ = pane.close_items_to_the_left_by_id(binding.item_id, CloseItemsToTheLeft{}, window, mut cx)
		}
		.close_right {
			_ = pane.close_items_to_the_right_by_id(binding.item_id, CloseItemsToTheRight{}, window, mut cx)
		}
		.close_clean { _ = pane.close_clean_items(CloseCleanItems{}, window, mut cx) }
		.close_all { _ = pane.close_all_items(CloseAllItems{}, window, mut cx) }
		.pin { pane.pin_tab_at(binding.index, mut window, mut cx) }
		.unpin { pane.unpin_tab_at(binding.index, mut window, mut cx) }
		.toggle_read_only {
			if item := pane.item_for_index(binding.index) {
				cx.effect(Effect{ window_id: window.id, kind: .item_toggle_read_only, item: item.clone(), item_id: item.id })
			}
		}
		.copy_path {
			cx.effect(Effect{ window_id: window.id, kind: .clipboard, text: binding.text.clone() })
		}
		.copy_relative_path {
			if project := cx.project(pane.project.id) {
				cx.effect(Effect{ window_id: window.id, kind: .clipboard, text: display_path(binding.text, project.path_style) })
			}
		}
		.open_permalink, .copy_permalink {
			if project := cx.project(pane.project.id) {
				cx.effect(Effect{
					window_id:    window.id
					kind:         if binding.op == .open_permalink {
						.open_permalink
					} else {
						.copy_permalink
					}
					project_id:   project.id
					workspace_id: pane.workspace.id
					handle:       project.handle.clone()
					path:         binding.path
				})
			}
		}
		.reveal_file {
			if project := cx.project(pane.project.id) {
				cx.effect(Effect{ window_id: window.id, kind: .reveal_path, project_id: project.id, handle: project.handle.clone(), text: binding.text.clone() })
			} else {
				cx.effect(Effect{ window_id: window.id, kind: .reveal_path, text: binding.text.clone() })
			}
		}
		.reveal_project {
			if project := cx.project(pane.project.id) {
				cx.effect(Effect{ window_id: window.id, kind: .reveal_project_entry, project_id: project.id, item_id: binding.entry_id })
			}
		}
		.open_terminal {
			cx.effect(Effect{ kind: .dispatch_action, action: Action{ name: 'workspace::OpenTerminal', path: binding.text.clone(), local: false }, window_id: window.id })
		}
		.extra {
			if action := binding.action {
				cx.effect(Effect{ window_id: window.id, kind: .dispatch_item_action, handle: binding.menu_context, action: action.clone() })
			}
		}
	}
}

pub fn (tab &DraggedTab) render(window &Window, cx &Context) Element {
	label := Element{ kind: 'item_tab_content', item: tab.item.clone(), content_params: ContentParams{ detail: tab.detail, selected: false, preview: false, deemphasized: false } }
	mut node := Element{
		kind:       'tab'
		attributes: {
			'selected': tab.is_active.str()
		}
		font:       window.ui_font.clone()
	}
	if pane := cx.pane(tab.pane.id) {
		if icon := pane.tab_icon_element(tab.item, tab.is_active) { node.children << icon.clone() }
	}
	node.children << label.clone()
	return node
}

fn file_manager_label(remote bool, platform string) string {
	if !remote && platform == 'macos' { return 'Reveal in Finder' }
	if !remote && platform == 'windows' { return 'Reveal in File Explorer' }
	return 'Reveal in File Manager'
}
