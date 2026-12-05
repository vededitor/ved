// SPDX-License-Identifier: GPL-3.0-or-later
module utilcore

pub interface UnicodeHost {
mut:
	case_insensitive_compare(left &string, right &string) int
	compile_regex(pattern &string) !Handle
	regex_matches(regex &Handle, text &string) []ByteRange
}

// A way to sort strings with starting numbers numerically first, falling back to alphanumeric one,
// case-insensitive.
//
// This is useful for turning regular alphanumerically sorted sequences as `1-abc, 10, 11-def, .., 2, 21-abc`
// into `1-abc, 2, 10, 11-def, .., 21-abc`
pub struct NumericPrefixWithSuffix['a] {
pub:
	prefix ?u64
	suffix &'a string
}

pub fn from_numeric_prefixed_str['a](value &'a string) NumericPrefixWithSuffix['a] {
	mut i := 0
	mut number := u64(0)
	mut overflow := false
	for i < value.len && (*value)[i] >= `0` && (*value)[i] <= `9` {
		digit := u64((*value)[i] - `0`)
		if number > (u64(0xffffffffffffffff) - digit) / 10 {
			overflow = true
		} else {
			number = number * 10 + digit
		}
		i++
	}
	return NumericPrefixWithSuffix['a]{ prefix: if i == 0 || overflow { none } else { ?u64(number) }, suffix: &(*value)[i..] }
}

// When dealing with equality, we need to consider the case of the strings to achieve strict equality
// to handle cases like "a" < "A" instead of "a" == "A".
pub fn (value &NumericPrefixWithSuffix['a]) cmp['a, 'b](other &NumericPrefixWithSuffix['b], mut host UnicodeHost) int {
	if left := value.prefix {
		if right := other.prefix {
			if left < right { return -1 }
			if left > right { return 1 }
		} else {
			return -1
		}
	} else if other.prefix != none {
		return 1
	}
	order := host.case_insensitive_compare(value.suffix, other.suffix)
	if order != 0 { return order }
	if *value.suffix < *other.suffix { return 1 }
	if *value.suffix > *other.suffix { return -1 }
	return 0
}

pub fn (value &NumericPrefixWithSuffix['a]) partial_cmp['a, 'b](other &NumericPrefixWithSuffix['b], mut host UnicodeHost) ?int {
	return value.cmp(other, mut host)
}

pub struct RegexState implements Owned {
mut:
	compiled []Handle
}

pub fn regex_cache() SharedCell[RegexState] { return shared_cell(RegexState{}) }

pub const emoji_pattern = '(\\p{Emoji}|‍)'

pub fn emoji_regex(cache &SharedCell[RegexState], mut host UnicodeHost) Handle {
	mut guard := write_recover(cache)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.compiled.len == 0 {
		state.compiled << host.compile_regex(&emoji_pattern) or { panic(err.msg()) }
	}
	return state.compiled[0].clone()
}

// Returns true if the given string consists of emojis only.
// E.g. "👨‍👩‍👧‍👧👋" will return true, but "👋!" will return false.
pub fn word_consists_of_emojis(value &string, cache &SharedCell[RegexState], mut host UnicodeHost) bool {
	mut regex := emoji_regex(cache, mut host)
	defer { regex.drop() }
	mut previous_end := 0
	for capture in host.regex_matches(&regex, value) {
		if capture.start != previous_end { return false }
		previous_end = capture.end
	}
	return previous_end == value.len
}
