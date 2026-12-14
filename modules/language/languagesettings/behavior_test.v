// vtest vflags: -ownership
module languagesettings

import sync.arc

fn test_server_selection_and_hint_visibility() {
	configured := [ConfiguredLanguageServer{name: 'b'}, ConfiguredLanguageServer{name: 'x', disabled: true}, ConfiguredLanguageServer{name: '...'}, ConfiguredLanguageServer{name: 'b'}]
	available := ['a', 'b', 'x', 'c']
	assert resolve_language_servers(&configured, &available) == ['b', 'a', 'c', 'b']
	hints := InlayHintSettings{show_type_hints: true, show_other_hints: true}
	assert hints.enabled_inlay_hint_kinds() == [.type_hint, .other]
	guide := IndentGuideSettings{line_width: 0, active_line_width: 55, coloring: 'fixed'}
	assert (guide.visible_line_width(false) or { 0 }) == 1
	assert (guide.visible_line_width(true) or { 0 }) == 10
	disabled := IndentGuideSettings{coloring: 'disabled'}
	assert disabled.visible_line_width(false) == none
}

fn test_modeline_and_editorconfig_merge_rules() {
	mut settings := LanguageSettings{tab_size: 4, preferred_line_length: 80, show_whitespaces: .all, remove_trailing_whitespace_on_save: false}
	modeline := ModelineSettings{tab_size: 8, hard_tabs: true, auto_indent: false, show_trailing_whitespace: false, ensure_final_newline: true}
	merge_with_modeline(mut settings, &modeline)
	assert settings.tab_size == 8 && settings.hard_tabs
	assert settings.show_whitespaces == .all
	assert settings.auto_indent == .none && settings.ensure_final_newline_on_save
	properties := EditorconfigProperties{values: {'indent_size': 'tab'.to_owned(), 'tab_width': '3'.to_owned(), 'indent_style': 'space'.to_owned(), 'max_line_length': 'off'.to_owned(), 'trim_trailing_whitespace': 'true'.to_owned(), 'insert_final_newline': 'false'.to_owned(), 'end_of_line': 'crlf'.to_owned()}}
	merge_with_editorconfig(mut settings, &properties)
	merge_with_editorconfig(mut settings, &properties)
	assert properties.values['tab_width'] == '3'
	assert settings.tab_size == 3 && !settings.hard_tabs
	assert settings.preferred_line_length == 80
	assert !settings.remove_trailing_whitespace_on_save
	assert !settings.ensure_final_newline_on_save && settings.line_ending == .enforce_crlf
}

fn test_settings_merges_and_file_globs() {
	content := SettingsContent{defaults: LanguageSettings{tab_size: 4, show_edit_predictions: true}, languages: {'Rust': LanguageSettingsPatch{tab_size: 2, debuggers: ['native']}}, file_types: {'Rust': ['*.rs', '[', 'config.*']}, disabled_globs: ['secret/**', '~/private/**'], home_directory: '/home/u'}
	settings := from_settings(&content)
	assert settings.defaults.get().tab_size == 4
	assert settings.languages['Rust'].get().tab_size == 2
	assert settings.languages['Rust'].get().debuggers == ['native']
	assert settings.file_types['Rust'].patterns == ['*.rs', '[', 'config.*']
	path := 'src/main.rs'
	assert settings.file_types['Rust'].is_match(&path)
	secret := File{path: 'secret/key'}
	local := File{path: 'key', absolute_path: '/home/u/private/key'}
	remote := File{path: 'key'}
	assert !settings.edit_predictions_enabled_for_file(&secret)
	assert !settings.edit_predictions_enabled_for_file(&local)
	assert settings.edit_predictions_enabled_for_file(&remote)
	for path_case in ['C:/work/file', r'C:\work\file', '//server/share', r'\\server\share', r'\/server/share', r'\\?\C:', r'\\?\C:relative', r'\\?\', r'\\?\UNC\', r'\\?\UNC\server\share', r'\\?\name', r'\\.\', r'\\.\COM1', '//./COM1'] {
		assert path_is_absolute_for_platform(&path_case, true), path_case
	}
	for path_case in ['', 'C:', 'C:relative', '/rooted', r'\rooted', '//', '//server', '//server/', '//server//share', '///share', '1:/file'] {
		assert !path_is_absolute_for_platform(&path_case, true), path_case
	}
	for path_case in ['/', '/rooted', '//server', r'/literal\name'] {
		assert path_is_absolute_for_platform(&path_case, false), path_case
	}
	for path_case in ['', 'relative', 'C:/work/file', r'\rooted', r'\\server\share', r'literal\name'] {
		assert !path_is_absolute_for_platform(&path_case, false), path_case
	}
	drive_glob := 'C:/work/**'
	compiled_drive := compile_glob(&drive_glob) or { panic(err) }
	$if windows { assert compiled_drive.is_absolute } $else { assert !compiled_drive.is_absolute }
}

