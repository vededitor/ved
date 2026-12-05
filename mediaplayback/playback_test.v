module mediaplayback

import sync.arc

fn fake_release(_ u64) {}

fn fake_handle() NativeHandle { return native_handle(1, fake_release) }

fn test_source_queue_shares_owners_and_drops_oldest_after_ten_frames() {
	source := new_audio_mixer_source(7, 100, 1)
	other := source.clone()
	for n in 0 .. 13 {
		source.receive(AudioFrame{ data: [i16(n)], sample_rate: 100, num_channels: 1, samples_per_channel: 1 })
	}
	assert other.ssrc() == 7
	assert other.preferred_sample_rate() == 100
	stats := other.diagnostics.snapshot()
	assert stats.frames_received == 13
	assert stats.frames_dropped == 3
	assert stats.current_queue_depth == 10
	assert stats.maximum_queue_depth == 10
	for n in 3 .. 13 {
		frame := other.get_audio_frame_with_info(100) or { panic('missing frame') }
		assert frame.data == [i16(n)]
		assert frame.samples_per_channel == 1
	}
	assert source.get_audio_frame_with_info(100) == none
	after := source.diagnostics.snapshot()
	assert after.queue_underflows == 1
	assert after.current_queue_depth == 0
	assert after.maximum_queue_depth == 10
}

fn test_owned_frame_clone_and_borrow() {
	first := AudioFrame{ data: [i16(1), 2, 3] }
	second := first.clone()
	assert first.samples().len() == 3
	assert second.data == first.data
}

fn test_frame_channel_drops_full_and_drains_after_close() {
	sender, receiver := new_frame_channel()
	assert sender.try_send(TimestampedFrame{ frame: AudioFrame{ data: [i16(1)] }, captured_at_us: 20 })
	assert sender.try_send(TimestampedFrame{ frame: AudioFrame{ data: [i16(2)] }, captured_at_us: 21 })
	assert !sender.try_send(TimestampedFrame{ frame: AudioFrame{ data: [i16(3)] }, captured_at_us: 22 })
	receiver.close()
	assert !receiver.is_closed()
	item := receiver.receive() or { panic('missing channel item') }
	assert item.captured_at_us == 20
	assert item.frame.data == [i16(1)]
	assert !receiver.is_closed()
	last := receiver.receive() or { panic('missing reserved packet') }
	assert last.frame.data == [i16(2)]
	assert receiver.is_closed()
	assert !sender.try_send(TimestampedFrame{})
}

fn handle_scope(counter &arc.Atomic[int]) {
	retained := counter.clone()
	owner := native_handle(73, fn [retained] (id u64) {
		assert id == 73
		retained.add(1)
	})
	{
		other := owner.clone()
		assert other.id() == 73
		assert owner.owner.strong_count() == 2
	}
	assert owner.owner.strong_count() == 1
}

fn test_native_owner_is_released_once_after_last_clone() {
	counter := arc.new_atomic(0)
	handle_scope(&counter)
	assert counter.load() == 1
}

fn test_speaker_url_encoding_and_ignored_noise_options() {
	speaker := Speaker{ name: 'A B&é', is_staff: true }
	assert speaker.track_name() == 'name=A+B%26%C3%A9&is_staff=true'
	cfg := AudioProcessingConfig{}
	assert cfg.echo_canceller_enabled && cfg.gain_controller2_enabled && cfg.adaptive_digital_enabled
	assert cfg.high_pass_filter_enabled && cfg.noise_suppression_enabled
}

fn fake_mix(_ &NativeHandle, channels u32) ![]i16 {
	assert channels == 2
	return [i16(10), 20, 30, 40]
}

fn fake_remix(_ &NativeHandle, data &[]i16, samples u32, in_channels u32, in_rate u32, out_channels u32, out_rate u32) ![]i16 {
	assert samples > 0 && in_channels > 0 && in_rate > 0 && out_channels > 0 && out_rate > 0
	return data.clone()
}

fn fake_process(_ &NativeHandle, mut data []i16, _ u32, _ u32) ! {
	for mut sample in data { sample += 1 }
}

fn test_output_callback_preserves_remainder_and_refills() {
	backend := AudioBackend{ mix: fake_mix, remix: fake_remix, process_reverse: fake_process }
	mut output := OutputRenderer{ backend: backend, apm: fake_handle(), mixer: fake_handle(), resampler: fake_handle(), config: DeviceConfig{ channels: 2, sample_rate: 200 }, sample_rate: 200 }
	mut first := []i16{len: 3}
	output.render(mut first) or { panic(err) }
	assert first == [i16(11), 21, 31]
	mut next := []i16{len: 6}
	output.render(mut next) or { panic(err) }
	assert next == [i16(41), 11, 21, 31, 41, 11]
	assert output.buffer == [i16(21), 31, 41]
}

