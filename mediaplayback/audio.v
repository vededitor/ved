// SPDX-License-Identifier: GPL-3.0-or-later
module mediaplayback

import sync.arc

pub struct AudioProcessingConfig {
pub:
	echo_canceller_enabled    bool = true
	gain_controller2_enabled  bool = true
	adaptive_digital_enabled  bool = true
	high_pass_filter_enabled  bool = true
	noise_suppression_enabled bool = true
}

pub struct DeviceConfig {
pub:
	channels      u32
	sample_rate   u32
	sample_format string
}

pub struct DeviceSelection {
pub:
	device NativeHandle @[required]
	config DeviceConfig
}

pub enum Priority {
	normal
	realtime_audio
}

// Missing CPAL/WebRTC/executor operations. The scheduler owns AudioTask until
// completion or cancellation; stream leases own renderer callbacks. Native APM
// and mixer implementations synchronize their shared state as Arc<Mutex<_>> did.
// No adapter may retain a borrowed argument after returning.
pub struct AudioBackend {
pub:
	devices               DeviceBackend
	new_apm               fn (AudioProcessingConfig) !NativeHandle                   = missing_new_apm
	new_mixer             fn () !NativeHandle                                        = missing_new_mixer
	new_resampler         fn () !NativeHandle                                        = missing_new_resampler
	add_source            fn (&NativeHandle, AudioMixerSource) !                     = missing_add_source
	remove_source         fn (&NativeHandle, int)                                    = missing_remove_source
	mix                   fn (&NativeHandle, u32) ![]i16                             = missing_mix
	remix                 fn (&NativeHandle, &[]i16, u32, u32, u32, u32, u32) ![]i16 = missing_remix
	process_reverse       fn (&NativeHandle, mut []i16, u32, u32) !                  = missing_process
	process_capture       fn (&NativeHandle, mut []i16, u32, u32) !                  = missing_process
	new_audio_stream      fn (&NativeHandle, u32, u32) !NativeHandle                 = missing_audio_stream
	next_audio_frame      fn (&NativeHandle) !AudioPoll             = missing_audio_poll
	new_audio_source      fn (u32, u32, u32) !NativeHandle          = missing_audio_source
	new_local_audio_track fn (&string, &NativeHandle) !NativeHandle = missing_audio_track
	begin_capture_frame   fn (AudioCaptureRequest) !NativeHandle    = missing_begin_capture_frame
	poll_capture_frame    fn (&NativeHandle) !bool                  = missing_poll_capture_frame
	spawn_task            fn (AudioTask, Priority) !NativeHandle    = missing_spawn_task
	default_device        fn (bool, ?string) !DeviceSelection       = missing_audio_device
	build_output          fn (NativeHandle, DeviceConfig, OutputRenderer, int) !NativeHandle = missing_build_output
	build_input           fn (NativeHandle, DeviceConfig, InputRenderer, int) !NativeHandle  = missing_build_input
	play_stream           fn (&NativeHandle) !       = missing_play_stream
	prevent_app_nap       fn (string) !NativeHandle  = missing_app_nap
	device_description    fn (&NativeHandle) !string = missing_device_description
	log_error             fn (string)                = default_log_error
}

fn missing_new_apm(_ AudioProcessingConfig) !NativeHandle {
	return error('WebRTC audio processing adapter is not installed')
}

fn missing_new_mixer() !NativeHandle { return error('WebRTC audio mixer adapter is not installed') }

fn missing_new_resampler() !NativeHandle {
	return error('WebRTC audio resampler adapter is not installed')
}

fn missing_add_source(_ &NativeHandle, _ AudioMixerSource) ! {
	return error('WebRTC mixer source adapter is not installed')
}

fn missing_remove_source(_ &NativeHandle, _ int) {
	default_log_error('WebRTC mixer remove-source adapter is not installed')
}

fn missing_mix(_ &NativeHandle, _ u32) ![]i16 {
	return error('WebRTC audio mixer adapter is not installed')
}

