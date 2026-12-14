// SPDX-License-Identifier: GPL-3.0-or-later
// Rust source: crates/text/src/text.rs, 1ee5d079e0c70319134f3579db345be210b808bb.
module textbuffer

import modules.runtime.clock
import sync.arc

pub const max_insertion_len = u64(0xffffffff)

pub struct BufferId {
pub mut:
	value u64
}

// text.rs adapted L87-L87
// Returns Err if `id` is outside of BufferId domain.
// end text.rs adapted
pub fn BufferId.new(value u64) !BufferId {
	if value == 0 { return error('Buffer id cannot be 0.') }
	return BufferId{value}
}

pub fn BufferId.from_nonzero(value u64) !BufferId { return BufferId.new(value) }

pub fn (id BufferId) str() string { return id.value.str() }

pub fn (id BufferId) to_proto() u64 { return id.value }

pub fn (id BufferId) to_u64() u64 { return id.value }

// text.rs adapted L93-L94
// Increments this buffer id, returning the old value.
// So that's a post-increment operator in disguise.
// end text.rs adapted
pub fn (mut id BufferId) next() BufferId {
	old := id
	if id.value < ~u64(0) { id.value++ }
	return old
}

pub enum Bias {
	left
	right
}

pub enum LineEnding {
	unix
	windows
}

pub struct Point {
pub mut:
	row    u32
	column u32
}

pub struct PointUtf16 {
pub mut:
	row    u32
	column u32
}

pub struct OffsetUtf16 {
pub:
	value int
}

pub struct UnclippedPointUtf16 {
pub:
	value PointUtf16
}

pub struct ByteOffset {
pub:
	value int
}

pub struct Range[T] {
pub mut:
	start T
	end   T
}

pub struct Edit[T] {
pub mut:
	old Range[T]
	new Range[T]
}

pub fn (e &Edit[T]) is_empty[T]() bool {
	return e.old.start == e.old.end && e.new.start == e.new.end
}

pub fn (e &Edit[T]) old_len[T]() T { return e.old.end - e.old.start }

pub fn (e &Edit[T]) new_len[T]() T { return e.new.end - e.new.start }

pub struct DimensionPair[A, B] {
pub:
	first  A
	second B
}

pub fn flatten_edit[A, B](e Edit[DimensionPair[A, B]]) (Edit[A], Edit[B]) {
	return Edit[A]{ old: Range[A]{e.old.start.first, e.old.end.first}, new: Range[A]{e.new.start.first, e.new.end.first} }, Edit[B]{ old: Range[B]{e.old.start.second, e.old.end.second}, new: Range[B]{e.new.start.second, e.new.end.second} }
}

pub struct Lamport {
pub mut:
	value      u32
	replica_id u16
}

// Preserve the buffer's public scalar fields at the clock boundary.
fn (a Lamport) timestamp() clock.Lamport {
	return clock.Lamport{clock.Seq(a.value), clock.ReplicaId(a.replica_id)}
}

pub fn Lamport.new(replica_id u16) Lamport {
	t := clock.new_lamport(clock.ReplicaId(replica_id))
	return Lamport{u32(t.value), replica_id}
}

pub fn (a Lamport) cmp(b Lamport) int {
	return a.timestamp().cmp(b.timestamp())
}

pub fn (mut a Lamport) tick() Lamport {
	mut t := a.timestamp()
	old := t.tick()
	a.value = u32(t.value)
	return Lamport{u32(old.value), old.replica_id.as_u16()}
}

pub fn (mut a Lamport) observe(b Lamport) {
	mut t := a.timestamp()
	t.observe(b.timestamp())
	a.value = u32(t.value)
}

pub fn (a Lamport) key() string { return '${a.value}:${a.replica_id}' }

// The version vector, rope, locator and sum-tree are dependency adapters. The
// storage below implements their contracts with ordered arrays and UTF-8 text.
@[heap]
pub struct Global implements IClone {
pub mut:
	values map[u16]u32
}

pub fn (v &Global) get(replica_id u16) u32 { return v.values[replica_id] }

pub fn (mut v Global) observe(t Lamport) {
	if t.value > v.get(t.replica_id) { v.values[t.replica_id] = t.value }
}

pub fn (v &Global) observed(t Lamport) bool { return v.get(t.replica_id) >= t.value }

