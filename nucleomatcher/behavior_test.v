// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/tests.rs and src/pattern/tests.rs.
module nucleomatcher

enum Algorithm {
	fuzzy_optimal
	fuzzy_greedy
	substring
	prefix
	postfix
	exact
}

struct MatchCase {
	haystack string
	needle   string
	indices  []u32
	score    u16
}

struct RejectCase {
	haystack string
	needle   string
}

const bonus_boundary_white = Config.default().bonus_boundary_white
const bonus_boundary_delimiter = Config.default().bonus_boundary_delimiter

// Rust `str::to_lowercase` for the test needles (none of them contains a
// character whose full lowercase mapping differs from simple case folding).
fn lowercase_needle(text &string) string {
	runes := text.runes()
	mut out := []rune{cap: runes.len}
	for c in runes {
		out << to_lower_case(c)
	}
	return out.string()
}

fn run_algorithm(mut matcher Matcher, algo Algorithm, haystack &Utf32Str, needle &Utf32Str, mut indices []u32) ?u16 {
	return match algo {
		.fuzzy_optimal { matcher.fuzzy_indices(haystack, needle, mut indices) }
		.fuzzy_greedy { matcher.fuzzy_indices_greedy(haystack, needle, mut indices) }
		.substring { matcher.substring_indices(haystack, needle, mut indices) }
		.prefix { matcher.prefix_indices(haystack, needle, mut indices) }
		.postfix { matcher.postfix_indices(haystack, needle, mut indices) }
		.exact { matcher.exact_indices(haystack, needle, mut indices) }
	}
}

fn run_algorithm_match(mut matcher Matcher, algo Algorithm, haystack &Utf32Str, needle &Utf32Str) ?u16 {
	return match algo {
		.fuzzy_optimal { matcher.fuzzy_match(haystack, needle) }
		.fuzzy_greedy { matcher.fuzzy_match_greedy(haystack, needle) }
		.substring { matcher.substring_match(haystack, needle) }
		.prefix { matcher.prefix_match(haystack, needle) }
		.postfix { matcher.postfix_match(haystack, needle) }
		.exact { matcher.exact_match(haystack, needle) }
	}
}

fn assert_matches(algorithms &[]Algorithm, normalize bool, case_sensitive bool, path bool, prefer_prefix bool, cases &[]MatchCase) {
	mut config := Config{
		...Config.default()
		normalize:     normalize
		ignore_case:   !case_sensitive
		prefer_prefix: prefer_prefix
	}
	if path {
		config.set_match_paths()
	}
	mut matcher := Matcher.new(config)
	for ci in 0 .. cases.len {
		needle_text := if !case_sensitive {
			lowercase_needle(&cases[ci].needle)
		} else {
			cases[ci].needle.clone()
		}
		haystack_text := cases[ci].haystack.clone()
		needle := Utf32Str.new(&needle_text)
		haystack := Utf32Str.new(&haystack_text)
		score := u16(cases[ci].score + u16(needle.len()) * score_match)
		for ai in 0 .. algorithms.len {
			algo := algorithms[ai]
			mut matched_indices := []u32{}
			res := run_algorithm(mut matcher, algo, &haystack, &needle, mut matched_indices)
			mut match_chars := []rune{}
			for i in matched_indices {
				match_chars << char_normalize(haystack.get(i), &matcher.config)
			}
			needle_chars := needle.chars()
			got := res or { u16(0xffff) }
			assert res != none, '${needle_text} did not match ${haystack_text}: matched ${match_chars} ${matched_indices} ${algo}'
			assert got == score, '${needle_text} did not match ${haystack_text}: score ${got} != ${score} matched ${match_chars} ${matched_indices} ${algo}'
			assert matched_indices == cases[ci].indices, '${needle_text} match ${haystack_text} ${algo}: ${matched_indices} != ${cases[ci].indices}'
			assert match_chars == needle_chars, '${needle_text} match ${haystack_text} indices are incorrect ${matched_indices} ${algo}'
		}
	}
}