fn test_input_callback_packets_fragments_and_uses_capture_timestamp() {
	sender, frames := new_frame_channel()
	mut capture := InputRenderer{ backend: AudioBackend{ remix: fake_remix, process_capture: fake_process }, apm: fake_handle(), resampler: fake_handle(), frames: sender, config: DeviceConfig{ channels: 2, sample_rate: 200 }, sample_rate: 200, num_channels: 2 }
	first := [i16(1), 2]
	capture.capture(&first, 10) or { panic(err) }
	assert frames.receive() == none
	second := [i16(3), 4, 5, 6, 7, 8]
	capture.capture(&second, 20) or { panic(err) }
	item := frames.receive() or { panic('missing captured frame') }
	assert item.frame.data == [i16(2), 3, 4, 5]
	assert item.frame.samples_per_channel == 2
	assert item.captured_at_us == 20
	reserved := frames.receive() or { panic('missing sender-reserved frame') }
	assert reserved.frame.data == [i16(6), 7, 8, 9]
	assert reserved.captured_at_us == 20
	assert frames.receive() == none
	assert capture.buffer.len == 0
}

fn fake_capture(request AudioCaptureRequest) !NativeHandle {
	assert request.frame.get().frame.data == [i16(9)]
	assert request.source.id() == 1
	return fake_handle()
}

fn fake_capture_complete(_ &NativeHandle) !bool { return true }

fn test_transmit_tracks_lag_and_closes_after_draining() {
	sender, frames := new_frame_channel()
	lag := arc.new_atomic(u64(0))
	mut job := TransmitAudioJob{ backend: AudioBackend{ begin_capture_frame: fake_capture, poll_capture_frame: fake_capture_complete }, source: fake_handle(), frames: frames, input_lag_us: lag.clone() }
	assert job.poll(50) == .pending
	assert sender.try_send(TimestampedFrame{ frame: AudioFrame{ data: [i16(9)] }, captured_at_us: 40 })
	assert job.poll(55) == .item
	assert lag.load() == 15
	drop_frame_sender(sender)
	assert job.poll(60) == .ended
}

fn test_device_events_queue_and_noop_stays_pending() {
	events := new_device_events()
	assert property_listener_handler_shim(&events) == 0
	assert property_listener_handler_shim(&events) == 0
	events.close()
	assert events.poll_next() == .item
	assert events.poll_next() == .item
	assert events.poll_next() == .ended
	noop := new_noop_device_listener(true)
	assert noop.poll_next() == .pending
	assert noop.poll_next() == .pending
}

fn test_missing_native_dependencies_fail_explicitly() {
	new_audio_stack(AudioBackend{}) or {
		assert err.msg().contains('adapter is not installed')
		return
	}
	assert false
}

fn fake_argb(buffer &VideoBuffer, mut data []u8, stride u32) ! {
	assert stride == buffer.width * 4
	assert data.len == buffer.packed_argb.len
	for n, byte in buffer.packed_argb { data[n] = byte }
}

fn test_remote_argb_image_owns_bytes_and_preserves_channel_order() {
	pixels := [u8(1), 2, 3, 4, 5, 6, 7, 8]
	frame := video_frame_buffer_from_webrtc(VideoBuffer{ width: 2, height: 1, packed_argb: pixels.clone() }, VideoBackend{ to_argb: fake_argb }) or { panic('missing image') }
	match frame {
		ImageVideoFrame {
			assert frame.image.get().pixels == pixels
			assert frame.image.get().width == 2
		}
		else {
			assert false
		}
	}
}

fn test_screen_yuv_copy_respects_strides_and_owns_storage() {
	source := [u8(1), 2, 3, 0, 4, 5, 6, 0]
	converted := video_frame_buffer_to_webrtc(ScreenCaptureFrame{
		format:             .yuv
		width:              3
		height:             2
		luminance_stride:   4
		chrominance_stride: 4
		luminance_bytes:    source.clone()
		chrominance_bytes:  [
			u8(7),
			8,
			9,
			10,
		]
	}, VideoBackend{}) or { panic('missing nv12') }
	nv := converted.nv12 or { panic('missing planes') }
	assert nv.stride_y == 4 && nv.stride_uv == 4
	assert nv.y == source
	assert nv.uv == [u8(7), 8, 9, 10]
}

