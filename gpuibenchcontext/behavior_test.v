module gpuibenchcontext

struct FakeWindow implements IClone, Drop {
mut:
	native    []Handle
	open      bool
	scheduled bool
	dirty     bool
	present   bool
	animate   bool
}

fn (window &FakeWindow) clone() FakeWindow {
	return FakeWindow{ native: window.native.clone(), open: window.open, scheduled: window.scheduled, dirty: window.dirty, present: window.present, animate: window.animate }
}

@[markused]
fn (mut window FakeWindow) drop() {
	window.native = []Handle{}
}

struct Fixture {
mut:
	next               u64
	live               map[u64]string
	closed             map[u64]int
	parents            map[u64][]Handle
	histograms         map[u64][]u64
	precisions         []int
	frames             []FrameEvent
	journal            []JournalEntry
	frame_offsets      map[u64]int
	journal_offsets    map[u64]int
	trace_previous     map[u64]int
	tracing            int
	samples            []u64
	discarded          int
	iterations         int = 2
	remaining          int
	timed              bool
	starts             int
	stops              int
	work_calls         int
	setup_calls        int
	input_turns        []u64
	cleanup_timed      bool
	queue              int
	background_work    int
	flushes            int
	flush_pending      int
	clock              u64
	windows            map[u64]FakeWindow
	close_after_frame  u64
	frames_run         int
	tasks              []CompletionWork
	futures            map[u64][]Future
	background_outputs map[u64][]Value
	future_polls       map[u64]int
	task_polls         map[u64]int
	stopping           []StopFlag
	cached             []Handle
	cache_creations    int
	timers             int
	cancel_calls       int
	quit               bool
	operations         []AppOperation
	fail_input         bool
	missing_entity     u64
	continue_checks    int
	continue_limit     int
}

__global fixture Fixture

fn reset_fixture() {
	assert fixture.live.len == 0, fixture.live.str()
	fixture.next = 0
	fixture.live = map[u64]string{}
	fixture.closed = map[u64]int{}
	fixture.parents = map[u64][]Handle{}
	fixture.histograms = map[u64][]u64{}
	fixture.precisions = []int{}
	fixture.frames = []FrameEvent{}
	fixture.journal = []JournalEntry{}
	fixture.frame_offsets = map[u64]int{}
	fixture.journal_offsets = map[u64]int{}
	fixture.trace_previous = map[u64]int{}
	fixture.tracing = 0
	fixture.samples = []u64{}
	fixture.discarded = 0
	fixture.iterations = 2
	fixture.remaining = 0
	fixture.timed = false
	fixture.starts = 0
	fixture.stops = 0
	fixture.work_calls = 0
	fixture.setup_calls = 0
	fixture.input_turns = []u64{}
	fixture.cleanup_timed = false
	fixture.queue = 0
	fixture.background_work = 0
	fixture.flushes = 0
	fixture.flush_pending = 0
	fixture.clock = 0
	fixture.windows = map[u64]FakeWindow{}
	fixture.close_after_frame = 0
	fixture.frames_run = 0
	fixture.tasks = []CompletionWork{}
	fixture.futures = map[u64][]Future{}
	fixture.background_outputs = map[u64][]Value{}
	fixture.future_polls = map[u64]int{}
	fixture.task_polls = map[u64]int{}
	fixture.stopping = []StopFlag{}
	fixture.cached = []Handle{}
	fixture.cache_creations = 0
	fixture.timers = 0
	fixture.cancel_calls = 0
	fixture.quit = false
	fixture.operations = []AppOperation{}
	fixture.fail_input = false
	fixture.missing_entity = 0
	fixture.continue_checks = 0
	fixture.continue_limit = 0
}

fn release(id u64) {
	assert id in fixture.live, 'native resource released twice: ${id}'
	name := fixture.live[id].clone()
	fixture.closed[id]++
	fixture.live.delete(id)
	if name == 'trace' { fixture.tracing = fixture.trace_previous[id] }
	if name in ['input', 'output'] && fixture.timed { fixture.cleanup_timed = true }
	if name == 'window-update' { fixture.flushes++ }
	if id in fixture.futures { fixture.futures.delete(id) }
	if id in fixture.background_outputs { fixture.background_outputs.delete(id) }
	if id in fixture.parents {
		mut parents := fixture.parents[id].clone()
		fixture.parents.delete(id)
		parents = []Handle{}
	}
}

