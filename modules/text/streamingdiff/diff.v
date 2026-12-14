// SPDX-License-Identifier: GPL-3.0-or-later
module streamingdiff

import math

struct Matrix {
mut:
	cells []f64
	rows  int
	cols  int
}

fn new_matrix() Matrix { return Matrix{} }

fn (mut matrix Matrix) resize(rows int, cols int) {
	needed := rows * cols
	if matrix.cells.len > needed {
		matrix.cells = matrix.cells[..needed].clone()
	} else {
		for matrix.cells.len < needed { matrix.cells << f64(0) }
	}
	matrix.rows = rows
	matrix.cols = cols
}

fn (mut matrix Matrix) swap_columns(first int, second int) {
	if first == second { return }
	if first < 0 || first >= matrix.cols || second < 0 || second >= matrix.cols {
		panic('column out of bounds')
	}
	for row in 0 .. matrix.rows {
		a := first * matrix.rows + row
		b := second * matrix.rows + row
		value := matrix.cells[a]
		matrix.cells[a] = matrix.cells[b]
		matrix.cells[b] = value
	}
}

fn (matrix &Matrix) get(row int, col int) f64 {
	if row < 0 || row >= matrix.rows { panic('row out of bounds') }
	if col < 0 || col >= matrix.cols { panic('column out of bounds') }
	return matrix.cells[col * matrix.rows + row]
}

fn (mut matrix Matrix) set(row int, col int, value f64) {
	if row < 0 || row >= matrix.rows { panic('row out of bounds') }
	if col < 0 || col >= matrix.cols { panic('column out of bounds') }
	matrix.cells[col * matrix.rows + row] = value
}

// Disjoint indices replace split_at_mut's borrowed slice pair. The matrix
// stays exclusively borrowed by push_new while these indices are used.
struct ColumnPair {
	previous int
	current  int
}

fn (matrix &Matrix) adjacent_columns_mut(current_col int) ColumnPair {
	if current_col == 0 || current_col >= matrix.cols { panic('column out of bounds') }
	current := current_col * matrix.rows
	return ColumnPair{ previous: current - matrix.rows, current: current }
}

fn (matrix &Matrix) str() string {
	mut result := '\n'
	for i in 0 .. matrix.rows {
		for j in 0 .. matrix.cols {
			value := rust_display_float(matrix.get(i, j))
			if value.len < 5 { result += ' '.repeat(5 - value.len) }
			result += value
		}
		result += '\n'
	}
	return result
}

// Rust's default f64 Display uses shortest decimal notation, even when the
// magnitude would make V's str() select scientific notation. Upstream strlong()
// expands the shortest decimal digits; only its integral `.0` suffix differs.
fn rust_display_float(value f64) string {
	if math.is_nan(value) { return 'NaN' }
	if math.is_inf(value, 1) { return 'inf' }
	if math.is_inf(value, -1) { return '-inf' }
	decimal := value.strlong()
	return if decimal.ends_with('.0') { decimal[..decimal.len - 2] } else { decimal.clone() }
}

pub enum OperationKind {
	insert
	delete
	keep
}

pub struct CharOperation implements IClone {
pub mut:
	kind  OperationKind
	text  string
	bytes int
}

// Owns old/new rune buffers and rolling scores; streaming input is borrowed.
pub struct StreamingDiff implements Owned {
mut:
	old                 []rune
	new                 []rune
	scores              Matrix
	old_text_ix         int
	new_text_ix         int
	previous_equal_runs []u32
	current_equal_runs  []u32
}

const insertion_score = -1.0
const deletion_score = -20.0
const equality_base = 1.8
const max_equality_exponent = 16

pub fn new_diff(old_text string) StreamingDiff {
	old := old_text.runes()
	old_len := old.len
	mut scores := new_matrix()
	scores.resize(old_len + 1, 1)
	for i in 0 .. old_len + 1 { scores.set(i, 0, f64(i) * deletion_score) }
	return StreamingDiff{ old: old, scores: scores, previous_equal_runs: []u32{len: old_len + 1}, current_equal_runs: []u32{len: old_len + 1} }
}

