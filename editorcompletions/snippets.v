module editorcompletions

import encoding.utf8

// These adapters are the external CharClassifier, Unicode property/case tables,
// and fuzzy::match_strings services. Full string lowercasing is separate from
// scalar lowercasing because Rust permits expanding and contextual mappings.
pub interface SnippetClassifier {
	is_word(character rune) bool
}

pub interface SnippetUnicode {
	to_lowercase(text &string) string
	char_to_lowercase(character rune) string
	is_uppercase(character rune) bool
	is_alphanumeric(character rune) bool
}

pub interface SnippetFuzzyMatcher {
	match_strings(candidates &[]SnippetMatchCandidate, query &string, smart_case bool, allow_errors bool, max_results int) []SnippetStringMatch
}

pub struct SnippetDefinition implements IClone {
pub:
	name        string
	prefix      []string
	body        string
	description ?string
}

// The parent resolves languages and supplies their default scopes and snippets.
// The source keeps default_scope in the collected tuple but does not read it.
pub struct SnippetScope implements IClone {
pub:
	default_scope string
	snippets      []SnippetDefinition
}

pub struct SnippetMatchCandidate implements IClone {
pub:
	id   int
	text string
}

pub struct SnippetStringMatch implements IClone {
pub:
	candidate_id int
	score        f64
	positions    []int
}

pub struct SnippetByteRange {
pub:
	start int
	end   int
}

pub struct SnippetUtf16Point {
pub:
	line      u32
	character u32
}

pub struct SnippetLspRange {
pub:
	start SnippetUtf16Point
	end   SnippetUtf16Point
}

pub struct SnippetInsertReplaceEdit implements IClone {
pub:
	new_text string
	insert   SnippetLspRange
	replace  SnippetLspRange
}

pub struct SnippetLabelDetails implements IClone {
pub:
	detail      ?string
	description ?string
}

// The parent starts from the LSP CompletionItem default when converting this
// DTO, then assigns these exact source fields. kind=15 and format=2 are the
// protocol's SNIPPET discriminants.
pub struct SnippetLspCompletionItem implements IClone {
pub:
	label              string
	kind               ?int
	label_details      ?SnippetLabelDetails
	insert_text_format ?int
	text_edit          ?SnippetInsertReplaceEdit
	sort_text          ?string
}

pub enum SnippetCompletionSourceKind {
	lsp
}

pub struct SnippetCompletionSource implements IClone {
pub:
	kind           SnippetCompletionSourceKind
	insert_range   ?SnippetByteRange
	server_id      uint
	resolved       bool
	lsp_completion SnippetLspCompletionItem
	lsp_defaults   ?string
}

pub struct SnippetLabelRun {
pub:
	range        SnippetByteRange
	highlight_id int
}

pub struct SnippetCodeLabel implements IClone {
pub:
	text         string
	runs         []SnippetLabelRun
	filter_range SnippetByteRange
}

pub enum SnippetDocumentationKind {
	single_line_and_multi_line_plain_text
}

pub struct SnippetDocumentation implements IClone {
pub:
	kind        SnippetDocumentationKind
	single_line string
	plain_text  ?string
}

pub struct SnippetDeduplicationKey {
pub:
	snippet_index int
	prefix_index  int
}

pub struct SnippetCompletion implements IClone {
pub:
	replace_range             SnippetByteRange
	new_text                  string
	source                    SnippetCompletionSource
	label                     SnippetCodeLabel
	icon_path                 ?string
	icon_color                ?string
	documentation             ?SnippetDocumentation
	insert_text_mode          ?int
	confirm                   ?string
	match_start               ?int
	snippet_deduplication_key ?SnippetDeduplicationKey
	group                     ?string
}

// This marker means CompletionDisplayOptions::default() at the parent boundary.
pub struct SnippetDisplayOptions {}

pub struct SnippetResponse implements IClone {
pub:
	completions     []SnippetCompletion
	display_options SnippetDisplayOptions
	is_incomplete   bool
}

