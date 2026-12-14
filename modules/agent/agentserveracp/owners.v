// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

import sync.arc

// A protocol id identifies a native entity; its Arc, not the id, owns it.
pub interface NativeEntity {
	id() u64
	release()
}

struct EntityOwner implements Drop {
mut:
	native []NativeEntity
}

@[markused]
fn (mut owner EntityOwner) drop() {
	if owner.native.len > 0 {
		native := owner.native.pop()
		native.release()
		drop_owned(native)
	}
	owner.native = []NativeEntity{}
}

pub struct Entity implements IClone, Drop {
pub:
	id u64
mut:
	owner arc.Arc[EntityOwner]
}

pub fn entity(native NativeEntity) Entity {
	return Entity{ id: native.id(), owner: arc.new(EntityOwner{ native: [native] }) }
}

pub fn (value &Entity) clone() Entity { return Entity{ id: value.id, owner: value.owner.clone() } }

pub fn (value &'a Entity) borrow['a]() &'a NativeEntity { return &value.owner.get().native[0] }

pub fn (value &Entity) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ id: value.id, owner: value.owner.downgrade() }
}

@[markused]
pub fn (mut value Entity) drop() { value.owner.drop() }

pub struct WeakEntity implements IClone, Drop {
pub:
	id u64
mut:
	owner arc.Weak[EntityOwner]
}

pub fn (value &WeakEntity) clone() WeakEntity {
	return WeakEntity{ id: value.id, owner: value.owner.clone() }
}

pub fn (value &WeakEntity) upgrade() ?Entity {
	owner := value.owner.upgrade() or { return none }
	return Entity{ id: value.id, owner: owner }
}

@[markused]
pub fn (mut value WeakEntity) drop() { value.owner.drop() }

// Unique task/subscription/installation ownership. Unconnected native services
// must supply an implementation; there is no fabricated successful lease.
pub interface NativeLease {
	release()
}

pub struct Lease implements Drop {
mut:
	native []NativeLease
}

pub fn lease(native NativeLease) Lease { return Lease{ native: [native] } }

@[markused]
pub fn (mut value Lease) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		native.release()
		drop_owned(native)
	}
	value.native = []NativeLease{}
}

pub interface NativeBackgroundTask {
	cancel()
	release()
}

pub struct BackgroundTask implements Drop {
mut:
	native []NativeBackgroundTask
}

pub fn background_task(native NativeBackgroundTask) BackgroundTask {
	return BackgroundTask{ native: [native] }
}

@[markused]
pub fn (mut task BackgroundTask) drop() {
	if task.native.len > 0 {
		native := task.native.pop()
		native.cancel()
		native.release()
		drop_owned(native)
	}
	task.native = []NativeBackgroundTask{}
}

pub interface NativeCancellation {
	is_cancelled() bool
	release()
}

struct CancellationOwner implements Drop {
mut:
	native []NativeCancellation
}

@[markused]
fn (mut owner CancellationOwner) drop() {
	if owner.native.len > 0 {
		native := owner.native.pop()
		native.release()
		drop_owned(native)
	}
	owner.native = []NativeCancellation{}
}

pub struct Cancellation implements IClone, Drop {
mut:
	owner arc.Arc[CancellationOwner]
}

pub fn cancellation(native NativeCancellation) Cancellation {
	return Cancellation{ owner: arc.new(CancellationOwner{ native: [native] }) }
}

pub fn (value &Cancellation) clone() Cancellation {
	return Cancellation{ owner: value.owner.clone() }
}

pub fn (value &Cancellation) is_cancelled() bool {
	return value.owner.get().native[0].is_cancelled()
}

@[markused]
pub fn (mut value Cancellation) drop() { value.owner.drop() }

pub interface NativeResponder {
	method() string
	cancellation() Cancellation
	respond(response Response) !
	respond_error(error AcpError) !
	release()
}

pub struct Responder implements Drop {
mut:
	native []NativeResponder
}

pub fn responder(native NativeResponder) Responder { return Responder{ native: [native] } }

pub fn (value &Responder) method() string { return value.native[0].method() }

pub fn (value &Responder) cancellation() Cancellation { return value.native[0].cancellation() }

pub fn (mut value Responder) respond(response Response) ! {
	assert value.native.len == 1, 'responder already consumed'
	native := value.native.pop()
	defer {
		native.release()
		drop_owned(native)
	}
	native.respond(response)!
}

pub fn (mut value Responder) respond_error(error AcpError) ! {
	assert value.native.len == 1, 'responder already consumed'
	native := value.native.pop()
	defer {
		native.release()
		drop_owned(native)
	}
	native.respond_error(error)!
}

@[markused]
pub fn (mut value Responder) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		native.release()
		drop_owned(native)
	}
	value.native = []NativeResponder{}
}
