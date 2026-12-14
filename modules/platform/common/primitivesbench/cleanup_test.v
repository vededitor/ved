module primitivesbench

import os
import sync.arc

#include "@VMODROOT/modules/platform/common/primitivesbench/ownership_checks/heap_checks.h"

fn C.zed_cleanup_begin()
fn C.zed_cleanup_end() int
fn C.zed_cleanup_allocations() int

fn begin_heap_scope() {
	$if track_heap ? {
		C.zed_cleanup_begin()
	}
}

fn end_heap_scope(label string) {
	$if track_heap ? {
		live := C.zed_cleanup_end()
		assert C.zed_cleanup_allocations() > 0
		assert live == 0, label
	}
}

struct HeapCases implements Owned, Drop {
mut:
	values []Case
}

fn (mut owner HeapCases) drop() {
	unsafe { owner.values.free() }
}

struct HeapSeeds {}

fn (_ &HeapSeeds) calculate_seeds(iterations int, explicit &[]u64) []u64 {
	assert iterations == 2 && explicit.len == 0
	return [u64(7), 11]
}

fn test_seed_collection_and_case_names_release_source_and_returned_storage() {
	begin_heap_scope()
	check_seed_collection_scope()
	end_heap_scope('seed collection and case display')
}

fn check_seed_collection_scope() {
	services := unsafe { seed_services(HeapSeeds{}) }
	all := HeapCases{ values: cases(&services) }
	assert all.values.len == 24
	first := all.values[0].str()
	last := all.values[23].str()
	assert first == 'random-256-seed-7' && last == 'overlay-4096'
	unsafe {
		first.free()
		last.free()
	}
	drop_owned(all)
	drop_owned(services)
}

struct HeapRng {}

fn (mut _ HeapRng) uniform_f32(low f32, high f32) f32 {
	assert low < high
	return low
}

fn (mut _ HeapRng) range_int(low int, high int) int {
	return if low == 0 && high == 20 { 16 } else { high - 1 }
}

struct HeapFixtures {}

fn (mut _ HeapFixtures) new_rng(seed u64) RandomSource {
	assert seed == 7
	return HeapRng{}
}

fn (mut _ HeapFixtures) build_path(path Path) ?Path { return path }

fn (mut _ HeapFixtures) prepare_path(path Path, scale f32, mask Bounds, color Color) PaintedPath {
	return PaintedPath{ path: path, scale: scale, content_mask: mask, background: color }
}

fn test_random_text_substrings_and_fixture_owners_release_all_storage() {
	begin_heap_scope()
	check_random_text_scope()
	end_heap_scope('random text substring and Arc fixture')
}

fn check_random_text_scope() {
	mut services := unsafe { fixture_services(HeapFixtures{}) }
	values := random_rectangles(7, 2, 100, mut services)
	assert values.get().items.len == 2
	kind := &values.get().items[0].kind
	match kind {
		TextKind {
			assert *kind.text.get() == 'Ag3 Wq7 fix'
		}
		else {
			assert false
		}
	}
	drop_owned(values)
	drop_owned(services)
}

struct HeapPainter {}

fn (mut _ HeapPainter) paint_quad(_ QuadPaint) {}

fn (mut _ HeapPainter) paint_drop_shadows(_ Bounds, _ f32, _ &[]BoxShadow) {}

fn (mut _ HeapPainter) paint_underline(_ Point, _ f32, _ &UnderlineStyle) {}

fn (mut _ HeapPainter) paint_path(path Path, _ Color) { drop_owned(path) }

fn (mut _ HeapPainter) font() string { return 'font'.repeat(3) }

fn (mut _ HeapPainter) shape_line(text arc.Arc[string], size f32, run TextRun) ShapedLine {
	font := run.font.clone()
	drop_owned(run)
	return ShapedLine{ text: text, font: font, font_size: size, glyph_data: [u8(1), 2, 3] }
}

