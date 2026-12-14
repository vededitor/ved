// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn render(entity &ViewRef, mut host Host) !Element {
	mut core := entity.core.get()
	lock core.state {
		return terminal_view_render(mut core.state.values[0], entity, mut host)
	}
}

pub fn terminal_view_render(mut view TerminalView, entity &ViewRef, mut host Host) !Element {
	// TODO: this should be moved out of render
	update_scroll(view, mut host)!
	if view.scroll_handle.len > 0 {
		if offset := take_future_scroll(&view.scroll_handle[0]) {
			terminal := host.read_terminal(&view.terminal)!
			delta := i32(u32(offset) - u32(terminal.display_offset))
			if delta > 0 {
				terminal_effect(view, TerminalCall{ kind: .scroll_up_by, count: u64(delta) }, mut host)!
			} else if delta < 0 {
				terminal_effect(view, TerminalCall{ kind: .scroll_down_by, count: u64(-i64(delta)) }, mut host)!
			}
		}
	}
	focused := view.focus_handle.id == host.focused
	content := terminal_view_content_mode(view, mut host)!
	radii := terminal_view_content_background_corner_radii(view, &content, host)
	mut root := Element{ kind: .div, id: 'terminal-view', style: Style{ full_size: true, relative: true }, focus: [clone_native(&view.focus_handle)], key_context: terminal_view_dispatch_context(view, mut host)! }
	for action in registered_actions() {
		root.bindings << UiBinding{ event: .action, action: action, views: view.self_handle.clone() }
	}
	root.bindings << UiBinding{ event: .key_down, views: view.self_handle.clone() }
	root.bindings << UiBinding{ event: .right_mouse_down, views: view.self_handle.clone() }
	terminal_element := Element{ kind: .terminal_element, terminal: [clone_native(&view.terminal)], views: [clone_view(entity)], weak_workspace: [clone_weak_native(&view.workspace)], focus: [clone_native(&view.focus_handle)], focused: focused, show_cursor: terminal_view_should_show_cursor(view, focused, mut host)!, blocks: view.block_below_cursor.clone(), terminal_mode: view.mode, content_mode: content }
	background := Element{ kind: .div, style: Style{ full_size: true, top_padding: view.content_top_padding, background: 'terminal_background', corner_radii: radii }, children: [terminal_element] }
	// This wrapper prevents TerminalElement from stealing context-menu events.
	mut container := Element{ kind: .div, id: 'terminal-view-container', style: Style{ full_size: true, background: 'editor_background', corner_radii: view.background_corner_radii or { Corners{} } }, children: [background] }
	if content_mode_is_scrollable(&content) {
		container.style.scrollable = true
		container.style.vertical_scrollbar = true
		container.style.stable_track = true
		container.style.scrollbar_visibility = scrollbar_visibility(host)
		container.scroll_handle = view.scroll_handle.clone()
	}
	append_child(mut root, container)
	if view.context_menu.len > 0 {
		root.children << Element{ kind: .deferred, style: Style{ priority: 1 }, children: [Element{ kind: .anchored, style: Style{ position: view.context_menu[0].position, anchor_top_left: true }, children: [Element{ kind: .context_menu, menus: [clone_native(&view.context_menu[0].menu)] }] }] }
	}
	return root
}

pub fn registered_actions() []ActionKind {
	return [.send_text, .send_keystroke, .copy, .editor_copy, .paste, .editor_paste, .paste_text,
		.clear, .scroll_line_up, .scroll_line_down, .scroll_page_up, .scroll_page_down, .scroll_to_top,
		.scroll_to_bottom, .toggle_vi_mode, .show_character_palette, .select_all, .rerun_task,
		.rename_terminal]
}

pub fn declared_actions() []string {
	return ['terminal::SendText', 'terminal::SendKeystroke', 'terminal::RerunTask',
		'terminal::RenameTerminal']
}

pub fn render_block(block &BlockRef, dimensions TerminalBounds, mut host Host) !Element {
	properties := block.core.get()
	context := BlockContext{ dimensions: dimensions, captures: properties.captures.clone() }
	return properties.render(&context, mut host)
}

pub fn invoke_ui_binding(binding &UiBinding, event &UiEvent, mut host Host) ! {
	if binding.event != event.kind { return }
	if event.kind == .action && binding.action != event.action { return }
	if binding.task_id.len > 0 {
		dispatch_rerun(terminal_rerun_override(binding.task_id[0].clone()), mut host)!
		return
	}
	if binding.views.len > 0 { ui_for_views(upgrade_view(&binding.views[0]), event, mut host)! }
}

fn ui_for_views(views []ViewRef, event &UiEvent, mut host Host) ! {
	defer { drop_owned(views) }
	if views.len == 0 { return }
	deliver_ui(&views[0], event, mut host)!
}

pub fn deliver_ui(entity &ViewRef, event &UiEvent, mut host Host) ! {
	mut core := entity.core.get()
	lock core.state {
		handle_ui(mut core.state.values[0], event, mut host)!
	}
}

fn handle_ui(mut view TerminalView, event &UiEvent, mut host Host) ! {
	match event.kind {
		.action { dispatch_action(mut view, event.action, &event.text, mut host)! }
		.key_down {
			if event.keys.len > 0 { terminal_view_key_down(mut view, &event.keys[0], mut host)! }
		}
		.right_mouse_down { right_mouse_down(mut view, event.mouse, mut host)! }
		.context_menu_dismiss { context_menu_dismissed(mut view, mut host)! }
		.future_scroll {
			if view.scroll_handle.len > 0 {
				set_future_scroll(&view.scroll_handle[0], event.offset)
			}
		}
		.focus_in { terminal_view_focus_in(view, mut host)! }
		.focus_out { terminal_view_focus_out(view, mut host)! }
		.settings_changed { terminal_view_settings_changed(mut view, mut host)! }
		else {}
	}
}

pub fn dispatch_action(mut view TerminalView, action ActionKind, text &string, mut host Host) ! {
	match action {
		.send_text { terminal_view_send_text(mut view, text.clone(), mut host)! }
		.send_keystroke { terminal_view_send_keystroke(mut view, text.clone(), mut host)! }
		.copy { terminal_view_copy(view, mut host)! }
		.editor_copy { terminal_view_editor_copy(view, mut host)! }
		.paste { terminal_view_paste(view, mut host)! }
		.editor_paste { terminal_view_editor_paste(view, mut host)! }
		.paste_text { terminal_view_paste_text(view, mut host)! }
		.clear { terminal_view_clear(mut view, mut host)! }
		.scroll_line_up { terminal_view_scroll_line_up(mut view, mut host)! }
		.scroll_line_down { terminal_view_scroll_line_down(mut view, mut host)! }
		.scroll_page_up { terminal_view_scroll_page_up(mut view, mut host)! }
		.scroll_page_down { terminal_view_scroll_page_down(mut view, mut host)! }
		.scroll_to_top { terminal_view_scroll_to_top(view, mut host)! }
		.scroll_to_bottom { terminal_view_scroll_to_bottom(mut view, mut host)! }
		.toggle_vi_mode { terminal_view_toggle_vi_mode(view, mut host)! }
		.show_character_palette { terminal_view_show_character_palette(view, mut host)! }
		.select_all { terminal_view_select_all(view, mut host)! }
		.rerun_task { terminal_view_rerun_task(view, mut host)! }
		.rename_terminal { terminal_view_rename_terminal(mut view, mut host)! }
		.confirm_rename { terminal_view_finish_renaming(mut view, true, mut host)! }
		.cancel_rename { terminal_view_finish_renaming(mut view, false, mut host)! }
	}
}
