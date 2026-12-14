// SPDX-License-Identifier: Apache-2.0
module gpuibenchcontext

pub struct Workload['a] implements Owned, Drop {
pub:
	capture Handle @[required]
	call    fn (&Resource, mut BenchAppContext['a]) ! @[required]
}

@[markused]
pub fn (mut work Workload['a]) drop['a]() { work.capture.drop() }

pub struct TaskWorkload['a] implements Owned, Drop {
pub:
	capture   Handle @[required]
	setup     fn (&Resource, mut BenchAppContext['a]) !Value             @[required]
	benchmark fn (&Resource, mut Value, mut BenchAppContext['a]) !Handle @[required]
}

@[markused]
pub fn (mut work TaskWorkload['a]) drop['a]() { work.capture.drop() }

pub struct RendererWorkload implements Owned, Drop {
pub:
	capture Handle                        @[required]
	update  fn (&Resource, &Invocation) ! @[required]
}

@[markused]
pub fn (mut work RendererWorkload) drop() { work.capture.drop() }

pub struct SessionInput implements Owned, Drop {
pub mut:
	input Value
pub:
	window  u64
	stopped StopFlag
}

@[markused]
pub fn (mut input SessionInput) drop() {
	input.input.drop()
	input.stopped.drop()
}

pub struct SessionWorkload['a] implements Owned, Drop {
pub:
	capture Handle @[required]
	setup   fn (&Resource, mut BenchAppContext['a]) !SessionInput @[required]
	input   fn (&Resource, mut Value, u64, &Invocation) !         @[required]
}

@[markused]
pub fn (mut work SessionWorkload['a]) drop['a]() { work.capture.drop() }

fn (cx &BenchAppContext['a]) record_events['a](events TracedEvents) {
	cx.report.record_frame_timings(&events.frame_events)
	foreground := events.foreground_events()
	cx.report.record_foreground_events(&foreground)
}

pub fn (mut cx BenchAppContext['a]) bench_iter['a](work Workload['a]) ! {
	mut owned := work
	defer { owned.drop() }
	kind := 'bench_iter'
	bencher := cx.take_bencher(&kind)
	cx.dispatch_pending_frames(keep_running)
	mut scope := [start_trace_scope(cx.foreground_journal_collector(), &cx.profiler)]
	defer { scope = []TraceScope{} }
	cx.report.metrics_value.discard_pending()
	mut iterations := u64(0)
	bencher.begin(bencher.owner.native(), .all_iterations)
	bencher.start_timing(bencher.owner.native())
	for bencher.next(bencher.owner.native()) {
		iterations++
		owned.call(owned.capture.native(), mut cx)!
		cx.dispatch_pending_frames(keep_running)
	}
	bencher.stop_timing(bencher.owner.native())
	bencher.finish(bencher.owner.native())
	events := scope.pop().finish()
	cx.report.metrics_value.record_sample(iterations)
	cx.record_events(events)
	cx.replace_bencher(bencher)
}

pub fn (mut cx BenchAppContext['a]) bench_task['a](work TaskWorkload['a]) ! {
	cx.bench_batched_task_internal('bench_task', work, false)!
}

pub fn (mut cx BenchAppContext['a]) bench_batched_task['a](work TaskWorkload['a]) ! {
	cx.bench_batched_task_internal('bench_batched_task', work, true)!
}

fn (mut cx BenchAppContext['a]) bench_batched_task_internal['a](kind string, work TaskWorkload['a], with_setup bool) ! {
	mut owned := work
	defer { owned.drop() }
	bencher := cx.take_bencher(&kind)
	mut setup_context := cx.clone()
	mut benchmark_context := cx.clone()
	defer {
		setup_context.drop()
		benchmark_context.drop()
	}
	cx.report.metrics_value.discard_pending()
	mut iterations := u64(0)
	bencher.begin(bencher.owner.native(), .per_iteration)
	for bencher.next(bencher.owner.native()) {
		// The previous iteration's input and output were just
		// dropped; settling here releases their entities before the
		// next setup, so per-iteration state cannot accumulate
		// across a measurement.
		setup_context.settle()
		input := if with_setup {
			owned.setup(owned.capture.native(), mut setup_context)!
		} else {
			Value{}
		}
		setup_context.dispatch_pending_frames(keep_running)
		mut measured := MeasuredTaskInput{ input: input, trace_scope: [start_trace_scope(setup_context.foreground_journal_collector(), &setup_context.profiler)] }
		defer { measured.drop() }
		bencher.start_timing(bencher.owner.native())
		iterations++
		task := owned.benchmark(owned.capture.native(), mut measured.input, mut benchmark_context)!
		benchmark_context.dispatch_pending_frames(keep_running)
		output := completion()
		mut pending := cx.runtime.api.get().spawn_completion(&cx.foreground, CompletionWork{ task: task, output: output.clone(), runtime: cx.runtime.clone() })
		value := benchmark_context.run_until(fn [output] () ?Value { return output.take() })
		pending.drop()
		mut measured_output := MeasuredTaskOutput{ trace_scope: [measured.trace_scope.pop()], report: cx.report.clone(), output: value }
		bencher.stop_timing(bencher.owner.native())
		measured_output.drop()
		measured.drop()
	}
	bencher.finish(bencher.owner.native())
	cx.report.metrics_value.record_sample(iterations)
	cx.replace_bencher(bencher)
}

pub fn (mut cx BenchAppContext['a]) bench_renderer['a](view Handle, work RendererWorkload) ! {
	mut owned := work
	mut entity := view
	defer {
		owned.drop()
		entity.drop()
	}
	kind := 'bench_renderer'
	bencher := cx.take_bencher(&kind)
	cx.dispatch_pending_frames(keep_running)
	mut scope := [start_trace_scope(cx.foreground_journal_collector(), &cx.profiler)]
	defer { scope = []TraceScope{} }
	cx.report.metrics_value.discard_pending()
	mut iterations := u64(0)
	bencher.begin(bencher.owner.native(), .all_iterations)
	bencher.start_timing(bencher.owner.native())
	for bencher.next(bencher.owner.native()) {
		iterations++
		count := cx.runtime.api.get().ready_main_count(&cx.background)
		for _ in 0 .. count {
			if cx.runtime.api.get().poll_main(&cx.background) {
				cx.dispatch_pending_frames(keep_running)
			}
		}
		mut window := cx.runtime.api.get().begin_window_update(&cx.app, 0, entity.id(), true) or { return error('cannot benchmark renderer for entity without a current window') }
		owned.update(owned.capture.native(), &window.invocation) or {
			window.drop()
			return err
		}
		window.drop()
		cx.dispatch_pending_frames(keep_running)
	}
	bencher.stop_timing(bencher.owner.native())
	bencher.finish(bencher.owner.native())
	events := scope.pop().finish()
	cx.report.metrics_value.record_sample(iterations)
	cx.record_events(events)
	cx.replace_bencher(bencher)
}

fn (cx &BenchAppContext['a]) check_deadline['a](started Nanos, timeout Nanos) ! {
	if cx.runtime.api.get().now().sub(started).cmp(timeout) >= 0 {
		return error('renderer session did not stop within ${format_duration(timeout)} with final changes presented')
	}
}

fn (cx &BenchAppContext['a]) session_finished['a](input &SessionInput) !bool {
	if !input.stopped.stopped() { return false }
	// Animation callbacks alone must not keep a stopped session alive.
	mut window := cx.runtime.api.get().window(&cx.app, input.window) or { return error('renderer session window must remain open') }
	defer { window.drop() }
	return !window.dirty && !window.needs_present
}

fn (cx &BenchAppContext['a]) session_frames['a](input &SessionInput, started Nanos, timeout Nanos) ! {
	cx.check_deadline(started, timeout)!
	mut windows := cx.runtime.api.get().windows(&cx.app)
	mut pending := []WindowState{}
	defer {
		pending = []WindowState{}
		windows = []WindowState{}
	}
	for window in &windows {
		if window.frame_scheduled {
			pending << WindowState{ id: window.id, frame_scheduled: true, platform: window.platform.clone() }
		}
	}
	for index in 0 .. pending.len {
		cx.check_deadline(started, timeout)!
		if cx.session_finished(input)! { break }
		if current := cx.runtime.api.get().window(&cx.app, pending[index].id) {
			mut live := current
			defer { live.drop() }
			cx.runtime.api.get().simulate_frame(&pending[index].platform)
		}
	}
	cx.check_deadline(started, timeout)!
}

pub fn (mut cx BenchAppContext['a]) bench_renderer_session['a](timeout Nanos, work SessionWorkload['a]) ! {
	mut owned := work
	defer { owned.drop() }
	kind := 'bench_renderer_session'
	bencher := cx.take_bencher(&kind)
	mut setup_context := cx.clone()
	mut benchmark_context := cx.clone()
	defer {
		setup_context.drop()
		benchmark_context.drop()
	}
	cx.report.metrics_value.discard_pending()
	mut iterations := u64(0)
	bencher.begin(bencher.owner.native(), .per_iteration)
	for bencher.next(bencher.owner.native()) {
		setup_context.settle()
		mut state := owned.setup(owned.capture.native(), mut setup_context)!
		defer { state.drop() }
		setup_context.dispatch_pending_frames(keep_running)
		mut scopes := [start_trace_scope(setup_context.foreground_journal_collector(), &setup_context.profiler)]
		defer { scopes = []TraceScope{} }
		bencher.start_timing(bencher.owner.native())
		iterations++
		started := cx.runtime.api.get().now()
		mut frame := u64(0)
		for {
			benchmark_context.check_deadline(started, timeout)!
			if benchmark_context.session_finished(&state)! { break }
			benchmark_context.check_deadline(started, timeout)!
			if !state.stopped.stopped() {
				count := cx.runtime.api.get().ready_main_count(&cx.background)
				for _ in 0 .. count {
					benchmark_context.check_deadline(started, timeout)!
					if state.stopped.stopped() { break }
					if cx.runtime.api.get().poll_main(&cx.background) {
						benchmark_context.session_frames(&state, started, timeout)!
					}
				}
				benchmark_context.check_deadline(started, timeout)!
				if state.stopped.stopped() { continue }
				mut window := cx.runtime.api.get().begin_window_update(&cx.app, state.window, 0, false) or { return error('renderer session window must remain open') }
				benchmark_context.check_deadline(started, timeout) or {
					window.drop()
					return err
				}
				if !state.stopped.stopped() {
					owned.input(owned.capture.native(), mut state.input, frame, &window.invocation) or {
						window.drop()
						return err
					}
				}
				window.drop()
			}
			benchmark_context.session_frames(&state, started, timeout)!
			frame++
		}
		mut measured := MeasuredTaskOutput{ trace_scope: [scopes.pop()], report: cx.report.clone() }
		bencher.stop_timing(bencher.owner.native())
		measured.drop()
		state.drop()
	}
	bencher.finish(bencher.owner.native())
	cx.report.metrics_value.record_sample(iterations)
	cx.replace_bencher(bencher)
}
