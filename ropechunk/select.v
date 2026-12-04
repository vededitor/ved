// SPDX-License-Identifier: GPL-3.0-or-later
module ropechunk

import math.bits

// Finds the n-th bit that is set, with one-based n and a zero-based result.
fn nth_set_bit(value Bitmap, n int) int {
	low_count := bits.ones_count_64(value.low)
	return if n > low_count {
		64 + int(nth_set_bit_u64(value.high, u64(n - low_count)))
	} else {
		int(nth_set_bit_u64(value.low, u64(n)))
	}
}

fn nth_set_bit_u64(value u64, count u64) u64 {
	v := bits.reverse_64(value)
	mut n := count
	mut s := u64(64)
	// Parallel bit count intermediates.
	a := v - ((v >> 1) & (~u64(0) / 3))
	b := (a & (~u64(0) / 5)) + ((a >> 2) & (~u64(0) / 5))
	c := (b + (b >> 4)) & (~u64(0) / 0x11)
	d := (c + (c >> 8)) & (~u64(0) / 0x101)
	// Branchless select. Unsigned subtraction retains wrapping semantics.
	mut t := (d >> 32) + (d >> 48)
	s -= ((t - n) & 256) >> 3
	n -= t & ((t - n) >> 8)
	t = (d >> (s - 16)) & 0xff
	s -= ((t - n) & 256) >> 4
	n -= t & ((t - n) >> 8)
	t = (c >> (s - 8)) & 0xf
	s -= ((t - n) & 256) >> 5
	n -= t & ((t - n) >> 8)
	t = (b >> (s - 4)) & 0x7
	s -= ((t - n) & 256) >> 6
	n -= t & ((t - n) >> 8)
	t = (a >> (s - 2)) & 0x3
	s -= ((t - n) & 256) >> 7
	n -= t & ((t - n) >> 8)
	t = (v >> (s - 1)) & 1
	s -= ((t - n) & 256) >> 8
	return 65 - s - 1
}
