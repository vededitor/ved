// SPDX-License-Identifier: Apache-2.0
module gpuibenchcontext

import math.unsigned
import sync.arc

pub type Nanos = unsigned.Uint128

pub fn nanos(value u64) Nanos { return Nanos(unsigned.uint128_from_64(value)) }

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut value Resource) drop() { value.release(value.id) }

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[Resource] @[required]
}

pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{ owner: arc.new(Resource{ id: id, release: release }) }
}

pub fn (value &Handle) clone() Handle { return Handle{ owner: value.owner.clone() } }

@[markused]
pub fn (mut value Handle) drop() { value.owner.drop() }

pub fn (value &'a Handle) native['a]() &'a Resource { return value.owner.get() }

pub fn (value &Handle) id() u64 { return value.owner.get().id }

pub fn (value &Handle) weak() arc.Weak[Resource] { return value.owner.downgrade() }

// The external HDR implementation owns its allocation and its three-digit
// bucket semantics. These callbacks are required, not permissive fallbacks.
pub struct RecordedValue {
pub:
	upper u64
	count u64
}

pub struct HistogramApi implements IClone {
pub:
	context  Handle                                    @[required]
	create   fn (&Resource, int) Handle                @[required]
	record   fn (&Resource, &Resource, u64) !          @[required]
	len      fn (&Resource, &Resource) u64             @[required]
	max      fn (&Resource, &Resource) u64             @[required]
	mean     fn (&Resource, &Resource) f64             @[required]
	quantile fn (&Resource, &Resource, f64) u64        @[required]
	recorded fn (&Resource, &Resource) []RecordedValue @[required]
}

pub struct Histogram implements Drop {
mut:
	native Handle       @[required]
	api    HistogramApi @[required]
}

fn histogram(api &HistogramApi) Histogram {
	return Histogram{ native: api.create(api.context.native(), 3), api: api.clone() }
}

@[markused]
fn (mut value Histogram) drop() {
	value.native.drop()
	value.api.context.drop()
}

fn (value &Histogram) record(n u64) {
	value.api.record(value.api.context.native(), value.native.native(), n) or {}
}

fn (value &Histogram) len() u64 {
	return value.api.len(value.api.context.native(), value.native.native())
}

fn (value &Histogram) max() u64 {
	return value.api.max(value.api.context.native(), value.native.native())
}

fn (value &Histogram) mean() f64 {
	return value.api.mean(value.api.context.native(), value.native.native())
}

fn (value &Histogram) quantile(q f64) u64 {
	return value.api.quantile(value.api.context.native(), value.native.native(), q)
}

fn (value &Histogram) recorded() []RecordedValue {
	return value.api.recorded(value.api.context.native(), value.native.native())
}

pub struct MetricsApi implements IClone {
pub:
	context         Handle                                      @[required]
	create          fn (&Resource) Handle                       @[required]
	is_empty        fn (&Resource, &Resource) bool              @[required]
	discard_pending fn (&Resource, &Resource)                   @[required]
	record_sample   fn (&Resource, &Resource, u64)              @[required]
	lines           fn (&Resource, &Resource, &string) []string @[required]
}

pub struct MetricReport implements Owned, IClone, Drop {
	native Handle     @[required]
	api    MetricsApi @[required]
}

fn metric_report(api &MetricsApi) MetricReport {
	return MetricReport{ native: api.create(api.context.native()), api: api.clone() }
}

pub fn (value &MetricReport) clone() MetricReport {
	return MetricReport{ native: value.native.clone(), api: value.api.clone() }
}

@[markused]
pub fn (mut value MetricReport) drop() {
	value.native.drop()
	value.api.context.drop()
}

pub fn (value &MetricReport) is_empty() bool {
	return value.api.is_empty(value.api.context.native(), value.native.native())
}

pub fn (value &MetricReport) discard_pending() {
	value.api.discard_pending(value.api.context.native(), value.native.native())
}

pub fn (value &MetricReport) record_sample(iterations u64) {
	value.api.record_sample(value.api.context.native(), value.native.native(), iterations)
}

fn (value &MetricReport) lines(indent &string) []string {
	return value.api.lines(value.api.context.native(), value.native.native(), indent)
}

pub enum FrameKind {
	draw
	present
}

pub struct FrameEvent {
pub:
	kind               FrameKind
	draw_duration      Nanos
	dirty_to_draw      ?Nanos
	invalidations      u64
	animation_interval ?Nanos
}

