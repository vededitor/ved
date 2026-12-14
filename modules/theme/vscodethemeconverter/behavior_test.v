// vtest vflags: -ownership
module vscodethemeconverter

fn test_font_styles_and_weight_use_substrings_and_italic_precedence() {
	bold := 'semibold italic oblique'.to_owned()
	assert try_parse_font_weight(&bold)? == 700
	assert try_parse_font_style(&bold)? == .italic
	plain := 'regular'
	assert try_parse_font_weight(&plain) == none
	assert try_parse_font_style(&plain) == none
	oblique := 'oblique underline'
	assert try_parse_font_style(&oblique)? == .oblique
	assert bold == 'semibold italic oblique'
}

fn test_status_defaults_missing_and_empty_present_values() {
	converter := new(VsCodeTheme{ colors: {
		'editor_error.foreground':        '#f00'
		'editor_warning.border':          '#fa0'
		'editor_gutter.added_background': '#0f0'
		'tab.inactive_foreground':        ''
	} }, ThemeMetadata{ name: 'status' }, map[string][]string{})
	status := converter.convert_status_colors()!
	assert status.error? == '#f00'
	assert status.warning_border? == '#fa0'
	assert status.created? == '#0f0'
	assert status.hidden? == ''
	assert status.hint? == '#969696ff'
	assert status.error_background == none
	assert status.conflict == none
}

fn test_theme_colors_reuse_borders_and_fallbacks_without_losing_owners() {
	converter := new(VsCodeTheme{ colors: {
		'panel.border':                '#111'
		'editor.background':           '#222'
		'tab.inactive_background':     '#333'
		'scrollbar_slider.background': '#444'
		'terminal.ansi_bright_cyan':   '#555'
	}, token_colors: [TokenColor{ settings: TokenSettings{ foreground: '#fff' } }] }, ThemeMetadata{ name: 'fallback' }, map[string][]string{})
	colors := converter.convert_theme_colors()!
	assert colors.border? == '#111' && colors.editor_wrap_guide? == '#111'
	assert colors.border_selected? == '#111' && colors.border_disabled? == '#111'
	assert colors.toolbar_background? == '#222' && colors.editor_gutter_background? == '#222'
	assert colors.scrollbar_track_background? == '#222'
	assert colors.tab_active_background? == '#333'
	assert colors.scrollbar_thumb_border? == '#444'
	assert colors.terminal_ansi_bright_cyan? == '#555'
	assert colors.text? == '#fff' && colors.editor_foreground? == '#fff'
	assert colors.element_background == none
	second := converter.convert_theme_colors()!
	assert second.editor_background? == '#222'
}

fn test_explicit_values_override_default_foreground_and_first_unscoped_is_final() {
	converter := new(VsCodeTheme{ colors: {
		'foreground':            ''
		'breadcrumb.background': '#123'
		'tab.active_background': '#456'
	}, token_colors: [TokenColor{}, TokenColor{ settings: TokenSettings{ foreground: '#fff' } }] }, ThemeMetadata{}, map[string][]string{})
	colors := converter.convert_theme_colors()!
	assert colors.text? == ''
	assert colors.editor_foreground == none
	assert colors.toolbar_background? == '#123'
	assert colors.tab_active_background? == '#456'
}

fn test_syntax_weighting_last_tie_and_ordered_fallbacks() {
	converter := new(VsCodeTheme{
		token_colors: [
			TokenColor{ scope: TokenScope{ values: ['comment'] }, settings: TokenSettings{ foreground: '#111' } }
			TokenColor{ scope: TokenScope{ many: true, values: ['constant', 'number'] }, settings: TokenSettings{ foreground: '#222' } }
			TokenColor{ scope: TokenScope{ values: ['comment'] }, settings: TokenSettings{ foreground: '#333' } }
			TokenColor{ scope: TokenScope{ values: ['comment.block.documentation'] }, settings: TokenSettings{ font_style: 'italic' } }
		]
	}, ThemeMetadata{}, map[string][]string{})
	styles := converter.convert_syntax_theme()!
	mut comment := -1
	mut comment_doc := -1
	mut number := -1
	for index in 0 .. styles.len {
		match styles[index].name {
			'comment' { comment = index }
			'comment.doc' { comment_doc = index }
			'number' { number = index }
			else {}
		}
	}
	assert comment >= 0 && comment_doc > comment && number > comment_doc
	assert styles[comment].style.color? == '#333'
	assert styles[comment_doc].style.color? == '#333'
	assert styles[number].style.color? == '#222'
}

fn test_override_exact_many_scope_can_select_style_without_foreground() {
	converter := new(VsCodeTheme{
		token_colors: [
			TokenColor{ scope: TokenScope{ values: ['comment'] }, settings: TokenSettings{ foreground: '#111' } }
			TokenColor{ scope: TokenScope{ many: true, values: ['override', 'chosen'] }, settings: TokenSettings{ background: '#123', font_style: 'bold oblique' } }
		]
	}, ThemeMetadata{}, {
		'comment': ['override', 'chosen']
	})
	styles := converter.convert_syntax_theme()!
	mut found := false
	for index in 0 .. styles.len {
		if styles[index].name == 'comment' {
			found = true
			assert styles[index].style.color == none
			assert styles[index].style.background_color? == '#123'
			assert styles[index].style.font_style? == .oblique
			assert styles[index].style.font_weight? == 700
		}
	}
	assert found
}

fn test_override_empty_style_skips_token_and_one_is_not_many() {
	converter := new(VsCodeTheme{
		token_colors: [
			TokenColor{ scope: TokenScope{ values: ['comment'] }, settings: TokenSettings{ foreground: '#111' } }
			TokenColor{ scope: TokenScope{ many: true, values: ['empty'] } }
		]
	}, ThemeMetadata{}, {
		'comment':     ['empty']
		'comment.doc': ['comment']
	})
	styles := converter.convert_syntax_theme()!
	for index in 0 .. styles.len {
		assert styles[index].name != 'comment'
	}
	assert styles.len == 1
	assert styles[0].name == 'comment.doc'
	assert styles[0].style.color? == '#111'
}

fn test_convert_transfers_name_and_preserves_style_shape() {
	converter := new(VsCodeTheme{}, ThemeMetadata{ name: 'Example'.to_owned(), appearance: .dark }, map[string][]string{})
	content := converter.convert()!
	assert content.name == 'Example' && content.appearance == .dark
	assert content.style.window_background_appearance == 'opaque'
	assert content.style.accents.len == 0 && content.style.players.len == 0
	assert content.style.status.hint? == '#969696ff'
	assert content.style.syntax.len == 0
}
