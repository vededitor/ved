// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module multibuffer

__global (
	mb_native_retain_count int
	mb_native_release_count int
	mb_cancelled_waits []u64
)

fn ownership_native_retain(_ u64, kind HandleKind) {
	if kind == .buffer { mb_native_retain_count++ }
}

fn ownership_native_release(_ u64, kind HandleKind) {
	if kind == .buffer { mb_native_release_count++ }
}

fn ownership_cancel_wait(id u64) { mb_cancelled_waits << id }

fn ownership_pending_request(_ NativeRequest) !NativeReply {
	return NativeReply{}
}

fn ownership_complete_request(_ NativeRequest) !NativeReply {
	return NativeReply{ completed: true }
}

fn test_arc_clones_release_native_entity_once_at_last_scope_exit() {
	mb_native_retain_count = 0
	mb_native_release_count = 0
	mut runtime := Runtime{ native_retain: ownership_native_retain, native_release: ownership_native_release }
	mut weak := WeakHandle{}
	{
		first := runtime.retain(71, .buffer)
		weak = first.downgrade()
		{
			second := first.clone()
			third := runtime.retain(71, .buffer)
			assert second.strong_count() == 3
			assert third.generation == first.generation
			assert mb_native_retain_count == 1
		}
		assert first.strong_count() == 1
		assert mb_native_release_count == 0
	}
	assert mb_native_release_count == 1
	assert weak.upgrade() == none
	assert weak.clone().upgrade() == none
	runtime.prune_expired()
	assert runtime.weak_handles.len == 0
}

fn test_weak_reference_cannot_revive_reused_native_identity() {
	mut runtime := Runtime{}
	mut previous := WeakHandle{}
	{
		first := runtime.retain(19, .buffer)
		previous = first.downgrade()
	}
	current := runtime.retain(19, .buffer)
	assert current.generation != previous.generation
	assert previous.upgrade() == none
	assert current.downgrade().is_alive()
}

fn test_multibuffer_scope_drops_captured_entities_and_invalidates_observers() {
	mut runtime := Runtime{}
	mut owner_weak := WeakHandle{}
	mut buffer_weak := WeakHandle{}
	{
		mut owner := new_multibuffer(.read_write, mut runtime)
		handle := runtime.retain(1, .buffer)
		owner_weak = owner.weak(&runtime)
		buffer_weak = handle.downgrade()
		observer := runtime.observe(&owner_weak, &handle, false, false, none)
		owner.buffers[1] = BufferState{ buffer: handle, subscriptions: [observer, u64(0)]! }
		owner.subscribe(mut runtime)
		assert runtime.owner_alive(&owner_weak)
	}
	assert owner_weak.upgrade() == none
	assert buffer_weak.upgrade() == none
	runtime.prune_expired()
	assert runtime.observers.len == 0
	assert runtime.topics.len == 0
}

fn test_dropped_anchor_wait_cancels_request_and_releases_its_entity_capture() {
	mb_cancelled_waits = []u64{}
	mut runtime := Runtime{ native: ownership_pending_request, cancel_native_wait: ownership_cancel_wait }
	mut weak := WeakHandle{}
	mut request := u64(0)
	{
		mut owner := new_multibuffer(.read_write, mut runtime)
		handle := runtime.retain(1, .buffer)
		weak = handle.downgrade()
		owner.buffers[1] = BufferState{ buffer: handle }
		wait := owner.wait_for_anchors([Anchor{ text_anchor: TextAnchor{ buffer_id: 1 } }], mut runtime) or { panic(err) }
		assert wait.requests.len == 1
		request = wait.requests[0]
		owner.release(mut runtime)
		assert weak.is_alive()
	}
	assert weak.upgrade() == none
	assert mb_cancelled_waits == [request]
}

