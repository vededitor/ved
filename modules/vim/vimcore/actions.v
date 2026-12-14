// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

pub fn workspace_actions() []ActionKind {
	return [.toggle_vim_mode, .toggle_helix_mode, .menu_select_next, .menu_select_previous,
		.toggle_project_panel_focus, .number, .open_default_keymap, .reset_pane_sizes, .maximize_pane,
		.resize_pane_right, .resize_pane_left, .resize_pane_up, .resize_pane_down, .search_submit,
		.go_to_tab, .go_to_previous_tab]
}

pub fn editor_actions() []ActionKind {
	return [.switch_to_normal_mode, .switch_to_insert_mode, .switch_to_replace_mode,
		.switch_to_visual_mode, .switch_to_visual_line_mode, .switch_to_visual_block_mode,
		.switch_to_helix_normal_mode, .push_forced_motion, .push_object, .push_find_forward,
		.push_find_backward, .push_sneak, .push_sneak_backward, .push_add_surrounds,
		.push_change_surrounds, .push_jump, .push_digraph, .push_literal, .push_change, .push_delete,
		.push_yank, .push_replace, .push_delete_surrounds, .push_mark, .push_indent, .push_outdent,
		.push_auto_indent, .push_rewrap, .push_shell_command, .push_lowercase, .push_uppercase,
		.push_opposite_case, .push_rot13, .push_rot47, .push_register, .push_record_register,
		.push_replay_register, .push_replace_with_register, .exchange, .clear_exchange,
		.push_toggle_comments, .push_toggle_block_comments, .clear_operators, .number, .tab,
		.accept_edit_prediction, .enter, .push_helix_match, .push_helix_next, .push_helix_previous,
		.paste]
}

pub fn sibling_modules() []string {
	return ['normal', 'helix', 'motion', 'command', 'replace', 'indent', 'rewrap', 'object',
		'visual', 'change_list', 'digraph']
}

pub fn init(host &Host) ! {
	host.call_void(Request{ kind: .register_globals })!
	host.call_void(Request{ kind: .observe_new_editors })!
	host.call_void(Request{ kind: .observe_new_workspaces })!
}

pub struct WorkspaceBinding implements Copy {
pub:
	kind ActionKind
}

pub fn (binding &WorkspaceBinding) dispatch(workspace &Handle, action &Action, mut globals Globals, host &Host) ! {
	if action.kind != binding.kind {
		return error('vimcore: workspace action does not match its registered binding')
	}
	workspace_action(workspace, action, mut globals, host)!
}

pub fn register_workspace(workspace &Handle, host &Host) ! {
	for kind in workspace_actions() {
		host.call_void(Request{ kind: .register_workspace_action, target_id: workspace.id(), workspace_bindings: [WorkspaceBinding{ kind: kind }] })!
	}
}

pub struct ModeSettingsDocument implements Copy {
pub mut:
	vim_mode   ?bool
	helix_mode ?bool
}

pub struct ModeSettingsEdit implements Copy {
pub:
	helix   bool
	enabled bool
}

pub fn (edit &ModeSettingsEdit) apply(mut document ModeSettingsDocument) {
	if edit.helix {
		document.helix_mode = edit.enabled
		if document.vim_mode != none { document.vim_mode = false }
	} else {
		document.vim_mode = edit.enabled
		if document.helix_mode != none { document.helix_mode = false }
	}
}

pub fn activate(editor &Handle, mut globals Globals, host &Host) !SharedVim {
	mut entity := new_vim(editor, globals, host)!
	defer { entity.drop() }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	unsafe {
		mut cell := entity.owner.get()
		if !snap.data().use_modal_editing { cell.values[0].mode = .insert }
		state := cell.values[0].state_for_editor_settings(globals)
		sync_vim_settings_to_editor(state, editor, host)!
	}
	host.editor_call_void(editor, Request{ kind: .install_addon, vims: [entity.clone()] })!
	for kind in editor_actions() { entity.action(editor, kind, host)! }
	register_insert(&entity, editor, host)!
	for name in sibling_modules() {
		host.editor_call_void(editor, Request{ kind: .register_sibling_module, name: name.clone(), vims: [entity.clone()] })!
	}
	if snap.data().focused {
		unsafe {
			mut cell := entity.owner.get()
			cell.values[0].defer_action(.focused, 0, false, host)!
		}
	}
	return entity.clone()
}

