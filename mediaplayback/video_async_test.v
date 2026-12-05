module mediaplayback

import sync.arc

fn tracked_video_handle(id u64, released &arc.Atomic[u64]) NativeHandle {
	count := released.clone()
	return native_handle(id, fn [count] (value u64) { count.add(value) })
}

struct PendingVideoCaptureOwners {
mut:
	capture_sources []NativeHandle
	callbacks       []ScreenCaptureCallback
}

struct SharedPendingVideoCaptureOwners {
mut:
	owners shared PendingVideoCaptureOwners
}

fn owned_capture_request(capture_source NativeHandle, callback ScreenCaptureCallback, released &arc.Atomic[u64]) NativeHandle {
	// The request owns these values until its native future completes or is
	// cancelled. Explicitly draining the synchronized slots in the native release
	// callback makes that lifetime observable without relying on closure cleanup.
	owner := arc.new(SharedPendingVideoCaptureOwners{})
	{
		state := owner.get()
		lock state.owners {
			state.owners.capture_sources << capture_source
			state.owners.callbacks << callback
		}
	}
	release_counter := released.clone()
	return native_handle(4, fn [owner, release_counter] (id u64) {
		state := owner.get()
		lock state.owners {
			assert state.owners.capture_sources.len == 1
			assert state.owners.capture_sources[0].id() == 32
			assert state.owners.callbacks.len == 1
			assert state.owners.callbacks[0].source.id() == 2
			state.owners.capture_sources = []NativeHandle{}
			state.owners.callbacks = []ScreenCaptureCallback{}
		}
		release_counter.add(id)
	})
}

fn async_video_backend(source_ready &arc.Atomic[bool], stream_ready &arc.Atomic[bool], events &arc.Atomic[u64], released &arc.Atomic[u64], fail_stage int) VideoBackend {
	metadata_events := events.clone()
	create_events := events.clone()
	start_events := events.clone()
	track_events := events.clone()
	create_released := released.clone()
	source_released := released.clone()
	capture_released := released.clone()
	stream_released := released.clone()
	track_released := released.clone()
	source_poll_ready := source_ready.clone()
	stream_poll_ready := stream_ready.clone()
	return VideoBackend{
		capture_metadata:      fn [metadata_events] (capture_source &NativeHandle) !PixelSize {
			assert capture_source.id() == 32
			metadata_events.add(1)
			return PixelSize{ width: 640, height: 480 }
		}
		new_video_source:      fn [create_events, create_released] (size PixelSize, screencast bool) !NativeHandle {
			assert size == PixelSize{ width: 640, height: 480 }
			assert screencast
			create_events.add(10)
			return tracked_video_handle(1, &create_released)
		}
		poll_video_source:     fn [source_poll_ready, source_released, fail_stage] (request &NativeHandle) !NativeVideoRequestPoll {
			assert request.id() == 1
			if fail_stage == 1 { return error('source future failed') }
			if !source_poll_ready.load() { return NativeVideoRequestPoll{ state: .pending } }
			return NativeVideoRequestPoll{ state: .item, value: [tracked_video_handle(2, &source_released)] }
		}
		start_capture:         fn [start_events, capture_released] (capture_source NativeHandle, callback ScreenCaptureCallback) !NativeHandle {
			assert capture_source.id() == 32
			assert callback.source.id() == 2
			start_events.add(100)
			return owned_capture_request(capture_source, callback, &capture_released)
		}
		poll_capture:          fn [stream_poll_ready, stream_released, fail_stage] (request &NativeHandle) !NativeVideoRequestPoll {
			assert request.id() == 4
			if fail_stage == 2 { return error('capture future failed') }
			if !stream_poll_ready.load() { return NativeVideoRequestPoll{ state: .pending } }
			return NativeVideoRequestPoll{ state: .item, value: [tracked_video_handle(8, &stream_released)] }
		}
		new_local_video_track: fn [track_events, track_released, fail_stage] (name &string, source &NativeHandle) !NativeHandle {
			assert *name == 'screen share'
			assert source.id() == 2
			if fail_stage == 3 { return error('track creation failed') }
			track_events.add(1000)
			return tracked_video_handle(16, &track_released)
		}
	}
}

