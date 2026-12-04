// SPDX-License-Identifier: GPL-3.0-or-later
module codecontextmenus

fn test_label_split_retains_prefix_and_cross_boundary_styles() {
	text := '&some_str: String'
	color := Color{ h: 0, s: 1, l: 0.5, a: 1 }
	colored := HighlightStyle{ color: color, fade_out: f32(0.5) }
	parts := split_completion_label(&text, &ByteRange{ start: 1, end: 9 }, &[Highlight{ range: ByteRange{ start: 11, end: 17 }, style: colored }])
	assert parts.main_text == '&some_str' && parts.suffix_text == ': String'
	assert parts.main_highlights.len == 0
	assert parts.suffix_highlights == [Highlight{ range: ByteRange{ start: 2, end: 8 }, style: colored }]
	full := 'await.as_deref_mut(&mut self)'
	bold := HighlightStyle{ font_weight: f32(700) }
	spanning := split_completion_label(&full, &ByteRange{ start: 6, end: 18 }, &[Highlight{ range: ByteRange{ start: 0, end: 29 }, style: bold }])
	assert spanning.main_text == 'await.as_deref_mut' && spanning.suffix_text == '(&mut self)'
	assert spanning.main_highlights == [Highlight{ range: ByteRange{ end: 18 }, style: bold }]
	assert spanning.suffix_highlights == [Highlight{ range: ByteRange{ end: 11 }, style: bold }]
}

fn test_label_split_unfades_only_uncolored_suffix_and_owns_text() {
	text := 'item detail'.repeat(2)
	faded := HighlightStyle{ fade_out: f32(0.35), font_style: .italic, underline: DecorationStyle{ thickness: 1, wavy: true } }
	parts := split_completion_label(&text, &ByteRange{ end: 4 }, &[Highlight{ range: ByteRange{ start: 2, end: 11 }, style: faded }])
	assert (parts.main_highlights[0].style.fade_out or { panic('missing fade') }) == f32(0.35)
	assert parts.suffix_highlights[0].style.fade_out == none
	assert (parts.suffix_highlights[0].style.font_style or { panic('missing style') }) == .italic
	assert parts.suffix_highlights[0].style.underline == faded.underline
	cloned := parts.clone()
	drop_owned(parts)
	assert cloned.main_text == 'item' && cloned.suffix_text == ' detailitem detail'
	unicode := 'é🙂tail'
	u := split_completion_label(&unicode, &ByteRange{ start: 2, end: 6 }, &[]Highlight{})
	assert u.main_text == 'é🙂' && u.suffix_text == 'tail'
}

fn test_completion_badge_unknown_and_parent_style_fallback() {
	color := Color{ h: 0.5, s: 1, l: 0.4, a: 1 }
	mut syntax := {
		'function': HighlightStyle{ color: color }
	}
	method := render_completion_kind_letter(2, 7, &syntax)
	assert method.has_content && method.item_ix == 7 && method.id == 'completion-kind'
	assert method.tooltip == 'Method' && method.letter == 'm' && (method.color or { panic('missing color') }) == color
	assert method.flex_none && method.text_center && method.text_size_px == 11 && method.line_height_px == 14
	syntax['function.method'] = HighlightStyle{ font_weight: f32(700) }
	present_without_color := render_completion_kind_letter(2, 8, &syntax)
	assert present_without_color.color == none
	unknown := render_completion_kind_letter(255, 9, &syntax)
	assert !unknown.has_content && unknown.id == '' && unknown.tooltip == ''
	assert !render_completion_kind_letter(none, 0, &syntax).has_content
	assert completion_kind_name(0) == 'Unknown'
	assert completion_kind_name(25) == 'Type Parameter'
	assert (completion_kind_letter(19) or { panic('missing letter') }) == 'D'
	assert (completion_kind_highlight_name(20) or { panic('missing highlight') }) == 'variant'
	assert completion_kind_highlight_name(1) == none
}

fn test_exact_case_match_uses_byte_positions_and_stops_at_stale_position() {
	query := 'é🙂z'
	candidate := StringMatch{ string: 'Éé🙂Zz', positions: [2, 4, 8] }
	assert exact_case_match_count(&query, &candidate) == 2
	short := 'é'
	assert exact_case_match_count(&short, &candidate) == 1
	empty := ''
	assert exact_case_match_count(&empty, &candidate) == 0
	// A non-boundary entry stays at peek(), so later entries are not consumed.
	stale := StringMatch{ string: 'éz', positions: [1, 2] }
	assert exact_case_match_count(&query, &stale) == 0
	ascii := 'AbC'
	assert exact_case_match_count(&ascii, &StringMatch{
		string:    'a_b_C'
		positions: [
			0,
			2,
			4,
		]
	}) == 2
}
