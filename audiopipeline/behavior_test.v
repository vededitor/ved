module audiopipeline

import sync.arc

struct EchoChain {
	source Object
	inspector ReverseInspector
}

__global (
	audio_next_id = u64(1)
	audio_names = map[u64]string{}
	audio_releases = map[u64]int{}
	audio_callbacks = map[u64]ErrorCallback{}
	audio_mixed = map[u64][]Object{}
	audio_chains = map[u64]EchoChain{}
	audio_mixer_parent = map[u64]u64{}
	audio_device_tasks = []DeviceInitTask{}
	audio_error_polls = []ErrorPoll{}
	audio_logs = []string{}
	audio_last_sink = u64(0)
	audio_loads = 0
	audio_decodes = 0
	audio_reverse = []i16{}
	audio_input_selected = []string{}
	audio_missing_asset = false
	audio_missing_default = false
	audio_host_releases = 0
	audio_open_devices = []string{}
	audio_fail_output = false
)

fn acquire(name &string) u64 {
	id := audio_next_id
	audio_next_id++
	audio_names[id] = name.clone()
	audio_releases[id] = 0
	return id
}
fn named(name string) u64 { return acquire(&name) }
fn native_call(_ &HostLease, request &Request) !Reply {
	match request.op {
		.available_inputs { return Reply{objects: [named('mic-a'), named('mic-b')]} }
		.devices { return Reply{objects: [named('good'), named('badid'), named('baddesc')]} }
		.device_id {
			name := audio_names[request.object]
			if name == 'badid' { return error('unreadable id') }
			return Reply{text: name.clone()}
		}
		.device_description {
			if audio_names[request.object] == 'baddesc' { return error('unreadable description') }
			return Reply{description: DeviceDescription{name: 'Audio Device', supports_input: true, supports_output: true}}
		}
		.find_device {
			found := request.text in ['chosen', 'default', 'mic-b']
			return if found { Reply{found: true, object: named(request.text.clone())} } else { Reply{} }
		}
		.default_input { return Reply{found: !audio_missing_default, object: if audio_missing_default { u64(0) } else { named('mic-default') }} }
		.default_output { return Reply{found: !audio_missing_default, object: if audio_missing_default { u64(0) } else { named('default') }} }
		.input_default_config { return Reply{} }
		.open_test_output { return Reply{object: named('test-sink')} }
		.load_asset {
			audio_loads++
			assert request.text.starts_with('sounds/') && request.text.ends_with('.wav')
			return Reply{found: !audio_missing_asset, bytes: [u8(1), 2, 3]}
		}
		.decode_buffered { audio_decodes++; assert request.bytes == [u8(1), 2, 3]; return Reply{object: named('buffered-source')} }
		.create_mixer { assert request.channels == 2 && request.rate == 48000; return Reply{object: named('output-mixer'), other: named('mixer-source')} }
		.add_zero { assert request.channels == 2 && request.rate == 48000; return Reply{} }
		.sink_mixer {
			id := named('sink-mixer')
			audio_mixer_parent[id] = request.object
			return Reply{object: id}
		}
		.log_on_drop { assert !request.boolean; return Reply{} }
		.reverse_stream { audio_reverse = request.samples.clone(); return Reply{} }
		.release {
			assert request.object in audio_releases
			audio_releases[request.object]++
			assert audio_releases[request.object] == 1
			audio_callbacks.delete(request.object)
			audio_mixed.delete(request.object)
			audio_chains.delete(request.object)
			return Reply{}
		}
	}
}
fn native_input(_ &HostLease, options &InputOptions) !u64 {
	assert options.preferred_sample_rates == [u32(48000), 96000, 144000, 192000]!
	assert options.preferred_channel_counts == [u32(1), 2, 3, 4]!
	assert options.minimum_buffer_size == 512
	audio_input_selected << audio_names[options.device.id()].clone()
	return named('microphone')
}
fn native_output(_ &HostLease, device &Object, callback ErrorCallback) !u64 {
	if audio_fail_output { return error('native stream failure') }
	assert audio_names[device.id()] in ['default', 'chosen']
	audio_open_devices << audio_names[device.id()].clone()
	id := named('sink')
	audio_last_sink = id
	audio_callbacks[id] = callback
	return id
}
fn native_reverse(_ &HostLease, source Object, inspector ReverseInspector) !u64 {
	mut samples := []f32{len: buffer_size}
	samples[0] = -1
	samples[1] = 0
	samples[2] = 0.5
	samples[3] = 1
	inspector.inspect_buffer(&samples)
	id := named('echo-source')
	audio_chains[id] = EchoChain{source: source, inspector: inspector}
	return id
}
fn add_source(_ &HostLease, mixer &Object, source Object) {
	id := audio_mixer_parent[mixer.id()] or { mixer.id() }
	if id !in audio_mixed { audio_mixed[id] = []Object{} }
	audio_mixed[id] << source
}
fn queue_devices(_ &HostLease, task DeviceInitTask) { audio_device_tasks << task }
fn queue_error(_ &HostLease, poll ErrorPoll) { audio_error_polls << poll }
fn log_audio(_ &HostLease, message &string) { audio_logs << message.clone() }
fn release_host(_ u64) { audio_host_releases++ }
fn fixture_backend(windows bool) Backend {
	return Backend{owner: arc.new(HostLease{id: 10, release: release_host}), is_windows: windows, invoke: native_call, open_input: native_input, open_output: native_output, wrap_reverse: native_reverse, add_source: add_source, spawn_devices: queue_devices, spawn_error: queue_error, log: log_audio}
}
fn fixture_app() App {
	backend := fixture_backend(false)
	echo := object(&backend, named('echo'), .echo)
	return new_app(backend, echo)
}
fn callback() ErrorCallback { return audio_callbacks[audio_last_sink].clone() }
fn flush_errors() { for audio_error_polls.len > 0 { audio_error_polls.pop_left().run() } }
fn flush_devices() { for audio_device_tasks.len > 0 { audio_device_tasks.pop_left().discover().publish() } }

