module ztracingweb

struct Recorded {
	name string
	options MeasureOptions
}

struct BrowserHost {
mut:
	available bool = true
	origin f64 = 100
	time f64 = 10
	lookups int
	fail_operation string
	records []Recorded
	warnings []string
	errors []string
}

fn (mut host BrowserHost) global_performance() ?Performance {
	host.lookups++
	if !host.available { return none }
	return Performance{1}
}
fn (host &BrowserHost) time_origin(performance Performance) f64 { return host.origin }
fn (host &BrowserHost) now(performance Performance) f64 { return host.time }
fn (mut host BrowserHost) warn(message string) { host.warnings << message }
fn (mut host BrowserHost) error_message(message string) { host.errors << message }
fn (mut host BrowserHost) error_pair(message string, detail string) { host.errors << '${message}: ${detail}' }
fn (mut host BrowserHost) set_start(mut options MeasureOptions, start f64) ! {
	if host.fail_operation == 'set measure start' { return error('rejected') }
	options.start = start
}
fn (mut host BrowserHost) set_duration(mut options MeasureOptions, duration f64) ! {
	if host.fail_operation == 'set measure duration' { return error('rejected') }
	options.duration = duration
}
fn (mut host BrowserHost) set_source_thread(mut detail MeasureDetail, source u32) ! {
	if host.fail_operation == 'set measure source thread' { return error('rejected') }
	detail.source_thread_id = source
}
fn (mut host BrowserHost) set_detail(mut options MeasureOptions, detail MeasureDetail) ! {
	if host.fail_operation == 'set measure detail' { return error('rejected') }
	options.detail = detail
}
fn (mut host BrowserHost) measure(performance Performance, name &string, options &MeasureOptions) ! {
	if host.fail_operation == 'measure' { return error('rejected') }
	assert performance.native_id == 1
	host.records << Recorded{name.clone(), *options}
}

fn test_pairs_reentrant_events_per_thread_and_clamps_duration() {
	mut state := ReporterState{}
	mut completed := []CompletedMeasure{}
	state.process(Event{kind: .new_span, span_id: 1, target: 'editor', name: 'layout'}, mut completed)
	for timestamp in [10.0, 12.0] {
		state.process(Event{kind: .enter, span_id: 1, source_thread_id: 2, timestamp: timestamp}, mut completed)
	}
	state.process(Event{kind: .enter, span_id: 1, source_thread_id: 3, timestamp: 20}, mut completed)
	for timestamp in [14.0, 16.0] {
		state.process(Event{kind: .exit, span_id: 1, source_thread_id: 2, timestamp: timestamp}, mut completed)
	}
	state.process(Event{kind: .exit, span_id: 1, source_thread_id: 3, timestamp: 19}, mut completed)
	assert completed.len == 3
	assert completed[0].name == 'editor::layout'
	assert completed[0].start == 12 && completed[0].duration == 2
	assert completed[1].start == 10 && completed[1].duration == 6
	assert completed[2].source_thread_id == 3 && completed[2].duration == 0
	assert state.spans[1].active_entries.len == 0
}

fn test_missing_events_close_and_new_span_replacement() {
	mut state := ReporterState{}
	mut completed := []CompletedMeasure{}
	state.process(Event{kind: .enter, span_id: 9}, mut completed)
	state.process(Event{kind: .exit, span_id: 9}, mut completed)
	state.process(Event{kind: .new_span, span_id: 9, target: 'a', name: 'old'}, mut completed)
	state.process(Event{kind: .exit, span_id: 9}, mut completed)
	state.process(Event{kind: .enter, span_id: 9, timestamp: 1}, mut completed)
	state.process(Event{kind: .new_span, span_id: 9, target: 'a', name: 'new'}, mut completed)
	state.process(Event{kind: .exit, span_id: 9, timestamp: 2}, mut completed)
	state.process(Event{kind: .enter, span_id: 9, timestamp: 3}, mut completed)
	state.process(Event{kind: .close, span_id: 9}, mut completed)
	state.process(Event{kind: .exit, span_id: 9, timestamp: 4}, mut completed)
	assert completed.len == 0
	assert state.spans.len == 0
}

fn test_worker_cache_absolute_time_and_source_id() {
	mut context := ThreadContext{}
	mut host := BrowserHost{}
	assert absolute_now(mut context, mut host) or { -1 } == 110
	host.time = 15
	assert absolute_now(mut context, mut host) or { -1 } == 115
	assert host.lookups == 1
	assert source_thread_id() == source_thread_id()
	mut missing_context := ThreadContext{}
	mut unavailable := BrowserHost{available: false}
	assert absolute_now(mut missing_context, mut unavailable) == none
	unavailable.available = true
	assert performance(mut missing_context, mut unavailable) == none
	assert unavailable.lookups == 1
}

