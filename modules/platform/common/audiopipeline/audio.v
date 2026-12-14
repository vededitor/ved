// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/audio/src/audio_pipeline.rs.
module audiopipeline

import sync
import sync.arc

// Verified against the adjacent audio.rs at the same source revision.
pub const sample_rate = u32(48000)
pub const channel_count = u32(2)
// echo canceller and livekit want 10ms of audio.
pub const buffer_size = int(sample_rate / 100 * channel_count)

pub enum Sound { joined guest_joined leave mute unmute start_screenshare stop_screenshare agent_done }
pub fn (sound Sound) file() string {
	return match sound {
		.joined { 'joined_call' }
		.guest_joined { 'guest_joined_call' }
		.leave { 'leave_call' }
		.mute { 'mute' }
		.unmute { 'unmute' }
		.start_screenshare { 'start_screenshare' }
		.stop_screenshare { 'stop_screenshare' }
		.agent_done { 'agent_done' }
	}
}
pub enum Operation { available_inputs devices device_id device_description find_device default_input default_output input_default_config open_test_output load_asset decode_buffered create_mixer add_zero sink_mixer log_on_drop reverse_stream release }
pub enum ObjectKind { device microphone sink mixer source echo }
pub enum ErrorKind { xrun device_changed realtime_denied device_not_available stream_invalidated backend_error other }
pub struct AudioError {
pub:
	kind ErrorKind
	message string
}
pub struct DeviceDescription implements IClone {
pub:
	name string
	supports_input bool
	supports_output bool
}
pub struct AudioDeviceInfo implements IClone {
pub:
	id string
	desc DeviceDescription
}
pub fn (info &AudioDeviceInfo) matches_input(is_input bool) bool { return if is_input { info.desc.supports_input } else { info.desc.supports_output } }
pub fn (info &AudioDeviceInfo) matches(id &string, is_input bool) bool { return info.id == *id && info.matches_input(is_input) }
pub fn (info &AudioDeviceInfo) str() string { return '${info.desc.name} (${info.id})' }
pub struct AvailableAudioDevices implements IClone {
pub:
	devices []AudioDeviceInfo
}

pub struct Request {
pub:
	op Operation
	object u64
	text string
	bytes []u8
	samples []i16
	channels u32
	rate u32
	boolean bool
	kind ObjectKind
}
pub struct Reply {
pub:
	object u64
	other u64
	objects []u64
	text string
	description DeviceDescription
	bytes []u8
	found bool
}
pub struct HostLease implements Drop {
pub:
	id u64
	release fn (u64) = noop_release
}
fn noop_release(_ u64) {}
fn (mut lease HostLease) drop() { lease.release(lease.id) }

pub struct Backend implements IClone {
pub:
	owner arc.Arc[HostLease]
	is_windows bool
	debug_audio bool
	invoke fn (&HostLease, &Request) !Reply = unavailable
	open_input fn (&HostLease, &InputOptions) !u64 = unavailable_input
	open_output fn (&HostLease, &Object, ErrorCallback) !u64 = unavailable_output
	wrap_reverse fn (&HostLease, Object, ReverseInspector) !u64 = unavailable_reverse
	add_source fn (&HostLease, &Object, Object) = unavailable_add
	spawn_devices fn (&HostLease, DeviceInitTask) = unavailable_devices
	spawn_error fn (&HostLease, ErrorPoll) = unavailable_error
	log fn (&HostLease, &string) = noop_log
}
fn unavailable(_ &HostLease, _ &Request) !Reply { return error('CPAL/rodio adapter is not installed') }
fn unavailable_input(_ &HostLease, _ &InputOptions) !u64 { return error('microphone adapter is not installed') }
fn unavailable_output(_ &HostLease, _ &Object, _ ErrorCallback) !u64 { return error('output stream adapter is not installed') }
fn unavailable_reverse(_ &HostLease, _ Object, _ ReverseInspector) !u64 { return error('echo source adapter is not installed') }
fn unavailable_add(_ &HostLease, _ &Object, _ Object) { panic('mixer adapter is not installed') }
fn unavailable_devices(_ &HostLease, _ DeviceInitTask) { panic('background device executor is not installed') }
fn unavailable_error(_ &HostLease, _ ErrorPoll) { panic('foreground audio error executor is not installed') }
fn noop_log(_ &HostLease, _ &string) {}
fn (backend &Backend) call(request Request) !Reply { return backend.invoke(backend.owner.get(), &request) }
fn (backend &Backend) log_message(message &string) { backend.log(backend.owner.get(), message) }

