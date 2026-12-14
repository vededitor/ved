// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

pub fn create_context_menu(mut editor KeymapEditor, position Point) ! {
	selected := selected_binding(&editor)
	editor.context_menus.clear()
	if selected.present {
		value := &selected.value
		no_context := !value.mapped || !value.info.context.local_context
		blocked := !value.mapped || value.info.is_unbound_by_unbind
		mut entries := []MenuEntry{}
		if !value.mapped { entries << MenuEntry{ label: 'Create', action: .create_binding } }
		entries << MenuEntry{ label: 'Edit', action: .edit_binding, disabled: blocked }
		entries << MenuEntry{ label: 'Delete', action: .delete_binding, disabled: blocked }
		entries << MenuEntry{ separator: true }
		entries << MenuEntry{ label: 'Copy Action', action: .copy_action }
		entries << MenuEntry{ label: 'Copy Context', action: .copy_context, disabled: no_context }
		entries << MenuEntry{ separator: true }
		entries << MenuEntry{ label: 'Show Matching Keybindings', action: .show_matching_keybinds, disabled: no_context }
		native_menu := editor.host.allocate(.context_menu)!
		subscription := editor.host.allocate(.subscription)!
		menu := MenuModel{
			entries:  entries
			position: position
			owners:   [native_menu, subscription, clone_handle(&editor.focus)]
			target:   downgrade_handle(&editor.identity)
		}
		emit_editor(mut editor, Effect{ kind: .context_menu, target: menu.owners[0].id, detail: 'defer focus; dismiss subscription', owners: menu.owners.clone() })
		editor.context_menus << menu
	}
	notify_editor(mut editor)
}

pub fn dismiss_context_menu(mut editor KeymapEditor) {
	editor.context_menus.clear()
	emit_editor(mut editor, Effect{ kind: .focus, target: editor.focus.id })
	notify_editor(mut editor)
}

pub fn context_menu_deployed(editor &KeymapEditor) bool { return editor.context_menus.len > 0 }

pub fn row_group_id(index int) string { return 'keymap-table-row-${index}' }

pub fn base_button_style(index int, icon Icon) RowButton {
	return RowButton{ id: 'keymap-icon-${index}', icon: icon, compact: true, square: true }
}

pub fn create_row_button(editor &KeymapEditor, index int, conflict ?ConflictOrigin, suppressed bool, alt_name &string) RowButton {
	if suppressed {
		return RowButton{ ...base_button_style(index, .warning), warning: true, disabled: true, tooltip: 'This action is unbound', behavior: .disabled }
	}
	if editor.filter_state != .conflicts {
		if origin := conflict {
			if is_user_keybind_conflict(origin) {
				return RowButton{ ...base_button_style(index, .warning), warning: true, tooltip: 'View conflicts', tooltip_meta: 'Use ' + *alt_name + '+click to show all conflicts', behavior: .user_conflict }
			}
			if exact_match(editor.search_mode) {
				return RowButton{ ...base_button_style(index, .info), tooltip: 'Edit this binding', tooltip_meta: 'This binding is overridden by other bindings.', behavior: .edit }
			}
			return RowButton{ ...base_button_style(index, .info), tooltip: 'Show matching keybinds', tooltip_meta: 'This binding is overridden by other bindings.\nUse ' + *alt_name + '+click to edit this binding', behavior: .overridden_matching }
		}
	}
	return RowButton{
		...base_button_style(index, .pencil)
		visible_group: if (editor.selected_index or { -1 }) == index {
			''
		} else if editor.show_hover_menus {
			row_group_id(index)
		} else {
			'never-show'
		}
		tooltip:       if editor.show_hover_menus && !context_menu_deployed(editor) {
			'Edit Keybinding'
		} else {
			''
		}
		behavior:      .edit
	}
}

pub fn render_no_matches_hint(editor &KeymapEditor) string {
	if editor.filter_state == .conflicts {
		return if any_user_binding_conflicts(&editor.conflicts) {
			'No conflicting keybinds found that match the provided query'
		} else {
			'No conflicting keybinds found'
		}
	}
	return if editor.search_mode.keystroke {
		'No keybinds found matching the entered keystrokes'
	} else {
		'No matches found for the provided query'
	}
}

pub fn add_filter(name string, toggled bool, action Action) MenuEntry {
	return MenuEntry{ label: name, checked: toggled, action: action }
}

pub fn render_filter_dropdown(editor &KeymapEditor, focus &NativeHandle) MenuModel {
	return MenuModel{
		target:   downgrade_handle(&editor.identity)
		position: Point{ y: 2 }
		owners:   [clone_handle(focus), clone_handle(&editor.identity)]
		entries:  [
			MenuEntry{ label: 'Filters', header: true },
			add_filter('Conflicts', editor.filter_state == .conflicts, .toggle_conflict_filter),
			add_filter('No Action', editor.show_no_action_bindings, .toggle_no_action_bindings),
			MenuEntry{ separator: true },
			MenuEntry{ label: 'Categories', header: true },
			add_filter('User', editor.source_filters.user, .toggle_user),
			add_filter('Default', editor.source_filters.zed_defaults, .toggle_defaults),
			add_filter('Vim', editor.source_filters.vim_defaults, .toggle_vim),
		]
	}
}

