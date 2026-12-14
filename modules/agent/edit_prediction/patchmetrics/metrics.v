// SPDX-License-Identifier: GPL-3.0-or-later
module patchmetrics

import encoding.utf8
import modules.agent.edit_prediction.reorderpatch

// Explicit owners preserve Rust HashMap moves even when the compiler's
// standalone map-return inference does not classify a map as an owner.
pub struct Counts implements Owned, IClone {
pub mut:
	entries map[string]int
}

pub struct CountsDelta implements Owned, IClone {
pub mut:
	entries map[string]int
}

pub fn (counts &Counts) len() int { return counts.entries.len }

pub fn (counts &Counts) get(key &string) int { return counts.entries[*key] }

pub const chr_f_char_order = 6
pub const chr_f_beta = 0.5
const context_chars = chr_f_char_order - 1

pub struct ClassificationMetrics {
pub mut:
	true_positives  int
	false_positives int
	false_negatives int
}

pub fn from_counts(expected &Counts, actual &Counts) ClassificationMetrics {
	mut result := ClassificationMetrics{}
	for ngram, expected_count in expected.entries {
		actual_count := actual.entries[ngram]
		if actual_count > expected_count {
			result.false_positives += actual_count - expected_count
		} else {
			result.false_negatives += expected_count - actual_count
		}
		result.true_positives += int_min(expected_count, actual_count)
	}
	for ngram, actual_count in actual.entries {
		if ngram !in expected.entries { result.false_positives += actual_count }
	}
	return result
}

pub fn (mut metrics ClassificationMetrics) accumulate(other &ClassificationMetrics) {
	metrics.true_positives += other.true_positives
	metrics.false_positives += other.false_positives
	metrics.false_negatives += other.false_negatives
}

pub fn (metrics &ClassificationMetrics) precision() f64 {
	total := metrics.true_positives + metrics.false_positives
	return if total == 0 { 0.0 } else { f64(metrics.true_positives) / f64(total) }
}

pub fn (metrics &ClassificationMetrics) recall() f64 {
	total := metrics.true_positives + metrics.false_negatives
	return if total == 0 { 0.0 } else { f64(metrics.true_positives) / f64(total) }
}

pub fn (metrics &ClassificationMetrics) f1() f64 {
	precision := metrics.precision()
	recall := metrics.recall()
	return if precision + recall == 0 { 0.0 } else { 2 * precision * recall / (precision + recall) }
}

pub fn delta_chr_f_beta() f64 { return chr_f_beta }

pub struct DeltaChrFMetrics {
pub:
	score     f64
	beta      f64
	counts    ClassificationMetrics
	precision f64
	recall    f64
}

pub fn delta_chr_f(original &string, expected &string, actual &string) DeltaChrFMetrics {
	if *original == *expected && *expected == *actual {
		return DeltaChrFMetrics{ score: 100, beta: chr_f_beta, precision: 1, recall: 1 }
	}
	orig_chars := filter_whitespace_chars(original)
	exp_chars := filter_whitespace_chars(expected)
	act_chars := filter_whitespace_chars(actual)
	orig_for_exp, exp_region := extract_changed_regions(&orig_chars, &exp_chars)
	orig_for_act, act_region := extract_changed_regions(&orig_chars, &act_chars)
	mut precision := 0.0
	mut recall := 0.0
	mut total_counts := ClassificationMetrics{}
	for order in 1 .. chr_f_char_order + 1 {
		orig_exp := count_ngrams_from_chars(&orig_for_exp, order)
		exp := count_ngrams_from_chars(&exp_region, order)
		expected_delta := compute_ngram_delta(&exp, &orig_exp)
		orig_act := count_ngrams_from_chars(&orig_for_act, order)
		act := count_ngrams_from_chars(&act_region, order)
		actual_delta := compute_ngram_delta(&act, &orig_act)
		if expected_delta.entries.len == 0 && actual_delta.entries.len == 0 {
			precision += 1
			recall += 1
			continue
		}
		expected_counts := ngram_delta_to_counts(&expected_delta)
		actual_counts := ngram_delta_to_counts(&actual_delta)
		counts := from_counts(&expected_counts, &actual_counts)
		precision += counts.precision()
		recall += counts.recall()
		total_counts.accumulate(&counts)
	}
	precision /= chr_f_char_order
	recall /= chr_f_char_order
	score := if precision + recall == 0 {
		0.0
	} else {
		(1 + chr_f_beta * chr_f_beta) * precision * recall / (chr_f_beta * chr_f_beta * precision + recall) * 100
	}
	return DeltaChrFMetrics{ score: score, beta: chr_f_beta, counts: total_counts, precision: precision, recall: recall }
}

pub fn filter_whitespace_chars(text &string) []rune {
	chars := text.runes()
	return collapse_whitespace(&chars)
}