fn assert_not_matches_with(normalize bool, case_sensitive bool, algorithms &[]Algorithm, cases &[]RejectCase) {
	config := Config{
		...Config.default()
		normalize:   normalize
		ignore_case: !case_sensitive
	}
	mut matcher := Matcher.new(config)
	for ci in 0 .. cases.len {
		needle_text := if !case_sensitive {
			lowercase_needle(&cases[ci].needle)
		} else {
			cases[ci].needle.clone()
		}
		haystack_text := cases[ci].haystack.clone()
		needle := Utf32Str.new(&needle_text)
		haystack := Utf32Str.new(&haystack_text)
		for ai in 0 .. algorithms.len {
			algo := algorithms[ai]
			res := run_algorithm_match(mut matcher, algo, &haystack, &needle)
			got := res or { 0 }
			assert res == none, '${needle_text} should not match ${haystack_text} ${algo} (score ${got})'
		}
	}
}

fn assert_not_matches(normalize bool, case_sensitive bool, cases &[]RejectCase) {
	assert_not_matches_with(normalize, case_sensitive, &[Algorithm.fuzzy_optimal, .fuzzy_greedy,
		.substring, .prefix, .postfix, .exact], cases)
}

fn test_fuzzy() {
	assert_matches(&[Algorithm.fuzzy_greedy, .fuzzy_optimal], false, false, false, false, &[
		MatchCase{'fooBarbaz1', 'obr', [u32(2), 3, 5], bonus_camel123 - penalty_gap_start},
		MatchCase{'/usr/share/doc/at/ChangeLog', 'changelog', [u32(18), 19, 20, 21, 22, 23, 24,
			25, 26], (bonus_first_char_multiplier + 8) * bonus_boundary_delimiter},
		MatchCase{'fooBarbaz1', 'br', [u32(3), 5], bonus_camel123 * bonus_first_char_multiplier - penalty_gap_start},
		MatchCase{'foo bar baz', 'fbb', [u32(0), 4, 8], bonus_boundary_white * bonus_first_char_multiplier +
			bonus_boundary_white * 2 - 2 * penalty_gap_start - 4 * penalty_gap_extension},
		MatchCase{'/AutomatorDocument.icns', 'rdoc', [u32(9), 10, 11, 12], bonus_camel123 +
			2 * bonus_consecutive},
		MatchCase{'/man1/zshcompctl.1', 'zshc', [u32(6), 7, 8, 9], bonus_boundary_delimiter * (bonus_first_char_multiplier +
			3)},
		MatchCase{'/.oh-my-zsh/cache', 'zshc', [u32(8), 9, 10, 12], bonus_boundary * (bonus_first_char_multiplier +
			2) - penalty_gap_start + bonus_boundary_delimiter},
		MatchCase{'ab0123 456', '12356', [u32(3), 4, 5, 8, 9], bonus_consecutive * 3 - penalty_gap_start - penalty_gap_extension},
		MatchCase{'abc123 456', '12356', [u32(3), 4, 5, 8, 9], bonus_camel123 * (bonus_first_char_multiplier +
			2) - penalty_gap_start - penalty_gap_extension + bonus_consecutive},
		MatchCase{'foo/bar/baz', 'fbb', [u32(0), 4, 8], bonus_boundary_white * bonus_first_char_multiplier +
			bonus_boundary_delimiter * 2 - 2 * penalty_gap_start - 4 * penalty_gap_extension},
		MatchCase{'fooBarBaz', 'fbb', [u32(0), 3, 6], bonus_boundary_white * bonus_first_char_multiplier +
			bonus_camel123 * 2 - 2 * penalty_gap_start - 2 * penalty_gap_extension},
		MatchCase{'foo barbaz', 'fbb', [u32(0), 4, 7], bonus_boundary_white * bonus_first_char_multiplier +
			bonus_boundary_white - penalty_gap_start * 2 - penalty_gap_extension * 3},
		MatchCase{'fooBar Baz', 'foob', [u32(0), 1, 2, 3], bonus_boundary_white * (bonus_first_char_multiplier +
			3)},
		MatchCase{'xFoo-Bar Baz', 'foo-b', [u32(1), 2, 3, 4, 5], bonus_camel123 * (bonus_first_char_multiplier +
			2) + 2 * bonus_non_word},
	])
}