fn missing_remix(_ &NativeHandle, _ &[]i16, _ u32, _ u32, _ u32, _ u32, _ u32) ![]i16 {
	return error('WebRTC resampling adapter is not installed')
}

fn missing_process(_ &NativeHandle, mut samples []i16, _ u32, _ u32) ! {
	_ = samples.len
	return error('WebRTC APM adapter is not installed')
}

fn missing_audio_stream(_ &NativeHandle, _ u32, _ u32) !NativeHandle {
	return error('WebRTC native audio stream adapter is not installed')
}

fn missing_audio_poll(_ &NativeHandle) !AudioPoll {
	return error('WebRTC audio polling adapter is not installed')
}

fn missing_audio_source(_ u32, _ u32, _ u32) !NativeHandle {
	return error('WebRTC native audio source adapter is not installed')
}

fn missing_audio_track(_ &string, _ &NativeHandle) !NativeHandle {
	return error('LiveKit audio track adapter is not installed')
}

fn missing_begin_capture_frame(request AudioCaptureRequest) !NativeHandle {
	_ = request.frame.get().captured_at_us
	return error('WebRTC capture-frame adapter is not installed')
}

fn missing_poll_capture_frame(_ &NativeHandle) !bool {
	return error('WebRTC capture-frame completion adapter is not installed')
}

fn missing_spawn_task(_ AudioTask, _ Priority) !NativeHandle {
	return error('BackgroundExecutor audio task adapter is not installed')
}

fn missing_audio_device(_ bool, _ ?string) !DeviceSelection {
	return error('CPAL default-device adapter is not installed')
}

fn missing_build_output(_ NativeHandle, _ DeviceConfig, _ OutputRenderer, _ int) !NativeHandle {
	return error('CPAL output-stream adapter is not installed')
}

fn missing_build_input(_ NativeHandle, _ DeviceConfig, _ InputRenderer, _ int) !NativeHandle {
	return error('CPAL input-stream adapter is not installed')
}

fn missing_play_stream(_ &NativeHandle) ! {
	return error('CPAL stream play adapter is not installed')
}

fn missing_app_nap(_ string) !NativeHandle {
	return error('BackgroundExecutor App Nap adapter is not installed')
}

fn missing_device_description(_ &NativeHandle) !string {
	return error('CPAL device-description adapter is not installed')
}

struct OutputTaskSlot {
mut:
	task ?arc.Weak[NativeLease]
}

pub struct AudioStack {
	backend   AudioBackend
	apm       NativeHandle    @[required]
	mixer     NativeHandle    @[required]
	next_ssrc arc.Atomic[int] @[required]
mut:
	output_task shared OutputTaskSlot
}

pub fn new_audio_stack(backend AudioBackend) !AudioStack {
	// AGC2's `adaptive_digital` is what actually levels speech toward a target;
	// the `gain_controller2.enabled` master switch alone leaves it off, which
	// historically meant capture was effectively unleveled. Defaults match
	// what Chrome/Meet ship with -- in particular `max_gain_db = 50` paired
	// with `max_output_noise_level_dbfs = -50`, which lets the AGC reach
	// very quiet talkers while the noise-level estimator backs off before
	// boosting amplifies the noise floor.
	apm := backend.new_apm(AudioProcessingConfig{})!
	mixer := backend.new_mixer()!
	return AudioStack{ backend: backend, apm: apm, mixer: mixer, next_ssrc: arc.new_atomic(1) }
}

pub fn (stack &AudioStack) start_output(output_audio_device ?string) !NativeHandle {
	lock stack.output_task {
		if weak := stack.output_task.task {
			if owner := weak.upgrade() { return NativeHandle{ owner: owner } }
		}
		task := stack.backend.spawn_task(OutputJob{ backend: stack.backend, apm: stack.apm.clone(), mixer: stack.mixer.clone(), sample_rate: sample_rate, output_audio_device: output_audio_device }, .normal)!
		stack.output_task.task = task.owner.downgrade()
		return task
	}
}

struct MixerRemoval implements Drop {
	backend AudioBackend
	ssrc    int
mut:
	mixer NativeHandle @[required]
}

