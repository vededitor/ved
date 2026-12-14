// vtest vflags: -ownership
module uilabel

fn theme() Theme { return Theme{buffer_font_family: 'Mono', element_background: 'panel'} }
fn test_backtick_pairs_byte_ranges_empty_and_unmatched_tail() {
	for plain in ['plain text', 'trailing `backtick'] { assert parse_backtick_spans(&plain) == none }
	input := 'é `λ` and `` then `tail'
	result := parse_backtick_spans(&input) or { panic('missing spans') }
	assert *result.text.get() == 'é λ and  then tail'
	assert result.ranges == [ByteRange{start: 3, end: 5}, ByteRange{start: 10, end: 10}]
	multiple := 'flags `-e` or `-n`'
	spans := parse_backtick_spans(&multiple) or { panic('missing spans') }
	assert spans.ranges == [ByteRange{start: 6, end: 8}, ByteRange{start: 12, end: 14}]
}
fn test_single_line_control_replacement_and_set_text() {
	mut label := new_label('a\nb\rc\td\x00\x7f\u0085').single_line()
	assert *label.borrow_text() == 'a⏎b␍c␉d␀␡\u0085'
	label.set_text('replacement'.to_owned())
	assert *label.borrow_text() == 'replacement'
	plain := new_label('main.rs').single_line()
	assert *plain.borrow_text() == 'main.rs'
}
fn test_flex_style_mut_borrow_and_margin_expansion() {
	mut label := new_label('style').flex_1().flex_none().flex_grow().flex_shrink().flex_shrink_0().text_center().margin(.horizontal, Length{value: 2, unit: .rem})
	{
		mut style := label.style()
		assert (style.flex_basis or { panic('basis') }).unit == .relative
		assert (style.flex_grow or { panic('grow') }) == 1
		assert (style.flex_shrink or { panic('shrink') }) == 0
		style.text_align = .right
	}
	t := theme()
	rendered := label.render(&t)
	assert (rendered.base.refinement.text_align or { panic('align') }) == .right
	assert (rendered.base.refinement.margin_left or { panic('margin') }).value == 2
	assert rendered.base.refinement.margin_top == none
}
fn test_style_delegation_and_render_code_spans() {
	t := theme()
	rendered := new_label('one `two`').size(.small).weight(700).line_height_style(.ui_label).color('accent').strikethrough().italic().alpha(0.5).underline().truncate().truncate_start().truncate_middle().line_clamp(2).buffer_font(&t).inline_code(&t).render_code_spans().render(&t)
	assert rendered.styled && *rendered.text.get() == 'one two'
	assert rendered.highlights[0].range == ByteRange{start: 4, end: 7}
	assert rendered.highlights[0].background_color == 'panel'
	assert *rendered.font_overrides[0].family.get() == 'Mono'
	assert rendered.base.operations.len == 14
	assert rendered.base.operations[11].count == 2
	plain := new_label('unmatched `tail').render_code_spans().render(&t)
	assert !plain.styled && *plain.text.get() == 'unmatched `tail'
}
fn test_previews_and_native_renderer_failure() {
	t := theme()
	view := preview(&t)
	assert view.children.len == 5
	assert view.children[0].children.len == 3 && view.children[2].children.len == 6
	assert scope() == 'Typography' && description().contains('formatting')
	mut failed := false
	MissingRenderer{}.render(new_label('test').render(&t)) or { failed = true }
	assert failed
}
