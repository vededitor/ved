module languagebuffer

fn test_public_text_views_clip_utf8_ranges_and_read_scalar_bytes() {
	text := TextSnapshot{content: shared_text('aé🙂z'.to_owned()), base_text: shared_text('')}
	whole := text.borrow_bytes()
	assert whole.len() == 8
	assert whole.at(0) == `a`
	assert whole.at(7) == `z`
	view := text.borrow_range(OffsetRange{2, 5})
	assert view.to_owned() == 'é🙂'
	assert view.len() == 6
	assert view.at(0) == u8(0xc3)
	assert view.at(5) == u8(0x82)
	assert text.borrow_range(OffsetRange{-5, -1}).len() == 0
	assert text.borrow_range(OffsetRange{100, 200}).len() == 0
	assert text.borrow_range(OffsetRange{6, 2}).len() == 0
}

fn copied_text_from_scoped_view() string {
	text := TextSnapshot{content: shared_text('retained'.to_owned()), base_text: shared_text('')}
	view := text.borrow_range(OffsetRange{0, 8})
	return view.to_owned()
}

fn test_public_text_view_explicit_copy_outlives_snapshot() {
	copy := copied_text_from_scoped_view()
	assert copy == 'retained'
	assert copy.len == 8
}
