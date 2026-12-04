// SPDX-License-Identifier: Apache-2.0
module linuxplatform

import sync.arc

pub struct Callback implements Owned, IClone, Drop {
pub:
	resource Resource
	invoke   fn (&NativeResource, &LinuxCommon, &CallbackEvent) bool = unused_callback
}

fn unused_callback(_ &NativeResource, _ &LinuxCommon, _ &CallbackEvent) bool { return true }

pub fn (callback &Callback) clone() Callback {
	return Callback{ resource: callback.resource.clone(), invoke: callback.invoke }
}

@[markused]
pub fn (mut callback Callback) drop() { callback.resource.drop() }

struct CallbackSlot implements Owned, Drop {
mut:
	active   bool
	callback Callback
}

@[markused]
fn (mut slot CallbackSlot) drop() { slot.callback.drop() }

pub struct CommonData implements Owned, Drop {
pub mut:
	appearance           WindowAppearance
	auto_hide_scrollbars bool
	button_layout        WindowButtonLayout
	text_scale_factor    f32 = 1
	power_mode           PowerMode
mut:
	gate                   Gate
	host                   Host
	features               Features
	background             Resource
	foreground             Resource
	text_system            Resource
	signal                 Resource
	power_sender           Resource
	notifications          Resource
	callbacks              []CallbackSlot
	menus                  []Menu
	app_names              []string
	power_listener_started bool
	power_mode_listeners   []Task
	after_runnable         []Callback
}

@[markused]
pub fn (mut common CommonData) drop() {
	common.callbacks.clear()
	common.power_mode_listeners.clear()
	common.after_runnable.clear()
	common.menus.clear()
	common.host.drop()
	common.background.drop()
	common.foreground.drop()
	common.text_system.drop()
	common.signal.drop()
	common.power_sender.drop()
	common.notifications.drop()
	common.gate.drop()
	unsafe {
		common.callbacks.free()
		common.menus.free()
		common.app_names.free()
		common.power_mode_listeners.free()
		common.after_runnable.free()
	}
}

pub struct LinuxCommon implements Owned, IClone, Drop {
mut:
	inner arc.Arc[CommonData]
}

pub fn (common &LinuxCommon) clone() LinuxCommon {
	return LinuxCommon{ inner: common.inner.clone() }
}

@[markused]
pub fn (mut common LinuxCommon) drop() { common.inner.drop() }

pub fn (common &LinuxCommon) strong_count() u64 { return common.inner.strong_count() }

pub fn new_common(host &Host, signal Resource, features Features) !(LinuxCommon, Resource, Resource) {
	mut queue := host.call(Call{ op: .priority_queue_new })!
	defer { queue.drop() }
	mut power := host.call(Call{ op: .power_channel_new })!
	defer { power.drop() }
	text := host.call_resource(Call{
		op:   .text_system_new
		text: if features.graphical() {
			'IBM Plex Sans'
		} else {
			''
		}
		flag: features.graphical()
	})!
	mut dispatcher := host.call_resource(Call{ op: .dispatcher_new, subjects: [queue.resource_clone(0)!] })!
	defer { dispatcher.drop() }
	background := host.call_resource(Call{ op: .background_executor_new, subjects: [dispatcher.clone()] })!
	foreground := host.call_resource(Call{ op: .foreground_executor_new, subjects: [dispatcher.clone()] })!
	notifications := host.call_resource(Call{ op: .notifications_new })!
	mut callbacks := []CallbackSlot{}
	for _ in 0 .. 12 { callbacks << CallbackSlot{} }
	common := LinuxCommon{ inner: arc.new(CommonData{ gate: new_gate(), host: host.clone(), features: features, background: background, foreground: foreground, text_system: text, signal: signal, power_sender: power.resource_clone(0)!, notifications: notifications, callbacks: callbacks, button_layout: linux_default_button_layout() }) }
	return common, queue.resource_clone(1)!, power.resource_clone(1)!
}

