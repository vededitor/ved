// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

pub fn insert_cursor_from(shape InsertCursorSetting) InsertModeCursorShape {
	return match shape {
		.inherit { InsertModeCursorShape{} }
		.bar { InsertModeCursorShape{ inherit: false, shape: .bar } }
		.block { InsertModeCursorShape{ inherit: false, shape: .block } }
		.underline { InsertModeCursorShape{ inherit: false, shape: .underline } }
		.hollow { InsertModeCursorShape{ inherit: false, shape: .hollow } }
	}
}

pub fn cursor_settings_from(content CursorSettingsContent) CursorShapeSettings {
	return CursorShapeSettings{ normal: content.normal or { panic('missing cursor normal setting') }, replace: content.replace or { panic('missing cursor replace setting') }, visual: content.visual or { panic('missing cursor visual setting') }, insert: insert_cursor_from(content.insert or { panic('missing cursor insert setting') }) }
}

pub fn mode_from(mode ModeContent) Mode {
	return if mode == .normal { Mode.normal } else { Mode.insert }
}

pub fn from_settings(content &SettingsContent) VimSettings {
	mut vim := copy_option(content.vim) or { panic('missing merged vim settings') }
	defer { vim.drop() }
	return VimSettings{ default_mode: mode_from(vim.default_mode or { panic('missing default_mode') }), toggle_relative_line_numbers: vim.toggle_relative_line_numbers or { panic('missing toggle_relative_line_numbers') }, use_system_clipboard: vim.use_system_clipboard or { panic('missing use_system_clipboard') }, use_smartcase_find: vim.use_smartcase_find or { panic('missing use_smartcase_find') }, use_regex_search: vim.use_regex_search or { panic('missing use_regex_search') }, gdefault: vim.gdefault or { panic('missing gdefault') }, custom_digraphs: copy_option(vim.custom_digraphs) or { panic('missing custom_digraphs') }, highlight_on_yank_duration: vim.highlight_on_yank_duration or { panic('missing highlight_on_yank_duration') }, cursor_shape: cursor_settings_from(vim.cursor_shape or { panic('missing cursor_shape') }), show_edit_predictions_in_normal_mode: vim.show_edit_predictions_in_normal_mode or { panic('missing show_edit_predictions_in_normal_mode') } }
}

pub fn enabled(globals &Globals) bool { return globals.vim_enabled || globals.helix_enabled }

pub fn (vim &Vim) cursor_shape(globals &Globals) CursorShape {
	shapes := globals.settings.cursor_shape
	match vim.mode {
		.normal {
			if vim.operator_stack.len == 0 { return shapes.normal }
			operator := &vim.operator_stack[vim.operator_stack.len - 1]
			return match operator.kind {
				.helix_jump { shapes.normal }
				.find_forward, .find_backward, .mark, .jump, .register, .record_register,
				.replay_register {
					.block
				}
				else { .underline }
			}
		}
		.helix_normal { return shapes.normal }
		.replace { return shapes.replace }
		.visual, .visual_line, .visual_block, .helix_select { return shapes.visual }
		.insert {
			return if shapes.insert.inherit {
				globals.editor_cursor or { CursorShape.bar }
			} else {
				shapes.insert.shape
			}
		}
	}
}

pub fn (vim &Vim) expects_character_input() bool {
	if vim.operator_stack.len > 0 {
		op := &vim.operator_stack[vim.operator_stack.len - 1]
		if op.is_waiting(vim.mode) { return op.kind != .helix_jump }
	}
	return vim.editor_input_enabled()
}

pub fn (vim &Vim) editor_input_enabled() bool {
	if vim.mode != .insert { return false }
	if vim.operator_stack.len > 0 {
		return !vim.operator_stack[vim.operator_stack.len - 1].is_waiting(vim.mode)
	}
	return true
}

pub fn (vim &Vim) should_autoindent() bool {
	return !(vim.mode == .insert && vim.last_mode == .visual_block)
}

pub fn (vim &Vim) clip_at_line_ends() bool { return vim.mode == .normal }