fn fake_argb_nv12(data &[]u8, stride u32, mut output Nv12Buffer) ! {
	assert data.len == 16
	assert stride == 8
	output.y = [u8(1), 2, 3, 4]
	output.uv = [u8(5), 6]
}

fn fake_abgr_nv12(data &[]u8, stride u32, mut output Nv12Buffer) ! {
	assert data.len == 16
	assert stride == 8
	output.y = [u8(7), 8, 9, 10]
	output.uv = [u8(11), 12]
}

fn test_packed_capture_dispatches_argb_and_abgr_correctly() {
	backend := VideoBackend{ argb_to_nv12: fake_argb_nv12, abgr_to_nv12: fake_abgr_nv12 }
	first := video_frame_buffer_to_webrtc(ScreenCaptureFrame{ format: .bgrx, width: 2, height: 2, data: []u8{len: 16} }, backend) or { panic('BGRx') }
	second := video_frame_buffer_to_webrtc(ScreenCaptureFrame{ format: .rgbx, width: 2, height: 2, data: []u8{len: 16} }, backend) or { panic('RGBx') }
	assert (first.nv12 or { panic('missing') }).y[0] == 1
	assert (second.nv12 or { panic('missing') }).y[0] == 7
}

fn test_native_pixel_buffer_short_circuit_and_capture_transfer() {
	pool := fake_handle()
	native := fake_handle()
	image := video_frame_buffer_from_webrtc_macos(&pool, VideoBuffer{ width: 20, height: 20, native: [native.clone()] }, VideoBackend{}) or { panic('native image') }
	match image {
		PixelVideoFrame {
			assert image.pixel_buffer.id() == 1
		}
		else {
			assert false
		}
	}
	result := video_frame_buffer_to_webrtc_macos(ScreenCaptureFrame{ format: .native, width: 20, height: 20, native: [native.clone()] }) or { panic('native capture') }
	assert result.native[0].id() == 1
}

fn test_stream_stats_borrow_preserves_shared_counters() {
	source := new_audio_mixer_source(8, 100, 1)
	source.receive(AudioFrame{ data: [i16(4)] })
	stream := AudioStream{ remote_playback_diagnostics: source.diagnostics.clone() }
	first := stream.remote_playback_stats() or { panic('stats') }
	second := stream.remote_playback_stats() or { panic('stats') }
	assert first.frames_received == 1 && second.current_queue_depth == 1
	assert source.diagnostics.snapshot().frames_received == 1
}

fn fake_new_apm(cfg AudioProcessingConfig) !NativeHandle {
	assert cfg.adaptive_digital_enabled
	return fake_handle()
}

fn fake_new_mixer() !NativeHandle { return fake_handle() }

fn fake_spawn_audio(_ AudioTask, _ Priority) !NativeHandle { return fake_handle() }

fn test_output_task_weak_cache_retains_single_shared_task() {
	stack := new_audio_stack(AudioBackend{ new_apm: fake_new_apm, new_mixer: fake_new_mixer, spawn_task: fake_spawn_audio }) or { panic(err) }
	first := stack.start_output(none) or { panic(err) }
	second := stack.start_output('ignored while running') or { panic(err) }
	assert arc.ptr_eq(&first.owner, &second.owner)
	assert first.owner.strong_count() == 2
}

fn fake_device_id(input bool) !u32 {
	assert input
	return 9
}

fn device_scope(counter &arc.Atomic[int]) DeviceEvents {
	retained := counter.clone()
	backend := DeviceBackend{
		platform:          .macos
		default_device_id: fake_device_id
		add_listener:      fn [retained] (id u32, address PropertyAddress, callback DeviceEvents) !NativeHandle {
			assert id in [u32(1), 9]
			assert address.master_element
			if id == 1 {
				assert address.selector == .default_input && address.scope == .global
			} else {
				assert address.selector == .stream_format && address.scope == .input
			}
			callback.notify()
			drop_counter := retained.clone()
			return native_handle(u64(id), fn [drop_counter] (_ u64) { drop_counter.add(1) })
		}
	}
	listener := new_core_audio_device_listener(true, backend) or { panic(err) }
	assert listener.device_id == 9
	assert listener.poll_next() == .item
	assert listener.poll_next() == .item
	return listener.events()
}