pub fn (common &LinuxCommon) with_common(action fn (mut CommonData)) {
	mut data := unsafe { common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	action(mut data)
}

fn (common &LinuxCommon) host_clone() Host { return common.inner.get().host.clone() }

pub fn (common &LinuxCommon) set_callback(kind CallbackKind, callback Callback) {
	mut data := unsafe { common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	data.callbacks[int(kind)].callback.drop()
	data.callbacks[int(kind)].callback = callback
	data.callbacks[int(kind)].active = true
}

fn (common &LinuxCommon) take_callback(kind CallbackKind) []Callback {
	mut data := unsafe { common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	if !data.callbacks[int(kind)].active { return []Callback{} }
	callback := data.callbacks[int(kind)].callback.clone()
	data.callbacks[int(kind)].callback.drop()
	data.callbacks[int(kind)].callback = Callback{}
	data.callbacks[int(kind)].active = false
	return [callback]
}

fn (common &LinuxCommon) restore_callback(kind CallbackKind, callbacks &[]Callback) {
	mut data := unsafe { common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	if !data.callbacks[int(kind)].active {
		data.callbacks[int(kind)].callback.drop()
		data.callbacks[int(kind)].callback = callbacks[0].clone()
		data.callbacks[int(kind)].active = true
	}
}

pub fn (common &LinuxCommon) emit(kind CallbackKind, event &CallbackEvent, restore bool) bool {
	mut callbacks := common.take_callback(kind)
	defer {
		callbacks.clear()
		unsafe { callbacks.free() }
	}
	if callbacks.len == 0 { return true }
	result := callbacks[0].invoke(callbacks[0].resource.get(), common, event)
	if restore { common.restore_callback(kind, &callbacks) }
	return result
}

pub fn slot(event SystemPowerEvent) CallbackKind {
	return match event.kind {
		.sleep { .system_sleep }
		.wake { .system_wake }
		.mode_changed { .power_mode_change }
	}
}

pub fn (common &LinuxCommon) handle_system_power_event(event SystemPowerEvent) {
	if event.kind == .mode_changed {
		mut data := unsafe { common.inner.get() }
		data.gate.mutex.lock()
		if data.power_mode == event.mode {
			data.gate.mutex.unlock()
			return
		}
		data.power_mode = event.mode
		data.gate.mutex.unlock()
	}
	common.emit(slot(event), &CallbackEvent{}, true)
}

pub fn (common &LinuxCommon) start_power_listener() ! {
	mut data := unsafe { common.inner.get() }
	data.gate.mutex.lock()
	if data.power_listener_started {
		data.gate.mutex.unlock()
		return
	}
	data.power_listener_started = true
	features := data.features
	sender := data.power_sender.clone()
	host := data.host.clone()
	data.gate.mutex.unlock()
	mut held_sender := sender
	mut held_host := host
	defer {
		held_sender.drop()
		held_host.drop()
	}
	if !features.freebsd && features.graphical() {
		held_host.detached(Job{ kind: .power_events, host: held_host.clone(), subjects: [held_sender.clone()] })!
	}
}

pub fn (common &LinuxCommon) set_after_runnable(callbacks []Callback) {
	assert callbacks.len <= 1
	mut data := unsafe { common.inner.get() }
	data.gate.mutex.lock()
	defer { data.gate.mutex.unlock() }
	data.after_runnable.clear()
	data.after_runnable = callbacks
}

pub enum SourceKind {
	foreground
	power
}

pub struct SourceRegistration implements Owned, Drop {
pub:
	kind        SourceKind
	common      LinuxCommon
	loop_handle Resource
	receiver    Resource
}

@[markused]
pub fn (mut source SourceRegistration) drop() {
	source.common.drop()
	source.loop_handle.drop()
	source.receiver.drop()
}

pub fn register_sources(common &LinuxCommon, loop_handle &Resource, main_receiver Resource, power_receiver Resource) ![]Resource {
	mut host := common.host_clone()
	defer { host.drop() }
	mut main := host.install(host.resource.get(), SourceRegistration{ kind: .foreground, common: common.clone(), loop_handle: loop_handle.clone(), receiver: main_receiver }) or { return error('failed to register foreground executor: ${err.msg()}') }
	defer { main.drop() }
	power := host.install(host.resource.get(), SourceRegistration{ kind: .power, common: common.clone(), loop_handle: loop_handle.clone(), receiver: power_receiver }) or { return error('failed to register power listener: ${err.msg()}') }
	return [main.clone(), power]
}

pub fn (source &SourceRegistration) runnable_message(runnable Resource) ! {
	assert source.kind == .foreground
	mut host := source.common.host_clone()
	defer { host.drop() }
	host.idle(host.resource.get(), IdleJob{ common: source.common.clone(), loop_handle: source.loop_handle.clone(), runnable: runnable })!
}

pub fn (source &SourceRegistration) power_message(event SystemPowerEvent) {
	assert source.kind == .power
	source.common.handle_system_power_event(event)
}

pub struct IdleJob implements Owned, Drop {
pub:
	common      LinuxCommon
	loop_handle Resource
	runnable    Resource
}

@[markused]
pub fn (mut job IdleJob) drop() {
	job.common.drop()
	job.loop_handle.drop()
	job.runnable.drop()
}

pub fn (job &IdleJob) run() ! {
	mut host := job.common.host_clone()
	defer { host.drop() }
	host.call_void(Call{ op: .profile_start, subjects: [job.runnable.clone()] })!
	host.call_void(Call{ op: .runnable_run, subjects: [job.runnable.clone()] })!
	host.call_void(Call{ op: .profile_finish })!
	mut data := unsafe { job.common.inner.get() }
	data.gate.mutex.lock()
	mut callbacks := data.after_runnable.clone()
	data.gate.mutex.unlock()
	defer {
		callbacks.clear()
		unsafe { callbacks.free() }
	}
	if callbacks.len != 0 {
		callbacks[0].invoke(callbacks[0].resource.get(), &job.common, &CallbackEvent{})
	}
}
