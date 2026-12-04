// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. and contributors.
// vtest vflags: -ownership -W -gc none
module editreversal

import sync.arc

// Deterministic external test adapters. The production integration uses imara's
// Histogram implementation; these unambiguous fixtures use an independent LCS
// oracle to exercise byte-range accounting and the translated local algorithms.
fn fixture_lines(text &string) []string {
	mut result := []string{}
	mut start := 0
	for i, byte in *text {
		if byte == `\n` {
			result << (*text)[start..i + 1]
			start = i + 1
		}
	}
	if start < text.len { result << (*text)[start..] }
	return result
}

fn fixture_tokens(text &string) []string { return tokenize_chars(text) }

fn fixture_diff(before &[]string, after &[]string) []TokenHunk {
	m := before.len
	n := after.len
	mut table := [][]int{len: m + 1, init: []int{len: n + 1}}
	for i := m - 1; i >= 0; i-- {
		for j := n - 1; j >= 0; j-- {
			table[i][j] = if (*before)[i] == (*after)[j] {
				table[i + 1][j + 1] + 1
			} else {
				max_int(table[i + 1][j], table[i][j + 1])
			}
		}
	}
	mut hunks := []TokenHunk{}
	mut i := 0
	mut j := 0
	mut old_start := -1
	mut new_start := -1
	for i < m || j < n {
		if i < m && j < n && (*before)[i] == (*after)[j] {
			if old_start >= 0 {
				hunks << TokenHunk{ before: ByteRange{ start: old_start, end: i }, after: ByteRange{ start: new_start, end: j } }
				old_start = -1
			}
			i++
			j++
		} else {
			if old_start < 0 {
				old_start = i
				new_start = j
			}
			if j < n && (i == m || table[i][j + 1] >= table[i + 1][j]) { j++ } else { i++ }
		}
	}
	if old_start >= 0 {
		hunks << TokenHunk{ before: ByteRange{ start: old_start, end: i }, after: ByteRange{ start: new_start, end: j } }
	}
	return hunks
}

fn fixture_apply(diff &string, text &string) !string {
	hunks := parse_diff_hunks(diff)
	if hunks.len == 0 { return error('no hunks') }
	original := rust_lines(text)
	mut result := []string{}
	mut cursor := 0
	for hunk in hunks {
		target := int(saturating_sub(hunk.old_start, 1))
		if target < cursor || target > original.len { return error('invalid start') }
		for cursor < target {
			result << original[cursor].clone()
			cursor++
		}
		for line in hunk.lines {
			if line.kind != .addition {
				if cursor >= original.len || original[cursor] != line.text {
					return error('context mismatch')
				}
				cursor++
			}
			if line.kind != .deletion { result << line.text.clone() }
		}
	}
	for cursor < original.len {
		result << original[cursor].clone()
		cursor++
	}
	nonempty := result.len > 0
	mut joined := result.join('\n')
	if text.ends_with('\n') && nonempty { joined += '\n' }
	return joined
}

fn make_engine() Engine {
	return Engine{ hooks: Hooks{ lines: fixture_lines, tokenize: fixture_tokens, histogram: fixture_diff, apply_diff: fixture_apply } }
}

fn test_hunk_headers_and_roundtrip() {
	sample_0 := '@@ -12 +7,3 @@ label'
	sample_1 := '@@ -4294967296 +1 @@'
	sample_2 := '@@ -1,x +1 @@'
	sample_3 := ''
	sample_4 := '+x\n'

	header := parse_hunk_header(&sample_0) or { panic('header') }
	assert header == HunkHeader{ old_start: 12, old_count: 1, new_start: 7, new_count: 3 }
	assert parse_hunk_header(&sample_1) == none
	assert parse_hunk_header(&sample_2) == none
	diff := '--- a/f\n+++ b/f\n@@ -1,2 +1,2 @@\n same\n-old\n+new\n'
	hunks := parse_diff_hunks(&diff)
	assert hunks.len == 1 && hunks[0].lines.len == 3
	assert format_hunk(&hunks[0]) == '@@ -1,2 +1,2 @@\n same\n-old\n+new\n'
	reversed := reverse_diff(&diff)
	assert reversed == '+++ a/f\n--- b/f\n@@ -1,2 +1,2 @@\n same\n+old\n-new\n'
	assert reverse_diff(&reversed) == diff
	assert reverse_diff(&sample_3) == ''
	assert reverse_diff(&sample_4) == '-x\n'
}

fn test_excerpt_filter_and_offsets() {
	diff := '@@ -1,1 +1,2 @@\n a\n+b\n@@ -4,3 +5,3 @@\n same\n-old\n+new\n tail\n'
	filtered, offset := filter_diff_hunks_by_excerpt(&diff, 5, 1)
	assert filtered == '@@ -1,1 +1,1 @@\n-old\n+new\n'
	assert offset == 1
	outside, _ := filter_diff_hunks_by_excerpt(&diff, 20, 2)
	assert outside.len == 0
}

