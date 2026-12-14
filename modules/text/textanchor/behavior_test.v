// SPDX-License-Identifier: GPL-3.0-or-later
module textanchor

import modules.text.textbuffer as tb

fn test_sentinels_and_wire_identity() {
	id := tb.BufferId{42}
	all := min_max_range_for_buffer(id)
	assert min_min_range_for_buffer(id).end == all.start
	assert new(tb.Lamport{}, 0, .left, id) == all.start
	assert new(tb.Lamport{~u32(0), ~u16(0)}, ~u32(0), .right, id) == all.end
	assert fmt(&all.start) == 'Anchor::min(BufferId(42))'
	assert fmt(&all.end) == 'Anchor::max(BufferId(42))'
	assert !is_min(&new(tb.Lamport{}, 0, .right, id))
	t := tb.Lamport{0x100f0e0d, 0x1211}
	a := new(t, 0x0c0b0a09, .right, tb.BufferId{0x0807060504030201})
	assert timestamp(&a) == t
	assert fmt(&a).contains('bias: Right')
	assert opaque_id(&a) == [u8(1), 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 1, 0]!
}

fn test_bias_and_fragment_order_after_insert() {
	mut b := tb.Buffer.new(7, tb.BufferId{1}, 'ab')
	s := b.snapshot()
	left := s.anchor_before(1)
	right := s.anchor_after(1)
	assert cmp(&left, &right, &s) < 0
	assert bias(&left, .right, &s) == right
	assert bias(&right, .left, &s) == left
	b.edit([tb.TextEdit{tb.Range[int]{1, 1}, 'xy'}])
	edited := b.snapshot()
	middle := edited.anchor_after(2)
	assert cmp(&left, &middle, &edited) < 0
	assert cmp(&middle, &right, &edited) < 0
	assert *min(&right, &middle, &edited) == middle
	assert *max(&middle, &right, &edited) == right
	assert bias_right(&left, &edited) == edited.anchor_after(1)
	assert bias_left(&right, &edited) == edited.anchor_before(3)
	assert bias_left(&left, &edited) == left
	assert bias_right(&right, &edited) == right
}

fn test_visibility_after_delete() {
	mut b := tb.Buffer.new(7, tb.BufferId{1}, 'abcd')
	s := b.snapshot()
	a := s.anchor_before(2)
	assert is_valid(&a, &s)
	b.edit([tb.TextEdit{tb.Range[int]{1, 3}, ''}])
	edited := b.snapshot()
	assert !is_valid(&a, &edited)
	assert is_valid(&a, &s)
	assert is_valid(&min_for_buffer(tb.BufferId{1}), &edited)
	assert is_valid(&max_for_buffer(tb.BufferId{1}), &edited)
	assert !is_valid(&min_for_buffer(tb.BufferId{2}), &edited)
	assert !is_valid(&new(tb.Lamport{99, 7}, 1, .left, tb.BufferId{1}), &edited)
}

fn test_range_order_and_touching_endpoints() {
	b := tb.Buffer.new(7, tb.BufferId{1}, 'abc')
	s := b.snapshot()
	full := min_max_range_for_buffer(tb.BufferId{1})
	mid := s.anchor_after(1)
	first := tb.Range[tb.Anchor]{full.start, mid}
	last := tb.Range[tb.Anchor]{mid, full.end}
	assert range_cmp(full, first, &s) < 0
	assert range_cmp(first, last, &s) < 0
	assert !overlaps(first, last, &s)
	assert overlaps(full, last, &s)
	assert contains_anchor(first, mid, &s)
	assert contains_anchor(last, mid, &s)
	assert !contains_anchor(first, full.end, &s)
}

fn test_unicode_ranges_and_summary() {
	b := tb.Buffer.new(7, tb.BufferId{1}, 'a😀\né')
	s := b.snapshot()
	bytes := tb.Range[int]{5, 8}
	r := s.anchor_range_inside(bytes)
	assert to_offset[tb.Anchor](r, &s) == bytes
	points := to_point[int](bytes, &s)
	assert points == tb.Range[tb.Point]{tb.Point{0, 5}, tb.Point{1, 2}}
	assert to_point_utf16[tb.Point](points, &s) == tb.Range[tb.PointUtf16]{tb.PointUtf16{0, 3}, tb.PointUtf16{1, 1}}
	assert summary[int](&r.start, &s) == 5
	assert summary[tb.PointUtf16](&r.end, &s) == tb.PointUtf16{1, 1}
}
