module mediaplayback

import sync.arc

struct VideoStreamFixture {
mut:
	incoming         []VideoFrame
	source_polls     int
	conversion_jobs  []VideoConversionJob
	conversion_ready bool
	conversion_polls int
	pools            []PixelSize
	native_weak      []arc.Weak[NativeLease]
	image_weak       []arc.Weak[RenderImage]
}

struct SharedVideoStreamFixture {
mut:
	state shared VideoStreamFixture
}

fn stream_test_handle(id u64, released &arc.Atomic[u64]) NativeHandle {
	count := released.clone()
	return native_handle(id, fn [count] (value u64) { count.add(value) })
}

fn enqueue_stream_frame(fixture &arc.Arc[SharedVideoStreamFixture], released &arc.Atomic[u64], id u64, width u32, height u32) {
	native := stream_test_handle(id, released)
	weak := native.owner.downgrade()
	state := fixture.get()
	lock state.state {
		state.state.native_weak << weak
		state.state.incoming << VideoFrame{
			buffer: VideoBuffer{
				width:       width
				height:      height
				native:      [native]
				packed_argb: [u8(1), 2, 3, 4, 5, 6, 7, 8]
			}
		}
	}
}

fn close_native_video_stream(fixture &arc.Arc[SharedVideoStreamFixture]) {
	state := fixture.get()
	lock state.state {
		state.state.incoming = []VideoFrame{}
	}
}

fn new_fixture_video_stream(fixture &arc.Arc[SharedVideoStreamFixture], released &arc.Atomic[u64]) NativeHandle {
	owners := fixture.clone()
	count := released.clone()
	return native_handle(8, fn [owners, count] (id u64) {
		close_native_video_stream(&owners)
		count.add(id)
	})
}

fn next_fixture_video_frame(fixture &arc.Arc[SharedVideoStreamFixture]) VideoPoll {
	state := fixture.get()
	lock state.state {
		state.state.source_polls++
		if state.state.incoming.len == 0 { return VideoPoll{ state: .ended } }
		frame := state.state.incoming.pop_left()
		return VideoPoll{ state: .item, frame: frame }
	}
}

fn cancel_fixture_conversion(fixture &arc.Arc[SharedVideoStreamFixture]) {
	state := fixture.get()
	lock state.state {
		state.state.conversion_jobs = []VideoConversionJob{}
	}
}

fn spawn_fixture_conversion(job VideoConversionJob, fixture &arc.Arc[SharedVideoStreamFixture], released &arc.Atomic[u64]) NativeHandle {
	{
		state := fixture.get()
		lock state.state {
			state.state.conversion_jobs << job
		}
	}
	owners := fixture.clone()
	count := released.clone()
	return native_handle(128, fn [owners, count] (id u64) {
		cancel_fixture_conversion(&owners)
		count.add(id)
	})
}

fn poll_fixture_conversion(fixture &arc.Arc[SharedVideoStreamFixture]) RemoteVideoPoll {
	state := fixture.get()
	lock state.state {
		state.state.conversion_polls++
		if !state.state.conversion_ready { return RemoteVideoPoll{ state: .pending } }
		assert state.state.conversion_jobs.len == 1
		job := state.state.conversion_jobs.pop_left()
		frame := job.run() or { return RemoteVideoPoll{ state: .item } }
		// Recording the weak handle must not attempt to lock the same fixture.
		match frame {
			ImageVideoFrame { state.state.image_weak << frame.image.downgrade() }
			else {
				assert false
			}
		}
		return RemoteVideoPoll{ state: .item, frame: frame }
	}
}

fn fixture_create_pool(attributes PoolAttributes, fixture &arc.Arc[SharedVideoStreamFixture], released &arc.Atomic[u64]) NativeHandle {
	state := fixture.get()
	mut id := u64(0)
	lock state.state {
		id = u64(16) << state.state.pools.len
		state.state.pools << PixelSize{ width: attributes.width, height: attributes.height }
	}
	return stream_test_handle(id, released)
}