fn test_empty_needle() {
	assert_matches(&[Algorithm.substring, .prefix, .postfix, .fuzzy_greedy, .fuzzy_optimal, .exact],
		false, false, false, false, &[MatchCase{'foo bar baz', '', []u32{}, 0}])
}

fn test_substring() {
	assert_matches(&[Algorithm.substring, .prefix], false, false, false, false, &[
		MatchCase{'foo bar baz', 'foo', [u32(0), 1, 2], bonus_boundary_white * (bonus_first_char_multiplier +
			2)},
		MatchCase{' foo bar baz', 'FOO', [u32(1), 2, 3], bonus_boundary_white * (bonus_first_char_multiplier +
			2)},
		MatchCase{' foo bar baz', ' FOO', [u32(0), 1, 2, 3], bonus_boundary_white * (bonus_first_char_multiplier +
			3)},
	])
	assert_matches(&[Algorithm.substring, .postfix], false, false, false, false, &[
		MatchCase{'foo bar baz', 'baz', [u32(8), 9, 10], bonus_boundary_white * (bonus_first_char_multiplier +
			2)},
		MatchCase{'foo bar baz ', 'baz', [u32(8), 9, 10], bonus_boundary_white * (bonus_first_char_multiplier +
			2)},
		MatchCase{'foo bar baz ', 'baz ', [u32(8), 9, 10, 11], bonus_boundary_white * (bonus_first_char_multiplier +
			3)},
	])
	assert_matches(&[Algorithm.substring, .prefix, .postfix, .exact, .fuzzy_greedy, .fuzzy_optimal],
		false, false, false, false, &[
		MatchCase{'foo', 'foo', [u32(0), 1, 2], bonus_boundary_white * (bonus_first_char_multiplier +
			2)},
		MatchCase{' foo', 'foo', [u32(1), 2, 3], bonus_boundary_white * (bonus_first_char_multiplier +
			2)},
		MatchCase{' foo', ' foo', [u32(0), 1, 2, 3], bonus_boundary_white * (bonus_first_char_multiplier +
			3)},
	])
	assert_matches(&[Algorithm.substring], false, false, false, false, &[
		MatchCase{'fooBarbaz1', 'oba', [u32(2), 3, 4], bonus_camel123 + bonus_consecutive},
		MatchCase{'/AutomatorDocument.icns', 'rdoc', [u32(9), 10, 11, 12], bonus_camel123 +
			2 * bonus_consecutive},
		MatchCase{'/man1/zshcompctl.1', 'zshc', [u32(6), 7, 8, 9], bonus_boundary_delimiter * (bonus_first_char_multiplier +
			3)},
		MatchCase{'/.oh-my-zsh/cache', 'zsh/c', [u32(8), 9, 10, 11, 12], bonus_boundary * (bonus_first_char_multiplier +
			2) + bonus_non_word + bonus_boundary_delimiter},
	])
	assert_not_matches_with(true, false, &[Algorithm.prefix, .substring, .postfix, .exact], &[
		RejectCase{'At the Road’s End - Seeming - SOL: A Self-Banishment Ritual', 'adi'},
	])
}

fn test_fuzzy_case_sensitive() {
	assert_matches(&[Algorithm.fuzzy_greedy, .fuzzy_optimal], false, true, false, false, &[
		MatchCase{'fooBarbaz1', 'oBr', [u32(2), 3, 5], bonus_camel123 - penalty_gap_start},
		MatchCase{'Foo/Bar/Baz', 'FBB', [u32(0), 4, 8], bonus_boundary_white * bonus_first_char_multiplier +
			bonus_boundary_delimiter * 2 - 2 * penalty_gap_start - 4 * penalty_gap_extension},
		MatchCase{'FooBarBaz', 'FBB', [u32(0), 3, 6], bonus_boundary_white * bonus_first_char_multiplier +
			bonus_camel123 * 2 - 2 * penalty_gap_start - 2 * penalty_gap_extension},
		MatchCase{'FooBar Baz', 'FooB', [u32(0), 1, 2, 3], bonus_boundary_white * (bonus_first_char_multiplier +
			3)},
		MatchCase{'foo-bar', 'o-ba', [u32(2), 3, 4, 5], bonus_non_word * 3},
	])
}

