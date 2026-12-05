// SPDX-License-Identifier: GPL-3.0-or-later
module mediaplayback

import sync.arc

pub enum NativePlatform {
	other
	macos
}

pub fn native_platform() NativePlatform {
	$if macos {
		return .macos
	} $else {
		return .other
	}
}

pub enum PropertySelector {
	default_input
	default_output
	stream_format
}

pub enum PropertyScope {
	global
	input
	output
}

pub struct PropertyAddress {
pub:
	selector       PropertySelector
	scope          PropertyScope
	master_element bool = true
}

pub struct DeviceEvents implements IClone {
mut:
	pending arc.Atomic[u64]  @[required]
	closed  arc.Atomic[bool] @[required]
}

pub fn new_device_events() DeviceEvents {
	return DeviceEvents{ pending: arc.new_atomic(u64(0)), closed: arc.new_atomic(false) }
}

pub fn (events &DeviceEvents) clone() DeviceEvents {
	return DeviceEvents{ pending: events.pending.clone(), closed: events.closed.clone() }
}

pub fn (events &DeviceEvents) notify() {
	if !events.closed.load() {
		events.pending.add(1)
	}
}

pub fn (events &DeviceEvents) close() {
	events.closed.store(true)
}

pub fn (events &DeviceEvents) poll_next() PollState {
	for {
		count := events.pending.load()
		if count == 0 {
			return if events.closed.load() { PollState.ended } else { PollState.pending }
		}
		if events.pending.compare_and_swap(count, count - 1) {
			return .item
		}
	}
	return .pending
}

// External CoreAudio and logging operations. A registered listener's lease must
// unregister its exact object/address/callback before releasing callback storage.
// Missing native bindings fail explicitly, so the placeholder never pretends to
// have installed a listener.
pub struct DeviceBackend {
pub:
	platform          NativePlatform = native_platform()
	add_listener      fn (u32, PropertyAddress, DeviceEvents) !NativeHandle = missing_add_listener
	default_device_id fn (bool) !u32 = missing_default_device_id
	log_error         fn (string)    = default_log_error
}

fn missing_add_listener(_ u32, _ PropertyAddress, _ DeviceEvents) !NativeHandle {
	return error('CoreAudio AudioObjectAddPropertyListener adapter is not installed')
}

fn missing_default_device_id(_ bool) !u32 {
	return error('CoreAudio AudioObjectGetPropertyData adapter is not installed')
}

fn default_log_error(message string) {
	eprintln(message)
}

/// Implementation from: https://github.com/zed-industries/cpal/blob/fd8bc2fd39f1f5fdee5a0690656caff9a26d9d50/src/host/coreaudio/macos/property_listener.rs#L15
pub struct CoreAudioDefaultDeviceChangeListener implements Drop {
pub:
	input     bool
	device_id u32 // Store the device ID to properly remove listeners
mut:
	system_listener ?NativeHandle
	device_listener ?NativeHandle
	callback        DeviceEvents @[required]
}

pub fn property_listener_handler_shim(callback &DeviceEvents) int {
	callback.notify()
	return 0
}

pub fn new_core_audio_device_listener(input bool, backend DeviceBackend) !CoreAudioDefaultDeviceChangeListener {
	callback := new_device_events()
	// Get the current default device ID
	// Listen for default device changes
	system_listener := backend.add_listener(1, PropertyAddress{
		selector: if input {
			PropertySelector.default_input
		} else {
			PropertySelector.default_output
		}
		scope:    .global
	}, callback.clone())!
	// Also listen for changes to the device configuration
	device_id := backend.default_device_id(input) or {
		backend.log_error(if input {
			'Failed to get default input device ID'
		} else {
			'Failed to get default output device ID'
		})
		u32(0)
	}
	mut device_listener := ?NativeHandle(none)
	if device_id != 0 {
		// Listen for format changes on the device
		device_listener = backend.add_listener(device_id, PropertyAddress{
			selector: .stream_format
			scope:    if input { PropertyScope.input } else { PropertyScope.output }
		}, callback.clone())!
	}
	return CoreAudioDefaultDeviceChangeListener{
		input:           input
		device_id:       device_id
		system_listener: system_listener
		device_listener: device_listener
		callback:        callback
	}
}

// Explicit release is also used by the task state machine on device changes;
// ordinary ownership cleanup releases these same native handles at scope exit.
pub fn (mut listener CoreAudioDefaultDeviceChangeListener) drop() {
	// Remove the system-level property listener
	listener.system_listener = none
	// Remove the device-specific property listener if we have a valid device ID
	if listener.device_id != 0 {
		listener.device_listener = none
	}
	listener.callback.close()
	listener.callback.pending.drop()
	listener.callback.closed.drop()
}

pub fn (listener &CoreAudioDefaultDeviceChangeListener) events() DeviceEvents {
	return listener.callback.clone()
}

pub fn (listener &CoreAudioDefaultDeviceChangeListener) poll_next() PollState {
	return listener.callback.poll_next()
}

pub struct NoopOutputDeviceChangelistener {}

pub fn new_noop_device_listener(_ bool) NoopOutputDeviceChangelistener {
	return NoopOutputDeviceChangelistener{}
}

pub fn (_ &NoopOutputDeviceChangelistener) poll_next() PollState {
	return .pending
}

pub type DeviceChangeListener = CoreAudioDefaultDeviceChangeListener
	| NoopOutputDeviceChangelistener

pub fn new_device_change_listener(input bool, backend DeviceBackend) !DeviceChangeListener {
	if backend.platform == .macos {
		return new_core_audio_device_listener(input, backend)!
	}
	return new_noop_device_listener(input)
}

pub fn (listener &DeviceChangeListener) poll_next() PollState {
	return match listener {
		CoreAudioDefaultDeviceChangeListener { listener.poll_next() }
		NoopOutputDeviceChangelistener { listener.poll_next() }
	}
}
