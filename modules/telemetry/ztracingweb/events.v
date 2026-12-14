// SPDX-License-Identifier: Apache-2.0
// Translation of crates/ztracing/src/web.rs.
module ztracingweb

import sync.arc

#include "@VMODROOT/modules/telemetry/ztracingweb/native.h"
fn C.zed_trace_lock_new() voidptr
fn C.zed_trace_lock(voidptr)
fn C.zed_trace_unlock(voidptr)
fn C.zed_trace_notify(voidptr)
fn C.zed_trace_wait(voidptr)
fn C.zed_trace_await_receiver(voidptr)
fn C.zed_trace_lock_free(voidptr)
fn C.zed_trace_source_thread_id() u32

pub const event_buffer_capacity = 65_536
pub const report_batch_size = 4_096

pub enum EventKind { new_span enter exit close }

pub struct Event implements IClone {
pub:
	kind EventKind
	span_id u64
	target string
	name string
	source_thread_id u32
	timestamp f64
}

struct ChannelCore implements Drop {
	lock voidptr
mut:
	events []Event
	sender_open bool = true
	receiver_open bool = true
	dropped uint
}

@[markused]
fn (mut core ChannelCore) drop() {
	core.events.clear()
	C.zed_trace_lock_free(core.lock)
}

pub struct PerformanceLayer implements Owned, Drop {
	channel arc.Arc[ChannelCore]
}

pub struct PerformanceReporter implements Owned, Drop {
	channel arc.Arc[ChannelCore]
}

pub fn performance_layer() (PerformanceLayer, PerformanceReporter) {
	channel := arc.new(ChannelCore{lock: C.zed_trace_lock_new()})
	return PerformanceLayer{channel.clone()}, PerformanceReporter{channel}
}

@[markused]
pub fn (mut layer PerformanceLayer) drop() {
	mut core := unsafe { layer.channel.get() }
	C.zed_trace_lock(core.lock)
	core.sender_open = false
	C.zed_trace_notify(core.lock)
	C.zed_trace_unlock(core.lock)
	layer.channel.drop()
}

@[markused]
pub fn (mut reporter PerformanceReporter) drop() {
	mut core := unsafe { reporter.channel.get() }
	C.zed_trace_lock(core.lock)
	core.receiver_open = false
	core.events.clear()
	C.zed_trace_unlock(core.lock)
	reporter.channel.drop()
}

// Interior mutations are confined to the locked channel boundary. Public
// layers retain the Arc and never expose mutable aliases to queue storage.
pub fn (layer &PerformanceLayer) dropped_event_count() uint {
	core := layer.channel.get()
	C.zed_trace_lock(core.lock)
	count := core.dropped
	C.zed_trace_unlock(core.lock)
	return count
}

pub fn (layer &PerformanceLayer) send(event Event) {
	mut core := unsafe { layer.channel.get() }
	C.zed_trace_lock(core.lock)
	defer { C.zed_trace_unlock(core.lock) }
	if !core.receiver_open || core.events.len == event_buffer_capacity {
		core.dropped++
		return
	}
	core.events << event
	C.zed_trace_notify(core.lock)
}

pub struct SpanMetadata implements IClone {
pub:
	target string
	name string
}

pub fn (layer &PerformanceLayer) on_new_span(span_id u64, metadata ?&SpanMetadata) {
	if data := metadata {
		layer.send(Event{kind: .new_span, span_id: span_id, target: data.target.clone(), name: data.name.clone()})
	}
}

pub fn (layer &PerformanceLayer) on_enter[H](span_id u64, mut context ThreadContext, mut host H) {
	timestamp := absolute_now(mut context, mut host) or { return }
	layer.send(Event{kind: .enter, span_id: span_id, source_thread_id: source_thread_id(), timestamp: timestamp})
}

pub fn (layer &PerformanceLayer) on_exit[H](span_id u64, mut context ThreadContext, mut host H) {
	timestamp := absolute_now(mut context, mut host) or { return }
	layer.send(Event{kind: .exit, span_id: span_id, source_thread_id: source_thread_id(), timestamp: timestamp})
}

