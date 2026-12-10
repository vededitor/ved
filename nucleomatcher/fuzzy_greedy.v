// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/fuzzy_greedy.rs.
module nucleomatcher

// fuzzy_match_greedy_ is the greedy fallback algorithm, much faster (linear
// time) but reported scores/indicies might not be the best match.
// The crate's `H::ASCII` and `N::ASCII` are the forms of `haystack` and `needle`.
fn (mut matcher Matcher) fuzzy_match_greedy_(with_indices bool, haystack &Utf32Str, needle &Utf32Str, start_ int, end_ int, mut indices []u32) ?u16 {
	mut start := start_
	mut end := end_
	both_ascii := haystack.is_ascii() && needle.is_ascii()
	first_char_end := if both_ascii { start + 1 } else { end }
	needle_len := needle.len()
	// 'nonascii: block
	if !both_ascii {
		// needle_iter = needle[1..]
		if needle_len > 1 {
			mut needle_pos := 1
			mut needle_char := needle.at(needle_pos)
			mut found := false
			for i in 0 .. haystack.len() - first_char_end {
				c := haystack.normalize_at(first_char_end + i, &matcher.config)
				if c == needle_char {
					if needle_pos + 1 >= needle_len {
						// we found a match so we are now in the same state
						// as the prefilter would produce
						end = first_char_end + i + 1
						found = true
						break
					}
					needle_pos++
					needle_char = needle.at(needle_pos)
				}
			}
			if !found {
				// some needle chars were not matched bail out
				return none
			}
		}
	}
	// minimize the greedly match by greedy matching in reverse

	mut needle_pos := needle_len - 1
	mut needle_char := needle.at(needle_pos)
	mut i := end - start
	for i > 0 {
		i--
		c := haystack.normalize_at(start + i, &matcher.config)
		if c == needle_char {
			if needle_pos == 0 {
				start += i
				break
			}
			needle_pos--
			needle_char = needle.at(needle_pos)
		}
	}
	return matcher.calculate_score(with_indices, haystack, needle, start, end, mut indices)
}
