// SPDX-License-Identifier: Apache-2.0
module linuxplatform

import sync.arc

pub struct Connection implements Owned, IClone, Drop {
pub:
	backend  Backend
	resource Resource
}

pub fn (connection &Connection) clone() Connection {
	return Connection{ backend: connection.backend, resource: connection.resource.clone() }
}

@[markused]
pub fn (mut connection Connection) drop() { connection.resource.drop() }

struct PlatformCell implements Owned, Drop {
mut:
	gate                Gate
	host                Host
	common              LinuxCommon
	features            Features
	event_loops         []Resource
	loop_handle         Resource
	connection          Connection
	allowed_modes       WindowingModes
	initial_windowing   []WindowingRequest
	startup_environment []StartupEnvironment
	pending_mode        []WindowingRequest
	transition_waiter   []Resource
	sources             []Resource
}

@[markused]
fn (mut cell PlatformCell) drop() {
	mut previous := cell.connection.clone()
	cell.connection.drop()
	cell.connection = Connection{}
	previous.drop()
	cell.common.emit(.keyboard_layout_change, &CallbackEvent{}, true)
	cell.common.emit(.displays_changed, &CallbackEvent{}, true)
	if cell.features.x11 {
		cell.host.call_void(Call{ op: .wait_clipboard_handovers }) or { cell.host.log(.error, err.msg()) }
	}
	cell.sources.clear()
	cell.event_loops.clear()
	cell.initial_windowing.clear()
	cell.startup_environment.clear()
	cell.pending_mode.clear()
	cell.transition_waiter.clear()
	cell.connection.drop()
	cell.host.drop()
	cell.common.drop()
	cell.loop_handle.drop()
	cell.gate.drop()
	unsafe {
		cell.sources.free()
		cell.event_loops.free()
		cell.initial_windowing.free()
		cell.startup_environment.free()
		cell.pending_mode.free()
		cell.transition_waiter.free()
	}
}

pub struct LinuxPlatform implements Owned, IClone, Drop {
mut:
	inner arc.Arc[PlatformCell]
}

pub fn (platform &LinuxPlatform) clone() LinuxPlatform {
	return LinuxPlatform{ inner: platform.inner.clone() }
}

@[markused]
pub fn (mut platform LinuxPlatform) drop() { platform.inner.drop() }

pub fn (platform &LinuxPlatform) strong_count() u64 { return platform.inner.strong_count() }

pub struct WeakPlatform implements Owned, IClone, Drop {
mut:
	inner arc.Weak[PlatformCell]
}

pub fn (platform &LinuxPlatform) downgrade() WeakPlatform {
	return WeakPlatform{ inner: platform.inner.downgrade() }
}

pub fn (platform &WeakPlatform) clone() WeakPlatform {
	return WeakPlatform{ inner: platform.inner.clone() }
}

@[markused]
pub fn (mut platform WeakPlatform) drop() { platform.inner.drop() }

pub fn (platform &WeakPlatform) upgrade() ?LinuxPlatform {
	inner := platform.inner.upgrade() or { return none }
	return LinuxPlatform{ inner: inner }
}

pub struct LoopIteration implements Owned, IClone, Drop {
pub:
	platform WeakPlatform
}

pub fn (iteration &LoopIteration) clone() LoopIteration {
	return LoopIteration{ platform: iteration.platform.clone() }
}

@[markused]
pub fn (mut iteration LoopIteration) drop() { iteration.platform.drop() }

pub fn (iteration &LoopIteration) run() {
	mut platform := iteration.platform.upgrade() or { return }
	defer { platform.drop() }
	platform.apply_pending_mode()
}

pub fn new_platform(host Host, features Features, allowed_modes WindowingModes) !LinuxPlatform {
	mut runtime := host
	defer { runtime.drop() }
	mut startup := StartupEnvironment{}
	if features.wayland {
		mut token := runtime.call(Call{ op: .take_activation_token })!
		defer { token.drop() }
		mut socket := runtime.call(Call{ op: .take_wayland_socket })!
		defer { socket.drop() }
		startup.drop()
		startup = StartupEnvironment{ activation_tokens: token.strings.clone(), sockets: socket.resources.clone() }
	}
	mut event_loop := runtime.call_resource(Call{ op: .event_loop_new }) or {
		startup.drop()
		return error('failed to create Linux event loop: ${err.msg()}')
	}
	defer { event_loop.drop() }
	signal := runtime.call_resource(Call{ op: .event_loop_signal, subjects: [event_loop.clone()] })!
	common, main_receiver, power_receiver := new_common(&runtime, signal, features)!
	mut owned_common := common
	defer { owned_common.drop() }
	mut loop_handle := runtime.call_resource(Call{ op: .event_loop_handle, subjects: [event_loop.clone()] })!
	defer { loop_handle.drop() }
	sources := register_sources(&owned_common, &loop_handle, main_receiver, power_receiver) or {
		startup.drop()
		return error('failed to register Linux event sources: ${err.msg()}')
	}
	return LinuxPlatform{ inner: arc.new(PlatformCell{ gate: new_gate(), host: runtime.clone(), common: owned_common.clone(), features: features, event_loops: [event_loop.clone()], loop_handle: loop_handle.clone(), allowed_modes: allowed_modes, startup_environment: [startup], sources: sources }) }
}