fn test_normalize() {
	assert_matches(&[Algorithm.fuzzy_greedy, .fuzzy_optimal], true, false, false, false, &[
		MatchCase{'Só Danço Samba', 'So', [u32(0), 1], bonus_boundary_white * (bonus_first_char_multiplier +
			1)},
		MatchCase{'Só Danço Samba', 'sodc', [u32(0), 1, 3, 6], bonus_boundary_white * (bonus_first_char_multiplier +
			1) - penalty_gap_start + bonus_boundary_white - penalty_gap_start - penalty_gap_extension},
		MatchCase{'Danço', 'danco', [u32(0), 1, 2, 3, 4], bonus_boundary_white * (bonus_first_char_multiplier +
			4)},
		MatchCase{'DanÇo', 'danco', [u32(0), 1, 2, 3, 4], bonus_boundary_white * (bonus_first_char_multiplier +
			4)},
		MatchCase{'xÇando', 'cando', [u32(1), 2, 3, 4, 5], bonus_camel123 * (bonus_first_char_multiplier +
			4)},
		MatchCase{'ۂ(GCGɴCG', 'n', [u32(5)], 0},
	])
}

fn test_unicode() {
	assert_matches(&[Algorithm.fuzzy_greedy, .fuzzy_optimal, .substring], true, false, false,
		false, &[
		MatchCase{'你好世界', '你好', [u32(0), 1], bonus_boundary_white * (bonus_first_char_multiplier +
			1)},
		MatchCase{' 你好世界', '你好', [u32(1), 2], bonus_boundary_white * (bonus_first_char_multiplier +
			1)},
	])
	assert_matches(&[Algorithm.fuzzy_greedy, .fuzzy_optimal], true, false, false, false, &[
		MatchCase{'你好世界', '你世', [u32(0), 2], bonus_boundary_white * bonus_first_char_multiplier - penalty_gap_start},
	])
	assert_not_matches(false, false, &[
		RejectCase{'Flibbertigibbet / イタズラっ子たち', 'lying'},
	])
}

fn test_long_str() {
	assert_matches(&[Algorithm.fuzzy_greedy, .fuzzy_optimal], false, false, false, false, &[
		MatchCase{'x'.repeat(0xffff + 1), 'xx', [u32(0), 1], bonus_boundary_white * (bonus_first_char_multiplier +
			1)},
	])
}

fn test_casing() {
	assert_matches(&[Algorithm.fuzzy_greedy, .fuzzy_optimal], false, false, false, false, &[
		// these two have the same score
		MatchCase{'fooBar', 'foobar', [u32(0), 1, 2, 3, 4, 5], bonus_boundary_white * (bonus_first_char_multiplier +
			5)},
		MatchCase{'foobar', 'foobar', [u32(0), 1, 2, 3, 4, 5], bonus_boundary_white * (bonus_first_char_multiplier +
			5)},
		// these two have the same score (slightly lower than the other two: 60 instead of 70)
		MatchCase{'foo-bar', 'foobar', [u32(0), 1, 2, 4, 5, 6], bonus_boundary_white * (bonus_first_char_multiplier +
			2) - penalty_gap_start + bonus_boundary * 3},
		MatchCase{'foo_bar', 'foobar', [u32(0), 1, 2, 4, 5, 6], bonus_boundary_white * (bonus_first_char_multiplier +
			2) - penalty_gap_start + bonus_boundary * 3},
	])
}

