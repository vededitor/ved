module fuzzymatcher

import sync.arc
import math

struct Found {
	id        int
	score     f64
	positions []int
}

fn build_found(candidate &StringCandidate, score f64, positions &[]int) Found {
	return Found{candidate.id, score, positions.clone()}
}

fn paths(query &string, paths &[]string, smart_case bool, penalize_length bool) []Found {
	mut matcher := from_query(query, smart_case, penalize_length)
	mut candidates := []StringCandidate{}
	for i, path in paths { candidates << string_candidate(i, path.clone()) }
	cancel := arc.new_atomic(false)
	mut results := []Found{}
	matcher.match_candidates[StringCandidate, Found](&[]rune{}, &[]rune{}, &candidates, mut results, &cancel, build_found)
	return results
}

fn test_source_last_positions() {
	prefix_a := 'abc'.runes()
	candidate_a := 'bdef'.runes()
	prefix_z := 'zed/'.runes()
	candidate_z := 'zed/f'.runes()
	qa := 'dc'
	mut a := from_query(&qa, false, true)
	assert !a.find_last_positions(&prefix_a, &candidate_a)
	qb := 'cd'
	mut b := from_query(&qb, false, true)
	assert b.find_last_positions(&prefix_a, &candidate_a)
	assert b.last_positions == [2, 4]
	qc := 'z/zf'
	mut c := from_query(&qc, false, true)
	assert c.find_last_positions(&prefix_z, &candidate_z)
	assert c.last_positions == [0, 3, 4, 8]
}

fn test_source_ascii_positions_and_unsorted_input_order() {
	candidates := ['', 'a', 'ab', 'abC', 'abcd', 'alphabravocharlie', 'AlphaBravoCharlie',
		'thisisatestdir', 'ThisIsATestDir', 'this/is/a/test/dir', 'test/tiatd']
	query := 'abc'
	result := paths(&query, &candidates, false, true)
	assert result.map(it.id) == [3, 4, 5, 6]
	assert result[0].positions == [0, 1, 2]
	assert result[1].positions == [0, 1, 2]
	assert result[2].positions == [4, 5, 10]
	assert result[3].positions == [0, 5, 10]
	assert result[0].score > result[1].score
	assert result[3].score > result[2].score
}

fn test_source_path_boundaries_and_length_penalties() {
	query := 'tiatd'
	candidates := ['thisisatestdir', 'ThisIsATestDir', 'this/is/a/test/dir', 'test/tiatd']
	result := paths(&query, &candidates, false, true)
	assert result[0].positions == [0, 2, 6, 7, 11]
	assert result[1].positions == [0, 4, 6, 7, 11]
	assert result[2].positions == [0, 5, 8, 10, 15]
	assert result[3].positions == [5, 6, 7, 8, 9]
	assert result[3].score > result[1].score
	assert result[1].score > result[2].score
	assert result[2].score > result[0].score
}

fn test_source_multibyte_positions() {
	query := 'bcd'
	candidates := ['aαbβ/cγdδ', 'αβγδ/bcde',
		'c1️⃣2️⃣3️⃣/d4️⃣5️⃣6️⃣/e7️⃣8️⃣9️⃣/f', 'd/🆒/h']
	result := paths(&query, &candidates, false, true)
	assert result.len == 2
	assert result[0].positions == [3, 7, 10]
	assert result[1].positions == [9, 10, 11]
	query2 := 'cde'
	second := paths(&query2, &candidates, false, true)
	assert second[0].positions == [10, 11, 12]
	assert second[1].positions == [0, 23, 46]
}

fn test_source_expanding_lowercase() {
	query := 'İ'
	result := paths(&query, &['İ', 'i\u0307'], false, true)
	assert result.len == 2
	assert result[0].positions == [0]
	assert result[1].positions == [0]
}

fn test_source_unicode_examples() {
	queries := ['İo/oluş', 'İst/code', 'athens/şa', 'BerlinÖĞ', 'tokyo/fuji', 'résmé',
		'café北京', 'ista', 'doc📚lib', 'codehappy']
	candidates := ['İolu/oluş', 'İstanbul/code', 'Athens/Şanlıurfa', 'Berlin_Önemli_Ğündem',
		'tokyo/kyoto/fuji', 'résumé_Москва', 'café_北京_app', 'voilà_istanbul_result',
		'document_📚_library', 'code_😀😃😄😁_happy']
	expected := [[0, 2, 5, 6, 7, 8, 9], [0, 2, 3, 9, 10, 11, 12, 13], [0, 1, 2, 3, 4, 5, 6, 7,
		9], [0, 1, 2, 3, 4, 5, 7, 15], [0, 1, 2, 3, 4, 5, 12, 13, 14, 15], [0, 1, 3, 5, 6],
		[0, 1, 2, 3, 6, 9], [7, 8, 9, 10], [0, 1, 2, 9, 14, 15, 16], [0, 1, 2, 3, 22, 23, 24, 25,
			26]]
	for i, query in queries {
		result := paths(&query, &[candidates[i].clone()], false, true)
		assert result.len == 1
		assert result[0].positions == expected[i]
	}
}

fn test_smart_case_severe_penalty_and_no_length_penalty() {
	query := 'Ab'
	matches := paths(&query, &['Ab', 'ab'], true, false)
	assert math.abs(matches[0].score - 2.0) < 1e-12
	assert math.abs(matches[1].score - 0.002) < 1e-12
}

fn test_cancellation_empty_query_and_matcher_reuse() {
	query := 'a'
	mut matcher := from_query(&query, false, true)
	candidates := [string_candidate(0, 'alpha')]
	cancel := arc.new_atomic(true)
	mut results := []Found{}
	matcher.match_candidates[StringCandidate, Found](&[]rune{}, &[]rune{}, &candidates, mut results, &cancel, build_found)
	assert results.len == 0
	cancel.store(false)
	matcher.match_candidates[StringCandidate, Found](&[]rune{}, &[]rune{}, &candidates, mut results, &cancel, build_found)
	assert results.len == 1
	empty := ''
	assert paths(&empty, &['anything'], false, true).len == 0
}

fn test_prefix_positions_and_source_regression() {
	query := 'zc'
	mut matcher := from_query(&query, false, true)
	candidates := [string_candidate(1, 'z-code')]
	prefix := 'z/'.runes()
	lower := lower_chars(&prefix)
	cancel := arc.new_atomic(false)
	mut results := []Found{}
	matcher.match_candidates[StringCandidate, Found](&prefix, &lower, &candidates, mut results, &cancel, build_found)
	assert results.len == 1
	assert results[0].positions == [2, 4]
	regression := 'İ/İ'
	result := paths(&regression, &['İ/İ/İ/İ'], false, true)
	assert result.len == 1
	for position in result[0].positions {
		assert position in [0, 2, 3, 5, 6, 8, 9]
	}
}

fn test_unicode_case_properties_and_bag_counts() {
	assert is_lowercase(`ª`)
	assert !is_uppercase(`ª`)
	assert !is_lowercase(`ǅ`)
	assert !is_uppercase(`ǅ`)
	assert is_uppercase(`Ⅰ`)
	assert is_lowercase(`ⅰ`)
	a := 'a'.runes()
	aa := 'aa'.runes()
	assert char_bag(&aa).is_superset(char_bag(&a))
	assert !char_bag(&a).is_superset(char_bag(&aa))
}
