// SPDX-License-Identifier: Apache-2.0
module gpuijournal

import sync.arc
import sync

const slot_writer = u64(1) << 63
const slot_reader_mask = ~slot_writer
const empty_sequence = ~u64(0)

struct SlotPayload {
mut:
	entry ForegroundJournalEntry
}

// The CAS gate implements the source's non-waiting reader/writer admission.
// V's shared lock protects the initialized payload. A successful writer gate
// excludes all readers before this lock is entered; readers use a shared lock.
// Consequently no admitted payload reader can make a publisher wait.
@[heap]
struct JournalSlot implements Owned, Drop {
	users    arc.Atomic[u64]
	sequence arc.Atomic[u64]
	payload  shared SlotPayload
}

// BEGIN journal adapted comments
// journal translated L1100
// `users` ensures the entry is only read while no writer owns the slot and is
// journal translated L1101
// only written while no readers own it.
// END journal adapted comments
// journal.rs:L1105
fn new_journal_slot() JournalSlot {
	shared payload := SlotPayload{}
	return JournalSlot{ users: arc.new_atomic(u64(0)), sequence: arc.new_atomic(empty_sequence), payload: payload }
}

// BEGIN journal adapted comments
// journal translated L1122
// SAFETY: setting SLOT_WRITER from zero gives this writer exclusive
// journal translated L1123
// access to the slot until the sequentially consistent atomic store below.
// END journal adapted comments
// journal.rs:L1113
fn (slot &JournalSlot) try_publish(sequence u64, entry &ForegroundJournalEntry) bool {
	if !slot.users.compare_and_swap(u64(0), slot_writer) { return false }
	lock slot.payload {
		slot.payload.entry = entry.clone()
	}
	slot.sequence.store(sequence)
	slot.users.store(0)
	return true
}

// BEGIN journal adapted comments
// journal translated L1138
// SAFETY: a matching sequence means the slot was initialized for this
// journal translated L1139
// logical entry, and `guard` prevents the writer from overwriting it
// journal translated L1140
// until after the owned snapshot copy.
// END journal adapted comments
// journal.rs:L1132
fn (slot &'a JournalSlot) try_read['a](expected_sequence u64) ?ForegroundJournalEntry {
	mut guard := try_read_guard(slot) or { return none }
	// Explicit defer also covers compilers that do not attach scope cleanup to
	// an owning value extracted from an Option. drop is idempotent.
	defer { guard.drop() }
	// The guard's borrow and Drop last through the payload copy.
	if guard.slot.sequence.load() != expected_sequence { return none }
	rlock slot.payload {
		return slot.payload.entry.clone()
	}
}

// journal.rs:L1144
fn (slot &JournalSlot) try_add_reader() bool {
	mut users := slot.users.load()
	for {
		if users & slot_writer != 0 || users == slot_reader_mask { return false }
		if slot.users.compare_and_swap(users, users + 1) { return true }
		users = slot.users.load()
	}
	return false
}

// journal.rs:L1162
fn (slot &JournalSlot) remove_reader() {
	previous := slot.users.sub(1)
	assert previous > 0 && previous & slot_writer == 0, 'invalid slot reader state'
}

struct JournalSlotReadGuard['a] implements Owned, Drop {
	slot &'a JournalSlot
mut:
	released bool
}

