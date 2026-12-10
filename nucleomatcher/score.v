// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/score.rs.
module nucleomatcher

pub const score_match = u16(16)
pub const penalty_gap_start = u16(3)
pub const penalty_gap_extension = u16(1)
// If the prefer_prefix option is enabled we want to penalize
// the initial gap. The prefix should not be too much
pub const prefix_bonus_scale = u16(2)
pub const max_prefix_bonus = bonus_boundary

// We prefer matches at the beginning of a word, but the bonus should not be
// too great to prevent the longer acronym matches from always winning over
// shorter fuzzy matches. The bonus point here was specifically chosen that
// the bonus is cancelled when the gap between the acronyms grows over
// 8 characters, which is approximately the average length of the words found
// in web2 dictionary and my file system.
pub const bonus_boundary = u16(score_match / 2)

// Edge-triggered bonus for matches in camelCase words.
// Their value should be BONUS_BOUNDARY - PENALTY_GAP_EXTENSION = 7.
// However, this priporitzes camel case over non-camel case.
// In fzf/skim this is not a problem since they score off the max
// consecutive bonus. However, we don't do that (because its incorrect)
// so to avoids prioritizing camel we use a lower bonus. I think that's fine
// usually camel case is wekaer boundary than actual wourd boundaries anyway
// This also has the nice sideeffect of perfectly balancing out
// camel case, snake case and the consecutive version of the word
pub const bonus_camel123 = u16(bonus_boundary - penalty_gap_start)

// Although bonus point for non-word characters is non-contextual, we need it
// for computing bonus points for consecutive chunks starting with a non-word
// character.
pub const bonus_non_word = bonus_boundary

// Minimum bonus point given to characters in consecutive chunks.
// Note that bonus points for consecutive matches shouldn't have needed if we
// used fixed match score as in the original algorithm.
pub const bonus_consecutive = u16(penalty_gap_start + penalty_gap_extension)

// The first character in the typed pattern usually has more significance
// than the rest so it's important that it appears at special positions where
// bonus points are given, e.g. "to-go" vs. "ongoing" on "og" or on "ogo".
// The amount of the extra bonus should be limited so that the gap penalty is
// still respected.
pub const bonus_first_char_multiplier = u16(2)

@[inline]
fn max_u16(a u16, b u16) u16 {
	return if a >= b { a } else { b }
}

// Rust `u16::saturating_sub`.
@[inline]
fn saturating_sub_u16(a u16, b u16) u16 {
	return if a > b { a - b } else { u16(0) }
}

@[inline]
fn (config &Config) bonus_for(prev_class CharClass, class CharClass) u16 {
	if int(class) > int(CharClass.delimiter) {
		// transition from non word to word
		match prev_class {
			.whitespace { return config.bonus_boundary_white }
			.delimiter { return config.bonus_boundary_delimiter }
			.non_word { return bonus_boundary }
			else {}
		}
	}
	if (prev_class == .lower && class == .upper) || (prev_class != .number && class == .number) {
		// camelCase letter123
		return bonus_camel123
	} else if class == .whitespace {
		return config.bonus_boundary_white
	} else if class == .non_word {
		return bonus_non_word
	}
	return 0
}

@[inline]
fn (matcher &Matcher) bonus_for(prev_class CharClass, class CharClass) u16 {
	return matcher.config.bonus_for(prev_class, class)
}

// calculate_score scores the haystack range `start..end` against the needle.
// `with_indices` is the crate's `const INDICES: bool` parameter.
fn (mut matcher Matcher) calculate_score(with_indices bool, haystack &Utf32Str, needle &Utf32Str, start int, end int, mut indices []u32) u16 {
	if with_indices {
		indices.ensure_cap(indices.len + needle.len())
	}

	mut prev_class := if start > 0 {
		haystack.char_class_at(start - 1, &matcher.config)
	} else {
		matcher.config.initial_char_class
	}
	needle_len := needle.len()
	mut needle_next := 0
	mut needle_char := needle.at(needle_next)
	needle_next++

	mut in_gap := false
	mut consecutive := 1

	// unrolled the first iteration to make applying the first char multiplier less awkward
	if with_indices {
		indices << u32(start)
	}
	class := haystack.char_class_at(start, &matcher.config)
	mut first_bonus := matcher.bonus_for(prev_class, class)
	mut score := u16(score_match + first_bonus * bonus_first_char_multiplier)
	prev_class = class
	// needle_iter.next().unwrap_or(&needle_char)
	if needle_next < needle_len {
		needle_char = needle.at(needle_next)
		needle_next++
	}

	for i in 0 .. end - (start + 1) {
		c, char_class := haystack.char_class_and_normalize_at(start + 1 + i, &matcher.config)
		if c == needle_char {
			if with_indices {
				indices << u32(i) + u32(start) + 1
			}
			mut bonus := matcher.bonus_for(prev_class, char_class)
			if consecutive != 0 {
				if bonus >= bonus_boundary && bonus > first_bonus {
					first_bonus = bonus
				}
				bonus = max_u16(max_u16(bonus, first_bonus), bonus_consecutive)
			} else {
				first_bonus = bonus
			}
			score += score_match + bonus
			in_gap = false
			consecutive += 1
			if needle_next < needle_len {
				needle_char = needle.at(needle_next)
				needle_next++
			}
		} else {
			penalty := if in_gap { penalty_gap_extension } else { penalty_gap_start }
			score = saturating_sub_u16(score, penalty)
			in_gap = true
			consecutive = 0
		}
		prev_class = char_class
	}
	if matcher.config.prefer_prefix {
		if start != 0 {
			gap := u16(if start - 1 > 0xffff { 0xffff } else { start - 1 })
			// u16 arithmetic wraps like the crate's release build
			penalty := u16(penalty_gap_start + penalty_gap_start * gap)
			score += saturating_sub_u16(max_prefix_bonus, penalty / prefix_bonus_scale)
		} else {
			score += max_prefix_bonus
		}
	}
	return score
}