struct NativeResource implements Drop {
mut:
	backend Backend
	id u64
	kind ObjectKind
}
fn (mut resource NativeResource) drop() {
	resource.backend.call(Request{op: .release, object: resource.id, kind: resource.kind}) or {}
	resource.backend.owner.drop()
}
pub struct Object implements IClone {
	owner arc.Arc[NativeResource]
}
pub fn object(backend &Backend, id u64, kind ObjectKind) Object { return Object{owner: arc.new(NativeResource{backend: backend.clone(), id: id, kind: kind})} }
pub fn (value &Object) id() u64 { return value.owner.get().id }

struct MutexOwner implements Drop {
mut:
	inner sync.Mutex
}
fn (mut mutex MutexOwner) drop() { mutex.inner.destroy() }

pub struct Audio {
mut:
	output []Output
	output_error_task []ErrorTask
	echo_canceller Object
	source_cache map[Sound]Object
}
pub struct Output {
pub:
	sink Object
	mixer Object
}
struct AppState {
mut:
	lock MutexOwner
	audio Audio
	output_audio_device []string
	devices_initialized bool
	available AvailableAudioDevices
	refreshes int
}
pub struct App implements IClone {
	state arc.Arc[AppState]
	backend Backend
}
pub fn new_app(backend Backend, echo_canceller Object) App { return App{backend: backend, state: arc.new(AppState{audio: Audio{echo_canceller: echo_canceller}})} }
pub fn init(_ &App) {}

pub fn (app &App) set_output_device(device ?string) {
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	defer { state.lock.inner.unlock() }
	state.output_audio_device.clear()
	if id := device { state.output_audio_device << id }
}
pub fn (app &App) has_output() bool {
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	defer { state.lock.inner.unlock() }
	return state.audio.output.len != 0
}
pub fn (app &App) has_error_task() bool {
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	defer { state.lock.inner.unlock() }
	return state.audio.output_error_task.len != 0
}
pub fn (app &App) available_devices() AvailableAudioDevices {
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	defer { state.lock.inner.unlock() }
	return state.available.clone()
}
pub fn (app &App) refresh_count() int {
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	defer { state.lock.inner.unlock() }
	return state.refreshes
}

pub struct DeviceInitTask {
	app arc.Weak[AppState]
	backend Backend
}
pub struct DevicePublishTask {
	app arc.Weak[AppState]
	devices []AudioDeviceInfo
}
// TODO(jk): this is currently cached only once - we should observe and react instead.
pub fn ensure_devices_initialized(app &App) {
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	if state.devices_initialized { state.lock.inner.unlock(); return }
	state.devices_initialized = true
	state.lock.inner.unlock()
	app.backend.spawn_devices(app.backend.owner.get(), DeviceInitTask{app: app.state.downgrade(), backend: app.backend.clone()})
}
pub fn (task DeviceInitTask) run() {
	task.discover().publish()
}
// Run discover on the background executor, then publish on the app executor.
pub fn (task DeviceInitTask) discover() DevicePublishTask {
	devices := get_available_audio_devices(&task.backend)
	return DevicePublishTask{app: task.app, devices: devices}
}
pub fn (task DevicePublishTask) publish() {
	if app := task.app.upgrade() {
		mut state := unsafe { app.get() }
		state.lock.inner.lock()
		defer { state.lock.inner.unlock() }
		state.available = AvailableAudioDevices{devices: task.devices}
		state.refreshes++
	}
}

pub fn (mut audio Audio) ensure_output_exists(device_id ?string, app &App) ! {
	if app.backend.debug_audio {
		message := 'Audio does not sound correct without optimizations. Use a release build to debug audio issues'
		app.backend.log_message(&message)
	}
	if audio.output.len == 0 {
		mut pair := output_error_handler(app)
		mut task := pair.take_task()
		output := open_output_stream(device_id, audio.echo_canceller.clone(), pair.callback.clone(), &app.backend) or {
			pair.callback.drop()
			task.drop()
			return err
		}
		pair.callback.drop()
		audio.output << output
		audio.output_error_task << task
	}
	assert audio.output.len != 0, 'we only get here if opening the outputstream succeeded'
}

// The Rust result's borrow is obtained after initialization, keeping the
// initialization mutation and the shared mixer lifetime separate in V.
pub fn (audio &'a Audio) output_mixer['a]() &'a Object {
	assert audio.output.len != 0, 'output must be initialized first'
	return &audio.output[0].mixer
}

