module benchmetrics

import sync.arc

#include "fixture.h"

fn C.bm_test_create() voidptr
fn C.bm_test_release(voidptr)
fn C.bm_test_live() int
fn C.bm_test_reset_events()
fn C.bm_test_event(int)
fn C.bm_test_event_at(int) int
fn C.bm_test_event_len() int
fn C.bm_test_add(int, u64)
fn C.bm_test_tick(int) u64
fn C.bm_test_now() u64
fn C.bm_test_emit()
fn C.bm_test_emit_count() int
fn C.bm_test_open(int, int, u32, u64)
fn C.bm_test_opens() int
fn C.bm_test_pid(int) int
fn C.bm_test_inherit(int) int
fn C.bm_test_type(int) u32
fn C.bm_test_config(int) u64
fn C.bm_test_float(u64) f64

fn fixture_release(resource &NativeResource) { C.bm_test_release(resource.pointer) }

fn fixture_handle(name string, id i64) NativeHandle {
	return native_handle(NativeResource{ id: id, name: name, pointer: C.bm_test_create(), release: fixture_release })
}

fn fixture_emit(_ &NativeResource, _ &string) { C.bm_test_emit() }

fn fixture_exists(resource &NativeResource, _ &string) bool { return resource.id == 1 }

fn fixture_read(_ &NativeResource, path &string) !string {
	if path.ends_with('cpu_core/type') { return '4\n' }
	if path.ends_with('cpu_atom/type') { return '5\n' }
	if path.contains('/events/') { return 'event=0x2e,umask=0x41,edge\n' }
	if path.ends_with('/event') { return 'config:0-7\n' }
	if path.ends_with('/umask') { return 'config:8-15\n' }
	if path.ends_with('/edge') { return 'config:18\n' }
	return error('fixture read unavailable: ${*path}')
}

fn fixture_dir(_ &NativeResource, _ &string) ![]DirectoryEntry {
	return [DirectoryEntry{ name: '42' }, DirectoryEntry{ name: '43' }, DirectoryEntry{ name: 'bad' },
		DirectoryEntry{ name: '999999999999999999999' }]
}

fn fixture_open(resource &NativeResource, attributes PerfAttributes) !NativeHandle {
	C.bm_test_open(attributes.pid, int(attributes.inherit), attributes.type_id, attributes.config)
	assert attributes.total_time_enabled && attributes.total_time_running
	if resource.id == 9 { return error_with_code('permission denied', 13) }
	if attributes.pid == 43 { return error_with_code('thread exited', 2) }
	return fixture_handle('counter', attributes.pid)
}

fn fixture_enable(_ &NativeResource, _ &NativeHandle) ! { C.bm_test_event(99) }

fn fixture_counter(resource &NativeResource, _ &NativeHandle) !CounterState {
	tick := if resource.id == 8 { u64(1) } else { C.bm_test_now() }
	return CounterState{ count: tick * 10, time_enabled: tick, time_running: tick }
}

fn fixture_darwin(_ &NativeResource) ![2]u64 {
	tick := C.bm_test_now()
	return [tick * 3, tick * 7]!
}

fn fixture_usage(_ &NativeResource, _ MetricScope) !ResourceUsage {
	return ResourceUsage{ voluntary_switches: -5, minor_faults: 42 }
}

fn fixture_env(resource &NativeResource, _ &string) ![]string {
	if resource.name == 'invalid-unicode' { return error('invalid Unicode bytes') }
	if resource.name == 'unset' { return []string{} }
	return [resource.name.clone()]
}

fn fixture_host(mode i64, platform Platform, environment string) arc.Arc[Host] {
	return host(Host{ resource: fixture_handle(environment, mode), platform: platform, exists: fixture_exists, read_text: fixture_read, read_dir: fixture_dir, perf_open: fixture_open, perf_enable: fixture_enable, perf_read: fixture_counter, darwin_process: fixture_darwin, darwin_thread: fixture_darwin, rusage: fixture_usage, emit: fixture_emit, env: fixture_env })
}

