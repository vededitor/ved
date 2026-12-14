// SPDX-License-Identifier: Apache-2.0
// Test-only exact counter backend for the native hdrhistogram adapter. These
// callbacks validate local policy without pretending to implement HDR bucketing.
module testsupport

import modules.gpui.gpuiprofiler
import sync.arc

struct HistogramHost {
mut:
	next_id       u64
	samples       map[u64][]u64
	logs          []string
	closed        int
	digits        []int
	fail_record   bool
	fail_subtract bool
}

fn release_host(id u64) {
	mut state := unsafe { &HistogramHost(voidptr(id)) }
	unsafe {
		state.samples.free()
		state.logs.free()
		state.digits.free()
		free(state)
	}
}

fn fixture_histogram_create(native &gpuiprofiler.NativeResource, digits int) !u64 {
	mut state := unsafe { &HistogramHost(voidptr(native.id)) }
	if digits < 1 || digits > 5 { return error('fixture precision out of range') }
	state.next_id++
	state.samples[state.next_id] = []u64{}
	state.digits << digits
	return state.next_id
}

fn fixture_histogram_clone(native &gpuiprofiler.NativeResource, handle u64) u64 {
	mut state := unsafe { &HistogramHost(voidptr(native.id)) }
	assert handle in state.samples
	cloned_values := state.samples[handle].clone()
	state.next_id++
	state.samples[state.next_id] = cloned_values
	return state.next_id
}

fn fixture_histogram_close(native &gpuiprofiler.NativeResource, handle u64) {
	mut state := unsafe { &HistogramHost(voidptr(native.id)) }
	assert handle in state.samples
	state.samples.delete(handle)
	state.closed++
}

fn fixture_histogram_record(native &gpuiprofiler.NativeResource, handle u64, value u64) ! {
	mut state := unsafe { &HistogramHost(voidptr(native.id)) }
	assert handle in state.samples
	if state.fail_record { return error('fixture record failure') }
	mut values := state.samples[handle].clone()
	values << value
	state.samples[handle] = values
}

fn fixture_histogram_count(native &gpuiprofiler.NativeResource, handle u64, low u64, high u64) u64 {
	state := unsafe { &HistogramHost(voidptr(native.id)) }
	assert handle in state.samples
	mut count := u64(0)
	for value in state.samples[handle] { if low <= value && value <= high { count++ } }
	return count
}

fn fixture_histogram_length(native &gpuiprofiler.NativeResource, handle u64) u64 {
	state := unsafe { &HistogramHost(voidptr(native.id)) }
	assert handle in state.samples
	return u64(state.samples[handle].len)
}

fn fixture_histogram_subtract(native &gpuiprofiler.NativeResource, handle u64, earlier u64) ! {
	mut state := unsafe { &HistogramHost(voidptr(native.id)) }
	assert handle in state.samples && earlier in state.samples
	if state.fail_subtract {
		// Exercise the caller's fallback even when a native failure mutated its
		// destination before discovering that subtraction was not possible.
		state.samples[handle] = []u64{}
		return error('fixture subtract failure')
	}
	mut values := state.samples[handle].clone()
	for value in state.samples[earlier] {
		index := values.index(value)
		if index < 0 { return error('fixture count underflow') }
		values.delete(index)
	}
	state.samples[handle] = values
}

fn fixture_histogram_log(native &gpuiprofiler.NativeResource, text &string) {
	mut state := unsafe { &HistogramHost(voidptr(native.id)) }
	state.logs << text.clone()
}

pub fn histogram_factory() gpuiprofiler.HistogramFactory {
	state := &HistogramHost{}
	resource := arc.new(gpuiprofiler.NativeResource{ id: unsafe { u64(voidptr(state)) }, release: release_host })
	return gpuiprofiler.HistogramFactory{
		resource:      resource
		create:        fixture_histogram_create
		clone_handle:  fixture_histogram_clone
		close:         fixture_histogram_close
		record:        fixture_histogram_record
		count_between: fixture_histogram_count
		length:        fixture_histogram_length
		subtract:      fixture_histogram_subtract
		log:           fixture_histogram_log
	}
}

pub fn logs(factory &gpuiprofiler.HistogramFactory) []string {
	state := unsafe { &HistogramHost(voidptr(factory.resource.get().id)) }
	return state.logs.clone()
}

pub fn closed(factory &gpuiprofiler.HistogramFactory) int {
	state := unsafe { &HistogramHost(voidptr(factory.resource.get().id)) }
	return state.closed
}

pub fn precisions(factory &gpuiprofiler.HistogramFactory) []int {
	state := unsafe { &HistogramHost(voidptr(factory.resource.get().id)) }
	return state.digits.clone()
}

pub fn fail_records(factory &gpuiprofiler.HistogramFactory, enabled bool) {
	mut state := unsafe { &HistogramHost(voidptr(factory.resource.get().id)) }
	state.fail_record = enabled
}

pub fn fail_subtraction(factory &gpuiprofiler.HistogramFactory, enabled bool) {
	mut state := unsafe { &HistogramHost(voidptr(factory.resource.get().id)) }
	state.fail_subtract = enabled
}
