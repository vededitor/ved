// SPDX-License-Identifier: GPL-3.0-or-later
module pathkey

import sync.arc

pub struct RelPath {
pub:
	value string
}

pub struct PathKey implements Owned, IClone {
pub:
	// Used by the derived PartialOrd & Ord.
	sort_prefix ?u64
	path        arc.Arc[RelPath]
}

pub fn min_path_key() PathKey { return PathKey{ path: arc.new(RelPath{}) } }

pub fn sorted(sort_prefix u64) PathKey { return with_sort_prefix(sort_prefix, arc.new(RelPath{})) }

pub fn with_sort_prefix(sort_prefix u64, path arc.Arc[RelPath]) PathKey {
	return PathKey{ sort_prefix: sort_prefix, path: path }
}

pub fn new_path_key(prefix ?u64, path string) PathKey {
	return PathKey{ sort_prefix: prefix, path: arc.new(RelPath{ value: path }) }
}

pub fn (key &PathKey) equals(other &PathKey) bool {
	return key.sort_prefix == other.sort_prefix && key.path.get().value == other.path.get().value
}

pub fn (key &PathKey) compare(other &PathKey) int {
	if prefix := key.sort_prefix {
		if other_prefix := other.sort_prefix {
			if prefix < other_prefix { return -1 }
			if prefix > other_prefix { return 1 }
		} else {
			return 1
		}
	} else if _ := other.sort_prefix {
		return -1
	}
	a := &key.path.get().value
	b := &other.path.get().value
	for i in 0 .. int_min(a.len, b.len) {
		// RelPath compares components: a separator precedes every other byte.
		x := if (*a)[i] == `/` { 0 } else { int((*a)[i]) + 1 }
		y := if (*b)[i] == `/` { 0 } else { int((*b)[i]) + 1 }
		if x < y { return -1 }
		if x > y { return 1 }
	}
	return if a.len < b.len {
		-1
	} else if a.len > b.len {
		1
	} else {
		0
	}
}

pub struct Point {
pub mut:
	row    u32
	column u32
}

fn (point Point) compare(other Point) int {
	if point.row < other.row || (point.row == other.row && point.column < other.column) {
		return -1
	}
	if point == other { return 0 }
	return 1
}

pub struct Range[T] {
pub mut:
	start T
	end   T
}

pub struct ExcerptRange[T] {
pub mut:
	context Range[T]
	primary Range[T]
}

pub enum Bias {
	left
	right
}

pub struct TextAnchor {
pub:
	buffer_id  u64
	offset     int
	generation u64
	bias       Bias
}

pub enum AnchorKind {
	excerpt
	min
	max
}

pub struct Anchor {
pub:
	kind AnchorKind
	path int
	text TextAnchor
}

pub enum ExpandExcerptDirection {
	up
	down
	up_and_down
}

pub struct Excerpt implements Owned, IClone {
pub mut:
	path_key             PathKey
	path_key_index       int
	buffer_id            u64
	range                ExcerptRange[TextAnchor]
	has_trailing_newline bool
	text_len             int
}

fn new_excerpt(path PathKey, index int, snapshot &BufferSnapshot,
	range ExcerptRange[TextAnchor], trailing bool) Excerpt {
	return Excerpt{
		path_key:             path
		path_key_index:       index
		buffer_id:            snapshot.id
		range:                range
		has_trailing_newline: trailing
		text_len:             snapshot.anchor_offset(range.context.end) - snapshot.anchor_offset(range.context.start)
	}
}

fn (excerpt &Excerpt) len() int {
	return excerpt.text_len + if excerpt.has_trailing_newline { 1 } else { 0 }
}

