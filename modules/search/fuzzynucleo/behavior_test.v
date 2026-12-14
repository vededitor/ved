// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of the tests in Zed 1.31.0's
// crates/fuzzy_nucleo/src/strings.rs and paths.rs.
module fuzzynucleo

import modules.search.fuzzymatcher

fn candidates(strings []string) []fuzzymatcher.StringCandidate {
	mut out := []fuzzymatcher.StringCandidate{}
	for index, text in strings { out << fuzzymatcher.string_candidate(index, text) }
	return out
}

fn matched(cs &[]fuzzymatcher.StringCandidate, query string, case Case, penalty bool) []string {
	results := match_strings(cs, &query, case, penalty, 0)
	mut out := []string{}
	for result in results { out << cs[result.candidate_id].text }
	return out
}

fn score_of(cs &[]fuzzymatcher.StringCandidate, results &[]StringMatch, text string) f64 {
	for result in *results {
		if cs[result.candidate_id].text == text { return result.score }
	}
	return -1000
}

fn test_basic_match() {
	cs := candidates(['hello', 'world', 'help'])
	found := matched(&cs, 'hel', .ignore, false)
	assert 'hello' in found && 'help' in found && 'world' !in found
}

fn test_multi_word_query() {
	cs := candidates(['src/lib/parser.rs', 'src/bin/main.rs', 'tests/parser_test.rs'])
	assert matched(&cs, 'src parser', .ignore, false) == ['src/lib/parser.rs']
}

fn test_empty_and_whitespace_queries_return_all() {
	cs := candidates(['alpha', 'beta', 'gamma'])
	empty := ''
	results := match_strings(&cs, &empty, .ignore, false, 0)
	assert results.len == 3 && results.all(it.score == 0.0)
	blank := '   \t\n'
	assert match_strings(&cs, &blank, .ignore, false, 0).len == 3
	limited := match_strings(&cs, &empty, .ignore, false, 2)
	assert limited.len == 2
	nothing := []fuzzymatcher.StringCandidate{}
	query := 'query'
	assert match_strings(&nothing, &query, .ignore, false, 0).len == 0
}

fn test_max_results_limit() {
	cs := candidates(['ab', 'abc', 'abcd', 'abcde'])
	query := 'ab'
	assert match_strings(&cs, &query, .ignore, false, 2).len == 2
}

fn test_scoring_order() {
	cs := candidates(['some_very_long_variable_name_fuzzy', 'fuzzy', 'a_fuzzy_thing'])
	query := 'fuzzy'
	results := match_strings(&cs, &query, .ignore, false, 0)
	assert matched(&cs, query, .ignore, false) == ['fuzzy', 'a_fuzzy_thing', 'some_very_long_variable_name_fuzzy']
	penalized := match_strings(&cs, &query, .ignore, true, 0)
	assert results[2].score > penalized[2].score
}

fn test_utf8_positions() {
	cs := candidates(['café'])
	query := 'caf'
	results := match_strings(&cs, &query, .ignore, false, 0)
	assert results.len == 1 && results[0].positions == [0, 1, 2]
}

fn test_smart_case() {
	cs := candidates(['FooBar', 'foobar', 'FOOBAR'])
	lower := 'foobar'
	assert match_strings(&cs, &lower, .ignore, false, 0).len == 3
	query := 'FooBar'
	smart := match_strings(&cs, &query, .smart, false, 0)
	assert score_of(&cs, &smart, 'FooBar') >= score_of(&cs, &smart, 'foobar')
	long := candidates(['aaaaaaaaaaaaaaaaaaaaaaaaaaaa_FooBar', 'aaaaaaaaaaaaaaaaaaaaaaaaaaaa_foobar'])
	penalized := match_strings(&long, &query, .smart, true, 0)
	assert score_of(&long, &penalized, 'aaaaaaaaaaaaaaaaaaaaaaaaaaaa_FooBar') >= score_of(&long, &penalized,
		'aaaaaaaaaaaaaaaaaaaaaaaaaaaa_foobar')
}

fn test_char_bag_prefilter() {
	cs := candidates(['abcdef', 'abc', 'def', 'aabbcc'])
	found := matched(&cs, 'abc', .ignore, false)
	assert 'abcdef' in found && 'abc' in found && 'aabbcc' in found && 'def' !in found
}

fn test_multi_word_with_nonmatching_word() {
	cs := candidates(['src/parser.rs', 'src/main.rs'])
	assert matched(&cs, 'src xyzzy', .ignore, false).len == 0
}

// Paths: a file name match ranks above the same letters spread over
// folders, and matches near the end of the path earn the tail bonus.
fn test_path_scores() {
	text := 'main'
	mut query := path_query(&text, .ignore) or { panic('query') }
	main := 'src/main.rs'
	spread := 'manifest/aim/index.rs'
	name := query.match_path(&main) or { panic('main') }
	other := query.match_path(&spread) or { PathScore{ score: -1000 } }
	assert name.score > other.score
	assert name.positions == [4, 5, 6, 7]
	missing := 'src/lib.rs'
	assert query.match_path(&missing) == none
	blank := ' '
	assert path_query(&blank, .ignore) == none
}