pub fn collapse_whitespace(chars &[]rune) []rune {
	mut result := []rune{}
	mut last_whitespace := rune(0)
	for c in *chars {
		if utf8.is_space(c) && c != `\n` {
			if last_whitespace != ` ` {
				result << ` `
				last_whitespace = ` `
			}
		} else if c == `\n` {
			if last_whitespace != `\n` {
				result << c
				last_whitespace = `\n`
			}
		} else {
			result << c
			last_whitespace = 0
		}
	}
	return result
}

pub fn extract_changed_regions(original &[]rune, modified &[]rune) ([]rune, []rune) {
	mut prefix := 0
	for prefix < int_min(original.len, modified.len) && (*original)[prefix] == (*modified)[prefix] {
		prefix++
	}
	max_suffix := int_min(original.len - prefix, modified.len - prefix)
	mut suffix := 0
	for suffix < max_suffix && (*original)[original.len - suffix - 1] == (*modified)[modified.len - suffix - 1] {
		suffix++
	}
	old_end := original.len - suffix
	new_end := modified.len - suffix
	if prefix >= old_end && prefix >= new_end { return []rune{}, []rune{} }
	start := int_max(0, prefix - context_chars)
	return (*original)[start..int_min(old_end + context_chars, original.len)].clone(), (*modified)[start..int_min(new_end + context_chars, modified.len)].clone()
}

pub fn count_ngrams_from_chars(chars &[]rune, n int) Counts {
	assert n > 0
	mut counts := Counts{}
	if chars.len < n { return counts }
	for i in 0 .. chars.len - n + 1 {
		ngram := (*chars)[i..i + n].string()
		counts.entries[ngram] = counts.entries[ngram] + 1
	}
	return counts
}

pub fn chr_f_ngram_counts(text &string) []Counts {
	chars := filter_whitespace_chars(text)
	mut result := []Counts{}
	for order in 1 .. chr_f_char_order + 1 { result << count_ngrams_from_chars(&chars, order) }
	return result
}

pub fn compute_ngram_delta(after &Counts, before &Counts) CountsDelta {
	mut delta := CountsDelta{}
	for ngram, count in before.entries { delta.entries[ngram] = after.entries[ngram] - count }
	for ngram, count in after.entries {
		if ngram !in before.entries { delta.entries[ngram] = count }
	}
	return delta
}

pub fn ngram_delta_to_counts(delta &CountsDelta) Counts {
	mut counts := Counts{}
	for ngram, change in delta.entries {
		if change > 0 {
			counts.entries[ngram] = change
		} else if change < 0 {
			counts.entries['¬${ngram}'] = -change
		}
	}
	return counts
}

pub fn count_ngrams(text &string, n int) Counts {
	chars := text.runes()
	return count_ngrams_from_chars(&chars, n)
}

pub fn braces_disbalance(text &string) int {
	mut curly := 0
	mut round := 0
	mut square := 0
	for c in text.runes() {
		match c {
			`{` { curly++ }
			`}` { curly-- }
			`(` { round++ }
			`)` { round-- }
			`[` { square++ }
			`]` { square-- }
			else {}
		}
	}
	return abs_int(curly) + abs_int(round) + abs_int(square)
}

fn abs_int(value int) int { return if value < 0 { -value } else { value } }

pub fn extract_changed_lines_from_diff(diff &string) Counts {
	mut counts := Counts{}
	for line in reorderpatch.source_lines(diff) {
		if line.starts_with('---') || line.starts_with('+++') || line.starts_with('@@') || line.starts_with('diff ') || line.starts_with('index ') {
			continue
		}
		if line.starts_with('+') || line.starts_with('-') {
			counts.entries[line] = counts.entries[line] + 1
		}
	}
	return counts
}

pub fn exact_lines_match(expected_patch &string, actual_patch &string) ClassificationMetrics {
	expected := extract_changed_lines_from_diff(expected_patch)
	actual := extract_changed_lines_from_diff(actual_patch)
	return from_counts(&expected, &actual)
}

pub fn has_isolated_whitespace_changes(patch_str &string, cursor_row ?u32) bool {
	patch := parse_metrics_patch(patch_str)
	for hunk in patch.hunks {
		mut new_text_line := hunk.new_start
		for i, line in hunk.lines {
			match line.kind {
				.addition {
					addition_line := new_text_line
					new_text_line++
					if row := cursor_row {
						if reorderpatch.rust_is_blank(&line.text) && int(row) + 1 == addition_line {
							continue
						}
					}
				}
				.deletion {}
				.context {
					new_text_line++
					continue
				}
				else { continue }
			}
			if !reorderpatch.rust_is_blank(&line.text) { continue }
			if is_whitespace_change_isolated(&hunk.lines, i) { return true }
		}
	}
	return false
}