pub fn (layer &PerformanceLayer) on_close(span_id u64) {
	layer.send(Event{kind: .close, span_id: span_id})
}

fn (reporter &PerformanceReporter) try_receive() ?Event {
	mut core := unsafe { reporter.channel.get() }
	C.zed_trace_lock(core.lock)
	defer { C.zed_trace_unlock(core.lock) }
	if core.events.len == 0 { return none }
	return core.events.pop_left()
}

fn (reporter &PerformanceReporter) sender_is_open() bool {
	core := reporter.channel.get()
	C.zed_trace_lock(core.lock)
	is_open := core.sender_open
	C.zed_trace_unlock(core.lock)
	return is_open
}

// Queue inspection and waiting share the enqueue/close mutex. A send after
// try_receive but before this call is observed before any wait; a later send
// wakes the atomically released condition wait. Spurious wakeups recheck both
// predicates. This is the native executor adapter for async_channel::recv.
fn (reporter &PerformanceReporter) wait_for_events() {
	core := reporter.channel.get()
	C.zed_trace_lock(core.lock)
	for core.events.len == 0 && core.sender_open {
		C.zed_trace_wait(core.lock)
	}
	C.zed_trace_unlock(core.lock)
}

fn (reporter &PerformanceReporter) dropped() uint {
	core := reporter.channel.get()
	C.zed_trace_lock(core.lock)
	count := core.dropped
	C.zed_trace_unlock(core.lock)
	return count
}

pub struct CompletedMeasure implements IClone {
pub:
	name string
	source_thread_id u32
	start f64
	duration f64
}

struct SpanState {
mut:
	display_name string
	active_entries map[u32][]f64
}

pub struct ReporterState {
mut:
	spans map[u64]SpanState
}

pub fn (mut state ReporterState) process(event Event, mut completed []CompletedMeasure) {
	match event.kind {
		.new_span {
			state.spans[event.span_id] = SpanState{display_name: '${event.target}::${event.name}'}
		}
		.enter {
			if mut span := state.spans[event.span_id] {
				span.active_entries[event.source_thread_id] << event.timestamp
			}
		}
		.exit {
			if mut span := state.spans[event.span_id] {
				if event.source_thread_id in span.active_entries {
					if span.active_entries[event.source_thread_id].len > 0 {
						start := span.active_entries[event.source_thread_id].pop()
						if span.active_entries[event.source_thread_id].len == 0 { span.active_entries.delete(event.source_thread_id) }
						delta := event.timestamp - start
						completed << CompletedMeasure{
							name: span.display_name.clone()
							source_thread_id: event.source_thread_id
							start: start
							duration: if delta > 0 { delta } else { 0 }
						}
					}
				}
			}
		}
		.close { state.spans.delete(event.span_id) }
	}
}

pub fn (reporter PerformanceReporter) run[H](mut context ThreadContext, mut host H) {
	run_reporter(reporter, mut context, mut host)
}

fn run_reporter[H](reporter PerformanceReporter, mut context ThreadContext, mut host H) {
	defer { drop_owned(reporter) }
	perf := performance(mut context, mut host) or {
		host.error_message('browser performance tracing requires globalThis.performance')
		return
	}
	origin := host.time_origin(perf)
	mut state := ReporterState{}
	mut completed := []CompletedMeasure{}
	mut reported_dropped := uint(0)
	for {
		first := reporter.try_receive() or {
			if !reporter.sender_is_open() { break }
			reporter.wait_for_events()
			continue
		}
		state.process(first, mut completed)
		mut processed := 1
		for processed < report_batch_size {
			event := reporter.try_receive() or { break }
			state.process(event, mut completed)
			processed++
		}
		for completed.len > 0 {
			measure := completed.pop_left()
			report_measure(perf, origin, measure, mut host)
		}
		dropped := reporter.dropped()
		if dropped != reported_dropped {
			host.warn('browser performance tracing dropped ${dropped - reported_dropped} events')
			reported_dropped = dropped
		}
	}
}