pub fn (mut diff StreamingDiff) push_new(text &string) []CharOperation {
	diff.new << text.runes()
	diff.scores.swap_columns(0, diff.scores.cols - 1)
	diff.scores.resize(diff.old.len + 1, diff.new.len - diff.new_text_ix + 1)
	for j in diff.new_text_ix + 1 .. diff.new.len + 1 {
		for i in 0 .. diff.current_equal_runs.len { diff.current_equal_runs[i] = 0 }
		relative_j := j - diff.new_text_ix
		new_char := diff.new[j - 1]
		columns := diff.scores.adjacent_columns_mut(relative_j)
		diff.scores.cells[columns.current] = f64(j) * insertion_score
		for i in 1 .. diff.old.len + 1 {
			insert := diff.scores.cells[columns.previous + i] + insertion_score
			delete := diff.scores.cells[columns.current + i - 1] + deletion_score
			mut equal := math.inf(-1)
			if diff.old[i - 1] == new_char {
				run := diff.previous_equal_runs[i - 1] + 1
				diff.current_equal_runs[i] = run
				exponent := int_min(int(run) / 4, max_equality_exponent)
				equal = diff.scores.cells[columns.previous + i - 1] + math.pow(equality_base, f64(exponent))
			}
			diff.scores.cells[columns.current + i] = f64_max(f64_max(insert, delete), equal)
		}
		// Swap workspace values without copying their owning array headers.
		for i in 0 .. diff.previous_equal_runs.len {
			previous := diff.previous_equal_runs[i]
			diff.previous_equal_runs[i] = diff.current_equal_runs[i]
			diff.current_equal_runs[i] = previous
		}
	}
	mut max_score := math.inf(-1)
	mut next_old := diff.old_text_ix
	next_new := diff.new.len
	for i in diff.old_text_ix .. diff.old.len + 1 {
		score := diff.scores.get(i, next_new - diff.new_text_ix)
		if score > max_score {
			max_score = score
			next_old = i
		}
	}
	hunks := diff.backtrack(next_old, next_new)
	diff.old_text_ix = next_old
	diff.new_text_ix = next_new
	return hunks
}

fn (diff &StreamingDiff) backtrack(old_text_ix int, new_text_ix int) []CharOperation {
	mut pending_start := -1
	mut pending_end := 0
	mut hunks := []CharOperation{}
	mut i := old_text_ix
	mut j := new_text_ix
	for i != diff.old_text_ix || j != diff.new_text_ix {
		mut previous_i := -1
		mut previous_j := -1
		mut best_score := math.inf(-1)
		// Rust max_by_key selects the last tied score: equality, then deletion.
		if j > diff.new_text_ix {
			previous_i = i
			previous_j = j - 1
			best_score = diff.scores.get(i, j - 1 - diff.new_text_ix)
		}
		if i > diff.old_text_ix {
			score := diff.scores.get(i - 1, j - diff.new_text_ix)
			if previous_i == -1 || score >= best_score {
				best_score = score
				previous_i = i - 1
				previous_j = j
			}
		}
		if i > diff.old_text_ix && j > diff.new_text_ix && diff.old[i - 1] == diff.new[j - 1] {
			score := diff.scores.get(i - 1, j - 1 - diff.new_text_ix)
			if previous_i == -1 || score >= best_score {
				previous_i = i - 1
				previous_j = j - 1
			}
		}
		assert previous_i >= 0 && previous_j >= 0
		if previous_i == i && previous_j == j - 1 {
			if pending_start < 0 { pending_end = j }
			pending_start = previous_j
		} else {
			if pending_start >= 0 {
				hunks << CharOperation{ kind: .insert, text: diff.new[pending_start..pending_end].string() }
				pending_start = -1
			}
			bytes := rune_bytes(diff.old[i - 1])
			kind := if previous_i == i - 1 && previous_j == j {
				OperationKind.delete
			} else {
				OperationKind.keep
			}
			if hunks.len > 0 && hunks[hunks.len - 1].kind == kind {
				hunks[hunks.len - 1].bytes += bytes
			} else {
				hunks << CharOperation{ kind: kind, bytes: bytes }
			}
		}
		i = previous_i
		j = previous_j
	}
	if pending_start >= 0 {
		hunks << CharOperation{ kind: .insert, text: diff.new[pending_start..pending_end].string() }
	}
	hunks.reverse_in_place()
	return hunks
}

// Rust finish(self) consumes the diff; no further pushes are permitted.
pub fn (diff StreamingDiff) finish() []CharOperation {
	return diff.backtrack(diff.old.len, diff.new.len)
}

fn rune_bytes(ch rune) int {
	return if ch <= 0x7f {
		1
	} else if ch <= 0x7ff {
		2
	} else if ch <= 0xffff {
		3
	} else {
		4
	}
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn f64_max(a f64, b f64) f64 { return if a > b { a } else { b } }
