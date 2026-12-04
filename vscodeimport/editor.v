// SPDX-License-Identifier: GPL-3.0-or-later
module vscodeimport

pub fn (s &VsCodeSettings) agent_settings_content() Section {
	mut out := Section{}
	put_bool(s, mut out, 'enabled', 'chat.agent.enabled')
	put_bool(s, mut out, 'button', 'chat.agent.enabled')
	return out
}

pub fn (s &VsCodeSettings) editor_settings_content() Section {
	mut out := Section{}
	for target, key in {
		'auto_signature_help':             'editor.parameterHints.enabled'
		'language_detection':              'workbench.editor.languageDetection'
		'hover_popover_enabled':           'editor.hover.enabled'
		'hover_popover_sticky':            'editor.hover.sticky'
		'lsp_document_links':              'editor.links'
		'rounded_selection':               'editor.roundedSelection'
		'mouse_wheel_zoom':                'editor.mouseWheelZoom'
		'selection_highlight':             'editor.selectionHighlight'
		'show_signature_help_after_edits': 'editor.parameterHints.enabled'
		'use_smartcase_search':            'search.smartCase'
	} {
		put_bool(s, mut out, target.clone(), key.clone())
	}
	for target, key in {
		'fast_scroll_sensitivity': 'editor.fastScrollSensitivity'
		'scroll_sensitivity':      'editor.mouseWheelScrollSensitivity'
		'vertical_scroll_margin':  'editor.cursorSurroundingLines'
	} {
		put_float(s, mut out, target.clone(), key.clone())
	}
	put_uint(s, mut out, 'hover_popover_delay', 'editor.hover.delay', false, false)
	put_uint(s, mut out, 'hover_popover_hiding_delay', 'editor.hover.hidingDelay', false, false)
	put_enum(s, mut out, 'cursor_blink', 'editor.cursorBlinking', {
		'blink':  'true'
		'phase':  'true'
		'expand': 'true'
		'smooth': 'true'
		'solid':  'false'
	})
	put_enum(s, mut out, 'cursor_shape', 'editor.cursorStyle', {
		'block':          '"block"'
		'block-outline':  '"hollow"'
		'line':           '"bar"'
		'line-thin':      '"bar"'
		'underline':      '"underline"'
		'underline-thin': '"underline"'
	})
	put_enum(s, mut out, 'current_line_highlight', 'editor.renderLineHighlight', {
		'gutter': '"gutter"'
		'line':   '"line"'
		'all':    '"all"'
	})
	put_enum(s, mut out, 'multi_cursor_modifier', 'editor.multiCursorModifier', {
		'ctrlCmd': '"cmd_or_ctrl"'
		'alt':     '"alt"'
	})
	put_enum(s, mut out, 'relative_line_numbers', 'editor.lineNumbers', {
		'relative': '"enabled"'
	})
	put_enum(s, mut out, 'seed_search_query_from_cursor', 'editor.find.seedSearchStringFromSelection', {
		'always':    '"always"'
		'selection': '"selection"'
		'never':     '"never"'
	})
	put_child(mut out, 'sticky_scroll', s.sticky_scroll_content())
	put_child(mut out, 'gutter', s.gutter_content())
	put_child(mut out, 'minimap', s.minimap_content())
	put_child(mut out, 'scrollbar', s.scrollbar_content())
	put_child(mut out, 'search', s.search_content())
	return out
}

pub fn (s &VsCodeSettings) sticky_scroll_content() Section {
	mut out := Section{}
	put_bool(s, mut out, 'enabled', 'editor.stickyScroll.enabled')
	return out
}

pub fn (s &VsCodeSettings) gutter_content() Section {
	mut out := Section{}
	put_enum(s, mut out, 'line_numbers', 'editor.lineNumbers', {
		'on':       'true'
		'relative': 'true'
		'off':      'false'
	})
	put_enum(s, mut out, 'folds', 'editor.showFoldingControls', {
		'always':    'true'
		'mouseover': 'true'
		'never':     'false'
	})
	return out
}

pub fn (s &VsCodeSettings) scrollbar_content() Section {
	mut axes := Section{}
	for target, key in {
		'horizontal': 'editor.scrollbar.horizontal'
		'vertical':   'editor.scrollbar.vertical'
	} {
		put_enum(s, mut axes, target.clone(), key.clone(), {
			'auto':    'true'
			'visible': 'true'
			'hidden':  'false'
		})
	}
	mut out := Section{}
	put_child(mut out, 'axes', axes)
	return out
}

