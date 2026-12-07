// SPDX-License-Identifier: Apache-2.0
module iosplatform

import sync.arc

struct Slot {
mut:
	values     []Callback
	generation u64
}

struct PlatformData {
mut:
	slots             []Slot
	thermal_observer  []Resource
	power_observer    []Resource
	display_observers []Resource
	display_task      []Resource
}

pub struct IosPlatformState implements Owned, Drop {
mut:
	native     Resource
	api        NativeApi
	background Resource
	foreground Resource
	text       Resource
	data       shared PlatformData
	released   bool
}

pub struct IosPlatform implements Owned, Drop {
mut:
	inner arc.Arc[IosPlatformState] @[required]
}

pub fn (platform &IosPlatform) clone() IosPlatform {
	return IosPlatform{ inner: platform.inner.clone() }
}

pub fn (mut platform IosPlatform) drop() { platform.inner.drop() }

pub fn (platform &IosPlatform) downgrade() arc.Weak[IosPlatformState] {
	return platform.inner.downgrade()
}

pub fn new_platform(native Resource, api NativeApi) IosPlatform {
	empty := NativeObjects{}
	mut dispatcher := api.create_resource(&native, .dispatcher, &empty)
	background_args := NativeObjects{ values: [dispatcher.clone()] }
	background := api.create_resource(&native, .background_executor, &background_args)
	foreground_args := NativeObjects{ values: [dispatcher.clone()] }
	foreground := api.create_resource(&native, .foreground_executor, &foreground_args)
	text := api.create_resource(&native, .text_system, &empty)
	dispatcher.drop()
	state := arc.new(IosPlatformState{ native: native, api: api, background: background, foreground: foreground, text: text, data: PlatformData{ slots: []Slot{len: 5} } })
	platform := IosPlatform{ inner: state }
	queue := arc.new(DisplayQueue{ data: DisplayQueueData{} })
	context := platform.inner.get()
	for kind in [DisplayNotification.connected, .disconnected, .mode_changed] {
		notifier := DisplayNotifier{ queue: queue.clone(), native: context.native.clone(), log: context.api.log }
		observer := context.api.add_display_observer(&context.native, kind, notifier)
		lock context.data {
			context.data.display_observers << observer
		}
	}
	task := context.api.spawn_display_task(&context.native, &context.foreground, DisplayTask{ queue: queue.clone(), state: platform.downgrade() })
	lock context.data {
		context.data.display_task << task
	}
	return platform
}

pub fn default_platform(native Resource, api NativeApi) IosPlatform {
	return new_platform(native, api)
}

pub fn (mut state IosPlatformState) drop() {
	if state.released { return }
	state.released = true
	mut observers := NativeObjects{}
	mut other := NativeObjects{}
	mut callbacks := []Callback{}
	lock state.data {
		for state.data.display_observers.len > 0 {
			observers.values << state.data.display_observers.pop_left()
		}
		for state.data.display_task.len > 0 { other.values << state.data.display_task.pop() }
		for state.data.thermal_observer.len > 0 {
			other.values << state.data.thermal_observer.pop()
		}
		for state.data.power_observer.len > 0 { other.values << state.data.power_observer.pop() }
		for mut slot in state.data.slots {
			for slot.values.len > 0 { callbacks << slot.values.pop() }
		}
		state.data.slots = []Slot{}
	}
	for index in 0 .. observers.values.len {
		state.api.remove_display_observer(&state.native, &observers.values[index])
	}
	observers.drop()
	other.drop()
	for mut callback in callbacks { callback.drop() }
	callbacks = []Callback{}
	state.text.drop()
	state.foreground.drop()
	state.background.drop()
	state.native.drop()
}

fn (platform &IosPlatform) set_callback(kind CallbackKind, callback Callback) {
	state := platform.inner.get()
	mut previous := []Callback{}
	lock state.data {
		index := int(kind)
		state.data.slots[index].generation++
		for state.data.slots[index].values.len > 0 {
			previous << state.data.slots[index].values.pop()
		}
		state.data.slots[index].values << callback
	}
	for mut old in previous { old.drop() }
}

pub fn (platform &IosPlatform) deliver(kind CallbackKind, event CallbackEvent) bool {
	state := platform.inner.get()
	mut callbacks := []Callback{}
	mut generation := u64(0)
	lock state.data {
		index := int(kind)
		if state.data.slots[index].values.len == 0 { return false }
		generation = state.data.slots[index].generation
		callbacks << state.data.slots[index].values.pop()
	}
	mut callback := callbacks.pop()
	result := callback.dispatch.call(&callback.capture, platform, event)
	lock state.data {
		index := int(kind)
		if state.data.slots[index].generation == generation {
			state.data.slots[index].values << callback
			return if kind == .quit { true } else { result }
		}
	}
	callback.drop()
	return if kind == .quit { true } else { result }
}

struct DisplayQueueData {
mut:
	pending       u64
	receiver_open bool = true
}

struct DisplayQueue {
	data shared DisplayQueueData
}

pub struct DisplayNotifier implements Owned, Drop {
mut:
	queue  arc.Arc[DisplayQueue]
	native Resource
	log    fn (&Resource, LogLevel, &string) @[required]
}

pub fn (notifier &DisplayNotifier) clone() DisplayNotifier {
	return DisplayNotifier{ queue: notifier.queue.clone(), native: notifier.native.clone(), log: notifier.log }
}

pub fn (mut notifier DisplayNotifier) drop() {
	notifier.queue.drop()
	notifier.native.drop()
}

pub fn (notifier &DisplayNotifier) notify() {
	queue := notifier.queue.get()
	mut delivered := false
	lock queue.data {
		if queue.data.receiver_open {
			queue.data.pending++
			delivered = true
		}
	}
	if !delivered {
		text := 'display observer stopped before notification delivery'
		notifier.log(&notifier.native, .debug, &text)
	}
}

pub struct DisplayTask implements Owned, Drop {
mut:
	queue    arc.Arc[DisplayQueue]
	state    arc.Weak[IosPlatformState]
	released bool
}

pub fn (mut task DisplayTask) drop() {
	if task.released { return }
	task.released = true
	queue := task.queue.get()
	lock queue.data {
		queue.data.receiver_open = false
		queue.data.pending = 0
	}
	task.state.drop()
	task.queue.drop()
}

// Native notification callbacks only enqueue. The foreground scheduler calls
// this body after the native stack has unwound, matching receiver.next().await.
pub fn (task &DisplayTask) pump() {
	queue := task.queue.get()
	for {
		mut pending := false
		lock queue.data {
			if queue.data.receiver_open && queue.data.pending > 0 {
				queue.data.pending--
				pending = true
			}
		}
		if !pending { return }
		if owner := task.state.upgrade() {
			mut platform := IosPlatform{ inner: owner }
			platform.deliver(.displays, CallbackEvent{})
			platform.drop()
		}
	}
}
