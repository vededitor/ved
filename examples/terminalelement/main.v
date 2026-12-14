// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.terminal.terminalelement

fn main() {
	println(terminalelement.example_summary())
	point := terminalelement.layout_point_new(2, 3)
	println(terminalelement.debug_layout_point(point))
	assert terminalelement.quadrant_char_to_filled_bits(`▚`) or { panic('missing quadrant') } == 9
}