fn run_video_capture_boundaries(capture_source &NativeHandle, source_ready &arc.Atomic[bool], stream_ready &arc.Atomic[bool], events &arc.Atomic[u64], released &arc.Atomic[u64]) {
	mut task := capture_local_video_track(capture_source, async_video_backend(source_ready, stream_ready, events, released, 0))
	assert (task.poll() or { panic(err) }).state == .pending
	assert task.phase == .video_source
	assert events.load() == 11
	assert released.load() == 0
	source_ready.store(true)
	assert (task.poll() or { panic(err) }).state == .pending
	assert task.phase == .capture_stream
	assert events.load() == 111
	assert released.load() == 1
	stream_ready.store(true)
	result := task.poll() or { panic(err) }
	assert result.state == .item
	assert result.value.len == 1
	assert result.value[0].track.name == 'screen share'
	assert result.value[0].track.native.id() == 16
	assert result.value[0].stream.id() == 8
	assert events.load() == 1111
	assert released.load() == 7
	assert (task.poll() or { panic(err) }).state == .ended
	assert task.capture_source.len == 0 && task.source.len == 0 && task.request.len == 0
}

fn test_video_capture_keeps_both_await_boundaries_and_transfers_owners() {
	source_ready := arc.new_atomic(false)
	stream_ready := arc.new_atomic(false)
	events := arc.new_atomic(u64(0))
	released := arc.new_atomic(u64(0))
	capture_source := tracked_video_handle(32, &released)
	run_video_capture_boundaries(&capture_source, &source_ready, &stream_ready, &events, &released)
	assert released.load() == 31
	assert capture_source.owner.strong_count() == 1
}

fn drop_pending_video_task(capture_source &NativeHandle, backend VideoBackend) {
	mut task := capture_local_video_track(capture_source, backend)
	assert (task.poll() or { panic(err) }).state == .pending
}

fn test_video_capture_drop_cancels_pending_native_request() {
	source_ready := arc.new_atomic(false)
	stream_ready := arc.new_atomic(false)
	events := arc.new_atomic(u64(0))
	released := arc.new_atomic(u64(0))
	capture_source := tracked_video_handle(32, &released)
	drop_pending_video_task(&capture_source, async_video_backend(&source_ready, &stream_ready, &events, &released, 0))
	assert released.load() == 1
	assert capture_source.owner.strong_count() == 1
}

fn test_video_capture_cancel_releases_pending_stream_callback() {
	source_ready := arc.new_atomic(true)
	stream_ready := arc.new_atomic(false)
	events := arc.new_atomic(u64(0))
	released := arc.new_atomic(u64(0))
	capture_source := tracked_video_handle(32, &released)
	mut task := capture_local_video_track(&capture_source, async_video_backend(&source_ready, &stream_ready, &events, &released, 0))
	assert (task.poll() or { panic(err) }).state == .pending
	assert task.phase == .capture_stream
	task.cancel()
	assert released.load() == 7
	assert capture_source.owner.strong_count() == 1
	assert (task.poll() or { panic(err) }).state == .ended
	task.cancel()
	assert released.load() == 7
}

fn test_video_capture_failures_release_request_source_and_completed_stream() {
	for stage in 1 .. 4 {
		source_ready := arc.new_atomic(true)
		stream_ready := arc.new_atomic(true)
		events := arc.new_atomic(u64(0))
		released := arc.new_atomic(u64(0))
		capture_source := tracked_video_handle(32, &released)
		mut task := capture_local_video_track(&capture_source, async_video_backend(&source_ready, &stream_ready, &events, &released, stage))
		task.poll() or {
			assert err.msg().contains('failed')
			assert task.phase == .complete
			expected := match stage {
				1 { u64(1) }
				2 { u64(7) }
				else { u64(15) }
			}
			assert released.load() == expected, 'native release total after failure stage ${stage}'
			assert capture_source.owner.strong_count() == 1
			continue
		}
		assert false
	}
}