fn test_core_audio_listener_unregisters_both_callbacks_on_drop() {
	counter := arc.new_atomic(0)
	events := device_scope(&counter)
	assert counter.load() == 2
	assert events.poll_next() == .ended
}

fn fake_create_pool(attributes PoolAttributes) !NativeHandle {
	assert attributes.width == 20 && attributes.height == 10
	assert attributes.iosurface_core_animation_compatible && attributes.full_range_nv12
	return fake_handle()
}

fn fake_create_pixel(_ &NativeHandle) !NativeHandle { return fake_handle() }

fn fake_lock_pixel(_ &NativeHandle) !Nv12Buffer {
	return new_nv12(20, 10, 24, 24) or { error('planes') }
}

fn fake_i420(source &I420Buffer, mut output Nv12Buffer) ! {
	assert source.stride_y == 20
	assert output.stride_y == 24
	output.y[0] = 7
	output.uv[0] = 8
}

fn fake_unlock_pixel(_ &NativeHandle, output Nv12Buffer) ! {
	assert output.y[0] == 7
	assert output.uv[0] == 8
}

fn test_macos_i420_converts_with_native_destination_strides() {
	backend := VideoBackend{ create_pool: fake_create_pool, create_pixel: fake_create_pixel, lock_pixel: fake_lock_pixel, unlock_pixel: fake_unlock_pixel, i420_to_nv12: fake_i420 }
	pool := create_buffer_pool(20, 10, backend) or { panic(err) }
	frame := video_frame_buffer_from_webrtc_macos(&pool, VideoBuffer{ width: 20, height: 10, i420: I420Buffer{ width: 20, height: 10, stride_y: 20, stride_u: 10, stride_v: 10, y: []u8{len: 200}, u: []u8{len: 50}, v: []u8{len: 50} } }, backend) or { panic('pixel frame') }
	match frame {
		PixelVideoFrame {
			assert frame.pixel_buffer.id() == 1
		}
		else {
			assert false
		}
	}
}

fn numbered_frame(number i16) TimestampedFrame {
	return TimestampedFrame{ frame: AudioFrame{ data: [number] }, captured_at_us: u64(number) }
}

fn drop_frame_sender(sender FrameSender) {
	mut owned := sender
	owned.drop()
	owned.drop()
}

fn drop_frame_receiver(receiver FrameReceiver) {
	mut owned := receiver
	owned.drop()
	owned.drop()
}

fn test_channel_clones_have_independent_reservations_and_wake_fifo() {
	sender, receiver := new_frame_channel()
	other := sender.clone()
	assert sender.try_send(numbered_frame(1))
	assert sender.try_send(numbered_frame(2))
	assert other.try_send(numbered_frame(3))
	assert !sender.try_send(numbered_frame(4))
	assert !other.try_send(numbered_frame(5))
	assert (receiver.receive() or { panic('first') }).frame.data == [i16(1)]
	assert !other.try_send(numbered_frame(5))
	assert sender.try_send(numbered_frame(4))
	assert (receiver.receive() or { panic('second') }).frame.data == [i16(2)]
	assert !sender.try_send(numbered_frame(6))
	assert other.try_send(numbered_frame(5))
	for number in 3 .. 6 {
		assert (receiver.receive() or { panic('reserved') }).frame.data == [i16(number)]
	}
}

fn test_dropped_parked_sender_keeps_its_wakeup_queue_position() {
	sender, receiver := new_frame_channel()
	other := sender.clone()
	assert sender.try_send(numbered_frame(1))
	assert sender.try_send(numbered_frame(2))
	assert other.try_send(numbered_frame(3))
	drop_frame_sender(sender)
	assert (receiver.receive() or { panic('first') }).frame.data == [i16(1)]
	assert !other.try_send(numbered_frame(4))
	assert (receiver.receive() or { panic('second') }).frame.data == [i16(2)]
	assert other.try_send(numbered_frame(4))
}

fn test_last_sender_drop_closes_only_after_queued_packets_drain() {
	sender, receiver := new_frame_channel()
	other := sender.clone()
	assert sender.try_send(numbered_frame(1))
	drop_frame_sender(sender)
	assert !receiver.is_closed()
	assert other.try_send(numbered_frame(2))
	drop_frame_sender(other)
	assert !receiver.is_closed()
	assert (receiver.receive() or { panic('first') }).frame.data == [i16(1)]
	assert !receiver.is_closed()
	assert (receiver.receive() or { panic('second') }).frame.data == [i16(2)]
	assert receiver.is_closed()
	assert receiver.receive() == none
}

