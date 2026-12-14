module primitivesbench

import sync.arc

// Native adapters own every retained capture. These concrete callback arguments
// are borrowed only for a native call; no callback is erased into an interface.
pub interface CriterionApi {
mut:
	begin_group(name string)
	bench_finish(name string, mut callback FinishCase)
	bench_ordering(name string, mut callback OrderingCase)
	finish_group()
}

pub struct Criterion implements Owned, Drop {
mut:
	api      []CriterionApi @[required]
	released bool
}

@[unsafe]
pub fn criterion(api CriterionApi) Criterion { return Criterion{ api: [api] } }

pub fn (mut criterion Criterion) drop() {
	if criterion.released { return }
	criterion.released = true
	for criterion.api.len > 0 { drop_owned(criterion.api.pop()) }
	criterion.api = []CriterionApi{}
}

pub enum BatchSize {
	large_input
}

pub interface BencherApi {
mut:
	iter_batched_ref(mut operation FinishBatch, size BatchSize)
	iter(mut operation OrderingIteration)
}

pub struct Bencher implements Owned, Drop {
mut:
	api      []BencherApi @[required]
	released bool
}

@[unsafe]
pub fn bencher(api BencherApi) Bencher { return Bencher{ api: [api] } }

pub fn (mut bencher Bencher) drop() {
	if bencher.released { return }
	bencher.released = true
	for bencher.api.len > 0 { drop_owned(bencher.api.pop()) }
	bencher.api = []BencherApi{}
}

pub fn (mut bencher Bencher) iter(mut operation OrderingIteration) {
	bencher.api[0].iter(mut operation)
}

pub fn (mut bencher Bencher) iter_batched_ref(mut operation FinishBatch, size BatchSize) {
	bencher.api[0].iter_batched_ref(mut operation, size)
}

// MetricApi owns its native report and brackets the supplied concrete operation.
pub interface MetricApi {
mut:
	iter(mut bencher Bencher, mut operation OrderingIteration)
	print(prefix &string)
}

struct ReportState {
mut:
	api []MetricApi @[required]
}

// Inline state is owned by its Arc allocation. An owned atomic gate provides
// a scoped exclusive borrow, avoiding separately allocated shared wrappers.
// Only code holding this gate may form a mutable reference to the state; the
// reference cannot escape the method, and defer releases the gate on return.
struct ReportCore implements Owned, Drop {
mut:
	state    ReportState
	borrowed arc.Atomic[bool] @[required]
}

fn (mut core ReportCore) drop() {
	for core.state.api.len > 0 { drop_owned(core.state.api.pop()) }
	core.state.api = []MetricApi{}

	core.borrowed.drop()
}

pub struct MetricReport implements Owned, Drop {
mut:
	core arc.Arc[ReportCore] @[required]
}

@[unsafe]
pub fn metric_report(api MetricApi) MetricReport {
	return MetricReport{ core: arc.new(ReportCore{ borrowed: arc.new_atomic(false), state: ReportState{ api: [api] } }) }
}

pub fn (report &MetricReport) clone() MetricReport {
	return MetricReport{ core: report.core.clone() }
}

pub fn (mut report MetricReport) drop() { report.core.drop() }

pub fn (report &MetricReport) iter(mut bencher Bencher, mut operation OrderingIteration) {
	core := report.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	state.api[0].iter(mut bencher, mut operation)
}

pub fn (report &MetricReport) print(prefix &string) {
	core := report.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	state.api[0].print(prefix)
}

struct SceneState {
mut:
	scene []Scene @[required]
}

struct SceneCore implements Owned, Drop {
mut:
	state    SceneState
	borrowed arc.Atomic[bool] @[required]
}

fn (mut core SceneCore) drop() {
	for core.state.scene.len > 0 { drop_owned(core.state.scene.pop()) }
	core.state.scene = []Scene{}

	core.borrowed.drop()
}

pub struct SceneHandle implements Owned, Drop {
mut:
	core arc.Arc[SceneCore] @[required]
}

pub fn scene_handle(scene Scene) SceneHandle {
	return SceneHandle{ core: arc.new(SceneCore{ borrowed: arc.new_atomic(false), state: SceneState{ scene: [scene] } }) }
}

pub fn (scene &SceneHandle) clone() SceneHandle { return SceneHandle{ core: scene.core.clone() } }

pub fn (mut scene SceneHandle) drop() { scene.core.drop() }

pub fn (scene &SceneHandle) insert(rectangles &RectangleSet) {
	core := scene.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	insert_primitives(mut state.scene[0], rectangles)
}

pub fn (scene &SceneHandle) build(rectangles &RectangleSet) {
	core := scene.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	build_scene(mut state.scene[0], rectangles)
}

pub fn (scene &SceneHandle) finish() {
	core := scene.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	state.scene[0].api.finish()
}

pub fn (scene &SceneHandle) batches() int {
	core := scene.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	return state.scene[0].api.batches()
}

pub interface HarnessApi {
mut:
	new_scene() Scene
	new_report() MetricReport
	black_box_scene(scene &SceneHandle)
	stderr(line string)
}

struct ServicesState {
mut:
	fixtures []FixtureServices @[required]
	api      []HarnessApi      @[required]
}