pub fn refresh_filter_dropdown(menu &MenuModel, editor &KeymapEditor) !MenuModel {
	if !weak_alive(&menu.target) || menu.target.id != editor.identity.id || menu.owners.len == 0 {
		return error('filter menu owner has been released')
	}
	return render_filter_dropdown(editor, &menu.owners[0])
}

pub fn activate_filter_entry(menu &MenuModel, index int, mut editor KeymapEditor) ! {
	if !weak_alive(&menu.target) || menu.target.id != editor.identity.id || index < 0 || index >= menu.entries.len {
		return
	}
	entry := &menu.entries[index]
	if entry.disabled || entry.header || entry.separator { return }
	if menu.owners.len > 0 {
		emit_editor(mut editor, Effect{ kind: .focus, target: menu.owners[0].id })
	}
	match entry.action {
		.toggle_conflict_filter { toggle_conflict_filter(mut editor)! }
		.toggle_no_action_bindings { toggle_no_action_bindings(mut editor)! }
		.toggle_user { toggle_user_bindings_filter(mut editor)! }
		.toggle_defaults { toggle_zed_defaults_filter(mut editor)! }
		.toggle_vim { toggle_vim_defaults_filter(mut editor)! }
		else {}
	}
}

pub fn render_editor(mut editor KeymapEditor, start int, end int, alt_name string) EditorRender {
	emit_editor(mut editor, Effect{
		kind:   .configure_editor
		target: editor.keystroke_input.id
		detail: if editor.search_mode.keystroke {
			'actions slot: CaseSensitive; Toggle Exact Match Mode'
		} else {
			'actions slot: none'
		}
		value:  exact_match(editor.search_mode)
	})
	mut rows := []RowRender{}
	for index in int_max(start, 0) .. int_min(end, editor.matches.len) {
		binding_index := editor.matches[index].candidate_id
		binding := &editor.keybindings[binding_index]
		conflict := get_conflict(&editor, index)
		suppressed := is_unbound_by_unbind(binding)
		no_action := is_no_action(binding)
		args := if binding.action_info.arguments.len > 0 {
			binding.action_info.arguments[0].text.clone()
		} else if binding.action_info.has_schema {
			no_action_arguments_text
		} else {
			''
		}
		mut languages := []NativeHandle{}
		if binding.mapped { languages << binding.info.context.languages.clone() }
		for arg in binding.action_info.arguments { languages << clone_handle(&arg.language) }
		mut tooltip := ''
		mut overridden := false
		mut user_conflict := false
		if origin := conflict {
			user_conflict = is_user_keybind_conflict(origin)
			overridden = !user_conflict
			if !suppressed && !context_menu_deployed(&editor) && !user_conflict {
				tooltip = 'This binding is overridden.'
				if origin.index >= 0 && origin.index < editor.keybindings.len {
					source := match origin.override_source {
						.user { 'your keymap' }
						.vim { 'the vim keymap' }
						.base { 'your base keymap' }
						else { '' }
					}
					if source.len > 0 {
						tooltip = "This keybinding is overridden by the '${editor.keybindings[origin.index].action_info.humanized_name}' binding from ${source}."
					} else {
						emit_editor(mut editor, Effect{ kind: .log_error, text: 'Unexpected override from the ' + source_name(origin.override_source) + ' keymap' })
					}
				}
			}
		}
		if suppressed { tooltip = 'This action is unbound' }
		action_text := if no_action {
			muted_styled_text('<null>')
		} else {
			StyledText{ text: binding.action_info.humanized_name.clone() }
		}
		arguments_text := if binding.action_info.arguments.len > 0 {
			render_syntax_text(binding.action_info.arguments[0].clone(), &editor.host)
		} else if binding.action_info.has_schema {
			muted_styled_text(no_action_arguments_text)
		} else {
			StyledText{}
		}
		context_text := if binding.mapped {
			render_context(binding.info.context.clone(), &editor.host)
		} else {
			StyledText{}
		}
		rows << RowRender{
			index:            index
			binding_index:    binding_index
			group:            row_group_id(index)
			action:           if no_action {
				'<null>'
			} else {
				binding.action_info.humanized_name.clone()
			}
			arguments:        args
			context:          if binding.mapped && binding.info.context.local_context {
				binding.info.context.text.clone()
			} else if binding.mapped {
				'<global>'
			} else {
				''
			}
			source:           if binding.mapped { source_name(binding.info.source) } else { '' }
			keystrokes:       keystrokes(binding)
			vim:              binding.mapped && binding.info.source == .vim
			muted_action:     no_action
			muted_arguments:  binding.action_info.arguments.len == 0
			local_context:    binding.mapped && binding.info.context.local_context
			selected:         (editor.selected_index or { -1 }) == index
			interactive:      !suppressed
			error_background: user_conflict
			dimmed:           suppressed || overridden
			action_tooltip:   editor.show_hover_menus && !context_menu_deployed(&editor) && !suppressed && !overridden
			context_tooltip:  binding.mapped && binding.info.context.local_context && editor.show_hover_menus && !context_menu_deployed(&editor) && !suppressed && !overridden
			has_schema:       binding.action_info.has_schema
			no_arguments:     binding.action_info.has_schema && binding.action_info.arguments.len == 0
			override_tooltip: tooltip
			documentation:    binding.action_info.documentation.clone()
			action_text:      action_text
			arguments_text:   arguments_text
			context_text:     context_text
			button:           create_row_button(&editor, index, conflict, suppressed, &alt_name)
			languages:        languages
		}
	}
	focus := clone_handle(&editor.focus)
	return EditorRender{
		owner:                 downgrade_handle(&editor.identity)
		owners:                [
			clone_handle(&editor.table),
			clone_handle(&editor.widths),
			clone_handle(&editor.filter_input),
			clone_handle(&editor.keystroke_input),
			clone_handle(&focus),
		]
		rows:                  rows
		headers:               ['', 'Action', 'Arguments', 'Keystrokes', 'Context', 'Source']
		column_widths:         [
			36.0,
			0.25,
			0.20,
			0.14,
			0.45,
			0.08,
		]
		column_resizable:      [false, true, true, true, true, true]
		filter:                render_filter_dropdown(&editor, &focus)
		menus:                 editor.context_menus.clone()
		actions:               editor_actions.clone()
		no_matches:            if editor.matches.len == 0 {
			render_no_matches_hint(&editor)
		} else {
			''
		}
		show_keystroke_search: editor.search_mode.keystroke
		exact_match:           exact_match(editor.search_mode)
		key_context:           key_context()
		styles:                {
			'layout':             'vertical; full size; p2; gap1; editor background'
			'header':             'vertical gap2; controls horizontal gap2; search flex1 min-width0 height8 padding-x2 border1 rounded-md; BufferSearchBar context; controls min-width80; keystroke spacer min-width80'
			'table':              'virtualized; striped=true; custom scrollbar'
			'row':                'border2; selected panel_focused_border; deferred context menu top-left priority1'
			'suppressed_opacity': '0.5'
			'source':             'right aligned; muted small'
			'keystroke_toggle':   'Search by Keystrokes; keyboard icon'
			'exact_toggle':       'CaseSensitive; selected when exact'
			'open_keymap':        'Edit in JSON'
			'new_binding':        'Create Keybinding; outlined'
			'filter_indicator':   if any_user_binding_conflicts(&editor.conflicts) {
				'warning dot'
			} else {
				''
			}
		}
	}
}