fn native(name string) Handle {
	fixture.next++
	id := fixture.next
	fixture.live[id] = name
	return handle(id, release)
}

fn retain(name string, values []Handle) Handle {
	owner := native(name)
	fixture.parents[owner.id()] = values
	return owner
}

fn finish_fixture() {
	finish_fixture_after(false)
}

fn finish_fixture_after(aborted_while_timed bool) {
	assert fixture.futures.len == 0 && fixture.background_outputs.len == 0
	fixture.tasks = []CompletionWork{}
	fixture.windows = map[u64]FakeWindow{}
	fixture.cached = []Handle{}
	fixture.stopping = []StopFlag{}
	assert fixture.live.len == 0, fixture.live.str()
	assert fixture.cleanup_timed == aborted_while_timed
}

fn h_create(_ &Resource, digits int) Handle {
	fixture.precisions << digits
	h := native('histogram')
	fixture.histograms[h.id()] = []u64{}
	return h
}

fn h_record(_ &Resource, h &Resource, n u64) ! {
	mut values := fixture.histograms[h.id].clone()
	values << n
	fixture.histograms[h.id] = values
}

fn h_len(_ &Resource, h &Resource) u64 { return u64(fixture.histograms[h.id].len) }

fn h_max(_ &Resource, h &Resource) u64 {
	mut values := fixture.histograms[h.id].clone()
	values.sort()
	return if values.len == 0 { u64(0) } else { values.last() }
}

fn h_mean(_ &Resource, h &Resource) f64 {
	mut total := f64(0)
	values := fixture.histograms[h.id].clone()
	for n in values { total += f64(n) }
	return if values.len == 0 { 0.0 } else { total / f64(values.len) }
}

fn h_quantile(_ &Resource, h &Resource, q f64) u64 {
	mut values := fixture.histograms[h.id].clone()
	values.sort()
	if values.len == 0 { return 0 }
	index := int(q * f64(values.len - 1))
	return values[index]
}

fn h_recorded(_ &Resource, h &Resource) []RecordedValue {
	mut result := []RecordedValue{}
	for n in fixture.histograms[h.id] { result << RecordedValue{ upper: n, count: 1 } }
	return result
}

fn histogram_api() HistogramApi {
	return HistogramApi{ context: native('histogram-api'), create: h_create, record: h_record, len: h_len, max: h_max, mean: h_mean, quantile: h_quantile, recorded: h_recorded }
}

fn m_create(_ &Resource) Handle { return native('metrics') }

fn m_empty(_ &Resource, _ &Resource) bool { return fixture.samples.len == 0 }

fn m_discard(_ &Resource, _ &Resource) { fixture.discarded++ }

fn m_record(_ &Resource, _ &Resource, n u64) { fixture.samples << n }

fn m_lines(_ &Resource, _ &Resource, indent &string) []string {
	return if fixture.samples.len == 0 { []string{} } else { [*indent + 'fixture metric'] }
}

fn metrics_api() MetricsApi {
	return MetricsApi{ context: native('metrics-api'), create: m_create, is_empty: m_empty, discard_pending: m_discard, record_sample: m_record, lines: m_lines }
}

fn p_trace(_ &Resource) Handle {
	h := native('trace')
	fixture.trace_previous[h.id()] = fixture.tracing
	fixture.tracing++
	return h
}

fn p_frames(_ &Resource) Handle {
	h := native('frame-collector')
	fixture.frame_offsets[h.id()] = fixture.frames.len
	return h
}

fn p_journal(_ &Resource, _ &Resource) Handle {
	h := native('journal-collector')
	fixture.journal_offsets[h.id()] = fixture.journal.len
	return h
}

fn p_collect_frames(_ &Resource, h &Resource) []FrameEvent {
	return fixture.frames[fixture.frame_offsets[h.id]..].clone()
}

fn p_collect_journal(_ &Resource, h &Resource) []JournalEntry {
	return fixture.journal[fixture.journal_offsets[h.id]..].clone()
}

fn profiler_api() ProfilerApi {
	return ProfilerApi{ context: native('profiler-api'), trace_scope: p_trace, frame_collector: p_frames, journal_collector: p_journal, collect_frames: p_collect_frames, collect_journal: p_collect_journal }
}

