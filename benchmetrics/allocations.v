// SPDX-License-Identifier: Apache-2.0
module benchmetrics

pub struct Layout implements Copy {
pub:
	size      uint
	alignment uint = 8
}

pub struct Allocator implements Owned, IClone, Drop {
pub:
	resource NativeHandle = native_handle(NativeResource{ name: 'system allocator' })
	allocate fn (&NativeResource, Layout, bool) voidptr          = system_allocate
	release  fn (&NativeResource, voidptr, Layout)               = system_release
	resize   fn (&NativeResource, voidptr, Layout, uint) voidptr = system_resize
}

@[markused]
pub fn (mut allocator Allocator) drop() { allocator.resource.drop() }

fn system_allocate(_ &NativeResource, layout Layout, zeroed bool) voidptr {
	return C.bm_system_alloc(layout.size, layout.alignment, int(zeroed))
}

fn system_release(_ &NativeResource, pointer voidptr, layout Layout) {
	C.bm_system_free(pointer, layout.alignment)
}

fn system_resize(_ &NativeResource, pointer voidptr, layout Layout, new_size uint) voidptr {
	return C.bm_system_realloc(pointer, layout.size, layout.alignment, new_size)
}

pub struct CountingAllocator implements Owned, IClone, Drop {
pub:
	inner Allocator
}

pub fn counting_allocator(inner Allocator) CountingAllocator {
	return CountingAllocator{ inner: inner }
}

@[markused]
pub fn (mut allocator CountingAllocator) drop() { allocator.inner.drop() }

// Raw callers uphold the same alignment, allocation, and reallocation contracts
// as GlobalAlloc. MemoryBlock provides an actual unique V owner for safe use.
pub fn (allocator &CountingAllocator) alloc(layout Layout) voidptr {
	pointer := allocator.inner.allocate(allocator.inner.resource.resource(), layout, false)
	if !isnil(pointer) { record_allocation(layout.size) }
	return pointer
}

pub fn (allocator &CountingAllocator) alloc_zeroed(layout Layout) voidptr {
	pointer := allocator.inner.allocate(allocator.inner.resource.resource(), layout, true)
	if !isnil(pointer) { record_allocation(layout.size) }
	return pointer
}

pub fn (allocator &CountingAllocator) dealloc(pointer voidptr, layout Layout) {
	allocator.inner.release(allocator.inner.resource.resource(), pointer, layout)
	record_free(layout.size)
}

pub fn (allocator &CountingAllocator) realloc(pointer voidptr, layout Layout, new_size uint) voidptr {
	result := allocator.inner.resize(allocator.inner.resource.resource(), pointer, layout, new_size)
	if !isnil(result) {
		record_free(layout.size)
		record_allocation(new_size)
	}
	return result
}

pub struct MemoryBlock implements Owned, Drop {
pub mut:
	pointer   voidptr = unsafe { nil }
	layout    Layout
	allocator CountingAllocator
}

pub fn (allocator &CountingAllocator) block(layout Layout, zeroed bool) !MemoryBlock {
	pointer := if zeroed { allocator.alloc_zeroed(layout) } else { allocator.alloc(layout) }
	if isnil(pointer) { return error('allocator returned a null pointer') }
	return MemoryBlock{ pointer: pointer, layout: layout, allocator: allocator.clone() }
}

@[markused]
pub fn (mut block MemoryBlock) drop() {
	if !isnil(block.pointer) {
		block.allocator.dealloc(block.pointer, block.layout)
		block.pointer = unsafe { nil }
	}
	block.allocator.drop()
}

pub fn (mut block MemoryBlock) resize(size uint) ! {
	next := block.allocator.realloc(block.pointer, block.layout, size)
	if isnil(next) { return error('allocator returned a null pointer') }
	block.pointer = next
	block.layout = Layout{ size: size, alignment: block.layout.alignment }
}

pub struct AllocationStats implements Copy {
pub:
	allocations     u64
	allocated_bytes u64
	freed_bytes     u64
}

pub fn (stats AllocationStats) live_bytes() i64 {
	return i64(stats.allocated_bytes) - i64(stats.freed_bytes)
}

pub fn allocation_stats() ?AllocationStats {
	if installed() { return read_allocation_counts() }
	return none
}

pub fn shard() int {
	mut index := C.bm_shard_index()
	if index < 0 {
		index = int(C.bm_next_shard_index() % 32)
		C.bm_set_shard_index(index)
	}
	return index % 32
}

pub fn record_allocation(size uint) {
	if !installed() { C.bm_set_installed() }
	index := shard()
	C.bm_shard_add(index, 0, 1)
	C.bm_shard_add(index, 1, u64(size))
	C.bm_thread_add(0, 1)
	C.bm_thread_add(1, u64(size))
}

pub fn record_free(size uint) { C.bm_shard_add(shard(), 2, u64(size)) }

pub fn installed() bool { return C.bm_installed() != 0 }

pub fn read_calling_thread() AllocationStats {
	return AllocationStats{ allocations: C.bm_thread_read(0), allocated_bytes: C.bm_thread_read(1) }
}

pub fn read_allocation_counts() AllocationStats {
	mut allocations := u64(0)
	mut bytes := u64(0)
	mut freed := u64(0)
	for index in 0 .. 32 {
		allocations += C.bm_shard_read(index, 0)
		bytes += C.bm_shard_read(index, 1)
		freed += C.bm_shard_read(index, 2)
	}
	return AllocationStats{ allocations: allocations, allocated_bytes: bytes, freed_bytes: freed }
}

pub enum AllocationMetric {
	allocations
	allocated_bytes
}

pub fn (metric AllocationMetric) unit() string {
	return if metric == .allocations { 'allocations' } else { 'bytes' }
}

pub fn (metric AllocationMetric) read(stats AllocationStats) u64 {
	return if metric == .allocations { stats.allocations } else { stats.allocated_bytes }
}

pub struct AllocationCounter implements Owned, Drop {
pub:
	metric_kind   AllocationMetric
	counter_scope MetricScope
	format        CountFormatter
}

pub fn allocation_counter(metric AllocationMetric, scope MetricScope) !AllocationCounter {
	if !installed() {
		return error("this binary's global allocator is not bench_metrics::CountingAllocator (GPUI benchmarks install it through gpui::bench_main! unless they pass `allocator = none`)")
	}
	return AllocationCounter{ metric_kind: metric, counter_scope: scope, format: count_formatter(metric.unit()) }
}

@[markused]
pub fn (mut counter AllocationCounter) drop() { counter.format.drop() }

pub fn (counter &AllocationCounter) metric() AllocationMetric { return counter.metric_kind }

pub fn (counter &AllocationCounter) scope() MetricScope { return counter.counter_scope }

pub fn (counter &AllocationCounter) read() u64 {
	return counter.metric_kind.read(if counter.counter_scope == .process {
		read_allocation_counts()
	} else {
		read_calling_thread()
	})
}

pub fn (counter &AllocationCounter) start() u64 { return counter.read() }

pub fn (counter &AllocationCounter) end(start u64) f64 {
	return f64(sat_sub(counter.read(), start))
}

pub fn (counter &'a AllocationCounter) formatter['a]() &'a CountFormatter { return &counter.format }