pub fn action_name(action &Action) string {
	if action.name.len > 0 { return action.name.clone() }
	if action.kind == .foreign { return 'foreign' }
	namespace := if action.kind in [.toggle_vim_mode, .toggle_helix_mode] {
		'workspace'
	} else if action.kind in [.paste, .accept_edit_prediction] {
		'editor'
	} else {
		'vim'
	}
	mut parts := []string{}
	for part in action.kind.str().split('_') { parts << part.capitalize() }
	return namespace + '::' + parts.join('')
}

fn (mut vim Vim) dispatch_action(action &Action, mut globals Globals, host &Host) ! {
	match action.kind {
		.normal_before { vim.normal_before(action, mut globals, host)! }
		.temporary_normal { vim.temporary_normal(mut globals, host)! }
		.insert_from_above, .insert_from_below { vim.insert_around(action.kind == .insert_from_below, host)! }
		.switch_to_normal_mode { vim.switch_mode(.normal, false, mut globals, host)! }
		.switch_to_insert_mode { vim.switch_mode(.insert, false, mut globals, host)! }
		.switch_to_replace_mode { vim.switch_mode(.replace, false, mut globals, host)! }
		.switch_to_visual_mode { vim.switch_mode(.visual, false, mut globals, host)! }
		.switch_to_visual_line_mode { vim.switch_mode(.visual_line, false, mut globals, host)! }
		.switch_to_visual_block_mode { vim.switch_mode(.visual_block, false, mut globals, host)! }
		.switch_to_helix_normal_mode { vim.switch_mode(.helix_normal, true, mut globals, host)! }
		.push_forced_motion { globals.forced_motion = true }
		.clear_operators { vim.clear_operator(mut globals, host)! }
		.number { vim.push_count_digit(action.number, mut globals, host)! }
		.tab, .enter {
			mut text := shared_text(if action.kind == .tab { ' ' } else { '\n' })
			defer { text.drop() }
			vim.input_ignored(&text, mut globals, host)!
		}
		.accept_edit_prediction {
			vim.call_editor_void(Request{ kind: .accept_edit_prediction, action: action.clone() }, host)!
			if vim.mode != .replace { vim.switch_mode(.insert, true, mut globals, host)! }
		}
		.paste { vim.paste_action(mut globals, host)! }
		.exchange {
			if vim.mode.is_visual() {
				vim.sibling_void(mut globals, Request{ kind: .exchange_visual }, host)!
			} else {
				vim.push_operator(Operator{ kind: .exchange }, mut globals, host)!
			}
		}
		.clear_exchange { vim.sibling_void(mut globals, Request{ kind: .clear_exchange }, host)! }
		else {
			if operator := operator_for_action(action) {
				vim.push_operator(operator, mut globals, host)!
			} else {
				return error('vimcore: action ${action.kind} is not registered by Vim.activate')
			}
		}
	}
}

fn (mut vim Vim) paste_action(mut globals Globals, host &Host) ! {
	if vim.mode == .replace {
		vim.sibling_void(mut globals, Request{ kind: .paste_replace }, host)!
	} else if vim.mode in [.visual, .visual_line, .visual_block] {
		vim.selected_register = `+`
		vim.sibling_void(mut globals, Request{ kind: .vim_paste, flag: true }, host)!
	} else {
		vim.call_editor_void(Request{ kind: .paste }, host)!
		if vim.mode == .helix_select { vim.switch_mode(.helix_normal, true, mut globals, host)! }
	}
}