fn fixture_to_argb(buffer &VideoBuffer, mut pixels []u8, stride u32) ! {
	assert stride == 8 && buffer.width == 2 && buffer.height == 1
	assert pixels.len == 8
	for index, byte in buffer.packed_argb { pixels[index] = byte }
}

fn remote_fixture_backend(fixture &arc.Arc[SharedVideoStreamFixture], released &arc.Atomic[u64], platform NativePlatform) VideoBackend {
	stream_state := fixture.clone()
	next_state := fixture.clone()
	spawn_state := fixture.clone()
	poll_state := fixture.clone()
	pool_state := fixture.clone()
	stream_drops := released.clone()
	conversion_drops := released.clone()
	pool_drops := released.clone()
	return VideoBackend{
		platform:         platform
		new_video_stream: fn [stream_state, stream_drops] (_ &NativeHandle) !NativeHandle {
			return new_fixture_video_stream(&stream_state, &stream_drops)
		}
		next_video_frame: fn [next_state] (_ &NativeHandle) !VideoPoll {
			return next_fixture_video_frame(&next_state)
		}
		spawn_conversion: fn [spawn_state, conversion_drops] (job VideoConversionJob) !NativeHandle {
			return spawn_fixture_conversion(job, &spawn_state, &conversion_drops)
		}
		poll_conversion:  fn [poll_state] (_ &NativeHandle) !RemoteVideoPoll {
			return poll_fixture_conversion(&poll_state)
		}
		create_pool:      fn [pool_state, pool_drops] (attributes PoolAttributes) !NativeHandle {
			return fixture_create_pool(attributes, &pool_state, &pool_drops)
		}
		to_argb:          fixture_to_argb
	}
}

fn stream_test_track() NativeHandle {
	return native_handle(0, fn (_ u64) {})
}

fn set_conversion_ready(fixture &arc.Arc[SharedVideoStreamFixture]) {
	state := fixture.get()
	lock state.state {
		state.state.conversion_ready = true
	}
}

fn assert_native_frame_expired(fixture &arc.Arc[SharedVideoStreamFixture], index int) {
	state := fixture.get()
	rlock state.state {
		assert state.state.native_weak[index].upgrade() == none
	}
}

fn assert_image_frame_expired(fixture &arc.Arc[SharedVideoStreamFixture]) {
	state := fixture.get()
	rlock state.state {
		assert state.state.image_weak.len == 1
		assert state.state.image_weak[0].upgrade() == none
	}
}

fn check_remote_image(result &RemoteVideoPoll) {
	assert result.state == .item
	frame := result.frame or { panic('missing remote image') }
	match frame {
		ImageVideoFrame {
			assert frame.image.get().width == 2 && frame.image.get().height == 1
			assert frame.image.get().pixels == [u8(1), 2, 3, 4, 5, 6, 7, 8]
		}
		else {
			assert false
		}
	}
}

fn consume_remote_image(result RemoteVideoPoll) { check_remote_image(&result) }

fn check_remote_native(result &RemoteVideoPoll, expected u64) {
	assert result.state == .item
	frame := result.frame or { panic('missing native frame') }
	match frame {
		PixelVideoFrame {
			assert frame.pixel_buffer.id() == expected
		}
		else {
			assert false
		}
	}
}

fn consume_remote_native(result RemoteVideoPoll, expected u64) {
	check_remote_native(&result, expected)
}

fn drop_remote_stream(stream RemoteVideoStream) {
	assert stream.stream.id() == 8
}

