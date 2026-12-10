// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/exact.rs.
module nucleomatcher

// BytePrefilter yields the candidate positions of the crate's `memchr`
// iterators in ascending order: `Memchr`, `Memchr2` and `memmem::find_iter`
// (non-overlapping occurrences, like the memchr crate) over `haystack[..end]`.
enum BytePrefilterKind {
	memchr
	memchr2
	memmem
}

struct BytePrefilter {
	kind BytePrefilterKind
	c1   u8
	c2   u8
	end  int
mut:
	pos int
}

fn (mut it BytePrefilter) next(haystack &[]u8, needle &[]u8) ?int {
	match it.kind {
		.memchr {
			for i in it.pos .. it.end {
				if haystack[i] == it.c1 {
					it.pos = i + 1
					return i
				}
			}
		}
		.memchr2 {
			for i in it.pos .. it.end {
				b := haystack[i]
				if b == it.c1 || b == it.c2 {
					it.pos = i + 1
					return i
				}
			}
		}
		.memmem {
			for i := it.pos; i + needle.len <= it.end; i++ {
				mut equal := true
				for k in 0 .. needle.len {
					if haystack[i + k] != needle[k] {
						equal = false
						break
					}
				}
				if equal {
					step := if needle.len > 1 { needle.len } else { 1 }
					it.pos = i + step
					return i
				}
			}
		}
	}
	it.pos = it.end
	return none
}

fn (mut matcher Matcher) substring_match_1_ascii(with_indices bool, haystack &[]u8, c u8, mut indices []u32) ?u16 {
	mut max_score := u16(0)
	mut max_pos := u32(0)
	if matcher.config.ignore_case && c >= `a` && c <= `z` {
		mut it := BytePrefilter{
			kind: .memchr2
			c1:   c
			c2:   c - 32
			end:  haystack.len
		}
		for {
			i := it.next(haystack, haystack) or { break }
			prev_char_class := if i > 0 {
				ascii_char_class(haystack[i - 1], &matcher.config)
			} else {
				matcher.config.initial_char_class
			}
			char_class := ascii_char_class(haystack[i], &matcher.config)
			bonus := matcher.config.bonus_for(prev_char_class, char_class)
			score := u16(bonus * bonus_first_char_multiplier + score_match)
			if score > max_score {
				max_pos = u32(i)
				max_score = score
				// can't get better than this
				if bonus >= matcher.config.bonus_boundary_white {
					break
				}
			}
		}
	} else {
		char_class := ascii_char_class(c, &matcher.config)
		mut it := BytePrefilter{
			kind: .memchr
			c1:   c
			end:  haystack.len
		}
		for {
			i := it.next(haystack, haystack) or { break }
			prev_char_class := if i > 0 {
				ascii_char_class(haystack[i - 1], &matcher.config)
			} else {
				matcher.config.initial_char_class
			}
			bonus := matcher.config.bonus_for(prev_char_class, char_class)
			score := u16(bonus * bonus_first_char_multiplier + score_match)
			if score > max_score {
				max_pos = u32(i)
				max_score = score
				// can't get better than this
				if bonus >= matcher.config.bonus_boundary_white {
					break
				}
			}
		}
	}
	if max_score == 0 {
		return none
	}

	if with_indices {
		indices << max_pos
	}
	return max_score
}

// substring_match_ascii_with_prefilter returns `(max_score, max_pos)`.
fn (mut matcher Matcher) substring_match_ascii_with_prefilter(haystack &[]u8, needle &[]u8, prefilter_len int, mut prefilter BytePrefilter) (u16, int) {
	mut max_score := u16(0)
	mut max_pos := 0
	for {
		i := prefilter.next(haystack, needle) or { break }
		prev_char_class := if i > 0 {
			ascii_char_class(haystack[i - 1], &matcher.config)
		} else {
			matcher.config.initial_char_class
		}
		char_class := ascii_char_class(haystack[i], &matcher.config)
		bonus := matcher.config.bonus_for(prev_char_class, char_class)
		score := u16(bonus * bonus_first_char_multiplier + score_match)
		if score > max_score && matcher.ascii_rest_matches(haystack, needle, i, prefilter_len) {
			max_pos = i
			max_score = score
			// can't get better than this
			if bonus >= matcher.config.bonus_boundary_white {
				break
			}
		}
	}
	return max_score, max_pos
}

// ascii_rest_matches compares the normalized
// `haystack[i + prefilter_len..min(i + needle.len, haystack.len)]` with
// `needle[prefilter_len..]` (Rust `Iterator::eq`, so lengths must match too).
fn (matcher &Matcher) ascii_rest_matches(haystack &[]u8, needle &[]u8, i int, prefilter_len int) bool {
	mut hay_end := i + needle.len
	if hay_end > haystack.len {
		hay_end = haystack.len
	}
	hay_start := i + prefilter_len
	if hay_end - hay_start != needle.len - prefilter_len {
		return false
	}
	for k in 0 .. hay_end - hay_start {
		if ascii_normalize(haystack[hay_start + k], &matcher.config) != needle[prefilter_len + k] {
			return false
		}
	}
	return true
}

fn (mut matcher Matcher) substring_match_ascii(with_indices bool, haystack_ &Utf32Str, needle_ &Utf32Str, mut indices []u32) ?u16 {
	return matcher.substring_match_ascii_bytes(with_indices, &haystack_.bytes, &needle_.bytes,
		haystack_, needle_, mut indices)
}

