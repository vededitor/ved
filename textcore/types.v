// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

import sync.arc

pub const max_insertion_len = u64(0xffffffff)
pub const local_replica = u16(0)
pub const local_branch_replica = u16(3)

pub enum Bias { left right }
pub enum LineEnding { unix windows }

pub struct BufferId implements Copy {
	value u64
}

pub fn buffer_id(id u64) !BufferId {
	if id == 0 { return error('Buffer id cannot be 0.') }
	return BufferId{value: id}
}
pub fn (id BufferId) str() string { return id.value.str() }
pub fn (mut id BufferId) next() BufferId {
	old := BufferId{value: id.value}
	id = BufferId{value: if old.value == ~u64(0) { old.value } else { old.value + 1 }}
	return old
}
pub fn (id BufferId) to_proto() u64 { return id.value }

pub struct Lamport implements Copy {
pub mut:
	value u32
	replica_id u16
}
pub fn lamport(replica u16) Lamport { return Lamport{value: 1, replica_id: replica} }
pub fn (a Lamport) compare(b Lamport) int {
	if a.value != b.value { return if a.value < b.value { -1 } else { 1 } }
	return if a.replica_id < b.replica_id { -1 } else if a.replica_id > b.replica_id { 1 } else { 0 }
}
pub fn (a Lamport) key() u64 { return (u64(a.value) << 32) | u64(a.replica_id) }
pub fn (mut a Lamport) tick() Lamport {
	old := Lamport{value: a.value, replica_id: a.replica_id}
	a.value++
	return old
}
pub fn (mut a Lamport) observe(b Lamport) { a.value = max(a.value, b.value) + 1 }

// Minimal clock adapter: vector semantics are identical to clock::Global.
pub struct Global implements Owned, IClone {
pub mut:
	values []u32
}
pub fn (g &Global) clone() Global { return Global{values: g.values.clone()} }
pub fn (g &Global) get(replica u16) u32 {
	return if int(replica) < g.values.len { g.values[int(replica)] } else { 0 }
}
pub fn (mut g Global) observe(t Lamport) {
	if t.value == 0 { return }
	for g.values.len <= int(t.replica_id) { g.values << u32(0) }
	g.values[int(t.replica_id)] = max(g.values[int(t.replica_id)], t.value)
}
pub fn (mut g Global) join(other &Global) {
	for g.values.len < other.values.len { g.values << u32(0) }
	for i, value in other.values { g.values[i] = max(g.values[i], value) }
}
pub fn (mut g Global) meet(other &Global) {
	for g.values.len < other.values.len { g.values << u32(0) }
	mut new_len := 0
	for i, value in other.values {
		if g.values[i] == 0 { g.values[i] = value }
		else if value != 0 { g.values[i] = min(g.values[i], value) }
		if g.values[i] != 0 { new_len = i + 1 }
	}
	if other.values.len == g.values.len {
		for g.values.len > new_len { g.values.delete(g.values.len - 1) }
	}
}
pub fn (g &Global) observed(t Lamport) bool { return g.get(t.replica_id) >= t.value }
pub fn (g &Global) observed_all(other &Global) bool {
	if g.values.len < other.values.len { return false }
	for i, value in other.values { if g.get(u16(i)) < value { return false } }
	return true
}
pub fn (g &Global) observed_any(other &Global) bool {
	for i, value in other.values { if value > 0 && g.get(u16(i)) >= value { return true } }
	return false
}
pub fn (g &Global) changed_since(other &Global) bool {
	if g.values.len > other.values.len { return true }
	for i, value in g.values { if value > other.get(u16(i)) { return true } }
	return false
}
pub fn (g &Global) equal(other &Global) bool { return g.observed_all(other) && other.observed_all(g) }

pub struct Range implements Copy {
pub mut:
	start int
	end int
}
pub fn (r Range) len() int { return r.end - r.start }
pub fn (r Range) is_empty() bool { return r.start == r.end }