fn test_optimal() {
	assert_matches(&[Algorithm.fuzzy_optimal], false, false, false, false, &[
		MatchCase{'axxx xx ', 'xx', [u32(5), 6], bonus_boundary_white * (bonus_first_char_multiplier +
			1)},
		MatchCase{'SS!H', 'S!', [u32(0), 2], bonus_boundary_white * bonus_first_char_multiplier - penalty_gap_start +
			bonus_non_word},
		// this case is a cool example of why our algorithm is more than fzf
		// we handle this corretly detect that it's better to match
		// the second f instead of the third yielding a higher score
		// (despite using the same scoring function!)
		MatchCase{'xf.foo', 'xfoo', [u32(0), 3, 4, 5], bonus_boundary_white * bonus_first_char_multiplier - penalty_gap_start - penalty_gap_extension +
			bonus_boundary * 3},
		MatchCase{'xf fo', 'xfo', [u32(0), 3, 4], bonus_boundary_white * (bonus_first_char_multiplier +
			2) - penalty_gap_start - penalty_gap_extension},
	])
}

fn test_reject() {
	assert_not_matches(true, false, &[
		RejectCase{'你好界', 'abc'},
		RejectCase{'你好界', 'a'},
		RejectCase{'你好世界', '富'},
		RejectCase{'Só Danço Samba', 'sox'},
		RejectCase{'fooBarbaz', 'fooBarbazz'},
		RejectCase{'fooBarbaz', 'c'},
	])
	assert_not_matches(true, true, &[
		RejectCase{'你好界', 'abc'},
		RejectCase{'abc', '你'},
		RejectCase{'abc', 'A'},
		RejectCase{'abc', 'd'},
		RejectCase{'你好世界', '富'},
		RejectCase{'Só Danço Samba', 'sox'},
		RejectCase{'fooBarbaz', 'oBZ'},
		RejectCase{'Foo Bar Baz', 'fbb'},
		RejectCase{'fooBarbaz', 'fooBarbazz'},
	])
	assert_not_matches(false, true, &[
		RejectCase{'Só Danço Samba', 'sod'},
		RejectCase{'Só Danço Samba', 'soc'},
		RejectCase{'Só Danç', 'So'},
	])
	assert_not_matches(false, false, &[RejectCase{'ۂۂfoۂۂ', 'foo'}])
}

fn test_prefer_prefix() {
	assert_matches(&[Algorithm.fuzzy_optimal, .fuzzy_greedy], false, false, false, true, &[
		MatchCase{'Moby Dick', 'md', [u32(0), 5], bonus_boundary_white * (bonus_first_char_multiplier +
			1) + max_prefix_bonus - penalty_gap_start - 3 * penalty_gap_extension},
		MatchCase{'Though I cannot tell why it was exactly that those stage managers, the Fates, put me down for this shabby part of a whaling voyage', 'md', [
			u32(82),
			85,
		], bonus_boundary_white * (bonus_first_char_multiplier + 1) - penalty_gap_start - penalty_gap_extension},
	])
}

fn test_single_char_needle() {
	assert_matches(&[Algorithm.fuzzy_optimal], false, false, false, false, &[
		MatchCase{'foO', 'o', [u32(2)], bonus_first_char_multiplier * bonus_camel123},
	])
	assert_matches(&[Algorithm.fuzzy_optimal], false, false, false, false, &[
		MatchCase{'föÖ', 'ö', [u32(2)], bonus_first_char_multiplier * bonus_camel123},
	])
}

fn test_umlaut() {
	paths := ['be', 'bë']
	mut matcher := Matcher.new(Config.default())
	q1 := 'ë'
	m1 := Pattern.parse(&q1, .ignore, .smart).match_list(&paths, mut matcher)
	assert m1.len == 1
	q2 := 'e'
	m2 := Pattern.parse(&q2, .ignore, .never).match_list(&paths, mut matcher)
	assert m2.len == 1
	m3 := Pattern.parse(&q2, .ignore, .smart).match_list(&paths, mut matcher)
	assert m3.len == 2
}

// --- src/pattern/tests.rs ---

fn parse_atom(raw string, case_matching CaseMatching, normalization Normalization) Atom {
	return Atom.parse(&raw, case_matching, normalization)
}

