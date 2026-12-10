// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/prefilter.rs.
//
// The crate uses the `memchr` crate; `memchr`/`memrchr` and friends below are
// plain loops with the same results: indices relative to the searched range
// `haystack[from..to]`, or -1 for `None`.
module nucleomatcher

@[inline]
fn memchr(c u8, haystack &[]u8, from int, to int) int {
	for i in from .. to {
		if haystack[i] == c {
			return i - from
		}
	}
	return -1
}

@[inline]
fn memchr2(c1 u8, c2 u8, haystack &[]u8, from int, to int) int {
	for i in from .. to {
		b := haystack[i]
		if b == c1 || b == c2 {
			return i - from
		}
	}
	return -1
}

@[inline]
fn memrchr(c u8, haystack &[]u8, from int, to int) int {
	mut i := to
	for i > from {
		i--
		if haystack[i] == c {
			return i - from
		}
	}
	return -1
}

@[inline]
fn memrchr2(c1 u8, c2 u8, haystack &[]u8, from int, to int) int {
	mut i := to
	for i > from {
		i--
		b := haystack[i]
		if b == c1 || b == c2 {
			return i - from
		}
	}
	return -1
}

@[inline]
fn find_ascii_ignore_case(c u8, haystack &[]u8, from int, to int) int {
	if c >= `a` && c <= `z` {
		return memchr2(c, c - 32, haystack, from, to)
	}
	return memchr(c, haystack, from, to)
}

@[inline]
fn find_ascii_ignore_case_rev(c u8, haystack &[]u8, from int, to int) int {
	if c >= `a` && c <= `z` {
		return memrchr2(c, c - 32, haystack, from, to)
	}
	return memrchr(c, haystack, from, to)
}

// prefilter_ascii returns `(start, greedy_end, end)`.
fn (matcher &Matcher) prefilter_ascii(haystack &[]u8, needle &[]u8, only_greedy bool) ?(int, int, int) {
	// `haystack` in the crate is re-sliced as matching proceeds; here the
	// remaining haystack is always `haystack[greedy_end..]`.
	if matcher.config.ignore_case {
		start := find_ascii_ignore_case(needle[0], haystack, 0, haystack.len - needle.len + 1)
		if start < 0 {
			return none
		}
		mut greedy_end := start + 1
		for k in 1 .. needle.len {
			found := find_ascii_ignore_case(needle[k], haystack, greedy_end, haystack.len)
			if found < 0 {
				return none
			}
			greedy_end += found + 1
		}
		if only_greedy {
			return start, greedy_end, greedy_end
		}
		last := find_ascii_ignore_case_rev(needle[needle.len - 1], haystack, greedy_end,
			haystack.len)
		end := if last < 0 { greedy_end } else { greedy_end + last + 1 }
		return start, greedy_end, end
	}
	start := memchr(needle[0], haystack, 0, haystack.len - needle.len + 1)
	if start < 0 {
		return none
	}
	mut greedy_end := start + 1
	for k in 1 .. needle.len {
		found := memchr(needle[k], haystack, greedy_end, haystack.len)
		if found < 0 {
			return none
		}
		greedy_end += found + 1
	}
	if only_greedy {
		return start, greedy_end, greedy_end
	}
	last := memrchr(needle[needle.len - 1], haystack, greedy_end, haystack.len)
	end := if last < 0 { greedy_end } else { greedy_end + last + 1 }
	return start, greedy_end, end
}

// prefilter_non_ascii returns `(start, end)` for a unicode haystack.
fn (matcher &Matcher) prefilter_non_ascii(haystack &[]rune, needle &Utf32Str, only_greedy bool) ?(int, int) {
	mut needle_char := needle.get(0)
	mut start := -1
	for i in 0 .. haystack.len - needle.len() + 1 {
		if char_normalize(haystack[i], &matcher.config) == needle_char {
			start = i
			break
		}
	}
	if start < 0 {
		return none
	}
	needle_char = needle.last()
	if only_greedy {
		if haystack.len - start < needle.len() {
			return none
		}
		return start, start + 1
	}
	// position of the last match in haystack[start + 1..], counted from the back
	mut rev_pos := -1
	for k in 0 .. haystack.len - (start + 1) {
		if char_normalize(haystack[haystack.len - 1 - k], &matcher.config) == needle_char {
			rev_pos = k
			break
		}
	}
	if rev_pos < 0 {
		return none
	}
	end := haystack.len - rev_pos
	if end - start < needle.len() {
		return none
	}
	return start, end
}