fn total_len(excerpts &[]Excerpt) int {
	mut size := 0
	for excerpt in excerpts { size += excerpt.len() }
	return size
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn u32_min(a u32, b u32) u32 { return if a < b { a } else { b } }

fn sat_sub(a u32, b u32) u32 { return if a < b { 0 } else { a - b } }

pub struct Edit {
pub mut:
	old Range[int]
	new Range[int]
}

fn patch_push(mut edits []Edit, edit Edit) {
	if edit.old.start != edit.old.end || edit.new.start != edit.new.end {
		patch_push_maybe_empty(mut edits, edit)
	}
}

fn patch_push_maybe_empty(mut edits []Edit, edit Edit) {
	if edits.len > 0 && edits.last().old.end >= edit.old.start {
		edits[edits.len - 1].old.end = edit.old.end
		edits[edits.len - 1].new.end = edit.new.end
	} else {
		edits << edit
	}
}

struct ExcerptBuilder implements Owned {
mut:
	items []Excerpt
	size  int
}

fn (mut builder ExcerptBuilder) push(excerpt Excerpt) {
	builder.size += excerpt.len()
	builder.items << excerpt
}

fn (mut builder ExcerptBuilder) ensure_separator() bool {
	if builder.items.len > 0 && !builder.items.last().has_trailing_newline {
		builder.items[builder.items.len - 1].has_trailing_newline = true
		builder.size++
		return true
	}
	return false
}

fn (mut builder ExcerptBuilder) remove_separator() bool {
	if builder.items.len > 0 && builder.items.last().has_trailing_newline {
		builder.items[builder.items.len - 1].has_trailing_newline = false
		builder.size--
		return true
	}
	return false
}

pub struct BufferStatus {
pub:
	is_dirty         bool
	has_deleted_file bool
	has_conflict     bool
}

pub struct BufferState implements Owned, IClone {
pub:
	path       PathKey
	path_index int
	snapshot   arc.Arc[BufferSnapshot]
	status     BufferStatus
}

pub enum EventKind {
	buffers_removed
	edited
	buffer_ranges_updated
}

pub struct Event implements Owned, IClone {
pub:
	kind           EventKind
	buffer_ids     []u64
	buffer_handles []arc.Arc[BufferSnapshot]
	path           []PathKey
	ranges         []ExcerptRange[TextAnchor]
}

pub struct EntityLifetime {}

pub struct MultiBuffer implements Owned {
	identity arc.Arc[EntityLifetime]
pub mut:
	excerpts                      []Excerpt
	path_keys                     []PathKey
	buffers                       map[u64]BufferState
	diffs                         map[u64]bool
	snapshot_diffs                map[u64]bool
	changed_buffers               map[u64]bool
	observed_buffers              map[u64]bool
	subscribed_buffers            map[u64]bool
	trailing_excerpt_update_count u64
	transaction_depth             int
	notifications                 int
	sync_count                    int
	events                        []Event
	published                     [][]Edit
	// Typed integration placeholder for the sibling diff-transform service.
	diff_transform fn ([]Edit) []Edit = identity_diff_transform
	// Entity read adapter: applications supply their current immutable snapshot.
	read_buffer fn (&arc.Arc[BufferSnapshot]) arc.Arc[BufferSnapshot] = read_snapshot
}

fn read_snapshot(buffer &arc.Arc[BufferSnapshot]) arc.Arc[BufferSnapshot] { return buffer.clone() }

fn identity_diff_transform(edits []Edit) []Edit { return edits }

pub fn new_multibuffer() MultiBuffer { return MultiBuffer{ identity: arc.new(EntityLifetime{}) } }

fn (mut model MultiBuffer) sync_mut() { model.sync_count++ }

fn (mut model MultiBuffer) forget_buffer(id u64) {
	model.buffers.delete(id)
	model.diffs.delete(id)
	model.snapshot_diffs.delete(id)
	model.observed_buffers.delete(id)
	model.subscribed_buffers.delete(id)
}

fn (mut model MultiBuffer) publish(edits []Edit) {
	if edits.len > 0 { model.published << edits } else { drop_owned(edits) }
}

pub struct PointRanges implements Owned {
pub:
	ranges []ExcerptRange[Point]
}
