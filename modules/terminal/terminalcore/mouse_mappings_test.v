// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module terminalcore

fn test_scroll_report_repeats_in_both_directions() {
	for lines in [-3, 3] {
		event := ScrollEvent{delta_y: f32(lines), delta_is_lines: true}
		reports := scroll_report(Point{}, lines, event, mode_mouse)?
		assert reports.count == 3
		assert reports.bytes == [u8(27), 91, 77, if lines > 0 { u8(96) } else { u8(97) }, 33, 33]
	}
	// Direction comes from the input delta, independently of line accumulation.
	pixels := ScrollEvent{delta_y: 0.1, modifiers: Modifiers{alt: true}}
	mode := mode_sgr_mouse.bitor(mode_mouse_report_click)
	up := scroll_report(Point{}, min_i32, pixels, mode)?
	assert up.count == u32(2147483648)
	assert up.bytes == '\x1b[<72;1;1M'.bytes()
	empty := scroll_report(Point{}, 0, ScrollEvent{}, mode)?
	assert empty.count == 0
	assert scroll_report(Point{}, 1, pixels, mode_sgr_mouse) == none
	assert scroll_report(Point.new(-1, 0), 1, pixels, mode) == none
}

fn test_alternate_scroll_arrows() {
	assert alt_scroll(2)! == '\x1bOA\x1bOA'.bytes()
	assert alt_scroll(-2)! == '\x1bOB\x1bOB'.bytes()
	assert alt_scroll(0)!.len == 0
	if _ := alt_scroll(min_i32) { assert false }
}

fn test_buttons_modifiers_and_release() {
	p := Point.new(2, 5)
	mods := Modifiers{control: true, shift: true, alt: true, platform: true}
	mode := mode_mouse_report_click
	assert mouse_button_report(p, .left, mods, true, mode)? == [u8(27), 91, 77, 60, 38, 35]
	assert mouse_button_report(p, .middle, mods, false, mode)? == [u8(27), 91, 77, 63, 38, 35]
	sgr := mode.bitor(mode_sgr_mouse).bitor(mode_utf8_mouse)
	assert mouse_button_report(p, .right, mods, false, sgr)? == '\x1b[<30;6;3m'.bytes()
	assert mouse_button_report(p, .middle, Modifiers{}, true, sgr)? == '\x1b[<1;6;3M'.bytes()
	assert mouse_button_report(p, .navigate, mods, true, sgr) == none
	assert mouse_button_report(p, .left, mods, true, mode_none) == none
	assert mouse_button_report(Point.new(-1, 5), .left, mods, true, sgr) == none
}

fn test_motion_modes() {
	p := Point{}
	mods := Modifiers{}
	drag := mode_mouse_drag.bitor(mode_sgr_mouse)
	motion := mode_mouse_motion.bitor(mode_sgr_mouse)
	assert mouse_moved_report(p, none, mods, drag) == none
	assert mouse_moved_report(p, none, mods, drag.bitor(motion)) == none
	assert mouse_moved_report(p, none, mods, motion)? == '\x1b[<35;1;1M'.bytes()
	assert mouse_moved_report(p, .navigate, mods, motion) == none
	assert mouse_moved_report(p, .left, mods, mode_mouse_report_click) == none
	for i, button in [MouseButton.left, .middle, .right] {
		assert mouse_moved_report(p, button, mods, drag)? == '\x1b[<${32 + i};1;1M'.bytes()
	}
}

fn test_normal_and_utf8_coordinate_limits() {
	assert normal_mouse_report(Point.new(222, 222), 0, false)? == [u8(27), 91, 77, 32, 255, 255]
	assert normal_mouse_report(Point.new(223, 0), 0, false) == none
	assert normal_mouse_report(Point.new(0, 223), 0, false) == none
	assert normal_mouse_report(Point.new(95, 94), 0, true)? == [u8(27), 91, 77, 32, 127, 194, 128]
	assert normal_mouse_report(Point.new(2014, 95), 0, true)? == [u8(27), 91, 77, 32, 194, 128, 223, 191]
	assert normal_mouse_report(Point.new(2015, 0), 0, true) == none
	assert normal_mouse_report(Point.new(0, 2015), 0, true) == none
	assert sgr_mouse_report(Point.new(2015, 2015), 0, true) == '\x1b[<0;2016;2016M'
}

fn test_grid_clamping_selection_and_scrollback() {
	bounds := TerminalBounds.new(10, 8, Bounds{width: 24, height: 20})
	p, side := grid_point_and_side(PixelPoint{x: 12, y: 11}, bounds, 3)
	assert p == Point.new(-2, 1) && side == .left
	_, right := grid_point_and_side(PixelPoint{x: 12.1}, bounds, 0)
	assert right == .right
	end, after := grid_point_and_side(PixelPoint{x: 24}, bounds, 0)
	assert end == Point.new(0, 2) && after == .right
	bottom, below := grid_point_and_side(PixelPoint{x: -3, y: 20}, bounds, 0)
	assert bottom == Point.new(1, 0) && below == .right
	top, above := grid_point_and_side(PixelPoint{x: 50, y: -20}, bounds, max_int)
	assert top == Point.new(min_i32, 2) && above == .left
	assert grid_point(PixelPoint{x: -1, y: -1}, bounds, 0) == Point{}
	assert grid_point(PixelPoint{x: 99, y: 99}, TerminalBounds.new(10, 8, Bounds{}), 0) == Point{}
}
