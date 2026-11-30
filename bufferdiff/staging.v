// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

pub struct ReplacementEdit implements IClone {
pub mut:
	range ByteRange
	text  SharedText
}

// present=false is Rust None (delete index file); present=true with no edits is
// Some(vec![]) and leaves an existing file alone.
pub struct IndexEdits implements Owned, IClone {
pub mut:
	present bool
	edits   []ReplacementEdit
}

pub struct IndexResult implements Owned {
pub mut:
	index          IndexEdits
	pending        PendingHunks
	debug_messages []string
}

pub fn snapshot_compute_uncommitted_index_edits(snapshot &DiffSnapshot, unstaged &DiffSnapshot, stage bool, hunks &Hunks, buffer &TextSnapshot, file_exists bool) IndexResult {
	if !(unstaged.base_text_exists && snapshot.base_text_exists && (file_exists || !stage)) {
		index_len := if unstaged.base_text_exists { text_len(&unstaged.base_text) } else { u64(0) }
		mut whole := IndexResult{
			pending:        PendingHunks{ values: [pending_hunk_new(AnchorRange{ start: min_anchor(buffer.buffer_id), end: max_anchor(buffer.buffer_id) }, ByteRange{ end: index_len }, buffer.version.clone(), .set_secondary_status, stage)] }
			debug_messages: [if stage {
				'stage all'
			} else {
				'unstage all'
			}]
		}
		whole.index.present = if stage { file_exists } else { snapshot.base_text_exists }
		if whole.index.present {
			replacement := if stage { buffer.text.clone() } else { snapshot.base_text.text.clone() }
			whole.index.edits << ReplacementEdit{ range: ByteRange{ end: index_len }, text: shared_text(replacement) }
		}
		return whole
	}
	mut result := IndexResult{ index: IndexEdits{ present: true } }
	mut acted := []int{}
	for i, hunk in hunks.values {
		if (stage && hunk.secondary_status == .no_secondary_hunk) || (!stage && hunk.secondary_status == .has_secondary_hunk) {
			continue
		}
		acted << i
	}
	mut unstaged_index := 0
	mut acted_index := 0
	mut prev_buffer_end := u64(0)
	mut prev_base_end := u64(0)
	for acted_index < acted.len {
		hunk := &hunks.values[acted[acted_index]]
		acted_index++
		result.pending.values << pending_hunk_new(hunk.buffer_range, hunk.diff_base_byte_range, buffer.version.clone(), .set_secondary_status, stage)
		for unstaged_index < unstaged.hunks.len && anchor_cmp(buffer, unstaged.hunks[unstaged_index].buffer_range.end, hunk.buffer_range.start) < 0 {
			prev_base_end = unstaged.hunks[unstaged_index].diff_base_byte_range.end
			prev_buffer_end = anchor_offset(buffer, unstaged.hunks[unstaged_index].buffer_range.end)
			unstaged_index++
		}
		mut buffer_range := anchor_range_offsets(buffer, hunk.buffer_range)
		assert buffer_range.start >= prev_buffer_end
		mut index_start := prev_base_end + buffer_range.start - prev_buffer_end
		for {
			if unstaged_index < unstaged.hunks.len {
				other := &unstaged.hunks[unstaged_index]
				other_range := anchor_range_offsets(buffer, other.buffer_range)
				if other_range.start <= buffer_range.end {
					prev_base_end = other.diff_base_byte_range.end
					prev_buffer_end = other_range.end
					index_start = min_u64(index_start, other.diff_base_byte_range.start)
					buffer_range.start = min_u64(buffer_range.start, other_range.start)
					buffer_range.end = max_u64(buffer_range.end, other_range.end)
					unstaged_index++
					continue
				}
			}
			if acted_index < acted.len {
				next := &hunks.values[acted[acted_index]]
				next_range := anchor_range_offsets(buffer, next.buffer_range)
				if next_range.start <= buffer_range.end {
					buffer_range.end = max_u64(buffer_range.end, next_range.end)
					result.pending.values << pending_hunk_new(next.buffer_range, next.diff_base_byte_range, buffer.version.clone(), .set_secondary_status, stage)
					acted_index++
					continue
				}
			}
			break
		}
		index_end := min_u64(prev_base_end + sat_sub(buffer_range.end, prev_buffer_end), text_len(&unstaged.base_text))
		index_start = min_u64(index_start, index_end)
		replacement := if stage {
			text_slice(buffer, buffer_range)
		} else {
			text_slice(&snapshot.base_text, hunk.diff_base_byte_range)
		}
		result.debug_messages << '${if stage { 'staging' } else { 'unstaging' }} hunk ${buffer_range.start}..${buffer_range.end}'
		merge_index_edit(mut result.index, ByteRange{ start: index_start, end: index_end }, replacement)
	}
	validate_index_edits(&result.index)
	return result
}

fn merge_index_edit(mut index IndexEdits, range ByteRange, replacement string) {
	if index.edits.len > 0 && range.start <= index.edits[index.edits.len - 1].range.end {
		last := index.edits.pop()
		assert range.start == last.range.end
		assert range.end >= last.range.end
		previous := shared_text_copy(&last.text)
		index.edits << ReplacementEdit{ range: ByteRange{ start: last.range.start, end: range.end }, text: shared_text(previous + replacement) }
	} else {
		index.edits << ReplacementEdit{ range: range, text: shared_text(replacement) }
	}
}

fn validate_index_edits(index &IndexEdits) {
	for i in 1 .. index.edits.len {
		assert index.edits[i - 1].range.end < index.edits[i].range.start
	}
}

struct EditOrder implements Copy {
	start u64
	index int
}

// Rust sort_by_key is stable. An original-index tie breaker preserves its
// ordering while the sorted result acquires independent Arc owners.
fn stable_sort_index_edits(mut index IndexEdits) {
	mut order := []EditOrder{}
	for i, edit in index.edits { order << EditOrder{ start: edit.range.start, index: i } }
	order.sort_with_compare(compare_edit_order)
	mut sorted := []ReplacementEdit{}
	for position in order { sorted << index.edits[position.index].clone() }
	index.edits = sorted
}

fn compare_edit_order(a &EditOrder, b &EditOrder) int {
	if a.start < b.start || (a.start == b.start && a.index < b.index) { return -1 }
	if a.start == b.start && a.index == b.index { return 0 }
	return 1
}