fn operator_for_action(action &Action) ?Operator {
	match action.kind {
		.push_object { return Operator{ kind: .object, around: action.around } }
		.push_find_forward {
			return Operator{ kind: .find_forward, before: action.before, multiline: action.multiline }
		}
		.push_find_backward {
			return Operator{ kind: .find_backward, after: action.after, multiline: action.multiline }
		}
		.push_sneak { return Operator{ kind: .sneak, first_char: action.first_char } }
		.push_sneak_backward {
			return Operator{ kind: .sneak_backward, first_char: action.first_char }
		}
		.push_add_surrounds { return Operator{ kind: .add_surrounds } }
		.push_change_surrounds {
			return Operator{ kind: .change_surrounds, object_target: action.target.clone(), opening: false }
		}
		.push_jump { return Operator{ kind: .jump, line: action.line } }
		.push_digraph { return Operator{ kind: .digraph, first_char: action.first_char } }
		.push_literal {
			return Operator{ kind: .literal, prefix: OptionalText{ present: action.prefix != none, text: copy_option(action.prefix) or { '' } } }
		}
		.push_helix_next { return Operator{ kind: .helix_next, around: action.around } }
		.push_helix_previous { return Operator{ kind: .helix_previous, around: action.around } }
		else {}
	}
	kind := match action.kind {
		.push_change { OperatorKind.change }
		.push_delete { .delete }
		.push_yank { .yank }
		.push_replace { .replace }
		.push_delete_surrounds { .delete_surrounds }
		.push_mark { .mark }
		.push_indent { .indent }
		.push_outdent { .outdent }
		.push_auto_indent { .auto_indent }
		.push_rewrap { .rewrap }
		.push_shell_command { .shell_command }
		.push_lowercase { .lowercase }
		.push_uppercase { .uppercase }
		.push_opposite_case { .opposite_case }
		.push_rot13 { .rot13 }
		.push_rot47 { .rot47 }
		.push_register { .register }
		.push_record_register { .record_register }
		.push_replay_register { .replay_register }
		.push_replace_with_register { .replace_with_register }
		.push_toggle_comments { .toggle_comments }
		.push_toggle_block_comments { .toggle_block_comments }
		.push_helix_match { .helix_match }
		else { return none }
	}
	return Operator{ kind: kind }
}

pub fn workspace_action(workspace &Handle, action &Action, mut globals Globals, host &Host) ! {
	match action.kind {
		.toggle_vim_mode, .toggle_helix_mode {
			helix := action.kind == .toggle_helix_mode
			host.call_void(Request{
				kind:      .update_settings_file
				target_id: workspace.id()
				mode_edit: ModeSettingsEdit{
					helix:   helix
					enabled: if helix {
						!globals.helix_enabled
					} else {
						!globals.vim_enabled
					}
				}
			})!
		}
		.menu_select_next, .menu_select_previous {
			count := take_count(mut globals) or { u64(1) }
			for _ in u64(0) .. count {
				host.call_void(Request{
					kind: .dispatch_action
					name: if action.kind == .menu_select_next {
						'menu::SelectNext'
					} else {
						'menu::SelectPrevious'
					}
				})!
			}
		}
		.toggle_project_panel_focus {
			if take_count(mut globals) == none {
				host.call_void(Request{ kind: .dispatch_action, name: 'project_panel::ToggleFocus' })!
			}
		}
		.number { workspace_number(workspace, action.number, mut globals, host)! }
		.open_default_keymap {
			host.call_void(Request{ kind: .open_bundled_keymap, target_id: workspace.id(), name: 'Default Vim Bindings', text: 'JSON' })!
		}
		.reset_pane_sizes {
			host.call_void(Request{ kind: .reset_pane_sizes, target_id: workspace.id() })!
		}
		.maximize_pane { workspace_maximize(workspace, mut globals, host)! }
		.resize_pane_right, .resize_pane_left, .resize_pane_up, .resize_pane_down {
			workspace_resize(workspace, action.kind, mut globals, host)!
		}
		.search_submit { workspace_search_submit(workspace, host)! }
		.go_to_tab {
			count := take_count(mut globals)
			_ = take_forced_motion(mut globals)
			if index := count {
				host.call_void(Request{
					kind:  .dispatch_action
					name:  'workspace::pane::ActivateItem'
					count: if index > 0 {
						index - 1
					} else {
						0
					}
				})!
			} else {
				host.call_void(Request{ kind: .dispatch_action, name: 'workspace::pane::ActivateNextItem' })!
			}
		}
		.go_to_previous_tab { workspace_previous_tab(workspace, mut globals, host)! }
		else { return error('vimcore: action ${action.kind} is not registered by Vim.init') }
	}
}

fn workspace_number(workspace &Handle, digit u64, mut globals Globals, host &Host) ! {
	mut pane := host.call(Request{ kind: .focused_pane, target_id: workspace.id() })!
	defer { pane.drop() }
	if pane.handles.len > 0 {
		mut editor := host.call(Request{ kind: .pane_active_editor, target_id: pane.handles[0].id() })!
		defer { editor.drop() }
		if editor.handles.len > 0 {
			mut addon := host.call(Request{ kind: .editor_addon, target_id: editor.handles[0].id() })!
			defer { addon.drop() }
			if addon.vims.len > 0 {
				unsafe {
					mut cell := addon.vims[0].owner.get()
					cell.values[0].defer_action(.push_count_digit, digit, false, host)!
				}
				return
			}
		}
	}
	globals.pre_count = checked_digit(globals.pre_count or { u64(0) }, digit, false)
}

