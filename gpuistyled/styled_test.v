module gpuistyled

fn test_layout_and_grid_placeholders_preserve_units() {
	styled := new().flex().flex_col().flex_1().scrollbar_width(px(14)).grid_cols_min_content(3).col_span_full().row_start(2).row_end_auto()
	assert styled.refinement.display or { panic('display') } == .flex
	assert styled.refinement.flex_basis or { panic('basis') } == Length{ unit: .relative, value: 0 }
	assert styled.refinement.scrollbar_width or { panic('scrollbar') } == px(14)
	cols := styled.refinement.grid_cols or { panic('cols') }
	assert cols.repeat == 3 && cols.min_size == .min_content
	grid := styled.refinement.grid_location or { panic('grid') }
	assert grid.column.start.line == 1 && grid.column.end.line == -1
	assert grid.row.start.line == 2 && grid.row.end.kind == .auto
}

fn test_typography_cascades_and_independent_decoration() {
	styled := new().truncate().text_ellipsis_middle().line_clamp(4).text_sm().underline().line_through().text_decoration_wavy().text_decoration_4().text_decoration_none().font(Font{ family: 'Mono'.to_owned(), features: FontFeatures{ values: {
		'liga': 0
	} }, fallbacks: ['Fallback'], weight: 700, style: .italic })
	assert styled.refinement.overflow_x or { panic('overflow') } == .hidden
	assert styled.refinement.text.white_space or { panic('whitespace') } == .nowrap
	overflow := styled.refinement.text.text_overflow or { panic('ellipsis') }
	assert overflow.position == .middle && overflow.marker == '…'
	assert styled.refinement.text.line_clamp or { panic('clamp') } == 4
	assert styled.refinement.text.font_size or { panic('font size') } == rems(0.875)
	assert styled.refinement.text.underline == none
	assert styled.refinement.text.strikethrough != none
	assert styled.refinement.text.font_family or { panic('family') } == 'Mono'
	assert styled.refinement.text.font_weight or { panic('weight') } == 700
}

fn test_mutable_style_borrow_updates_owner() {
	mut styled := new()
	styled.style().opacity = f32(0.4)
	styled.text_style().font_family = 'Borrowed mutation'.to_owned()
	assert styled.refinement.opacity or { 0 } == 0.4
}