fn test_completed_anchor_wait_releases_capture_without_cancelling() {
	mb_cancelled_waits = []u64{}
	mut runtime := Runtime{ native: ownership_complete_request, cancel_native_wait: ownership_cancel_wait }
	mut weak := WeakHandle{}
	{
		mut owner := new_multibuffer(.read_write, mut runtime)
		handle := runtime.retain(1, .buffer)
		weak = handle.downgrade()
		owner.buffers[1] = BufferState{ buffer: handle }
		mut wait := owner.wait_for_anchors([Anchor{ text_anchor: TextAnchor{ buffer_id: 1 } }], mut runtime) or { panic(err) }
		owner.release(mut runtime)
		assert wait.poll(mut runtime) or { panic(err) }
		assert weak.upgrade() == none
	}
	assert mb_cancelled_waits.len == 0
}

fn ownership_failing_request(_ NativeRequest) !NativeReply {
	return error('native anchor wait failed')
}

fn test_failed_anchor_wait_construction_cancels_and_drops_captured_entity() {
	mb_cancelled_waits = []u64{}
	mut runtime := Runtime{ native: ownership_failing_request, cancel_native_wait: ownership_cancel_wait }
	mut owner := new_multibuffer(.read_write, mut runtime)
	handle := runtime.retain(1, .buffer)
	weak := handle.downgrade()
	owner.buffers[1] = BufferState{ buffer: handle }
	if _ := owner.wait_for_anchors([Anchor{ text_anchor: TextAnchor{ buffer_id: 1 } }], mut runtime) {
		assert false
	}
	assert mb_cancelled_waits == [runtime.requests[0].id]
	owner.release(mut runtime)
	assert !weak.is_alive()
}

fn test_owner_location_results_retain_the_native_buffer() {
	mut runtime := Runtime{ native: ownership_complete_request }
	runtime.supply_buffer_snapshot(BufferSnapshot{ id: 1, text: 'abc' }) or { panic(err) }
	mut weak := WeakHandle{}
	{
		mut owner := singleton_multibuffer(1, mut runtime) or { panic(err) }
		position := owner.point_to_buffer_offset(1) or { panic('missing offset') }
		point := owner.point_to_buffer_point(Point{ column: 1 }) or { panic('missing point') }
		anchor := owner.text_anchor_for_position(1) or { panic('missing anchor') }
		weak = position.buffer.downgrade()
		owner.release(mut runtime)
		assert position.buffer_id == 1 && position.offset == 1
		assert point.buffer_id == 1 && point.point.column == 1
		assert anchor.buffer_id == 1 && anchor.anchor.offset == 1
		assert position.buffer.strong_count() == 3
	}
	assert !weak.is_alive()
}

fn test_failed_multibuffer_clone_releases_partial_entity_owners() {
	mut runtime := Runtime{ native: ownership_failing_request }
	mut owner := new_multibuffer(.read_write, mut runtime)
	owner.buffers[1] = BufferState{ buffer: runtime.retain(1, .buffer) }
	if _ := owner.clone_buffer(mut runtime) { assert false }
	assert owner.buffers[1].buffer.strong_count() == 1
	runtime.prune_expired()
	assert runtime.weak_handles.len == 2
}

fn test_cancelled_wait_never_reports_an_unfinished_native_request_complete() {
	mb_cancelled_waits = []u64{}
	mut runtime := Runtime{ native: ownership_pending_request, cancel_native_wait: ownership_cancel_wait }
	mut owner := new_multibuffer(.read_write, mut runtime)
	owner.buffers[1] = BufferState{ buffer: runtime.retain(1, .buffer) }
	mut wait := owner.wait_for_anchors([Anchor{ text_anchor: TextAnchor{ buffer_id: 1 } }], mut runtime) or { panic(err) }
	assert !(wait.poll(mut runtime) or { panic(err) })
	wait.cancel(mut runtime)
	wait.cancel(mut runtime)
	assert mb_cancelled_waits == [wait.requests[0]]
	assert !(wait.poll(mut runtime) or { panic(err) })
}