pub fn (v &Global) observed_all(other &Global) bool {
	for replica, value in other.values { if v.get(replica) < value { return false } }
	return true
}

pub fn (v &Global) observed_any(other &Global) bool {
	for replica, value in other.values { if value != 0 && v.get(replica) >= value { return true } }
	return false
}

pub fn (v &Global) changed_since(other &Global) bool { return !other.observed_all(v) }

pub fn (mut v Global) join(other &Global) {
	for replica, value in other.values { v.observe(Lamport{value, replica}) }
}

pub fn (mut v Global) meet(other &Global) {
	for replica, value in other.values {
		left := v.get(replica)
		if left == 0 {
			v.values[replica] = value
		} else if value != 0 {
			v.values[replica] = min(left, value)
		}
	}
}

pub fn (v &Global) timestamps() []Lamport {
	mut result := []Lamport{}
	for replica, value in v.values { result << Lamport{value, replica} }
	result.sort(a.replica_id < b.replica_id)
	return result
}

pub struct SharedText implements IClone {
	storage arc.Arc[string]
}

pub fn shared_text(text string) SharedText { return SharedText{arc.new(text)} }

pub fn (text &SharedText) text() string { return text.storage.get().clone() }

pub fn (text &SharedText) str() string { return text.storage.get().clone() }

pub fn (text &SharedText) len() int { return text.storage.get().len }

pub fn (text &SharedText) strong_count() u64 { return text.storage.strong_count() }

pub fn (text &SharedText) downgrade() arc.Weak[string] { return text.storage.downgrade() }

pub struct Locator implements IClone {
pub:
	digits []u64
}

pub fn locator_min() Locator { return Locator{[u64(0)]} }

pub fn locator_max() Locator { return Locator{[~u64(0)]} }

pub fn (a &Locator) cmp(b &Locator) int {
	for i in 0 .. min(a.digits.len, b.digits.len) {
		if a.digits[i] < b.digits[i] { return -1 }
		if a.digits[i] > b.digits[i] { return 1 }
	}
	return compare(a.digits.len, b.digits.len)
}

pub fn locator_between(a &Locator, b &Locator) Locator {
	mut digits := []u64{}
	mut index := 0
	for {
		left := if index < a.digits.len { a.digits[index] } else { u64(0) }
		right := if index < b.digits.len { b.digits[index] } else { ~u64(0) }
		mid := left + ((if right > left { right - left } else { u64(0) }) >> 48)
		digits << mid
		if mid > left { break }
		index++
	}
	return Locator{digits}
}

pub struct Anchor {
pub:
	timestamp Lamport
	offset    u32
	bias      Bias
	buffer_id BufferId
	sentinel  int
}

pub fn Anchor.new(timestamp Lamport, offset u32, bias Bias, buffer_id BufferId) Anchor {
	return Anchor{timestamp, offset, bias, buffer_id, 0}
}

pub fn anchor_min(id BufferId) Anchor { return Anchor{ buffer_id: id, sentinel: -1, bias: .left } }

pub fn anchor_max(id BufferId) Anchor {
	return Anchor{ buffer_id: id, sentinel: 1, bias: .right, offset: ~u32(0), timestamp: Lamport{~u32(0), ~u16(0)} }
}

pub fn (a Anchor) is_min() bool { return a.sentinel == -1 }

pub fn (a Anchor) is_max() bool { return a.sentinel == 1 }

pub struct TextSummary {
pub mut:
	bytes           int
	utf16_units     int
	lines           u32
	last_line_bytes u32
	last_line_utf16 u32
}

pub struct Fragment implements IClone {
pub mut:
	id               Locator
	timestamp        Lamport
	insertion_offset u32
	len              u32
	visible          bool
	deletions        []Lamport
	max_undos        Global
	text             string
}

pub struct FragmentTextSummary {
pub mut:
	visible int
	deleted int
}

pub fn FragmentTextSummary.zero() FragmentTextSummary { return FragmentTextSummary{} }

pub fn (mut s FragmentTextSummary) add_summary(other &FragmentSummary) {
	s.visible += other.text.visible
	s.deleted += other.text.deleted
}

pub struct FragmentSummary implements IClone {
pub mut:
	text                  FragmentTextSummary
	max_id                Locator
	max_version           Global
	min_insertion_version Global
	max_insertion_version Global
}

pub fn FragmentSummary.zero() FragmentSummary { return FragmentSummary.default_value() }