pub fn play_sound(sound Sound, app &App) {
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	defer { state.lock.inner.unlock() }
	source := state.audio.sound_source(sound, &app.backend) or { message := err.msg(); app.backend.log_message(&message); return }
	mut selected := ?string(none)
	if state.output_audio_device.len > 0 { selected = state.output_audio_device[0].clone() }
	state.audio.ensure_output_exists(selected, app) or { message := 'Could not get output mixer: ${err.msg()}'; app.backend.log_message(&message); return }
	mixer := state.audio.output_mixer()
	app.backend.add_source(app.backend.owner.get(), mixer, source)
}
pub fn end_call(app &App) {
	mut state := unsafe { app.state.get() }
	state.lock.inner.lock()
	defer { state.lock.inner.unlock() }
	state.audio.output_error_task.clear()
	state.audio.output.clear()
}

pub fn (mut audio Audio) sound_source(sound Sound, backend &Backend) !Object {
	if sound in audio.source_cache { return audio.source_cache[sound].clone() }
	path := 'sounds/${sound.file()}.wav'
	asset := backend.call(Request{op: .load_asset, text: path.clone()})!
	if !asset.found { return error('No asset available for path ${path}') }
	decoded := backend.call(Request{op: .decode_buffered, bytes: asset.bytes.clone()})!
	source := object(backend, decoded.object, .source)
	audio.source_cache[sound] = source.clone()
	return source
}

fn read_device_id(backend &Backend, device &Object) !string { return backend.call(Request{op: .device_id, object: device.id()})!.text }
fn enumerate_devices(backend &Backend, operation Operation) ![]Object {
	reply := backend.call(Request{op: operation})!
	mut result := []Object{}
	for id in reply.objects { result << object(backend, id, .device) }
	return result
}
fn default_device(backend &Backend, input bool) !Object {
	op := if input { Operation.default_input } else { Operation.default_output }
	reply := backend.call(Request{op: op})!
	if !reply.found { return error(if input { 'no audio input device available' } else { 'no audio output device available' }) }
	return object(backend, reply.object, .device)
}

pub struct InputOptions {
pub:
	device Object
	preferred_sample_rates [4]u32 = [sample_rate, sample_rate * 2, sample_rate * 3, sample_rate * 4]!
	preferred_channel_counts [4]u32 = [u32(1), 2, 3, 4]!
	minimum_buffer_size int = 512
}
pub fn open_input_stream(device_id ?string, backend &Backend) !Object {
	mut selected := []Object{}
	if id := device_id {
		// TODO(jk): upstream patch. Until device_by_id is available in the
		// microphone builder, enumerate inputs and compare their inner IDs.
		inputs := enumerate_devices(backend, .available_inputs)!
		for index in 0 .. inputs.len {
			input_id := read_device_id(backend, &inputs[index])!
			if input_id == id { selected << inputs[index].clone(); break }
		}
	}
	if selected.len == 0 { selected << default_device(backend, true)! }
	backend.call(Request{op: .input_default_config, object: selected[0].id()})!
	options := InputOptions{device: selected.pop()}
	id := backend.open_input(backend.owner.get(), &options)!
	message := 'Opened microphone: ${id}'
	backend.log_message(&message)
	return object(backend, id, .microphone)
}

pub fn resolve_device(device_id ?&string, input bool, backend &Backend) !Object {
	if id := device_id {
		selected := backend.call(Request{op: .find_device, text: id.clone()})!
		if selected.found { return object(backend, selected.object, .device) }
		message := 'Selected audio device not found, falling back to default'
		backend.log_message(&message)
	}
	device := default_device(backend, input)!
	// CPAL's virtual default devices use ActivateAudioInterfaceAsync, which can fail
	// with RPC_E_CHANGED_MODE. Resolve a concrete WASAPI endpoint instead; the
	// current default is selected again when the stream is reopened.
	if backend.is_windows {
		id := read_device_id(backend, &device)!
		resolved := backend.call(Request{op: .find_device, text: id})!
		if !resolved.found { return error('default audio endpoint is no longer available') }
		return object(backend, resolved.object, .device)
	}
	return device
}
pub fn open_test_output(device_id ?string, backend &Backend) !Object {
	device := resolve_owned_device(device_id, false, backend)!
	reply := backend.call(Request{op: .open_test_output, object: device.id()}) or { return error('Could not open output stream: ${err.msg()}') }
	return object(backend, reply.object, .sink)
}

