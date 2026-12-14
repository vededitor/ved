// vtest vflags: -ownership
module editorcompletions

import encoding.utf8
import strings

// Fixtures for the external Unicode tables and fuzzy matcher; production
// callers provide the original platform services through the typed adapters.
struct SnippetTestClassifier {
	nul_is_word bool
}

fn (classifier &SnippetTestClassifier) is_word(character rune) bool {
	return character == `_` || utf8.is_letter(character) || utf8.is_number(character)
		|| classifier.nul_is_word && character == rune(0)
}

struct SnippetTestUnicode {}

fn (unicode &SnippetTestUnicode) char_to_lowercase(character rune) string {
	if character == `İ` {
		return 'i\u0307'.to_owned()
	}
	return utf8.to_lower(character.str())
}

fn (unicode &SnippetTestUnicode) to_lowercase(text &string) string {
	mut result := strings.new_builder(text.len)
	characters := snippet_characters(text)
	for index in 0 .. characters.len {
		character := characters[index].codepoint
		if character == `Σ` && index > 0 && index + 1 == characters.len {
			result.write_string('ς')
		} else {
			lower := unicode.char_to_lowercase(character)
			result.write_string(lower)
		}
	}
	return result.str()
}

fn (unicode &SnippetTestUnicode) is_uppercase(character rune) bool {
	return character == `İ` || character.to_lower() != character
}

fn (unicode &SnippetTestUnicode) is_alphanumeric(character rune) bool {
	return utf8.is_letter(character) || utf8.is_number(character)
}

struct SnippetTestMatcher {
	expected_smart_case ?bool
	verify_long_limit   bool
	unicode_first_only  bool
}

fn (matcher &SnippetTestMatcher) match_strings(candidates &[]SnippetMatchCandidate, query &string, smart_case bool, allow_errors bool, max_results int) []SnippetStringMatch {
	assert allow_errors
	assert max_results > 0 && max_results <= 100
	if expected := matcher.expected_smart_case {
		assert smart_case == expected
	}
	if matcher.verify_long_limit {
		if *query == 'ab ab' {
			assert max_results == 100
			assert candidates.len == 90
		} else {
			assert max_results == 10
			if *query == ' ab' {
				assert candidates.len == 0
			} else {
				assert *query == 'ab'
				assert candidates.len == 110
			}
		}
	}
	if matcher.unicode_first_only {
		assert candidates.len == 1
		assert (*candidates)[0].text == 'İtem'
	}
	mut result := []SnippetStringMatch{}
	for index in 0 .. candidates.len {
		if result.len == max_results {
			break
		}
		result << SnippetStringMatch{
			candidate_id: (*candidates)[index].id
			score:        f64(candidates.len - index)
			positions:    [0]
		}
	}
	return result
}

fn test_snippet_candidate_suffixes_cover_each_nonword_boundary() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	text := 'αβ::éclair'.to_owned()
	assert snippet_candidate_suffixes(&text, &classifier) == ['éclair', ':éclair', '::éclair',
		'αβ::éclair']
	trailing := 'foo bar '.to_owned()
	assert snippet_candidate_suffixes(&trailing, &classifier) == [' ', 'bar ', ' bar ', 'foo bar ']
	punctuation := '::'.to_owned()
	assert snippet_candidate_suffixes(&punctuation, &classifier) == [':', '::']
	empty := ''.to_owned()
	assert snippet_candidate_suffixes(&empty, &classifier).len == 0
	word := 'éclair'.to_owned()
	assert snippet_candidate_suffixes(&word, &classifier) == ['éclair']
	nul_classifier := SnippetClassifier(SnippetTestClassifier{ nul_is_word: true })
	assert snippet_candidate_suffixes(&word, &nul_classifier).len == 0
}

