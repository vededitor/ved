// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffertransaction

import sync.arc

// clock::Lamport: exact u32 sequence/u16 replica shape. MIN is (0, 0),
// and tick returns the previous timestamp before incrementing the sequence.
pub struct TransactionId {
pub:
	value      u32
	replica_id u16
}

pub struct Instant {
pub:
	nanos u64
}

pub struct Duration {
pub:
	nanos u64
}

pub struct BufferEditSource {
pub:
	token u64
}

pub enum Bias {
	left
	right
}

pub enum Ordering {
	less
	equal
	greater
}

pub struct OffsetRange {
pub:
	start u64
	end   u64
}

pub struct TextAnchor {
pub:
	buffer_id u64
	token     u64
	bias      Bias
}

pub struct Anchor {
pub:
	path_key_index u64
	text           TextAnchor
}

pub struct Excerpt {
pub:
	path_key_index u64
}

pub interface NativePayload {
	identity() u64
}

struct IdentifierPayload {
	id u64
}

fn (payload &IdentifierPayload) identity() u64 { return payload.id }

pub struct Resource implements Owned, Drop {
mut:
	inner arc.Arc[NativePayload]
}

// The erased payload must own its complete native resource, retain no borrowed
// local state, and release that resource in Drop. The explicit admission is
// needed because V interface erasure does not preserve borrowed-field origins.
@[unsafe]
pub fn native_resource(payload NativePayload) Resource {
	return Resource{ inner: arc.new(payload) }
}

pub fn placeholder_resource(id u64) Resource {
	return unsafe { native_resource(IdentifierPayload{id}) }
}

fn (mut resource Resource) drop() { resource.inner.drop() }

pub fn (resource &Resource) clone() Resource { return Resource{ inner: resource.inner.clone() } }

pub fn (resource &Resource) id() u64 { return resource.inner.get().identity() }

pub fn (resource &'a Resource) payload['a]() &'a NativePayload { return resource.inner.get() }

pub fn (resource &Resource) downgrade() arc.Weak[NativePayload] {
	return resource.inner.downgrade()
}

pub struct BufferSlot implements Owned, Drop {
pub:
	buffer_id u64
mut:
	buffer Resource
}

pub fn buffer_slot(buffer_id u64, buffer Resource) BufferSlot {
	return BufferSlot{ buffer_id: buffer_id, buffer: buffer }
}

fn (mut slot BufferSlot) drop() { slot.buffer.drop() }

pub struct BufferInput implements Owned, Drop {
mut:
	buffer Resource
pub:
	transaction TransactionId
}

pub fn buffer_input(buffer &Resource, transaction TransactionId) BufferInput {
	return BufferInput{ buffer: buffer.clone(), transaction: transaction }
}

fn (mut input BufferInput) drop() { input.buffer.drop() }

pub struct Inputs implements Owned, Drop {
mut:
	values []BufferInput
}

pub fn inputs(values []BufferInput) Inputs { return Inputs{ values: values } }

fn (mut input Inputs) drop() {
	for input.values.len > 0 {
		value := input.values.pop()
		drop_owned(value)
	}
	unsafe { input.values.free() }
}

pub struct TransactionSet implements Owned, Drop {
mut:
	values   map[u64]TransactionId
	released bool
}

fn C.map__free(value &map[u64]TransactionId)

fn (mut set TransactionSet) drop() {
	if set.released { return }
	set.released = true
	unsafe { C.map__free(&set.values) }
}

pub fn transaction_set() TransactionSet { return TransactionSet{ values: map[u64]TransactionId{} } }

pub fn (set &TransactionSet) clone() TransactionSet {
	return TransactionSet{ values: set.values.clone() }
}

pub fn (set &TransactionSet) len() int { return set.values.len }

pub fn (set &TransactionSet) get(buffer_id u64) ?TransactionId {
	value := set.values[buffer_id] or { return none }
	return value
}

pub fn (mut set TransactionSet) insert(buffer_id u64, transaction TransactionId) {
	set.values[buffer_id] = transaction
}

fn (mut set TransactionSet) insert_first(buffer_id u64, transaction TransactionId) {
	if buffer_id !in set.values { set.values[buffer_id] = transaction }
}

pub struct RangeList implements Owned, Drop {
mut:
	values []OffsetRange
}

pub fn ranges(values []OffsetRange) RangeList { return RangeList{ values: values } }

fn (mut ranges RangeList) drop() {
	unsafe { ranges.values.free() }
}

pub fn (ranges &RangeList) len() int { return ranges.values.len }

pub fn (ranges &RangeList) at(index int) OffsetRange { return ranges.values[index] }

pub struct OffsetList implements Owned, Drop {
mut:
	values []u64
}

pub fn offsets(values []u64) OffsetList { return OffsetList{ values: values } }

fn (mut offsets OffsetList) drop() {
	unsafe { offsets.values.free() }
}

struct Anchors implements Owned, Drop {
mut:
	values []Anchor
}

fn (mut anchors Anchors) drop() {
	unsafe { anchors.values.free() }
}

