// SPDX-License-Identifier: Apache-2.0
// Adapted for V token slices from similar 2.7.0 (myers, compact, replace).
// The Myers implementation in similar is based on work by Brandon Williams.
module predictionworddiff

struct Search {
mut:
	forward []int
	backward []int
	ops []DiffOp
}

// Reuse the two diagonal frontiers throughout the divide-and-conquer search.
// Visiting higher diagonals first preserves similar's tie breaking.
fn advance(frontier &[]int, center int, k int, d int) int {
	i := center + k
	if k == -d || (k != d && frontier[i - 1] < frontier[i + 1]) {
		return frontier[i + 1]
	}
	return frontier[i - 1] + 1
}

fn (mut s Search) middle(old &[]string, new &[]string, a int, b int, c int, e int) (int, int) {
	n := b - a
	m := e - c
	delta := n - m
	odd := delta % 2 != 0
	center := s.forward.len / 2
	s.forward[center + 1] = 0
	s.backward[center + 1] = 0
	for d in 0 .. ((n + m + 1) / 2 + 1) {
		for k := d; k >= -d; k -= 2 {
			x := advance(&s.forward, center, k, d)
			y := x - k
			mut run := 0
			for x + run < n && y + run < m && old[a + x + run] == new[c + y + run] {
				run++
			}
			s.forward[center + k] = x + run
			other := delta - k
			if odd && other > -d && other < d && x + run + s.backward[center + other] >= n {
				return a + x, c + y
			}
		}
		for k := d; k >= -d; k -= 2 {
			mut x := advance(&s.backward, center, k, d)
			mut y := x - k
			for x < n && y < m && old[b - x - 1] == new[e - y - 1] {
				x++
				y++
			}
			s.backward[center + k] = x
			other := delta - k
			if !odd && other >= -d && other <= d && x + s.forward[center + other] >= n {
				return b - x, e - y
			}
		}
	}
	panic('Myers frontiers did not intersect')
}

fn (mut s Search) divide(old &[]string, new &[]string, a int, b int, c int, e int) {
	mut i := a
	mut j := c
	for i < b && j < e && old[i] == new[j] {
		i++
		j++
	}
	if i > a { s.ops << DiffOp{.equal, a, i, c, j} }
	mut end := b
	mut other_end := e
	for i < end && j < other_end && old[end - 1] == new[other_end - 1] {
		end--
		other_end--
	}
	if i == end {
		if j < other_end { s.ops << DiffOp{.insert, i, i, j, other_end} }
	} else if j == other_end {
		s.ops << DiffOp{.delete, i, end, j, j}
	} else {
		x, y := s.middle(old, new, i, end, j, other_end)
		s.divide(old, new, i, x, j, y)
		s.divide(old, new, x, end, y, other_end)
	}
	if end < b { s.ops << DiffOp{.equal, end, b, other_end, e} }
}

// Move each change left then right to merge neighboring runs. The overlap
// test compares the equal span's old tokens with the edit's new tokens,
// so deletions (empty new span) only swap or merge with other changes.
fn compact(mut ops []DiffOp, old &[]string, new &[]string) {
	for tag in [DiffTag.delete, .insert] {
		for i := 0; i < ops.len; i++ {
			if ops[i].tag != tag { continue }
			for step in [-1, 1] {
				for i + step >= 0 && i + step < ops.len {
					other := ops[i + step]
					edit := ops[i]
					if other.tag == tag {
						left := if step < 0 { i - 1 } else { i }
						ops[left].old_end = ops[left + 1].old_end
						ops[left].new_end = ops[left + 1].new_end
						ops.delete(left + 1)
						i = left
					} else if other.tag != .equal {
						ops[i] = other
						i += step
						ops[i] = edit
					} else if tag == .delete {
						break
					} else {
						mut n := 0
						for n < other.old_end - other.old_start && n < edit.new_end - edit.new_start {
							x := if step < 0 { other.old_end - n - 1 } else { other.old_start + n }
							y := if step < 0 { edit.new_end - n - 1 } else { edit.new_start + n }
							if old[x] != new[y] { break }
							n++
						}
						if n == 0 { break }
						i = shift_insert(mut ops, i, step, n)
					}
				}
			}
		}
	}
}

fn shift_insert(mut ops []DiffOp, index int, step int, count int) int {
	mut i := index
	mut adjacent := ops[i + step]
	mut edit := ops[i]
	x := if step < 0 { adjacent.old_end - count } else { adjacent.old_start }
	y := if step < 0 { edit.new_end - count } else { edit.new_start }
	if i - step >= 0 && i - step < ops.len && ops[i - step].tag == .equal {
		if step < 0 {
			ops[i + 1].old_start -= count
			ops[i + 1].new_start -= count
		} else {
			ops[i - 1].old_end += count
			ops[i - 1].new_end += count
		}
	} else {
		ops.insert(if step < 0 { i + 1 } else { i }, DiffOp{.equal, x, x + count, y, y + count})
		if step > 0 { i++ }
	}
	edit.new_start += step * count
	edit.new_end += step * count
	ops[i] = edit
	if step < 0 {
		adjacent.old_end -= count
		adjacent.new_end -= count
	} else {
		adjacent.old_start += count
		adjacent.new_start += count
	}
	if adjacent.old_start == adjacent.old_end {
		ops.delete(i + step)
		if step < 0 { i-- }
	} else {
		ops[i + step] = adjacent
	}
	return i
}

// Consecutive changes form one replacement. Rebuild both coordinate ranges
// from consumed lengths after compaction has swapped inserts and deletes.
fn coalesce(ops &[]DiffOp) []DiffOp {
	mut result := []DiffOp{}
	mut x := 0
	mut y := 0
	mut i := 0
	for i < ops.len {
		a := x
		b := y
		equal := ops[i].tag == .equal
		for i < ops.len && (ops[i].tag == .equal) == equal {
			op := ops[i]
			if op.tag != .insert { x += op.old_end - op.old_start }
			if op.tag != .delete { y += op.new_end - op.new_start }
			i++
		}
		tag := if equal { DiffTag.equal } else if x == a { DiffTag.insert }
			else if y == b { DiffTag.delete } else { DiffTag.replace }
		result << DiffOp{tag, a, x, b, y}
	}
	return result
}