pub fn (s &VsCodeSettings) search_content() Section {
	mut out := Section{}
	put_bool(s, mut out, 'include_ignored', 'search.useIgnoreFiles')
	put_bool(s, mut out, 'search_on_type', 'search.searchOnType')
	return out
}

pub fn (s &VsCodeSettings) minimap_content() Section {
	enabled := s.read_bool('editor.minimap.enabled') or { true }
	autohide := s.read_bool('editor.minimap.autohide') or { false }
	mut out := Section{
		fields: {
			'show': if !enabled {
				'"never"'
			} else if autohide {
				'"auto"'
			} else {
				'"always"'
			}
		}
	}
	put_enum(s, mut out, 'thumb', 'editor.minimap.showSlider', {
		'always':    '"always"'
		'mouseover': '"hover"'
	})
	put_uint(s, mut out, 'max_width_columns', 'editor.minimap.maxColumn', true, true)
	return out
}

pub fn (s &VsCodeSettings) default_language_settings_content() Section {
	mut out := Section{}
	for target, key in {
		'auto_indent_on_paste':               'editor.formatOnPaste'
		'ensure_final_newline_on_save':       'files.insertFinalNewline'
		'linked_edits':                       'editor.linkedEditing'
		'remove_trailing_whitespace_on_save': 'editor.trimAutoWhitespace'
		'colorize_brackets':                  'editor.bracketPairColorization.enabled'
		'show_completions_on_input':          'editor.suggestOnTriggerCharacters'
		'show_edit_predictions':              'editor.inlineSuggest.enabled'
		'use_on_type_format':                 'editor.formatOnType'
	} {
		put_bool(s, mut out, target.clone(), key.clone())
	}
	put_enum(s, mut out, 'soft_wrap_indent', 'editor.wrappingIndent', {
		'none':       '"none"'
		'same':       '"same"'
		'indent':     '"extra_one"'
		'deepIndent': '"extra_two"'
	})
	put_enum(s, mut out, 'line_ending', 'files.eol', {
		'\n':   '"prefer_lf"'
		'\r\n': '"prefer_crlf"'
		'auto': '"detect"'
	})
	put_enum(s, mut out, 'soft_wrap', 'editor.wordWrap', {
		'on':             '"editor_width"'
		'wordWrapColumn': '"preferred_line_length"'
		'bounded':        '"bounded"'
		'off':            '"none"'
	})
	put_enum(s, mut out, 'use_auto_surround', 'editor.autoSurround', {
		'languageDefined': 'true'
		'quotes':          'true'
		'brackets':        'true'
		'never':           'false'
	})
	if value := s.read_bool('editor.insertSpaces') { out.fields['hard_tabs'] = (!value).str() }
	if value := s.read_bool('editor.semanticHighlighting.enabled') {
		out.fields['semantic_tokens'] = if value { '"full"' } else { '"off"' }
	}
	if value := s.read_bool('editor.suggest.showWords') {
		out.fields['completions'] = '{"words":' + if value { '"enabled"}' } else { '"disabled"}' }
	}
	if value := s.read_bool('editor.guides.indentation') {
		out.fields['indent_guides'] = '{"enabled":${value}}'
	}
	// In VS Code, `editor.formatOnSaveMode` only applies when `editor.formatOnSave` is enabled.
	if enabled := s.read_bool('editor.formatOnSave') {
		mode := s.read_str('editor.formatOnSaveMode') or { '' }
		out.fields['format_on_save'] = if !enabled {
			'"off"'
		} else if mode == 'modificationsIfAvailable' {
			'"modifications_if_available"'
		} else if mode == 'modifications' {
			'"modifications"'
		} else {
			'"on"'
		}
	}
	if value := s.read_str('editor.renderWhitespace') {
		out.fields['show_whitespaces'] = match value {
			'boundary' { '"boundary"' }
			'trailing' { '"trailing"' }
			'selection' { '"selection"' }
			'all' { '"all"' }
			else { '"none"' }
		}
	}
	put_uint(s, mut out, 'preferred_line_length', 'editor.wordWrapColumn', false, true)
	put_uint(s, mut out, 'tab_size', 'editor.tabSize', true, true)
	if raw := s.read_value('editor.rulers') {
		if numbers := uint_array(&raw) { out.fields['wrap_guides'] = '[' + numbers.join(',') + ']' }
	}
	return out
}
