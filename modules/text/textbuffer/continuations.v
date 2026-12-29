// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

import sync.arc

// A oneshot sender owns one strong reference. Its destructor cancels a pending
// receiver, including when the containing Buffer is dropped or gives up.
struct WaitSender implements Drop {
mut:
	state   arc.Atomic[int]
	dropped bool
}

fn (sender &WaitSender) resolve() { sender.state.compare_and_swap(0, 1) }

@[markused]
fn (mut sender WaitSender) drop() {
	if sender.dropped { return }
	sender.dropped = true
	sender.state.compare_and_swap(0, 2)
	sender.state.drop()
}

struct EditResolver {
	edit Lamport
mut:
	sender WaitSender
}

struct VersionResolver {
	version Global
mut:
	sender WaitSender
}

pub struct WaitTask {
	states []arc.Atomic[int]
	kind   string
}

// Hosts can await readiness in their executor. A false poll is pending, true
// completes the translated future, and cancellation preserves its Rust error.
pub fn (task &WaitTask) poll() !bool {
	for i in 0 .. task.states.len {
		state := &task.states[i]
		value := state.load()
		if value == 2 { return error('gave up waiting for ${task.kind}') }
		if value == 0 { return false }
	}
	return true
}

pub fn (mut b Buffer) wait_for_edits(ids []Lamport) WaitTask {
	mut states := []arc.Atomic[int]{}
	for id in ids {
		if !b.snapshot_value.version_value.observed(id) {
			state := arc.new_atomic(0)
			states << state.clone()
			b.edit_resolvers << EditResolver{ edit: id, sender: WaitSender{ state: state } }
		}
	}
	return WaitTask{states, 'edits'}
}

pub fn (mut b Buffer) wait_for_anchors(anchors []Anchor) WaitTask {
	mut states := []arc.Atomic[int]{}
	for anchor in anchors {
		if !anchor.is_min() && !anchor.is_max() && !b.snapshot_value.version_value.observed(anchor.timestamp) {
			state := arc.new_atomic(0)
			states << state.clone()
			b.edit_resolvers << EditResolver{ edit: anchor.timestamp, sender: WaitSender{ state: state } }
		}
	}
	return WaitTask{states, 'anchors'}
}

pub fn (mut b Buffer) wait_for_version(version Global) WaitTask {
	mut states := []arc.Atomic[int]{}
	if !b.snapshot_value.version_value.observed_all(&version) {
		state := arc.new_atomic(0)
		states << state.clone()
		b.version_resolvers << VersionResolver{ version: version, sender: WaitSender{ state: state } }
	}
	return WaitTask{states, 'version'}
}

pub fn (mut b Buffer) give_up_waiting() {
	for i in 0 .. b.edit_resolvers.len { b.edit_resolvers[i].sender.drop() }
	for i in 0 .. b.version_resolvers.len { b.version_resolvers[i].sender.drop() }
	b.edit_resolvers.clear()
	b.version_resolvers.clear()
}

pub fn (mut b Buffer) resolve_edit(id Lamport) {
	for i := b.edit_resolvers.len - 1; i >= 0; i-- {
		if b.edit_resolvers[i].edit == id {
			b.edit_resolvers[i].sender.resolve()
			b.edit_resolvers.delete(i)
		}
	}
}

pub struct PatchBatch implements IClone {
pub:
	edits []Edit[int]
}

struct SubscriptionState {
mut:
	batches []PatchBatch
}

struct SubscriptionCore implements Drop {
mut:
	state   shared SubscriptionState
	dropped bool
}

@[markused]
fn (mut core SubscriptionCore) drop() {
	if core.dropped { return }
	core.dropped = true
	// Recursive aggregate cleanup skips shared fields. Dispose the owned patch
	// batches while retaining the shared wrapper for its synchronization protocol.
	lock core.state {
		core.state.batches = []PatchBatch{}
	}
}

pub struct Subscription implements IClone {
	core arc.Arc[SubscriptionCore]
}

pub fn (mut b Buffer) subscribe() Subscription {
	core := arc.new(SubscriptionCore{ state: SubscriptionState{} })
	b.subscriptions << core.downgrade()
	return Subscription{core}
}

pub fn (subscriber &Subscription) consume() []PatchBatch {
	mut core := subscriber.core.get()
	lock core.state {
		result := core.state.batches.clone()
		core.state.batches.clear()
		return result
	}
}

fn (mut b Buffer) publish(edits []Edit[int]) {
	defer { drop_owned(edits) }
	for i := b.subscriptions.len - 1; i >= 0; i-- {
		if mut core := b.subscriptions[i].upgrade() {
			defer { drop_owned(core) }
			publish_batch(&core, edits.clone())
		} else {
			b.subscriptions[i].drop()
			b.subscriptions.delete(i)
		}
	}
}

fn publish_batch(core &arc.Arc[SubscriptionCore], edits []Edit[int]) {
	value := core.get()
	lock value.state {
		value.state.batches << PatchBatch{edits}
	}
}