fn test_devices_and_configuration() {
	app := fixture_app()
	init(&app)
	ensure_devices_initialized(&app)
	ensure_devices_initialized(&app)
	assert audio_device_tasks.len == 1 && app.available_devices().devices.len == 0
	flush_devices()
	available := app.available_devices()
	assert available.devices.len == 1
	assert available.devices[0].str() == 'Audio Device (good)'
	id := 'good'
	assert available.devices[0].matches(&id, true)
	assert available.devices[0].matches(&id, false)
	assert app.refresh_count() == 1
	backend := fixture_backend(false)
	microphone := open_input_stream('mic-b', &backend) or { panic(err) }
	assert microphone.id() != 0 && audio_input_selected.last() == 'mic-b'
	fallback := open_input_stream('missing', &backend) or { panic(err) }
	assert fallback.id() != 0 && audio_input_selected.last() == 'mic-default'
	chosen := 'chosen'.to_owned()
	missing := 'missing'.to_owned()
	selected := resolve_device(&chosen, false, &backend) or { panic(err) }
	assert audio_names[selected.id()] == 'chosen'
	default_output := resolve_device(&missing, false, &backend) or { panic(err) }
	assert chosen == 'chosen' && missing == 'missing'
	assert audio_names[default_output.id()] == 'default'
	windows := fixture_backend(true)
	concrete := resolve_device(none, false, &windows) or { panic(err) }
	assert audio_names[concrete.id()] == 'default'
	test_output := open_test_output(none, &backend) or { panic(err) }
	assert audio_names[test_output.id()] == 'test-sink'
	audio_missing_default = true
	mut failed := false
	resolve_device(none, true, &backend) or { failed = err.msg() == 'no audio input device available' }
	assert failed
	audio_missing_default = false
}

fn test_cache_echo_and_stream_error_lifecycle() {
	audio_loads = 0
	audio_decodes = 0
	app := fixture_app()
	app.set_output_device('chosen')
	play_sound(.joined, &app)
	assert app.has_output() && app.has_error_task()
	assert audio_loads == 1 && audio_decodes == 1
	assert audio_reverse[..4] == [i16(-32768), 0, 16384, 32767]
	play_sound(.joined, &app)
	assert audio_loads == 1 && audio_decodes == 1
	play_sound(.agent_done, &app)
	assert audio_loads == 2 && audio_decodes == 2
	stream_callback := callback()
	for kind in [ErrorKind.xrun, .device_changed, .realtime_denied] {
		stream_callback.call(AudioError{kind: kind, message: 'recoverable'})
		flush_errors()
		assert app.has_error_task()
	}
	stream_callback.call(AudioError{kind: .device_not_available, message: 'disconnected'})
	stream_callback.call(AudioError{kind: .backend_error, message: 'duplicate'})
	assert audio_error_polls.len == 1
	flush_errors()
	assert !app.has_output() && !app.has_error_task()
	assert audio_logs.any(it == 'Audio output stream failed: disconnected')
	play_sound(.joined, &app)
	assert audio_loads == 2 && audio_decodes == 2
	assert audio_open_devices.last() == 'chosen'
	end_call(&app)
	audio_missing_asset = true
	play_sound(.mute, &app)
	assert !app.has_output()
	assert audio_logs.any(it == 'No asset available for path sounds/mute.wav')
	audio_missing_asset = false
}

fn test_cancelled_callbacks_do_not_close_new_output() {
	for error_before_close in [false, true] {
		app := fixture_app()
		play_sound(.joined, &app)
		old_callback := callback()
		if error_before_close { old_callback.call(AudioError{kind: .device_not_available}) }
		end_call(&app)
		play_sound(.joined, &app)
		current_callback := callback()
		old_callback.call(AudioError{kind: .device_not_available})
		flush_errors()
		assert app.has_output() && app.has_error_task()
		current_callback.call(AudioError{kind: .stream_invalidated})
		flush_errors()
		assert !app.has_output() && !app.has_error_task()
	}
}

fn lifetime_scope() arc.Weak[HostLease] {
	backend := fixture_backend(false)
	weak := backend.owner.downgrade()
	echo := object(&backend, named('echo'), .echo)
	app := new_app(backend, echo)
	play_sound(.joined, &app)
	end_call(&app)
	return weak
}
fn test_owned_native_handles_release_after_scope() {
	first := audio_next_id
	weak := lifetime_scope()
	assert weak.upgrade() == none
	for id in first .. audio_next_id { assert audio_releases[id] == 1 }
}

fn install_handler(app &App) ErrorCallback {
	mut pair := output_error_handler(app)
	task := pair.take_task()
	callback_owner := pair.callback.clone()
	pair.callback.drop()
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	state.audio.output_error_task << task
	state.lock.inner.unlock()
	return callback_owner
}
fn test_dropped_sender_and_failed_stream() {
	app := fixture_app()
	{
		callback_owner := install_handler(&app)
		callback_owner.call(AudioError{kind: .xrun})
	}
	flush_errors()
	assert app.has_error_task()
	end_call(&app)
	audio_fail_output = true
	play_sound(.joined, &app)
	assert !app.has_output() && !app.has_error_task()
	assert audio_logs.any(it.contains('Could not get output mixer: Could not open output stream: native stream failure'))
	audio_fail_output = false
}
