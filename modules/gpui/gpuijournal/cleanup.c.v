// SPDX-License-Identifier: Apache-2.0
module gpuijournal

import sync

#include "@VMODROOT/modules/gpui/gpuijournal/shared_cleanup.h"

fn C.zed_journal_release_slot(voidptr)
fn C.zed_journal_release_writer(voidptr)
fn C.zed_journal_release_timebase(voidptr)

// Refer to the destructor from V so dead-code elimination retains its symbol
// for the three wrapper-release macros below.
@[markused]
fn destroy_shared_lock(mut mutex sync.RwMutex) { mutex.destroy() }

// Only private, uniquely owned allocations reach these destructors. Ring
// references keep every slot alive while a reader's lifetime guard is live.
// V shared fields intentionally do not receive automatic ownership cleanup;
// after destroying their payload under the lock, release the lock wrapper.
@[markused]
fn (mut slot JournalSlot) drop() {
	mut allocation := voidptr(0)
	lock slot.payload {
		slot.payload.entry = ForegroundJournalEntry{}
		allocation = voidptr(&slot.payload)
	}
	// SAFETY: a slot is destroyed only by the last ring owner. All readers and
	// publishers have ended; the payload is empty and its lock is unlocked.
	unsafe { C.zed_journal_release_slot(allocation) }
	slot.users.drop()
	slot.sequence.drop()
}

@[markused]
fn (mut ring JournalRing) drop() {
	ring.slots.clear()
	unsafe { ring.slots.free() }
	ring.finalized.drop()
	ring.offered.drop()
}

@[markused]
pub fn (mut publisher JournalPublisher) drop() {
	publisher.ring.drop()
	publisher.pending.clear()
	unsafe { publisher.pending.free() }
}

@[markused]
pub fn (mut journal ForegroundJournal) drop() { journal.ring.drop() }

@[markused]
pub fn (mut collector ForegroundJournalCollector) drop() { collector.ring.drop() }

@[markused]
pub fn (mut counter ForegroundRunnableCounter) drop() { counter.count.drop() }

@[markused]
pub fn (mut host NativeHost) drop() { host.core.drop() }

@[markused]
pub fn (mut context ThreadJournal) drop() { context.core.drop() }

@[markused]
pub fn (mut writer ForegroundJournalWriter) drop() {
	writer.foreground_runnables.drop()
	writer.native.drop()
	writer.publisher.drop()
	unsafe { writer.windows.free() }
}

@[markused]
fn (mut core ThreadCore) drop() {
	mut allocation := voidptr(0)
	lock core.state {
		core.state.writer.drop()
		allocation = voidptr(&core.state)
	}
	// SAFETY: PowerObserver and turn guards cannot outlive this final owner.
	// No foreground operation or reader holds this private WriterState wrapper.
	unsafe { C.zed_journal_release_writer(allocation) }
	core.counter.drop()
	core.native.drop()
}
