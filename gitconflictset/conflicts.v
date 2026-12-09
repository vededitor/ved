// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/project/src/git_store/conflict_set.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gitconflictset

import sync.arc

pub enum Bias { before after }
pub struct Anchor implements Copy {
pub:
	position int
	bias Bias
}
pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end Anchor
}
pub struct IndexRange implements Copy {
pub:
	start int
	end int
}
pub struct ConflictSetUpdate implements Copy {
pub:
	buffer_range ?AnchorRange
	old_range IndexRange
	new_range IndexRange
}
pub struct ConflictRegion implements IClone {
pub:
	ours_branch_name string
	theirs_branch_name string
	range AnchorRange
	ours AnchorRange
	theirs AnchorRange
	base ?AnchorRange
}
pub struct ConflictSetSnapshot implements IClone {
pub:
	buffer_id u64
pub mut:
	conflicts arc.Arc[[]ConflictRegion]
}
pub struct ConflictSet {
pub mut:
	has_conflict bool
	snapshot_data ConflictSetSnapshot
}

// Anchor ordering and resolution belong to the translated text buffer. The
// interface keeps those calls explicit instead of assuming a live anchor is an
// immutable byte offset across edits.
pub interface SnapshotHost {
	text() string
	byte_len() int
	remote_id() u64
	anchor_before(position int) Anchor
	anchor_after(position int) Anchor
	compare(a Anchor, b Anchor) int
	offset(anchor Anchor) int
}
pub interface BufferEditor {
	snapshot() SnapshotHost
mut:
	edit(deletions []IndexRange)
}
pub interface ConflictEvents {
mut:
	emit(update ConflictSetUpdate)
}
pub struct MissingBufferEditor {}
pub fn (_ &MissingBufferEditor) snapshot() SnapshotHost {
	panic('language.Buffer snapshot adapter is not connected')
}
pub fn (mut _ MissingBufferEditor) edit(_ []IndexRange) {
	panic('language.Buffer edit adapter is not connected')
}

pub fn new(buffer_id u64, has_conflict bool) ConflictSet {
	return ConflictSet{
		has_conflict: has_conflict
		snapshot_data: ConflictSetSnapshot{buffer_id: buffer_id, conflicts: arc.new([]ConflictRegion{})}
	}
}

// This borrowed slice stays tied to the snapshot's Arc owner.
pub fn (snapshot &'a ConflictSetSnapshot) conflicts_in_range['a](range AnchorRange, buffer &SnapshotHost) &'a []ConflictRegion {
	regions := snapshot.conflicts.get()
	mut low := 0
	mut high := regions.len
	for low < high {
		mid := low + (high - low) / 2
		// Equal ends compare Greater: a conflict touching the start is included.
		if buffer.compare((*regions)[mid].range.end, range.start) < 0 { low = mid + 1 } else { high = mid }
	}
	start := low
	high = regions.len
	for low < high {
		mid := low + (high - low) / 2
		// Equal starts compare Less: a conflict touching the end is included.
		if buffer.compare((*regions)[mid].range.start, range.end) <= 0 { low = mid + 1 } else { high = mid }
	}
	return &(*regions)[start..low]
}

pub fn (snapshot &ConflictSetSnapshot) compare(other &ConflictSetSnapshot, buffer &SnapshotHost) ConflictSetUpdate {
	old := snapshot.conflicts.get()
	new_regions := other.conflicts.get()
	mut prefix := 0
	for prefix < old.len && prefix < new_regions.len && (*old)[prefix] == (*new_regions)[prefix] { prefix++ }
	mut suffix := 0
	for suffix < old.len - prefix && suffix < new_regions.len - prefix
		&& (*old)[old.len - 1 - suffix] == (*new_regions)[new_regions.len - 1 - suffix] { suffix++ }
	old_end := old.len - suffix
	new_end := new_regions.len - suffix
	mut changed := ?AnchorRange(none)
	if prefix < old_end || prefix < new_end {
		mut start := if prefix < old_end { (*old)[prefix].range.start } else { (*new_regions)[prefix].range.start }
		mut end := if prefix < old_end { (*old)[old_end - 1].range.end } else { (*new_regions)[new_end - 1].range.end }
		if prefix < new_end {
			if buffer.compare((*new_regions)[prefix].range.start, start) < 0 { start = (*new_regions)[prefix].range.start }
			if buffer.compare((*new_regions)[new_end - 1].range.end, end) > 0 { end = (*new_regions)[new_end - 1].range.end }
		}
		changed = AnchorRange{start: start, end: end}
	}
	return ConflictSetUpdate{buffer_range: changed, old_range: IndexRange{prefix, old_end}, new_range: IndexRange{prefix, new_end}}
}