fn b_begin(_ &Resource, _ IterationMode) { fixture.remaining = fixture.iterations }

fn b_next(_ &Resource) bool {
	if fixture.remaining <= 0 { return false }
	fixture.remaining--
	return true
}

fn b_start(_ &Resource) {
	assert !fixture.timed
	fixture.timed = true
	fixture.starts++
}

fn b_stop(_ &Resource) {
	assert fixture.timed
	fixture.timed = false
	fixture.stops++
}

fn b_finish(_ &Resource) {
	assert !fixture.timed
}

fn bencher() Bencher {
	return new_bencher(native('bencher'), BencherBindings{ begin: b_begin, next: b_next, start_timing: b_start, stop_timing: b_stop, finish: b_finish })
}

struct FakeRuntime {}

fn (_ &FakeRuntime) cached_dispatcher() Handle {
	if fixture.cached.len == 0 {
		fixture.cached << native('dispatcher')
		fixture.cache_creations++
	}
	return fixture.cached[0].clone()
}

fn (_ &FakeRuntime) new_platform(dispatcher Handle, text Handle, renderers []Handle) Handle {
	mut owners := [dispatcher, text]
	for i in 0 .. renderers.len { owners << renderers[i].clone() }
	return retain('platform', owners)
}

fn (_ &FakeRuntime) executors(platform &Handle) Executors {
	return Executors{ background: retain('background', [platform.clone()]), foreground: retain('foreground', [platform.clone()]) }
}

fn (_ &FakeRuntime) is_threaded(_ &Handle) bool { return true }

fn (_ &FakeRuntime) new_app(platform Handle, assets bool, http bool) Handle {
	assert assets && http
	return retain('app', [platform])
}

fn (_ &FakeRuntime) dispatch(app &Handle, call AppCall) !Value {
	mut owned := call
	defer { owned.drop() }
	fixture.operations << owned.operation
	match owned.operation {
		.open_window {
			assert owned.maximized && owned.empty_root
			window := native('window')
			id := window.id()
			fixture.windows[id] = FakeWindow{ native: [window], open: true }
			return Value{ number: id }
		}
		.activate_window {
			if owned.window !in fixture.windows { return error('closed') }
			fixture.windows[owned.window].scheduled = true
		}
		.update {
			fixture.flushes++
			if fixture.flush_pending > 0 {
				fixture.flush_pending--
				fixture.queue++
			}
		}
		.quit { fixture.quit = true }
		.update_window, .read_window, .replace_root {
			if owned.window !in fixture.windows || !fixture.windows[owned.window].open {
				return error('closed')
			}
		}
		.with_window {
			if owned.entity == fixture.missing_entity && fixture.missing_entity != 0 {
				return EntityWindowMissingError{ entity: owned.entity }
			}
		}
		else {}
	}
	if owned.callbacks.len > 0 {
		return owned.callbacks.pop().invoke(&Invocation{ app: app.id(), window: owned.window, entity: owned.entity })
	}
	return Value{}
}

fn (_ &FakeRuntime) windows(_ &Handle) []WindowState {
	mut result := []WindowState{}
	for _, w in &fixture.windows {
		if w.open {
			result << WindowState{ id: w.native[0].id(), frame_scheduled: w.scheduled, dirty: w.dirty, needs_present: w.present, platform: w.native[0].clone() }
		}
	}
	return result
}

fn (_ &FakeRuntime) window(_ &Handle, id u64) ?WindowState {
	if id !in fixture.windows || !fixture.windows[id].open { return none }
	return WindowState{ id: id, frame_scheduled: fixture.windows[id].scheduled, dirty: fixture.windows[id].dirty, needs_present: fixture.windows[id].present, platform: fixture.windows[id].native[0].clone() }
}

fn (_ &FakeRuntime) simulate_frame(window &Handle) bool {
	id := window.id()
	if !fixture.windows[id].scheduled { return false }
	fixture.frames_run++
	fixture.windows[id].dirty = false
	fixture.windows[id].present = false
	fixture.windows[id].scheduled = fixture.windows[id].animate
	if fixture.close_after_frame != 0 {
		fixture.windows[fixture.close_after_frame].open = false
		fixture.close_after_frame = 0
	}
	if fixture.tracing > 0 {
		fixture.frames << FrameEvent{ kind: .draw, draw_duration: nanos(4), invalidations: 1 }
		fixture.journal << JournalEntry{ is_event: true, event: ForegroundEvent{ kind: .draw, duration: nanos(4) } }
	}
	return true
}