fn (mut removal MixerRemoval) drop() {
	removal.backend.remove_source(&removal.mixer, removal.ssrc)
	removal.mixer.owner.drop()
}

pub struct AudioStream implements Drop {
mut:
	removal                     ?MixerRemoval
	tasks                       []NativeHandle
	remote_playback_diagnostics ?RemoteAudioPlaybackCounters
}

fn (mut stream AudioStream) drop() {
	stream.removal = none
	for mut task in stream.tasks { task.owner.drop() }
	stream.tasks.clear()
	stream.remote_playback_diagnostics = none
}

pub fn (stream &AudioStream) remote_playback_stats() ?RemoteAudioPlaybackStats {
	if diagnostics := stream.remote_playback_diagnostics { return diagnostics.snapshot() }
	return none
}

pub fn (stack &AudioStack) play_remote_audio_track(track &NativeHandle, output_audio_device ?string) !AudioStream {
	output_task := stack.start_output(output_audio_device)!
	source := new_audio_mixer_source(stack.next_ssrc.add(1), sample_rate, channel_count)
	stack.backend.add_source(&stack.mixer, source.clone())!
	removal := MixerRemoval{ backend: stack.backend, ssrc: source.ssrc(), mixer: stack.mixer.clone() }
	stream := stack.backend.new_audio_stream(track, source.sample_rate, source.num_channels)!
	receive_task := stack.backend.spawn_task(ReceiveAudioJob{ backend: stack.backend, stream: stream, source: source.clone() }, .realtime_audio)!
	return AudioStream{ removal: removal, tasks: [receive_task, output_task], remote_playback_diagnostics: source.diagnostics.clone() }
}

pub struct LocalAudioTrack {
pub:
	name   string
	native NativeHandle @[required]
}

pub struct MicrophoneCapture {
pub:
	track        LocalAudioTrack
	stream       AudioStream
	input_lag_us arc.Atomic[u64] @[required]
}

pub fn (stack &AudioStack) capture_local_microphone_track(user_name string, is_staff bool, input_audio_device ?string) !MicrophoneCapture {
	// n.b. this struct's options are always ignored, noise cancellation is provided by apm.
	source := stack.backend.new_audio_source(sample_rate, channel_count, 10)!
	speaker := Speaker{ name: user_name, is_staff: is_staff }
	track_name := speaker.track_name()
	track := stack.backend.new_local_audio_track(&track_name, &source)!
	input_lag_us := arc.new_atomic(u64(0))
	frame_tx, frame_rx := new_frame_channel()
	transmit_task := stack.backend.spawn_task(TransmitAudioJob{ backend: stack.backend, source: source, frames: frame_rx, input_lag_us: input_lag_us.clone() }, .realtime_audio)!
	capture_task := stack.backend.spawn_task(CaptureInputJob{
		backend:            stack.backend
		apm:                stack.apm.clone()
		frames:             frame_tx
		sample_rate:        sample_rate // TODO(audio): was legacy removed for now
		num_channels:       channel_count
		input_audio_device: input_audio_device
	}, .normal)!
	return MicrophoneCapture{
		track:        LocalAudioTrack{ name: track_name, native: track }
		stream:       AudioStream{
			tasks: [
				transmit_task,
				capture_task,
			]
		}
		input_lag_us: input_lag_us
	}
}

pub struct ReceiveAudioJob {
	backend AudioBackend
	stream  NativeHandle     @[required]
	source  AudioMixerSource @[required]
}

pub fn (job &ReceiveAudioJob) poll() !PollState {
	poll := job.backend.next_audio_frame(&job.stream)!
	if poll.state == .item {
		frame := poll.frame or { return error('audio stream yielded an item without a frame') }
		job.source.receive(frame)
	}
	return poll.state
}

// The native future receives owners for both source and packet. Its lease must
// cancel native work before releasing those owners if the transmitter is dropped.
pub struct AudioCaptureRequest {
pub:
	source NativeHandle              @[required]
	frame  arc.Arc[TimestampedFrame] @[required]
}