fn test_unicode_lcs_and_overlap_character_counts() {
	sample_0 := '你好世界'
	sample_1 := '你们好世界'
	sample_2 := ''
	sample_3 := 'abc'
	sample_4 := 'adc'

	assert compute_lcs_length(&sample_0, &sample_1) == 4
	assert compute_lcs_length(&sample_2, &sample_3) == 0
	assert compute_lcs_length(&sample_3, &sample_4) == 2
	additions := [HistoryAdditionRange{ range_in_current: ByteRange{ start: 0, end: 6 } }]
	predictions := [GranularEdit{ range: ByteRange{ start: 3, end: 6 }, old_text: '好'.to_owned() }]
	assert compute_reversed_additions(&additions, &predictions) == 1
	deletions := [HistoryDeletionRange{ deleted_text: '你好'.to_owned(), position_in_current: 0 }]
	restore := [GranularEdit{ range: ByteRange{}, new_text: '你们好'.to_owned() }]
	assert compute_restored_deletions(&deletions, &restore) == 2
}

fn test_normalize_extensions_reductions_and_mixed_edits() {
	engine := make_engine()
	extension := engine.normalize_extension_edits([GranularEdit{ range: ByteRange{ start: 10, end: 13 }, old_text: 'epr'.to_owned(), new_text: 'eprintln!()'.to_owned() }])
	mut inserted := 0
	for edit in extension {
		assert edit.old_text.len == 0
		inserted += edit.new_text.runes().len
	}
	assert inserted == 8
	reduction := engine.normalize_extension_edits([GranularEdit{ range: ByteRange{ start: 3, end: 8 }, old_text: 'ifrom'.to_owned(), new_text: 'from'.to_owned() }])
	assert reduction.len == 1 && reduction[0].old_text == 'i' && reduction[0].new_text.len == 0
	assert reduction[0].range == ByteRange{ start: 3, end: 4 }
	mixed := engine.normalize_extension_edits([GranularEdit{ range: ByteRange{ start: 0, end: 3 }, old_text: 'abc'.to_owned(), new_text: 'axd'.to_owned() }])
	assert mixed.len == 1 && mixed[0].old_text == 'abc' && mixed[0].new_text == 'axd'
}

fn test_history_ranges_offset_and_diff_thresholds() {
	history := [
		GranularEdit{ range: ByteRange{ start: 1, end: 2 }, old_text: 'b'.to_owned(), new_text: 'XY'.to_owned() },
		GranularEdit{ range: ByteRange{ start: 4, end: 4 }, new_text: 'Z'.to_owned() },
	]
	additions := compute_history_addition_ranges(&history)
	assert additions[0].range_in_current == ByteRange{ start: 1, end: 3 }
	assert additions[1].range_in_current == ByteRange{ start: 5, end: 6 }
	deletions := compute_history_deletion_ranges(&history)
	assert deletions.len == 1 && deletions[0].position_in_current == 1
	assert should_perform_token_diff_within_hunk(ByteRange{ end: 512 }, ByteRange{ end: 512 }, ByteRange{ end: 8 }, ByteRange{ end: 8 })
	assert !should_perform_token_diff_within_hunk(ByteRange{ end: 513 }, ByteRange{ end: 512 }, ByteRange{ end: 8 }, ByteRange{ end: 8 })
}

fn test_reversal_overlap_and_borrowed_char_diff() {
	sample_0 := 'abc'
	sample_1 := 'abXc'
	sample_2 := ''
	sample_3 := '你好'
	sample_4 := '你'
	sample_5 := 'abcdef'

	engine := make_engine()
	complete := engine.compute_reversal_overlap(&sample_0, &sample_1, &sample_0)
	assert complete.ratio() == 1
	unicode := engine.compute_reversal_overlap(&sample_2, &sample_3, &sample_4)
	assert unicode == ReversalOverlap{ chars_reversing_user_edits: 1, total_chars_in_prediction: 1 }
	unchanged := engine.compute_reversal_overlap(&sample_0, &sample_0, &sample_5)
	assert unchanged.ratio() == 0
	old := '你好'.to_owned()
	new := '你呀好'.to_owned()
	edits := engine.char_diff(&old, &new)
	assert edits.len == 1 && edits[0].range == ByteRange{ start: 3, end: 3 }
	assert *edits[0].replacement == '呀'
	assert new == '你呀好'
}

fn test_lenient_diff_fallback_and_recent_history_selection() {
	sample_0 := 'old\nkeep\nother'
	sample_1 := 'src/main.rs'
	sample_2 := 'abXc'
	sample_3 := 'abc'
	sample_4 := 'other.rs'
	sample_5 := 'abYc'

	engine := make_engine()
	broken := '@@ -1 +1 @@\n-old\n+new\n@@ -3 +3 @@\n-missing\n+changed\n'
	assert engine.apply_diff_to_string_lenient(&broken, &sample_0) == 'new\nkeep\nother'
	history := [arc.new(Event{ path: 'project/src/main.rs'.to_owned(), diff: '@@ -1 +1 @@\n-abc\n+abXc\n'.to_owned() })]
	refs := filter_edit_history_by_path(&history, &sample_1)
	assert refs.len == 1 && refs[0].event.path == 'project/src/main.rs'
	assert engine.compute_prediction_reversal_ratio_from_history(&sample_2, &history, none, &sample_3, &sample_1) == 1
	assert engine.compute_prediction_reversal_ratio_from_history(&sample_2, &history, u32(0), &sample_3, &sample_1) == 1
	assert engine.compute_prediction_reversal_ratio_from_history(&sample_2, &history, none, &sample_3, &sample_4) == 0
	predicted := [history[0].clone(),
		arc.new(Event{ path: 'src/main.rs'.to_owned(), diff: '@@ -1 +1 @@\n-abXc\n+abYc\n'.to_owned(), predicted: true })]
	assert engine.compute_prediction_reversal_ratio_from_history(&sample_5, &predicted, none, &sample_3, &sample_1) == 0
}