pub fn FragmentSummary.default_value() FragmentSummary {
	return FragmentSummary{ max_id: locator_min() }
}

pub fn (mut s FragmentSummary) add_summary(other &FragmentSummary) {
	s.max_id = other.max_id.clone()
	s.text.visible += other.text.visible
	s.text.deleted += other.text.deleted
	s.max_version.join(&other.max_version)
	s.min_insertion_version.meet(&other.min_insertion_version)
	s.max_insertion_version.join(&other.max_insertion_version)
}

pub fn (f &Fragment) summary() FragmentSummary {
	mut version := Global{}
	version.observe(f.timestamp)
	for deletion in f.deletions { version.observe(deletion) }
	version.join(&f.max_undos)
	mut insertion := Global{}
	insertion.observe(f.timestamp)
	return FragmentSummary{
		text:                  FragmentTextSummary{
			visible: if f.visible {
				int(f.len)
			} else {
				0
			}
			deleted: if f.visible { 0 } else { int(f.len) }
		}
		max_id:                f.id.clone()
		max_version:           version
		min_insertion_version: insertion.clone()
		max_insertion_version: insertion
	}
}

pub struct InsertionFragment implements IClone {
pub:
	timestamp    Lamport
	split_offset u32
	fragment_id  Locator
}

pub struct InsertionFragmentKey {
pub mut:
	timestamp    Lamport
	split_offset u32
}

pub fn InsertionFragment.new(f &Fragment) InsertionFragment {
	return InsertionFragment{f.timestamp, f.insertion_offset, f.id.clone()}
}

pub fn InsertionFragment.insert_new(f &Fragment) InsertionFragment {
	return InsertionFragment.new(f)
}

pub fn (f &InsertionFragment) summary() InsertionFragmentKey {
	return InsertionFragmentKey{f.timestamp, f.split_offset}
}

pub fn (f &InsertionFragment) key() InsertionFragmentKey { return f.summary() }

pub fn InsertionFragmentKey.zero() InsertionFragmentKey { return InsertionFragmentKey{} }

pub fn (mut k InsertionFragmentKey) add_summary(other InsertionFragmentKey) { k = other }

pub struct InsertionSlice {
pub:
	edit_id      Lamport
	insertion_id Lamport
	range        Range[u32]
}

// text.rs adapted L164-L165
// InsertionSlice keeps edit and insertion Lamport identities plus a u32 range. The V dependency adapter uses ordinary fields; it preserves the key ordering without promising the Rust packed alignment optimization.
// end text.rs adapted
// text.rs adapted L168-L168
// insertion_id: clock::Lamport,
// end text.rs adapted
pub fn InsertionSlice.from_fragment(id Lamport, f &Fragment) InsertionSlice {
	return InsertionSlice{id, f.timestamp, Range[u32]{f.insertion_offset, f.insertion_offset + f.len}}
}

pub fn (a InsertionSlice) cmp(b InsertionSlice) int {
	mut result := a.edit_id.cmp(b.edit_id)
	if result != 0 { return result }
	result = a.insertion_id.cmp(b.insertion_id)
	if result != 0 { return result }
	result = compare(int(a.range.start), int(b.range.start))
	if result != 0 { return result }
	return compare(int(a.range.end), int(b.range.end))
}

pub fn (a InsertionSlice) partial_cmp(b InsertionSlice) ?int { return a.cmp(b) }

pub struct EditOperation implements IClone {
pub mut:
	timestamp Lamport
	version   Global
	ranges    []Range[int]
	new_text  []SharedText
}

pub struct UndoCount {
pub:
	edit_id Lamport
	count   u32
}

pub struct UndoOperation implements IClone {
pub:
	timestamp Lamport
	version   Global
	counts    []UndoCount
}

pub enum OperationKind {
	edit
	undo
}

pub struct Operation implements IClone {
pub:
	kind OperationKind
	edit EditOperation
	undo UndoOperation
}

pub fn edit_operation(edit EditOperation) Operation { return Operation{ kind: .edit, edit: edit } }

pub fn undo_operation(undo UndoOperation) Operation { return Operation{ kind: .undo, undo: undo } }

pub fn (op &Operation) timestamp() Lamport {
	return if op.kind == .edit { op.edit.timestamp } else { op.undo.timestamp }
}

pub fn (op &Operation) replica_id() u16 { return op.timestamp().replica_id }

