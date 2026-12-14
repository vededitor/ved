// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import sync.arc
import modules.extensions.wasmhostv080 as api

const global_engines = arc.new(EngineRegistry{ data: EngineRegistryData{} })
const global_caches = arc.new(CacheRegistry{ data: CacheRegistryData{} })

pub struct EngineRegistry implements Drop {
	data shared EngineRegistryData
}

struct EngineRegistryData {
mut:
	engines []api.Handle
}

struct CacheRegistry implements Drop {
	data shared CacheRegistryData
}

struct CacheRegistryData {
mut:
	caches []arc.Arc[IncrementalCompilationCache]
}

pub fn new_engine_registry() EngineRegistry { return EngineRegistry{ data: EngineRegistryData{} } }

fn (mut registry EngineRegistry) drop() {
	borrowed_data := &registry

	lock borrowed_data.data {
		borrowed_data.data.engines = []api.Handle{}
	}
}

fn (mut registry CacheRegistry) drop() {
	borrowed_data := &registry

	lock borrowed_data.data {
		borrowed_data.data.caches = []arc.Arc[IncrementalCompilationCache]{}
	}
}

// Async support introduces the issue that extension execution happens during `Future::poll`,
// which could block an async thread.
// https://docs.rs/wasmtime/latest/wasmtime/struct.Config.html#execution-in-poll
//
// Epoch interruption is a lightweight mechanism to allow the extensions to yield control
// back to the executor at regular intervals.
// It might be safer to do this on a non-async thread to make sure it makes progress
// regardless of if extensions are blocking.
// However, due to our current setup, this isn't a likely occurrence and we'd rather
// not have a dedicated thread just for this. If it becomes an issue, we can consider
// creating a separate thread for epoch interruption.
// Somewhat arbitrary interval, as it isn't a guaranteed interval.
// But this is a rough upper bound for how long the extension execution can block on
// `Future::poll`.
// Exit the loop and thread once the engine is dropped.
pub fn wasm_engine(executor &api.Handle, runtime Runtime) api.Handle {
	return wasm_engine_with_registry(executor, runtime, global_engines.get())
}

pub fn wasm_engine_with_registry(executor &api.Handle, runtime Runtime, registry &EngineRegistry) api.Handle {
	lock registry.data {
		if registry.data.engines.len == 0 {
			engine := runtime.new_engine(EngineConfig{}, cache_store(runtime)) or { panic(err.msg()) }
			ticker := EpochTicker{ engine: engine.downgrade(), executor: executor.clone() }
			runtime.detach_epoch_task(executor.clone(), ticker)
			registry.data.engines << engine
		}
		return registry.data.engines[0].clone()
	}
}

pub fn cache_store(runtime Runtime) arc.Arc[IncrementalCompilationCache] {
	borrowed_data := global_caches.get()

	lock borrowed_data.data {
		if borrowed_data.data.caches.len == 0 {
			borrowed_data.data.caches << arc.new(new_incremental_compilation_cache(runtime))
		}
		return borrowed_data.data.caches[0].clone()
	}
}

/// Wrapper around a mini-moka bounded cache for storing incremental compilation artifacts.
/// Since wasm modules have many similar elements, this can save us a lot of work at the
/// cost of a small memory footprint. However, we don't want this to be unbounded, so we use
/// a LFU/LRU cache to evict less used cache entries.
// Cap this at 32 MB for now. Our extensions turn into roughly 512kb in the cache,
// which means we could store 64 completely novel extensions in the cache, but in
// practice we will more than that, which is more than enough for our use case.
pub fn new_incremental_compilation_cache(runtime Runtime) IncrementalCompilationCache {
	return IncrementalCompilationCache{
		cache: runtime.new_cache(CacheConfig{
			max_capacity: 32 * 1024 * 1024
			weight:       compilation_cache_weight
		})
	}
}

pub fn compilation_cache_weight(key_len u64, value_len u64) u32 {
	maximum := u64(0xffffffff)
	if key_len > maximum || value_len > maximum || key_len > maximum - value_len {
		return u32(maximum)
	}
	return u32(key_len + value_len)
}

pub fn (cache &IncrementalCompilationCache) get(key &[]u8) ?[]u8 {
	return cache.cache.get(key)
}

pub fn (cache &IncrementalCompilationCache) insert(key &[]u8, value []u8) bool {
	cache.cache.insert(key.clone(), value)
	return true
}

pub struct EpochTicker implements Owned {
mut:
	engine   api.WeakHandle @[required]
	executor api.Handle     @[required]
	timers   []api.Job[api.Unit]
	done     bool
}

// Polling is performed by the detached background executor task. The weak
// engine is upgraded only after a timer fires, so the timer never keeps it alive.
pub fn (mut ticker EpochTicker) poll(runtime Runtime) bool {
	assert !ticker.done, 'polled completed epoch task'
	if ticker.timers.len == 0 { ticker.timers << runtime.timer(ticker.executor.clone(), 100) }
	mut elapsed := ticker.timers[0].poll()
	if elapsed.state == .pending { return false }
	if elapsed.state == .failed { panic(elapsed.take_error().msg()) }
	ticker.timers = []api.Job[api.Unit]{}
	if engine := ticker.engine.upgrade() {
		increment_owned_epoch(engine, runtime)
		return false
	}
	ticker.done = true
	return true
}

fn increment_owned_epoch(engine api.Handle, runtime Runtime) {
	mut owned := engine
	runtime.increment_epoch(&owned)
	owned.drop()
}