pub struct Point implements Copy {
pub mut:
	row u32
	column u32
}
pub struct PointUtf16 implements Copy {
pub mut:
	row u32
	column u32
}
pub struct OffsetUtf16 implements Copy {
pub:
	value int
}
pub struct FullOffset implements Copy {
pub mut:
	value int
}
pub fn (mut o FullOffset) add_assign(value int) { o.value += value }
pub fn (o FullOffset) add(value int) FullOffset { return FullOffset{value: o.value + value} }
pub fn (o FullOffset) sub(other FullOffset) int { return o.value - other.value }

pub struct Edit implements Copy {
pub mut:
	old Range
	new Range
}
pub fn (e Edit) is_empty() bool { return e.old.is_empty() && e.new.is_empty() }
pub fn (e Edit) old_len() int { return e.old.len() }
pub fn (e Edit) new_len() int { return e.new.len() }
pub struct TextSummary implements Copy {
pub mut:
	bytes int
	utf16 int
	point Point
	point_utf16 PointUtf16
}
pub fn (mut a TextSummary) add(b TextSummary) {
	a.bytes += b.bytes
	a.utf16 += b.utf16
	a.point.column = if b.point.row > 0 { b.point.column } else { a.point.column + b.point.column }
	a.point.row += b.point.row
	a.point_utf16.column = if b.point_utf16.row > 0 { b.point_utf16.column } else { a.point_utf16.column + b.point_utf16.column }
	a.point_utf16.row += b.point_utf16.row
}
pub struct SummaryRange implements Copy {
pub:
	start TextSummary
	end TextSummary
}
pub struct SummaryEdit implements Copy {
pub:
	old SummaryRange
	new SummaryRange
}
pub fn (e &SummaryEdit) flatten_bytes() Edit {
	return Edit{old: Range{e.old.start.bytes, e.old.end.bytes}, new: Range{e.new.start.bytes, e.new.end.bytes}}
}
pub fn (e &SummaryEdit) flatten_utf16() Edit {
	return Edit{old: Range{e.old.start.utf16, e.old.end.utf16}, new: Range{e.new.start.utf16, e.new.end.utf16}}
}

pub struct TextChunk implements Owned {
pub:
	text string
}
// Arc<str> retains the same allocation across clones; it is not a deep string copy.
pub struct SharedText implements Owned, IClone {
	data arc.Arc[TextChunk] @[required]
}
pub fn shared_text(text string) SharedText { return SharedText{data: arc.new(TextChunk{text: text})} }
pub fn (s &SharedText) clone() SharedText { return SharedText{data: s.data.clone()} }
pub fn (s &SharedText) as_str() &string { return &s.data.get().text }
pub fn (s &SharedText) len() int { return s.data.get().text.len }
pub fn (s &SharedText) text() string { return s.data.get().text.clone() }
pub fn (s &SharedText) strong_count() int { return int(s.data.strong_count()) }
pub fn (s &SharedText) shares(other &SharedText) bool { return arc.ptr_eq(&s.data, &other.data) }

pub struct Rope implements Owned, IClone {
	data SharedText @[required]
}
pub fn rope(text string) Rope { return Rope{data: shared_text(text)} }
pub fn (r &Rope) clone() Rope { return Rope{data: r.data.clone()} }
pub fn (r &Rope) as_str() &string { return r.data.as_str() }
pub fn (r &Rope) text() string { return r.data.text() }
pub fn (r &Rope) len() int { return r.data.len() }
pub fn (r &Rope) is_empty() bool { return r.len() == 0 }

