// SPDX-License-Identifier: GPL-3.0-or-later
module vscodeimport

import json2

pub fn (s &VsCodeSettings) git_panel_settings_content() Section {
	mut out := Section{}
	put_bool(s, mut out, 'button', 'git.enabled')
	put_string(s, mut out, 'fallback_branch_name', 'git.defaultBranchName')
	return out
}

pub fn (s &VsCodeSettings) outline_panel_settings_content() Section {
	mut out := Section{}
	put_bool(s, mut out, 'file_icons', 'outline.icons')
	put_bool(s, mut out, 'git_status', 'git.decorations.enabled')
	if v := s.read_bool('outline.icons') {
		out.fields['folder_indicator'] = if v { '"icon"' } else { '"chevron"' }
	}
	return out
}

pub fn (s &VsCodeSettings) node_binary_settings() Section {
	// this just sets the binary name instead of a full path so it relies on path lookup
	// resolving to the one you want
	mut out := Section{}
	put_enum(s, mut out, 'npm_path', 'npm.packageManager', {
		'npm':  '"npm"'
		'yarn': '"yarn"'
		'bun':  '"bun"'
		'pnpm': '"pnpm"'
	})
	return out
}

pub fn (s &VsCodeSettings) git_settings_content() Section {
	mut out := Section{}
	if v := s.read_bool('git.blame.editorDecoration.enabled') {
		out.fields['inline_blame'] = '{"enabled":${v}}'
	}
	return out
}

pub fn (s &VsCodeSettings) item_settings_content() Section {
	mut out := Section{}
	put_bool(s, mut out, 'git_status', 'git.decorations.enabled')
	put_bool(s, mut out, 'file_icons', 'workbench.editor.showIcons')
	put_enum(s, mut out, 'close_position', 'workbench.editor.tabActionLocation', {
		'right': '"right"'
		'left':  '"left"'
	})
	if v := s.read_bool('workbench.editor.focusRecentEditorAfterClose') {
		out.fields['activate_on_close'] = if v { '"history"' } else { '"left_neighbour"' }
	}
	if v := s.read_bool('workbench.editor.tabActionCloseVisibility') {
		out.fields['show_close_button'] = if v { '"always"' } else { '"hidden"' }
	}
	return out
}

pub fn (s &VsCodeSettings) preview_tabs_settings_content() Section {
	mut out := Section{}
	for target, key in {
		'enabled':                                'workbench.editor.enablePreview'
		'enable_preview_from_file_finder':        'workbench.editor.enablePreviewFromQuickOpen'
		'enable_keep_preview_on_code_navigation': 'workbench.editor.enablePreviewFromCodeNavigation'
	} {
		put_bool(s, mut out, target.clone(), key.clone())
	}
	return out
}

pub fn (s &VsCodeSettings) tab_bar_settings_content() Section {
	mut out := Section{}
	put_enum(s, mut out, 'show', 'workbench.editor.showTabs', {
		'multiple': 'true'
		'single':   'false'
		'none':     'false'
	})
	if v := s.read_str('workbench.editor.editorActionsLocation') {
		if v == 'hidden' { out.fields['show_tab_bar_buttons'] = 'false' }
	}
	return out
}

pub fn (s &VsCodeSettings) status_bar_settings_content() Section {
	mut out := Section{}
	put_bool(s, mut out, 'show', 'workbench.statusBar.visible')
	return out
}

pub fn (s &VsCodeSettings) project_panel_settings_content() Section {
	mut out := Section{}
	for target, key in {
		'auto_fold_dirs':      'explorer.compactFolders'
		'auto_reveal_entries': 'explorer.autoReveal'
		'git_status':          'git.decorations.enabled'
		'hide_gitignore':      'explorer.excludeGitIgnore'
	} {
		put_bool(s, mut out, target.clone(), key.clone())
	}
	if v := s.read_bool('workbench.list.horizontalScrolling') {
		out.fields['scrollbar'] = '{"horizontal_scroll":${v}}'
	}
	if v := s.read_bool('problems.decorations.enabled') {
		if v { out.fields['show_diagnostics'] = '"off"' }
	}
	put_enum(s, mut out, 'sort_mode', 'explorer.sortOrder', {
		'default':           '"directories_first"'
		'foldersNestsFiles': '"directories_first"'
		'mixed':             '"mixed"'
		'filesFirst':        '"files_first"'
	})
	put_enum(s, mut out, 'sort_order', 'explorer.sortOrderLexicographicOptions', {
		'default': '"default"'
		'upper':   '"upper"'
		'lower':   '"lower"'
		'unicode': '"unicode"'
	})
	if badges := s.read_bool('explorer.decorations.badges') {
		if colors := s.read_bool('explorer.decorations.colors') {
			if !badges && !colors {
				out.fields['git_status'] = 'false'
				out.fields['show_diagnostics'] = '"off"'
			}
		}
	}
	return out
}

pub fn (s &VsCodeSettings) telemetry_settings_content() Section {
	level := s.read_str('telemetry.telemetryLevel') or { return Section{} }
	if level !in ['all', 'error', 'crash', 'off'] { return Section{} }
	return Section{
		fields: {
			'metrics':     (level == 'all').str()
			'diagnostics': (level != 'off').str()
		}
	}
}