// GPUI entity reads/updates and language/text operations are borrowed,
// synchronous sibling calls. They may not retain any argument or context loan.
pub interface Context {
mut:
	now() Instant
	remote_id(buffer &Resource) u64
	start(buffer &Resource, now Instant) ?TransactionId
	end_at(buffer &Resource, now Instant) ?TransactionId
	end_with_source(buffer &Resource, source BufferEditSource) ?TransactionId
	peek_undo(buffer &Resource) ?TransactionId
	peek_redo(buffer &Resource) ?TransactionId
	read_snapshot(buffer &MultiBuffer) Resource
	first_excerpt(snapshot &Resource, buffer_id u64) ?Excerpt
	buffer_snapshot(buffer &Resource) Resource
	edited_ranges(buffer &Resource, transaction TransactionId) RangeList
	anchor_at(snapshot &Resource, offset u64, bias Bias) TextAnchor
	compare_anchors(snapshot &Resource, left Anchor, right Anchor) Ordering
	summaries_for_anchors(snapshot &Resource, anchors &[]Anchor) OffsetList
	merge(buffer &Resource, transaction TransactionId, destination TransactionId)
	finalize(buffer &Resource)
	group_until(buffer &Resource, transaction TransactionId)
	undo(buffer &Resource) ?TransactionId
	redo(buffer &Resource) ?TransactionId
	undo_to(buffer &Resource, transaction TransactionId) bool
	redo_to(buffer &Resource, transaction TransactionId) bool
	undo_transaction(buffer &Resource, transaction TransactionId)
	forget(buffer &Resource, transaction TransactionId)
	emit_transaction_undone(transaction TransactionId)
}

pub struct MissingContext {}

fn (mut _ MissingContext) now() Instant { panic('monotonic clock adapter unavailable') }

fn (mut _ MissingContext) remote_id(_ &Resource) u64 {
	panic('language buffer identity unavailable')
}

fn (mut _ MissingContext) start(_ &Resource, _ Instant) ?TransactionId {
	panic('language buffer start_transaction_at unavailable')
}

fn (mut _ MissingContext) end_at(_ &Resource, _ Instant) ?TransactionId {
	panic('language buffer end_transaction_at unavailable')
}

fn (mut _ MissingContext) end_with_source(_ &Resource, _ BufferEditSource) ?TransactionId {
	panic('language buffer end_transaction_with_source unavailable')
}

fn (mut _ MissingContext) peek_undo(_ &Resource) ?TransactionId {
	panic('language buffer undo stack unavailable')
}

fn (mut _ MissingContext) peek_redo(_ &Resource) ?TransactionId {
	panic('language buffer redo stack unavailable')
}

fn (mut _ MissingContext) read_snapshot(_ &MultiBuffer) Resource {
	panic('multibuffer snapshot unavailable')
}

fn (mut _ MissingContext) first_excerpt(_ &Resource, _ u64) ?Excerpt {
	panic('first buffer excerpt unavailable')
}

fn (mut _ MissingContext) buffer_snapshot(_ &Resource) Resource {
	panic('language buffer snapshot unavailable')
}

fn (mut _ MissingContext) edited_ranges(_ &Resource, _ TransactionId) RangeList {
	panic('text edited transaction ranges unavailable')
}

fn (mut _ MissingContext) anchor_at(_ &Resource, _ u64, _ Bias) TextAnchor {
	panic('text snapshot anchor_at unavailable')
}

fn (mut _ MissingContext) compare_anchors(_ &Resource, _ Anchor, _ Anchor) Ordering {
	panic('multibuffer anchor comparison unavailable')
}

fn (mut _ MissingContext) summaries_for_anchors(_ &Resource, _ &[]Anchor) OffsetList {
	panic('multibuffer anchor summaries unavailable')
}

fn (mut _ MissingContext) merge(_ &Resource, _ TransactionId, _ TransactionId) {
	panic('language buffer merge transactions unavailable')
}

fn (mut _ MissingContext) finalize(_ &Resource) {
	panic('language buffer finalization unavailable')
}

fn (mut _ MissingContext) group_until(_ &Resource, _ TransactionId) {
	panic('language buffer grouping unavailable')
}

fn (mut _ MissingContext) undo(_ &Resource) ?TransactionId {
	panic('language buffer undo unavailable')
}

fn (mut _ MissingContext) redo(_ &Resource) ?TransactionId {
	panic('language buffer redo unavailable')
}

fn (mut _ MissingContext) undo_to(_ &Resource, _ TransactionId) bool {
	panic('language buffer undo-to unavailable')
}

fn (mut _ MissingContext) redo_to(_ &Resource, _ TransactionId) bool {
	panic('language buffer redo-to unavailable')
}

fn (mut _ MissingContext) undo_transaction(_ &Resource, _ TransactionId) {
	panic('language buffer undo transaction unavailable')
}

fn (mut _ MissingContext) forget(_ &Resource, _ TransactionId) {
	panic('language buffer forget transaction unavailable')
}

fn (mut _ MissingContext) emit_transaction_undone(_ TransactionId) {
	panic('GPUI transaction-undone event adapter unavailable')
}
