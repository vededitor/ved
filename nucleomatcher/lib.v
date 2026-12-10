// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/lib.rs.
//
// `nucleomatcher` is the matcher implementation of the `nucleo` fuzzy finder:
// fzf-like fuzzy, substring, prefix, postfix and exact matching that returns
// the same scores and match indices as the Rust crate.
//
// For almost all usecases the pattern API should be used instead of calling
// the matcher methods directly. `Pattern.parse` constructs a single `Atom` (a
// single match operation) for each word, and special characters select the
// kind of match (see `AtomKind`). `Pattern.new` matches words literally.
//
// ```v
// import nucleomatcher { CaseMatching, Config, Matcher, Normalization, Pattern, Utf32Str }
//
// mut matcher := Matcher.new(Config.default().match_paths())
// query := 'foo bar'
// pattern := Pattern.parse(&query, .ignore, .smart)
// path := 'foo/bar'
// haystack := Utf32Str.new(&path)
// score := pattern.score(&haystack, mut matcher) or { 0 } // 168
// mut indices := []u32{}
// pattern.indices(&haystack, mut matcher, mut indices) or { 0 }
// ```
//
// Ownership notes for the V version: haystacks and needles are `Utf32Str`
// values that the matcher only borrows (`&Utf32Str`), the `indices` argument
// is a mutable array that is appended to and never cleared, and the
// `Matcher` must be passed as `mut`. Matching is limited to 2^31-1
// codepoints (V array lengths are `int`).
module nucleomatcher

// Matcher is a matcher engine that can execute (fuzzy) matches.
//
// A matcher contains **heap allocated** scratch memory that is reused during
// matching. This scratch memory is fairly large (around 135KB) so creating a
// matcher is expensive; reuse one matcher for many matches.
//
// All `.._match` functions will not compute the indices of the matched
// characters. These should be used to prefilter to filter and rank all
// matches. All `.._indices` functions will also compute the indices of the
// matched characters but are slower compared to the `..match` variant. These
// should be used when rendering the best N matches. Note that the `indices`
// argument is **never cleared**. This allows running multiple different
// matches on the same haystack and merging the indices by sorting and
// deduplicating the array.
//
// The `needle` argument for each function must always be normalized by the
// caller (unicode normalization and case folding). Otherwise, the matcher
// may fail to produce a match. `Pattern` and `Atom` preprocess needles and
// **should usually be preferred over invoking the matcher directly**.
// Additionally it's recommend to perform separate matches for each word in
// the needle. Consider the following example:
//
// If `foo bar` is used as the needle it matches both `foo test baaar` and
// `foo hello-world bar`. However, `foo test baaar` will receive a higher
// score than `foo hello-world bar`. `baaar` contains a 2 character gap which
// will receive a penalty and therefore the user will likely expect it to rank
// lower. However, if `foo bar` is matched as a single query `hello-world` and
// `test` are both considered gaps too. As `hello-world` is a much longer gap
// then `test` the extra penalty for `baaar` is canceled out. If both words
// are matched individually the interspersed words do not receive a penalty and
// `foo hello-world bar` ranks higher.
//
// In general nucleo is a **substring matching tool** (except for the prefix/
// postfix matching modes) with no penalty assigned to matches that start
// later within the same pattern (which enables matching words individually
// as shown above). If patterns show a large variety in length and the syntax
// described above is not used it may be preferable to give preference to
// matches closer to the start of a haystack. To accommodate that usecase the
// `prefer_prefix` option can be set to true.
pub struct Matcher {
pub mut:
	config Config
mut:
	slab MatrixSlab
}

// Matcher.new creates a new matcher instance, note that this will eagerly
// allocate a fairly large chunk of heap memory (around 135KB) so matchers
// should be reused if called often (like in a loop).
pub fn Matcher.new(config Config) Matcher {
	return Matcher{
		config: config
		slab:   MatrixSlab.new()
	}
}

// Matcher.default creates a matcher with `Config.default()`.
pub fn Matcher.default() Matcher {
	return Matcher.new(Config.default())
}

// clone returns a matcher with the same config and fresh scratch memory.
pub fn (matcher &Matcher) clone() Matcher {
	return Matcher.new(matcher.config)
}

// fuzzy_match finds the fuzzy match with the highest score in the `haystack`.
//
// This functions has `O(mn)` time complexity for short inputs.
// To avoid slowdowns it automatically falls back to greedy matching
// (`fuzzy_match_greedy`) for large needles and haystacks.
pub fn (mut matcher Matcher) fuzzy_match(haystack &Utf32Str, needle &Utf32Str) ?u16 {
	mut indices := []u32{}
	return matcher.fuzzy_matcher_impl(false, haystack, needle, mut indices)
}

// fuzzy_indices finds the fuzzy match with the highest score in the
// `haystack` and appends its indices to `indices`.
pub fn (mut matcher Matcher) fuzzy_indices(haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	return matcher.fuzzy_matcher_impl(true, haystack, needle, mut indices)
}

