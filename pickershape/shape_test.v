// vtest vflags: -ownership
module pickershape

fn window() Window { return Window{ viewport_width: 1000, viewport_height: 800, rem_size: 16 } }

fn close(a f32, b f32) bool { return a - b < 0.002 && b - a < 0.002 }

fn test_relative_sizes_expand_both_macro_axes() {
	w := window()
	width := relative_width_viewport(0.5).add(relative_width_rems(2))
	height := relative_height_viewport(0.5).add(relative_height_rems(2))
	assert width.as_pixels(&w) == 532
	assert height.as_pixels(&w) == 432
	assert close(width.as_viewport_fraction(&w).raw(), 0.532)
	assert width.as_rems() == none
	assert (relative_height_rems(3).as_rems() or { 0 }) == 3
	assert relative_width_from_pixels(200, &w).as_pixels(&w) == 200
	assert width.sub(relative_width_rems(2)).div(2).mul(2).as_pixels(&w) == 500
}

fn test_default_centered_and_simple_shapes() {
	w := window()
	shape := default_shape()
	pos := shape.picker_position_and_size(Layout.right, &w)
	assert close(pos.left, 200) && close(pos.right, 800) && close(pos.bottom, 480)
	assert close(pos.preview, 300) && shape.horizontal_offset(&w) == 0
	plain := simple_centered()
	assert plain.width.as_pixels(&w) == 544 && plain.height.as_pixels(&w) == 384
}

fn test_layout_minimums_and_clamp_order() {
	w := window()
	bounds := default_size_bounds()
	assert bounds.min_width(Layout.right, &w) == 408
	assert bounds.min_height(Layout.below, &w) == 416
	assert bounds.min_width(Layout.below, &w) == 280
	assert bounds.min_height(Layout.right, &w) == 320
	assert bounds.clamp_width(0, Layout.right, &w) == 408
	assert bounds.clamp_width(2000, none, &w) == 950
	assert close(bounds.clamp_height(2000, none, &w), 608)
}

fn test_divider_and_whole_rect_clamping_are_idempotent() {
	w := window()
	bounds := default_size_bounds()
	mut pos := PositionAndShape{ left: 450, right: 500, top: 30, bottom: 60, preview: 1000 }
	bounds.clamp_position_and_size(mut pos, Layout.right, &w)
	assert pos.width() == 408 && pos.bottom - pos.top == 320 && pos.preview == 128
	first := pos
	bounds.clamp_position_and_size(mut pos, Layout.right, &w)
	assert pos == first
}

fn test_edge_clamps_adjust_preview_only_on_split_axis() {
	w := window()
	bounds := default_size_bounds()
	mut left := PositionAndShape{ left: 200, right: 400, bottom: 500, preview: 100 }
	bounds.clamp_left_edge(mut left, Layout.right, &w)
	assert left.left == -8 && left.preview == -108
	bounds.clamp_divider(mut left, Layout.right, &w)
	assert left.preview == 128
	mut right := PositionAndShape{ left: 200, right: 400, bottom: 500, preview: 100 }
	bounds.clamp_right_edge(mut right, Layout.right, &w)
	assert right.right == 608 && right.preview == 308
	mut bottom := PositionAndShape{ left: 0, right: 500, top: 10, bottom: 100, preview: 50 }
	bounds.clamp_bottom_edge(mut bottom, Layout.below, &w)
	assert bottom.bottom == 426 && bottom.preview == 376
}

fn test_results_preview_partition_and_ui_sizing() {
	w := window()
	bounds := default_size_bounds()
	shape := default_shape()
	results := shape.results_position_and_size(.right, &bounds, &w)
	preview := shape.preview_position_and_size(.right, &bounds, &w)
	assert close(results.right, preview.left)
	assert close(results.width() + preview.width(), 600)
	div := shape.apply_results_size(Layout.right, &bounds, true, Div{ element: 'list'.to_owned() }, &w)
	assert div.element == 'list'
	assert close(div.width or { 0 }, results.width())
	assert shape.results_max_height(&bounds, true, &w) == none
	assert close(shape.results_max_height(&bounds, false, &w) or { 0 }, 480)
}

fn test_drag_offsets_persistence_and_resets() {
	w := window()
	bounds := default_size_bounds()
	pos := PositionAndShape{ left: 100, right: 700, bottom: 500, preview: 250 }
	shape := resizing(pos)
	assert shape.horizontal_offset(&w) == -100
	centered := centered_and_relative(pos, Layout.right, &w)
	assert close(centered.width.as_pixels(&w), 600)
	assert close(centered.preview_size.raw(), 0.25)
	mut movable := horizontally_centered(centered)
	movable.center_divider(.right, &w)
	assert close(movable.centered.preview_size.raw(), 0.3)
	movable.set_initial_width(relative_width_rems(10))
	assert bounds.would_clamp_width_if_horizontal(&movable, &w)
	defaults := default_centered()
	movable.reset_width(&defaults)
	movable.reset_height(&defaults)
	assert movable.centered.width == defaults.width
}