pub fn row_clicked(render &EditorRender, index int, double bool, mut editor KeymapEditor) !ModalSelection {
	if !weak_alive(&render.owner) || render.owner.id != editor.identity.id {
		return ModalSelection{}
	}
	if index < 0 || index >= editor.matches.len || is_unbound_by_unbind(&editor.keybindings[editor.matches[index].candidate_id]) {
		return ModalSelection{}
	}
	select_index(mut editor, index, none)
	if double { return open_edit_keybinding_modal(mut editor, false) }
	return ModalSelection{}
}

pub fn row_right_clicked(render &EditorRender, index int, position Point, mut editor KeymapEditor) ! {
	if !weak_alive(&render.owner) || render.owner.id != editor.identity.id || index < 0 || index >= editor.matches.len {
		return
	}
	if is_unbound_by_unbind(&editor.keybindings[editor.matches[index].candidate_id]) { return }
	select_index(mut editor, index, none)
	create_context_menu(mut editor, position)!
}

pub fn editor_mouse_moved(mut editor KeymapEditor) { editor.show_hover_menus = true }

pub fn editor_scrolled(mut editor KeymapEditor, vertical_delta f32) {
	if vertical_delta != 0 {
		editor.context_menus.clear()
		notify_editor(mut editor)
	}
}

pub fn row_button_clicked(button &RowButton, index int, alt bool, mut editor KeymapEditor) !ModalSelection {
	match button.behavior {
		.disabled { return ModalSelection{} }
		.user_conflict {
			if alt {
				set_filter_state(mut editor, .conflicts)!
				return ModalSelection{}
			}
		}
		.overridden_matching {
			if !alt {
				show_matching_keystrokes(mut editor)!
				return ModalSelection{}
			}
		}
		.edit {}
	}
	select_index(mut editor, index, none)
	modal := open_edit_keybinding_modal(mut editor, false)!
	emit_editor(mut editor, Effect{ kind: .stop_propagation })
	return modal
}

pub fn activate_context_entry(menu &MenuModel, index int, mut editor KeymapEditor) !ModalSelection {
	if !weak_alive(&menu.target) || menu.target.id != editor.identity.id || index < 0 || index >= menu.entries.len {
		return ModalSelection{}
	}
	entry := &menu.entries[index]
	if entry.disabled || entry.header || entry.separator { return ModalSelection{} }
	return dispatch_action(mut editor, entry.action, false)
}