pub fn is_whitespace_change_isolated(lines &[]reorderpatch.PatchLine, index int) bool {
	for i := index - 1; i >= 0; i-- {
		if (*lines)[i].kind !in [.addition, .deletion] { break }
		if !reorderpatch.rust_is_blank(&(*lines)[i].text) { return false }
	}
	for i in index + 1 .. lines.len {
		if (*lines)[i].kind !in [.addition, .deletion] { break }
		if !reorderpatch.rust_is_blank(&(*lines)[i].text) { return false }
	}
	return true
}

pub fn is_editable_region_correct(actual_patch &string) bool {
	patch := parse_metrics_patch(actual_patch)
	if patch.hunks.len == 0 { return true }
	mut deletions := 0
	for line in patch.hunks[0].lines {
		if line.kind != .deletion { break }
		deletions++
	}
	return deletions < 3
}

pub struct TokenChangeCounts {
pub mut:
	inserted_tokens int
	deleted_tokens  int
}

pub enum DiffTag {
	equal
	delete
	insert
	replace
}

pub struct DiffOp {
pub:
	tag       DiffTag
	old_start int
	old_end   int
	new_start int
	new_end   int
}

pub fn count_patch_token_changes(patch &string) TokenChangeCounts {
	mut counts := TokenChangeCounts{}
	mut old_lines := []string{}
	mut new_lines := []string{}
	for line in reorderpatch.source_lines(patch) {
		if line.starts_with('---') || line.starts_with('+++') || line.starts_with('@@') || line.starts_with('diff ') || line.starts_with('index ') {
			flush_token_changes(mut old_lines, mut new_lines, mut counts)
		} else if line.starts_with('-') {
			old_lines << line[1..]
		} else if line.starts_with('+') {
			new_lines << line[1..]
		} else {
			flush_token_changes(mut old_lines, mut new_lines, mut counts)
		}
	}
	flush_token_changes(mut old_lines, mut new_lines, mut counts)
	return counts
}

fn flush_token_changes(mut old_lines []string, mut new_lines []string, mut counts TokenChangeCounts) {
	if old_lines.len == 0 && new_lines.len == 0 { return }
	old_text := old_lines.join('\n')
	new_text := new_lines.join('\n')
	old_tokens := tokenize(&old_text)
	new_tokens := tokenize(&new_text)
	for op in diff_tokens(&old_tokens, &new_tokens) {
		match op.tag {
			.equal {}
			.delete { counts.deleted_tokens += op.old_end - op.old_start }
			.insert { counts.inserted_tokens += op.new_end - op.new_start }
			.replace {
				counts.deleted_tokens += op.old_end - op.old_start
				counts.inserted_tokens += op.new_end - op.new_start
			}
		}
	}
	old_lines.clear()
	new_lines.clear()
}

pub fn diff_tokens(old &[]string, new &[]string) []DiffOp {
	// Typed in-process substitute for similar::TextDiff's LCS edit script.
	width := new.len + 1
	mut lcs := []int{len: (old.len + 1) * width}
	for i := old.len - 1; i >= 0; i-- {
		for j := new.len - 1; j >= 0; j-- {
			lcs[i * width + j] = if (*old)[i] == (*new)[j] {
				1 + lcs[(i + 1) * width + j + 1]
			} else {
				int_max(lcs[(i + 1) * width + j], lcs[i * width + j + 1])
			}
		}
	}
	mut ops := []DiffOp{}
	mut i := 0
	mut j := 0
	for i < old.len || j < new.len {
		old_start := i
		new_start := j
		if i < old.len && j < new.len && (*old)[i] == (*new)[j] {
			for i < old.len && j < new.len && (*old)[i] == (*new)[j] {
				i++
				j++
			}
			ops << DiffOp{ tag: .equal, old_start: old_start, old_end: i, new_start: new_start, new_end: j }
		} else {
			for i < old.len || j < new.len {
				if i < old.len && j < new.len && (*old)[i] == (*new)[j] { break }
				if i < old.len && (j == new.len || lcs[(i + 1) * width + j] >= lcs[i * width + j + 1]) {
					i++
				} else {
					j++
				}
			}
			tag := if i == old_start {
				DiffTag.insert
			} else if j == new_start {
				DiffTag.delete
			} else {
				DiffTag.replace
			}
			ops << DiffOp{ tag: tag, old_start: old_start, old_end: i, new_start: new_start, new_end: j }
		}
	}
	return ops
}

pub fn reconstruct_texts_from_diff(patch_str &string) (string, string) {
	patch := parse_metrics_patch(patch_str)
	mut old := []string{}
	mut new := []string{}
	for hunk in patch.hunks {
		for line in hunk.lines {
			match line.kind {
				.context {
					old << line.text.clone()
					new << line.text.clone()
				}
				.deletion { old << line.text.clone() }
				.addition { new << line.text.clone() }
				else {}
			}
		}
	}
	return old.join('\n'), new.join('\n')
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }
