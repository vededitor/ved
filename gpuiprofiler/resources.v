// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import sync
import sync.arc
import time

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut resource NativeResource) drop() { if resource.id != 0 { resource.release(resource.id) } }

pub fn empty_resource() arc.Arc[NativeResource] { return arc.new(NativeResource{}) }

struct MutexResource implements Drop {
mut:
	mutex &sync.Mutex
}

fn new_mutex_resource() MutexResource { return MutexResource{ mutex: sync.new_mutex() } }

fn (mut resource MutexResource) drop() {
	resource.mutex.destroy()
	unsafe { free(resource.mutex) }
}

pub struct Clock implements IClone {
pub:
	resource arc.Arc[NativeResource]
	now      fn (&NativeResource) Instant = monotonic_now
}

fn monotonic_now(_ &NativeResource) Instant { return instant_from_nanos(u64(time.sys_mono_now())) }

pub fn monotonic_clock() Clock { return Clock{ resource: empty_resource() } }

pub fn (clock &Clock) instant() Instant { return clock.now(clock.resource.get()) }