fn test_remote_conversion_keeps_pending_request_and_transfers_completed_image() {
	fixture := arc.new(SharedVideoStreamFixture{})
	released := arc.new_atomic(u64(0))
	enqueue_stream_frame(&fixture, &released, 1, 2, 1)
	track := stream_test_track()
	mut stream := play_remote_video_track(&track, remote_fixture_backend(&fixture, &released, .other)) or { panic(err) }
	assert (stream.poll_next() or { panic(err) }).state == .pending
	assert (stream.poll_next() or { panic(err) }).state == .pending
	{
		state := fixture.get()
		rlock state.state {
			assert state.state.source_polls == 1 && state.state.conversion_polls == 2
			assert state.state.conversion_jobs.len == 1
		}
	}
	assert released.load() == 0
	set_conversion_ready(&fixture)
	result := stream.poll_next() or { panic(err) }
	assert stream.pending_conversion.len == 0
	assert released.load() == 129
	assert_native_frame_expired(&fixture, 0)
	consume_remote_image(result)
	assert_image_frame_expired(&fixture)
	assert (stream.poll_next() or { panic(err) }).state == .ended
	drop_remote_stream(stream)
	assert released.load() == 137
}

fn test_remote_stream_drop_cancels_conversion_and_releases_its_source_buffer() {
	fixture := arc.new(SharedVideoStreamFixture{})
	released := arc.new_atomic(u64(0))
	enqueue_stream_frame(&fixture, &released, 1, 2, 1)
	track := stream_test_track()
	mut stream := play_remote_video_track(&track, remote_fixture_backend(&fixture, &released, .other)) or { panic(err) }
	assert (stream.poll_next() or { panic(err) }).state == .pending
	assert released.load() == 0
	drop_remote_stream(stream)
	assert released.load() == 137
	assert_native_frame_expired(&fixture, 0)
}

fn test_macos_remote_stream_skips_small_frame_replaces_pools_and_transfers_native_owner() {
	fixture := arc.new(SharedVideoStreamFixture{})
	released := arc.new_atomic(u64(0))
	enqueue_stream_frame(&fixture, &released, 1, 20, 10)
	enqueue_stream_frame(&fixture, &released, 2, 8, 8)
	enqueue_stream_frame(&fixture, &released, 4, 40, 20)
	track := stream_test_track()
	mut stream := play_remote_video_track(&track, remote_fixture_backend(&fixture, &released, .macos)) or { panic(err) }
	first := stream.poll_next() or { panic(err) }
	assert released.load() == 0
	consume_remote_native(first, 1)
	assert released.load() == 1
	assert_native_frame_expired(&fixture, 0)
	second := stream.poll_next() or { panic(err) }
	assert released.load() == 51
	assert_native_frame_expired(&fixture, 1)
	{
		state := fixture.get()
		rlock state.state {
			assert state.state.source_polls == 3
			assert state.state.pools == [PixelSize{ width: 20, height: 10 },
				PixelSize{ width: 8, height: 8 }, PixelSize{ width: 40, height: 20 }]
		}
	}
	consume_remote_native(second, 4)
	assert_native_frame_expired(&fixture, 2)
	assert (stream.poll_next() or { panic(err) }).state == .ended
	drop_remote_stream(stream)
	assert released.load() == 127
}

fn test_remote_pool_failure_skips_frame_and_releases_original_native_owner() {
	fixture := arc.new(SharedVideoStreamFixture{})
	released := arc.new_atomic(u64(0))
	errors := arc.new_atomic(0)
	enqueue_stream_frame(&fixture, &released, 1, 20, 10)
	base := remote_fixture_backend(&fixture, &released, .macos)
	error_count := errors.clone()
	backend := VideoBackend{
		platform:         .macos
		new_video_stream: base.new_video_stream
		next_video_frame: base.next_video_frame
		create_pool:      fn (_ PoolAttributes) !NativeHandle {
			return error('pool creation failed')
		}
		log_error:        fn [error_count] (message string) {
			assert message.contains('pool creation failed')
			error_count.add(1)
		}
	}
	track := stream_test_track()
	mut stream := play_remote_video_track(&track, backend) or { panic(err) }
	assert (stream.poll_next() or { panic(err) }).state == .ended
	assert errors.load() == 1 && released.load() == 1
	assert_native_frame_expired(&fixture, 0)
	drop_remote_stream(stream)
	assert released.load() == 9
}