fn workspace_maximize(workspace &Handle, mut globals Globals, host &Host) ! {
	mut pane := host.call(Request{ kind: .active_pane, target_id: workspace.id() })!
	defer { pane.drop() }
	if pane.handles.len == 0 { return }
	mut bounds := host.call(Request{ kind: .pane_size, target_id: pane.handles[0].id() })!
	defer { bounds.drop() }
	if !bounds.flag { return }
	mut font := host.call(Request{ kind: .font_metrics })!
	defer { font.drop() }
	height := font.font_size * font.line_height
	desired := if count := take_count(mut globals) { height * f32(count) } else { f32(10000) }
	host.call_void(Request{ kind: .resize_pane, target_id: workspace.id(), axis: .vertical, amount: desired - bounds.height })!
}

fn workspace_resize(workspace &Handle, kind ActionKind, mut globals Globals, host &Host) ! {
	count := f32(take_count(mut globals) or { u64(1) })
	_ = take_forced_motion(mut globals)
	mut font := host.call(Request{
		kind: .font_metrics
		flag: kind in [
			.resize_pane_right,
			.resize_pane_left,
		]
	})!
	defer { font.drop() }
	horizontal := kind in [.resize_pane_right, .resize_pane_left]
	unit := if horizontal {
		font.advance_width or { return }
	} else {
		font.font_size * font.line_height
	}
	amount := unit * count * if kind in [.resize_pane_left, .resize_pane_down] {
		f32(-1)
	} else {
		f32(1)
	}
	host.call_void(Request{
		kind:      .resize_pane
		target_id: workspace.id()
		axis:      if horizontal {
			Axis.horizontal
		} else {
			Axis.vertical
		}
		amount:    amount
	})!
}

fn workspace_search_submit(workspace &Handle, host &Host) ! {
	mut maybe_pane := pane_with_focus(workspace, host)!
	defer { maybe_pane.drop() }
	if maybe_pane.values.len > 0 {
		mut pane := maybe_pane.values[0].clone()
		defer { pane.drop() }
		mut editor := host.call(Request{ kind: .pane_active_editor, target_id: pane.id() })!
		defer { editor.drop() }
		if editor.handles.len > 0 {
			mut addon := host.call(Request{ kind: .editor_addon, target_id: editor.handles[0].id() })!
			defer { addon.drop() }
			if addon.vims.len > 0 {
				unsafe {
					mut cell := addon.vims[0].owner.get()
					if !cell.values[0].search.cmd_f_search {
						cell.values[0].defer_action(.search_submit, 0, false, host)!
						return
					}
				}
			}
		}
	}
	host.call_void(Request{ kind: .propagate })!
}

fn workspace_previous_tab(workspace &Handle, mut globals Globals, host &Host) ! {
	count := take_count(mut globals)
	_ = take_forced_motion(mut globals)
	if amount := count {
		mut pane := host.call(Request{ kind: .active_pane, target_id: workspace.id() })!
		defer { pane.drop() }
		if pane.handles.len == 0 { return }
		mut info := host.call(Request{ kind: .tab_info, target_id: pane.handles[0].id() })!
		defer { info.drop() }
		if info.item_count > 0 {
			signed_count := if sizeof(voidptr) == 4 { i64(i32(amount)) } else { i64(amount) }
			signed_index := if sizeof(voidptr) == 4 {
				i64(i32(info.active_index))
			} else {
				i64(info.active_index)
			}
			// Rust casts both operands to isize before subtraction/rem_euclid.
			difference := if sizeof(voidptr) == 4 {
				i64(i32(u32(signed_index) - u32(signed_count)))
			} else {
				i64(u64(signed_index) - u64(signed_count))
			}
			modulus := i64(info.item_count)
			remainder := difference % modulus
			target := u64(if remainder < 0 { remainder + modulus } else { remainder })
			host.call_void(Request{ kind: .dispatch_action, name: 'workspace::pane::ActivateItem', count: target })!
		}
	} else {
		host.call_void(Request{ kind: .dispatch_action, name: 'workspace::pane::ActivatePreviousItem' })!
	}
}