fn (_ &FakeRuntime) ready_main_count(_ &Handle) int {
	return fixture.queue + fixture.tasks.len + fixture.futures.len
}

fn (_ &FakeRuntime) poll_main(_ &Handle) bool {
	if fixture.futures.len > 0 {
		id := fixture.futures.keys()[0]
		if output := fixture.futures[id][0].poll() {
			fixture.background_outputs[id] = [output]
			fixture.futures.delete(id)
		}
		return true
	}
	if fixture.tasks.len > 0 {
		mut work := fixture.tasks.pop()
		if work.poll() { work.drop() } else { fixture.tasks << work }
		return true
	}
	if fixture.queue <= 0 { return false }
	fixture.queue--
	fixture.clock++
	if fixture.tracing > 0 {
		fixture.journal << JournalEntry{ is_event: true, event: ForegroundEvent{ kind: .task_poll, duration: nanos(6) } }
	}
	return true
}

fn (_ &FakeRuntime) has_background_work(_ &Handle) bool { return fixture.background_work > 0 }

fn (_ &FakeRuntime) wait_for_work(_ &Handle) {
	fixture.clock++
	if fixture.background_work > 0 {
		fixture.background_work--
		fixture.queue++
	}
}

fn (_ &FakeRuntime) is_idle(_ &Handle) bool {
	return fixture.queue == 0 && fixture.tasks.len == 0 && fixture.futures.len == 0 && fixture.background_work == 0
}

fn (_ &FakeRuntime) cancel_pending_timers(_ &Handle) int {
	fixture.cancel_calls++
	n := fixture.timers
	fixture.timers = 0
	if n > 0 { fixture.queue++ }
	return n
}

fn (_ &FakeRuntime) dispatcher_debug(_ &Handle) string { return 'fixture dispatcher' }

fn (_ &FakeRuntime) now() Nanos {
	fixture.clock++
	return nanos(fixture.clock)
}

fn (_ &FakeRuntime) spawn_completion(_ &Handle, work CompletionWork) Handle {
	fixture.tasks << work
	return native('completion-task')
}

fn (_ &FakeRuntime) poll_task(task &Handle) ?Value {
	id := task.id()
	if id in fixture.background_outputs {
		value := fixture.background_outputs[id].pop()
		fixture.background_outputs.delete(id)
		return value
	}
	if id in fixture.futures { return none }
	fixture.task_polls[id]++
	if fixture.task_polls[id] < 2 { return none }
	return Value{ owners: [native('output')], number: 42 }
}

fn (_ &FakeRuntime) background_spawn(_ &Handle, work Future) Handle {
	task := native('background-task')
	fixture.futures[task.id()] = [work]
	return task
}

fn (_ &FakeRuntime) simulate_resize(window &Handle, _ f32, _ f32) {
	fixture.windows[window.id()].scheduled = true
	fixture.windows[window.id()].dirty = true
}

fn (_ &FakeRuntime) begin_window_update(app &Handle, window u64, _ u64, locate bool) !WindowUpdate {
	id := if locate { fixture.windows.keys()[0] } else { window }
	if id !in fixture.windows || !fixture.windows[id].open { return error('closed') }
	return WindowUpdate{ guard: native('window-update'), invocation: Invocation{ app: app.id(), window: id } }
}

fn runtime() RuntimeOwner { return runtime_owner(native('runtime'), FakeRuntime{}) }

fn make_context['a](b &'a Bencher) BenchAppContext['a] {
	r := runtime()
	h := histogram_api()
	m := metrics_api()
	p := profiler_api()
	platform := bench_platform(&r, native('text'), []Handle{})
	return new_bench_context(platform, 'fixture', b, r, &p, &h, &m)
}

fn basic_work['a](_ &Resource, mut cx BenchAppContext['a]) ! {
	assert fixture.timed && fixture.tracing == 1
	fixture.work_calls++
	fixture.journal << JournalEntry{ is_event: true, event: ForegroundEvent{ kind: .action, duration: nanos(9) } }
	for key in fixture.windows.keys() {
		fixture.windows[key].scheduled = true
		fixture.windows[key].dirty = true
		fixture.windows[key].present = true
	}
}

