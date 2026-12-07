// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.utf8
import strings
import unicode as unicode_props

struct FoldedSpan {
	start        int
	end          int
	original_end int
}

struct FoldedSearchText {
	text  string
	spans []FoldedSpan
}

fn fold_search_text(source &string, track_spans bool) FoldedSearchText {
	mut builder := strings.new_builder(source.len)
	defer { drop_owned(builder) }
	mut spans := []FoldedSpan{}
	mut offset := 0
	for offset < source.len {
		byte := (*source)[offset]
		if byte < 0x80 {
			builder.write_u8(if byte >= `A` && byte <= `Z` { byte | 0x20 } else { byte })
			offset++
			continue
		}
		ch, size := utf8.decode_rune_at(*source, offset)
		folded := unicode_props.fold_full(ch)
		defer { drop_owned(folded) }
		if track_spans && (folded.len != size || next_scalar(&folded, 0) < folded.len) {
			spans << FoldedSpan{ start: builder.len, end: builder.len + folded.len, original_end: offset + size }
		}
		builder.write_string(folded)
		offset += size
	}
	return FoldedSearchText{ text: builder.str(), spans: spans }
}

fn fold_case(source &string) string {
	folded := fold_search_text(source, false)
	drop_owned(folded.spans)
	return folded.text
}

// Unchanged-width scalars need no entry. Reject boundaries inside expansions
// so a match of one "s" can never select half of an original "ß".
fn unfolded_search_offset(offset int, spans &[]FoldedSpan) ?int {
	mut next := 0
	mut upper := spans.len
	for next < upper {
		middle := (next + upper) / 2
		if (*spans)[middle].end <= offset {
			next = middle + 1
		} else {
			upper = middle
		}
	}
	if next < spans.len && offset > (*spans)[next].start { return none }
	if next == 0 { return offset }
	previous := (*spans)[next - 1]
	return offset + previous.original_end - previous.end
}

fn search_text_equal(left &string, right &string, ignore_case bool) bool {
	if *left == *right { return true }
	if !ignore_case { return false }
	folded_left := fold_case(left)
	defer { drop_owned(folded_left) }
	folded_right := fold_case(right)
	defer { drop_owned(folded_right) }
	return folded_left == folded_right
}