fn (mut _ HeapPainter) paint_line(_ &ShapedLine, _ Point, _ f32, _ TextAlign) ! {
	return error('failure'.repeat(5))
}

fn (mut _ HeapPainter) log_error(message string) {
	assert message == 'failed to paint text: failurefailurefailurefailurefailure'
	unsafe { message.free() }
}

fn test_paint_failure_releases_owned_error_message_log_and_shaped_line() {
	begin_heap_scope()
	check_paint_failure_scope()
	end_heap_scope('paint failure IError and shaped line')
}

fn check_paint_failure_scope() {
	mut target := unsafe { painter(HeapPainter{}) }
	item := Rectangle{ bounds: Bounds{ size: Size{ width: 32, height: 16 } }, kind: TextKind{ text: arc.new('text'.repeat(3)) } }
	paint(&item, mut target)
	drop_owned(item)
	drop_owned(target)
}

struct HeapScene {}

fn (mut _ HeapScene) clear() {}

fn (mut _ HeapScene) insert(primitive ScenePrimitive) { drop_owned(primitive) }

fn (mut _ HeapScene) finish() {}

fn (mut _ HeapScene) batches() int { return 0 }

struct HeapMetrics {}

fn (mut _ HeapMetrics) iter(mut target Bencher, mut operation OrderingIteration) {
	target.iter(mut operation)
}

fn (mut _ HeapMetrics) print(prefix &string) {
	assert *prefix == '  '
}

struct HeapHarness {}

fn (mut _ HeapHarness) new_scene() Scene { return unsafe { scene(HeapScene{}) } }

fn (mut _ HeapHarness) new_report() MetricReport { return unsafe { metric_report(HeapMetrics{}) } }

fn (mut _ HeapHarness) black_box_scene(value &SceneHandle) {
	assert value.batches() == 0
}

fn (mut _ HeapHarness) stderr(line string) {
	unsafe { line.free() }
}

fn test_harness_inline_state_atomic_guards_and_environment_string_release() {
	previous := os.getenv_opt('GPUI_BENCH_SCENE_STATS')
	defer { if value := previous {
		os.setenv('GPUI_BENCH_SCENE_STATS', value, true)
	} else {
		os.unsetenv('GPUI_BENCH_SCENE_STATS')
	} }
	os.setenv('GPUI_BENCH_SCENE_STATS', '1', true)
	begin_heap_scope()
	check_harness_owner_scope()
	end_heap_scope('harness inline state, atomic guards and environment value')
}

fn check_harness_owner_scope() {
	services := unsafe { harness_services(fixture_services(HeapFixtures{}), HeapHarness{}) }
	report := services.new_report()
	other_report := report.clone()
	prefix := '  '
	report.print(&prefix)
	other_report.print(&prefix)
	scene := services.new_scene()
	other_scene := scene.clone()
	items := rectangle_set([]Rectangle{})
	scene.build(items.get())
	other_scene.finish()
	assert other_scene.batches() == 0 && scene_stats_enabled()
	drop_owned(items)
	drop_owned(report)
	drop_owned(other_report)
	drop_owned(scene)
	drop_owned(other_scene)
	drop_owned(services)
}

fn test_scene_stats_formatting_releases_case_name_and_numeric_temporary() {
	begin_heap_scope()
	check_stats_format_scope()
	end_heap_scope('scene stats case name and numeric conversion')
}

fn check_stats_format_scope() {
	random := Case{ pattern: Pattern{ kind: .random, seed: 18446744073709551615 }, count: 4096 }
	fixed := Case{ pattern: Pattern{ kind: .grid }, count: 256 }
	first := scene_stats_line('Primitives/scene', &random, 12345)
	second := scene_stats_line('Primitives/paint', &fixed, 37)
	assert first == 'scene stats Primitives/scene/random-4096-seed-18446744073709551615: batches=12345'
	assert second == 'scene stats Primitives/paint/grid-256: batches=37'
	unsafe {
		first.free()
		second.free()
	}
}
