// SPDX-License-Identifier: GPL-3.0-or-later
module buffersearch

import sync.arc

pub enum NativeKind {
	bar
	editor
	searchable_item
	split_editor
	subscription
	language
	language_registry
	compiled_query
}

// Rust Entity/Arc retain one allocation; WeakEntity does not keep it alive.
// The final strong owner releases its native resource exactly once.
struct NativeResource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
fn (mut resource NativeResource) drop() {
	port_nativeresource_drop(mut resource)
}

fn port_nativeresource_drop(mut resource NativeResource) {
	resource.release(resource.kind, resource.id)
}

pub struct NativeHandle implements Owned, IClone, Drop {
	resource arc.Arc[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub struct WeakHandle implements Owned, IClone, Drop {
	resource arc.Weak[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub fn new_native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('buffersearch requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn (owner &NativeHandle) clone() NativeHandle {
	return port_nativehandle_clone(owner)
}

fn port_nativehandle_clone(owner &NativeHandle) NativeHandle {
	return NativeHandle{ id: owner.id, kind: owner.kind, resource: owner.resource.clone() }
}

pub fn (owner &NativeHandle) downgrade() WeakHandle {
	return port_nativehandle_downgrade(owner)
}

fn port_nativehandle_downgrade(owner &NativeHandle) WeakHandle {
	return WeakHandle{ id: owner.id, kind: owner.kind, resource: owner.resource.downgrade() }
}

pub fn (owner &NativeHandle) strong_count() u64 {
	return port_nativehandle_strong_count(owner)
}

fn port_nativehandle_strong_count(owner &NativeHandle) u64 { return owner.resource.strong_count() }

pub fn (weak &WeakHandle) clone() WeakHandle {
	return port_weakhandle_clone(weak)
}

fn port_weakhandle_clone(weak &WeakHandle) WeakHandle {
	return WeakHandle{ id: weak.id, kind: weak.kind, resource: weak.resource.clone() }
}

pub fn (weak &WeakHandle) upgrade() ?NativeHandle {
	return port_weakhandle_upgrade(weak)
}

fn port_weakhandle_upgrade(weak &WeakHandle) ?NativeHandle {
	if resource := weak.resource.upgrade() {
		return NativeHandle{ id: weak.id, kind: weak.kind, resource: resource }
	}
	return none
}

pub fn (weak &WeakHandle) is_alive() bool {
	return port_weakhandle_is_alive(weak)
}

fn port_weakhandle_is_alive(weak &WeakHandle) bool {
	if mut owner := weak.upgrade() {
		owner.drop()
		return true
	}
	return false
}

@[markused]
pub fn (mut owner NativeHandle) drop() {
	port_nativehandle_drop(mut owner)
}

fn port_nativehandle_drop(mut owner NativeHandle) { owner.resource.drop() }

@[markused]
pub fn (mut weak WeakHandle) drop() {
	port_weakhandle_drop(mut weak)
}

fn port_weakhandle_drop(mut weak WeakHandle) { weak.resource.drop() }

pub enum CompletionStatus {
	pending
	ready
	cancelled
}

// oneshot::Receiver observes completion, cancellation and an unfinished search
// separately. Dropping/replacing the pending task closes its sender.
pub struct SearchReceiver implements Owned, IClone, Drop {
	state arc.Atomic[int]
}

struct SenderState implements Owned, Drop {
	state arc.Atomic[int]
}

struct SearchSender implements Owned, IClone, Drop {
	resource arc.Arc[SenderState]
}

pub fn (receiver &SearchReceiver) status() CompletionStatus {
	return port_searchreceiver_status(receiver)
}

fn port_searchreceiver_status(receiver &SearchReceiver) CompletionStatus {
	return match receiver.state.load() {
		1 { .ready }
		2 { .cancelled }
		else { .pending }
	}
}

pub fn (receiver &SearchReceiver) clone() SearchReceiver {
	return port_searchreceiver_clone(receiver)
}

fn port_searchreceiver_clone(receiver &SearchReceiver) SearchReceiver {
	return SearchReceiver{ state: receiver.state.clone() }
}

fn (sender &SearchSender) complete() {
	port_searchsender_complete(sender)
}

fn port_searchsender_complete(sender &SearchSender) { sender.resource.get().state.store(1) }

fn (sender &SearchSender) cancel() {
	port_searchsender_cancel(sender)
}

fn port_searchsender_cancel(sender &SearchSender) {
	sender.resource.get().state.compare_and_swap(0, 2)
}

fn (sender &SearchSender) clone() SearchSender {
	return port_searchsender_clone(sender)
}

fn port_searchsender_clone(sender &SearchSender) SearchSender {
	return SearchSender{ resource: sender.resource.clone() }
}

@[markused]
fn (mut sender SearchSender) drop() {
	port_searchsender_drop(mut sender)
}

fn port_searchsender_drop(mut sender SearchSender) { sender.resource.drop() }

@[markused]
fn (mut sender SenderState) drop() {
	port_senderstate_drop(mut sender)
}

fn port_senderstate_drop(mut sender SenderState) {
	sender.state.compare_and_swap(0, 2)
	sender.state.drop()
}

@[markused]
pub fn (mut receiver SearchReceiver) drop() {
	port_searchreceiver_drop(mut receiver)
}

fn port_searchreceiver_drop(mut receiver SearchReceiver) { receiver.state.drop() }
