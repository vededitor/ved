module nativeviews

import sync
import sync.arc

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
mut:
	data  WindowState
	mutex NativeMutex
}

struct WindowGuard['a] implements Owned, Drop {
mut:
	data     &'a WindowState
	cell     &'a WindowCell
	released bool
}

fn (cell &'a WindowCell) borrow_mut['a]() WindowGuard['a] {
	mut inner := unsafe { cell }
	assert inner.mutex.initialized
	inner.mutex.value.lock()
	return WindowGuard{ data: &inner.data, cell: cell }
}

fn (cell &'a WindowCell) try_borrow_mut['a]() ?WindowGuard['a] {
	mut inner := unsafe { cell }
	assert inner.mutex.initialized
	if !inner.mutex.value.try_lock() { return none }
	return WindowGuard{ data: &inner.data, cell: cell }
}

@[markused]
fn (mut guard WindowGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

struct ClassCell {
mut:
	value ?u64
	mutex NativeMutex
}

struct ClassGuard['a] implements Owned, Drop {
mut:
	cell     &'a ClassCell
	released bool
}

fn (cell &'a ClassCell) borrow_mut['a]() ClassGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return ClassGuard{ cell: cell }
}

@[markused]
fn (mut guard ClassGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

pub fn new_runtime(backend Backend) Runtime {
	classes := arc.new(ClassCell{})
	{
		mut cell := unsafe { classes.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return Runtime{ backend: arc.new(backend), classes: classes }
}

pub fn (runtime &Runtime) clone() Runtime {
	return Runtime{ backend: runtime.backend.clone(), classes: runtime.classes.clone() }
}

@[markused]
fn (mut runtime Runtime) drop() {
	runtime.backend.drop()
	runtime.classes.drop()
}

@[markused]
fn (mut window WeakWindow) drop() {
	window.state.drop()
	window.runtime.drop()
}

pub fn new_window_state(data WindowState, runtime &Runtime) WindowRef {
	state := arc.new(WindowCell{ data: data })
	{
		mut cell := unsafe { state.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return WindowRef{ state: state, runtime: runtime.clone() }
}

pub fn (window &WindowRef) clone() WindowRef {
	return WindowRef{ state: window.state.clone(), runtime: window.runtime.clone() }
}

pub fn (window &WindowRef) downgrade() WeakWindow {
	return WeakWindow{ state: window.state.downgrade(), runtime: window.runtime.clone() }
}

pub fn (window &WeakWindow) upgrade() ?WindowRef {
	state := window.state.upgrade() or { return none }
	return WindowRef{ state: state, runtime: window.runtime.clone() }
}

fn (runtime &Runtime) call(call NativeCall) !NativeReply {
	return runtime.backend.get().call(&runtime.backend.get().owner, &call)
}

fn (window &WindowRef) call(call NativeCall) !NativeReply { return window.runtime.call(call) }

fn (runtime &Runtime) window_state_if_set(object u64) !OptionalWindow {
	return runtime.backend.get().lookup_window(&runtime.backend.get().owner, object)
}
