// vtest vflags: -ownership
module uilabellike

fn test_style_order_and_consuming_children() {
	theme := Theme{text: Rgba{a: 0.8}, muted: Rgba{r: 0.2, a: 0.25}, ui_font_weight: 450}
	view := new().child('owned'.to_owned()).truncate().truncate_start().truncate_middle().alpha(0.5).underline().render(&theme)
	assert view.children == ['owned']
	assert view.style.overflow == .ellipsis_middle
	assert view.color.a == f32(0.4)
	assert view.font_weight == 450
	assert view.whitespace_nowrap && view.min_width_zero && view.overflow_x_hidden
	underline_value := view.underline or { panic('underline missing') }
	assert underline_value.color.a == f32(0.1) && underline_value.thickness == 1 && !underline_value.wavy
	transparent := new().alpha(-2).render(&theme)
	opaque := new().alpha(2).render(&theme)
	rounded := new().alpha(1e-9).render(&theme)
	assert transparent.color.a == 0
	assert opaque.color.a == f32(0.8)
	assert rounded.color.a == 0
}
fn test_fonts_sizes_and_clamp() {
	theme := Theme{buffer_font_family: 'buffer'.to_owned(), buffer_font_weight: 600, ui_font_weight: 450}
	view := new().size(LabelSize{kind: .custom, rems: 1.75}).line_height_style(.ui_label).buffer_font(&theme).line_clamp(2).italic().strikethrough().render(&theme)
	assert view.style.font_family == 'buffer'
	assert view.font_weight == 600 && view.font_size == 1.75 && view.line_height == 1
	assert view.italic && view.strikethrough
	assert view.style.line_clamp == ?int(2)
	assert view.style.overflow == .ellipsis_end
	code := new().inline_code(&theme).render(&theme)
	assert code.style.font_family == 'buffer'
	assert code.font_weight == 450
	assert code.style.padding_x == 0.125
}
fn test_all_presets_and_mutable_style_borrow() {
	theme := Theme{}
	mut label := default_label()
	label.style().padding_x = 2
	label.extend(['one'.to_owned(), 'two'.to_owned()])
	view := label.margin(1, 2, 3, 4).render(&theme)
	assert view.style.padding_x == 2 && view.style.margins == [f32(1), 2, 3, 4]!
	assert view.children.len == 2
	previews := preview(&theme)
	assert previews.len == 17
	assert previews[3].name == 'XSmall'
	assert previews[3].label.children == ['Extra small size']
	assert name() == 'LabelLike' && scope() == 'Typography'
	assert description().len > 0
}