fn test_count_formatter_prefixes_all_throughput_variants_and_interning() {
	mut formatter := count_formatter('cycles'.repeat(1))
	defer { formatter.drop() }
	for index, value in [f64(999), 1000, 1000000, 1000000000] {
		unit := ['cycles', 'K cycles', 'M cycles', 'G cycles'][index]
		mut values := [value]
		assert formatter.scale_values(value, mut values) == unit
		assert values[0] == if value == 999 { f64(999) } else { f64(1) }
	}
	for kind in [ThroughputKind.bits, .bytes, .bytes_decimal, .elements, .elements_and_bytes] {
		mut values := [f64(12)]
		unit := formatter.scale_throughputs(12, Throughput{ kind: kind, units: 3, bytes: 99 }, mut values)
		assert values == [f64(4)]
		assert unit == if kind == .bits {
			'cycles/bit'
		} else if kind in [.bytes, .bytes_decimal] {
			'cycles/byte'
		} else {
			'cycles/element'
		}
	}
	mut values := [f64(12)]
	assert formatter.scale_for_machines(mut values) == 'cycles'
	a := 'unit-prefix-'
	b := 'retained unit'
	before := C.bm_text_len(0)
	assert intern(&a, &b) == 'unit-prefix-retained unit'
	assert intern(&a, &b) == 'unit-prefix-retained unit'
	assert C.bm_text_len(0) == before + 1
}

fn hybrid_scope() {
	mut platform := fixture_host(1, .linux, 'unset')
	defer { platform.drop() }
	events := hybrid_pmu_events(.instructions, platform.get()) or { panic(err) }
	assert events == [PmuEvent{ type_id: 4, config: 0x4412e }, PmuEvent{ type_id: 5, config: 0x4412e }]
	mut counter := hardware_counter(.instructions, .process, &platform) or { panic(err) }
	defer { counter.drop() }
	assert counter.scope() == .process && counter.event() == .instructions
	assert counter.backend.counters.len == 2
	assert C.bm_test_opens() == 4
	assert C.bm_test_pid(0) == 42 && C.bm_test_pid(2) == 43
	assert C.bm_test_inherit(0) == 1 && C.bm_test_type(1) == 5 && C.bm_test_config(0) == 0x4412e
	start := counter.start()
	assert counter.end(start) > 0
}

fn test_linux_hybrid_open_collects_exited_threads_and_releases_native_devices() {
	before := C.bm_test_live()
	C.bm_test_reset_events()
	hybrid_scope()
	assert C.bm_test_live() == before
	mut platform := fixture_host(9, .linux, 'unset')
	defer { platform.drop() }
	hardware_counter(.cycles, .calling_thread, &platform) or {
		assert err.msg().contains('CAP_PERFMON') && err.msg().contains('perf_event_paranoid')
		assert err.msg().contains('the calling thread')
	}
	assert C.bm_test_inherit(C.bm_test_opens() - 1) == 0
}

fn test_linux_delta_scales_only_generic_counters_and_warns_once() {
	C.bm_test_reset_events()
	mut platform := fixture_host(0, .linux, 'unset')
	defer { platform.drop() }
	mut backend := BackendCounter{
		event:    .instructions
		host:     platform.clone()
		counters: [
			PerfCounter{ device: fixture_handle('generic', 0), scale_for_multiplexing: true },
			PerfCounter{ device: fixture_handle('hybrid', 1) },
			PerfCounter{ device: fixture_handle('sleeping', 2), scale_for_multiplexing: true },
		]
	}
	defer { backend.drop() }
	mut start := Snapshot{ states: [
		CounterState{ count: 100, time_enabled: 10, time_running: 10 },
		CounterState{},
		CounterState{},
	] }
	defer { start.drop() }
	mut end := Snapshot{ states: [
		CounterState{ count: 150, time_enabled: 30, time_running: 20 },
		CounterState{ count: 20, time_enabled: 100, time_running: 10 },
		CounterState{ count: 999, time_enabled: 100 },
	] }
	defer { end.drop() }
	assert backend.delta(&start, &end) == 120
	assert backend.delta(&start, &end) == 120
	assert C.bm_test_emit_count() == 1
	assert backend.advanced(&start, &end)
	name := 'one-per-process-warning-fixture'
	failure := 'missing'
	note_unavailable(&name, &failure, platform.get())
	note_unavailable(&name, &failure, platform.get())
	assert C.bm_test_emit_count() == 2
}

