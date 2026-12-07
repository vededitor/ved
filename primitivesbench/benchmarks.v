module primitivesbench

import os
import sync.arc

// Criterion retains this concrete lazy state for a case; only run() initializes
// the rectangles. A skipped case performs no geometry or scene construction.
pub struct FinishCase implements Owned, Drop {
mut:
	case     Case
	services HarnessServices @[required]
	fixture  []arc.Arc[RectangleSet]
}

pub fn finish_case(case &Case, services &HarnessServices) FinishCase {
	return FinishCase{ case: Case{ pattern: case.pattern, count: case.count }, services: services.clone() }
}

pub fn (mut callback FinishCase) drop() {
	for mut fixture in callback.fixture { fixture.drop() }
	callback.fixture = []arc.Arc[RectangleSet]{}
	callback.services.drop()
}

pub fn (callback &FinishCase) initialized() bool { return callback.fixture.len > 0 }

pub fn (mut callback FinishCase) run(mut bencher Bencher) {
	if callback.fixture.len == 0 {
		callback.fixture << callback.services.make_rectangles(&callback.case, 512)
	}
	mut operation := FinishBatch{ services: callback.services.clone(), rectangles: callback.fixture[0].clone() }
	defer { operation.drop() }
	bencher.api[0].iter_batched_ref(mut operation, .large_input)
}

pub struct FinishBatch implements Owned, Drop {
mut:
	services   HarnessServices       @[required]
	rectangles arc.Arc[RectangleSet] @[required]
}

pub fn (mut operation FinishBatch) drop() {
	operation.rectangles.drop()
	operation.services.drop()
}

// LargeInput's setup runs outside the timed finish callback. Each setup returns
// a distinct scene with inserted primitives, whose disposal is also untimed.
pub fn (operation &FinishBatch) setup() SceneHandle {
	prepared := operation.services.new_scene()
	prepared.insert(operation.rectangles.get())
	return prepared
}

pub fn (_ &FinishBatch) measure(scene &SceneHandle) { scene.finish() }

struct OrderingFixture implements Owned, Drop {
mut:
	rectangles arc.Arc[RectangleSet] @[required]
	scene      SceneHandle           @[required]
}

fn (mut fixture OrderingFixture) drop() {
	fixture.scene.drop()
	fixture.rectangles.drop()
}

pub struct OrderingCase implements Owned, Drop {
mut:
	case     Case
	services HarnessServices @[required]
	report   MetricReport    @[required]
	fixture  []OrderingFixture
}

pub fn ordering_case(case &Case, services &HarnessServices, report &MetricReport) OrderingCase {
	return OrderingCase{ case: Case{ pattern: case.pattern, count: case.count }, services: services.clone(), report: report.clone() }
}

pub fn (mut callback OrderingCase) drop() {
	callback.report.drop()
	for mut fixture in callback.fixture { fixture.drop() }
	callback.fixture = []OrderingFixture{}
	callback.services.drop()
}

pub fn (callback &OrderingCase) initialized() bool { return callback.fixture.len > 0 }

pub fn (callback &OrderingCase) batches() int {
	assert callback.fixture.len > 0
	return callback.fixture[0].scene.batches()
}

pub fn (mut callback OrderingCase) run(mut bencher Bencher) {
	// Criterion invokes this closure only for selected cases. In particular,
	// --list and a paint-only filter must not build every scene.
	if callback.fixture.len == 0 {
		items := callback.services.make_rectangles(&callback.case, 512)
		cached_scene := callback.services.new_scene()
		callback.fixture << OrderingFixture{ rectangles: items, scene: cached_scene }
	}
	mut operation := OrderingIteration{ services: callback.services.clone(), rectangles: callback.fixture[0].rectangles.clone(), scene: callback.fixture[0].scene.clone() }
	defer { operation.drop() }
	callback.report.iter(mut bencher, mut operation)
}

pub struct OrderingIteration implements Owned, Drop {
mut:
	services   HarnessServices       @[required]
	rectangles arc.Arc[RectangleSet] @[required]
	scene      SceneHandle           @[required]
}

pub fn (mut operation OrderingIteration) drop() {
	operation.scene.drop()
	operation.rectangles.drop()
	operation.services.drop()
}

pub fn (operation &OrderingIteration) run() {
	operation.scene.build(operation.rectangles.get())
	operation.services.black_box_scene(&operation.scene)
}

pub fn scene_finish(mut criterion Criterion, seeds &SeedServices, services &HarnessServices) {
	criterion.api[0].begin_group('Primitives/finish')
	inputs := cases(seeds)
	defer { drop_owned(inputs) }
	for index in 0 .. inputs.len {
		case := &inputs[index]
		mut callback := finish_case(case, services)
		criterion.api[0].bench_finish(case.str(), mut callback)
		callback.drop()
	}
	criterion.api[0].finish_group()
}

pub fn scene_ordering(mut criterion Criterion, seeds &SeedServices, services &HarnessServices) {
	criterion.api[0].begin_group('Primitives/scene')
	inputs := cases(seeds)
	defer { drop_owned(inputs) }
	for index in 0 .. inputs.len {
		case := &inputs[index]
		mut report := services.new_report()
		mut callback := ordering_case(case, services, &report)
		criterion.api[0].bench_ordering(case.str(), mut callback)
		prefix := '  '
		report.print(&prefix)
		if scene_stats_enabled() && callback.initialized() {
			services.stderr(scene_stats_line('Primitives/scene', case, callback.batches()))
		}
		// The source declares report after fixture, so its final owner is released
		// before the scene/rectangle fixture at the end of each case.
		report.drop()
		callback.drop()
	}
	criterion.api[0].finish_group()
}

pub fn scene_stats_enabled() bool {
	value := os.getenv_opt('GPUI_BENCH_SCENE_STATS') or { return false }
	defer { unsafe { value.free() } }
	return value == '1'
}

pub fn paint_rectangles(case &Case, mut context BenchContext, services &HarnessServices) {
	mut window := context.api[0].add_empty_window()
	defer { window.drop() }
	context.api[0].begin_update(&window)
	viewport := context.api[0].viewport_size(&window)
	extent := paint_minimum(paint_minimum(viewport.width, viewport.height) - 64, 512)
	context.api[0].end_update(&window)
	items := services.make_rectangles(case, extent)
	context.api[0].begin_update(&window)
	root := context.api[0].replace_root(&window, new_ordering_view(items))
	context.api[0].end_update(&window)
	context.api[0].run_until_idle()
	context.api[0].begin_update(&window)
	context.api[0].refresh(&window)
	context.api[0].end_update(&window)
	context.api[0].run_until_idle()
	context.api[0].bench_renderer(root, NotifyIteration{})
	context.api[0].begin_update(&window)
	if scene_stats_enabled() {
		batches := context.api[0].rendered_scene_batches(&window)
		services.stderr(scene_stats_line('Primitives/paint', case, batches))
	}
	context.api[0].end_update(&window)
	context.api[0].begin_update(&window)
	context.api[0].remove_window(&window)
	context.api[0].end_update(&window)
	context.api[0].run_until_idle()
}

fn scene_stats_line(group string, case &Case, batches int) string {
	name := case.str()
	defer { unsafe { name.free() } }
	count := batches.str()
	defer { unsafe { count.free() } }
	return 'scene stats ${group}/${name}: batches=${count}'
}