fn test_receiver_drop_rejects_sends_and_releases_queued_packets() {
	sender, receiver := new_frame_channel()
	other := sender.clone()
	assert sender.try_send(numbered_frame(1))
	assert sender.try_send(numbered_frame(2))
	drop_frame_receiver(receiver)
	assert !sender.try_send(numbered_frame(3))
	assert !other.try_send(numbered_frame(4))
	state := sender.owner.get()
	rlock state.queue {
		assert state.queue.frames.len == 0
	}
}

fn test_capture_burst_keeps_two_packets_and_drops_later_packets() {
	sender, receiver := new_frame_channel()
	mut capture := InputRenderer{
		backend:      AudioBackend{ remix: fake_remix, process_capture: fake_process }
		apm:          fake_handle()
		resampler:    fake_handle()
		frames:       sender
		config:       DeviceConfig{ channels: 1, sample_rate: 200 }
		sample_rate:  200
		num_channels: 1
	}
	data := [i16(1), 2, 3, 4, 5, 6]
	capture.capture(&data, 99) or { panic(err) }
	first := receiver.receive() or { panic('first burst packet') }
	second := receiver.receive() or { panic('reserved burst packet') }
	assert first.frame.data == [i16(2), 3]
	assert second.frame.data == [i16(4), 5]
	assert first.captured_at_us == 99 && second.captured_at_us == 99
	assert receiver.receive() == none
}

fn failed_input_task_scope(sender FrameSender) {
	mut job := CaptureInputJob{
		backend:      AudioBackend{ devices: DeviceBackend{ platform: .other } }
		apm:          fake_handle()
		frames:       sender
		sample_rate:  48000
		num_channels: 2
	}
	job.capture_input() or {
		assert err.msg().contains('CPAL default-device adapter')
		return
	}
	assert false
}

fn test_capture_task_failure_drops_its_sender_and_receiver_reaches_eof() {
	sender, receiver := new_frame_channel()
	assert sender.try_send(numbered_frame(1))
	failed_input_task_scope(sender)
	assert !receiver.is_closed()
	assert (receiver.receive() or { panic('buffered before failure') }).frame.data == [i16(1)]
	assert receiver.is_closed()
}

fn async_capture_backend(begins &arc.Atomic[int], ready &arc.Atomic[bool], releases &arc.Atomic[int]) AudioBackend {
	begin_count := begins.clone()
	completion := ready.clone()
	release_count := releases.clone()
	return AudioBackend{
		begin_capture_frame: fn [begin_count, release_count] (input AudioCaptureRequest) !NativeHandle {
			check_and_release_capture_request(input)
			id := begin_count.add(1) + 1
			counter := release_count.clone()
			return native_handle(u64(id), fn [counter] (_ u64) { counter.add(1) })
		}
		poll_capture_frame:  fn [completion] (_ &NativeHandle) !bool { return completion.load() }
	}
}

// Moving the request into this named adapter helper makes cleanup explicit for
// anonymous callback parameters on the current upstream ownership compiler.
fn check_and_release_capture_request(input AudioCaptureRequest) {
	assert input.source.id() == 1
	assert input.frame.get().frame.data.len == 1
}

fn test_transmit_waits_for_native_completion_without_dequeuing_next_frame() {
	sender, receiver := new_frame_channel()
	begins := arc.new_atomic(0)
	ready := arc.new_atomic(false)
	releases := arc.new_atomic(0)
	lag := arc.new_atomic(u64(0))
	mut job := TransmitAudioJob{
		backend:      async_capture_backend(&begins, &ready, &releases)
		source:       fake_handle()
		frames:       receiver
		input_lag_us: lag.clone()
	}
	assert sender.try_send(numbered_frame(10))
	assert sender.try_send(numbered_frame(20))
	assert job.poll(100) == .pending
	assert begins.load() == 1 && releases.load() == 0 && lag.load() == 90
	frame_weak := job.pending[0].frame.downgrade()
	assert job.pending[0].frame.get().frame.data == [i16(10)]
	assert job.poll(200) == .pending
	assert begins.load() == 1 && lag.load() == 90
	assert job.pending[0].frame.strong_count() == 1
	ready.store(true)
	assert job.poll(300) == .item
	assert begins.load() == 1 && releases.load() == 1
	assert frame_weak.upgrade() == none
	assert job.poll(350) == .item
	assert begins.load() == 2 && releases.load() == 2 && lag.load() == 330
	drop_frame_sender(sender)
	assert job.poll(400) == .ended
}