fn (mut matcher Matcher) fuzzy_matcher_impl(with_indices bool, haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	if needle.len() > haystack.len() {
		return none
	}
	if needle.is_empty() {
		return 0
	}
	if needle.len() == haystack.len() {
		return matcher.exact_match_impl(with_indices, haystack, needle, 0, haystack.len(), mut
			indices)
	}
	if haystack.is_ascii() && needle.is_ascii() {
		if needle.len() == 1 {
			return matcher.substring_match_1_ascii(with_indices, &haystack.bytes, needle.bytes[0], mut
				indices)
		}
		start, greedy_end, end := matcher.prefilter_ascii(&haystack.bytes, &needle.bytes,
			false)?
		if needle.len() == end - start {
			return matcher.calculate_score(with_indices, haystack, needle, start, greedy_end, mut
				indices)
		}
		return matcher.fuzzy_match_optimal(with_indices, haystack, needle, start, greedy_end,
			end, mut indices)
	}
	if haystack.is_ascii() {
		// a purely ascii haystack can never be transformed to match
		// a needle that contains non-ascii chars since we don't allow gaps
		return none
	}
	// unicode haystack, ascii or unicode needle
	if needle.len() == 1 {
		start, _ := matcher.prefilter_non_ascii(&haystack.codepoints, needle, true)?
		return matcher.substring_match_1_non_ascii(with_indices, &haystack.codepoints,
			needle.at(0), start, mut indices)
	}
	start, end := matcher.prefilter_non_ascii(&haystack.codepoints, needle, false)?
	if needle.len() == end - start {
		return matcher.exact_match_impl(with_indices, haystack, needle, start, end, mut indices)
	}
	return matcher.fuzzy_match_optimal(with_indices, haystack, needle, start, start + 1, end, mut
		indices)
}

// fuzzy_match_greedy greedily finds a fuzzy match in the `haystack`.
//
// This functions has `O(n)` time complexity but may provide unintutive
// (non-optimal) indices and scores. Usually `fuzzy_match` should be preferred.
pub fn (mut matcher Matcher) fuzzy_match_greedy(haystack &Utf32Str, needle &Utf32Str) ?u16 {
	mut indices := []u32{}
	return matcher.fuzzy_match_greedy_impl(false, haystack, needle, mut indices)
}

// fuzzy_indices_greedy greedily finds a fuzzy match in the `haystack` and
// appends its indices to `indices`.
pub fn (mut matcher Matcher) fuzzy_indices_greedy(haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	return matcher.fuzzy_match_greedy_impl(true, haystack, needle, mut indices)
}

fn (mut matcher Matcher) fuzzy_match_greedy_impl(with_indices bool, haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	if needle.len() > haystack.len() {
		return none
	}
	if needle.is_empty() {
		return 0
	}
	if needle.len() == haystack.len() {
		return matcher.exact_match_impl(with_indices, haystack, needle, 0, haystack.len(), mut
			indices)
	}
	if haystack.is_ascii() && needle.is_ascii() {
		start, greedy_end, _ := matcher.prefilter_ascii(&haystack.bytes, &needle.bytes,
			true)?
		if needle.len() == greedy_end - start {
			return matcher.calculate_score(with_indices, haystack, needle, start, greedy_end, mut
				indices)
		}
		return matcher.fuzzy_match_greedy_(with_indices, haystack, needle, start, greedy_end, mut
			indices)
	}
	if haystack.is_ascii() {
		// a purely ascii haystack can never be transformed to match
		// a needle that contains non-ascii chars since we don't allow gaps
		return none
	}
	start, _ := matcher.prefilter_non_ascii(&haystack.codepoints, needle, true)?
	return matcher.fuzzy_match_greedy_(with_indices, haystack, needle, start, start + 1, mut
		indices)
}

// substring_match finds the substring match with the highest score in the `haystack`.
//
// This functions has `O(nm)` time complexity. However many cases can
// be significantly accelerated using prefilters so it's usually very fast
// in practice.
pub fn (mut matcher Matcher) substring_match(haystack &Utf32Str, needle &Utf32Str) ?u16 {
	mut indices := []u32{}
	return matcher.substring_match_impl(false, haystack, needle, mut indices)
}

// substring_indices finds the substring match with the highest score in the
// `haystack` and appends its indices to `indices`.
pub fn (mut matcher Matcher) substring_indices(haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	return matcher.substring_match_impl(true, haystack, needle, mut indices)
}

fn (mut matcher Matcher) substring_match_impl(with_indices bool, haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	if needle.len() > haystack.len() {
		return none
	}
	if needle.is_empty() {
		return 0
	}
	if needle.len() == haystack.len() {
		return matcher.exact_match_impl(with_indices, haystack, needle, 0, haystack.len(), mut
			indices)
	}
	if haystack.is_ascii() && needle.is_ascii() {
		if needle.len() == 1 {
			return matcher.substring_match_1_ascii(with_indices, &haystack.bytes, needle.bytes[0], mut
				indices)
		}
		return matcher.substring_match_ascii(with_indices, haystack, needle, mut indices)
	}
	if haystack.is_ascii() {
		// a purely ascii haystack can never be transformed to match
		// a needle that contains non-ascii chars since we don't allow gaps
		return none
	}
	if needle.len() == 1 {
		start, _ := matcher.prefilter_non_ascii(&haystack.codepoints, needle, true)?
		return matcher.substring_match_1_non_ascii(with_indices, &haystack.codepoints,
			needle.at(0), start, mut indices)
	}
	start, _ := matcher.prefilter_non_ascii(&haystack.codepoints, needle, false)?
	return matcher.substring_match_non_ascii(with_indices, haystack, needle, start, mut indices)
}

