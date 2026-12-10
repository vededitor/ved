// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/fuzzy_optimal.rs.
module nucleomatcher

fn (mut matcher Matcher) fuzzy_match_optimal(with_indices bool, haystack &Utf32Str, needle &Utf32Str, start int, greedy_end int, end int, mut indices []u32) ?u16 {
	// construct a matrix (and copy the haystack), the matrix and haystack size are bounded
	// to avoid the slow O(mn) time complexity for large inputs. Furthermore, it allows
	// us to treat needle indices as u16
	if !matcher.slab.alloc(haystack, start, end, needle.len()) {
		return matcher.fuzzy_match_greedy_(with_indices, haystack, needle, start, greedy_end, mut
			indices)
	}

	prev_class := if start > 0 {
		haystack.char_class_at(start - 1, &matcher.config)
	} else {
		matcher.config.initial_char_class
	}
	config := matcher.config
	matched := matcher.slab.setup(with_indices, needle, prev_class, &config, u32(start))
	// this only happened with unicode haystacks, for ASCII the prefilter handles all rejects
	if !matched {
		assert !needle.is_ascii() || !haystack.is_ascii(), 'should have been caught by prefilter'
		return none
	}

	// populate the matrix and find the best score
	matrix_len := matcher.slab.populate_matrix(with_indices, needle)
	last_row_off := int(matcher.slab.row_offs[needle.len() - 1])
	relative_last_row_off := last_row_off + 1 - needle.len()
	// `max_by_key` returns the last of several equal maxima
	mut match_end := 0
	mut match_score := matcher.slab.current_row[relative_last_row_off].score
	for i in 1 .. matcher.slab.width - relative_last_row_off {
		score := matcher.slab.current_row[relative_last_row_off + i].score
		if score >= match_score {
			match_end = i
			match_score = score
		}
	}
	if with_indices {
		matcher.slab.reconstruct_optimal_path(match_end, mut indices, matrix_len, u32(start))
	}
	return match_score
}

// if matched is true then the consecutive bonus
// is always atleast BONUS_CONSECUTIVE so
// this constant can never occur naturally
const unmatched = ScoreCell{
	score:             0
	consecutive_bonus: 0
	matched:           true
}

fn next_m_cell(p_score u16, bonus u16, m_cell ScoreCell) ScoreCell {
	if m_cell == unmatched {
		return ScoreCell{
			score:             p_score + bonus + score_match
			matched:           false
			consecutive_bonus: u8(bonus)
		}
	}

	mut consecutive_bonus := max_u16(u16(m_cell.consecutive_bonus), bonus_consecutive)
	if bonus >= bonus_boundary && bonus > consecutive_bonus {
		consecutive_bonus = bonus
	}

	score_match_ := u16(m_cell.score + max_u16(consecutive_bonus, bonus))
	score_skip := u16(p_score + bonus)
	if score_match_ > score_skip {
		return ScoreCell{
			score:             score_match_ + score_match
			matched:           true
			consecutive_bonus: u8(consecutive_bonus)
		}
	}
	return ScoreCell{
		score:             score_skip + score_match
		matched:           false
		consecutive_bonus: u8(bonus)
	}
}

fn compute_p_score(prev_p_score u16, prev_m_score u16) (u16, bool) {
	score_match_ := saturating_sub_u16(prev_m_score, penalty_gap_start)
	score_skip := saturating_sub_u16(prev_p_score, penalty_gap_extension)
	if score_match_ > score_skip {
		return score_match_, true
	}
	return score_skip, false
}

fn (mut slab MatrixSlab) setup(with_indices bool, needle &Utf32Str, prev_class_ CharClass, config &Config, start u32) bool {
	mut prev_class := prev_class_
	needle_len := needle.len()
	// row_iter = needle.zip(row_offs): `row` is the row whose start is pending
	mut row := 0
	mut needle_char := needle.at(0)

	mut matched := false
	for i in 0 .. slab.haystack_len {
		c, class := slab.char_class_and_normalize(i, config)
		slab.haystack[i] = c

		bonus := config.bonus_for(prev_class, class)
		// save bonus for later so we don't have to recompute it each time
		slab.bonus[i] = u8(bonus)
		prev_class = class

		if c == needle_char {
			// save the first idx of each char
			if row + 1 < needle_len {
				slab.row_offs[row] = u16(i)
				row++
				needle_char = needle.at(row)
			} else if !matched {
				slab.row_offs[row] = u16(i)
				// we have atleast one match
				matched = true
			}
		}
	}
	if !matched {
		return false
	}
	prefix_bonus := if config.prefer_prefix {
		if start == 0 {
			u16(max_prefix_bonus * prefix_bonus_scale)
		} else {
			gap := u16(if start - 1 > 0xffff { u32(0xffff) } else { start - 1 })
			saturating_sub_u16(max_prefix_bonus * prefix_bonus_scale - penalty_gap_start,
				gap * penalty_gap_extension)
		}
	} else {
		u16(0)
	}
	slab.score_row(true, with_indices, 0, 0, int(slab.row_offs[1]), 0, needle.at(0), needle.at(1),
		prefix_bonus)
	return true
}