// A nonempty side excludes boundary insertions. An empty side must stay ordered
// and grow around inserted text, so it uses the opposite anchor biases.
pub fn side_range(buffer &SnapshotHost, start int, end int) AnchorRange {
	if start == end { return AnchorRange{buffer.anchor_before(start), buffer.anchor_after(end)} }
	return AnchorRange{buffer.anchor_after(start), buffer.anchor_before(end)}
}

pub fn (region &ConflictRegion) resolve(ranges &[]AnchorRange, mut buffer BufferEditor) {
	snapshot := buffer.snapshot()
	mut deletions := []IndexRange{}
	outer_start := snapshot.offset(region.range.start)
	outer_end := snapshot.offset(region.range.end)
	mut position := outer_start
	for kept in *ranges {
		start := snapshot.offset(kept.start)
		end := snapshot.offset(kept.end)
		if start > position { deletions << IndexRange{position, start} }
		position = end
	}
	if outer_end > position { deletions << IndexRange{position, outer_end} }
	buffer.edit(deletions)
}

pub fn (mut set ConflictSet) set_has_conflict(has_conflict bool, mut events ConflictEvents) bool {
	if has_conflict == set.has_conflict { return false }
	set.has_conflict = has_conflict
	if !has_conflict {
		events.emit(ConflictSetUpdate{old_range: IndexRange{0, set.snapshot_data.conflicts.get().len}})
		set.snapshot_data.conflicts = arc.new([]ConflictRegion{})
	}
	return true
}

pub fn (set &ConflictSet) snapshot() ConflictSetSnapshot { return set.snapshot_data.clone() }

pub fn (mut set ConflictSet) set_snapshot(snapshot ConflictSetSnapshot, update ConflictSetUpdate, mut events ConflictEvents) {
	set.snapshot_data = snapshot
	events.emit(update)
}

pub fn parse(buffer &SnapshotHost) ConflictSetSnapshot {
	mut conflicts := []ConflictRegion{}
	text := buffer.text()
	buffer_len := buffer.byte_len()
	mut line_pos := 0
	mut conflict_start := -1
	mut ours_start := -1
	mut ours_end := -1
	mut ours_branch := ?string(none)
	mut base_start := -1
	mut base_end := -1
	mut theirs_start := -1
	mut theirs_branch := ?string(none)
	// The rope line iterator splits on LF and retains CR bytes in each line.
	for raw_line in text.split('\n') {
		if line_pos >= buffer_len { break }
		line := raw_line.clone()
		line_end := line_pos + line.len
		if line.starts_with('<<<<<<< ') {
			// A new marker abandons the previous conflict and starts another.
			// The assignments intentionally match the source's parser state.
			conflict_start = line_pos
			ours_start = line_end + 1
			branch := line[8..].trim_space()
			if branch.len > 0 { ours_branch = branch.clone() }
		} else if line.starts_with('||||||| ') && conflict_start >= 0 && ours_start >= 0 {
			ours_end = line_pos
			base_start = line_end + 1
		} else if line.starts_with('=======') && conflict_start >= 0 && ours_start >= 0 {
			// Set ours_end only once; a subsequent separator closes the base.
			if ours_end < 0 { ours_end = line_pos } else if base_start >= 0 { base_end = line_pos }
			theirs_start = line_end + 1
		} else if line.starts_with('>>>>>>> ') && conflict_start >= 0 && ours_start >= 0 && ours_end >= 0 && theirs_start >= 0 {
			branch := line[8..].trim_space()
			if branch.len > 0 { theirs_branch = branch.clone() }
			conflict_end := if line_end + 1 < buffer_len { line_end + 1 } else { buffer_len }
			mut base := ?AnchorRange(none)
			if base_start >= 0 && base_end >= 0 { base = side_range(buffer, base_start, base_end) }
			ours_name := if name := ours_branch { name.clone() } else { 'HEAD'.to_owned() }
			theirs_name := if name := theirs_branch { name.clone() } else { 'Origin'.to_owned() }
			conflicts << ConflictRegion{
				ours_branch_name: ours_name
				theirs_branch_name: theirs_name
				range: AnchorRange{buffer.anchor_after(conflict_start), buffer.anchor_before(conflict_end)}
				ours: side_range(buffer, ours_start, ours_end)
				theirs: side_range(buffer, theirs_start, line_pos)
				base: base
			}
			ours_branch = none
			theirs_branch = none
			conflict_start = -1; ours_start = -1; ours_end = -1
			base_start = -1; base_end = -1; theirs_start = -1
		}
		line_pos = line_end + 1
	}
	return ConflictSetSnapshot{buffer_id: buffer.remote_id(), conflicts: arc.new(conflicts)}
}
