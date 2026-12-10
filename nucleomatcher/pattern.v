// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/pattern.rs.
// This module provides a slightly higher level API for matching strings.
module nucleomatcher

// CaseMatching selects how to treat a case mismatch between two characters.
// The crate's `Default` is `.smart`.
pub enum CaseMatching {
	// Characters never match their case folded version (`a != A`).
	respect
	// Characters always match their case folded version (`a == A`).
	ignore
	// Acts like `.ignore` if all characters in a pattern atom are
	// lowercase and like `.respect` otherwise.
	smart
}

// Normalization selects how to handle unicode normalization.
// The crate's `Default` is `.smart`.
pub enum Normalization {
	// Characters never match their normalized version (`a != ä`).
	never
	// Acts like `.never` if any character in a pattern atom would need to be
	// normalized. Otherwise normalization occurs (`a == ä` but `ä != a`).
	smart
}

// AtomKind is the kind of matching algorithm to run for an atom.
pub enum AtomKind {
	// Fuzzy matching where the needle must match any haystack characters
	// (match can contain gaps). This atom kind is used by default if no
	// special syntax is used. There is no negated fuzzy matching (too
	// many false positives).
	//
	// See also `Matcher.fuzzy_match`.
	fuzzy
	// The needle must match a contiguous sequence of haystack characters
	// without gaps. This atom kind is parsed from the following syntax:
	// `'foo` and `!foo` (negated).
	//
	// See also `Matcher.substring_match`.
	substring
	// The needle must match all leading haystack characters without gaps or
	// prefix. This atom kind is parsed from the following syntax: `^foo` and
	// `!^foo` (negated).
	//
	// See also `Matcher.prefix_match`.
	prefix
	// The needle must match all trailing haystack characters without gaps or
	// postfix. This atom kind is parsed from the following syntax: `foo$` and
	// `!foo$` (negated).
	//
	// See also `Matcher.postfix_match`.
	postfix
	// The needle must match all haystack characters without gaps or prefix.
	// This atom kind is parsed from the following syntax: `^foo$` and `!^foo$`
	// (negated).
	//
	// See also `Matcher.exact_match`.
	exact
}

// Atom is a single pattern component that is matched with a single `Matcher` function.
pub struct Atom {
pub mut:
	// Whether this pattern atom is a negative match.
	// A negative pattern atom will prevent haystacks matching it from
	// being matchend. It does not contribute to scoring/indices
	negative bool
	// The kind of match that this pattern performs
	kind AtomKind
mut:
	needle      Utf32Str
	ignore_case bool
	normalize   bool
}

// Atom.new creates a single `Atom` from a string by performing unicode
// normalization and case folding (if necessary). Optionally `\ ` can
// be escaped to ` `.
pub fn Atom.new(needle &string, case_matching CaseMatching, normalize Normalization, kind AtomKind, escape_whitespace bool) Atom {
	return Atom.new_inner(needle, case_matching, normalize, kind, escape_whitespace, false)
}

fn Atom.new_inner(needle_text &string, case_matching CaseMatching, normalization Normalization, kind AtomKind, escape_whitespace bool, append_dollar bool) Atom {
	needle := *needle_text
	mut ignore_case := false
	mut normalize_ := normalization == .smart
	if is_ascii_string(&needle) {
		mut bytes := []u8{cap: needle.len + 1}
		if escape_whitespace {
			// `split_once("\\ ")` followed by `split("\\ ")` joined with ' ':
			// every non-overlapping `\ ` (left to right) becomes ` `
			mut i := 0
			for i < needle.len {
				if needle[i] == `\\` && i + 1 < needle.len && needle[i + 1] == ` ` {
					bytes << ` `
					i += 2
				} else {
					bytes << needle[i]
					i++
				}
			}
		} else {
			for i in 0 .. needle.len {
				bytes << needle[i]
			}
		}

		match case_matching {
			.ignore {
				ignore_case = true
				for i in 0 .. bytes.len {
					if bytes[i] >= `A` && bytes[i] <= `Z` {
						bytes[i] += 32
					}
				}
			}
			.smart {
				mut any_upper := false
				for b in bytes {
					if b >= `A` && b <= `Z` {
						any_upper = true
						break
					}
				}
				ignore_case = !any_upper
			}
			.respect {
				ignore_case = false
			}
		}
		if append_dollar {
			bytes << `$`
		}
		return Atom{
			kind:        kind
			needle:      Utf32Str{
				kind:  .ascii
				bytes: bytes
			}
			negative:    false
			ignore_case: ignore_case
			normalize:   normalize_
		}
	}
	mut needle_ := []rune{cap: needle.len}
	ignore_case = case_matching == .ignore || case_matching == .smart
	normalize_ = normalization == .smart
	chars := graphemes(&needle)
	if escape_whitespace {
		// Unlike the ASCII branch, the crate keeps the backslash of an
		// escaped space here and emits an extra backslash before any other
		// character that follows a backslash. That behaviour is kept.
		mut saw_backslash := false
		for c_ in chars {
			mut c := c_
			if saw_backslash {
				if c == ` ` {
					needle_ << ` `
					saw_backslash = false
					continue
				} else {
					needle_ << `\\`
				}
			}
			saw_backslash = c == `\\`
			match case_matching {
				.ignore { c = to_lower_case(c) }
				.smart { ignore_case = ignore_case && !is_upper_case(c) }
				.respect {}
			}
			match normalization {
				.smart { normalize_ = normalize_ && normalize(c) == c }
				.never {}
			}
			needle_ << c
		}
	} else {
		for c_ in chars {
			mut c := c_
			match case_matching {
				.ignore { c = to_lower_case(c) }
				.smart { ignore_case = ignore_case && !is_upper_case(c) }
				.respect {}
			}
			match normalization {
				.smart { normalize_ = normalize_ && normalize(c) == c }
				.never {}
			}
			needle_ << c
		}
	}
	if append_dollar {
		needle_ << `$`
	}
	return Atom{
		kind:        kind
		needle:      Utf32Str{
			kind:       .unicode
			codepoints: needle_
		}
		negative:    false
		ignore_case: ignore_case
		normalize:   normalize_
	}
}