fn test_split_words_preserves_punctuation_acronyms_and_unicode_boundaries() {
	unicode := SnippetUnicode(SnippetTestUnicode{})
	text := 'fooBar_baz HTTPServer123'.to_owned()
	assert split_words(&text, &unicode) == ['foo', 'Bar_', 'baz ', 'HTTPServer123']
	unicode_text := 'élanÉtage_二2'.to_owned()
	assert split_words(&unicode_text, &unicode) == ['élan', 'Étage_', '二2']
	leading := '..HTTP'.to_owned()
	assert split_words(&leading, &unicode) == ['..', 'HTTP']
	empty := ''.to_owned()
	assert split_words(&empty, &unicode).len == 0
	punctuation := '..'.to_owned()
	assert split_words(&punctuation, &unicode) == ['..']
}

fn test_strong_snippet_match_counts_scalars_and_uses_full_unicode_lowercase() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	scopes := [SnippetScope{
		snippets: [SnippetDefinition{
			name:   'unicode'
			prefix: ['cmd caféBuild', 'İtem', 'ΟΣ']
			body:   'body'
		}]
	}]
	one_scalar := 'é'.to_owned()
	assert !has_strong_snippet_prefix_match(&scopes, &classifier, &unicode, &one_scalar)
	query := 'CAFÉ'.to_owned()
	assert has_strong_snippet_prefix_match(&scopes, &classifier, &unicode, &query)
	expanded := 'i\u0307'.to_owned()
	assert has_strong_snippet_prefix_match(&scopes, &classifier, &unicode, &expanded)
	contextual := 'Ος'.to_owned()
	assert has_strong_snippet_prefix_match(&scopes, &classifier, &unicode, &contextual)
	nonprefix := 'féB'.to_owned()
	assert !has_strong_snippet_prefix_match(&scopes, &classifier, &unicode, &nonprefix)
	assert scopes[0].snippets[0].prefix[0] == 'cmd caféBuild'
}

fn test_snippet_response_empty_scope_and_empty_window_have_distinct_incompleteness() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	matcher := SnippetFuzzyMatcher(SnippetTestMatcher{})
	text := ''.to_owned()
	empty_scopes := [SnippetScope{}]
	empty_response := snippet_completions(&text, 0, &empty_scopes, &classifier, &unicode, &matcher)
	assert empty_response.completions.len == 0
	assert !empty_response.is_incomplete
	active_scopes := [SnippetScope{ snippets: [SnippetDefinition{ name: 'one', prefix: ['one'], body: '1' }] }]
	active_response := snippet_completions(&text, 0, &active_scopes, &classifier, &unicode, &matcher)
	assert active_response.completions.len == 0
	assert active_response.is_incomplete
	no_prefixes := [SnippetScope{ snippets: [SnippetDefinition{ name: 'one', body: '1' }] }]
	word := 'one'.to_owned()
	no_prefix_response := snippet_completions(&word, word.len, &no_prefixes, &classifier, &unicode, &matcher)
	assert no_prefix_response.completions.len == 0
	assert !no_prefix_response.is_incomplete
}