struct PendingAudioCapture {
	request NativeHandle              @[required]
	frame   arc.Arc[TimestampedFrame] @[required]
}

pub struct TransmitAudioJob {
	backend      AudioBackend
	source       NativeHandle    @[required]
	frames       FrameReceiver   @[required]
	input_lag_us arc.Atomic[u64] @[required]
mut:
	pending []PendingAudioCapture
}

pub fn (mut job TransmitAudioJob) poll(now_us u64) PollState {
	if job.pending.len == 0 {
		timestamped := job.frames.receive() or {
			return if job.frames.is_closed() { PollState.ended } else { PollState.pending }
		}
		job.input_lag_us.store(now_us - timestamped.captured_at_us)
		frame := arc.new(timestamped)
		request := job.backend.begin_capture_frame(AudioCaptureRequest{ source: job.source.clone(), frame: frame.clone() }) or {
			job.backend.log_error(err.msg())
			return .item
		}
		job.pending << PendingAudioCapture{ request: request, frame: frame }
	}
	complete := job.backend.poll_capture_frame(&job.pending[0].request) or {
		job.pending = []PendingAudioCapture{}
		job.backend.log_error(err.msg())
		return .item
	}
	if !complete { return .pending }
	job.pending = []PendingAudioCapture{}
	return .item
}

pub struct OutputRenderer {
pub:
	backend     AudioBackend
	apm         NativeHandle @[required]
	mixer       NativeHandle @[required]
	resampler   NativeHandle @[required]
	config      DeviceConfig
	sample_rate u32
mut:
	buffer []i16
}

pub fn (mut renderer OutputRenderer) render(mut data []i16) ! {
	mut cursor := 0
	for cursor < data.len {
		available := data.len - cursor
		if available <= renderer.buffer.len {
			for ix in 0 .. available { data[cursor + ix] = renderer.buffer[ix] }
			renderer.buffer = renderer.buffer[available..].clone()
			return
		}
		if renderer.buffer.len > 0 {
			for ix, sample in renderer.buffer { data[cursor + ix] = sample }
			cursor += renderer.buffer.len
		}
		mixed := renderer.backend.mix(&renderer.mixer, renderer.config.channels)!
		// We need to assume output number of channels as otherwise we will
		// crash in process_reverse_stream otherwise as livekit's audio resampler
		// does not seem to support non-matching channel counts.
		// NOTE: you can verify this by debug printing buf.len() after this stage.
		// For 2->4 channel upmix, we should see buf.len=1920, buf we get only 960.
		renderer.buffer = renderer.backend.remix(&renderer.resampler, &mixed, renderer.sample_rate / 100,
			renderer.config.channels, renderer.sample_rate, renderer.config.channels, renderer.config.sample_rate)!
		renderer.backend.process_reverse(&renderer.apm, mut renderer.buffer, renderer.config.sample_rate, renderer.config.channels) or {}
		if renderer.buffer.len == 0 { return error('resampler returned an empty output block') }
	}
}

pub struct InputRenderer {
pub:
	backend      AudioBackend
	apm          NativeHandle @[required]
	resampler    NativeHandle @[required]
	frames       FrameSender  @[required]
	config       DeviceConfig
	sample_rate  u32
	num_channels u32
mut:
	buffer []i16
}