fn test_platform_counter_validation_and_resource_scope_policy() {
	mut darwin := fixture_host(0, .macos, 'unset')
	defer { darwin.drop() }
	mut cycles := hardware_counter(.cycles, .calling_thread, &darwin) or { panic(err) }
	defer { cycles.drop() }
	initial := cycles.start()
	assert cycles.end(initial) == 7
	hardware_counter(.cache_misses, .process, &darwin) or { assert err.msg().contains('needs kperf') }
	resource_counter(.minor_page_faults, .calling_thread, &darwin) or { assert err.msg().contains('RUSAGE_THREAD') }
	mut faults := resource_counter(.minor_page_faults, .process, &darwin) or { panic(err) }
	defer { faults.drop() }
	assert faults.start() == 42 && faults.end(100) == 0
	assert ResourceMetric.voluntary_context_switches.read(ResourceUsage{ voluntary_switches: -1 }) == 0
	mut frozen := fixture_host(8, .linux, 'unset')
	defer { frozen.drop() }
	hardware_counter(.instructions, .calling_thread, &frozen) or { assert err.msg().contains('does not advance') }
	mut unsupported := fixture_host(0, .unsupported, 'unset')
	defer { unsupported.drop() }
	hardware_counter(.instructions, .process, &unsupported) or { assert err.msg().contains('unavailable on this platform') }
	resource_counter(.minor_page_faults, .process, &unsupported) or { assert err.msg().contains('unavailable on this platform') }
}

fn fail_allocate(_ &NativeResource, _ Layout, _ bool) voidptr { return unsafe { nil } }

fn fail_resize(_ &NativeResource, _ voidptr, _ Layout, _ uint) voidptr { return unsafe { nil } }

fn allocate_on_worker(allocator CountingAllocator) {
	mut owner := allocator
	defer { owner.drop() }
	mut block := owner.block(Layout{ size: 37 }, false) or { panic(err) }
	defer { block.drop() }
}

fn test_counting_allocator_success_failure_resize_alignment_and_thread_scope() {
	mut allocator := counting_allocator(Allocator{})
	defer { allocator.drop() }
	before := read_allocation_counts()
	mut block := allocator.block(Layout{ size: 16, alignment: 64 }, true) or { panic(err) }
	assert uint(block.pointer) % 64 == 0
	assert unsafe { (&u8(block.pointer))[0] } == 0
	block.resize(48) or { panic(err) }
	middle := read_allocation_counts()
	assert middle.allocations - before.allocations == 2
	assert middle.allocated_bytes - before.allocated_bytes == 64
	assert middle.freed_bytes - before.freed_bytes == 16
	block.drop()
	after := allocation_stats() or { panic('allocator installation was not observed') }
	assert after.freed_bytes - before.freed_bytes == 64
	mut failed := counting_allocator(Allocator{ allocate: fail_allocate, resize: fail_resize })
	defer { failed.drop() }
	assert isnil(failed.alloc(Layout{ size: 10 }))
	assert isnil(failed.alloc_zeroed(Layout{ size: 10 }))
	assert isnil(failed.realloc(unsafe { nil }, Layout{ size: 10 }, 20))
	assert read_allocation_counts() == after
	mut foreground := allocation_counter(.allocations, .calling_thread) or { panic(err) }
	defer { foreground.drop() }
	mut process := allocation_counter(.allocated_bytes, .process) or { panic(err) }
	defer { process.drop() }
	foreground_start := foreground.start()
	process_start := process.start()
	worker := spawn allocate_on_worker(allocator.clone())
	worker.wait()
	assert foreground.end(foreground_start) == 0
	assert process.end(process_start) == 37
	assert read_calling_thread().freed_bytes == 0
	assert AllocationStats{ allocated_bytes: 10, freed_bytes: 12 }.live_bytes() == -2
}

fn tick_start(resource &NativeResource) Snapshot {
	C.bm_test_event(int(resource.id))
	return Snapshot{ value: C.bm_test_tick(if resource.id == 0 { 0 } else { 1 }), native: [fixture_handle('intermediate', 0)] }
}

fn tick_end(resource &NativeResource, snapshot &Snapshot) f64 {
	C.bm_test_event(10 + int(resource.id))
	return f64(C.bm_test_tick(if resource.id == 0 { 0 } else { 1 }) - snapshot.value)
}

fn tick_measurement(id i64) Measurement {
	return external_measurement(ExternalMeasurement{ resource: fixture_handle('tick counter', id), format: count_formatter('ticks'), begin: tick_start, finish: tick_end })
}

