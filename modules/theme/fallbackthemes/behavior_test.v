// vtest vflags: -ownership
module fallbackthemes

import modules.theme.defaultcolors
import sync.arc

fn test_missing_status_backgrounds_use_foreground_opacity() {
	color := defaultcolors.Hsla{h: 0.2, s: 0.5, l: 0.3, a: 0.8}
	custom := defaultcolors.Hsla{h: 0.1, a: 0.9}
	mut status := StatusColorsRefinement{deleted: color, created: color,
		modified: color, conflict: color, error: color, hidden: color,
		created_background: custom, hint: color}
	apply_status_color_defaults(mut status)
	assert status.deleted_background?.a == f32(0.2)
	assert status.modified_background?.a == f32(0.2)
	assert status.conflict_background?.a == f32(0.2)
	assert status.error_background?.a == f32(0.2)
	assert status.hidden_background?.a == f32(0.2)
	assert status.created_background? == custom
	assert status.hint_background == none
	mut empty := StatusColorsRefinement{}
	apply_status_color_defaults(mut empty)
	assert empty.deleted_background == none
}

fn test_selection_defaults_preserve_existing_and_translucent_colors() {
	player := PlayerColors{colors: [PlayerColor{selection: defaultcolors.Hsla{h: 0.5, a: 1}}]}
	mut colors := ThemeColorsRefinement{}
	apply_theme_color_defaults(mut colors, &player)
	assert colors.element_selection_background?.a == f32(0.25)
	translucent := PlayerColors{colors: [PlayerColor{selection: defaultcolors.Hsla{a: 0.6}}]}
	apply_theme_color_defaults(mut colors, &translucent)
	assert colors.element_selection_background?.a == f32(0.25)
	mut unset := ThemeColorsRefinement{}
	apply_theme_color_defaults(mut unset, &translucent)
	assert unset.element_selection_background?.a == f32(0.6)
}

fn test_complete_fallback_family_and_shared_syntax() {
	family := zed_default_themes()
	assert family.id == 'zed-default' && family.name == 'Zed Default'
	assert family.author == '' && family.themes.len == 1
	theme := &family.themes[0]
	assert theme.name == 'One Dark' && theme.id == 'one_dark'
	assert theme.appearance == .dark
	assert theme.styles.player.colors.len == 8
	assert theme.styles.accents.get().len == 7
	assert theme.styles.colors.background == hsla(215.0 / 360.0, 0.12, 0.15, 1)
	assert theme.styles.colors.editor_code_lens_foreground == none
	assert theme.styles.colors.version_control_word_added.a == f32(0.35)
	assert theme.styles.colors.version_control_word_deleted.a == f32(0.8)
	assert theme.styles.colors.vim_normal_background.a == 0
	assert theme.styles.syntax.get().highlights.len == 43
	copy := theme.styles.syntax.clone()
	assert arc.ptr_eq(&copy, &theme.styles.syntax)
	assert copy.strong_count() == 2
	assert copy.get().highlights[7].style.font_style? == .italic
	assert copy.get().highlights[8].style.font_weight? == 700
}

fn make_weak_syntax() arc.Weak[SyntaxTheme] {
	theme := zed_default_dark()
	return theme.styles.syntax.downgrade()
}

fn test_theme_drop_releases_shared_syntax_owner() {
	weak := make_weak_syntax()
	assert weak.upgrade() == none
}