pub struct ReverseInspector {
	backend Backend
	echo_canceller Object
}
pub fn (inspector &ReverseInspector) inspect_buffer(samples &[]f32) {
	assert samples.len == buffer_size
	mut converted := []i16{cap: samples.len}
	for index in 0 .. samples.len {
		sample := (*samples)[index]
		converted << if sample >= 1 { i16(32767) } else if sample <= -1 { i16(-32768) } else { i16(sample * 32768) }
	}
	inspector.backend.call(Request{op: .reverse_stream, object: inspector.echo_canceller.id(), samples: converted}) or { message := err.msg(); inspector.backend.log_message(&message) }
}
pub fn open_output_stream(device_id ?string, echo_canceller Object, callback ErrorCallback, backend &Backend) !Output {
	device := resolve_owned_device(device_id, false, backend)!
	sink_id := backend.open_output(backend.owner.get(), &device, callback) or { return error('Could not open output stream: ${err.msg()}') }
	sink := object(backend, sink_id, .sink)
	backend.call(Request{op: .log_on_drop, object: sink_id, boolean: false})!
	message := 'Output stream: ${sink_id}'
	backend.log_message(&message)
	created := backend.call(Request{op: .create_mixer, channels: channel_count, rate: sample_rate})!
	mixer := object(backend, created.object, .mixer)
	source := object(backend, created.other, .source)
	// otherwise the mixer ends as it's empty.
	backend.call(Request{op: .add_zero, object: mixer.id(), channels: channel_count, rate: sample_rate})!
	// Apply echo cancellation just before output.
	inspected_id := backend.wrap_reverse(backend.owner.get(), source, ReverseInspector{backend: backend.clone(), echo_canceller: echo_canceller})!
	inspected := object(backend, inspected_id, .source)
	sink_mixer := object(backend, backend.call(Request{op: .sink_mixer, object: sink_id})!.object, .mixer)
	backend.add_source(backend.owner.get(), &sink_mixer, inspected)
	return Output{sink: sink, mixer: mixer}
}

fn resolve_owned_device(device_id ?string, input bool, backend &Backend) !Object {
	if id := device_id { return resolve_device(&id, input, backend) }
	return resolve_device(none, input, backend)
}

pub fn get_available_audio_devices(backend &Backend) []AudioDeviceInfo {
	devices := enumerate_devices(backend, .devices) or { return []AudioDeviceInfo{} }
	mut result := []AudioDeviceInfo{}
	for index in 0 .. devices.len {
		id := read_device_id(backend, &devices[index]) or { continue }
		description := backend.call(Request{op: .device_description, object: devices[index].id()}) or { continue }
		result << AudioDeviceInfo{id: id, desc: description.description}
	}
	return result
}

struct ErrorState {
mut:
	lock MutexOwner
	sent bool
	cancelled bool
	errors []AudioError
}
pub struct ErrorCallback implements IClone, Drop {
mut:
	state arc.Arc[ErrorState]
	poll ErrorPoll
	backend Backend
}
pub struct ErrorPoll implements IClone {
mut:
	state arc.Arc[ErrorState]
	app arc.Weak[AppState]
	backend Backend
}
pub struct ErrorTask implements Drop {
mut:
	state arc.Arc[ErrorState]
	active bool = true
}
fn (mut callback ErrorCallback) drop() {
	callback.state.drop()
	callback.poll.state.drop()
	callback.poll.app.drop()
	callback.poll.backend.owner.drop()
	callback.backend.owner.drop()
}
fn (mut task ErrorTask) drop() {
	if !task.active { return }
	task.active = false
	mut state := unsafe { task.state.get() }
	state.lock.inner.lock()
	state.cancelled = true
	state.errors.clear()
	state.lock.inner.unlock()
	task.state.drop()
}
pub struct ErrorPair {
pub mut:
	callback ErrorCallback
	tasks []ErrorTask
}
pub fn (mut pair ErrorPair) take_task() ErrorTask { return pair.tasks.pop() }
pub fn output_error_handler(app &App) ErrorPair {
	state := arc.new(ErrorState{})
	poll := ErrorPoll{state: state.clone(), app: app.state.downgrade(), backend: app.backend.clone()}
	return ErrorPair{callback: ErrorCallback{state: state.clone(), poll: poll, backend: app.backend.clone()}, tasks: [ErrorTask{state: state}]}
}
pub fn (callback &ErrorCallback) call(audio_error AudioError) {
	if audio_error.kind in [.xrun, .device_changed, .realtime_denied] { return }
	mut state := unsafe { callback.state.get() }
	state.lock.inner.lock()
	if state.sent || state.cancelled { state.lock.inner.unlock(); return }
	state.sent = true
	state.errors << audio_error
	state.lock.inner.unlock()
	callback.backend.spawn_error(callback.backend.owner.get(), callback.poll.clone())
}
pub fn (poll ErrorPoll) run() {
	mut state := unsafe { poll.state.get() }
	state.lock.inner.lock()
	if state.cancelled || state.errors.len == 0 { state.lock.inner.unlock(); return }
	audio_error := state.errors.pop()
	state.lock.inner.unlock()
	message := 'Audio output stream failed: ${audio_error.message}'
	poll.backend.log_message(&message)
	if owner := poll.app.upgrade() {
		app := App{state: owner, backend: poll.backend.clone()}
		end_call(&app)
	}
}
