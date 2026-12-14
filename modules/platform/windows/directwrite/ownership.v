module directwrite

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

struct StateCell {
mut:
	data  State
	mutex NativeMutex
}

struct StateGuard['a] implements Owned, Drop {
mut:
	data     &'a State
	cell     &'a StateCell
	released bool
}

fn new_state_cell(data State) arc.Arc[directwrite.StateCell] {
	owner := arc.new(StateCell{ data: data })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

fn (cell &'a StateCell) borrow_mut['a]() StateGuard['a] {
	mut inner := unsafe { cell }
	assert inner.mutex.initialized
	inner.mutex.value.lock()
	return StateGuard{ data: &inner.data, cell: cell }
}

@[markused]
fn (mut guard StateGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

@[markused]
fn (mut registration Registration) drop() {
	if registration.registered {
		registration.registered = false
		_ := native_call(&registration.backend, NativeCall{ op: .unregister_loader, target: registration.factory.get().id(), other: registration.loader.get().id() }) or { NativeReply{} }
	}
	registration.factory.drop()
	registration.loader.drop()
	registration.backend.drop()
}

fn native_call(backend &arc.Arc[directwrite.Backend], call NativeCall) !NativeReply {
	return backend.get().call(&backend.get().resource, &call)
}

fn native_handle(backend &arc.Arc[directwrite.Backend], call NativeCall) !arc.Arc[directwrite.NativeHandle] {
	reply := native_call(backend, call)!
	defer { drop_owned(reply) }
	return reply.handle() or { return error('directwrite native operation returned no COM handle') }
}

fn (components &Components) call(call NativeCall) !NativeReply {
	return native_call(&components.backend, call)
}

fn (components &Components) handle(call NativeCall) !arc.Arc[directwrite.NativeHandle] {
	return native_handle(&components.backend, call)
}

fn (components &Components) log(level LogLevel, message string) {
	components.backend.get().log(&components.backend.get().resource, level, &message)
}