// Locator is the missing sibling's dense order key, with the same 48-bit bias.
pub struct Locator implements Owned, IClone {
pub:
	digits []u64
}
pub fn locator_min() Locator { return Locator{digits: [u64(0)]} }
pub fn locator_max() Locator { return Locator{digits: [~u64(0)]} }
pub fn (a &Locator) clone() Locator { return Locator{digits: a.digits.clone()} }
pub fn (a &Locator) compare(b &Locator) int {
	for i in 0 .. min(a.digits.len, b.digits.len) {
		if a.digits[i] != b.digits[i] { return if a.digits[i] < b.digits[i] { -1 } else { 1 } }
	}
	return if a.digits.len < b.digits.len { -1 } else if a.digits.len > b.digits.len { 1 } else { 0 }
}
pub fn locator_between(a &Locator, b &Locator) Locator {
	mut digits := []u64{}
	mut i := 0
	for {
		left := if i < a.digits.len { a.digits[i] } else { u64(0) }
		right := if i < b.digits.len { b.digits[i] } else { ~u64(0) }
		delta := if right >= left { right - left } else { u64(0) }
		mid := left + (delta >> 48)
		digits << mid
		if mid > left { break }
		i++
	}
	return Locator{digits: digits}
}

pub struct Anchor implements Copy {
pub:
	timestamp Lamport
	offset u32
	bias Bias
	buffer_id BufferId
}
pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end Anchor
}
pub fn anchor_min(id BufferId) Anchor { return Anchor{buffer_id: id, bias: .left} }
pub fn anchor_max(id BufferId) Anchor {
	return Anchor{timestamp: Lamport{value: ~u32(0), replica_id: ~u16(0)}, offset: ~u32(0), bias: .right, buffer_id: id}
}
pub fn (a Anchor) is_min() bool { return a.timestamp == Lamport{} && a.offset == 0 && a.bias == .left }
pub fn (a Anchor) is_max() bool { return a.timestamp.value == ~u32(0) && a.timestamp.replica_id == ~u16(0) && a.offset == ~u32(0) && a.bias == .right }

pub struct Fragment implements Owned, IClone {
pub mut:
	id Locator
	timestamp Lamport
	insertion_offset u32
	len u32
	visible bool
	deletions []Lamport
	max_undos Global
	text SharedText @[required]
	text_start int
}
pub fn (f &Fragment) clone() Fragment {
	return Fragment{id: f.id.clone(), timestamp: f.timestamp, insertion_offset: f.insertion_offset,
		len: f.len, visible: f.visible, deletions: f.deletions.clone(), max_undos: f.max_undos.clone(),
		text: f.text.clone(), text_start: f.text_start}
}
pub fn (f &Fragment) substring(start int, end int) Fragment {
	assert start >= 0 && start <= end && end <= int(f.len)
	mut result := f.clone()
	result.insertion_offset += u32(start)
	result.text_start += start
	result.len = u32(end - start)
	return result
}
pub fn (f &Fragment) content() string {
	text := f.text.as_str()
	return text[f.text_start .. f.text_start + int(f.len)]
}

pub struct FragmentTree implements Owned {
pub:
	items []Fragment
}
pub struct InsertionSlice implements Copy {
pub:
	edit_id Lamport
	insertion_id Lamport
	range Range
}
pub fn (a InsertionSlice) compare(b InsertionSlice) int {
	if a.edit_id != b.edit_id { return a.edit_id.compare(b.edit_id) }
	if a.insertion_id != b.insertion_id { return a.insertion_id.compare(b.insertion_id) }
	if a.range.start != b.range.start { return if a.range.start < b.range.start { -1 } else { 1 } }
	return if a.range.end < b.range.end { -1 } else if a.range.end > b.range.end { 1 } else { 0 }
}
pub fn insertion_slice(edit Lamport, f &Fragment) InsertionSlice {
	return InsertionSlice{edit_id: edit, insertion_id: f.timestamp, range: Range{int(f.insertion_offset), int(f.insertion_offset) + int(f.len)}}
}
pub struct InsertionFragmentKey implements Copy {
pub mut:
	timestamp Lamport
	split_offset u32
}
pub struct InsertionFragment implements Owned, IClone {
pub:
	timestamp Lamport
	split_offset u32
	fragment_id Locator
}
pub fn insertion_fragment(f &Fragment) InsertionFragment {
	return InsertionFragment{timestamp: f.timestamp, split_offset: f.insertion_offset, fragment_id: f.id.clone()}
}
pub fn (f &InsertionFragment) clone() InsertionFragment { return InsertionFragment{timestamp:f.timestamp, split_offset:f.split_offset, fragment_id:f.fragment_id.clone()} }
pub fn (f &InsertionFragment) summary() InsertionFragmentKey { return InsertionFragmentKey{f.timestamp,f.split_offset} }
pub fn (f &InsertionFragment) key() InsertionFragmentKey { return f.summary() }
pub fn (mut k InsertionFragmentKey) add_summary(other InsertionFragmentKey) { k = other }