fn task_setup['a](_ &Resource, mut cx BenchAppContext['a]) !Value {
	assert !fixture.timed && fixture.tracing == 0
	fixture.setup_calls++
	return Value{ owners: [native('input')] }
}

fn task_work['a](_ &Resource, mut value Value, mut cx BenchAppContext['a]) !Handle {
	assert fixture.timed && fixture.tracing == 1
	fixture.work_calls++
	return native('task')
}

fn renderer_work(_ &Resource, invocation &Invocation) ! {
	assert fixture.timed
	fixture.work_calls++
	fixture.windows[invocation.window].scheduled = true
	fixture.windows[invocation.window].dirty = true
	fixture.windows[invocation.window].present = true
}

fn session_setup['a](_ &Resource, mut cx BenchAppContext['a]) !SessionInput {
	assert !fixture.timed && fixture.tracing == 0
	fixture.setup_calls++
	window := cx.add_empty_window()
	stop := stop_flag()
	fixture.stopping = [stop.clone()]
	return SessionInput{ input: Value{ owners: [native('input')] }, window: window.window, stopped: stop }
}

fn session_input(_ &Resource, mut value Value, turn u64, invocation &Invocation) ! {
	assert fixture.timed && fixture.tracing == 1
	fixture.input_turns << turn
	if fixture.fail_input { return error('input failed') }
	fixture.windows[invocation.window].dirty = true
	fixture.windows[invocation.window].present = true
	fixture.windows[invocation.window].scheduled = true
	fixture.windows[invocation.window].animate = true
	fixture.stopping[0].stop()
}

fn cb_value(_ &Resource, call &Invocation) !Value {
	return Value{ number: call.window, text: 'returned'.to_owned() }
}

fn report_scope() {
	h := histogram_api()
	m := metrics_api()
	report := bench_report_with_frame_budget_nanos(nanos(10), &h, &m)
	assert report.foreground_work() == none
	report.record_foreground_events(&[
		ForegroundEvent{ kind: .task_poll, duration: nanos(10) },
		ForegroundEvent{ kind: .action, duration: nanos(11) },
		ForegroundEvent{ kind: .small_polls, duration: nanos(1000), small_polls_total: nanos(21) },
		ForegroundEvent{ kind: .draw, duration: nanos(999) },
		ForegroundEvent{ kind: .present, duration: nanos(999) },
	])
	copy := report.clone()
	summary := copy.foreground_work() or { panic('missing') }
	assert summary.count == 3 && summary.total.lo == 42 && summary.max.lo == 21
	assert summary.frame_budget_overruns_total == 3 && summary.frame_budget_overruns_max == 2
	assert report.budget_overruns(nanos(10)) == 0 && report.budget_overruns(nanos(20)) == 1
	report.record_frame_timings(&[
		FrameEvent{ draw_duration: nanos(4), dirty_to_draw: nanos(9), invalidations: 2 },
		FrameEvent{ kind: .present, animation_interval: nanos(16) },
	])
	name := 'sample'
	lines := report.lines(&name)
	assert lines.join('\n').contains('frame budget overruns total: 3')
	assert fixture.precisions == [3, 3, 3, 3, 3]
	assert format_duration(nanos(1_500_000)) == '1.500ms'
}

fn test_report_filtering_quantiles_budgets_and_shared_drop() {
	reset_fixture()
	report_scope()
	finish_fixture()
}

fn trace_scope_case() {
	p := profiler_api()
	app := native('app-fixture')
	fixture.journal << JournalEntry{ is_event: true, event: ForegroundEvent{ duration: nanos(100) } }
	outer := start_trace_scope(p.journal_collector(p.context.native(), app.native()), &p)
	inner := start_trace_scope(p.journal_collector(p.context.native(), app.native()), &p)
	assert fixture.tracing == 2
	fixture.journal << JournalEntry{ is_event: true, event: ForegroundEvent{ duration: nanos(7) } }
	fixture.journal << JournalEntry{}
	inside := inner.finish()
	assert inside.foreground_events().len == 1 && fixture.tracing == 1
	outside := outer.finish()
	assert outside.foreground_events().len == 1 && fixture.tracing == 0
}

fn test_trace_scope_offsets_and_restores_previous_state() {
	reset_fixture()
	trace_scope_case()
	finish_fixture()
}