pub enum ForegroundKind {
	task_poll
	action
	input
	small_polls
	draw
	present
}

pub struct ForegroundEvent {
pub:
	kind              ForegroundKind
	duration          Nanos
	small_polls_total Nanos
}

pub struct JournalEntry {
pub:
	is_event bool
	event    ForegroundEvent
}

pub struct ProfilerApi implements IClone {
pub:
	context           Handle                                   @[required]
	trace_scope       fn (&Resource) Handle                    @[required]
	frame_collector   fn (&Resource) Handle                    @[required]
	journal_collector fn (&Resource, &Resource) Handle         @[required]
	collect_frames    fn (&Resource, &Resource) []FrameEvent   @[required]
	collect_journal   fn (&Resource, &Resource) []JournalEntry @[required]
}

// Values crossing the native GPUI boundary retain the complete native payload.
// Single-use callbacks own captures, and results own entities/tasks/output.
pub struct Value implements Owned, Drop {
pub mut:
	owners []Handle
pub:
	number u64
pub mut:
	text string
}

@[markused]
pub fn (mut value Value) drop() {
	value.owners = []Handle{}
	value.text = ''.to_owned()
}

pub struct Once implements Owned, Drop {
	capture Handle @[required]
	call    fn (&Resource, &Invocation) !Value @[required]
}

pub fn once(capture Handle, call fn (&Resource, &Invocation) !Value) Once {
	return Once{ capture: capture, call: call }
}

@[markused]
pub fn (mut callback Once) drop() { callback.capture.drop() }

pub fn (callback Once) invoke(input &Invocation) !Value {
	mut owned := callback
	defer { owned.drop() }
	return owned.call(owned.capture.native(), input)
}

// The executor owns this future until Ready or cancellation. Pending polls
// retain its capture; unlike a FnOnce callback, polling may happen repeatedly.
pub struct Future implements Owned, Drop {
	capture Handle                @[required]
	poll_fn fn (&Resource) ?Value @[required]
}

pub fn future(capture Handle, poll fn (&Resource) ?Value) Future {
	return Future{ capture: capture, poll_fn: poll }
}

pub fn (value &Future) poll() ?Value { return value.poll_fn(value.capture.native()) }

@[markused]
pub fn (mut value Future) drop() { value.capture.drop() }

pub struct Invocation {
pub:
	app    u64
	window u64
	entity u64
}

pub enum AppOperation {
	update
	read
	new_entity
	reserve_entity
	insert_entity
	update_entity
	read_entity
	update_window
	with_window
	read_window
	read_global
	replace_root
	focus
	quit
	open_window
	activate_window
	resize
}

pub struct AppCall implements Owned, Drop {
pub:
	operation  AppOperation
	window     u64
	entity     u64
	width      f32
	height     f32
	maximized  bool
	empty_root bool
pub mut:
	callbacks []Once
	owners    []Handle
}

@[markused]
pub fn (mut call AppCall) drop() {
	call.callbacks = []Once{}
	call.owners = []Handle{}
}

pub struct WindowState implements Owned, IClone, Drop {
pub:
	id              u64
	frame_scheduled bool
	dirty           bool
	needs_present   bool
	platform        Handle @[required]
}

pub fn (window &WindowState) clone() WindowState {
	return WindowState{ id: window.id, frame_scheduled: window.frame_scheduled, dirty: window.dirty, needs_present: window.needs_present, platform: window.platform.clone() }
}

@[markused]
pub fn (mut window WindowState) drop() { window.platform.drop() }

// Native with_window reports absence separately from callback/native errors.
pub struct EntityWindowMissingError {
pub:
	entity u64
}

pub fn (_ EntityWindowMissingError) msg() string { return 'entity has no current window' }

pub fn (_ EntityWindowMissingError) code() int { return 0 }

pub struct Executors implements Owned, Drop {
pub:
	background Handle @[required]
	foreground Handle @[required]
}

@[markused]
pub fn (mut executors Executors) drop() {
	executors.background.drop()
	executors.foreground.drop()
}

pub struct WindowUpdate implements Owned, Drop {
pub:
	guard      Handle @[required]
	invocation Invocation
}

@[markused]
pub fn (mut update WindowUpdate) drop() { update.guard.drop() }

