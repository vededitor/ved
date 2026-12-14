// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/edit_prediction_cli/src/word_diff.rs.
module predictionworddiff

import modules.language.languagetextdiff
import modules.agent.edit_prediction.reorderpatch
import strings

pub fn unified_to_word_diff(patch &string) string {
	mut output := strings.new_builder(patch.len)
	mut removed := []string{}
	mut added := []string{}
	for line in reorderpatch.source_lines(patch) {
		if line.starts_with('-') && !line.starts_with('---') {
			removed << line[1..]
		} else if line.starts_with('+') && !line.starts_with('+++') {
			added << line[1..]
		} else {
			flush_changes(mut removed, mut added, mut output)
			output.writeln(line)
		}
	}
	flush_changes(mut removed, mut added, mut output)
	return output.str()
}

fn flush_changes(mut removed []string, mut added []string, mut output strings.Builder) {
	if removed.len == 0 && added.len == 0 { return }
	old := removed.join('\n')
	new := added.join('\n')
	if old.len + new.len > 0 {
		output.write_string(compute_word_diff(&old, &new))
	}
	removed.clear()
	added.clear()
}

fn compute_word_diff(old &string, new &string) string {
	before := tokenize(old)
	after := tokenize(new)
	mut output := strings.new_builder(old.len + new.len)
	for op in diff_tokens(&before, &after) {
		if op.tag != .insert {
			if op.tag != .equal { output.write_string('[-') }
			for i in op.old_start .. op.old_end { output.write_string(before[i]) }
			if op.tag != .equal { output.write_string('-]') }
		}
		if op.tag in [.insert, .replace] {
			output.write_string('{+')
			for i in op.new_start .. op.new_end { output.write_string(after[i]) }
			output.write_string('+}')
		}
	}
	if output.len > 0 && output[output.len - 1] != `\n` { output.write_u8(`\n`) }
	return output.str()
}

fn char_class(ch rune) int {
	if ch == `_` || languagetextdiff.rust_is_alphanumeric(ch) { return 0 }
	if (ch >= 9 && ch <= 13) || (ch >= 0x2000 && ch <= 0x200a)
		|| ch in [0x20, 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] {
		return 1
	}
	return 2
}

pub fn tokenize(text &string) []string {
	mut tokens := []string{}
	mut start := 0
	mut offset := 0
	mut previous := -1
	for ch in text.runes() {
		kind := char_class(ch)
		if offset > start && (kind == 2 || kind != previous) {
			tokens << text[start..offset]
			start = offset
		}
		offset += ch.length_in_bytes()
		previous = kind
	}
	if start < offset { tokens << text[start..offset] }
	return tokens
}

pub enum DiffTag {
	equal
	delete
	insert
	replace
}

pub struct DiffOp implements Copy {
pub mut:
	tag DiffTag
	old_start int
	old_end int
	new_start int
	new_end int
}

pub fn diff_tokens(old &[]string, new &[]string) []DiffOp {
	width := (old.len + new.len + 1) / 2 + 2
	mut search := Search{
		forward: []int{len: 2 * width}
		backward: []int{len: 2 * width}
	}
	search.divide(old, new, 0, old.len, 0, new.len)
	compact(mut search.ops, old, new)
	return coalesce(&search.ops)
}