fn test_transmit_completion_failure_releases_pending_frame_and_continues() {
	sender, receiver := new_frame_channel()
	begins := arc.new_atomic(0)
	releases := arc.new_atomic(0)
	errors := arc.new_atomic(0)
	complete := arc.new_atomic(false)
	base := async_capture_backend(&begins, &complete, &releases)
	should_fail := complete.clone()
	error_count := errors.clone()
	backend := AudioBackend{
		begin_capture_frame: base.begin_capture_frame
		poll_capture_frame:  fn [should_fail] (_ &NativeHandle) !bool {
			if should_fail.load() { return error('native capture failed') }
			return false
		}
		log_error:           fn [error_count] (message string) {
			assert message == 'native capture failed'
			error_count.add(1)
		}
	}
	mut job := TransmitAudioJob{ backend: backend, source: fake_handle(), frames: receiver, input_lag_us: arc.new_atomic(u64(0)) }
	assert sender.try_send(numbered_frame(1))
	assert sender.try_send(numbered_frame(2))
	assert job.poll(10) == .pending
	frame_weak := job.pending[0].frame.downgrade()
	complete.store(true)
	assert job.poll(20) == .item
	assert releases.load() == 1 && errors.load() == 1
	assert frame_weak.upgrade() == none
	assert job.pending.len == 0
	assert job.poll(30) == .item
	assert begins.load() == 2 && releases.load() == 2 && errors.load() == 2
}

fn test_transmit_begin_failure_logs_error_and_continues_without_pending_request() {
	sender, receiver := new_frame_channel()
	errors := arc.new_atomic(0)
	error_count := errors.clone()
	mut job := TransmitAudioJob{
		backend:      AudioBackend{
			begin_capture_frame: fn (input AudioCaptureRequest) !NativeHandle {
				check_and_release_capture_request(input)
				return error('capture could not start')
			}
			log_error:           fn [error_count] (message string) {
				assert message == 'capture could not start'
				error_count.add(1)
			}
		}
		source:       fake_handle()
		frames:       receiver
		input_lag_us: arc.new_atomic(u64(0))
	}
	assert sender.try_send(numbered_frame(1))
	assert sender.try_send(numbered_frame(2))
	drop_frame_sender(sender)
	assert job.poll(10) == .item
	assert job.pending.len == 0
	assert job.poll(20) == .item
	assert errors.load() == 2
	assert job.poll(30) == .ended
}

fn test_missing_capture_adapter_releases_its_owned_input_before_reporting_error() {
	sender, receiver := new_frame_channel()
	errors := arc.new_atomic(0)
	error_count := errors.clone()
	mut job := TransmitAudioJob{
		backend:      AudioBackend{
			log_error: fn [error_count] (message string) {
				assert message == 'WebRTC capture-frame adapter is not installed'
				error_count.add(1)
			}
		}
		source:       fake_handle()
		frames:       receiver
		input_lag_us: arc.new_atomic(u64(0))
	}
	assert sender.try_send(numbered_frame(1))
	assert job.source.owner.strong_count() == 1
	assert job.poll(10) == .item
	assert job.source.owner.strong_count() == 1
	assert job.pending.len == 0 && errors.load() == 1
}

fn cancelled_transmit_scope(receiver FrameReceiver, begins &arc.Atomic[int], ready &arc.Atomic[bool], releases &arc.Atomic[int]) arc.Weak[TimestampedFrame] {
	mut job := TransmitAudioJob{
		backend:      async_capture_backend(begins, ready, releases)
		source:       fake_handle()
		frames:       receiver
		input_lag_us: arc.new_atomic(u64(0))
	}
	assert job.poll(100) == .pending
	assert job.pending[0].frame.get().frame.data == [i16(1)]
	return job.pending[0].frame.downgrade()
}

fn test_transmit_cancellation_releases_request_frame_and_receiver() {
	sender, receiver := new_frame_channel()
	begins := arc.new_atomic(0)
	ready := arc.new_atomic(false)
	releases := arc.new_atomic(0)
	assert sender.try_send(numbered_frame(1))
	assert sender.try_send(numbered_frame(2))
	frame_weak := cancelled_transmit_scope(receiver, &begins, &ready, &releases)
	assert begins.load() == 1 && releases.load() == 1
	assert frame_weak.upgrade() == none
	assert !sender.try_send(numbered_frame(3))
}
