// SPDX-License-Identifier: GPL-3.0-or-later
// Zed code_context_menus.rs:1521-1618; split_words support follows the pinned
// sibling editor/completions.rs:1560-1579 and Rust1.100 Unicode18 predicates.
module codecontextmenus

struct CompletionSortKey implements Owned {
	original    int
	other_match bool
	exact       bool
	snippet     int
	score       f64
	positions   []int
	exact_case  int
	sort_text   []string
	sort_kind   int
	sort_label  string
}

fn sort_decode_at(text &string, index int) (rune, int) {
	first := (*text)[index]
	if first < 0x80 { return rune(first), 1 }
	width := if first < 0xe0 {
		2
	} else if first < 0xf0 {
		3
	} else {
		4
	}
	assert index + width <= text.len
	mut value := u32(first & if width == 2 {
		u8(0x1f)
	} else if width == 3 {
		u8(0x0f)
	} else {
		u8(0x07)
	})
	for part in 1 .. width { value = (value << 6) | u32((*text)[index + part] & 0x3f) }
	return rune(value), width
}

fn sort_word_boundary(previous rune, current rune) bool {
	return (!sort_uppercase(previous) && sort_uppercase(current)) || (!sort_alphanumeric(previous) && sort_alphanumeric(current))
}

pub fn completion_split_words(text &string) []string {
	mut result := []string{}
	if text.len == 0 { return result }
	mut start := 0
	mut index := 0
	mut previous := rune(0)
	for index < text.len {
		current, width := sort_decode_at(text, index)
		if index > 0 && sort_word_boundary(previous, current) {
			result << (*text)[start..index]
			start = index
		}
		previous = current
		index += width
	}
	result << (*text)[start..]
	return result
}

fn sort_word_start_matches(text &string, query_start rune) bool {
	mut index := 0
	mut previous := rune(0)
	for index < text.len {
		current, width := sort_decode_at(text, index)
		if (index == 0 || sort_word_boundary(previous, current)) && sort_first_lowercase(current) == query_start {
			return true
		}
		previous = current
		index += width
	}
	return false
}

// OrderedFloat puts every NaN above ordinary numbers and equates NaNs and
// signed zeros. The source wraps it in Reverse, placing NaNs first.
fn sort_score_compare(a f64, b f64) int {
	if a != a { return if b != b { 0 } else { -1 } }
	if b != b { return 1 }
	return if a > b {
		-1
	} else if a < b {
		1
	} else {
		0
	}
}

fn sort_key_compare(a &CompletionSortKey, b &CompletionSortKey) int {
	if a.other_match != b.other_match { return if a.other_match { 1 } else { -1 } }
	if !a.other_match {
		if a.exact != b.exact { return if a.exact { -1 } else { 1 } }
		if a.snippet != b.snippet { return if a.snippet > b.snippet { -1 } else { 1 } }
	}
	score := sort_score_compare(a.score, b.score)
	if score != 0 || a.other_match { return score }
	limit := if a.positions.len < b.positions.len { a.positions.len } else { b.positions.len }
	for index in 0 .. limit {
		if a.positions[index] != b.positions[index] {
			return if a.positions[index] < b.positions[index] { -1 } else { 1 }
		}
	}
	if a.positions.len != b.positions.len {
		return if a.positions.len < b.positions.len { -1 } else { 1 }
	}
	if a.exact_case != b.exact_case { return if a.exact_case > b.exact_case { -1 } else { 1 } }
	if (a.sort_text.len == 0) != (b.sort_text.len == 0) {
		return if a.sort_text.len == 0 { -1 } else { 1 }
	}
	if a.sort_text.len > 0 && a.sort_text[0] != b.sort_text[0] {
		return if a.sort_text[0] < b.sort_text[0] { -1 } else { 1 }
	}
	if a.sort_kind != b.sort_kind { return if a.sort_kind < b.sort_kind { -1 } else { 1 } }
	return if a.sort_label < b.sort_label {
		-1
	} else if a.sort_label > b.sort_label {
		1
	} else {
		0
	}
}

fn sort_merge_indices(mut order []int, mut temporary []int, keys &[]CompletionSortKey, start int, end int) {
	if end - start < 2 { return }
	middle := start + (end - start) / 2
	sort_merge_indices(mut order, mut temporary, keys, start, middle)
	sort_merge_indices(mut order, mut temporary, keys, middle, end)
	mut left := start
	mut right := middle
	mut out := start
	for left < middle || right < end {
		take_left := if right >= end {
			true
		} else if left >= middle {
			false
		} else {
			left_key := order[left]
			right_key := order[right]
			// The owning key array is fixed for this entire sort. Only the
			// separate scalar index arrays mutate; neither borrowed pointer escapes.
			sort_key_compare(unsafe { &keys[left_key] }, unsafe { &keys[right_key] }) <= 0
		}
		if take_left {
			temporary[out] = order[left]
			left++
		} else {
			temporary[out] = order[right]
			right++
		}
		out++
	}
	for index in start .. end { order[index] = temporary[index] }
}

pub fn sort_string_matches(matches []StringMatch, query []string, snippet_sort_order SnippetSortOrder, completions &[]Completion) []StringMatch {
	defer {
		drop_owned(matches)
		drop_owned(query)
	}
	has_start := query.len > 0 && query[0].len > 0
	mut query_start := rune(0)
	if has_start {
		first, _ := sort_decode_at(&query[0], 0)
		query_start = sort_first_lowercase(first)
	}
	mut keys := []CompletionSortKey{}
	defer { drop_owned(keys) }
	for index in 0 .. matches.len {
		candidate := &matches[index]
		assert candidate.candidate_id < u64(completions.len)
		completion_index := int(candidate.candidate_id)
		// The caller lends an immutable, fixed-length completion collection.
		// This local pointer never escapes or crosses a mutating callback.
		completion := unsafe { &completions[completion_index] }
		is_snippet := completion.is_snippet_kind()
		if snippet_sort_order == .none && is_snippet { continue }
		other := !is_snippet && has_start && !sort_word_start_matches(&candidate.string, query_start)
		mut sort_text := []string{}
		if completion.source_kind == .lsp && completion.sort_text.len > 0 {
			sort_text << completion.sort_text[0].clone()
		}
		if completion.source_kind == .dap {
			sort_text << if completion.sort_text.len > 0 {
				completion.sort_text[0].clone()
			} else {
				''.to_owned()
			}
		}
		exact := query.len > 0 && completion.filter_text == query[0]
		snippet := match snippet_sort_order {
			.top {
				if is_snippet { 1 } else { 0 }
			}
			.bottom {
				if is_snippet { 0 } else { 1 }
			}
			else { 0 }
		}
		query_text := if query.len > 0 { query[0].clone() } else { ''.to_owned() }
		exact_case := exact_case_match_count(&query_text, candidate)
		keys << CompletionSortKey{
			original:    index
			other_match: other
			exact:       exact
			snippet:     snippet
			score:       candidate.score
			positions:   candidate.positions.clone()
			exact_case:  exact_case
			sort_text:   sort_text
			sort_kind:   completion.sort_kind
			sort_label:  completion.sort_label.clone()
		}
	}
	mut order := []int{len: keys.len, init: index}
	mut temporary := []int{len: keys.len}
	sort_merge_indices(mut order, mut temporary, &keys, 0, keys.len)
	mut result := []StringMatch{cap: keys.len}
	for index in order { result << matches[keys[index].original].clone() }
	return result
}