struct SnippetCharacter {
	index     int
	codepoint rune
}

struct SnippetIndexedPrefix {
	snippet_index int
	prefix_index  int
	word_count    int
}

struct SnippetMatchedWindow {
	candidate_id      int
	buffer_window_len int
}

// All inputs are immutable loans. Rust iterator slices are materialized as
// independently owned V strings so callers cannot outlive their source storage.
pub fn has_strong_snippet_prefix_match(scopes &[]SnippetScope, classifier &SnippetClassifier, unicode &SnippetUnicode, query &string) bool {
	mut characters := 0
	mut index := 0
	for index < query.len && characters < 2 {
		_, width := utf8.decode_rune_at(*query, index)
		index += width
		characters++
	}
	if characters < 2 {
		return false
	}
	query_lowercase := unicode.to_lowercase(query)
	for scope_index in 0 .. scopes.len {
		for snippet_index in 0 .. (*scopes)[scope_index].snippets.len {
			for prefix_index in 0 .. (*scopes)[scope_index].snippets[snippet_index].prefix.len {
				prefix := &(*scopes)[scope_index].snippets[snippet_index].prefix[prefix_index]
				suffixes := snippet_candidate_suffixes(prefix, classifier)
				for suffix_index in 0 .. suffixes.len {
					candidate := unicode.to_lowercase(&suffixes[suffix_index])
					if candidate.starts_with(query_lowercase) {
						return true
					}
				}
			}
		}
	}
	return false
}

