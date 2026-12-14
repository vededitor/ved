// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Declarative catalogue emitted by scripts/emit_settings_language.py.
// Field lenses implement the source closures; specialized behavior is separate.

// page_data.rs:9869
pub fn language_indentation_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Indentation'),
		setting(language_setting_9872()),
		setting(language_setting_9892()),
		setting(language_setting_9912()),
		setting(language_setting_9932()),
	]
}

// page_data.rs:9955
pub fn language_wrapping_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Wrapping'),
		setting(language_setting_9958()),
		setting(language_setting_9978()),
		setting(language_setting_9998()),
		setting(language_setting_10018()),
		setting(language_setting_10038()),
		setting(language_setting_10065()),
	]
}

// page_data.rs:10088
pub fn language_indent_guides_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Indent Guides'),
		setting(language_setting_10091()),
		setting(language_setting_10114()),
		setting(language_setting_10137()),
		setting(language_setting_10163()),
		setting(language_setting_10186()),
	]
}

// page_data.rs:10214
pub fn language_formatting_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Formatting'),
		setting(language_setting_10217()),
		setting(language_setting_10244()),
		setting(language_setting_10264()),
		setting(language_setting_10284()),
		setting(language_setting_10307()),
		setting(language_setting_10334()),
		setting(language_setting_10354()),
	]
}

// page_data.rs:10384
pub fn language_autoclose_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Autoclose'),
		setting(language_setting_10387()),
		setting(language_setting_10407()),
		setting(language_setting_10427()),
		setting(language_setting_10447()),
	]
}

// page_data.rs:10471
pub fn language_whitespace_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Whitespace'),
		setting(language_setting_10474()),
		setting(language_setting_10494()),
		setting(language_setting_10521()),
	]
}

// page_data.rs:10551
pub fn language_completions_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Completions'),
		setting(language_setting_10554()),
		setting(language_setting_10574()),
		setting(language_setting_10594()),
		setting(language_setting_10614()),
		setting(language_setting_10637()),
		setting(language_setting_10653()),
		setting(language_setting_10669()),
	]
}

// page_data.rs:10688
pub fn language_inlay_hints_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Inlay Hints'),
		setting(language_setting_10691()),
		setting(language_setting_10711()),
		setting(language_setting_10734()),
		setting(language_setting_10754()),
		setting(language_setting_10777()),
		setting(language_setting_10800()),
		setting(language_setting_10820()),
		setting(language_setting_10843()),
		setting(language_setting_10866()),
	]
}

// page_data.rs:10905
pub fn language_tasks_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Tasks'),
		setting(language_setting_10908()),
		setting(language_setting_10928()),
		setting(language_setting_10955()),
	]
}

// page_data.rs:10978
pub fn language_miscellaneous_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Miscellaneous'),
		setting(language_setting_10981()),
		setting(language_setting_10995()),
		setting(language_setting_11015()),
		setting(language_setting_11042()),
		setting(language_setting_11056()),
		setting(language_setting_11076()),
		setting(language_setting_11096()),
	]
}

// page_data.rs:11113
pub fn language_global_only_miscellaneous_sub_section(_ &PageContext) []SettingsPageItem {
	return [
		setting(language_setting_11115()),
		setting(language_setting_11134()),
		dynamic(DynamicItem{
			source_line:       11157
			discriminant:      language_setting_11158()
			pick_discriminant: language_markdown_width_discriminant
			fields:            [[]SettingItem{}, [language_setting_11191()]]
		}),
		setting(language_setting_11216()),
	]
}

// page_data.rs:11301
pub fn non_editor_lsp_section(_ &PageContext) []SettingsPageItem {
	return [
		section('LSP'),
		setting(language_setting_11304()),
		setting(language_setting_11324()),
		setting(language_setting_11351()),
		setting(language_setting_11371()),
		setting(language_setting_11387()),
		setting(language_setting_11406()),
		setting(language_setting_11420()),
		setting(language_setting_11456()),
		setting(language_setting_11476()),
	]
}

// page_data.rs:11499
pub fn non_editor_lsp_completions_section(_ &PageContext) []SettingsPageItem {
	return [
		section('LSP Completions'),
		setting(language_setting_11502()),
		setting(language_setting_11522()),
		setting(language_setting_11545()),
	]
}

// page_data.rs:11568
pub fn non_editor_debugger_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Debuggers'),
		setting(language_setting_11571()),
	]
}

