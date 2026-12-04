// SPDX-License-Identifier: GPL-3.0-or-later
module editablecontext

import math

struct ExcerptCandidate {
	file_index    int
	excerpt_index int
	order         u64
}

pub fn limit_retrieved_context_to_bytes(files &RelatedFiles, max_bytes u64) RelatedFiles {
	mut candidates := []ExcerptCandidate{}
	mut selected := [][]bool{}
	mut covered := [][]RowRange{}
	for file_index, file in files.files {
		selected << []bool{len: file.excerpts.len}
		covered << []RowRange{}
		for excerpt_index, excerpt in file.excerpts {
			candidates << ExcerptCandidate{ file_index: file_index, excerpt_index: excerpt_index, order: excerpt.order }
		}
	}
	candidates.sort_with_compare(fn (a &ExcerptCandidate, b &ExcerptCandidate) int {
		if a.order != b.order { return if a.order < b.order { -1 } else { 1 } }
		if a.file_index != b.file_index { return a.file_index - b.file_index }
		return a.excerpt_index - b.excerpt_index
	})
	mut used := u64(0)
	for candidate in candidates {
		file := &files.files[candidate.file_index]
		excerpt := &file.excerpts[candidate.excerpt_index]
		added := uncovered_excerpt_bytes(excerpt, covered[candidate.file_index])
		if added == 0 || added > max_bytes - used { continue }
		used += added
		selected[candidate.file_index][candidate.excerpt_index] = true
		push_covered_range(mut covered[candidate.file_index], excerpt.row_range)
	}
	mut output := []RelatedFile{}
	for file_index, file in files.files {
		mut excerpts := []RelatedExcerpt{}
		for excerpt_index, excerpt in file.excerpts {
			if selected[file_index][excerpt_index] { excerpts << excerpt.clone() }
		}
		if excerpts.len == 0 { continue }
		output << RelatedFile{ path: file.path.clone(), max_row: file.max_row, excerpts: excerpts, in_open_source_repo: file.in_open_source_repo }
	}
	return RelatedFiles{ files: output }
}

pub fn uncovered_excerpt_bytes(excerpt &RelatedExcerpt, covered_ranges &[]RowRange) u64 {
	text := shared_text_value(&excerpt.text)
	mut bytes := u64(0)
	mut start := 0
	mut row := excerpt.row_range.start
	for start < text.len && row < excerpt.row_range.end {
		mut end := start
		for end < text.len && (*text)[end] != `\n` { end++ }
		if end < text.len { end++ }
		mut covered := false
		for range in covered_ranges {
			if range.start <= row && row < range.end {
				covered = true
				break
			}
		}
		if !covered { bytes += u64(end - start) }
		start = end
		row++
	}
	return bytes
}

pub fn push_covered_range(mut covered []RowRange, range RowRange) {
	covered << range
	covered.sort_with_compare(fn (a &RowRange, b &RowRange) int {
		if a.start != b.start { return if a.start < b.start { -1 } else { 1 } }
		return if a.end < b.end {
			-1
		} else if a.end > b.end {
			1
		} else {
			0
		}
	})
	mut merged := []RowRange{}
	for item in covered {
		last := merged.len - 1
		if last >= 0 && item.start <= merged[last].end {
			merged[last] = RowRange{ start: merged[last].start, end: math.max(merged[last].end, item.end) }
		} else {
			merged << item
		}
	}
	covered = merged.clone()
}