pub fn (platform &LinuxPlatform) common_clone() LinuxCommon {
	return platform.inner.get().common.clone()
}

fn (platform &LinuxPlatform) host_clone() Host { return platform.inner.get().host.clone() }

fn (platform &LinuxPlatform) connection_clone() Connection {
	mut cell := unsafe { platform.inner.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	return cell.connection.clone()
}

fn select_backend(host &Host, modes WindowingModes, environment &GraphicalEnvironment, features Features) !Backend {
	mut result := host.call(Call{ op: .select_backend, modes: modes, environment: environment.clone(), features: features })!
	defer { result.drop() }
	if result.status == .absent { return .headless }
	if result.number == u64(Backend.wayland) { return .wayland }
	if result.number == u64(Backend.x11) { return .x11 }
	return error('linuxplatform: backend selector returned an invalid display backend')
}

pub fn (platform &LinuxPlatform) connect(backend Backend, environment &GraphicalEnvironment, startup StartupEnvironment) !Connection {
	mut inherited := startup
	defer { inherited.drop() }
	cell := platform.inner.get()
	if backend == .headless {
		return error('linuxplatform: headless is not a graphical connection backend')
	}
	tokens := if environment.activation_tokens.len != 0 {
		environment.activation_tokens.clone()
	} else {
		inherited.activation_tokens.clone()
	}
	resource := cell.host.call_resource(Call{
		op:          if backend == .wayland {
			.connect_wayland
		} else {
			.connect_x11
		}
		subjects:    [cell.loop_handle.clone()]
		commons:     [cell.common.clone()]
		environment: environment.clone()
		startup:     if backend == .wayland {
			StartupEnvironment{ activation_tokens: tokens, sockets: inherited.sockets.clone() }
		} else {
			StartupEnvironment{}
		}
	})!
	return Connection{ backend: backend, resource: resource }
}

pub fn (platform &LinuxPlatform) replace_connection(connection Connection) {
	mut cell := unsafe { platform.inner.get() }
	cell.gate.mutex.lock()
	mut previous := cell.connection.clone()
	cell.connection.drop()
	cell.connection = connection
	cell.gate.mutex.unlock()
	previous.drop()
	cell.common.emit(.keyboard_layout_change, &CallbackEvent{}, true)
	cell.common.emit(.displays_changed, &CallbackEvent{}, true)
}

pub fn (platform &LinuxPlatform) connect_initially() ! {
	mut cell := unsafe { platform.inner.get() }
	cell.gate.mutex.lock()
	mut requests := cell.initial_windowing.clone()
	cell.initial_windowing.clear()
	mut startups := cell.startup_environment.clone()
	cell.startup_environment.clear()
	cell.gate.mutex.unlock()
	defer {
		requests.clear()
		startups.clear()
		unsafe {
			requests.free()
			startups.free()
		}
	}
	if requests.len == 0 {
		mut environment := cell.host.call(Call{ op: .detect_environment })!
		defer { environment.drop() }
		if environment.environments.len != 1 {
			return error('linuxplatform: environment detection omitted its environment')
		}
		requests << WindowingRequest{ environment: environment.environments[0].clone() }
	}
	mut request := requests[0].clone()
	defer { request.drop() }
	backend := if request.headless {
		Backend.headless
	} else {
		select_backend(&cell.host, cell.allowed_modes, &request.environment, cell.features)!
	}
	if backend == .headless {
		assert cell.allowed_modes.headless, '${cell.allowed_modes} does not allow starting headless, and no allowed display server was given'
		return
	}
	startup := if startups.len == 0 { StartupEnvironment{} } else { startups[0].clone() }
	platform.replace_connection(platform.connect(backend, &request.environment, startup)!)
}

fn (platform &LinuxPlatform) perform_pending(mode &WindowingRequest) ! {
	if platform.connection_bool(Call{ op: .has_windows })! {
		return error('a window was opened while switching display modes')
	}
	if mode.headless {
		platform.replace_connection(Connection{})
		return
	}
	cell := platform.inner.get()
	backend := select_backend(&cell.host, cell.allowed_modes, &mode.environment, cell.features)!
	if backend == .headless {
		return error('the environment names no allowed Wayland or X11 display server')
	}
	platform.replace_connection(platform.connect(backend, &mode.environment, StartupEnvironment{})!)
}

pub fn (platform &LinuxPlatform) apply_pending_mode() {
	mut cell := unsafe { platform.inner.get() }
	cell.gate.mutex.lock()
	mut pending := cell.pending_mode.clone()
	cell.gate.mutex.unlock()
	defer {
		pending.clear()
		unsafe { pending.free() }
	}
	if pending.len == 0 { return }
	mut requested := pending[0].clone()
	defer { requested.drop() }
	mut failure := ''.to_owned()
	platform.perform_pending(&requested) or { failure = err.msg().clone() }
	cell.gate.mutex.lock()
	cell.pending_mode.clear()
	mut waiters := cell.transition_waiter.clone()
	cell.transition_waiter.clear()
	cell.gate.mutex.unlock()
	defer {
		waiters.clear()
		unsafe { waiters.free() }
	}
	if waiters.len != 0 {
		cell.host.call_void(Call{ op: .one_shot_send, subjects: [waiters[0].clone()], flag: failure.len == 0, text: failure.clone() }) or {}
	}
}

pub fn (platform &LinuxPlatform) request_mode(mode WindowingRequest) Task {
	return platform.request_mode_checked(mode) or { failed_task(err.msg().clone()) }
}

fn (platform &LinuxPlatform) request_mode_checked(mode WindowingRequest) !Task {
	mut request := mode
	defer { request.drop() }
	mut cell := unsafe { platform.inner.get() }
	cell.gate.mutex.lock()
	pending := cell.pending_mode.len != 0
	headless := cell.connection.backend == .headless
	cell.gate.mutex.unlock()
	if pending { return failed_task('a display mode transition is already in progress') }
	if request.headless {
		if !cell.allowed_modes.headless {
			return failed_task('${cell.allowed_modes} does not allow headless mode')
		}
		if headless { return failed_task('already headless') }
	} else {
		if !headless {
			return failed_task('already windowed (${platform.compositor_name()!}); switch to headless mode first')
		}
		if select_backend(&cell.host, cell.allowed_modes, &request.environment, cell.features)! == .headless {
			return failed_task('the environment names no display server that ${cell.allowed_modes} allows')
		}
	}
	mut channel := cell.host.call(Call{ op: .one_shot_new })!
	defer { channel.drop() }
	sender := channel.resource_clone(0)!
	receiver := channel.resource_clone(1)!
	cell.gate.mutex.lock()
	cell.transition_waiter.clear()
	cell.transition_waiter << sender
	cell.pending_mode << request.clone()
	cell.gate.mutex.unlock()
	mut common := cell.common.clone()
	defer { common.drop() }
	data := common.inner.get()
	cell.host.call_void(Call{ op: .loop_wakeup, subjects: [data.signal.clone()] })!
	return cell.host.spawn_job(Job{ kind: .transition, host: cell.host.clone(), executor: data.foreground.clone(), subjects: [receiver] })
}

pub fn (platform &LinuxPlatform) set_initial_windowing(request WindowingRequest) {
	mut cell := unsafe { platform.inner.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	cell.initial_windowing.clear()
	cell.initial_windowing << request
}

pub fn (platform &LinuxPlatform) request_windowing(request WindowingRequest) Task {
	return platform.request_mode(request)
}

pub fn (platform &LinuxPlatform) run(on_finish_launching Callback) ! {
	platform.connect_initially()!
	mut finish := on_finish_launching
	mut common := platform.common_clone()
	defer {
		finish.drop()
		common.drop()
	}
	finish.invoke(finish.resource.get(), &common, &CallbackEvent{})
	mut cell := unsafe { platform.inner.get() }
	cell.gate.mutex.lock()
	if cell.event_loops.len == 0 {
		cell.gate.mutex.unlock()
		panic('App is already running')
	}
	mut event_loop := cell.event_loops[0].clone()
	cell.event_loops.clear()
	cell.gate.mutex.unlock()
	defer { event_loop.drop() }
	cell.host.call_void(Call{ op: .loop_run, subjects: [event_loop.clone()], loops: [LoopIteration{ platform: platform.downgrade() }] }) or { cell.host.log(.error, err.msg()) }
	common.emit(.quit, &CallbackEvent{}, false)
	if cell.features.x11 { cell.host.call_void(Call{ op: .wait_clipboard_handovers })! }
}

pub fn (platform &LinuxPlatform) quit() ! {
	mut common := platform.common_clone()
	defer { common.drop() }
	data := common.inner.get()
	data.host.call_void(Call{ op: .loop_stop, subjects: [data.signal.clone()] })!
}

fn (platform &LinuxPlatform) connection_call(call Call) !Reply {
	mut request := call
	mut connection := platform.connection_clone()
	defer { connection.drop() }
	request.subjects << connection.resource.clone()
	request.backend = connection.backend
	return platform.inner.get().host.call(request)
}

fn (platform &LinuxPlatform) connection_void(call Call) ! {
	mut reply := platform.connection_call(call)!
	reply.drop()
}

fn (platform &LinuxPlatform) connection_bool(call Call) !bool {
	mut reply := platform.connection_call(call)!
	defer { reply.drop() }
	return reply.flag
}

fn (platform &LinuxPlatform) connection_resources(call Call) ![]Resource {
	mut reply := platform.connection_call(call)!
	defer { reply.drop() }
	return reply.resources.clone()
}