pub fn (op &Operation) lamport_timestamp() Lamport { return op.timestamp() }

pub fn (op &Operation) as_edit() ?EditOperation {
	if op.kind == .edit { return op.edit.clone() }
	return none
}

pub fn (op &Operation) is_edit() bool { return op.kind == .edit }

pub fn (op &Operation) dependency_version() Global {
	return if op.kind == .edit { op.edit.version.clone() } else { op.undo.version.clone() }
}

pub struct UndoEntry {
pub:
	edit_id Lamport
	undo_id Lamport
	count   u32
}

pub struct UndoMap implements IClone {
pub mut:
	entries []UndoEntry
}

pub fn (mut m UndoMap) insert(undo &UndoOperation) {
	for item in undo.counts { m.entries << UndoEntry{item.edit_id, undo.timestamp, item.count} }
}

pub fn (m &UndoMap) undo_count(id Lamport) u32 {
	mut n := u32(0)
	for item in m.entries { if item.edit_id == id { n = max(n, item.count) } }
	return n
}

pub fn (m &UndoMap) is_undone(id Lamport) bool { return m.undo_count(id) % 2 == 1 }

pub fn (m &UndoMap) was_undone(id Lamport, version &Global) bool {
	mut n := u32(0)
	for item in m.entries {
		if item.edit_id == id && version.observed(item.undo_id) { n = max(n, item.count) }
	}
	return n % 2 == 1
}

pub fn (f &Fragment) is_visible(undos &UndoMap) bool {
	if undos.is_undone(f.timestamp) { return false }
	for deletion in f.deletions { if !undos.is_undone(deletion) { return false } }
	return true
}

pub fn (f &Fragment) was_visible(version &Global, undos &UndoMap) bool {
	if !version.observed(f.timestamp) || undos.was_undone(f.timestamp, version) { return false }
	for deletion in f.deletions {
		if version.observed(deletion) && !undos.was_undone(deletion, version) { return false }
	}
	return true
}

pub struct FullOffset {
pub mut:
	value int
}

pub fn FullOffset.zero() FullOffset { return FullOffset{} }

pub fn (mut f FullOffset) add_assign(rhs int) { f.value += rhs }

pub fn (f FullOffset) add(rhs int) FullOffset { return FullOffset{f.value + rhs} }

pub fn (f FullOffset) sub(rhs FullOffset) int { return f.value - rhs.value }

pub fn (mut f FullOffset) add_summary(s &FragmentSummary) {
	f.value += s.text.visible + s.text.deleted
}

pub struct VisibleOffset {
pub mut:
	value int
}

pub fn VisibleOffset.zero() VisibleOffset { return VisibleOffset{} }

pub fn (mut f VisibleOffset) add_summary(s &FragmentSummary) { f.value += s.text.visible }

pub fn (f VisibleOffset) cmp(s FragmentTextSummary) int { return compare(f.value, s.visible) }

pub struct LocatorDimension implements IClone {
pub mut:
	value ?Locator
}

pub fn LocatorDimension.zero() LocatorDimension { return LocatorDimension{} }

pub fn (mut d LocatorDimension) add_summary(s &FragmentSummary) { d.value = s.max_id.clone() }

pub struct VersionedFullOffset {
pub mut:
	value   int
	invalid bool
}

pub fn VersionedFullOffset.zero() VersionedFullOffset { return VersionedFullOffset{} }

pub fn VersionedFullOffset.default_value() VersionedFullOffset { return VersionedFullOffset{} }

pub fn (v VersionedFullOffset) full_offset() FullOffset {
	if v.invalid { panic('invalid version') }
	return FullOffset{v.value}
}

pub fn (mut v VersionedFullOffset) add_summary(s &FragmentSummary, version &Global) {
	if !v.invalid {
		if version.observed_all(&s.max_insertion_version) {
			v.value += s.text.visible + s.text.deleted
		} else if version.observed_any(&s.min_insertion_version) {
			v.invalid = true
		}
	}
}

pub fn (v VersionedFullOffset) cmp(other VersionedFullOffset) int {
	assert !v.invalid
	if other.invalid { return -1 }
	return compare(v.value, other.value)
}

fn compare(a int, b int) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn min[T](a T, b T) T { return if a < b { a } else { b } }

fn max[T](a T, b T) T { return if a > b { a } else { b } }
