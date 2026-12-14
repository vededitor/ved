module metalrenderer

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

struct PoolCell {
mut:
	data  InstanceBufferPool
	mutex NativeMutex
}

struct PoolGuard['a] implements Owned, Drop {
mut:
	data     &'a InstanceBufferPool
	cell     &'a PoolCell
	released bool
}

fn (cell &'a PoolCell) borrow_mut['a]() PoolGuard['a] {
	mut inner := unsafe { cell }
	assert inner.mutex.initialized
	inner.mutex.value.lock()
	return PoolGuard{ data: &inner.data, cell: cell }
}

@[markused]
fn (mut guard PoolGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

struct CompletionCell {
	pool Context
mut:
	resources []FrameResources
	mutex     NativeMutex
}

struct CompletionGuard['a] implements Owned, Drop {
mut:
	cell     &'a CompletionCell
	released bool
}

fn (cell &'a CompletionCell) borrow_mut['a]() CompletionGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return CompletionGuard{ cell: cell }
}

@[markused]
fn (mut guard CompletionGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

pub fn new_context() Context {
	owner := arc.new(PoolCell{ data: default_instance_buffer_pool() })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return Context{ owner: owner }
}

pub fn (context &Context) buffer_size() u64 {
	guard := context.owner.get().borrow_mut()
	size := guard.data.buffer_size
	drop_owned(guard)
	return size
}

pub fn (context &Context) reset(size u64) {
	mut guard := context.owner.get().borrow_mut()
	guard.data.reset(size)
	drop_owned(guard)
}

fn new_completion(pool Context, resources FrameResources) FrameCompletion {
	owner := arc.new(CompletionCell{ pool: pool, resources: [resources] })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return FrameCompletion{ owner: owner }
}

pub fn (completion &FrameCompletion) complete() {
	mut guard := completion.owner.get().borrow_mut()
	if guard.cell.resources.len == 0 {
		drop_owned(guard)
		return
	}
	mut resources := guard.cell.resources.pop()
	drop_owned(guard)
	defer { drop_owned(resources) }
	buffer := resources.buffers.pop()
	mut pool_guard := completion.owner.get().pool.owner.get().borrow_mut()
	pool_guard.data.release(buffer)
	drop_owned(pool_guard)
}

fn native_call(backend &arc.Arc[metalrenderer.Backend], call NativeCall) !NativeReply {
	return backend.get().call(&backend.get().resource, &call)
}

fn native_handle(backend &arc.Arc[metalrenderer.Backend], call NativeCall) !arc.Arc[metalrenderer.NativeHandle] {
	reply := native_call(backend, call)!
	defer { drop_owned(reply) }
	return reply.handle() or { return error('metalrenderer native operation returned no retained object') }
}

fn (renderer &MetalRenderer) call(call NativeCall) !NativeReply {
	return native_call(&renderer.backend, call)
}

fn (renderer &MetalRenderer) handle(call NativeCall) !arc.Arc[metalrenderer.NativeHandle] {
	return native_handle(&renderer.backend, call)
}

fn native_log(backend &arc.Arc[metalrenderer.Backend], level LogLevel, message string) {
	backend.get().log(&backend.get().resource, level, &message)
}

fn (renderer &MetalRenderer) log(level LogLevel, message string) {
	native_log(&renderer.backend, level, message)
}