// Required bindings to missing Platform/App/ThreadedDispatcher/Task services.
// AppCall dispatches only sibling App methods; all benchmark orchestration is
// local. cached_dispatcher must implement the source thread-local OnceCell.
pub interface Runtime {
	cached_dispatcher() Handle
	new_platform(dispatcher Handle, text_system Handle, renderer_factory []Handle) Handle
	executors(platform &Handle) Executors
	is_threaded(executor &Handle) bool
	new_app(platform Handle, empty_assets bool, blocked_http bool) Handle
	dispatch(app &Handle, call AppCall) !Value
	windows(app &Handle) []WindowState
	window(app &Handle, window u64) ?WindowState
	simulate_frame(platform_window &Handle) bool
	ready_main_count(executor &Handle) int
	poll_main(executor &Handle) bool
	has_background_work(executor &Handle) bool
	wait_for_work(executor &Handle)
	is_idle(executor &Handle) bool
	cancel_pending_timers(executor &Handle) int
	dispatcher_debug(executor &Handle) string
	now() Nanos
	spawn_completion(executor &Handle, work CompletionWork) Handle
	poll_task(task &Handle) ?Value
	background_spawn(executor &Handle, future Future) Handle
	simulate_resize(platform_window &Handle, width f32, height f32)
	begin_window_update(app &Handle, window u64, entity u64, locate_entity bool) !WindowUpdate
}

pub struct RuntimeOwner implements IClone, Drop {
pub:
	owner Handle           @[required]
	api   arc.Arc[Runtime] @[required]
}

pub fn (value &RuntimeOwner) clone() RuntimeOwner {
	return RuntimeOwner{ owner: value.owner.clone(), api: value.api.clone() }
}

@[markused]
pub fn (mut value RuntimeOwner) drop() {
	value.owner.drop()
	value.api.drop()
}

pub enum IterationMode {
	all_iterations
	per_iteration
}

@[heap]
pub struct Bencher implements Drop {
mut:
	dropped      bool
	owner        Handle                        @[required]
	begin        fn (&Resource, IterationMode) @[required]
	next         fn (&Resource) bool           @[required]
	start_timing fn (&Resource)                @[required]
	stop_timing  fn (&Resource)                @[required]
	finish       fn (&Resource)                @[required]
	available    arc.Atomic[bool] = arc.new_atomic(true)
	borrowed     arc.Atomic[bool] = arc.new_atomic(false)
}

@[markused]
pub fn (mut bencher Bencher) drop() {
	if bencher.dropped { return }
	assert !bencher.borrowed.load(), 'cannot drop or replace a Bencher while a benchmark context borrows it'
	bencher.dropped = true
	bencher.owner.drop()
	bencher.available.drop()
	bencher.borrowed.drop()
}

pub struct BencherBindings {
pub:
	begin        fn (&Resource, IterationMode) @[required]
	next         fn (&Resource) bool           @[required]
	start_timing fn (&Resource)                @[required]
	stop_timing  fn (&Resource)                @[required]
	finish       fn (&Resource)                @[required]
}

pub fn new_bencher(owner Handle, api BencherBindings) Bencher {
	return Bencher{ owner: owner, begin: api.begin, next: api.next, start_timing: api.start_timing, stop_timing: api.stop_timing, finish: api.finish }
}

// V lifetime checking retains the borrowed Bencher. This shared lease enforces
// Rust's exclusive RefCell<Option<&mut Bencher>> across context clones.
struct BencherLoan implements Drop {
	flag arc.Atomic[bool]
}

@[markused]
fn (mut loan BencherLoan) drop() {
	loan.flag.store(false)
	loan.flag.drop()
}

fn borrow_bencher(bencher &Bencher) arc.Arc[BencherLoan] {
	assert !bencher.borrowed.swap(true), 'Bencher is already borrowed by another benchmark context'
	return arc.new(BencherLoan{ flag: bencher.borrowed.clone() })
}

pub struct StopFlag implements IClone, Drop {
	value arc.Atomic[bool]
}

pub fn stop_flag() StopFlag { return StopFlag{ value: arc.new_atomic(false) } }

pub fn (flag &StopFlag) clone() StopFlag { return StopFlag{ value: flag.value.clone() } }

@[markused]
pub fn (mut flag StopFlag) drop() { flag.value.drop() }

pub fn (flag &StopFlag) stop() { flag.value.store(true) }

pub fn (flag &StopFlag) stopped() bool { return flag.value.load() }

pub fn runtime_owner(owner Handle, api Runtime) RuntimeOwner {
	return RuntimeOwner{ owner: owner, api: arc.new(api) }
}
