// SPDX-License-Identifier: Apache-2.0
module gpuibenchcontext

import sync.arc

pub fn bench_platform(runtime &RuntimeOwner, text_system Handle, headless_renderer_factory []Handle) Handle {
	dispatcher := runtime.api.get().cached_dispatcher()
	return runtime.api.get().new_platform(dispatcher, text_system, headless_renderer_factory)
}

pub struct BenchAppContext['a] implements Owned, IClone, Drop {
	bencher &'a Bencher
mut:
	bencher_loan arc.Arc[BencherLoan] @[required]
	app          Handle               @[required]
	background   Handle               @[required]
	foreground   Handle               @[required]
	name         ?string
	runtime      RuntimeOwner @[required]
	profiler     ProfilerApi  @[required]
	report       BenchReport  @[required]
}

pub fn new_bench_context['a](platform Handle, benchmark_name ?string, bencher &'a Bencher, runtime RuntimeOwner, profiler &ProfilerApi, histograms &HistogramApi, metrics &MetricsApi) BenchAppContext['a] {
	return build_context(platform, benchmark_name, bencher, runtime, profiler, default_bench_report(histograms, metrics))
}

pub fn new_bench_context_with_report['a](platform Handle, benchmark_name ?string, bencher &'a Bencher, runtime RuntimeOwner, profiler &ProfilerApi, report BenchReport) BenchAppContext['a] {
	return build_context(platform, benchmark_name, bencher, runtime, profiler, report)
}

fn build_context['a](platform Handle, benchmark_name ?string, bencher &'a Bencher, runtime RuntimeOwner, profiler &ProfilerApi, report BenchReport) BenchAppContext['a] {
	loan := borrow_bencher(bencher)
	mut executors := runtime.api.get().executors(&platform)
	defer { executors.drop() }
	// Validate up front so misconfiguration fails at construction with a
	// clear message instead of deep inside `run_until_idle`.
	assert runtime.api.get().is_threaded(&executors.background), 'BenchAppContext requires a platform whose executors are backed by a ThreadedDispatcher; construct one with gpui::bench_platform'
	// Benchmark setup must not make accidental network requests. The
	// production `BlockedHttpClient` reports them without enabling a
	// configurable test double through `test-support`.
	app := runtime.api.get().new_app(platform, true, true)
	return BenchAppContext['a]{ bencher: bencher, bencher_loan: loan, app: app, background: executors.background.clone(), foreground: executors.foreground.clone(), name: benchmark_name, runtime: runtime, profiler: profiler.clone(), report: report }
}

pub fn (cx &BenchAppContext['a]) clone['a]() BenchAppContext['a] {
	return BenchAppContext['a]{ bencher: cx.bencher, bencher_loan: cx.bencher_loan.clone(), app: cx.app.clone(), background: cx.background.clone(), foreground: cx.foreground.clone(), name: if name := cx.name {
		?string(name.clone())
	} else {
		none
	}, runtime: cx.runtime.clone(), profiler: cx.profiler.clone(), report: cx.report.clone() }
}

@[markused]
pub fn (mut cx BenchAppContext['a]) drop['a]() {
	cx.app.drop()
	cx.background.drop()
	cx.foreground.drop()
	cx.runtime.drop()
	cx.profiler.context.drop()
	cx.report.drop()
	cx.name = none
	cx.bencher_loan.drop()
}

pub fn (cx &BenchAppContext['a]) benchmark_name['a]() ?string {
	if name := cx.name { return name.clone() }
	return none
}

pub fn (cx &'b BenchAppContext['a]) background_executor['a, 'b]() &'b Handle {
	return &cx.background
}

pub fn (cx &'b BenchAppContext['a]) foreground_executor['a, 'b]() &'b Handle {
	return &cx.foreground
}

pub fn (cx &'b BenchAppContext['a]) bench_report['a, 'b]() &'b BenchReport { return &cx.report }

pub fn (mut cx BenchAppContext['a]) update['a](callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .update, callbacks: [callback] })
}

pub fn (cx &BenchAppContext['a]) read['a](callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .read, callbacks: [callback] })
}