// This is the synchronous body of the source background job. The parent owns
// the text snapshot, captured scopes, executor, and async task. buffer_offset is
// an anchor-resolved byte offset and must be a valid UTF-8 boundary in text.
pub fn snippet_completions(text &string, buffer_offset int, scopes &[]SnippetScope, classifier &SnippetClassifier, unicode &SnippetUnicode, matcher &SnippetFuzzyMatcher) SnippetResponse {
	mut has_snippets := false
	for scope_index in 0 .. scopes.len {
		if (*scopes)[scope_index].snippets.len > 0 {
			has_snippets = true
			break
		}
	}
	if !has_snippets {
		return SnippetResponse{
			completions:     []SnippetCompletion{}
			display_options: SnippetDisplayOptions{}
			is_incomplete:   false
		}
	}
	assert buffer_offset >= 0 && buffer_offset <= text.len
	assert buffer_offset == text.len || ((*text)[buffer_offset] & 0xc0) != 0x80
	mut is_incomplete := false
	mut completions := []SnippetCompletion{}
	max_prefix_len := 128
	mut window_start := if buffer_offset > max_prefix_len {
		buffer_offset - max_prefix_len
	} else {
		0
	}
	for window_start > 0 && ((*text)[window_start] & 0xc0) == 0x80 {
		window_start--
	}
	max_buffer_window := (*text)[window_start..buffer_offset]
	if max_buffer_window.len == 0 {
		return SnippetResponse{
			completions:     []SnippetCompletion{}
			display_options: SnippetDisplayOptions{}
			is_incomplete:   true
		}
	}
	for scope_index in 0 .. scopes.len {
		scope := &(*scopes)[scope_index]
		if scope.snippets.len == 0 {
			continue
		}
		// Sort snippets by word count to match longer snippet prefixes first.
		mut sorted_snippet_candidates := []SnippetIndexedPrefix{}
		for snippet_index in 0 .. scope.snippets.len {
			for prefix_index in 0 .. scope.snippets[snippet_index].prefix.len {
				prefix := &scope.snippets[snippet_index].prefix[prefix_index]
				suffixes := snippet_candidate_suffixes(prefix, classifier)
				sorted_snippet_candidates << SnippetIndexedPrefix{
					snippet_index: snippet_index
					prefix_index:  prefix_index
					word_count:    suffixes.len
				}
			}
		}
		sorted_snippet_candidates.sort(a.word_count > b.word_count)

		// Each prefix may be matched multiple times; the completion menu must filter out duplicates.
		buffer_windows := snippet_candidate_suffixes(&max_buffer_window, classifier)
		max_word_count := if sorted_snippet_candidates.len > 0 {
			sorted_snippet_candidates[0].word_count
		} else {
			0
		}
		window_count := if buffer_windows.len < max_word_count {
			buffer_windows.len
		} else {
			max_word_count
		}
		max_results := 100
		// Each match also remembers how many characters from the buffer it consumed
		mut matches := []SnippetMatchedWindow{}
		mut snippet_list_cutoff_index := 0
		for buffer_index := window_count - 1; buffer_index >= 0; buffer_index-- {
			buffer_window := &buffer_windows[buffer_index]
			word_count := buffer_index + 1
			// Increase `snippet_list_cutoff_index` until we have all of the
			// snippets with sufficiently many words.
			for snippet_list_cutoff_index < sorted_snippet_candidates.len
				&& sorted_snippet_candidates[snippet_list_cutoff_index].word_count >= word_count {
				snippet_list_cutoff_index++
			}
			// Take only the candidates with at least `word_count` many words
			mut candidates := []SnippetMatchCandidate{}
			window_first := snippet_first_lowercase(buffer_window, unicode)
			for candidate_index in 0 .. snippet_list_cutoff_index {
				candidate := sorted_snippet_candidates[candidate_index]
				prefix := &scope.snippets[candidate.snippet_index].prefix[candidate.prefix_index]
				// First char must match
				prefix_first := snippet_first_lowercase(prefix, unicode)
				if prefix_first == window_first {
					candidates << SnippetMatchCandidate{
						// index in `sorted_snippet_candidates`
						id:   candidate_index
						text: prefix.clone()
					}
				}
			}
			smart_case := snippet_contains_uppercase(buffer_window, unicode)
			found := matcher.match_strings(&candidates, buffer_window, smart_case, true,
				max_results - matches.len) // always prioritize longer snippets
			for match_index in 0 .. found.len {
				matches << SnippetMatchedWindow{
					candidate_id:      found[match_index].candidate_id
					buffer_window_len: buffer_window.len
				}
			}
			if matches.len >= max_results {
				break
			}
		}
		lsp_end := snippet_to_utf16(text, buffer_offset)
		if matches.len >= max_results {
			is_incomplete = true
		}
		for match_index in 0 .. matches.len {
			matched := matches[match_index]
			candidate := sorted_snippet_candidates[matched.candidate_id]
			snippet := &scope.snippets[candidate.snippet_index]
			matching_prefix := &snippet.prefix[candidate.prefix_index]
			start := buffer_offset - matched.buffer_window_len
			range := SnippetByteRange{ start: start, end: buffer_offset }
			lsp_start := snippet_to_utf16(text, start)
			lsp_range := SnippetLspRange{ start: lsp_start, end: lsp_end }
			completions << SnippetCompletion{
				replace_range:             range
				new_text:                  snippet.body.clone()
				source:                    SnippetCompletionSource{
					kind:           .lsp
					insert_range:   none
					server_id:      ~uint(0)
					resolved:       true
					lsp_completion: SnippetLspCompletionItem{
						label:              matching_prefix.clone()
						kind:               15
						label_details:      snippet_label_details(snippet)
						insert_text_format: 2
						text_edit:          SnippetInsertReplaceEdit{
							new_text: snippet.body.clone()
							insert:   lsp_range
							replace:  lsp_range
						}
						sort_text:          rune(0x10ffff).str()
					}
					lsp_defaults:   none
				}
				label:                     SnippetCodeLabel{
					text:         matching_prefix.clone()
					runs:         []SnippetLabelRun{}
					filter_range: SnippetByteRange{ start: 0, end: matching_prefix.len }
				}
				icon_path:                 none
				icon_color:                none
				documentation:             SnippetDocumentation{
					kind:        .single_line_and_multi_line_plain_text
					single_line: snippet.name.clone()
					plain_text:  snippet_description(snippet)
				}
				insert_text_mode:          none
				confirm:                   none
				match_start:               start
				snippet_deduplication_key: SnippetDeduplicationKey{
					snippet_index: candidate.snippet_index
					prefix_index:  candidate.prefix_index
				}
				group:                     none
			}
		}
	}
	return SnippetResponse{
		completions:     completions
		display_options: SnippetDisplayOptions{}
		is_incomplete:   is_incomplete
	}
}