// journal.rs:L1176
fn try_read_guard['a](slot &'a JournalSlot) ?JournalSlotReadGuard['a] {
	if !slot.try_add_reader() { return none }
	return JournalSlotReadGuard['a]{ slot: slot }
}

// journal.rs:L1186
@[markused]
fn (mut guard JournalSlotReadGuard['a]) drop['a]() {
	if !guard.released {
		guard.released = true
		guard.slot.remove_reader()
	}
}

struct JournalRing implements Owned, Drop {
	slots     []JournalSlot
	finalized arc.Atomic[u64]
	offered   arc.Atomic[u64]
}

// journal.rs:L1198
fn new_journal_ring(capacity int) JournalRing {
	count := if capacity > 0 { capacity } else { 1 }
	mut slots := []JournalSlot{cap: count}
	for _ in 0 .. count { slots << new_journal_slot() }
	return JournalRing{ slots: slots, finalized: arc.new_atomic(u64(0)), offered: arc.new_atomic(u64(0)) }
}

// journal.rs:L1207
fn (ring &JournalRing) capacity() int { return ring.slots.len }

// journal.rs:L1211
fn (ring &JournalRing) try_publish(sequence u64, entry &ForegroundJournalEntry) bool {
	index := int(sequence % u64(ring.slots.len))
	return ring.slots[index].try_publish(sequence, entry)
}

// journal.rs:L1216
fn (ring &JournalRing) read(sequence u64) ?ForegroundJournalEntry {
	index := int(sequence % u64(ring.slots.len))
	return ring.slots[index].try_read(sequence)
}

struct PendingJournalEntry {
	sequence u64
	entry    ForegroundJournalEntry
}

pub struct JournalPublisher implements Owned, Drop {
	ring arc.Arc[JournalRing]
mut:
	next_sequence         u64
	pending               []PendingJournalEntry
	dropped_after_pending u64
	pending_capacity      int
}

// journal.rs:L1236
fn new_journal_publisher(ring arc.Arc[JournalRing], pending_capacity int) JournalPublisher {
	assert pending_capacity >= 0
	return JournalPublisher{ ring: ring, pending: []PendingJournalEntry{cap: pending_capacity}, pending_capacity: pending_capacity }
}

// journal.rs:L1246
pub fn (mut publisher JournalPublisher) publish(entries []ForegroundJournalEntry) {
	for entry in entries {
		publisher.flush_pending()
		publisher.publish_one(&entry)
	}
	publisher.flush_pending()
}

// journal.rs:L1254
fn (mut publisher JournalPublisher) publish_one(entry &ForegroundJournalEntry) {
	sequence := publisher.next_sequence
	publisher.next_sequence++
	ring := publisher.ring.get()
	ring.offered.store(publisher.next_sequence)
	if publisher.pending.len > 0 || publisher.dropped_after_pending > 0 {
		if publisher.dropped_after_pending == 0 && publisher.pending.len < publisher.pending_capacity {
			publisher.pending << PendingJournalEntry{ sequence: sequence, entry: entry.clone() }
		} else {
			publisher.dropped_after_pending++
		}
		return
	}
	if ring.try_publish(sequence, entry) {
		ring.finalized.store(sequence + 1)
	} else if publisher.pending_capacity > 0 {
		publisher.pending << PendingJournalEntry{ sequence: sequence, entry: entry.clone() }
	} else {
		publisher.dropped_after_pending = 1
	}
}

// journal.rs:L1281
pub fn (mut publisher JournalPublisher) flush_pending() {
	ring := publisher.ring.get()
	for publisher.pending.len > 0 {
		sequence := publisher.pending[0].sequence
		if !ring.try_publish(sequence, &publisher.pending[0].entry) { return }
		publisher.pending.delete(0)
		ring.finalized.store(sequence + 1)
	}
	if publisher.dropped_after_pending > 0 {
		ring.finalized.store(publisher.next_sequence)
		publisher.dropped_after_pending = 0
	}
}

// BEGIN journal adapted comments
// journal translated L1300
// A cloneable handle to one foreground journal stream.
// journal translated L1301
// Documentation paragraph break.
// journal translated L1302
// Each collector has an independent cursor. Collectors briefly pin one slot
// journal translated L1303
// at a time and never block recording; entries they could not observe are
// journal translated L1304
// reported as discontinuities. Apps on the same foreground thread share the
// journal translated L1305
// stream.
// END journal adapted comments
pub struct ForegroundJournal implements Owned, IClone, Drop {
	ring arc.Arc[JournalRing]
}

// journal.rs:L1312
pub fn new_foreground_journal(capacity int, pending_capacity int) (ForegroundJournal, JournalPublisher) {
	$if !ownership ? {
		$compile_error('gpuijournal requires V -ownership')
	}
	ring := arc.new(new_journal_ring(capacity))
	return ForegroundJournal{ ring: ring.clone() }, new_journal_publisher(ring, pending_capacity)
}

pub fn (journal &ForegroundJournal) clone() ForegroundJournal {
	return ForegroundJournal{ ring: journal.ring.clone() }
}

pub fn (journal &ForegroundJournal) owner_count() u64 { return journal.ring.strong_count() }

// BEGIN journal adapted comments
// journal translated L1322
// Creates an independent collector that observes entries offered after
// journal translated L1323
// this call.
// END journal adapted comments
// journal.rs:L1322
pub fn (journal &ForegroundJournal) collector() ForegroundJournalCollector {
	return ForegroundJournalCollector{ cursor: journal.ring.get().offered.load(), ring: journal.ring.clone() }
}

// BEGIN journal adapted comments
// journal translated L1345
// Reads the foreground stream, tracking a cursor so each call to
// journal translated L1346
// `collect_unseen` returns only entries recorded since the previous
// journal translated L1347
// call. Independent collectors do not affect each other.
// END journal adapted comments
pub struct ForegroundJournalCollector implements Owned, Drop {
	ring arc.Arc[JournalRing]
mut:
	cursor u64
}

// BEGIN journal adapted comments
// journal translated L1354
// Returns entries recorded since the previous call (or since the
// journal translated L1355
// collector was created), reporting how many were unavailable before this
// journal translated L1356
// drain observed them.
// END journal adapted comments
// journal.rs:L1354
pub fn (mut collector ForegroundJournalCollector) collect_unseen() DrainedEntries {
	ring := collector.ring.get()
	end := ring.finalized.load()
	if collector.cursor >= end { return DrainedEntries{} }
	retained_start := elapsed(end, u64(ring.capacity()))
	mut lost := elapsed(retained_start, collector.cursor)
	collector.cursor = later(collector.cursor, retained_start)
	mut entries := []ForegroundJournalEntry{cap: int(end - collector.cursor) + int(lost > 0)}
	if lost > 0 { entries << ForegroundJournalEntry{ kind: .discontinuity, lost: lost } }
	for collector.cursor < end {
		if entry := ring.read(collector.cursor) {
			entries << entry
		} else {
			lost++
			if entries.len > 0 && entries.last().kind == .discontinuity {
				entries[entries.len - 1].lost++
			} else {
				entries << ForegroundJournalEntry{ kind: .discontinuity, lost: 1 }
			}
		}
		collector.cursor++
	}
	return DrainedEntries{ entries: entries, lost: lost }
}

// BEGIN journal adapted comments
// journal translated L61
// metadata. The poll floor and frame cadence bound the event rate to roughly
// journal translated L62
// 10k per second in the worst case, so this holds several seconds of
// journal translated L63
// worst-case traffic between consumer drains.
// journal translated L66
// Absorbs brief collisions with a collector reading the exact slot being
// journal translated L67
// wrapped. The foreground never waits for a reader; queued entries are retried
// journal translated L68
// in order on the next publication.
// END journal adapted comments
pub fn journal_capacity_for_budget() int {
	// Account for the V payload and atomic metadata rather than using Rust's ABI.
	per_slot := int(sizeof(JournalSlot) + sizeof(SlotPayload) + sizeof(sync.RwMutex) + 6 * sizeof(u64))
	return if journal_allocation_budget / per_slot > 0 {
		journal_allocation_budget / per_slot
	} else {
		1
	}
}