fn test_snippet_completion_preserves_all_fields_and_utf16_ranges() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	matcher := SnippetFuzzyMatcher(SnippetTestMatcher{ expected_smart_case: true })
	scopes := [SnippetScope{
		default_scope: 'language'
		snippets:      [SnippetDefinition{
			name:        'Named snippet'
			prefix:      ['éTool']
			body:        '\${1:name}'
			description: 'A description'
		}]
	}]
	text := 'line\n😀 éTo'.to_owned()
	response := snippet_completions(&text, text.len, &scopes, &classifier, &unicode, &matcher)
	assert !response.is_incomplete
	assert response.completions.len == 1
	completion := &response.completions[0]
	assert completion.replace_range == SnippetByteRange{ start: 10, end: 14 }
	assert completion.new_text == '\${1:name}'
	assert completion.source.kind == .lsp
	assert completion.source.insert_range == none
	assert completion.source.server_id == ~uint(0)
	assert completion.source.resolved
	assert completion.source.lsp_defaults == none
	lsp := &completion.source.lsp_completion
	assert lsp.label == 'éTool'
	assert lsp.kind? == 15
	assert lsp.insert_text_format? == 2
	assert lsp.sort_text? == rune(0x10ffff).str()
	details := lsp.label_details?
	assert details.detail? == 'A description'
	assert details.description == none
	edit := lsp.text_edit?
	assert edit.new_text == '\${1:name}'
	assert edit.insert == edit.replace
	assert edit.insert.start == SnippetUtf16Point{ line: 1, character: 3 }
	assert edit.insert.end == SnippetUtf16Point{ line: 1, character: 6 }
	assert completion.label.text == 'éTool'
	assert completion.label.runs.len == 0
	assert completion.label.filter_range == SnippetByteRange{ start: 0, end: 6 }
	assert completion.icon_path == none
	assert completion.icon_color == none
	documentation := completion.documentation?
	assert documentation.kind == .single_line_and_multi_line_plain_text
	assert documentation.single_line == 'Named snippet'
	assert documentation.plain_text? == 'A description'
	assert completion.insert_text_mode == none
	assert completion.confirm == none
	assert completion.match_start? == 10
	assert completion.snippet_deduplication_key? == SnippetDeduplicationKey{ snippet_index: 0, prefix_index: 0 }
	assert completion.group == none
	assert text == 'line\n😀 éTo'
	assert scopes[0].snippets[0].body == '\${1:name}'
}

fn test_snippet_first_character_filter_compares_full_lowercase_expansions() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	matcher := SnippetFuzzyMatcher(SnippetTestMatcher{
		expected_smart_case: true
		unicode_first_only:  true
	})
	scopes := [SnippetScope{
		snippets: [SnippetDefinition{
			name:   'first characters'
			prefix: ['İtem', 'item', 'Xtem']
			body:   'body'
		}]
	}]
	text := 'İt'.to_owned()
	response := snippet_completions(&text, text.len, &scopes, &classifier, &unicode, &matcher)
	assert response.completions.len == 1
	assert response.completions[0].label.text == 'İtem'
	assert response.completions[0].source.lsp_completion.label_details == none
	assert response.completions[0].documentation?.plain_text == none
}

fn test_snippet_longer_windows_rank_first_and_duplicate_prefixes_are_preserved() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	matcher := SnippetFuzzyMatcher(SnippetTestMatcher{ expected_smart_case: false })
	scopes := [SnippetScope{
		snippets: [
			SnippetDefinition{ name: 'short', prefix: ['ab'], body: 'short' },
			SnippetDefinition{ name: 'long', prefix: ['ab ab'], body: 'long' },
		]
	}]
	text := 'ab ab'.to_owned()
	response := snippet_completions(&text, text.len, &scopes, &classifier, &unicode, &matcher)
	assert response.completions.len == 3
	assert !response.is_incomplete
	assert response.completions[0].label.text == 'ab ab'
	assert response.completions[0].replace_range.start == 0
	assert response.completions[1].label.text == 'ab ab'
	assert response.completions[1].replace_range.start == 3
	assert response.completions[2].label.text == 'ab'
	assert response.completions[2].replace_range.start == 3
	assert response.completions[0].snippet_deduplication_key? == response.completions[1].snippet_deduplication_key?
	assert response.completions[0].snippet_deduplication_key?.snippet_index == 1
}