fn test_cached_owners_and_modeline_copy_on_write() {
	base := arc.new(LanguageSettings{tab_size: 4, show_edit_predictions: true})
	all := AllLanguageSettings{defaults: base.clone()}
	cx := SettingsContext{global: all}
	buffer := Buffer{language: 'Rust', resolved_settings: [base.clone()], modeline: ModelineSettings{tab_size: 8}}
	cached := for_buffer(&buffer, &cx)
	assert arc.ptr_eq(&cached, &base)
	uncached := resolve_uncached(&buffer, none, &cx)
	assert uncached.get().tab_size == 8
	assert base.get().tab_size == 4
	assert !arc.ptr_eq(&uncached, &base)
}

fn test_editorconfig_scope_and_prediction_debounce() {
	all := AllLanguageSettings{defaults: arc.new(LanguageSettings{tab_size: 4}), edit_predictions: EditPredictionSettings{provider: .mercury, copilot: CopilotEditPredictionSettings{prediction_debounce: 50}, mercury: MercuryEditPredictionSettings{prediction_debounce: 75}}}
	cx := SettingsContext{global: all.clone(), editorconfig: {'7:a.rs': EditorconfigProperties{values: {'indent_size': '6'}}}}
	file := File{worktree_id: 7, path: 'a.rs'}
	resolved := all.language(file, none, &cx)
	assert resolved.get().tab_size == 6
	assert all.defaults.get().tab_size == 4
	name := 'zed-predict'
	assert all.edit_predictions.debounce_for_delegate(&name) == 75
	assert all.edit_predictions.debounce_for(.copilot) == 50
	assert all.edit_predictions.debounce_for(.ollama) == 0
	custom := EditPredictionSettings{ollama: OpenAiCompatibleEditPredictionSettings{model: 'owned model'.to_owned(), api_url: 'owned endpoint'.to_owned(), prediction_debounce: 23}, open_ai_compatible_api: OpenAiCompatibleEditPredictionSettings{model: 'other model'.to_owned(), api_url: 'other endpoint'.to_owned(), prediction_debounce: 47}}
	assert custom.debounce_for(.ollama) == 23 && custom.debounce_for(.ollama) == 23
	assert custom.debounce_for(.open_ai_compatible_api) == 47 && custom.debounce_for(.open_ai_compatible_api) == 47
}

fn test_nested_patch_inheritance_and_json_options() {
    mut settings := LanguageSettings{tab_size: 4, edit_predictions_disabled_in: ['comment', 'string'], prettier: PrettierSettings{allowed: true, plugins: ['a'], options: {'nested': '{"a":1,"b":2}'}}, inlay_hints: InlayHintSettings{enabled: true, show_type_hints: true}, code_actions_on_format: {'existing': true}}
    patch := LanguageSettingsPatch{edit_predictions_disabled_in: ['custom', '...', 'comment'], prettier: PrettierSettingsPatch{plugins: ['a','b'], options: {'nested': '{"b":3,"c":4}'}}, inlay_hints: InlayHintSettingsPatch{show_type_hints: false}, code_actions_on_format: {'new': false}}
    patch.apply(mut settings)
    assert settings.edit_predictions_disabled_in == ['custom','comment','string']
    assert settings.prettier.allowed && settings.prettier.plugins == ['a','b']
    assert settings.prettier.options['nested'] == '{"a":1,"b":3,"c":4}'
    assert settings.inlay_hints.enabled && !settings.inlay_hints.show_type_hints
    assert settings.code_actions_on_format['existing'] && !settings.code_actions_on_format['new']
}
