// SPDX-License-Identifier: GPL-3.0-or-later
module livekitclient

import sync.arc

// Native dependencies supply an owned token and its final-release operation.
// A task token's release cancels unfinished work and destroys its captured values.
pub struct Resource implements Owned, Drop {
pub:
	id u64
	release fn (u64) = release_empty
mut:
	released bool
}

fn release_empty(id u64) {
	if id != 0 { panic('missing native resource release adapter') }
}

@[markused]
fn (mut value Resource) drop() {
	if !value.released {
		value.released = true
		value.release(value.id)
	}
}

pub fn resource(id u64, release fn (u64)) Resource {
	return Resource{ id: id, release: release }
}

// Transfer a unique native token through a mutable borrow. The old guard stays
// inert, so enclosing aggregates remain safely droppable on every error path.
fn take_resource(mut value Resource) Resource {
	if value.released { panic('native resource was already transferred or released') }
	result := resource(value.id, value.release)
	value.released = true
	return result
}

// Rust's SDK handles implement Clone by sharing their allocation. They do not
// clone the underlying connection, publication, or media track.
pub struct Handle implements IClone {
pub:
	native arc.Arc[livekitclient.Resource]
	sdk Sdk
}

pub fn handle(native Resource, sdk Sdk) Handle {
	return Handle{ native: arc.new(native), sdk: sdk }
}

pub fn (value &Handle) clone() Handle {
	return Handle{ native: value.native.clone(), sdk: value.sdk }
}

pub fn (value &Handle) id() u64 { return value.native.get().id }

pub fn (value &'a Handle) borrow_native['a]() &'a Resource { return value.native.get() }

pub struct Poll[T] implements Owned {
pub:
	ready bool
pub mut:
	values []T
}

// A unique GPUI/Tokio task handle. Poll consumes a completed native result once;
// wait_io must yield to the host executor, and detach transfers its cancellation
// token to that executor. No borrowed callback is stored in a task.
pub struct Task[T] implements Owned {
pub mut:
	native Resource
	@[required]
	poll fn (&Resource) !Poll[T]
	@[required]
	wait_io fn () !
	@[required]
	detach_native fn (Resource)
}

pub fn await_task[T](task Task[T]) !T {
	defer { drop_owned(task) }
	for {
		mut result := task.poll(&task.native)!
		if result.ready {
			if result.values.len != 1 { return error('native task returned an invalid result count') }
			return result.values.pop()
		}
		if result.values.len != 0 { return error('pending native task returned a value') }
		task.wait_io()!
	}
	return error('unreachable task wait')
}

pub fn detach_task[T](task Task[T]) {
	task.detach_native(task.native)
}

fn take_task[T](mut task Task[T]) Task[T] {
	return Task[T]{ native: take_resource(mut task.native), poll: task.poll, wait_io: task.wait_io, detach_native: task.detach_native }
}

pub struct Unit implements Copy {}

pub struct AudioStream implements Owned {
pub mut:
	native Resource
}

fn take_audio_stream(mut stream AudioStream) AudioStream {
	return AudioStream{ native: take_resource(mut stream.native) }
}

pub struct ScreenCaptureSource implements Owned {
pub:
	native Resource
}

pub struct ScreenCaptureStream implements Owned, Drop {
pub mut:
	resources []Resource
	stop_flags []arc.Atomic[bool]
	feed_tasks []Task[Unit]
mut:
	released bool
}

@[markused]
fn (mut stream ScreenCaptureStream) drop() {
	if stream.released { return }
	stream.released = true
	for index := 0; index < stream.stop_flags.len; index++ { stream.stop_flags[index].store(true) }
	for stream.feed_tasks.len > 0 { drop_owned(stream.feed_tasks.pop()) }
	for stream.resources.len > 0 { drop_owned(stream.resources.pop()) }
	for stream.stop_flags.len > 0 { drop_owned(stream.stop_flags.pop()) }
	unsafe {
		stream.feed_tasks.free()
		stream.resources.free()
		stream.stop_flags.free()
	}
}

pub struct SessionStats implements Owned {
pub:
	native Resource
}

fn take_screen_stream(mut stream ScreenCaptureStream) ScreenCaptureStream {
	mut resources := []Resource{}
	mut stop_flags := []arc.Atomic[bool]{}
	mut feed_tasks := []Task[Unit]{}
	for stream.resources.len > 0 { resources << stream.resources.pop() }
	for stream.stop_flags.len > 0 { stop_flags << stream.stop_flags.pop() }
	for stream.feed_tasks.len > 0 { feed_tasks << stream.feed_tasks.pop() }
	resources.reverse_in_place()
	stop_flags.reverse_in_place()
	feed_tasks.reverse_in_place()
	return ScreenCaptureStream{ resources: resources, stop_flags: stop_flags, feed_tasks: feed_tasks }
}

pub struct RtcStats implements Owned {
pub:
	native Resource
}

// Re-exported playback payload. Its native frame owns the SDK pixel storage.
pub struct RemoteVideoFrame implements Owned {
pub:
	native Resource
}