pub fn (cx &BenchAppContext['a]) dispatch_pending_frames['a](should_continue fn () bool) bool {
	mut windows := cx.runtime.api.get().windows(&cx.app)
	mut pending := []WindowState{}
	defer {
		pending = []WindowState{}
		windows = []WindowState{}
	}
	for window in &windows {
		if window.frame_scheduled {
			pending << WindowState{ id: window.id, frame_scheduled: true, dirty: window.dirty, needs_present: window.needs_present, platform: window.platform.clone() }
		}
	}
	mut dispatched := false
	for index in 0 .. pending.len {
		if !should_continue() { break }
		// An earlier callback may have closed another window in the batch.
		if current := cx.runtime.api.get().window(&cx.app, pending[index].id) {
			mut live := current
			defer { live.drop() }
			ran := cx.runtime.api.get().simulate_frame(&pending[index].platform)
			dispatched = ran || dispatched
		}
	}
	return dispatched
}

fn keep_running() bool { return true }

pub fn (cx &BenchAppContext['a]) run_until_idle['a]() {
	for {
		count := cx.runtime.api.get().ready_main_count(&cx.background)
		mut ran := false
		for _ in 0 .. count {
			if cx.runtime.api.get().poll_main(&cx.background) {
				ran = true
				cx.dispatch_pending_frames(keep_running)
			}
		}
		if !ran { cx.dispatch_pending_frames(keep_running) }
		if cx.runtime.api.get().ready_main_count(&cx.background) == 0 && !cx.runtime.api.get().has_background_work(&cx.background) {
			return
		}
		if !ran { cx.runtime.api.get().wait_for_work(&cx.background) }
	}
}

fn empty_update(_ &Resource, _ &Invocation) !Value { return Value{} }

fn (mut cx BenchAppContext['a]) flush_effects['a]() {
	mut result := cx.update(Once{ capture: cx.app.clone(), call: empty_update }) or { panic(err) }
	result.drop()
}

pub fn (mut cx BenchAppContext['a]) settle['a]() {
	for {
		cx.run_until_idle()
		cx.flush_effects()
		cx.dispatch_pending_frames(keep_running)
		if cx.runtime.api.get().is_idle(&cx.background) { return }
	}
}

pub fn (cx &BenchAppContext['a]) run_until['a](ready fn () ?Value) Value {
	for {
		if value := ready() { return value }
		if cx.runtime.api.get().poll_main(&cx.background) {
			if value := ready() { return value }
			cx.dispatch_pending_frames(keep_running)
		} else {
			cx.dispatch_pending_frames(keep_running)
			if value := ready() { return value }
			cx.runtime.api.get().wait_for_work(&cx.background)
		}
	}
}

fn (cx &BenchAppContext['a]) foreground_journal_collector['a]() Handle {
	return cx.profiler.journal_collector(cx.profiler.context.native(), cx.app.native())
}

fn (cx &BenchAppContext['a]) take_bencher['a](kind &string) &'a Bencher {
	assert cx.bencher.available.swap(false), 'cannot start ${*kind}: benchmark measurement is already running'
	return cx.bencher
}

fn (cx &BenchAppContext['a]) replace_bencher['a](bencher &Bencher) {
	assert bencher.owner.id() == cx.bencher.owner.id()
	assert !cx.bencher.available.swap(true), 'benchmark bencher was unexpectedly present after measurement'
}

pub fn (cx BenchAppContext['a]) teardown['a]() {
	mut owned := cx
	defer { owned.drop() }
	owned.run_until_idle()
	mut result := owned.runtime.api.get().dispatch(&owned.app, AppCall{ operation: .quit }) or { panic(err) }
	result.drop()
	owned.run_until_idle()
	owned.app.drop()
	owned.foreground.drop()
	for _ in 0 .. 100 {
		if owned.runtime.api.get().cancel_pending_timers(&owned.background) == 0 { return }
		// App/frame services are already gone. Drain only dispatcher work.
		for {
			if !owned.runtime.api.get().poll_main(&owned.background) {
				if !owned.runtime.api.get().has_background_work(&owned.background) { break }
				owned.runtime.api.get().wait_for_work(&owned.background)
			}
		}
	}
	panic('benchmark teardown kept scheduling timers: ' + owned.runtime.api.get().dispatcher_debug(&owned.background))
}

pub struct BenchWindowContext['a] implements Owned, IClone, Drop {
mut:
	cx BenchAppContext['a] @[required]
pub:
	window u64
}

pub fn (cx &BenchWindowContext['a]) clone['a]() BenchWindowContext['a] {
	return BenchWindowContext['a]{ cx: cx.cx.clone(), window: cx.window }
}

@[markused]
pub fn (mut cx BenchWindowContext['a]) drop['a]() { cx.cx.drop() }

pub fn (mut cx BenchAppContext['a]) add_empty_window['a]() BenchWindowContext['a] {
	mut opened := cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .open_window, maximized: true, empty_root: true }) or { panic('failed to open benchmark window: ${err}') }
	window := opened.number
	opened.drop()
	// An active renderer workload must not inherit the platform
	// callback's inactive-window animation throttle.
	mut activated := cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .activate_window, window: window }) or { panic('failed to activate newly created benchmark window: ${err}') }
	activated.drop()
	cx.run_until_idle()
	return BenchWindowContext['a]{ cx: cx.clone(), window: window }
}

pub fn (mut cx BenchWindowContext['a]) app_context['a, 'b]() &'b BenchAppContext['a] {
	return &cx.cx
}

pub fn (cx &BenchWindowContext['a]) window_handle['a]() u64 { return cx.window }

pub fn (cx &BenchWindowContext['a]) visual_window_handle['a]() u64 { return cx.window }

pub fn (cx &BenchWindowContext['a]) run_until_idle['a]() { cx.cx.run_until_idle() }

pub fn (mut cx BenchWindowContext['a]) update['a](callback Once) !Value {
	return cx.cx.update_window(cx.window, callback)
}

pub fn (mut cx BenchWindowContext['a]) simulate_resize['a](width f32, height f32) {
	mut window := cx.cx.runtime.api.get().window(&cx.cx.app, cx.window) or { panic('benchmark window was unexpectedly closed') }
	defer { window.drop() }
	cx.cx.runtime.api.get().simulate_resize(&window.platform, width, height)
}