fn measured_ticks() BenchMeasurement {
	mut measure := bench_measurement(tick_measurement(0))
	measure.named('primary ticks')
	measure.with_secondary('ticks', tick_measurement(1))
	measure.with_secondary('double ticks', tick_measurement(2))
	measure.with_ratio('tick ratio', 'double ticks', 'ticks')
	measure.with_ratio('ticks per primary', 'ticks', 'primary ticks')
	measure.with_ratio('unavailable ratio', 'ticks', 'missing')
	return measure
}

fn run_report_scope() {
	mut report := metric_report()
	defer { report.drop() }
	mut copy := report.clone()
	defer { copy.drop() }
	mut measurement := measured_ticks()
	defer { measurement.drop() }
	C.bm_test_reset_events()
	measurement.start()
	C.bm_test_add(0, 5)
	C.bm_test_add(1, 55)
	assert measurement.end() == 5
	assert C.bm_test_event_len() == 6
	assert [C.bm_test_event_at(0), C.bm_test_event_at(1), C.bm_test_event_at(2), C.bm_test_event_at(3),
		C.bm_test_event_at(4), C.bm_test_event_at(5)] == [1, 2, 0, 10, 12, 11]
	report.record_sample(5)
	ticks := 'ticks'
	ratio := 'tick ratio'
	per_primary := 'ticks per primary'
	missing := 'unavailable ratio'
	assert copy.values(&ticks) or { []f64{} } == [f64(11)]
	assert copy.values(&ratio) or { []f64{} } == [f64(1)]
	assert copy.values(&per_primary) or { []f64{} } == [f64(11)]
	assert copy.values(&missing) == none
	measurement.start()
	C.bm_test_add(0, 3)
	C.bm_test_add(1, 99)
	assert measurement.end() == 3
	report.record_sample(0)
	report.record_sample(1)
	assert report.values(&ticks) or { []f64{} } == [f64(11), 0]
	indent := '  '
	lines := report.lines(&indent)
	assert lines[0] == '  ticks per iteration: median 11.000 ticks (min 0.000, max 11.000, samples 2)'
	assert lines[2] == '  tick ratio: median 1.000 (min 1.000, max 1.000, samples 1)'
	clear_active_secondaries()
	measurement.drop()
	// The report still owns the secondary formatters after its measurement dies.
	assert copy.values(&ticks) or { []f64{} } == [f64(11), 0]
}

fn test_composite_interval_order_ratios_drain_shared_report_and_exact_retention() {
	clear_active_secondaries()
	before := C.bm_test_live()
	run_report_scope()
	assert C.bm_test_live() == before
}

fn routine_tick(_ &NativeResource) RoutineOutput {
	C.bm_test_add(0, 1)
	C.bm_test_add(1, 11)
	return RoutineOutput{ native: [fixture_handle('routine output', 0)] }
}

fn criterion_iter(_ &NativeResource, measurement &BenchMeasurement, iteration &Iteration) ! {
	measurement.start()
	for _ in 0 .. 4 {
		mut output := iteration.run()
		output.drop()
	}
	assert measurement.end() == 4
}

fn report_iter_scope() {
	mut measurement := measured_ticks()
	defer { measurement.drop() }
	mut report := metric_report()
	defer { report.drop() }
	mut bencher := Bencher{ resource: fixture_handle('bencher', 0), run: criterion_iter }
	defer { bencher.drop() }
	measurement.start()
	C.bm_test_add(0, 100)
	C.bm_test_add(1, 99999)
	assert measurement.end() == 100
	report.iter(&bencher, &measurement, Routine{ resource: fixture_handle('routine', 0), call: routine_tick }) or { panic(err) }
	name := 'ticks'
	assert report.values(&name) or { []f64{} } == [f64(11)]
	clear_active_secondaries()
}

fn test_criterion_iteration_counts_actual_calls_and_discards_previous_totals() {
	clear_active_secondaries()
	before := C.bm_test_live()
	report_iter_scope()
	assert C.bm_test_live() == before
}

