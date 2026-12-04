// SPDX-License-Identifier: Apache-2.0
module linelayout

import math

// Adapter for GPUI Pixels::cmp: use ordinary numeric comparison when ordered,
// then IEEE total ordering for NaN. Numeric signed zero remains equal.
fn pixel_cmp(left f32, right f32) int {
	if left < right { return -1 }
	if left > right { return 1 }
	if left == right { return 0 }
	left_bits := math.f32_bits(left)
	right_bits := math.f32_bits(right)
	left_order := if left_bits & u32(0x80000000) != 0 {
		~left_bits
	} else {
		left_bits ^ u32(0x80000000)
	}
	right_order := if right_bits & u32(0x80000000) != 0 {
		~right_bits
	} else {
		right_bits ^ u32(0x80000000)
	}
	return if left_order < right_order {
		-1
	} else if left_order > right_order {
		1
	} else {
		0
	}
}