fn test_reporter_drain_uses_relative_time_and_layer_callbacks() {
	layer, reporter := performance_layer()
	weak := layer.channel.downgrade()
	mut context := ThreadContext{}
	mut host := BrowserHost{}
	metadata := SpanMetadata{'editor', 'layout'}
	layer.on_new_span(1, none)
	layer.on_new_span(1, &metadata)
	layer.on_enter(1, mut context, mut host)
	host.time = 18
	layer.on_exit(1, mut context, mut host)
	layer.on_close(1)
	drop_owned(layer)
	reporter.run(mut context, mut host)
	assert weak.upgrade() == none
	assert host.records.len == 1
	assert host.records[0].name == 'editor::layout'
	assert host.records[0].options.start == 10
	assert host.records[0].options.duration == 8
	assert host.records[0].options.detail.source_thread_id == source_thread_id()
	assert host.errors.len == 0 && host.warnings.len == 0
}

fn check_report_failure(operation string) {
	mut host := BrowserHost{fail_operation: operation.clone()}
	report_measure(Performance{1}, 100, CompletedMeasure{'name', 7, 101, 4}, mut host)
	assert host.records.len == 0
	assert host.errors == ['performance.${operation} failed: rejected']
}

fn test_report_reflect_failures_and_pre_origin_measure() {
	for operation in ['set measure start', 'set measure duration', 'set measure source thread', 'set measure detail', 'measure'] {
		check_report_failure(operation.clone())
	}
	mut host := BrowserHost{}
	report_measure(Performance{1}, 100, CompletedMeasure{'old', 7, 99, 4}, mut host)
	assert host.records.len == 0 && host.errors.len == 0
	assert host.warnings == ['browser performance tracing dropped old because it predates the reporter worker']
}

fn test_capacity_closed_receiver_and_absent_browser_cleanup() {
	layer, reporter := performance_layer()
	for id in 0 .. event_buffer_capacity + 2 { layer.on_close(u64(id)) }
	assert layer.dropped_event_count() == 2
	drop_owned(reporter)
	layer.on_close(99)
	assert layer.dropped_event_count() == 3
	layer2, reporter2 := performance_layer()
	mut context := ThreadContext{}
	mut host := BrowserHost{available: false}
	layer2.on_enter(4, mut context, mut host)
	reporter2.run(mut context, mut host)
	assert host.errors == ['browser performance tracing requires globalThis.performance']
	layer2.on_close(99)
	assert layer2.dropped_event_count() == 1
}

fn test_multiple_batches_drain_in_order() {
	layer, reporter := performance_layer()
	for id in 0 .. report_batch_size + 1 { layer.on_close(u64(id)) }
	layer.send(Event{kind: .new_span, span_id: 8, target: 'worker', name: 'after batch'})
	layer.send(Event{kind: .enter, span_id: 8, timestamp: 101})
	layer.send(Event{kind: .exit, span_id: 8, timestamp: 106})
	drop_owned(layer)
	mut context := ThreadContext{}
	mut host := BrowserHost{}
	reporter.run(mut context, mut host)
	assert host.records.len == 1
	assert host.records[0].name == 'worker::after batch'
	assert host.records[0].options.start == 1 && host.records[0].options.duration == 5
}

fn send_when_receiver_waits(layer PerformanceLayer) {
	defer { drop_owned(layer) }
	C.zed_trace_await_receiver(layer.channel.get().lock)
	layer.send(Event{kind: .new_span, span_id: 77, target: 'live', name: 'delivery'})
	layer.send(Event{kind: .enter, span_id: 77, timestamp: 103})
	layer.send(Event{kind: .exit, span_id: 77, timestamp: 109})
}

fn close_when_receiver_waits(layer PerformanceLayer) {
	C.zed_trace_await_receiver(layer.channel.get().lock)
	drop_owned(layer)
}

fn test_live_sender_delivery_wakes_waiting_receiver() {
	layer, reporter := performance_layer()
	producer := spawn send_when_receiver_waits(layer)
	mut context := ThreadContext{}
	mut host := BrowserHost{}
	reporter.run(mut context, mut host)
	producer.wait()
	assert host.records.len == 1
	assert host.records[0].name == 'live::delivery'
	assert host.records[0].options.start == 3 && host.records[0].options.duration == 6
}

fn test_sender_close_wakes_empty_receiver() {
	layer, reporter := performance_layer()
	producer := spawn close_when_receiver_waits(layer)
	mut context := ThreadContext{}
	mut host := BrowserHost{}
	reporter.run(mut context, mut host)
	producer.wait()
	assert host.records.len == 0 && host.errors.len == 0
}

fn test_send_between_empty_check_and_wait_is_not_lost() {
	layer, reporter := performance_layer()
	assert reporter.try_receive() == none
	layer.send(Event{kind: .close, span_id: 99})
	// This must observe the queued event and return without waiting for a
	// second signal. It deterministically exercises the empty-check/wait race.
	reporter.wait_for_events()
	event := reporter.try_receive() or { panic('lost queued event') }
	assert event.span_id == 99
	drop_owned(layer)
	reporter.wait_for_events()
}
