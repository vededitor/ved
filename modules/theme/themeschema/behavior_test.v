// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module themeschema

import math

fn parse(value string) Hsla { return try_parse_color(&value) or { panic(err) } }
fn close(a f32, b f32) bool { return math.abs(a - b) < f32(0.000001) }

fn test_color_formats_unicode_trimming_and_failures() {
	assert parse('#f00') == Hsla{ h: 0, s: 1, l: 0.5, a: 1 }
	assert parse('#00ff00').h == f32(1) / 3
	assert parse('#0000ff').h == f32(2) / 3
	assert close(parse('#f008').a, f32(136) / 255)
	assert parse(' #fff ') == Hsla{ l: 1, a: 1 }
	assert close(to_rgba(parse('#+f0000')).r, f32(15) / 255)
	for invalid in ['', '#', 'red', '#ff', '#fffff', '##ffffff', '#ggg', '#é00'] {
		if _ := try_parse_color(&invalid) { assert false }
	}
}

fn test_status_fields_and_missing_or_invalid_values() {
	colors := StatusColorsContent{ conflict: '#f00', created: '#0f0', deleted: 'invalid',
		error_border: '#00f', warning: '#fff' }
	value := status_colors_refinement(&colors)
	assert value.conflict or { panic('missing conflict') } == parse('#f00')
	assert value.created or { panic('missing created') } == parse('#0f0')
	assert value.error_border or { panic('missing border') } == parse('#00f')
	assert value.warning or { panic('missing warning') } == parse('#fff')
	assert value.deleted == none && value.hidden == none
	assert colors.conflict or { '' } == '#f00'
}

fn test_explicit_hunk_colors_override_all_fallbacks() {
	colors := ThemeColorsContent{ version_control_added: '#00ff00', version_control_deleted: '#ff0000',
		editor_diff_hunk_added_background: '#112233', editor_diff_hunk_added_hollow_background: '#223344',
		editor_diff_hunk_added_hollow_border: '#334455', editor_diff_hunk_deleted_background: '#445566',
		editor_diff_hunk_deleted_hollow_background: '#556677', editor_diff_hunk_deleted_hollow_border: '#667788' }
	result := theme_colors_refinement(&colors, &StatusColorsRefinement{}, true)
	assert result.editor_diff_hunk_added_background or { panic('missing') } == parse('#112233')
	assert result.editor_diff_hunk_added_hollow_background or { panic('missing') } == parse('#223344')
	assert result.editor_diff_hunk_added_hollow_border or { panic('missing') } == parse('#334455')
	assert result.editor_diff_hunk_deleted_background or { panic('missing') } == parse('#445566')
	assert result.editor_diff_hunk_deleted_hollow_background or { panic('missing') } == parse('#556677')
	assert result.editor_diff_hunk_deleted_hollow_border or { panic('missing') } == parse('#667788')
}

fn test_hunk_fallbacks_use_status_and_multiply_alpha_by_theme_opacity() {
	colors := ThemeColorsContent{ version_control_added: '#0f08' }
	status := StatusColorsRefinement{ created: parse('#fff'), deleted: parse('#f008') }
	for light in [true, false] {
		result := theme_colors_refinement(&colors, &status, light)
		filled := result.editor_diff_hunk_added_background or { panic('missing') }
		hollow := result.editor_diff_hunk_deleted_hollow_background or { panic('missing') }
		border := result.editor_diff_hunk_added_hollow_border or { panic('missing') }
		assert filled.h == f32(1) / 3
		assert close(filled.a, f32(136) / 255 * if light { f32(0.16) } else { f32(0.12) })
		assert close(hollow.a, f32(136) / 255 * if light { f32(0.08) } else { f32(0.06) })
		assert close(border.a, f32(136) / 255 * if light { f32(0.48) } else { f32(0.36) })
	}
	empty := theme_colors_refinement(&ThemeColorsContent{}, &StatusColorsRefinement{}, false)
	assert empty.editor_diff_hunk_added_background == none && empty.editor_diff_hunk_deleted_hollow_border == none
}

fn test_deprecated_fallback_order_distinguishes_absence_and_invalid_text() {
	colors := ThemeColorsContent{ scrollbar_thumb_background: 'bad', deprecated_scrollbar_thumb_background: '#f00',
		version_control_conflict_marker_ours: 'bad', version_control_conflict_ours_background: '#0f0',
		version_control_conflict_theirs_background: '#00f' }
	result := theme_colors_refinement(&colors, &StatusColorsRefinement{}, true)
	assert result.scrollbar_thumb_background or { panic('missing') } == parse('#f00')
	assert result.version_control_conflict_marker_ours == none
	assert result.version_control_conflict_marker_theirs or { panic('missing') } == parse('#00f')
}

fn test_overlay_blending_and_minimap_alpha_caps() {
	colors := ThemeColorsContent{ panel_background: '#0003', element_hover: '#fff4',
		scrollbar_thumb_background: '#ffff', scrollbar_thumb_hover_background: '#fff6',
		minimap_thumb_active_background: '#fffe' }
	result := theme_colors_refinement(&colors, &StatusColorsRefinement{}, false)
	assert (result.panel_overlay_background or { panic('missing') }).a == 1
	hover := result.panel_overlay_hover or { panic('missing') }
	assert hover.a == 1 && close(hover.l, f32(68) / 255)
	assert (result.minimap_thumb_background or { panic('missing') }).a == f32(0.7)
	assert close((result.minimap_thumb_hover_background or { panic('missing') }).a, f32(102) / 255)
	assert close((result.minimap_thumb_active_background or { panic('missing') }).a, f32(238) / 255)
	missing := theme_colors_refinement(&ThemeColorsContent{ panel_background: '#000' }, &StatusColorsRefinement{}, true)
	assert missing.panel_overlay_hover == none
}

fn test_other_fallback_chains_preserve_explicit_overrides() {
	colors := ThemeColorsContent{ border: '#123', search_match_background: '#234',
		editor_document_highlight_read_background: '#345', vim_helix_jump_label_foreground: '#f00' }
	status := StatusColorsRefinement{ modified: parse('#0f0'), ignored: parse('#00f'), error: parse('#fff') }
	result := theme_colors_refinement(&colors, &status, false)
	assert result.pane_group_border == result.border
	assert result.search_active_match_background == result.search_match_background
	assert result.editor_document_highlight_bracket_background == result.editor_document_highlight_read_background
	assert result.vim_yank_background == result.editor_document_highlight_read_background
	assert result.version_control_renamed == status.modified && result.version_control_conflict == status.ignored
	assert result.vim_helix_jump_label_foreground or { panic('missing') } == parse('#f00')
}

fn detached_overrides() SyntaxOverrides {
	style := ThemeStyleContent{ syntax: { 'keyword': HighlightStyleContent{ color: '#f00',
		background_color: 'invalid', font_style: .italic, font_weight: f32(650) } } }
	result := syntax_overrides(&style)
	assert style.syntax.len == 1
	return result
}

fn test_syntax_overrides_own_keys_after_source_drops() {
	value := detached_overrides()
	assert value.entries.len == 1 && value.entries[0].name == 'keyword'
	assert value.entries[0].style.color or { panic('missing') } == parse('#f00')
	assert value.entries[0].style.background_color == none
	assert value.entries[0].style.font_style or { FontStyle.normal } == .italic
	assert value.entries[0].style.font_weight or { f32(0) } == 650
}