fn assert_window_owners() {
	for id in fixture.windows.keys() {
		assert fixture.windows[id].native[0].owner.strong_count() == 1
	}
}

fn basic_case() {
	b := bencher()
	mut cx := make_context(&b)
	mut window := cx.add_empty_window()
	assert_window_owners()
	assert (cx.benchmark_name() or { '' }) == 'fixture'
	window.simulate_resize(800, 600)
	assert_window_owners()
	cx.bench_iter(Workload{ capture: native('workload'), call: basic_work }) or { panic(err) }
	assert_window_owners()
	assert fixture.work_calls == 2 && fixture.samples == [u64(2)] && fixture.starts == 1 && fixture.stops == 1
	assert fixture.tracing == 0 && b.available.load()
	assert (cx.bench_report().foreground_work() or { panic('missing') }).count == 2
	window.drop()
	cx.teardown()
	assert_window_owners()
	assert fixture.quit
}

fn test_bench_iter_timing_frames_and_teardown() {
	reset_fixture()
	basic_case()
	finish_fixture()
}

fn batched_case() {
	b := bencher()
	mut cx := make_context(&b)
	initial_runtime_owners := cx.runtime.api.strong_count()
	fixture.flush_pending = 2
	cx.bench_batched_task(TaskWorkload{ capture: native('task-workload'), setup: task_setup, benchmark: task_work }) or { panic(err) }
	assert fixture.setup_calls == 2 && fixture.work_calls == 2
	assert fixture.starts == 2 && fixture.stops == 2 && fixture.tracing == 0
	assert fixture.flushes >= 4 && fixture.tasks.len == 0
	cx.bench_task(TaskWorkload{ capture: native('task-workload'), setup: task_setup, benchmark: task_work }) or { panic(err) }
	assert fixture.setup_calls == 2 && fixture.work_calls == 4
	assert cx.runtime.api.strong_count() == initial_runtime_owners
	cx.teardown()
}

fn test_batched_tasks_setup_destruction_completion_and_settle() {
	reset_fixture()
	batched_case()
	finish_fixture()
}

fn renderer_case() {
	b := bencher()
	mut cx := make_context(&b)
	mut window := cx.add_empty_window()
	fixture.queue = 2
	cx.bench_renderer(native('entity'), RendererWorkload{ capture: native('renderer'), update: renderer_work }) or { panic(err) }
	assert fixture.work_calls == 2 && fixture.queue == 0 && fixture.frames_run >= 3
	window.drop()
	cx.teardown()
}

fn test_renderer_polls_initial_batch_and_presents_after_update() {
	reset_fixture()
	renderer_case()
	finish_fixture()
}

fn session_case() {
	b := bencher()
	mut cx := make_context(&b)
	cx.bench_renderer_session(nanos(1000), SessionWorkload{ capture: native('session'), setup: session_setup, input: session_input }) or { panic(err) }
	assert fixture.input_turns == [u64(0), 0] && fixture.starts == 2 && fixture.stops == 2
	for _, w in fixture.windows {
		assert !w.dirty && !w.present
	}
	assert fixture.tracing == 0 && b.available.load()
	cx.teardown()
}

fn test_renderer_sessions_submit_final_changes_without_animation_delay() {
	reset_fixture()
	session_case()
	finish_fixture()
}

fn error_case() {
	b := bencher()
	mut cx := make_context(&b)
	fixture.fail_input = true
	if _ := cx.bench_renderer_session(nanos(1000), SessionWorkload{ capture: native('session'), setup: session_setup, input: session_input }) {
		assert false
	}
	assert fixture.tracing == 0 && !b.available.load()
	cx.teardown()
}

fn test_error_restores_tracing_and_releases_callback_capture() {
	reset_fixture()
	error_case()
	finish_fixture_after(true)
}

fn delegation_case() {
	b := bencher()
	mut cx := make_context(&b)
	mut window := cx.add_empty_window()
	mut a := cx.new_entity(once(native('callback'), cb_value)) or { panic(err) }
	a.drop()
	mut c := window.new_entity(once(native('callback'), cb_value)) or { panic(err) }
	assert c.number == window.window
	c.drop()
	mut d := window.update(once(native('callback'), cb_value)) or { panic(err) }
	d.drop()
	entity := native('entity')
	window.focus(&entity) or { panic(err) }
	mut task := window.background_spawn(future(native('future'), pending_background))
	task.drop()
	assert AppOperation.new_entity in fixture.operations && AppOperation.focus in fixture.operations
	window.drop()
	fixture.timers = 1
	cx.teardown()
	assert fixture.cancel_calls == 2
}