fn test_negative() {
	mut pat := parse_atom('!foo', .smart, .smart)
	assert pat.negative
	assert pat.kind == .substring
	assert pat.needle.str() == 'foo'
	pat = parse_atom('!^foo', .smart, .smart)
	assert pat.negative
	assert pat.kind == .prefix
	assert pat.needle.str() == 'foo'
	pat = parse_atom('!foo$', .smart, .smart)
	assert pat.negative
	assert pat.kind == .postfix
	assert pat.needle.str() == 'foo'
	pat = parse_atom('!^foo$', .smart, .smart)
	assert pat.negative
	assert pat.kind == .exact
	assert pat.needle.str() == 'foo'
}

fn test_pattern_kinds() {
	mut pat := parse_atom('foo', .smart, .smart)
	assert !pat.negative
	assert pat.kind == .fuzzy
	assert pat.needle.str() == 'foo'
	pat = parse_atom("'foo", .smart, .smart)
	assert !pat.negative
	assert pat.kind == .substring
	assert pat.needle.str() == 'foo'
	pat = parse_atom('^foo', .smart, .smart)
	assert !pat.negative
	assert pat.kind == .prefix
	assert pat.needle.str() == 'foo'
	pat = parse_atom('foo$', .smart, .smart)
	assert !pat.negative
	assert pat.kind == .postfix
	assert pat.needle.str() == 'foo'
	pat = parse_atom('^foo$', .smart, .smart)
	assert !pat.negative
	assert pat.kind == .exact
	assert pat.needle.str() == 'foo'
}

fn test_case_matching() {
	mut pat := parse_atom('foo', .smart, .smart)
	assert pat.ignore_case
	assert pat.needle.str() == 'foo'
	pat = parse_atom('Foo', .smart, .smart)
	assert !pat.ignore_case
	assert pat.needle.str() == 'Foo'
	pat = parse_atom('Foo', .ignore, .smart)
	assert pat.ignore_case
	assert pat.needle.str() == 'foo'
	pat = parse_atom('Foo', .respect, .smart)
	assert !pat.ignore_case
	assert pat.needle.str() == 'Foo'
	pat = parse_atom('Foo', .respect, .smart)
	assert !pat.ignore_case
	assert pat.needle.str() == 'Foo'
	pat = parse_atom('Äxx', .ignore, .smart)
	assert pat.ignore_case
	assert pat.needle.str() == 'äxx'
	pat = parse_atom('Äxx', .respect, .smart)
	assert !pat.ignore_case
	pat = parse_atom('Axx', .smart, .smart)
	assert !pat.ignore_case
	assert pat.needle.str() == 'Axx'
	pat = parse_atom('你xx', .smart, .smart)
	assert pat.ignore_case
	assert pat.needle.str() == '你xx'
	pat = parse_atom('你xx', .ignore, .smart)
	assert pat.ignore_case
	assert pat.needle.str() == '你xx'
	pat = parse_atom('Ⲽxx', .smart, .smart)
	assert !pat.ignore_case
	assert pat.needle.str() == 'Ⲽxx'
	pat = parse_atom('Ⲽxx', .ignore, .smart)
	assert pat.ignore_case
	assert pat.needle.str() == 'ⲽxx'
}

fn test_escape() {
	mut pat := parse_atom('foo\\ bar', .smart, .smart)
	assert pat.needle.str() == 'foo bar'
	pat = parse_atom('\\!foo', .smart, .smart)
	assert pat.needle.str() == '!foo'
	assert pat.kind == .fuzzy
	pat = parse_atom("\\'foo", .smart, .smart)
	assert pat.needle.str() == "'foo"
	assert pat.kind == .fuzzy
	pat = parse_atom('\\^foo', .smart, .smart)
	assert pat.needle.str() == '^foo'
	assert pat.kind == .fuzzy
	pat = parse_atom('foo\\$', .smart, .smart)
	assert pat.needle.str() == 'foo$'
	assert pat.kind == .fuzzy
	pat = parse_atom('^foo\\$', .smart, .smart)
	assert pat.needle.str() == 'foo$'
	assert pat.kind == .prefix
	pat = parse_atom('\\^foo\\$', .smart, .smart)
	assert pat.needle.str() == '^foo$'
	assert pat.kind == .fuzzy
	pat = parse_atom('\\!^foo\\$', .smart, .smart)
	assert pat.needle.str() == '!^foo$'
	assert pat.kind == .fuzzy
	pat = parse_atom('!\\^foo\\$', .smart, .smart)
	assert pat.needle.str() == '^foo$'
	assert pat.kind == .substring
}