struct ServicesCore implements Owned, Drop {
mut:
	state    ServicesState
	borrowed arc.Atomic[bool] @[required]
}

fn (mut core ServicesCore) drop() {
	for core.state.fixtures.len > 0 { drop_owned(core.state.fixtures.pop()) }
	core.state.fixtures = []FixtureServices{}
	for core.state.api.len > 0 { drop_owned(core.state.api.pop()) }
	core.state.api = []HarnessApi{}

	core.borrowed.drop()
}

pub struct HarnessServices implements Owned, Drop {
mut:
	core arc.Arc[ServicesCore] @[required]
}

@[unsafe]
pub fn harness_services(fixtures FixtureServices, api HarnessApi) HarnessServices {
	return HarnessServices{ core: arc.new(ServicesCore{ borrowed: arc.new_atomic(false), state: ServicesState{ fixtures: [fixtures], api: [api] } }) }
}

pub fn (services &HarnessServices) clone() HarnessServices {
	return HarnessServices{ core: services.core.clone() }
}

pub fn (mut services HarnessServices) drop() { services.core.drop() }

fn (services &HarnessServices) make_rectangles(case &Case, extent f32) arc.Arc[RectangleSet] {
	core := services.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	return rectangles(case, extent, mut state.fixtures[0])
}

fn (services &HarnessServices) new_scene() SceneHandle {
	core := services.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	return scene_handle(state.api[0].new_scene())
}

fn (services &HarnessServices) new_report() MetricReport {
	core := services.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	return state.api[0].new_report()
}

fn (services &HarnessServices) black_box_scene(scene &SceneHandle) {
	core := services.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	state.api[0].black_box_scene(scene)
}

fn (services &HarnessServices) stderr(line string) {
	core := services.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'benchmark state already mutably borrowed'
	defer { core.borrowed.store(false) }
	mut state := unsafe { &core.state }
	state.api[0].stderr(line)
}

// Retained native windows/entities share one owner. Raw release and notification
// pointers must be named or noncapturing; native state lives behind retained IDs.
struct HandleCore implements Owned, Drop {
	id      u64
	release fn (u64) @[required]
}

fn (mut core HandleCore) drop() { core.release(core.id) }

pub struct BenchHandle implements Owned, Drop {
pub:
	id u64
mut:
	core arc.Arc[HandleCore] @[required]
}

@[unsafe]
pub fn bench_handle(id u64, release fn (u64)) BenchHandle {
	return BenchHandle{ id: id, core: arc.new(HandleCore{ id: id, release: release }) }
}

pub fn (handle &BenchHandle) clone() BenchHandle {
	return BenchHandle{ id: handle.id, core: handle.core.clone() }
}

pub fn (mut handle BenchHandle) drop() { handle.core.drop() }

pub struct NotifyContext implements Owned, Drop {
mut:
	target BenchHandle       @[required]
	notify fn (&BenchHandle) @[required]
}

@[unsafe]
pub fn notify_context(target BenchHandle, notify fn (&BenchHandle)) NotifyContext {
	return NotifyContext{ target: target, notify: notify }
}

pub fn (mut context NotifyContext) drop() { context.target.drop() }

pub struct NotifyIteration implements Copy {}

pub fn (_ NotifyIteration) run(context &NotifyContext) { context.notify(&context.target) }

pub interface BenchContextApi {
mut:
	add_empty_window() BenchHandle
	begin_update(window &BenchHandle)
	end_update(window &BenchHandle)
	viewport_size(window &BenchHandle) Size
	replace_root(window &BenchHandle, view OrderingView) BenchHandle
	run_until_idle()
	refresh(window &BenchHandle)
	bench_renderer(root BenchHandle, callback NotifyIteration)
	rendered_scene_batches(window &BenchHandle) int
	remove_window(window &BenchHandle)
}

pub struct BenchContext implements Owned, Drop {
mut:
	api      []BenchContextApi @[required]
	released bool
}

// begin_update/end_update delimit each source WindowHandle.update borrow.
// bench_renderer consumes the root and invokes the stateless callback with a
// retained NotifyContext for each frame. No borrowed callback is retained.
@[unsafe]
pub fn bench_context(api BenchContextApi) BenchContext { return BenchContext{ api: [api] } }

pub fn (mut context BenchContext) drop() {
	if context.released { return }
	context.released = true
	for context.api.len > 0 { drop_owned(context.api.pop()) }
	context.api = []BenchContextApi{}
}

pub struct BenchmarkConfig implements Copy {
pub:
	warm_up_ms     u64
	measurement_ms u64
	sample_size    int
}

pub enum BenchmarkTarget {
	paint_rectangles
	scene_ordering
	scene_finish
}

pub struct BenchmarkRegistration implements Owned {
pub:
	name             string
	config           BenchmarkConfig
	targets          []BenchmarkTarget
	paint_group      string
	paint_input_name string
	paint_fps        int
}

pub fn benchmark_registration() BenchmarkRegistration {
	return BenchmarkRegistration{
		name:             'benches'
		config:           BenchmarkConfig{ warm_up_ms: 500, measurement_ms: 1000, sample_size: 20 }
		targets:          [BenchmarkTarget.paint_rectangles, .scene_ordering, .scene_finish]
		paint_group:      'Primitives/paint'
		paint_input_name: 'case'
		paint_fps:        120
	}
}