// get_sample_data is the external CPAL conversion boundary. This takes its i16
// samples and preserves the source callback's exact 10 ms packetization.
pub fn (mut renderer InputRenderer) capture(data &[]i16, captured_at_us u64) ! {
	ten_ms_buffer_size := int(renderer.config.channels * renderer.config.sample_rate / 100)
	if ten_ms_buffer_size <= 0 { return error('audio configuration has an empty 10 ms buffer') }
	mut cursor := 0
	for cursor < data.len {
		remainder := int_min(ten_ms_buffer_size - renderer.buffer.len, data.len - cursor)
		renderer.buffer << data[cursor..cursor + remainder]
		cursor += remainder
		if renderer.buffer.len == ten_ms_buffer_size {
			mut sampled := renderer.backend.remix(&renderer.resampler, &renderer.buffer, renderer.config.sample_rate / 100,
				renderer.config.channels, renderer.config.sample_rate, renderer.num_channels, renderer.sample_rate)!
			renderer.backend.process_capture(&renderer.apm, mut sampled, renderer.sample_rate, renderer.num_channels) or { renderer.backend.log_error(err.msg()) }
			renderer.buffer.clear()
			renderer.frames.try_send(TimestampedFrame{
				frame:          AudioFrame{
					data:                sampled
					sample_rate:         renderer.sample_rate
					num_channels:        renderer.num_channels
					samples_per_channel: renderer.sample_rate / 100
				}
				captured_at_us: captured_at_us
			})
		}
	}
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

pub struct OutputJob {
	backend             AudioBackend
	apm                 NativeHandle @[required]
	mixer               NativeHandle @[required]
	sample_rate         u32
	output_audio_device ?string
mut:
	app_nap_guard ?NativeHandle
	listener      ?DeviceChangeListener
	stream        ?NativeHandle
}

pub fn (mut job OutputJob) play_output() !PollState {
	if job.app_nap_guard == none {
		job.app_nap_guard = job.backend.prevent_app_nap('Audio playback in progress')!
	}
	if listener := job.listener {
		if listener.poll_next() == .pending { return .pending }
		job.stream = none
		job.listener = none
	}
	listener := new_device_change_listener(false, job.backend.devices)!
	selected := job.backend.default_device(false, job.output_audio_device)!
	resampler := job.backend.new_resampler()!
	renderer := OutputRenderer{ backend: job.backend, apm: job.apm.clone(), mixer: job.mixer.clone(), resampler: resampler, config: selected.config, sample_rate: job.sample_rate }
	job.listener = listener
	stream := job.backend.build_output(selected.device, selected.config, renderer, 100) or {
		job.backend.log_error(err.msg())
		return .pending
	}
	job.backend.play_stream(&stream) or { job.backend.log_error(err.msg()) }
	// Block forever to keep the output stream alive
	// The scheduler owns this state until a device event or cancellation.
	job.stream = stream
	return .pending
}

pub struct CaptureInputJob {
	backend            AudioBackend
	apm                NativeHandle @[required]
	frames             FrameSender  @[required]
	sample_rate        u32
	num_channels       u32
	input_audio_device ?string
mut:
	listener ?DeviceChangeListener
	stream   ?NativeHandle
}

pub fn (mut job CaptureInputJob) capture_input() !PollState {
	if listener := job.listener {
		if listener.poll_next() == .pending { return .pending }
		job.stream = none
		job.listener = none
	}
	listener := new_device_change_listener(true, job.backend.devices)!
	selected := job.backend.default_device(true, job.input_audio_device)!
	_ := job.backend.device_description(&selected.device) or { '<unknown>' }
	resampler := job.backend.new_resampler()!
	renderer := InputRenderer{ backend: job.backend, apm: job.apm.clone(), resampler: resampler, frames: job.frames.clone(), config: selected.config, sample_rate: job.sample_rate, num_channels: job.num_channels }
	job.listener = listener
	stream := job.backend.build_input(selected.device, selected.config, renderer, 100) or {
		job.backend.log_error('failed to build input stream: ' + err.msg())
		return .pending
	}
	job.backend.play_stream(&stream) or {
		job.backend.log_error(err.msg())
		return .pending
	}
	// Keep the thread alive and holding onto the `stream`
	job.stream = stream
	return .pending
}

pub type AudioTask = CaptureInputJob | OutputJob | ReceiveAudioJob | TransmitAudioJob

pub fn (mut task AudioTask) poll(now_us u64) !PollState {
	return match mut task {
		CaptureInputJob { task.capture_input()! }
		OutputJob { task.play_output()! }
		ReceiveAudioJob { task.poll()! }
		TransmitAudioJob { task.poll(now_us) }
	}
}
