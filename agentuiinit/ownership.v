// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

import sync.arc

@[noinit]
pub struct NativeEntity implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut value NativeEntity) drop() { value.release(value.id) }

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeEntity] @[required]
}

pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{ owner: arc.new(NativeEntity{ id: id, release: release }) }
}

pub fn (value &Handle) clone() Handle { return Handle{ owner: value.owner.clone() } }

pub fn (value &Handle) identity() u64 { return value.owner.get().id }

pub fn (value &Handle) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &'a Handle) native['a]() &'a NativeEntity { return value.owner.get() }

pub fn (mut value Handle) drop() { value.owner.drop() }

pub fn (value &Handle) downgrade() WeakHandle {
	return WeakHandle{ owner: value.owner.downgrade() }
}

pub struct WeakHandle implements Owned, IClone, Drop {
	owner arc.Weak[NativeEntity] @[required]
}

pub fn (value &WeakHandle) clone() WeakHandle { return WeakHandle{ owner: value.owner.clone() } }

pub fn (mut value WeakHandle) drop() { value.owner.drop() }

pub fn (value &WeakHandle) upgrade() ?Handle {
	if owner := value.owner.upgrade() { return Handle{ owner: owner } }
	return none
}