// exact_match checks whether needle and haystack match exactly (ignoring
// surrounding whitespace in the haystack unless the needle starts or ends with
// whitespace).
//
// This functions has `O(n)` time complexity.
pub fn (mut matcher Matcher) exact_match(haystack &Utf32Str, needle &Utf32Str) ?u16 {
	mut indices := []u32{}
	return matcher.exact_impl(false, haystack, needle, mut indices)
}

// exact_indices checks whether needle and haystack match exactly and appends
// the match indices to `indices`.
pub fn (mut matcher Matcher) exact_indices(haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	return matcher.exact_impl(true, haystack, needle, mut indices)
}

fn (mut matcher Matcher) exact_impl(with_indices bool, haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	if needle.is_empty() {
		return 0
	}
	mut leading_space := 0
	mut trailing_space := 0
	if !rune_is_whitespace(needle.first()) {
		leading_space = haystack.leading_white_space()
	}
	if !rune_is_whitespace(needle.last()) {
		trailing_space = haystack.trailing_white_space()
	}
	// avoid wraparound in size check
	if trailing_space == haystack.len() {
		return none
	}
	return matcher.exact_match_impl(with_indices, haystack, needle, leading_space, haystack.len() - trailing_space, mut
		indices)
}

// prefix_match checks whether needle is a prefix of the haystack.
//
// This functions has `O(n)` time complexity.
pub fn (mut matcher Matcher) prefix_match(haystack &Utf32Str, needle &Utf32Str) ?u16 {
	mut indices := []u32{}
	return matcher.prefix_impl(false, haystack, needle, mut indices)
}

// prefix_indices checks whether needle is a prefix of the haystack and
// appends the match indices to `indices`.
pub fn (mut matcher Matcher) prefix_indices(haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	return matcher.prefix_impl(true, haystack, needle, mut indices)
}

fn (mut matcher Matcher) prefix_impl(with_indices bool, haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	if needle.is_empty() {
		return 0
	}
	mut leading_space := 0
	if !rune_is_whitespace(needle.first()) {
		leading_space = haystack.leading_white_space()
	}
	if haystack.len() - leading_space < needle.len() {
		return none
	}
	return matcher.exact_match_impl(with_indices, haystack, needle, leading_space, needle.len() +
		leading_space, mut indices)
}

// postfix_match checks whether needle is a postfix of the haystack.
//
// This functions has `O(n)` time complexity.
pub fn (mut matcher Matcher) postfix_match(haystack &Utf32Str, needle &Utf32Str) ?u16 {
	mut indices := []u32{}
	return matcher.postfix_impl(false, haystack, needle, mut indices)
}

// postfix_indices checks whether needle is a postfix of the haystack and
// appends the match indices to `indices`.
pub fn (mut matcher Matcher) postfix_indices(haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	return matcher.postfix_impl(true, haystack, needle, mut indices)
}

fn (mut matcher Matcher) postfix_impl(with_indices bool, haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	if needle.is_empty() {
		return 0
	}
	mut trailing_spaces := 0
	if !rune_is_whitespace(needle.last()) {
		trailing_spaces = haystack.trailing_white_space()
	}
	if haystack.len() - trailing_spaces < needle.len() {
		return none
	}
	return matcher.exact_match_impl(with_indices, haystack, needle, haystack.len() - needle.len() - trailing_spaces,
		haystack.len() - trailing_spaces, mut indices)
}

fn (mut matcher Matcher) exact_match_impl(with_indices bool, haystack &Utf32Str, needle &Utf32Str, start int, end int, mut indices []u32) ?u16 {
	if needle.len() != end - start {
		return none
	}
	if haystack.is_ascii() && needle.is_ascii() {
		matched := if matcher.config.ignore_case {
			matcher.ascii_range_eq(&haystack.bytes, &needle.bytes, start)
		} else {
			// like the crate, the whole haystack is compared with the needle
			haystack.bytes == needle.bytes
		}
		if !matched {
			return none
		}
	} else if haystack.is_ascii() {
		// a purely ascii haystack can never be transformed to match
		// a needle that contains non-ascii chars since we don't allow gaps
		return none
	} else {
		for i in 0 .. needle.len() {
			if char_normalize(haystack.codepoints[start + i], &matcher.config) != needle.normalize_at(i, &matcher.config) {
				return none
			}
		}
	}
	return matcher.calculate_score(with_indices, haystack, needle, start, end, mut indices)
}

fn (matcher &Matcher) ascii_range_eq(haystack &[]u8, needle &[]u8, start int) bool {
	for i in 0 .. needle.len {
		if ascii_normalize(haystack[start + i], &matcher.config) != ascii_normalize(needle[i], &matcher.config) {
			return false
		}
	}
	return true
}
