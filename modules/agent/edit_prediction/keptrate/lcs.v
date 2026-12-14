// SPDX-License-Identifier: GPL-3.0-or-later
module keptrate

import math

pub fn dp_index(width int, row int, column int) int { return row * width + column }

// Fill masks over `a` and `b` using one-sided LCS tie-breaking for each side
// while sharing a single DP table construction.
// Optional mutable slices are represented by explicit include flags. An
// excluded mask may be empty and is never accessed.
pub fn fill_lcs_keep_masks[T](a &[]T, b &[]T, mut keep_a []bool, mut keep_b []bool, include_a bool, include_b bool) {
	if a.len == 0 || b.len == 0 { return }
	if *a == *b {
		if include_a { for i in 0 .. keep_a.len { keep_a[i] = true } }
		if include_b { for i in 0 .. keep_b.len { keep_b[i] = true } }
		return
	}
	mut prefix_len := 0
	for prefix_len < math.min(a.len, b.len) && a[prefix_len] == b[prefix_len] { prefix_len++ }
	mut suffix_len := 0
	max_suffix := math.min(a.len - prefix_len, b.len - prefix_len)
	for suffix_len < max_suffix && a[a.len - 1 - suffix_len] == b[b.len - 1 - suffix_len] { suffix_len++ }
	for i in 0 .. prefix_len {
		if include_a { keep_a[i] = true }
		if include_b { keep_b[i] = true }
	}
	for offset in 0 .. suffix_len {
		if include_a { keep_a[a.len - suffix_len + offset] = true }
		if include_b { keep_b[b.len - suffix_len + offset] = true }
	}
	a_mid := &a[prefix_len .. a.len - suffix_len]
	b_mid := &b[prefix_len .. b.len - suffix_len]
	if a_mid.len == 0 || b_mid.len == 0 { return }
	row_count := a_mid.len + 1
	column_count := b_mid.len + 1
	mut dp := []u32{len: row_count * column_count}
	for i in 1 .. row_count {
		for j in 1 .. column_count {
			index := dp_index(column_count, i, j)
			if a_mid[i - 1] == b_mid[j - 1] {
				dp[index] = dp[dp_index(column_count, i - 1, j - 1)] + 1
			} else { dp[index] = math.max(dp[dp_index(column_count, i - 1, j)], dp[dp_index(column_count, i, j - 1)]) }
		}
	}
	if include_a {
		mut i := a_mid.len
		mut j := b_mid.len
		for i > 0 && j > 0 {
			if a_mid[i - 1] == b_mid[j - 1] {
				keep_a[prefix_len + i - 1] = true
				i--; j--
			} else if dp[dp_index(column_count, i - 1, j)] >= dp[dp_index(column_count, i, j - 1)] { i-- }
			else { j-- }
		}
	}
	if include_b {
		mut i := a_mid.len
		mut j := b_mid.len
		for i > 0 && j > 0 {
			if a_mid[i - 1] == b_mid[j - 1] {
				keep_b[prefix_len + j - 1] = true
				i--; j--
			} else if dp[dp_index(column_count, i, j - 1)] >= dp[dp_index(column_count, i - 1, j)] { j-- }
			else { i-- }
		}
	}
}

pub fn lcs_keep_mask[T](a &[]T, b &[]T) []bool {
	mut keep_a := []bool{len: a.len}
	mut unused := []bool{}
	fill_lcs_keep_masks(a, b, mut keep_a, mut unused, true, false)
	return keep_a
}

pub fn lcs_keep_masks[T](a &[]T, b &[]T) ([]bool, []bool) {
	mut keep_a := []bool{len: a.len}
	mut keep_b := []bool{len: b.len}
	fill_lcs_keep_masks(a, b, mut keep_a, mut keep_b, true, true)
	return keep_a, keep_b
}