fn (mut matcher Matcher) substring_match_ascii_bytes(with_indices bool, haystack &[]u8, needle &[]u8, haystack_ &Utf32Str, needle_ &Utf32Str, mut indices []u32) ?u16 {
	mut max_score := u16(0)
	mut max_pos := 0
	if matcher.config.ignore_case {
		mut first_lower := -1
		for k, c in needle {
			if c >= `a` && c <= `z` {
				first_lower = k
				break
			}
		}
		if first_lower == 0 {
			// start with char do case insensitive search
			mut it := BytePrefilter{
				kind: .memchr2
				c1:   needle[0]
				c2:   needle[0] - 32
				end:  haystack.len - needle.len + 1
			}
			max_score, max_pos = matcher.substring_match_ascii_with_prefilter(haystack, needle,
				1, mut it)
			if max_score == 0 {
				return none
			}
		} else if first_lower == 1 {
			mut it := BytePrefilter{
				kind: .memchr
				c1:   needle[0]
				end:  haystack.len - needle.len + 1
			}
			max_score, max_pos = matcher.substring_match_ascii_with_prefilter(haystack, needle,
				1, mut it)
			if max_score == 0 {
				return none
			}
		} else if first_lower > 1 {
			// like the crate, the full needle is searched in
			// `haystack[..haystack.len() - needle.len() + len]`
			mut it := BytePrefilter{
				kind: .memmem
				end:  haystack.len - needle.len + first_lower
			}
			max_score, max_pos = matcher.substring_match_ascii_with_prefilter(haystack, needle,
				1, mut it)
			if max_score == 0 {
				return none
			}
		}
		// in case we don't have any letter in the needle
		// we can treat the search as case sensitive and use memmem directly which is way faster
	}

	if max_score == 0 {
		char_class := ascii_char_class(needle[0], &matcher.config)
		mut it := BytePrefilter{
			kind: .memmem
			end:  haystack.len
		}
		for {
			i := it.next(haystack, needle) or { break }
			prev_char_class := if i > 0 {
				ascii_char_class(haystack[i - 1], &matcher.config)
			} else {
				matcher.config.initial_char_class
			}
			bonus := matcher.config.bonus_for(prev_char_class, char_class)
			score := u16(bonus * bonus_first_char_multiplier + score_match)
			if score > max_score {
				max_pos = i
				max_score = score
				// can't get better than this
				if bonus >= matcher.config.bonus_boundary_white {
					break
				}
			}
		}
		if max_score == 0 {
			return none
		}
	}
	return matcher.calculate_score(with_indices, haystack_, needle_, max_pos, max_pos + needle.len, mut
		indices)
}

fn (mut matcher Matcher) substring_match_1_non_ascii(with_indices bool, haystack &[]rune, needle rune, start int, mut indices []u32) u16 {
	mut max_score := u16(0)
	mut max_pos := u32(0)
	mut prev_class := if start > 0 {
		char_char_class(haystack[start - 1], &matcher.config)
	} else {
		matcher.config.initial_char_class
	}
	for i in 0 .. haystack.len - start {
		c, char_class := char_class_and_normalize(haystack[start + i], &matcher.config)
		if c != needle {
			continue
		}
		// like the crate, prev_class only advances on matching characters
		bonus := matcher.config.bonus_for(prev_class, char_class)
		prev_class = char_class
		score := u16(bonus * bonus_first_char_multiplier + score_match)
		if score > max_score {
			max_pos = u32(i)
			max_score = score
			// can't get better than this
			if bonus >= matcher.config.bonus_boundary_white {
				break
			}
		}
	}

	if with_indices {
		indices << max_pos + u32(start)
	}
	return max_score
}

fn (mut matcher Matcher) substring_match_non_ascii(with_indices bool, haystack_ &Utf32Str, needle &Utf32Str, start int, mut indices []u32) ?u16 {
	return matcher.substring_match_non_ascii_runes(with_indices, &haystack_.codepoints, haystack_,
		needle, start, mut indices)
}

fn (mut matcher Matcher) substring_match_non_ascii_runes(with_indices bool, haystack &[]rune, haystack_ &Utf32Str, needle &Utf32Str, start int, mut indices []u32) ?u16 {
	mut max_score := u16(0)
	mut max_pos := 0
	mut prev_class := if start > 0 {
		char_char_class(haystack[start - 1], &matcher.config)
	} else {
		matcher.config.initial_char_class
	}
	needle_len := needle.len()
	end := haystack.len - needle_len
	first := needle.at(0)
	for i in 0 .. end - start {
		c, char_class := char_class_and_normalize(haystack[start + i], &matcher.config)
		if c != first {
			continue
		}
		bonus := matcher.config.bonus_for(prev_class, char_class)
		prev_class = char_class
		score := u16(bonus * bonus_first_char_multiplier + score_match)
		if score > max_score && matcher.non_ascii_rest_matches(haystack, needle, start + i + 1) {
			max_pos = i
			max_score = score
			// can't get better than this
			if bonus >= matcher.config.bonus_boundary_white {
				break
			}
		}
	}
	if max_score == 0 {
		return none
	}

	return matcher.calculate_score(with_indices, haystack_, needle, start + max_pos, start +
		max_pos + needle_len, mut indices)
}

// non_ascii_rest_matches compares the normalized
// `haystack[from..from + needle.len() - 1]` with `needle[1..]`.
fn (matcher &Matcher) non_ascii_rest_matches(haystack &[]rune, needle &Utf32Str, from int) bool {
	for k in 1 .. needle.len() {
		if char_normalize(haystack[from + k - 1], &matcher.config) != needle.at(k) {
			return false
		}
	}
	return true
}