fn test_app_and_window_callbacks_own_captures_and_cancel_timers() {
	reset_fixture()
	delegation_case()
	finish_fixture()
}

fn cache_case() {
	r := runtime()
	p := bench_platform(&r, native('text'), []Handle{})
	q := bench_platform(&r, native('text'), []Handle{})
	assert p.id() != q.id() && fixture.cache_creations == 1
}

fn test_platform_cache_retains_one_shared_dispatcher() {
	reset_fixture()
	cache_case()
	finish_fixture()
}

fn failing_callback(_ &Resource, _ &Invocation) !Value { return error('original callback failure') }

fn callback_errors_case() {
	b := bencher()
	mut cx := make_context(&b)
	mut window := cx.add_empty_window()
	entity := native('entity')
	fixture.missing_entity = entity.id()
	capture := native('callback-missing')
	capture_id := capture.id()
	if _ := window.update_window_entity(&entity, once(capture, cb_value)) {
		assert false
	} else {
		assert err.msg() == 'entity has no current window; use `update` instead of `update_in`'
	}
	assert fixture.closed[capture_id] == 1
	fixture.missing_entity = 0
	failing_capture := native('callback-failing')
	failing_id := failing_capture.id()
	if _ := window.update_window_entity(&entity, once(failing_capture, failing_callback)) {
		assert false
	} else {
		assert err.msg() == 'original callback failure'
	}
	assert fixture.closed[failing_id] == 1
	mut borrowed := window.app_context()
	mut value := borrowed.update(once(native('mutable-app-callback'), cb_value)) or { panic(err) }
	value.drop()
	window.drop()
	cx.teardown()
}

fn test_window_absence_callback_errors_and_mutable_app_access() {
	reset_fixture()
	callback_errors_case()
	finish_fixture()
}

fn loan_case() {
	b := bencher()
	mut cx := make_context(&b)
	weak := cx.bencher_loan.downgrade()
	mut cloned := cx.clone()
	assert b.borrowed.load() && cx.bencher_loan.strong_count() == 2
	cx.drop()
	assert b.borrowed.load() && cloned.bencher_loan.strong_count() == 1
	cloned.drop()
	assert !b.borrowed.load()
	if _ := weak.upgrade() {
		assert false
	}
	mut reused := make_context(&b)
	assert b.borrowed.load()
	reused.drop()
	assert !b.borrowed.load()
}

fn test_exclusive_bencher_loan_retains_owner_across_context_clones() {
	reset_fixture()
	loan_case()
	finish_fixture()
}

fn pending_background(capture &Resource) ?Value {
	fixture.future_polls[capture.id]++
	if fixture.future_polls[capture.id] < 2 { return none }
	return Value{ owners: [native('background-output')], number: 88 }
}

fn background_future_case() {
	b := bencher()
	mut cx := make_context(&b)
	capture := native('cancelled-future')
	id := capture.id()
	weak := capture.weak()
	mut task := cx.background_spawn(future(capture, pending_background))
	assert fixture.futures.len == 1 && id in fixture.live
	assert cx.runtime.api.get().poll_main(&cx.background)
	assert fixture.future_polls[id] == 1 && fixture.futures.len == 1 && id in fixture.live
	mut clone := task.clone()
	task.drop()
	assert fixture.futures.len == 1 && id in fixture.live
	clone.drop()
	assert fixture.futures.len == 0 && fixture.closed[id] == 1
	if _ := weak.upgrade() {
		assert false
	}
	completed_capture := native('completed-future')
	completed_id := completed_capture.id()
	mut completed := cx.background_spawn(future(completed_capture, pending_background))
	completed_task_id := completed.id()
	assert cx.runtime.api.get().poll_main(&cx.background)
	assert cx.runtime.api.get().poll_main(&cx.background)
	assert fixture.futures.len == 0 && fixture.closed[completed_id] == 1
	assert fixture.background_outputs[completed_task_id].len == 1
	output_id := fixture.background_outputs[completed_task_id][0].owners[0].id()
	assert output_id in fixture.live
	mut output := cx.runtime.api.get().poll_task(&completed) or { panic('missing background output') }
	assert output.number == 88 && fixture.background_outputs.len == 0
	completed.drop()
	assert output_id in fixture.live
	output.drop()
	assert fixture.closed[output_id] == 1
	cx.teardown()
}