pub fn split_words(text &string, unicode &SnippetUnicode) []string {
	mut prev_index := 0
	mut prev_codepoint := ?rune(none)
	characters := snippet_characters(text)
	mut chunks := []string{}
	for character_index in 0 .. characters.len + 1 {
		index := if character_index < characters.len {
			characters[character_index].index
		} else {
			text.len
		}
		codepoint := if character_index < characters.len {
			characters[character_index].codepoint
		} else {
			rune(0)
		}
		if previous := prev_codepoint {
			is_boundary := index == text.len
				|| !unicode.is_uppercase(previous) && unicode.is_uppercase(codepoint)
				|| !unicode.is_alphanumeric(previous) && unicode.is_alphanumeric(codepoint)
			if is_boundary {
				chunks << (*text)[prev_index..index]
				prev_index = index
			}
		}
		prev_codepoint = codepoint
	}
	return chunks
}

// /// Given a string of text immediately before the cursor, iterates over possible
// /// strings a snippet could match to. More precisely: returns an iterator over
// /// suffixes of `text` created by splitting at word boundaries (before & after
// /// every non-word character).
// ///
// /// Shorter suffixes are returned first.
pub fn snippet_candidate_suffixes(text &string, classifier &SnippetClassifier) []string {
	mut prev_index := text.len
	mut prev_codepoint := ?rune(none)
	characters := snippet_characters(text)
	mut suffixes := []string{}
	for character_index := characters.len - 1; character_index >= -1; character_index-- {
		index := if character_index >= 0 { characters[character_index].index } else { 0 }
		codepoint := if character_index >= 0 {
			characters[character_index].codepoint
		} else {
			rune(0)
		}
		previous_index := prev_index
		prev_index = index
		if previous := prev_codepoint {
			if !(classifier.is_word(previous) && classifier.is_word(codepoint)) {
				suffixes << (*text)[previous_index..] // go to end of string
			}
		}
		prev_codepoint = codepoint
	}
	return suffixes
}

fn snippet_characters(text &string) []SnippetCharacter {
	mut characters := []SnippetCharacter{}
	mut index := 0
	for index < text.len {
		codepoint, width := utf8.decode_rune_at(*text, index)
		characters << SnippetCharacter{ index: index, codepoint: codepoint }
		index += width
	}
	return characters
}

fn snippet_first_lowercase(text &string, unicode &SnippetUnicode) string {
	if text.len == 0 {
		return ''.to_owned()
	}
	character, _ := utf8.decode_rune_at(*text, 0)
	return unicode.char_to_lowercase(character)
}

fn snippet_contains_uppercase(text &string, unicode &SnippetUnicode) bool {
	mut index := 0
	for index < text.len {
		character, width := utf8.decode_rune_at(*text, index)
		if unicode.is_uppercase(character) {
			return true
		}
		index += width
	}
	return false
}

fn snippet_to_utf16(text &string, offset int) SnippetUtf16Point {
	mut line := u32(0)
	mut column := u32(0)
	mut index := 0
	for index < offset {
		character, width := utf8.decode_rune_at(*text, index)
		if character == `\n` {
			line++
			column = 0
		} else {
			column += if u32(character) > 0xffff { u32(2) } else { u32(1) }
		}
		index += width
	}
	return SnippetUtf16Point{ line: line, character: column }
}

fn snippet_description(snippet &SnippetDefinition) ?string {
	if description := snippet.description {
		return description.clone()
	}
	return none
}

fn snippet_label_details(snippet &SnippetDefinition) ?SnippetLabelDetails {
	if description := snippet.description {
		return SnippetLabelDetails{ detail: description.clone(), description: none }
	}
	return none
}