fn test_snippet_result_limit_keeps_long_matches_and_marks_response_incomplete() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	matcher := SnippetFuzzyMatcher(SnippetTestMatcher{ verify_long_limit: true })
	mut definitions := []SnippetDefinition{}
	for index in 0 .. 20 {
		definitions << SnippetDefinition{ name: 'short ${index}', prefix: ['ab'], body: 'short' }
	}
	for index in 0 .. 90 {
		definitions << SnippetDefinition{ name: 'long ${index}', prefix: ['ab ab'], body: 'long' }
	}
	scopes := [SnippetScope{ snippets: definitions }]
	text := 'ab ab'.to_owned()
	response := snippet_completions(&text, text.len, &scopes, &classifier, &unicode, &matcher)
	assert response.completions.len == 100
	assert response.is_incomplete
	for index in 0 .. 90 {
		assert response.completions[index].replace_range.start == 0
		assert response.completions[index].new_text == 'long'
	}
	for index in 90 .. 100 {
		assert response.completions[index].replace_range.start == 3
	}
}

fn test_snippet_result_limit_is_per_scope_and_dedup_keys_restart_per_scope() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	matcher := SnippetFuzzyMatcher(SnippetTestMatcher{})
	mut definitions := []SnippetDefinition{}
	for index in 0 .. 101 {
		definitions << SnippetDefinition{ name: 'snippet ${index}', prefix: ['ab'], body: 'body' }
	}
	scopes := [
		SnippetScope{ snippets: definitions },
		SnippetScope{ snippets: [SnippetDefinition{ name: 'second scope', prefix: ['ab'], body: 'second' }] },
	]
	text := 'ab'.to_owned()
	response := snippet_completions(&text, text.len, &scopes, &classifier, &unicode, &matcher)
	assert response.completions.len == 101
	assert response.is_incomplete
	assert response.completions[100].new_text == 'second'
	assert response.completions[100].snippet_deduplication_key? == SnippetDeduplicationKey{ snippet_index: 0, prefix_index: 0 }
}

fn test_snippet_prefix_window_clips_left_at_utf8_boundary_and_respects_cursor() {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	matcher := SnippetFuzzyMatcher(SnippetTestMatcher{ expected_smart_case: false })
	prefix := '😀' + 'a'.repeat(127)
	text := prefix + 'TAIL'
	scopes := [SnippetScope{ snippets: [SnippetDefinition{ name: 'clip', prefix: [prefix.clone()], body: 'body' }] }]
	response := snippet_completions(&text, 131, &scopes, &classifier, &unicode, &matcher)
	assert response.completions.len == 1
	assert response.completions[0].replace_range == SnippetByteRange{ start: 0, end: 131 }
	edit := response.completions[0].source.lsp_completion.text_edit?
	assert edit.replace.end == SnippetUtf16Point{ line: 0, character: 129 }
	long_text := 'x'.repeat(200)
	long_scopes := [SnippetScope{ snippets: [SnippetDefinition{ name: 'limit', prefix: ['x'.repeat(300)], body: 'body' }] }]
	long_response := snippet_completions(&long_text, long_text.len, &long_scopes, &classifier, &unicode, &matcher)
	assert long_response.completions.len == 1
	assert long_response.completions[0].replace_range == SnippetByteRange{ start: 72, end: 200 }
}

fn snippet_test_owned_response() SnippetResponse {
	classifier := SnippetClassifier(SnippetTestClassifier{})
	unicode := SnippetUnicode(SnippetTestUnicode{})
	matcher := SnippetFuzzyMatcher(SnippetTestMatcher{})
	text := 'ow'.to_owned()
	scopes := [SnippetScope{
		snippets: [SnippetDefinition{
			name:        'owned'.to_owned()
			prefix:      ['owner'.to_owned()]
			body:        'retained body'.to_owned()
			description: 'retained description'.to_owned()
		}]
	}]
	return snippet_completions(&text, text.len, &scopes, &classifier, &unicode, &matcher)
}

fn test_snippet_returned_data_outlives_all_borrowed_inputs() {
	response := snippet_test_owned_response()
	assert response.completions[0].new_text == 'retained body'
	assert response.completions[0].label.text == 'owner'
	assert response.completions[0].documentation?.single_line == 'owned'
	assert response.completions[0].documentation?.plain_text? == 'retained description'
	assert response.completions[0].source.lsp_completion.label_details?.detail? == 'retained description'
}