// Atom.parse parses a pattern atom from a string. Some special trailing and
// leading characters can be used to control the atom kind. See `AtomKind` for
// details.
pub fn Atom.parse(raw_text &string, case_matching CaseMatching, normalize Normalization) Atom {
	raw := *raw_text
	// `atom` is raw[lo..hi]
	mut lo := 0
	mut hi := raw.len
	mut invert := false
	if hi - lo >= 1 && raw[lo] == `!` {
		lo++
		invert = true
	} else if hi - lo >= 2 && raw[lo] == `\\` && raw[lo + 1] == `!` {
		lo++
	}

	mut kind := AtomKind.fuzzy
	if hi - lo >= 1 && raw[lo] == `^` {
		lo++
		kind = .prefix
	} else if hi - lo >= 1 && raw[lo] == `'` {
		lo++
		kind = .substring
	} else if hi - lo >= 2 && raw[lo] == `\\` && (raw[lo + 1] == `^` || raw[lo + 1] == `'`) {
		lo++
		kind = .fuzzy
	}

	mut append_dollar := false
	if hi - lo >= 2 && raw[hi - 2] == `\\` && raw[hi - 1] == `$` {
		append_dollar = true
		hi -= 2
	} else if hi - lo >= 1 && raw[hi - 1] == `$` {
		kind = if kind == .fuzzy { AtomKind.postfix } else { AtomKind.exact }
		hi -= 1
	}

	if invert && kind == .fuzzy {
		kind = .substring
	}

	atom := raw[lo..hi]
	mut pattern := Atom.new_inner(&atom, case_matching, normalize, kind, true, append_dollar)
	pattern.negative = invert
	return pattern
}

fn (atom &Atom) run_match(haystack &Utf32Str, mut matcher Matcher) ?u16 {
	return match atom.kind {
		.exact { matcher.exact_match(haystack, &atom.needle) }
		.fuzzy { matcher.fuzzy_match(haystack, &atom.needle) }
		.substring { matcher.substring_match(haystack, &atom.needle) }
		.prefix { matcher.prefix_match(haystack, &atom.needle) }
		.postfix { matcher.postfix_match(haystack, &atom.needle) }
	}
}

// score matches this pattern against `haystack` (using the allocation and
// configuration from `matcher`) and calculates a ranking score.
//
// *Note:* The `ignore_case` and `normalize` settings of the matcher are
// overwritten to match the casing of each pattern atom.
pub fn (atom &Atom) score(haystack &Utf32Str, mut matcher Matcher) ?u16 {
	matcher.config.ignore_case = atom.ignore_case
	matcher.config.normalize = atom.normalize
	if atom.negative {
		if _ := atom.run_match(haystack, mut matcher) {
			return none
		}
		return 0
	}
	return atom.run_match(haystack, mut matcher)
}

