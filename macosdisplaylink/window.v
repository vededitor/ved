// SPDX-License-Identifier: Apache-2.0
module macosdisplaylink

import sync.arc

struct Registration { display u32 subscriber u64 }
pub struct WindowFrameSource implements Owned, Drop {
mut:
	registry Registry
	frame_requests DispatchSource
	registration ?Registration
	signal PlatformFrameSignal
}
pub fn new_window_frame_source(registry Registry, data u64, callback fn (u64)) !WindowFrameSource {
	host := registry.core.get().host.clone()
	id := host.create_dispatch()!
	frame_requests := DispatchSource{owner: arc.new(DispatchResource{id: id, host: host})}
	host.set_dispatch_context(id, data)
	host.set_dispatch_handler(id, callback)
	// Resume before any owning window can be dropped: suspended dispatch
	// sources cannot safely be destroyed.
	host.resume_dispatch(id)
	signal := PlatformFrameSignal{owner: arc.new(SignalResource{id: host.create_signal(), host: host})}
	return WindowFrameSource{registry: registry, frame_requests: frame_requests, signal: signal}
}
pub fn (mut window WindowFrameSource) start(display u32) ! {
	window.stop()
	id := subscribe(&window.registry, display, window.frame_requests.clone(), window.signal.clone())!
	window.registration = Registration{display, id}
}
pub fn (window &WindowFrameSource) debug_state() string {
	if registration := window.registration { return '{"kind":"CVDisplayLink","attached":true,"display_id":${registration.display}}' }
	return '{"kind":"CVDisplayLink","attached":false,"display_id":null}'
}
pub fn (window &WindowFrameSource) take_signal() ?Signal { return window.signal.take() }
pub fn (window &WindowFrameSource) dispatch_id() u64 { return window.frame_requests.id() }
pub fn (mut window WindowFrameSource) stop() {
	if registration := window.registration {
		window.registration = none
		unsubscribe(&window.registry, registration.display, registration.subscriber)
	}
	_ = window.signal.take()
}
pub fn (mut window WindowFrameSource) drop() {
	window.stop()
	window.frame_requests.cancel()
	window.frame_requests.drop()
	window.signal.drop()
	window.registry.drop()
}