fn test_environment_selection_mandatory_primary_errors_and_default_skips() {
	mut wall := fixture_host(0, .unsupported, 'wall-time')
	defer { wall.drop() }
	mut time_only := from_env_with_host(&wall) or { panic(err) }
	defer { time_only.drop() }
	assert time_only.secondaries.get().metrics.len == 0
	mut instructions := fixture_host(0, .unsupported, 'instructions')
	defer { instructions.drop() }
	from_env_with_host(&instructions) or { assert err.msg().contains('unavailable on this platform') }
	mut unknown := fixture_host(0, .unsupported, 'unknown')
	defer { unknown.drop() }
	from_env_with_host(&unknown) or { assert err.msg().contains('unsupported BENCH_MEASUREMENT value "unknown"') }
	mut invalid := fixture_host(0, .unsupported, 'invalid-unicode')
	defer { invalid.drop() }
	from_env_with_host(&invalid) or { assert err.msg().contains('not valid Unicode') }
	mut allocator := counting_allocator(Allocator{})
	defer { allocator.drop() }
	mut block := allocator.block(Layout{ size: 1 }, false) or { panic(err) }
	defer { block.drop() }
	mut allocations := fixture_host(0, .unsupported, 'foreground-allocations')
	defer { allocations.drop() }
	mut foreground := from_env_with_host(&allocations) or { panic(err) }
	defer { foreground.drop() }
	assert foreground.secondaries.get().primary_name == 'foreground allocations'
	names := foreground.secondaries.get().metrics.map(it.get().name.clone())
	assert names == ['allocations', 'allocated bytes', 'wall time']
	mut defaults := fixture_host(0, .unsupported, 'unset')
	defer { defaults.drop() }
	mut default_measure := from_env_with_host(&defaults) or { panic(err) }
	defer { default_measure.drop() }
	default_names := default_measure.secondaries.get().metrics.map(it.get().name.clone())
	assert default_names == ['allocations', 'foreground allocations', 'allocated bytes']
}

fn test_native_resource_measurement_and_hardware_available_or_actionable() {
	mut platform := host(Host{})
	defer { platform.drop() }
	if platform.get().platform == .unsupported { return }
	mut faults := resource_counter(.minor_page_faults, .process, &platform) or { panic(err) }
	defer { faults.drop() }
	start := faults.start()
	assert faults.end(start) >= 0
	if counter := hardware_counter(.instructions, .process, &platform) {
		mut available := counter
		defer { available.drop() }
		sample := available.start()
		platform.get().verify_work(platform.get().resource.resource())
		assert available.end(sample) >= 0
	} else {
		assert err.msg().contains('CAP_PERFMON') || err.msg().contains('does not advance') || err.msg().contains('unavailable') || err.msg().contains('does not expose')
	}
}

fn tls_worker() {
	mut measurement := measured_ticks()
	defer { measurement.drop() }
	measurement.start()
	assert measurement.end() == 0
	// Leave the secondaries in TLS; the native thread destructor must release them.
}

fn test_tls_retention_releases_on_native_thread_exit() {
	clear_active_secondaries()
	before := C.bm_test_live()
	worker := spawn tls_worker()
	worker.wait()
	assert C.bm_test_live() == before
}

fn test_rust_unicode_trimming_and_total_float_report_order() {
	text := '\u0085\u2003 42\u00a0'
	assert rust_trim(&text) == '42'
	negative_nan := C.bm_test_float(0xfff8000000000001)
	positive_nan := C.bm_test_float(0x7ff8000000000001)
	negative_zero := C.bm_test_float(0x8000000000000000)
	positive_zero := f64(0)
	assert total_cmp(&negative_nan, &positive_nan) < 0
	assert total_cmp(&negative_zero, &positive_zero) < 0
	assert format_report_number(positive_nan) == 'NaN'
	assert format_report_number(C.bm_test_float(0x7ff0000000000000)) == 'inf'
	assert format_report_number(C.bm_test_float(0xfff0000000000000)) == '-inf'
	assert format_report_number(negative_zero) == '-0.000'
	mut report := metric_report()
	defer { report.drop() }
	mut state := unsafe { report.inner.get() }
	state.samples << MetricSamples{ name: 'nonfinite', values: [positive_nan, negative_zero,
		positive_zero, negative_nan, C.bm_test_float(0x7ff0000000000000),
		C.bm_test_float(0xfff0000000000000)] }
	indent := ''
	assert report.lines(&indent) == ['nonfinite: median 0.000 (min NaN, max NaN, samples 6)']
}