// indices matches this pattern against `haystack` (using the allocation and
// configuration from `matcher`), calculates a ranking score and appends the
// match indices to `indices`.
//
// *Note:* The `ignore_case` and `normalize` settings of the matcher are
// overwritten to match the casing of each pattern atom.
//
// *Note:* The `indices` array is not cleared by this function.
pub fn (atom &Atom) indices(haystack &Utf32Str, mut matcher Matcher, mut indices []u32) ?u16 {
	matcher.config.ignore_case = atom.ignore_case
	matcher.config.normalize = atom.normalize
	if atom.negative {
		if _ := atom.run_match(haystack, mut matcher) {
			return none
		}
		return 0
	}
	return match atom.kind {
		.exact { matcher.exact_indices(haystack, &atom.needle, mut indices) }
		.fuzzy { matcher.fuzzy_indices(haystack, &atom.needle, mut indices) }
		.substring { matcher.substring_indices(haystack, &atom.needle, mut indices) }
		.prefix { matcher.prefix_indices(haystack, &atom.needle, mut indices) }
		.postfix { matcher.postfix_indices(haystack, &atom.needle, mut indices) }
	}
}

// needle_text returns (a copy of) the needle text that is passed to the
// matcher. All indices produced by the `indices` functions produce char
// indices used to index this text.
pub fn (atom &Atom) needle_text() Utf32Str {
	return atom.needle.clone()
}

pub fn (atom &Atom) clone() Atom {
	return Atom{
		negative:    atom.negative
		kind:        atom.kind
		needle:      atom.needle.clone()
		ignore_case: atom.ignore_case
		normalize:   atom.normalize
	}
}

// AtomMatch is an item returned by `Atom.match_list`.
pub struct AtomMatch {
pub:
	item  string
	score u16
}

// match_list is a convenience function to easily match (and sort) a
// (relatively small) list of inputs, highest score first (stable).
//
// *Note* This function is not recommended for building a full fuzzy
// matching application that can match large numbers of matches (like all
// files in a directory) as all matching is done on the current thread.
pub fn (atom &Atom) match_list(items &[]string, mut matcher Matcher) []AtomMatch {
	mut out := []AtomMatch{cap: items.len}
	if atom.needle.is_empty() {
		for i in 0 .. items.len {
			out << AtomMatch{
				item:  items[i].clone()
				score: 0
			}
		}
		return out
	}
	mut scored := []ScoredIndex{}
	for i in 0 .. items.len {
		item := items[i].clone()
		haystack := Utf32Str.new(&item)
		if score := atom.score(&haystack, mut matcher) {
			scored << ScoredIndex{
				index: i
				score: score
			}
		}
	}
	sorted := sort_by_score_desc(&scored)
	for s in sorted {
		out << AtomMatch{
			item:  items[s.index].clone()
			score: u16(s.score)
		}
	}
	return out
}

// pattern_atoms splits a pattern into atoms at spaces that are not preceded
// by a backslash. Like the crate's `str::split`, empty atoms are returned.
fn pattern_atoms(pattern_text &string) []string {
	pattern := *pattern_text
	mut atoms := []string{}
	mut saw_backslash := false
	mut start := 0
	// ' ' and '\\' are ASCII, so scanning bytes gives the same result as the
	// crate's scan over chars (a non-ASCII char only resets `saw_backslash`).
	for i in 0 .. pattern.len {
		c := pattern[i]
		if c == ` ` && !saw_backslash {
			atoms << pattern[start..i]
			start = i + 1
			continue
		}
		saw_backslash = c == `\\`
	}
	atoms << pattern[start..pattern.len]
	return atoms
}

// Pattern is a text pattern made up of (potentially multiple) atoms.
pub struct Pattern {
pub mut:
	// The individual pattern (words) in this pattern
	atoms []Atom
}

// Pattern.new creates a pattern where each word is matched individually
// (whitespaces can be escaped with `\`). Otherwise no parsing is performed
// (so $, !, ' and ^ don't receive special treatment). If you want to match
// the entire pattern as a single needle use a single `Atom` instead.
pub fn Pattern.new(pattern &string, case_matching CaseMatching, normalize Normalization, kind AtomKind) Pattern {
	parts := pattern_atoms(pattern)
	mut atoms := []Atom{}
	for i in 0 .. parts.len {
		atom := Atom.new(&parts[i], case_matching, normalize, kind, true)
		if !atom.needle.is_empty() {
			atoms << atom
		}
	}
	return Pattern{
		atoms: atoms
	}
}

// Pattern.parse creates a pattern where each word is matched individually
// (whitespaces can be escaped with `\`). And $, !, ' and ^ at word boundaries
// will cause different matching behaviour (see `AtomKind`). These can be
// escaped with backslash.
pub fn Pattern.parse(pattern &string, case_matching CaseMatching, normalize Normalization) Pattern {
	parts := pattern_atoms(pattern)
	mut atoms := []Atom{}
	for i in 0 .. parts.len {
		atom := Atom.parse(&parts[i], case_matching, normalize)
		if !atom.needle.is_empty() {
			atoms << atom
		}
	}
	return Pattern{
		atoms: atoms
	}
}

