// SPDX-License-Identifier: Apache-2.0
module reqwestclient

import sync.arc

pub struct NativeLease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct NativeHandle implements Drop {
	lease arc.Arc[NativeLease]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{arc.new(NativeLease{id, release})}
}

pub fn (handle &NativeHandle) clone() NativeHandle { return NativeHandle{handle.lease.clone()} }

pub fn (handle &NativeHandle) id() u64 { return handle.lease.get().id }

pub fn (mut handle NativeHandle) drop() { handle.lease.drop() }