pub fn (s &VsCodeSettings) terminal_settings_content() Section {
	mut out := Section{}
	fonts := s.read_fonts('terminal.integrated.fontFamily')
	if primary := fonts.primary { out.fields['font_family'] = json2.encode(primary) }
	if fonts.fallbacks.len > 0 { out.fields['font_fallbacks'] = json_strings(&fonts.fallbacks) }
	put_bool(s, mut out, 'copy_on_select', 'terminal.integrated.copyOnSelection')
	put_bool(s, mut out, 'option_as_meta', 'terminal.integrated.macOptionIsMeta')
	if v := s.read_bool('terminal.integrated.cursorBlinking') {
		out.fields['blinking'] = if v { '"on"' } else { '"off"' }
	}
	put_enum(s, mut out, 'cursor_shape', 'terminal.integrated.cursorStyle', {
		'block':     '"block"'
		'line':      '"bar"'
		'underline': '"underline"'
	})
	put_float(s, mut out, 'font_size', 'terminal.integrated.fontSize')
	if v := s.read_f32('terminal.integrated.lineHeight') {
		out.fields['line_height'] = '{"custom":${v}}'
	}
	if lines := s.read_usize('terminal.integrated.scrollback') {
		out.fields['max_scroll_history_lines'] = lines.str()
	}
	mut bell := ?bool(none)
	if raw := s.read_value('accessibility.signals.terminalBell') {
		if fields := object_fields(&raw) {
			if sound := fields['sound'] {
				if text := string_value(&sound) { bell = text == 'on' }
			}
		}
	}
	if bell == none {
		// Older deprecated setting, might as well still support it:
		if raw := s.read_value('terminal.integrated.enableBell') {
			text := string_value(&raw) or { '' }
			bell = raw == 'true' || text == 'both'
		}
	}
	if enabled := bell { out.fields['bell'] = if enabled { '"system"' } else { '"off"' } }
	put_child(mut out, 'project', s.project_terminal_settings_content())
	return out
}

pub fn (s &VsCodeSettings) project_terminal_settings_content() Section {
	platform := match s.platform {
		.windows { 'windows' }
		.linux { 'linux' }
		.macos { 'osx' }
		.freebsd { 'freebsd' }
	}
	mut out := Section{}
	if raw := s.read_value('terminal.integrated.env.${platform}') {
		if fields := object_fields(&raw) {
			mut env := map[string]string{}
			for key, value in fields {
				// zed does not support substitutions, so this can break env vars
				if !value.contains('$') { env[key] = json2.encode(value.clone()) }
			}
			out.fields['env'] = json_object(&env)
		}
	}
	// TODO: handle arguments
	if value := s.read_string('terminal.integrated.${platform}Exec') {
		out.fields['shell'] = '{"program":' + json2.encode(value) + '}'
	}
	return out
}

pub fn (s &VsCodeSettings) theme_settings_content() Section {
	mut out := Section{}
	fonts := s.read_fonts('editor.fontFamily')
	if primary := fonts.primary { out.fields['buffer_font_family'] = json2.encode(primary) }
	if fonts.fallbacks.len > 0 {
		out.fields['buffer_font_fallbacks'] = json_strings(&fonts.fallbacks)
	}
	put_float(s, mut out, 'buffer_font_size', 'editor.fontSize')
	put_float(s, mut out, 'buffer_font_weight', 'editor.fontWeight')
	return out
}

pub fn (s &VsCodeSettings) workspace_settings_content() Section {
	mut out := Section{}
	put_child(mut out, 'active_pane_modifiers', s.active_pane_modifiers())
	if value := s.read_str('files.autoSave') {
		match value {
			'off' { out.fields['autosave'] = '"off"' }
			'afterDelay' {
				delay := s.read_u64('files.autoSaveDelay') or { 1000 }
				out.fields['autosave'] = '{"after_delay":{"milliseconds":${delay}}}'
			}
			'onFocusChange' { out.fields['autosave'] = '"on_focus_change"' }
			'onWindowChange' { out.fields['autosave'] = '"on_window_change"' }
			else {}
		}
	}
	put_enum(s, mut out, 'confirm_quit', 'window.confirmBeforeClose', {
		'always':       'true'
		'keyboardOnly': 'true'
		'never':        'false'
	})
	// workbench.editor.limit contains "enabled", "value", and "perEditorGroup"
	// our semantics match if those are set to true, some N, and true respectively.
	// we'll ignore "perEditorGroup" for now since we only support a global max
	if enabled := s.read_bool('workbench.editor.limit.enabled') {
		if enabled {
			if count := s.read_usize('workbench.editor.limit.value') {
				if count > 0 { out.fields['max_tabs'] = count.str() }
			}
		}
	}
	for target, key in {
		'restore_on_file_reopen': 'workbench.editor.restoreViewState'
		'reveal_if_open':         'workbench.editor.revealIfOpen'
		'use_system_window_tabs': 'window.nativeTabs'
	} {
		put_bool(s, mut out, target.clone(), key.clone())
	}
	if value := s.read_bool('files.simpleDialog.enable') {
		out.fields['use_system_path_prompts'] = (!value).str()
	}
	if value := s.read_bool('window.nativeFullScreen') {
		out.fields['fullscreen_mode'] = if value { '"native"' } else { '"simple"' }
	}
	if value := s.read_window_title_format() {
		out.fields['window_title_format'] = json2.encode(value)
	}
	put_string(s, mut out, 'window_title_separator', 'window.titleSeparator')
	if value := s.read_bool('window.closeWhenEmpty') {
		out.fields['when_closing_with_no_tabs'] = if value {
			'"close_window"'
		} else {
			'"keep_window_open"'
		}
	}
	return out
}

pub fn (s &VsCodeSettings) active_pane_modifiers() Section {
	if enabled := s.read_bool('accessibility.dimUnfocused.enabled') {
		if enabled {
			if opacity := s.read_f32('accessibility.dimUnfocused.opacity') {
				return Section{
					fields: {
						'inactive_opacity': json2.encode(opacity)
					}
				}
			}
		}
	}
	return Section{}
}