// --- additional checks (not in the crate's test files) ---

// The examples from the crate documentation (src/lib.rs).
fn test_crate_doc_examples() {
	paths := ['foo/bar', 'bar/foo', 'foobar']
	mut matcher := Matcher.new(Config.default().match_paths())
	q1 := 'foo bar'
	m1 := Pattern.parse(&q1, .ignore, .smart).match_list(&paths, mut matcher)
	assert m1.len == 3
	assert m1[0].item == 'foo/bar' && m1[0].score == 168
	assert m1[1].item == 'bar/foo' && m1[1].score == 168
	assert m1[2].item == 'foobar' && m1[2].score == 140
	q2 := '^foo bar'
	m2 := Pattern.parse(&q2, .ignore, .smart).match_list(&paths, mut matcher)
	assert m2.len == 2
	assert m2[0].item == 'foo/bar' && m2[0].score == 168
	assert m2[1].item == 'foobar' && m2[1].score == 140

	m3 := Pattern.new(&q1, .ignore, .smart, .fuzzy).match_list(&paths, mut matcher)
	assert m3.len == 3
	assert m3[0].item == 'foo/bar' && m3[0].score == 168
	assert m3[1].item == 'bar/foo' && m3[1].score == 168
	assert m3[2].item == 'foobar' && m3[2].score == 140
	paths2 := ['^foo/bar', 'bar/^foo', 'foobar']
	m4 := Pattern.new(&q2, .ignore, .smart, .fuzzy).match_list(&paths2, mut matcher)
	assert m4.len == 2
	assert m4[0].item == '^foo/bar' && m4[0].score == 188
	assert m4[1].item == 'bar/^foo' && m4[1].score == 188

	paths3 := ['foobar', 'foo bar']
	mut plain := Matcher.new(Config.default())
	m5 := Atom.new(&q1, .ignore, .smart, .fuzzy, false).match_list(&paths3, mut plain)
	assert m5.len == 1
	assert m5[0].item == 'foo bar' && m5[0].score == 192

	haystack := Utf32Str.new(&paths[0])
	pattern := Pattern.parse(&q1, .ignore, .smart)
	mut indices := []u32{}
	score := pattern.indices(&haystack, mut matcher, mut indices) or { 0 }
	assert score == 168
	assert indices == [u32(0), 1, 2, 4, 5, 6]
	assert normalize(`ä`) == `a`
}

// FNV-1a over every Unicode scalar value of the char-level helpers, compared
// with the fingerprint that nucleomatcher/generate_tables.rs computes from the
// crate's tables and the Rust std predicates (rustc 1.99.1).
fn test_unicode_tables_match_rust_fingerprint() {
	mut h := u64(0xcbf29ce484222325)
	for cp in u32(0) .. 0x110000 {
		if cp >= 0xd800 && cp <= 0xdfff {
			continue
		}
		c := rune(cp)
		class := if cp < 0x80 { u32(255) } else { u32(int(char_class_non_ascii(c))) }
		for v in [cp, u32(to_lower_case(c)), u32(is_upper_case(c)), u32(normalize(c)),
			u32(rune_is_whitespace(c)), class] {
			for shift := u32(0); shift < 32; shift += 8 {
				h ^= u64((v >> shift) & 0xff)
				h *= 0x100000001b3
			}
		}
	}
	assert h == u64(0x4342e7c8dc1a349f), 'fingerprint 0x${h:016x}'
}
