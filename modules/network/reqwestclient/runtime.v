// SPDX-License-Identifier: Apache-2.0
module reqwestclient

import sync
import sync.arc

pub struct RuntimeFactoryApi {
pub:
	try_current  fn (u64) ?NativeHandle            = no_current_runtime
	create       fn (u64, u32, bool) !NativeHandle = no_runtime_factory
	log_fallback fn (u64) = ignore_runtime_log
}

fn no_current_runtime(_ u64) ?NativeHandle { return none }

fn no_runtime_factory(_ u64, _ u32, _ bool) !NativeHandle {
	return error('Tokio runtime adapter is not connected')
}

fn ignore_runtime_log(_ u64) {}

pub struct RuntimeFactory implements Drop {
	context NativeHandle
	api     RuntimeFactoryApi
}

pub fn (factory &RuntimeFactory) clone() RuntimeFactory {
	return RuntimeFactory{ context: factory.context.clone(), api: factory.api }
}

pub fn (mut factory RuntimeFactory) drop() { factory.context.drop() }

@[heap]
struct RuntimeState {
mut:
	handles []NativeHandle
}

struct RegistryCore implements Drop {
mut:
	mutex &sync.Mutex   @[required]
	state &RuntimeState @[required]
}

fn (mut core RegistryCore) drop() {
	for core.state.handles.len > 0 {
		mut owned_runtime := core.state.handles.pop()
		owned_runtime.drop()
	}
	unsafe {
		core.state.handles.free()
		free(core.state)
	}
	core.mutex.destroy()
	unsafe { free(core.mutex) }
}

pub struct RuntimeRegistry implements Drop {
	core arc.Arc[RegistryCore]
}

pub fn new_runtime_registry() RuntimeRegistry {
	return RuntimeRegistry{ core: arc.new(RegistryCore{ mutex: sync.new_mutex(), state: &RuntimeState{} }) }
}

pub fn (registry &RuntimeRegistry) clone() RuntimeRegistry {
	return RuntimeRegistry{ core: registry.core.clone() }
}

pub fn (mut registry RuntimeRegistry) drop() { registry.core.drop() }

// The host owns one registry for its application lifetime; clones preserve the
// source OnceLock's shared, serialized one-time initialization without globals.
pub fn runtime(registry &RuntimeRegistry, factory &RuntimeFactory) !NativeHandle {
	core := registry.core.get()
	mut mutex := unsafe { core.mutex }
	mutex.lock()
	defer { mutex.unlock() }
	mut state := unsafe { core.state }
	if state.handles.len == 0 {
		// Since we now have two executors, let's try to keep our footprint small
		value := factory.api.create(factory.context.id(), 1, true)!
		state.handles << value
	}
	return state.handles[0].clone()
}