pub struct KeyContext implements Owned, IClone {
pub mut:
	tags   map[string]bool
	values map[string]string
}

pub fn (vim &Vim) extend_key_context(mut context KeyContext, globals &Globals) {
	mut mode := match vim.mode {
		.normal { 'normal' }
		.visual, .visual_line, .visual_block { 'visual' }
		.insert { 'insert' }
		.replace { 'replace' }
		.helix_normal { 'helix_normal' }
		.helix_select { 'helix_select' }
	}
	mut operator_id := 'none'
	present := vim.operator_stack.len > 0
	if (!present && globals.pre_count != none) || (present && globals.post_count != none) {
		context.tags['VimCount'] = true
	}
	if present {
		operator := &vim.operator_stack[vim.operator_stack.len - 1]
		if operator.is_waiting(vim.mode) {
			mode = if operator.kind == .literal { 'literal' } else { 'waiting' }
		} else if operator.kind in [.helix_next, .helix_previous] {
			operator_id = operator.id()
			mode = 'waiting'
		} else {
			operator_id = operator.id()
			mode = 'operator'
		}
	}
	if mode in ['normal', 'visual', 'operator', 'helix_normal', 'helix_select'] {
		context.tags['VimControl'] = true
	}
	if vim.mode.is_helix() { context.tags['helix_mode'] = true }
	context.values['vim_mode'] = mode
	context.values['vim_operator'] = operator_id
}

pub fn (vim &Vim) state_for_editor_settings(globals &Globals) VimEditorSettingsState {
	return VimEditorSettingsState{
		cursor_shape:               vim.cursor_shape(globals)
		clip_at_line_ends:          vim.clip_at_line_ends()
		collapse_matches:           !globals.helix_enabled && !vim.search.cmd_f_search
		input_enabled:              vim.editor_input_enabled()
		expects_character_input:    vim.expects_character_input()
		autoindent:                 vim.should_autoindent()
		cursor_offset_on_selection: vim.mode.has_selection()
		line_mode:                  vim.mode == .visual_line
		hide_edit_predictions:      vim.mode !in [
			.insert,
			.replace,
		] && !(vim.mode.is_normal() && globals.settings.show_edit_predictions_in_normal_mode)
	}
}

pub fn sync_vim_settings_to_editor(state &VimEditorSettingsState, editor &Handle, host &Host) ! {
	host.editor_call_void(editor, Request{ kind: .set_cursor, count: u64(state.cursor_shape) })!
	for pair in [SettingFlag{ kind: .set_clip, value: state.clip_at_line_ends },
		SettingFlag{ kind: .set_collapse_matches, value: state.collapse_matches },
		SettingFlag{ kind: .set_input_enabled, value: state.input_enabled },
		SettingFlag{ kind: .set_expects_character_input, value: state.expects_character_input },
		SettingFlag{ kind: .set_autoindent, value: state.autoindent },
		SettingFlag{ kind: .set_cursor_offset, value: state.cursor_offset_on_selection },
		SettingFlag{ kind: .set_line_mode, value: state.line_mode },
		SettingFlag{ kind: .set_hide_predictions, value: state.hide_edit_predictions }] {
		host.editor_call_void(editor, Request{ kind: pair.kind, flag: pair.value })!
	}
}

struct SettingFlag implements Copy {
	kind  RequestKind
	value bool
}

pub fn (mut vim Vim) sync_vim_settings(globals &Globals, host &Host) ! {
	state := vim.state_for_editor_settings(globals)
	if mut editor := vim.editor() {
		defer { editor.drop() }
		sync_vim_settings_to_editor(&state, &editor, host)!
	}
	host.notify(vim.id)
}

pub fn (mut vim Vim) cursor_shape_changed(globals &Globals, host &Host) ! {
	vim.call_editor_void(Request{ kind: .set_cursor, count: u64(vim.cursor_shape(globals)) }, host)!
}

pub fn (mut vim Vim) set_status_label(label string, host &Host) {
	vim.status_label = [shared_text(label)]
	host.notify(vim.id)
}
