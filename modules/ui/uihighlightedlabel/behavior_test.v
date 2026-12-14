module uihighlightedlabel

import modules.gpui.gpuistyle

fn test_utf8_ranges_join_only_consecutive_indices() {
	text := 'aé🙂z'.clone()
	indices := [0, 1, 3, 7]
	ranges := highlight_ranges(&text, &indices, HighlightStyle{})
	assert ranges.len == 1 && ranges[0].range == ByteRange{ start: 0, end: 8 }
	separate := [3, 0, 7, 7]
	parts := highlight_ranges(&text, &separate, HighlightStyle{})
	assert parts.len == 4
	assert parts[0].range == ByteRange{ start: 3, end: 7 }
	assert parts[2].range == ByteRange{ start: 7, end: 8 }
}

fn test_constructor_validation_ranges_and_borrows() {
	label := from_ranges('é🙂xy'.clone(), [ByteRange{ start: 0, end: 6 },
		ByteRange{ start: 7, end: 8 }])
	assert *label.text() == 'é🙂xy'
	assert *label.highlight_indices() == [0, 2, 7]
	invalid := new_label('é'.clone(), [1])
	assert invalid.highlight_indices().len == 0
	end := new_label('é'.clone(), [2])
	result := end.render(&TextStyle{ font_family: gpuistyle.shared_string(''.clone()) }, &Theme{})
	assert result.highlights[0].range == ByteRange{ start: 2, end: 2 }
}

fn test_single_line_control_replacement_and_offset_mapping() {
	label := new_label('a\tb\nc\rd\x7f'.clone(), [0, 1, 2, 3, 4, 5, 6, 7, 8]).single_line()
	assert *label.text() == 'a␉b⏎c␍d␡'
	assert *label.highlight_indices() == [0, 1, 4, 5, 8, 9, 12, 13, 16]
	for index in *label.highlight_indices() {
		assert is_char_boundary(label.text(), index)
	}
	unicode := new_label('é\t🙂'.clone(), [0, 2, 3, 7]).single_line()
	assert *unicode.text() == 'é␉🙂'
	assert *unicode.highlight_indices() == [0, 2, 5, 9]
	unchanged := new_label('main.rs'.clone(), [0, 5]).single_line()
	assert *unchanged.text() == 'main.rs' && *unchanged.highlight_indices() == [0, 5]
	multiline := new_label('a\nb'.clone(), [0])
	assert *multiline.text() == 'a\nb'
}

fn test_flex_styles_builder_order_and_render_defaults() {
	theme := Theme{ text_accent: ColorValue{ h: 1 }, text_muted: ColorValue{ l: 1 }, buffer_font_family: 'Mono' }
	style := TextStyle{ font_family: gpuistyle.shared_string('UI'.clone()), font_size: gpuistyle.pixels(14), font_weight: 500, line_height: gpuistyle.pixels(21) }
	label := new_label('abcdef'.clone(), [0, 1, 4]).flex_1().flex_shrink_0().color(LabelColor{ kind: .muted })
		.size(.small).weight(700).italic().underline().strikethrough().alpha(0.5)
		.line_height_style(.ui_label).truncate_start().truncate_middle().truncate().buffer_font(&theme).inline_code(&theme)
	rendered := label.render(&style, &theme)
	assert rendered.base.refinement.flex_grow or { f32(-1) } == 1
	assert rendered.base.refinement.flex_shrink or { f32(-1) } == 0
	assert (rendered.base.refinement.flex_basis or { panic('missing basis') }).value == 0
	assert rendered.base.operations[0].name == 'color' && rendered.base.operations[1].text == 'small'
	assert rendered.base.operations.last().name == 'inline_code'
	assert rendered.text_style.font_family.str() == 'UI' && rendered.text_style.font_weight == 500
	assert rendered.text_style.color.l == 1 && rendered.highlights[0].style.color or { ColorValue{} } == ColorValue{ h: 1 }
	assert style.color.l == 0
	flex_result := new_label('x', []int{}).flex_none().flex_grow().flex_shrink().render(&style, &theme)
	assert flex_result.base.refinement.flex_grow or { f32(-1) } == 1
	assert flex_result.base.refinement.flex_shrink or { f32(-1) } == 1
}