// PatternMatch is an item returned by `Pattern.match_list`.
pub struct PatternMatch {
pub:
	item  string
	score u32
}

// match_list is a convenience function to easily match (and sort) a
// (relatively small) list of inputs, highest score first (stable).
//
// *Note* This function is not recommended for building a full fuzzy
// matching application that can match large numbers of matches (like all
// files in a directory) as all matching is done on the current thread.
pub fn (pattern &Pattern) match_list(items &[]string, mut matcher Matcher) []PatternMatch {
	mut out := []PatternMatch{cap: items.len}
	if pattern.atoms.len == 0 {
		for i in 0 .. items.len {
			out << PatternMatch{
				item:  items[i].clone()
				score: 0
			}
		}
		return out
	}
	mut scored := []ScoredIndex{}
	for i in 0 .. items.len {
		item := items[i].clone()
		haystack := Utf32Str.new(&item)
		if score := pattern.score(&haystack, mut matcher) {
			scored << ScoredIndex{
				index: i
				score: score
			}
		}
	}
	sorted := sort_by_score_desc(&scored)
	for s in sorted {
		out << PatternMatch{
			item:  items[s.index].clone()
			score: s.score
		}
	}
	return out
}

// score matches this pattern against `haystack` (using the allocation and
// configuration from `matcher`) and calculates a ranking score: the sum of
// the atom scores, or `none` if any atom does not match.
//
// *Note:* The `ignore_case` and `normalize` settings of the matcher are
// overwritten to match the casing of each pattern atom.
pub fn (pattern &Pattern) score(haystack &Utf32Str, mut matcher Matcher) ?u32 {
	if pattern.atoms.len == 0 {
		return 0
	}
	mut score := u32(0)
	for i in 0 .. pattern.atoms.len {
		score += u32(pattern.atoms[i].score(haystack, mut matcher)?)
	}
	return score
}

// indices matches this pattern against `haystack` (using the allocation and
// configuration from `matcher`), calculates a ranking score and appends the
// match indices to `indices`.
//
// *Note:* The `ignore_case` and `normalize` settings of the matcher are
// overwritten to match the casing of each pattern atom.
//
// *Note:* The indices for each atom are calculated individually and simply
// appended to the `indices` array and not deduplicated/sorted. This allows
// associating the match indices to their source atom. If required (like for
// highlighting) unique/sorted indices can be obtained with `indices.sort()`
// followed by removing duplicates.
pub fn (pattern &Pattern) indices(haystack &Utf32Str, mut matcher Matcher, mut indices []u32) ?u32 {
	if pattern.atoms.len == 0 {
		return 0
	}
	mut score := u32(0)
	for i in 0 .. pattern.atoms.len {
		score += u32(pattern.atoms[i].indices(haystack, mut matcher, mut indices)?)
	}
	return score
}

// reparse refreshes this pattern by reparsing it from a string. This is
// equivalent to constructing a new pattern using `Pattern.parse`.
pub fn (mut pattern Pattern) reparse(text &string, case_matching CaseMatching, normalize Normalization) {
	pattern.atoms.clear()
	parts := pattern_atoms(text)
	for i in 0 .. parts.len {
		atom := Atom.parse(&parts[i], case_matching, normalize)
		if atom.needle.is_empty() {
			continue
		}
		pattern.atoms << atom
	}
}

pub fn (pattern &Pattern) clone() Pattern {
	mut atoms := []Atom{cap: pattern.atoms.len}
	for i in 0 .. pattern.atoms.len {
		atoms << pattern.atoms[i].clone()
	}
	return Pattern{
		atoms: atoms
	}
}

struct ScoredIndex {
	index int
	score u32
}

// sort_by_score_desc is a stable sort by descending score, like the crate's
// `sort_by_key(|(_, score)| Reverse(*score))`.
fn sort_by_score_desc(items &[]ScoredIndex) []ScoredIndex {
	mut src := items.clone()
	mut dst := []ScoredIndex{len: items.len}
	mut width := 1
	for width < src.len {
		mut lo := 0
		for lo < src.len {
			mid := if lo + width < src.len { lo + width } else { src.len }
			hi := if lo + 2 * width < src.len { lo + 2 * width } else { src.len }
			mut a := lo
			mut b := mid
			for k in lo .. hi {
				if a < mid && (b >= hi || src[a].score >= src[b].score) {
					dst[k] = src[a]
					a++
				} else {
					dst[k] = src[b]
					b++
				}
			}
			lo = hi
		}
		for k in 0 .. src.len {
			src[k] = dst[k]
		}
		width *= 2
	}
	return src
}