fn test_pending_background_future_capture_completion_and_cancellation() {
	reset_fixture()
	background_future_case()
	finish_fixture()
}

fn closed_session_setup['a](capture &Resource, mut cx BenchAppContext['a]) !SessionInput {
	state := session_setup(capture, mut cx)!
	fixture.windows[state.window].open = false
	return state
}

fn deadline_case() {
	b := bencher()
	mut cx := make_context(&b)
	if _ := cx.bench_renderer_session(nanos(0), SessionWorkload{ capture: native('timeout-work'), setup: session_setup, input: session_input }) {
		assert false
	} else {
		assert err.msg().contains('renderer session did not stop within')
	}
	assert fixture.tracing == 0 && fixture.input_turns.len == 0 && fixture.cleanup_timed && !b.available.load()
	cx.teardown()
}

fn test_session_deadline_releases_timed_input_and_restores_tracing() {
	reset_fixture()
	deadline_case()
	finish_fixture_after(true)
}

fn closed_session_case() {
	b := bencher()
	mut cx := make_context(&b)
	if _ := cx.bench_renderer_session(nanos(1000), SessionWorkload{ capture: native('closed-work'), setup: closed_session_setup, input: session_input }) {
		assert false
	} else {
		assert err.msg() == 'renderer session window must remain open'
	}
	assert fixture.tracing == 0 && fixture.input_turns.len == 0 && fixture.cleanup_timed
	cx.teardown()
}

fn test_closed_session_window_releases_input_and_trace_before_error() {
	reset_fixture()
	closed_session_case()
	finish_fixture_after(true)
}

fn bounded_continue() bool {
	fixture.continue_checks++
	return fixture.continue_checks <= fixture.continue_limit
}

fn frame_batch_case() {
	b := bencher()
	mut cx := make_context(&b)
	mut first := cx.add_empty_window()
	mut second := cx.add_empty_window()
	fixture.windows[first.window].scheduled = true
	fixture.windows[second.window].scheduled = true
	fixture.close_after_frame = second.window
	count := fixture.frames_run
	assert cx.dispatch_pending_frames(keep_running)
	assert fixture.frames_run == count + 1 && !fixture.windows[second.window].open
	fixture.windows[second.window].open = true
	fixture.windows[first.window].scheduled = true
	fixture.windows[second.window].scheduled = true
	fixture.continue_limit = 0
	assert !cx.dispatch_pending_frames(bounded_continue)
	assert fixture.frames_run == count + 1 && fixture.continue_checks == 1
	fixture.continue_checks = 0
	fixture.continue_limit = 1
	assert cx.dispatch_pending_frames(bounded_continue)
	assert fixture.frames_run == count + 2 && fixture.continue_checks == 2
	assert fixture.windows[second.window].scheduled
	first.drop()
	second.drop()
	cx.teardown()
}

fn test_frame_batch_skips_closed_later_window_and_stops_on_continuation() {
	reset_fixture()
	frame_batch_case()
	finish_fixture()
}

fn queue_empty_ready() ?Value {
	if fixture.queue > 0 { return none }
	return Value{ owners: [native('ready-output')], number: 77 }
}

fn immediate_ready() ?Value { return Value{ number: 88 } }

fn run_until_case() {
	b := bencher()
	mut cx := make_context(&b)
	mut window := cx.add_empty_window()
	fixture.windows[window.window].scheduled = true
	fixture.queue = 1
	count := fixture.frames_run
	mut value := cx.run_until(queue_empty_ready)
	output_id := value.owners[0].id()
	assert value.number == 77 && fixture.queue == 0 && fixture.frames_run == count
	assert fixture.windows[window.window].scheduled && output_id in fixture.live
	value.drop()
	assert fixture.closed[output_id] == 1
	fixture.queue = 2
	mut ready := cx.run_until(immediate_ready)
	assert ready.number == 88 && fixture.queue == 2 && fixture.frames_run == count
	ready.drop()
	window.drop()
	cx.teardown()
}

fn test_run_until_checks_readiness_before_poll_and_before_final_frame() {
	reset_fixture()
	run_until_case()
	finish_fixture()
}