// page_data.rs:11601
pub fn non_editor_prettier_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Prettier'),
		setting(language_setting_11604()),
		setting(language_setting_11624()),
		setting(language_setting_11644()),
		setting(language_setting_11671()),
	]
}

// page_data.rs:11709
pub fn edit_prediction_language_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Edit Predictions'),
		subpage(SubPageLink{
			source_line: 11712
			title:       'Configure Providers'
			page_type:   .other
			description: "Set up different edit prediction providers in complement to Zed's built-in Zeta model."
			json_path:   'edit_predictions.providers'
			in_json:     false
			files:       user
			renderer:    'render_edit_prediction_setup_page'
		}),
		setting(language_setting_11722()),
		setting(language_setting_11757()),
		setting(language_setting_11777()),
	]
}

// page_data.rs:9872
fn language_setting_9872() SettingItem {
	return SettingItem{
		source_line: 9872
		title:       'Tab Size'
		description: 'How many columns a tab should occupy.'
		field:       SettingField{
			source_line: 9872
			json_path:   'languages.\$(language).tab_size'
			path:        'tab_size'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:9892
fn language_setting_9892() SettingItem {
	return SettingItem{
		source_line: 9892
		title:       'Hard Tabs'
		description: 'Whether to indent lines using tab characters, as opposed to multiple spaces.'
		field:       SettingField{
			source_line: 9892
			json_path:   'languages.\$(language).hard_tabs'
			path:        'hard_tabs'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:9912
fn language_setting_9912() SettingItem {
	return SettingItem{
		source_line: 9912
		title:       'Auto Indent'
		description: 'Controls automatic indentation behavior when typing.'
		field:       SettingField{
			source_line: 9912
			json_path:   'languages.\$(language).auto_indent'
			path:        'auto_indent'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:9932
fn language_setting_9932() SettingItem {
	return SettingItem{
		source_line: 9932
		title:       'Auto Indent On Paste'
		description: 'Whether indentation of pasted content should be adjusted based on the context.'
		field:       SettingField{
			source_line: 9932
			json_path:   'languages.\$(language).auto_indent_on_paste'
			path:        'auto_indent_on_paste'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:9958
fn language_setting_9958() SettingItem {
	return SettingItem{
		source_line: 9958
		title:       'Soft Wrap'
		description: 'How to soft-wrap long lines of text.'
		field:       SettingField{
			source_line: 9958
			json_path:   'languages.\$(language).soft_wrap'
			path:        'soft_wrap'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:9978
fn language_setting_9978() SettingItem {
	return SettingItem{
		source_line: 9978
		title:       'Soft Wrap Indent'
		description: 'How to indent soft-wrapped lines.'
		field:       SettingField{
			source_line: 9978
			json_path:   'languages.\$(language).soft_wrap_indent'
			path:        'soft_wrap_indent'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:9998
fn language_setting_9998() SettingItem {
	return SettingItem{
		source_line: 9998
		title:       'Show Wrap Guides'
		description: 'Show wrap guides in the editor.'
		field:       SettingField{
			source_line: 9998
			json_path:   'languages.\$(language).show_wrap_guides'
			path:        'show_wrap_guides'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10018
fn language_setting_10018() SettingItem {
	return SettingItem{
		source_line: 10018
		title:       'Preferred Line Length'
		description: 'The column at which to soft-wrap lines, for buffers where soft-wrap is enabled.'
		field:       SettingField{
			source_line: 10018
			json_path:   'languages.\$(language).preferred_line_length'
			path:        'preferred_line_length'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10038
fn language_setting_10038() SettingItem {
	return SettingItem{
		source_line: 10038
		title:       'Wrap Guides'
		description: 'Character counts at which to show wrap guides in the editor.'
		field:       SettingField{
			source_line:   10038
			json_path:     'languages.\$(language).wrap_guides'
			path:          'wrap_guides'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:10065
fn language_setting_10065() SettingItem {
	return SettingItem{
		source_line: 10065
		title:       'Allow Rewrap'
		description: 'Controls where the `editor::rewrap` action is allowed for this language.'
		field:       SettingField{
			source_line: 10065
			json_path:   'languages.\$(language).allow_rewrap'
			path:        'allow_rewrap'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10091
fn language_setting_10091() SettingItem {
	return SettingItem{
		source_line: 10091
		title:       'Enabled'
		description: 'Display indent guides in the editor.'
		field:       SettingField{
			source_line: 10091
			json_path:   'languages.\$(language).indent_guides.enabled'
			path:        'indent_guides.enabled'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10114
fn language_setting_10114() SettingItem {
	return SettingItem{
		source_line: 10114
		title:       'Line Width'
		description: 'The width of the indent guides in pixels, between 1 and 10.'
		field:       SettingField{
			source_line: 10114
			json_path:   'languages.\$(language).indent_guides.line_width'
			path:        'indent_guides.line_width'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10137
fn language_setting_10137() SettingItem {
	return SettingItem{
		source_line: 10137
		title:       'Active Line Width'
		description: 'The width of the active indent guide in pixels, between 1 and 10.'
		field:       SettingField{
			source_line: 10137
			json_path:   'languages.\$(language).indent_guides.active_line_width'
			path:        'indent_guides.active_line_width'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10163
fn language_setting_10163() SettingItem {
	return SettingItem{
		source_line: 10163
		title:       'Coloring'
		description: 'Determines how indent guides are colored.'
		field:       SettingField{
			source_line: 10163
			json_path:   'languages.\$(language).indent_guides.coloring'
			path:        'indent_guides.coloring'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10186
fn language_setting_10186() SettingItem {
	return SettingItem{
		source_line: 10186
		title:       'Background Coloring'
		description: 'Determines how indent guide backgrounds are colored.'
		field:       SettingField{
			source_line: 10186
			json_path:   'languages.\$(language).indent_guides.background_coloring'
			path:        'indent_guides.background_coloring'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10217
fn language_setting_10217() SettingItem {
	return SettingItem{
		source_line: 10217
		title:       'Format On Save'
		description: 'On: format the whole buffer.\nOff: do not format.\nModifications: format only lines with unstaged changes; skips formatting when a git diff or LSP range formatting is unavailable.\nModifications If Available: same, but falls back to formatting the whole buffer.'
		field:       SettingField{
			source_line: 10217
			json_path:   'languages.\$(language).format_on_save'
			path:        'format_on_save'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10244
fn language_setting_10244() SettingItem {
	return SettingItem{
		source_line: 10244
		title:       'Remove Trailing Whitespace On Save'
		description: 'Whether or not to remove any trailing whitespace from lines of a buffer before saving it.'
		field:       SettingField{
			source_line: 10244
			json_path:   'languages.\$(language).remove_trailing_whitespace_on_save'
			path:        'remove_trailing_whitespace_on_save'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10264
fn language_setting_10264() SettingItem {
	return SettingItem{
		source_line: 10264
		title:       'Ensure Final Newline On Save'
		description: "Whether or not to ensure there's a single newline at the end of a buffer when saving it."
		field:       SettingField{
			source_line: 10264
			json_path:   'languages.\$(language).ensure_final_newline_on_save'
			path:        'ensure_final_newline_on_save'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10284
fn language_setting_10284() SettingItem {
	return SettingItem{
		source_line: 10284
		title:       'Line Ending'
		description: 'How line endings should be handled for new files and during format and save operations.'
		field:       SettingField{
			source_line: 10284
			json_path:   'languages.\$(language).line_ending'
			path:        'line_ending'
			language:    true
		}
		metadata:    SettingsFieldMetadata{
			should_do_titlecase: false
		}
		files:       user | project
	}
}

// page_data.rs:10307
fn language_setting_10307() SettingItem {
	return SettingItem{
		source_line: 10307
		title:       'Formatter'
		description: 'How to perform a buffer format.'
		field:       SettingField{
			source_line:   10307
			json_path:     'languages.\$(language).formatter'
			path:          'formatter'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:10334
fn language_setting_10334() SettingItem {
	return SettingItem{
		source_line: 10334
		title:       'Use On Type Format'
		description: 'Whether to use additional LSP queries to format (and amend) the code after every "trigger" symbol input, defined by LSP server capabilities'
		field:       SettingField{
			source_line: 10334
			json_path:   'languages.\$(language).use_on_type_format'
			path:        'use_on_type_format'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10354
fn language_setting_10354() SettingItem {
	return SettingItem{
		source_line: 10354
		title:       'Code Actions On Format'
		description: 'Additional code actions to run when formatting.'
		field:       SettingField{
			source_line:   10354
			json_path:     'languages.\$(language).code_actions_on_format'
			path:          'code_actions_on_format'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:10387
fn language_setting_10387() SettingItem {
	return SettingItem{
		source_line: 10387
		title:       'Use Autoclose'
		description: "Whether to automatically type closing characters for you. For example, when you type '(', Zed will automatically add a closing ')' at the correct position."
		field:       SettingField{
			source_line: 10387
			json_path:   'languages.\$(language).use_autoclose'
			path:        'use_autoclose'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10407
fn language_setting_10407() SettingItem {
	return SettingItem{
		source_line: 10407
		title:       'Use Auto Surround'
		description: "Whether to automatically surround text with characters for you. For example, when you select text and type '(', Zed will automatically surround text with ()."
		field:       SettingField{
			source_line: 10407
			json_path:   'languages.\$(language).use_auto_surround'
			path:        'use_auto_surround'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10427
fn language_setting_10427() SettingItem {
	return SettingItem{
		source_line: 10427
		title:       'Always Treat Brackets As Autoclosed'
		description: 'Controls whether the closing characters are always skipped over and auto-removed no matter how they were inserted.'
		field:       SettingField{
			source_line: 10427
			json_path:   'languages.\$(language).always_treat_brackets_as_autoclosed'
			path:        'always_treat_brackets_as_autoclosed'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10447
fn language_setting_10447() SettingItem {
	return SettingItem{
		source_line: 10447
		title:       'JSX Tag Auto Close'
		description: 'Whether to automatically close JSX tags.'
		field:       SettingField{
			source_line: 10447
			json_path:   'languages.\$(language).jsx_tag_auto_close'
			path:        'jsx_tag_auto_close.enabled'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10474
fn language_setting_10474() SettingItem {
	return SettingItem{
		source_line: 10474
		title:       'Show Whitespaces'
		description: 'Whether to show tabs and spaces in the editor.'
		field:       SettingField{
			source_line: 10474
			json_path:   'languages.\$(language).show_whitespaces'
			path:        'show_whitespaces'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10494
fn language_setting_10494() SettingItem {
	return SettingItem{
		source_line: 10494
		title:       'Space Whitespace Indicator'
		description: 'Visible character used to render space characters when show_whitespaces is enabled (default: "•")'
		field:       SettingField{
			source_line:   10494
			json_path:     'languages.\$(language).whitespace_map.space'
			path:          'whitespace_map.space'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:10521
fn language_setting_10521() SettingItem {
	return SettingItem{
		source_line: 10521
		title:       'Tab Whitespace Indicator'
		description: 'Visible character used to render tab characters when show_whitespaces is enabled (default: "→")'
		field:       SettingField{
			source_line:   10521
			json_path:     'languages.\$(language).whitespace_map.tab'
			path:          'whitespace_map.tab'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:10554
fn language_setting_10554() SettingItem {
	return SettingItem{
		source_line: 10554
		title:       'Show Completions On Input'
		description: 'Whether to pop the completions menu while typing in an editor without explicitly requesting it.'
		field:       SettingField{
			source_line: 10554
			json_path:   'languages.\$(language).show_completions_on_input'
			path:        'show_completions_on_input'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10574
fn language_setting_10574() SettingItem {
	return SettingItem{
		source_line: 10574
		title:       'Show Completion Documentation'
		description: 'Whether to display inline and alongside documentation for items in the completions menu.'
		field:       SettingField{
			source_line: 10574
			json_path:   'languages.\$(language).show_completion_documentation'
			path:        'show_completion_documentation'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10594
fn language_setting_10594() SettingItem {
	return SettingItem{
		source_line: 10594
		title:       'Words'
		description: 'Controls how words are completed.'
		field:       SettingField{
			source_line: 10594
			json_path:   'languages.\$(language).completions.words'
			path:        'completions.words'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10614
fn language_setting_10614() SettingItem {
	return SettingItem{
		source_line: 10614
		title:       'Words Min Length'
		description: 'How many characters has to be in the completions query to automatically show the words-based completions.'
		field:       SettingField{
			source_line: 10614
			json_path:   'languages.\$(language).completions.words_min_length'
			path:        'completions.words_min_length'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10637
fn language_setting_10637() SettingItem {
	return SettingItem{
		source_line: 10637
		title:       'Completion Menu Scrollbar'
		description: 'When to show the scrollbar in the completion menu.'
		field:       SettingField{
			source_line: 10637
			json_path:   'editor.completion_menu_scrollbar'
			path:        'editor.completion_menu_scrollbar'
		}
		files:       user
	}
}

// page_data.rs:10653
fn language_setting_10653() SettingItem {
	return SettingItem{
		source_line: 10653
		title:       'Completion Detail Alignment'
		description: 'Whether to align detail text in code completions context menus left or right.'
		field:       SettingField{
			source_line: 10653
			json_path:   'editor.completion_detail_alignment'
			path:        'editor.completion_detail_alignment'
		}
		files:       user
	}
}

// page_data.rs:10669
fn language_setting_10669() SettingItem {
	return SettingItem{
		source_line: 10669
		title:       'Completion Menu Item Kind'
		description: 'How to display the LSP item kind (function, method, variable, etc.) of each entry in the completions menu.'
		field:       SettingField{
			source_line: 10669
			json_path:   'editor.completion_menu_item_kind'
			path:        'editor.completion_menu_item_kind'
		}
		files:       user
	}
}

// page_data.rs:10691
fn language_setting_10691() SettingItem {
	return SettingItem{
		source_line: 10691
		title:       'Enabled'
		description: 'Global switch to toggle hints on and off.'
		field:       SettingField{
			source_line: 10691
			json_path:   'languages.\$(language).inlay_hints.enabled'
			path:        'inlay_hints.enabled'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10711
fn language_setting_10711() SettingItem {
	return SettingItem{
		source_line: 10711
		title:       'Show Value Hints'
		description: 'Global switch to toggle inline values on and off when debugging.'
		field:       SettingField{
			source_line: 10711
			json_path:   'languages.\$(language).inlay_hints.show_value_hints'
			path:        'inlay_hints.show_value_hints'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10734
fn language_setting_10734() SettingItem {
	return SettingItem{
		source_line: 10734
		title:       'Show Type Hints'
		description: 'Whether type hints should be shown.'
		field:       SettingField{
			source_line: 10734
			json_path:   'languages.\$(language).inlay_hints.show_type_hints'
			path:        'inlay_hints.show_type_hints'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10754
fn language_setting_10754() SettingItem {
	return SettingItem{
		source_line: 10754
		title:       'Show Parameter Hints'
		description: 'Whether parameter hints should be shown.'
		field:       SettingField{
			source_line: 10754
			json_path:   'languages.\$(language).inlay_hints.show_parameter_hints'
			path:        'inlay_hints.show_parameter_hints'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10777
fn language_setting_10777() SettingItem {
	return SettingItem{
		source_line: 10777
		title:       'Show Other Hints'
		description: 'Whether other hints should be shown.'
		field:       SettingField{
			source_line: 10777
			json_path:   'languages.\$(language).inlay_hints.show_other_hints'
			path:        'inlay_hints.show_other_hints'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10800
fn language_setting_10800() SettingItem {
	return SettingItem{
		source_line: 10800
		title:       'Show Background'
		description: 'Show a background for inlay hints.'
		field:       SettingField{
			source_line: 10800
			json_path:   'languages.\$(language).inlay_hints.show_background'
			path:        'inlay_hints.show_background'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10820
fn language_setting_10820() SettingItem {
	return SettingItem{
		source_line: 10820
		title:       'Edit Debounce Ms'
		description: 'Whether or not to debounce inlay hints updates after buffer edits (set to 0 to disable debouncing).'
		field:       SettingField{
			source_line: 10820
			json_path:   'languages.\$(language).inlay_hints.edit_debounce_ms'
			path:        'inlay_hints.edit_debounce_ms'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10843
fn language_setting_10843() SettingItem {
	return SettingItem{
		source_line: 10843
		title:       'Scroll Debounce Ms'
		description: 'Whether or not to debounce inlay hints updates after buffer scrolls (set to 0 to disable debouncing).'
		field:       SettingField{
			source_line: 10843
			json_path:   'languages.\$(language).inlay_hints.scroll_debounce_ms'
			path:        'inlay_hints.scroll_debounce_ms'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10866
fn language_setting_10866() SettingItem {
	return SettingItem{
		source_line: 10866
		title:       'Toggle On Modifiers Press'
		description: 'Toggles inlay hints (hides or shows) when the user presses the modifiers specified.'
		field:       SettingField{
			source_line:   10866
			json_path:     'languages.\$(language).inlay_hints.toggle_on_modifiers_press'
			path:          'inlay_hints.toggle_on_modifiers_press'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:10908
fn language_setting_10908() SettingItem {
	return SettingItem{
		source_line: 10908
		title:       'Enabled'
		description: 'Whether tasks are enabled for this language.'
		field:       SettingField{
			source_line: 10908
			json_path:   'languages.\$(language).tasks.enabled'
			path:        'tasks.enabled'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10928
fn language_setting_10928() SettingItem {
	return SettingItem{
		source_line: 10928
		title:       'Variables'
		description: 'Extra task variables to set for a particular language.'
		field:       SettingField{
			source_line:   10928
			json_path:     'languages.\$(language).tasks.variables'
			path:          'tasks.variables'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:10955
fn language_setting_10955() SettingItem {
	return SettingItem{
		source_line: 10955
		title:       'Prefer LSP'
		description: 'Use LSP tasks over Zed language extension tasks.'
		field:       SettingField{
			source_line: 10955
			json_path:   'languages.\$(language).tasks.prefer_lsp'
			path:        'tasks.prefer_lsp'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:10981
fn language_setting_10981() SettingItem {
	return SettingItem{
		source_line: 10981
		title:       'Language Detection'
		description: 'Whether to enable automatic language detection in unsaved buffers.'
		field:       SettingField{
			source_line: 10981
			json_path:   'language_detection'
			path:        'editor.language_detection'
		}
		files:       user
	}
}

// page_data.rs:10995
fn language_setting_10995() SettingItem {
	return SettingItem{
		source_line: 10995
		title:       'Word Diff Enabled'
		description: 'Whether to enable word diff highlighting in the editor. When enabled, changed words within modified lines are highlighted to show exactly what changed.'
		field:       SettingField{
			source_line: 10995
			json_path:   'languages.\$(language).word_diff_enabled'
			path:        'word_diff_enabled'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11015
fn language_setting_11015() SettingItem {
	return SettingItem{
		source_line: 11015
		title:       'Debuggers'
		description: 'Preferred debuggers for this language.'
		field:       SettingField{
			source_line:   11015
			json_path:     'languages.\$(language).debuggers'
			path:          'debuggers'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:11042
fn language_setting_11042() SettingItem {
	return SettingItem{
		source_line: 11042
		title:       'Middle Click Paste'
		description: 'Enable middle-click paste on Linux.'
		field:       SettingField{
			source_line: 11042
			json_path:   'languages.\$(language).editor.middle_click_paste'
			path:        'editor.middle_click_paste'
		}
		files:       user
	}
}

// page_data.rs:11056
fn language_setting_11056() SettingItem {
	return SettingItem{
		source_line: 11056
		title:       'Extend Comment On Newline'
		description: 'Whether to start a new line with a comment when a previous line is a comment as well.'
		field:       SettingField{
			source_line: 11056
			json_path:   'languages.\$(language).extend_comment_on_newline'
			path:        'extend_comment_on_newline'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11076
fn language_setting_11076() SettingItem {
	return SettingItem{
		source_line: 11076
		title:       'Colorize Brackets'
		description: 'Whether to colorize brackets in the editor.'
		field:       SettingField{
			source_line: 11076
			json_path:   'languages.\$(language).colorize_brackets'
			path:        'colorize_brackets'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11096
fn language_setting_11096() SettingItem {
	return SettingItem{
		source_line: 11096
		title:       'Vim/Emacs Modeline Support'
		description: 'Number of lines to search for modelines (set to 0 to disable).'
		field:       SettingField{
			source_line: 11096
			json_path:   'modeline_lines'
			path:        'modeline_lines'
		}
		files:       user | project
	}
}

// page_data.rs:11115
fn language_setting_11115() SettingItem {
	return SettingItem{
		source_line: 11115
		title:       'Image Viewer'
		description: 'The unit for image file sizes.'
		field:       SettingField{
			source_line: 11115
			json_path:   'image_viewer.unit'
			path:        'image_viewer.unit'
		}
		files:       user
	}
}

// page_data.rs:11134
fn language_setting_11134() SettingItem {
	return SettingItem{
		source_line: 11134
		title:       'Open Markdown Files in Preview'
		description: 'Whether to automatically open Markdown files in the preview.'
		field:       SettingField{
			source_line: 11134
			json_path:   'markdown_preview.open_markdown_files_in_preview'
			path:        'markdown_preview.open_markdown_files_in_preview'
		}
		files:       user
	}
}

// page_data.rs:11158
fn language_setting_11158() SettingItem {
	return SettingItem{
		source_line: 11158
		title:       'Limit Markdown Preview Width'
		description: 'Whether to constrain the markdown preview content to a maximum width, centering it when the pane is wider, for optimal readability.'
		field:       SettingField{
			source_line: 11158
			json_path:   'markdown_preview.limit_content_width'
			path:        'markdown_preview.limit_content_width'
		}
		files:       user
	}
}

// page_data.rs:11191
fn language_setting_11191() SettingItem {
	return SettingItem{
		source_line: 11191
		title:       'Max Width'
		description: 'Maximum content width in pixels. Content will be centered when the pane is wider than this value.'
		field:       SettingField{
			source_line: 11191
			json_path:   'markdown_preview.max_width'
			path:        'markdown_preview.max_width'
		}
		files:       user
	}
}

// page_data.rs:11216
fn language_setting_11216() SettingItem {
	return SettingItem{
		source_line: 11216
		title:       'Drop Size Target'
		description: 'Relative size of the drop target in the editor that will open dropped file as a split pane.'
		field:       SettingField{
			source_line: 11216
			json_path:   'drop_target_size'
			path:        'workspace.drop_target_size'
		}
		files:       user
	}
}

// page_data.rs:11235
fn language_setting_11235() SettingItem {
	return SettingItem{
		source_line: 11235
		title:       'Code Lens'
		description: 'Whether and how to display code lenses from language servers.'
		field:       SettingField{
			source_line: 11235
			json_path:   'code_lens'
			path:        'editor.code_lens'
		}
		files:       user
	}
}

// page_data.rs:11250
fn language_setting_11250() SettingItem {
	return SettingItem{
		source_line: 11250
		title:       'LSP Document Colors'
		description: 'How to render LSP color previews in the editor.'
		field:       SettingField{
			source_line: 11250
			json_path:   'lsp_document_colors'
			path:        'editor.lsp_document_colors'
		}
		files:       user
	}
}

// page_data.rs:11304
fn language_setting_11304() SettingItem {
	return SettingItem{
		source_line: 11304
		title:       'Enable Language Server'
		description: 'Whether to use language servers to provide code intelligence.'
		field:       SettingField{
			source_line: 11304
			json_path:   'languages.\$(language).enable_language_server'
			path:        'enable_language_server'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11324
fn language_setting_11324() SettingItem {
	return SettingItem{
		source_line: 11324
		title:       'Language Servers'
		description: 'The list of language servers to use (or disable) for this language.'
		field:       SettingField{
			source_line:   11324
			json_path:     'languages.\$(language).language_servers'
			path:          'language_servers'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:11351
fn language_setting_11351() SettingItem {
	return SettingItem{
		source_line: 11351
		title:       'Linked Edits'
		description: 'Whether to perform linked edits of associated ranges, if the LS supports it. For example, when editing opening <html> tag, the contents of the closing </html> tag will be edited as well.'
		field:       SettingField{
			source_line: 11351
			json_path:   'languages.\$(language).linked_edits'
			path:        'linked_edits'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11371
fn language_setting_11371() SettingItem {
	return SettingItem{
		source_line: 11371
		title:       'Go To Definition Fallback'
		description: 'Whether to follow-up empty Go to definition responses from the language server.'
		field:       SettingField{
			source_line: 11371
			json_path:   'go_to_definition_fallback'
			path:        'editor.go_to_definition_fallback'
		}
		files:       user
	}
}

// page_data.rs:11387
fn language_setting_11387() SettingItem {
	return SettingItem{
		source_line: 11387
		title:       'Go To Definition Scroll Strategy'
		description: 'How to scroll the target into view when navigating to a definition or reference.'
		field:       SettingField{
			source_line: 11387
			json_path:   'go_to_definition_scroll_strategy'
			path:        'editor.go_to_definition_scroll_strategy'
		}
		files:       user
	}
}

// page_data.rs:11406
fn language_setting_11406() SettingItem {
	return SettingItem{
		source_line: 11406
		title:       'LSP Results Location'
		description: 'Where to show LSP results that can contain multiple locations (Go to Definition, Go to Implementation, Find All References).'
		field:       SettingField{
			source_line: 11406
			json_path:   'lsp_results_location'
			path:        'editor.lsp_results_location'
		}
		files:       user
	}
}

// page_data.rs:11420
fn language_setting_11420() SettingItem {
	return SettingItem{
		source_line: 11420
		title:       'Semantic Tokens'
		description: semantic_tokens_description()
		field:       SettingField{
			source_line: 11420
			json_path:   'languages.\$(language).semantic_tokens'
			path:        'project.all_languages.defaults.semantic_tokens'
		}
		files:       user | project
	}
}

// page_data.rs:11456
fn language_setting_11456() SettingItem {
	return SettingItem{
		source_line: 11456
		title:       'LSP Folding Ranges'
		description: 'When enabled, use folding ranges from the language server instead of indent-based folding.'
		field:       SettingField{
			source_line: 11456
			json_path:   'languages.\$(language).document_folding_ranges'
			path:        'document_folding_ranges'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11476
fn language_setting_11476() SettingItem {
	return SettingItem{
		source_line: 11476
		title:       'LSP Document Symbols'
		description: "When enabled, use the language server's document symbols for outlines and breadcrumbs instead of tree-sitter."
		field:       SettingField{
			source_line: 11476
			json_path:   'languages.\$(language).document_symbols'
			path:        'document_symbols'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11502
fn language_setting_11502() SettingItem {
	return SettingItem{
		source_line: 11502
		title:       'Enabled'
		description: 'Whether to fetch LSP completions or not.'
		field:       SettingField{
			source_line: 11502
			json_path:   'languages.\$(language).completions.lsp'
			path:        'completions.lsp'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11522
fn language_setting_11522() SettingItem {
	return SettingItem{
		source_line: 11522
		title:       'Fetch Timeout (milliseconds)'
		description: 'When fetching LSP completions, determines how long to wait for a response of a particular server (set to 0 to wait indefinitely).'
		field:       SettingField{
			source_line: 11522
			json_path:   'languages.\$(language).completions.lsp_fetch_timeout_ms'
			path:        'completions.lsp_fetch_timeout_ms'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11545
fn language_setting_11545() SettingItem {
	return SettingItem{
		source_line: 11545
		title:       'Insert Mode'
		description: 'Controls how LSP completions are inserted.'
		field:       SettingField{
			source_line: 11545
			json_path:   'languages.\$(language).completions.lsp_insert_mode'
			path:        'completions.lsp_insert_mode'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11571
fn language_setting_11571() SettingItem {
	return SettingItem{
		source_line: 11571
		title:       'Debuggers'
		description: 'Preferred debuggers for this language.'
		field:       SettingField{
			source_line:   11571
			json_path:     'languages.\$(language).debuggers'
			path:          'debuggers'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:11604
fn language_setting_11604() SettingItem {
	return SettingItem{
		source_line: 11604
		title:       'Allowed'
		description: 'Enables or disables formatting with Prettier for a given language.'
		field:       SettingField{
			source_line: 11604
			json_path:   'languages.\$(language).prettier.allowed'
			path:        'prettier.allowed'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11624
fn language_setting_11624() SettingItem {
	return SettingItem{
		source_line: 11624
		title:       'Parser'
		description: 'Forces Prettier integration to use a specific parser name when formatting files with the language.'
		field:       SettingField{
			source_line: 11624
			json_path:   'languages.\$(language).prettier.parser'
			path:        'prettier.parser'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11644
fn language_setting_11644() SettingItem {
	return SettingItem{
		source_line: 11644
		title:       'Plugins'
		description: 'Forces Prettier integration to use specific plugins when formatting files with the language.'
		field:       SettingField{
			source_line:   11644
			json_path:     'languages.\$(language).prettier.plugins'
			path:          'prettier.plugins'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:11671
fn language_setting_11671() SettingItem {
	return SettingItem{
		source_line: 11671
		title:       'Options'
		description: 'Default Prettier options, in the format as in package.json section for Prettier.'
		field:       SettingField{
			source_line:   11671
			json_path:     'languages.\$(language).prettier.options'
			path:          'prettier.options'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:11722
fn language_setting_11722() SettingItem {
	return SettingItem{
		source_line: 11722
		title:       'Data Collection'
		description: "Controls whether Zed may collect training data when using Zed's Edit Predictions. Data is only collected for files in projects detected as open source. The default value uses the preference previously set via the status-bar toggle, or false if no preference has been stored."
		field:       SettingField{
			source_line:           11722
			json_path:             'edit_predictions.allow_data_collection'
			path:                  'project.all_languages.edit_predictions.allow_data_collection'
			organization_override: edit_prediction_data_collection_organization_override
		}
		files:       user
	}
}

// page_data.rs:11757
fn language_setting_11757() SettingItem {
	return SettingItem{
		source_line: 11757
		title:       'Show Edit Predictions'
		description: 'Controls whether edit predictions are shown immediately or manually.'
		field:       SettingField{
			source_line: 11757
			json_path:   'languages.\$(language).show_edit_predictions'
			path:        'show_edit_predictions'
			language:    true
		}
		files:       user | project
	}
}

// page_data.rs:11777
fn language_setting_11777() SettingItem {
	return SettingItem{
		source_line: 11777
		title:       'Disable in Language Scopes'
		description: 'Disable edit predictions in these language scopes, such as "comment" and "string". Use "..." to add scopes without repeating the inherited list.'
		field:       SettingField{
			source_line:   11777
			json_path:     'languages.\$(language).edit_predictions_disabled_in'
			path:          'edit_predictions_disabled_in'
			language:      true
			unimplemented: true
		}
		files:       user | project
	}
}
