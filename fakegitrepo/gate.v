// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import sync.arc

pub struct FakeBlobReadGate implements IClone, Drop {
mut:
	state SharedCell[BlobReadGateState]
}

struct BlobReadGateState {
mut:
	open    bool
	peak    int
	next_id u64
	waiters []Waiter
}

struct Waiter {
	id     u64
	oid    Oid
	sender arc.Atomic[bool]
}

pub fn new_blob_read_gate() FakeBlobReadGate {
	return FakeBlobReadGate{ state: shared_cell(BlobReadGateState{}) }
}

pub fn (gate &FakeBlobReadGate) clone() FakeBlobReadGate {
	return FakeBlobReadGate{ state: gate.state.clone() }
}

@[markused]
pub fn (mut gate FakeBlobReadGate) drop() { gate.state.drop() }

// An owned guard is the suspended future. Dropping it cancels its own waiter;
// the separate atomic signal models a one-shot receiver without blocking.
pub struct WaiterGuard implements Owned, Drop {
mut:
	state      SharedCell[BlobReadGateState]
	id         u64
	receiver   arc.Atomic[bool]
	registered bool
}

pub fn (gate &FakeBlobReadGate) wait(oid Oid) WaiterGuard {
	mut guard := gate.state.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	signal := arc.new_atomic(state.open)
	if state.open {
		return WaiterGuard{ state: gate.state.clone(), receiver: signal }
	}
	id := state.next_id
	state.next_id++
	state.waiters << Waiter{ id: id, oid: oid, sender: signal.clone() }
	state.peak = if state.peak > state.waiters.len { state.peak } else { state.waiters.len }
	return WaiterGuard{ state: gate.state.clone(), id: id, receiver: signal, registered: true }
}

pub fn (guard &WaiterGuard) ready() bool { return guard.receiver.load() }

pub fn (gate &FakeBlobReadGate) peak_concurrent() int {
	mut guard := gate.state.lock()
	defer { guard.drop() }
	return guard.get().peak
}

pub fn (gate &FakeBlobReadGate) waiting() int {
	mut guard := gate.state.lock()
	defer { guard.drop() }
	return guard.get().waiters.len
}

pub fn (gate &FakeBlobReadGate) is_waiting(oid Oid) bool {
	mut guard := gate.state.lock()
	defer { guard.drop() }
	for waiter in guard.get().waiters { if waiter.oid == oid { return true } }
	return false
}

pub fn (gate &FakeBlobReadGate) release(oid Oid) bool {
	mut guard := gate.state.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	for i, waiter in state.waiters {
		if waiter.oid == oid {
			waiter.sender.store(true)
			state.waiters.delete(i)
			return true
		}
	}
	return false
}

pub fn (gate &FakeBlobReadGate) open() {
	mut guard := gate.state.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.open = true
	for waiter in state.waiters { waiter.sender.store(true) }
	state.waiters = []Waiter{}
}

@[markused]
pub fn (mut waiter WaiterGuard) drop() {
	if waiter.registered {
		waiter.registered = false
		mut guard := waiter.state.lock()
		mut state := unsafe { guard.get() }
		for i, candidate in state.waiters {
			if candidate.id == waiter.id {
				state.waiters.delete(i)
				break
			}
		}
		guard.drop()
	}
	waiter.receiver.drop()
	waiter.state.drop()
}
