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
	data       StateCell[PlatformData]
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
	defer { drop_owned(native) }
	empty := NativeObjects{}
	mut dispatcher := api.create_resource(&native, .dispatcher, &empty)
	background_args := NativeObjects{ values: [dispatcher.clone()] }
	background := api.create_resource(&native, .background_executor, &background_args)
	foreground_args := NativeObjects{ values: [dispatcher.clone()] }
	foreground := api.create_resource(&native, .foreground_executor, &foreground_args)
	text := api.create_resource(&native, .text_system, &empty)
	dispatcher.drop()
	// UIKit registers exactly three display observers. Reserve their complete
	// storage so ownership remains in one buffer for the lifetime of the state.
	state := arc.new(IosPlatformState{ native: native.clone(), api: api, background: background, foreground: foreground, text: text, data: state_cell(PlatformData{ slots: []Slot{len: 5}, display_observers: []Resource{cap: 3} }) })
	platform := IosPlatform{ inner: state }
	queue := arc.new(DisplayQueue{ data: state_cell(DisplayQueueData{}) })
	context := platform.inner.get()
	for kind in [DisplayNotification.connected, .disconnected, .mode_changed] {
		notifier := DisplayNotifier{ queue: queue.clone(), native: context.native.clone(), log: context.api.log }
		observer := context.api.add_display_observer(&context.native, kind, notifier)
		context.data.acquire()
		{
			defer { context.data.release() }
			mut data := unsafe { &context.data.value }
			data.display_observers << observer
		}
	}
	task := context.api.spawn_display_task(&context.native, &context.foreground, DisplayTask{ queue: queue.clone(), state: platform.downgrade() })
	context.data.acquire()
	{
		defer { context.data.release() }
		mut data := unsafe { &context.data.value }
		data.display_task << task
	}
	return platform
}

pub fn default_platform(native Resource, api NativeApi) IosPlatform {
	return new_platform(native, api)
}

pub fn (mut state IosPlatformState) drop() {
	if state.released { return }
	state.released = true
	mut observers := NativeObjects{ values: []Resource{cap: 3} }
	mut other := NativeObjects{}
	mut callbacks := []Callback{}
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		for data.display_observers.len > 0 {
			observers.values << data.display_observers.pop_left()
		}
		for data.display_task.len > 0 { other.values << data.display_task.pop() }
		for data.thermal_observer.len > 0 {
			other.values << data.thermal_observer.pop()
		}
		for data.power_observer.len > 0 { other.values << data.power_observer.pop() }
		for mut slot in data.slots {
			for slot.values.len > 0 { callbacks << slot.values.pop() }
		}
		data.slots = []Slot{}
	}
	for index in 0 .. observers.values.len {
		state.api.remove_display_observer(&state.native, &observers.values[index])
	}
	observers.drop()
	other.drop()
	for mut callback in callbacks { callback.drop() }
	callbacks = []Callback{}
	state.data.drop()
	state.text.drop()
	state.foreground.drop()
	state.background.drop()
	state.native.drop()
}

fn (platform &IosPlatform) set_callback(kind CallbackKind, callback Callback) {
	state := platform.inner.get()
	mut previous := ScopedValues[Callback]{}
	defer { previous.drop() }
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		index := int(kind)
		data.slots[index].generation++
		for data.slots[index].values.len > 0 {
			previous.values << data.slots[index].values.pop()
		}
		data.slots[index].values << callback
	}
}

pub fn (platform &IosPlatform) deliver(kind CallbackKind, event CallbackEvent) bool {
	state := platform.inner.get()
	mut callbacks := ScopedValues[Callback]{}
	defer { callbacks.drop() }
	mut generation := u64(0)
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		index := int(kind)
		if data.slots[index].values.len == 0 {
			drop_owned(event)
			return false
		}
		generation = data.slots[index].generation
		callbacks.values << data.slots[index].values.pop()
	}
	mut callback := callbacks.values.pop()
	result := callback.dispatch.call(&callback.capture, platform, event)
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		index := int(kind)
		if data.slots[index].generation == generation {
			data.slots[index].values << callback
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

struct DisplayQueue implements Owned, Drop {
mut:
	data StateCell[DisplayQueueData]
}

fn (mut queue DisplayQueue) drop() { queue.data.drop() }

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
	queue.data.acquire()
	{
		defer { queue.data.release() }
		mut data := unsafe { &queue.data.value }
		if data.receiver_open {
			data.pending++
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
	queue.data.acquire()
	{
		defer { queue.data.release() }
		mut data := unsafe { &queue.data.value }
		data.receiver_open = false
		data.pending = 0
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
		queue.data.acquire()
		{
			defer { queue.data.release() }
			mut data := unsafe { &queue.data.value }
			if data.receiver_open && data.pending > 0 {
				data.pending--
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