// score_row is the crate's `score_row::<FIRST_ROW, INDICES, _>`. The matrix
// slice passed by the crate starts at `matrix_off` in `matrix_cells`.
fn (mut slab MatrixSlab) score_row(first_row bool, with_indices bool, matrix_off int, row_off int, next_row_off_ int, needle_idx int, needle_char rune, next_needle_char rune, prefix_bonus_ u16) {
	mut prefix_bonus := prefix_bonus_
	next_row_off := next_row_off_ - 1
	relative_row_off := row_off - needle_idx
	next_relative_row_off := next_row_off - needle_idx
	mut prev_p_score := u16(0)
	mut prev_m_score := u16(0)
	// skipped_col_iter: haystack[row_off..next_row_off] zipped with the
	// matching bonus, current_row and matrix cells
	for k in 0 .. next_row_off - row_off {
		c := slab.haystack[row_off + k]
		bonus := slab.bonus[row_off + k]
		p_score, p_matched := compute_p_score(prev_p_score, prev_m_score)
		m_cell := if first_row {
			cell := if c == needle_char {
				ScoreCell{
					score:             u16(bonus) * bonus_first_char_multiplier + score_match +
						prefix_bonus / prefix_bonus_scale
					matched:           false
					consecutive_bonus: bonus
				}
			} else {
				unmatched
			}
			prefix_bonus = saturating_sub_u16(prefix_bonus, penalty_gap_extension)
			cell
		} else {
			slab.current_row[relative_row_off + k]
		}
		if with_indices {
			slab.matrix_cells[matrix_off + k] = matrix_cell_value(p_matched, m_cell.matched)
		}
		prev_p_score = p_score
		prev_m_score = m_cell.score
	}
	// col_iter: windows(2) of haystack[next_row_off..] zipped with
	// current_row[next_relative_row_off..] and the matrix cells after the
	// skipped columns
	mut windows := slab.haystack_len - next_row_off - 1
	if slab.width - next_relative_row_off < windows {
		windows = slab.width - next_relative_row_off
	}
	matrix_col_off := matrix_off + (next_relative_row_off - relative_row_off)
	for k in 0 .. windows {
		col := next_row_off + k
		c0 := slab.haystack[col]
		c1 := slab.haystack[col + 1]
		bonus0 := slab.bonus[col]
		bonus1 := slab.bonus[col + 1]
		p_score, p_matched := compute_p_score(prev_p_score, prev_m_score)
		m_cell := if first_row {
			cell := if c0 == needle_char {
				ScoreCell{
					score:             u16(bonus0) * bonus_first_char_multiplier + score_match +
						prefix_bonus / prefix_bonus_scale
					matched:           false
					consecutive_bonus: bonus0
				}
			} else {
				unmatched
			}
			prefix_bonus = saturating_sub_u16(prefix_bonus, penalty_gap_extension)
			cell
		} else {
			slab.current_row[next_relative_row_off + k]
		}
		slab.current_row[next_relative_row_off + k] = if c1 == next_needle_char {
			next_m_cell(p_score, u16(bonus1), m_cell)
		} else {
			unmatched
		}
		if with_indices {
			slab.matrix_cells[matrix_col_off + k] = matrix_cell_value(p_matched, m_cell.matched)
		}
		prev_p_score = p_score
		prev_m_score = m_cell.score
	}
}

// populate_matrix returns the number of matrix cells used by rows
// 0..needle.len()-1 (the crate returns the pointer offset).
fn (mut slab MatrixSlab) populate_matrix(with_indices bool, needle &Utf32Str) int {
	mut matrix_off := slab.width
	needle_len := needle.len()
	// row_iter = needle[1..].zip(row_offs[1..]).enumerate()
	mut needle_idx := 0
	mut needle_char := needle.at(1)
	mut row_off := int(slab.row_offs[1])
	for next_needle_idx in 1 .. needle_len - 1 {
		next_needle_char := needle.at(next_needle_idx + 1)
		next_row_off := int(slab.row_offs[next_needle_idx + 1])
		slab.score_row(false, with_indices, matrix_off, row_off, next_row_off, needle_idx + 1,
			needle_char, next_needle_char, 0)
		len := slab.width + needle_idx + 1 - row_off
		matrix_off += len
		needle_idx = next_needle_idx
		needle_char = next_needle_char
		row_off = next_row_off
	}
	return matrix_off
}

fn (slab &MatrixSlab) reconstruct_optimal_path(max_score_end int, mut indices []u32, matrix_len int, start u32) {
	needle_len := slab.needle_len
	indices_start := indices.len
	for _ in 0 .. needle_len {
		indices << 0
	}
	last_row_off := int(slab.row_offs[needle_len - 1])
	indices[indices_start + needle_len - 1] = start + u32(max_score_end) + u32(last_row_off)

	// row_iter walks rows needle_len-2 down to 0, splitting each row's cells
	// off the end of matrix_cells[..matrix_len]
	mut cells_end := matrix_len
	width := slab.width
	mut next_row := needle_len - 2
	mut row_idx := next_row
	mut row_off := int(slab.row_offs[row_idx])
	cells_end -= width - (row_off - row_idx)
	mut row := cells_end
	next_row--

	mut col := max_score_end
	relative_last_row_off := last_row_off + 1 - needle_len
	mut matched := slab.current_row[col + relative_last_row_off].matched
	col += last_row_off - row_off - 1
	for {
		if matched {
			indices[indices_start + row_idx] = start + u32(col) + u32(row_off)
		}
		next_matched := matrix_cell_get(slab.matrix_cells[row + col], matched)
		if matched {
			if next_row < 0 {
				break
			}
			next_row_idx := next_row
			next_row_off := int(slab.row_offs[next_row_idx])
			cells_end -= width - (next_row_off - next_row_idx)
			next_row--
			col += row_off - next_row_off
			row_idx = next_row_idx
			row_off = next_row_off
			row = cells_end
		}
		col -= 1
		matched = next_matched
	}
}
