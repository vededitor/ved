module windowsevents

import sync
import sync.arc
import sync.stdatomic

struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if !mutex.initialized { return }
	mutex.value.destroy()
	mutex.initialized = false
}

struct WindowCell {
	config       Config
	shared_state SharedState
mut:
	data    State
	mutex   NativeMutex
	backend arc.Arc[windowsevents.Backend]
}

struct WindowGuard['a] implements Owned, Drop {
mut:
	data     &'a State
	cell     &'a WindowCell
	released bool
}

fn (cell &'a WindowCell) borrow_mut['a]() WindowGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return WindowGuard{ data: &inner.data, cell: cell }
}

@[markused]
fn (mut guard WindowGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

@[markused]
fn (mut window Window) drop() { window.owner.drop() }

@[markused]
fn (mut state SharedState) drop() {
	state.coordinator.drop()
	state.cursor_visible.drop()
	state.invalidate_devices.drop()
}

struct AtomicFlag {
	value u64
}

fn (flag &AtomicFlag) load() bool { return stdatomic.load_u64(&flag.value) != 0 }

fn (flag &AtomicFlag) store(value bool) {
	stdatomic.store_u64(&flag.value, if value { 1 } else { 0 })
}

fn (flag &AtomicFlag) swap(value bool) bool {
	for {
		old := stdatomic.load_u64(&flag.value)
		if stdatomic.compare_and_swap_u64(&flag.value, old, if value { 1 } else { 0 }) {
			return old != 0
		}
	}
	return false
}

pub struct DrawCoordinator {
	drawing u64
}

pub fn new_draw_coordinator() DrawCoordinator { return DrawCoordinator{} }

struct DrawWindowGuard['a] implements Owned, Drop {
	coordinator &'a DrawCoordinator
mut:
	released bool
}

fn (coordinator &'a DrawCoordinator) try_begin_draw['a]() ?DrawWindowGuard['a] {
	if !stdatomic.compare_and_swap_u64(&coordinator.drawing, 0, 1) { return none }
	return DrawWindowGuard{ coordinator: coordinator }
}

@[markused]
fn (mut guard DrawWindowGuard) drop() {
	if guard.released { return }
	stdatomic.store_u64(&guard.coordinator.drawing, 0)
	guard.released = true
}

pub fn new_shared_state() SharedState {
	return SharedState{ coordinator: arc.new(new_draw_coordinator()), cursor_visible: arc.new(AtomicFlag{ value: 1 }), invalidate_devices: arc.new(AtomicFlag{}) }
}

pub fn (state &SharedState) is_cursor_visible() bool { return state.cursor_visible.get().load() }

pub fn (state &SharedState) set_cursor_visible(value bool) {
	state.cursor_visible.get().store(value)
}

pub fn (state &SharedState) devices_invalidated() bool {
	return state.invalidate_devices.get().load()
}

pub fn new_window(backend Backend, config Config, initial Snapshot, shared_state SharedState) Window {
	owner := arc.new(WindowCell{ backend: arc.new(backend), config: config, shared_state: shared_state, data: State{ value: initial, callbacks: []CallbackSlot{len: 12} } })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return Window{ owner: owner }
}

pub fn (window &Window) snapshot() Snapshot {
	guard := window.owner.get().borrow_mut()
	value := guard.data.value
	drop_owned(guard)
	return value
}

pub fn (window &Window) set_state(value Snapshot) {
	mut guard := window.owner.get().borrow_mut()
	guard.data.value = value
	drop_owned(guard)
}

pub fn (window &Window) on(kind CallbackKind, callback Callback) {
	mut guard := window.owner.get().borrow_mut()
	mut replaced := []arc.Arc[windowsevents.Callback]{}
	for guard.data.callbacks[int(kind)].owners.len > 0 {
		replaced << guard.data.callbacks[int(kind)].owners.pop()
	}
	guard.data.callbacks[int(kind)].owners << arc.new(callback)
	drop_owned(guard)
	for replaced.len > 0 {
		mut old := replaced.pop()
		old.drop()
	}
}

pub fn (window &Window) set_input_handler(handler InputHandler) {
	mut guard := window.owner.get().borrow_mut()
	mut replaced := []arc.Arc[windowsevents.InputHandler]{}
	for guard.data.input_handlers.len > 0 { replaced << guard.data.input_handlers.pop() }
	guard.data.input_handlers << arc.new(handler)
	drop_owned(guard)
	for replaced.len > 0 {
		mut old := replaced.pop()
		old.drop()
	}
}

pub fn (window &Window) set_accessibility(adapter arc.Arc[windowsevents.NativeHandle]) {
	mut guard := window.owner.get().borrow_mut()
	mut replaced := []arc.Arc[windowsevents.NativeHandle]{}
	for guard.data.a11y.len > 0 { replaced << guard.data.a11y.pop() }
	guard.data.a11y << adapter
	drop_owned(guard)
	for replaced.len > 0 {
		mut old := replaced.pop()
		old.drop()
	}
}

fn (window &Window) take_callback(kind CallbackKind) []arc.Arc[windowsevents.Callback] {
	mut guard := window.owner.get().borrow_mut()
	if guard.data.callbacks[int(kind)].owners.len == 0 {
		drop_owned(guard)
		return []arc.Arc[windowsevents.Callback]{}
	}
	owner := guard.data.callbacks[int(kind)].owners.pop()
	drop_owned(guard)
	return [owner]
}

fn (window &Window) restore_callback(kind CallbackKind, owners []arc.Arc[windowsevents.Callback]) {
	mut guard := window.owner.get().borrow_mut()
	mut replaced := []arc.Arc[windowsevents.Callback]{}
	for guard.data.callbacks[int(kind)].owners.len > 0 {
		replaced << guard.data.callbacks[int(kind)].owners.pop()
	}
	guard.data.callbacks[int(kind)].owners = owners
	drop_owned(guard)
	for replaced.len > 0 {
		mut old := replaced.pop()
		old.drop()
	}
}

fn (window &Window) invoke_callback(kind CallbackKind, event CallbackEvent) !CallbackReply {
	owners := window.take_callback(kind)
	if owners.len == 0 { return CallbackReply{} }
	result := owners[0].get().invoke(&owners[0].get().resource, window, &event) or {
		window.restore_callback(kind, owners)
		return err
	}
	window.restore_callback(kind, owners)
	return CallbackReply{ ...result, present: true }
}

fn native_call(backend &arc.Arc[windowsevents.Backend], call NativeCall) !NativeReply {
	return backend.get().call(&backend.get().resource, &call)
}

fn (window &Window) call(call NativeCall) !NativeReply {
	return native_call(&window.owner.get().backend, call)
}

fn (window &Window) log(level LogLevel, message string) {
	window.owner.get().backend.get().log(&window.owner.get().backend.get().resource, level, &message)
}

fn (window &Window) log_call(call NativeCall) {
	_ := window.call(call) or {
		window.log(.error, err.msg())
		return
	}
}

fn (window &Window) defer_task(kind DeferredKind, active bool) ! {
	window.owner.get().backend.get().defer_task(&window.owner.get().backend.get().resource, DeferredTask{ window: window.clone(), kind: kind, activated: active })!
}

fn (window &Window) take_input_handler() []arc.Arc[windowsevents.InputHandler] {
	mut guard := window.owner.get().borrow_mut()
	if guard.data.input_handlers.len == 0 {
		drop_owned(guard)
		return []arc.Arc[windowsevents.InputHandler]{}
	}
	owner := guard.data.input_handlers.pop()
	drop_owned(guard)
	return [owner]
}

fn (window &Window) restore_input_handler(owners []arc.Arc[windowsevents.InputHandler]) {
	mut guard := window.owner.get().borrow_mut()
	mut replaced := []arc.Arc[windowsevents.InputHandler]{}
	for guard.data.input_handlers.len > 0 { replaced << guard.data.input_handlers.pop() }
	guard.data.input_handlers = owners
	drop_owned(guard)
	for replaced.len > 0 {
		mut old := replaced.pop()
		old.drop()
	}
}

fn (window &Window) with_input_handler(request InputRequest) !InputReply {
	owners := window.take_input_handler()
	if owners.len == 0 { return InputReply{} }
	result := owners[0].get().call(&owners[0].get().resource, window, &request) or {
		window.restore_input_handler(owners)
		return err
	}
	window.restore_input_handler(owners)
	return InputReply{ ...result, present: true }
}

fn (window &Window) with_input_handler_and_scale_factor() !OptionalPoint {
	owners := window.take_input_handler()
	if owners.len == 0 { return OptionalPoint{} }
	scale := window.snapshot().scale_factor
	result := input_caret_position(window, owners[0].get(), scale) or {
		window.restore_input_handler(owners)
		return err
	}
	window.restore_input_handler(owners)
	return result
}

fn input_caret_position(window &Window, handler &InputHandler, scale f32) !OptionalPoint {
	selection := handler.call(&handler.resource, window, &InputRequest{ kind: .selected_text_range, reversed: false })!
	range := selection.range or { return OptionalPoint{} }
	result := handler.call(&handler.resource, window, &InputRequest{ kind: .bounds_for_range, range: range })!
	bounds := result.bounds or { return OptionalPoint{} }
	return OptionalPoint{ value: DevicePoint{ x: int(bounds.origin.x * scale), y: int(bounds.origin.y * scale) + int(bounds.size.height * scale) / 2 } }
}
