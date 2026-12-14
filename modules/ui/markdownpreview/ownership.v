// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

import sync.arc

pub enum NativeKind {
	preview
	workspace
	project
	pane
	editor
	buffer
	markdown
	focus
	image_cache
	subscription
	language_registry
	theme_syntax
	search_query
	navigation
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
		$compile_error('markdownpreview requires V -ownership')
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

// An update receiver observes completion, cancellation and an unfinished parse request
// separately. Dropping/replacing the pending task closes its sender.
pub struct CompletionReceiver implements Owned, IClone, Drop {
	state arc.Atomic[int]
}

struct SenderState implements Owned, Drop {
	state arc.Atomic[int]
}

struct CompletionSender implements Owned, IClone, Drop {
	resource arc.Arc[SenderState]
}

pub fn (receiver &CompletionReceiver) status() CompletionStatus {
	return port_completionreceiver_status(receiver)
}

fn port_completionreceiver_status(receiver &CompletionReceiver) CompletionStatus {
	return match receiver.state.load() {
		1 { .ready }
		2 { .cancelled }
		else { .pending }
	}
}

pub fn (receiver &CompletionReceiver) clone() CompletionReceiver {
	return port_completionreceiver_clone(receiver)
}

fn port_completionreceiver_clone(receiver &CompletionReceiver) CompletionReceiver {
	return CompletionReceiver{ state: receiver.state.clone() }
}

fn (sender &CompletionSender) complete() {
	port_completionsender_complete(sender)
}

fn port_completionsender_complete(sender &CompletionSender) { sender.resource.get().state.store(1) }

fn (sender &CompletionSender) cancel() {
	port_completionsender_cancel(sender)
}

fn port_completionsender_cancel(sender &CompletionSender) {
	sender.resource.get().state.compare_and_swap(0, 2)
}

fn (sender &CompletionSender) clone() CompletionSender {
	return port_completionsender_clone(sender)
}

fn port_completionsender_clone(sender &CompletionSender) CompletionSender {
	return CompletionSender{ resource: sender.resource.clone() }
}

@[markused]
fn (mut sender CompletionSender) drop() {
	port_completionsender_drop(mut sender)
}

fn port_completionsender_drop(mut sender CompletionSender) { sender.resource.drop() }

@[markused]
fn (mut sender SenderState) drop() {
	port_senderstate_drop(mut sender)
}

fn port_senderstate_drop(mut sender SenderState) {
	sender.state.compare_and_swap(0, 2)
	sender.state.drop()
}

@[markused]
pub fn (mut receiver CompletionReceiver) drop() {
	port_completionreceiver_drop(mut receiver)
}

fn port_completionreceiver_drop(mut receiver CompletionReceiver) { receiver.state.drop() }

fn completion_pair() (CompletionSender, CompletionReceiver) {
	state := arc.new_atomic(0)
	receiver := CompletionReceiver{ state: state.clone() }
	sender := CompletionSender{ resource: arc.new(SenderState{ state: state }) }
	return sender, receiver
}
