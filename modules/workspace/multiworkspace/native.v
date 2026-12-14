// SPDX-License-Identifier: GPL-3.0-or-later
// Real shared native owners and typed external services for multi_workspace.rs.
module multiworkspace

import sync.arc

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	kind    string
	release fn (&NativeResource) = empty_release
}

fn empty_release(_ &NativeResource) {}

pub fn (mut value NativeResource) drop() {
	value.release(&value)
	unsafe { value.kind.free() }
}

pub struct Native implements Owned, IClone, Drop {
	owner arc.Arc[NativeResource]
}

pub fn native(resource NativeResource) Native { return Native{ owner: arc.new(resource) } }

pub fn (value &Native) clone() Native { return Native{ owner: value.owner.clone() } }

pub fn (value &'a Native) resource['a]() &'a NativeResource { return value.owner.get() }

pub fn (value &Native) strong_count() u64 { return value.owner.strong_count() }

pub fn (mut value Native) drop() { value.owner.drop() }

pub struct WeakNative implements Owned, IClone, Drop {
	owner arc.Weak[NativeResource]
}

pub fn (value &Native) downgrade() WeakNative {
	return WeakNative{ owner: value.owner.downgrade() }
}

pub fn (value &WeakNative) clone() WeakNative { return WeakNative{ owner: value.owner.clone() } }

pub fn (value &WeakNative) upgrade() ?Native {
	if owner := value.owner.upgrade() { return Native{ owner: owner } }
	return none
}

pub fn (mut value WeakNative) drop() { value.owner.drop() }