pub struct UndoCount implements Copy {
pub:
	edit_id Lamport
	count u32
}
pub struct UndoRecord implements Copy {
pub:
	edit_id Lamport
	undo_id Lamport
	count u32
}
pub struct EditOperation implements Owned, IClone {
pub:
	timestamp Lamport
	version Global
	ranges []Range
	new_text []SharedText
}
pub fn (e &EditOperation) clone() EditOperation {
	mut texts := []SharedText{}
	for t in e.new_text { texts << t.clone() }
	return EditOperation{timestamp: e.timestamp, version:e.version.clone(), ranges:e.ranges.clone(), new_text:texts}
}
pub struct UndoOperation implements Owned, IClone {
pub:
	timestamp Lamport
	version Global
	counts []UndoCount
}
pub fn (u &UndoOperation) clone() UndoOperation { return UndoOperation{timestamp:u.timestamp,version:u.version.clone(),counts:u.counts.clone()} }
pub enum OperationKind { edit undo }
pub struct Operation implements Owned, IClone {
pub:
	kind OperationKind
	edit EditOperation
	undo UndoOperation
}
pub fn (op &Operation) clone() Operation { return Operation{kind:op.kind,edit:op.edit.clone(),undo:op.undo.clone()} }
pub fn (op &Operation) timestamp() Lamport { return if op.kind == .edit { op.edit.timestamp } else { op.undo.timestamp } }
pub fn (op &Operation) replica_id() u16 { return op.timestamp().replica_id }
pub fn (op &Operation) lamport_timestamp() Lamport { return op.timestamp() }
pub fn (op &Operation) is_edit() bool { return op.kind == .edit }
pub fn (op &Operation) as_edit() ?&EditOperation {
	if op.kind != .edit { return none }
	return &op.edit
}
pub fn (op &Operation) version() &Global { return if op.kind == .edit { &op.edit.version } else { &op.undo.version } }

pub struct InputEdit implements Owned {
pub:
	range Range
	text SharedText @[required]
}
pub fn input_edit(start int, end int, text string) InputEdit {
	return InputEdit{range:Range{start,end},text:shared_text(text)}
}

pub struct BufferSnapshot implements Owned, IClone {
pub:
	remote BufferId
	replica u16
pub mut:
	line_ending LineEnding
	version Global
	tree arc.Arc[FragmentTree] @[required]
	visible Rope @[required]
	deleted Rope @[required]
	undo_map []UndoRecord
	insertion_slices []InsertionSlice
}
pub fn (s &BufferSnapshot) clone() BufferSnapshot {
	return BufferSnapshot{remote:s.remote,replica:s.replica,line_ending:s.line_ending,version:s.version.clone(),
		tree:s.tree.clone(),visible:s.visible.clone(),deleted:s.deleted.clone(),undo_map:s.undo_map.clone(),
		insertion_slices:s.insertion_slices.clone()}
}
pub struct EditedBufferSnapshot implements Owned {
pub:
	base_version Global
	snapshot BufferSnapshot @[required]
	did_edit bool
}