fn rendered_from_scope() RenderedLabel {
	label := new_label('retained text'.clone(), [0, 1])
	style := TextStyle{ font_family: gpuistyle.shared_string('owned font'.clone()) }
	return label.render(&style, &Theme{ text_accent: ColorValue{ s: 1 } })
}

fn test_render_output_outlives_inputs_and_previews_cover_every_case() {
	result := rendered_from_scope()
	assert result.text == 'retained text' && result.text_style.font_family.str() == 'owned font'
	assert result.highlights.len == 1
	examples := preview(&TextStyle{ font_family: gpuistyle.shared_string(''.clone()) }, &Theme{})
	assert examples.groups.len == 4
	assert examples.groups[0].examples.len == 2 && examples.groups[1].examples.len == 3
	assert examples.groups[3].examples[0].label.text.contains('⏎')
	assert examples.groups[2].examples[1].title == 'Large'
}

fn test_complete_text_and_highlight_style_records_survive() {
	style := TextStyle{
		font_family:        gpuistyle.shared_string('UI family'.clone())
		font_features:      [gpuistyle.FontFeature{ tag: 'liga'.clone(), value: 0 }]
		font_fallbacks:     [gpuistyle.shared_string('Fallback'.clone())]
		has_font_fallbacks: true
		font_size:          gpuistyle.pixels(17)
		line_height:        gpuistyle.fraction(1.4)
		font_weight:        600
		font_style:         .oblique
		background_color:   gpuistyle.Hsla{ h: 0.1, a: 0.7 }
		underline:          gpuistyle.UnderlineStyle{ thickness: 2, wavy: true, color: gpuistyle.Hsla{ h: 0.2 } }
		strikethrough:      gpuistyle.StrikethroughStyle{ thickness: 3, color: gpuistyle.Hsla{ h: 0.3 } }
		white_space:        .nowrap
		text_overflow:      [gpuistyle.TextOverflow{ kind: .truncate_middle, text: gpuistyle.shared_string('…'.clone()) }]
		text_align:         .right
		line_clamp:         4
	}
	label := new_label('styled'.clone(), [0, 1])
	result := label.render(&style, &Theme{ text: ColorValue{ h: 0.9 } })
	assert result.text_style.color.h == 0.9
	assert result.text_style.font_family.str() == 'UI family'
	assert result.text_style.font_features[0].tag == 'liga' && result.text_style.font_features[0].value == 0
	assert result.text_style.has_font_fallbacks && result.text_style.font_fallbacks[0].str() == 'Fallback'
	assert result.text_style.font_size == style.font_size && result.text_style.line_height == style.line_height
	assert result.text_style.font_weight == 600 && result.text_style.font_style == .oblique
	assert result.text_style.background_color == style.background_color
	assert result.text_style.underline == style.underline && result.text_style.strikethrough == style.strikethrough
	assert result.text_style.white_space == .nowrap && result.text_style.text_align == .right
	assert result.text_style.line_clamp or { 0 } == 4
	assert result.text_style.text_overflow[0].kind == .truncate_middle
	assert result.text_style.text_overflow[0].text.str() == '…'
	highlight_style := HighlightStyle{
		color:            gpuistyle.Hsla{ h: 0.4 }
		font_weight:      700
		font_style:       .italic
		background_color: gpuistyle.Hsla{ h: 0.5 }
		underline:        gpuistyle.UnderlineStyle{ thickness: 1 }
		strikethrough:    gpuistyle.StrikethroughStyle{ thickness: 2 }
		fade_out:         0.6
	}
	text := 'xy'
	indices := [0, 1]
	highlights := highlight_ranges(&text, &indices, highlight_style)
	assert highlights[0].style == highlight_style
}
