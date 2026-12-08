// SPDX-License-Identifier: Apache-2.0
module macosdisplaylink

import sync.arc

struct Subscriber implements Owned {
	id u64
	frame_requests DispatchSource
	signal PlatformFrameSignal
}
struct DisplayEntry implements Owned {
	display u32
	link arc.Arc[DisplayLink]
mut:
	running bool
	subscribers []Subscriber
}
struct RegistryState { mut: displays []DisplayEntry next_subscriber_id u64 }
struct RegistryCore { host Host mut: state shared RegistryState }
pub struct Registry implements Owned, IClone, Drop { mut: core arc.Arc[RegistryCore] }
pub fn (registry &Registry) clone() Registry { return Registry{core: registry.core.clone()} }
pub fn (mut registry Registry) drop() { registry.core.drop() }
pub fn new_registry(host Host) !Registry {
	registry := Registry{core: arc.new(RegistryCore{host: host, state: RegistryState{}})}
	host.pin_registry(registry.clone())!
	return registry
}
pub fn debug_assert_main_thread(host &Host) {
	assert host.main_thread(), 'display link registry mutations must happen on the main thread; the registry\'s lock ordering and state consistency depend on it'
}
fn entry_index(entries &[]DisplayEntry, display u32) int {
	for index, entry in entries { if entry.display == display { return index } }
	return -1
}
pub fn display_link_output_callback(registry &Registry, current_time ?&CVTimeStamp, display u32) int {
	core := registry.core.get()
	mut signal_at := ?i64(none)
	if core.host.capture_enabled() {
		ticks := core.host.current_host_time()
		received := core.host.now()
		frequency := core.host.host_clock_frequency()
		signal_at = frame_request_instant(current_time, ticks, frequency, received)
	}
	// V shared lock scopes replace lock_registry's poison-tolerant guard. V
	// mutexes have no Rust poison state; panicking through a C callback is avoided.
	lock core.state {
		index := entry_index(&core.state.displays, display)
		if index >= 0 {
			for subscriber in core.state.displays[index].subscribers {
				if at := signal_at { subscriber.signal.record(at) }
				subscriber.frame_requests.merge_data(1)
			}
		}
	}
	return 0
}
pub fn subscribe(registry &Registry, display u32, frame_requests DispatchSource, signal PlatformFrameSignal) !u64 {
	core := registry.core.get()
	debug_assert_main_thread(&core.host)
	mut needs_link := false
	lock core.state { needs_link = entry_index(&core.state.displays, display) < 0 }
	mut candidate := []arc.Arc[DisplayLink]{}
	if needs_link { candidate << arc.new(new_display_link(display, display_link_output_callback, core.host.clone())!) }
	mut to_start := []arc.Arc[DisplayLink]{}
	mut subscriber_id := u64(0)
	lock core.state {
		subscriber_id = core.state.next_subscriber_id
		core.state.next_subscriber_id++
		mut index := entry_index(&core.state.displays, display)
		if index < 0 {
			if candidate.len == 0 { return error('display link registry entry vanished for display ${display}') }
			installed := candidate[0].clone()
			installed.get().pin()
			core.state.displays << DisplayEntry{display: display, link: installed}
			index = core.state.displays.len - 1
		}
		core.state.displays[index].subscribers << Subscriber{id: subscriber_id, frame_requests: frame_requests, signal: signal}
		if !core.state.displays[index].running {
			core.state.displays[index].running = true
			to_start << core.state.displays[index].link.clone()
		}
	}
	// A redundant candidate was never started, so release it outside the lock.
	// Installed links remain immortal, including after stop.
	drop_owned(candidate)
	for link in to_start {
		link.get().start() or {
			lock core.state {
				index := entry_index(&core.state.displays, display)
				if index >= 0 {
					core.state.displays[index].running = false
					for position := core.state.displays[index].subscribers.len - 1; position >= 0; position-- {
						if core.state.displays[index].subscribers[position].id == subscriber_id {
							_ = core.state.displays[index].subscribers[position].signal.take()
							core.state.displays[index].subscribers.delete(position)
						}
					}
				}
			}
			return err
		}
	}
	return subscriber_id
}
pub fn unsubscribe(registry &Registry, display u32, subscriber_id u64) {
	core := registry.core.get()
	debug_assert_main_thread(&core.host)
	mut to_stop := []arc.Arc[DisplayLink]{}
	lock core.state {
		index := entry_index(&core.state.displays, display)
		if index >= 0 {
			for position := core.state.displays[index].subscribers.len - 1; position >= 0; position-- {
				if core.state.displays[index].subscribers[position].id == subscriber_id { core.state.displays[index].subscribers.delete(position) }
			}
			if core.state.displays[index].subscribers.len == 0 && core.state.displays[index].running {
				core.state.displays[index].running = false
				to_stop << core.state.displays[index].link.clone()
			}
		}
	}
	for link in to_stop { link.get().stop() or { message := err.msg(); core.host.warn(&message) } }
}
pub struct DisplayState { pub: present bool running bool subscribers int native_id u64 }
pub fn (registry &Registry) display_state(display u32) DisplayState {
	core := registry.core.get()
	rlock core.state {
		index := entry_index(&core.state.displays, display)
		if index >= 0 {
			return DisplayState{present: true, running: core.state.displays[index].running, subscribers: core.state.displays[index].subscribers.len, native_id: core.state.displays[index].link.get().id}
		}
	}
	return DisplayState{}
}
