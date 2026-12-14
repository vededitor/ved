// SPDX-License-Identifier: GPL-3.0-or-later
module editorgitblame

import sync.arc

pub struct GitBlameEntry implements IClone {
pub:
	rows  u32
	blame ?BlameEntry
}

pub struct GitBlameEntrySummary implements Copy {
pub mut:
	rows u32
}

pub fn (entry &GitBlameEntry) summary() GitBlameEntrySummary {
	return GitBlameEntrySummary{ rows: entry.rows }
}

pub fn zero_summary() GitBlameEntrySummary { return GitBlameEntrySummary{} }

pub fn (mut summary GitBlameEntrySummary) add_summary(other &GitBlameEntrySummary) {
	summary.rows += other.rows
}

pub fn zero_dimension() u32 { return 0 }

pub fn add_dimension(value u32, summary &GitBlameEntrySummary) u32 { return value + summary.rows }

// Sequential span storage provides the imported SumTree's row-prefix semantics.
pub fn build_blame_entry_sum_tree(entries []BlameEntry, max_row u32) []GitBlameEntry {
	mut result := []GitBlameEntry{}
	mut current_row := u32(0)
	for index in 0 .. entries.len {
		entry := &entries[index]
		if entry.range.start > current_row {
			push_entry(mut result, GitBlameEntry{ rows: entry.range.start - current_row })
		}
		push_entry(mut result, GitBlameEntry{ rows: entry.range.end - entry.range.start, blame: entry.clone() })
		current_row = entry.range.end
	}
	if max_row >= current_row {
		push_entry(mut result, GitBlameEntry{ rows: (max_row + 1) - current_row })
	}
	return result
}

pub struct CommitDetails {
pub:
	messages map[string]ParsedCommitMessage
	tags     map[string][]string
}

pub fn parse_commit_details(messages map[string]string, tag_names map[string][]string, remote_url &RemoteUrl, registry arc.Arc[NativeEntity], mut host Host) CommitDetails {
	mut details := map[string]ParsedCommitMessage{}
	for oid, message in messages {
		details[oid.clone()] = host.parse_commit_message(oid.clone(), message.clone(), remote_url.copy(), registry.clone())
	}
	mut tags := map[string][]string{}
	for oid, names in tag_names { tags[oid.clone()] = names.clone() }
	return CommitDetails{ messages: details, tags: tags }
}

fn clone_blame(entry &GitBlameEntry) ?BlameEntry {
	if blame := entry.blame { return blame.clone() }
	return none
}

pub fn entry_at(entries &[]GitBlameEntry, row u32) ?BlameEntry {
	mut offset := u32(0)
	for index in 0 .. entries.len {
		entry := &(*entries)[index]
		if row < offset + entry.rows { return clone_blame(entry) }
		offset += entry.rows
	}
	return none
}

fn row_edits(old &BufferSnapshot, current &BufferSnapshot, edits &[]Edit) []RowEdit {
	mut rows := []RowEdit{}
	for index in 0 .. edits.len {
		edit := (*edits)[index]
		old_start := old.offset_to_point(edit.old.start)
		old_end := old.offset_to_point(edit.old.end)
		new_start := current.offset_to_point(edit.new.start)
		new_end := current.offset_to_point(edit.new.end)
		if old_start.column == old.line_len(old_start.row) && ((edit.new.start < u64(current.text.len) && current.text[int(edit.new.start)] == `\n`) || old.line_len(old_end.row) == 0) {
			rows << RowEdit{ old: RowRange{ start: old_start.row + 1, end: old_end.row + 1 }, new: RowRange{ start: new_start.row + 1, end: new_end.row + 1 } }
		} else if old_start.column == 0 && old_end.column == 0 && new_end.column == 0 {
			rows << RowEdit{ old: RowRange{ start: old_start.row, end: old_end.row }, new: RowRange{ start: new_start.row, end: new_end.row } }
		} else {
			rows << RowEdit{ old: RowRange{ start: old_start.row, end: old_end.row + 1 }, new: RowRange{ start: new_start.row, end: new_end.row + 1 } }
		}
	}
	return rows
}

pub fn sync_entries(entries &[]GitBlameEntry, old &BufferSnapshot, current &BufferSnapshot, edits &[]Edit) []GitBlameEntry {
	changes := row_edits(old, current, edits)
	mut result := []GitBlameEntry{}
	mut old_cursor := u32(0)
	mut new_cursor := u32(0)
	mut index := 0
	for index < changes.len {
		mut edit := changes[index]
		index++
		for index < changes.len && edit.old.end >= changes[index].old.start {
			edit.old = RowRange{ start: edit.old.start, end: changes[index].old.end }
			edit.new = RowRange{ start: edit.new.start, end: changes[index].new.end }
			index++
		}
		if old_cursor < edit.old.start {
			append_span_range(entries, old_cursor, edit.old.start, mut result)
			new_cursor += edit.old.start - old_cursor
			old_cursor = edit.old.start
		}
		if edit.new.start > new_cursor {
			push_entry(mut result, GitBlameEntry{ rows: edit.new.start - new_cursor, blame: entry_at(entries, edit.old.start) })
			new_cursor = edit.new.start
		}
		old_cursor = edit.old.end
		if edit.new.end > edit.new.start {
			push_entry(mut result, GitBlameEntry{ rows: edit.new.end - edit.new.start })
			new_cursor += edit.new.end - edit.new.start
		}
	}
	mut total := u32(0)
	for entry in entries { total += entry.rows }
	if old_cursor < total { append_span_range(entries, old_cursor, total, mut result) }
	return result
}

fn (entry &GitBlameEntry) author_length() int {
	if blame := entry.blame {
		if author := blame.author { return author.len }
	}
	return 0
}

fn push_entry(mut entries []GitBlameEntry, entry GitBlameEntry) { entries << entry }

fn append_span_range(entries &[]GitBlameEntry, start u32, end u32, mut result []GitBlameEntry) {
	mut offset := u32(0)
	for index in 0 .. entries.len {
		entry := &(*entries)[index]
		span_end := offset + entry.rows
		from := if start > offset { start } else { offset }
		to := if end < span_end { end } else { span_end }
		if to > from {
			push_entry(mut result, GitBlameEntry{ rows: to - from, blame: clone_blame(entry) })
		}
		offset = span_end
		if offset >= end { break }
	}
}
