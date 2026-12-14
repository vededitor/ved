module primitivesbench

import math
import os
import sync.arc

// These native fakes execute synchronously. Every capture is owned; temporary
// mutable access to the shared trace stays within the current host callback.
struct RandomCall implements Copy {
	kind     int
	low      f32
	high     f32
	int_low  int
	int_high int
}

struct FixtureTrace {
mut:
	seeds           []u64
	float_values    []f32
	int_values      []int
	float_index     int
	int_index       int
	random_calls    []RandomCall
	paths           []Path
	prepared        []PaintedPath
	fail_path_at    int = -1
	rng_drops       int
	fixture_drops   int
	seed_calls      int
	seed_iterations int
	seed_explicit   []u64
	seed_answers    []u64
	seed_drops      int
}

struct FakeRng implements Owned, Drop {
mut:
	trace arc.Arc[FixtureTrace]
}

fn (mut rng FakeRng) drop() {
	mut trace := unsafe { rng.trace.get() }
	trace.rng_drops++
	rng.trace.drop()
}

fn (mut rng FakeRng) uniform_f32(low f32, high f32) f32 {
	mut trace := unsafe { rng.trace.get() }
	trace.random_calls << RandomCall{ kind: 0, low: low, high: high }
	assert trace.float_index < trace.float_values.len
	value := trace.float_values[trace.float_index]
	trace.float_index++
	assert value >= low && value < high
	return value
}

fn (mut rng FakeRng) range_int(low int, high int) int {
	mut trace := unsafe { rng.trace.get() }
	trace.random_calls << RandomCall{ kind: 1, int_low: low, int_high: high }
	assert trace.int_index < trace.int_values.len
	value := trace.int_values[trace.int_index]
	trace.int_index++
	assert value >= low && value < high
	return value
}

struct FakeFixtures implements Owned, Drop {
mut:
	trace arc.Arc[FixtureTrace]
}

fn (mut host FakeFixtures) drop() {
	mut trace := unsafe { host.trace.get() }
	trace.fixture_drops++
	host.trace.drop()
}

fn (mut host FakeFixtures) new_rng(seed u64) RandomSource {
	mut trace := unsafe { host.trace.get() }
	trace.seeds << seed
	return FakeRng{ trace: host.trace.clone() }
}

fn (mut host FakeFixtures) build_path(path Path) ?Path {
	mut trace := unsafe { host.trace.get() }
	call := trace.paths.len
	trace.paths << path.clone()
	if call == trace.fail_path_at {
		drop_owned(path)
		return none
	}
	return path
}

fn (mut host FakeFixtures) prepare_path(path Path, scale f32, content_mask Bounds, background Color) PaintedPath {
	result := PaintedPath{ path: path, scale: scale, content_mask: content_mask, background: background, bins: [
		u8(17),
		23,
	] }
	mut trace := unsafe { host.trace.get() }
	trace.prepared << result.clone()
	return result
}

struct FakeSeeds implements Owned, Drop {
mut:
	trace arc.Arc[FixtureTrace]
}

fn (mut host FakeSeeds) drop() {
	mut trace := unsafe { host.trace.get() }
	trace.seed_drops++
	host.trace.drop()
}

fn (host &FakeSeeds) calculate_seeds(iterations int, explicit &[]u64) []u64 {
	mut trace := unsafe { host.trace.get() }
	trace.seed_calls++
	trace.seed_iterations = iterations
	trace.seed_explicit = explicit.clone()
	return trace.seed_answers.clone()
}

fn fake_fixture_services(trace &arc.Arc[FixtureTrace]) FixtureServices {
	return unsafe { fixture_services(FakeFixtures{ trace: trace.clone() }) }
}

fn close_f32(actual f32, expected f32) {
	assert math.abs(actual - expected) < 0.0002, '${actual} != ${expected}'
}

fn assert_bounds(actual Bounds, x f32, y f32, width f32, height f32) {
	close_f32(actual.origin.x, x)
	close_f32(actual.origin.y, y)
	close_f32(actual.size.width, width)
	close_f32(actual.size.height, height)
}

fn test_cases_preserve_seed_and_pattern_order_and_display() {
	trace := arc.new(FixtureTrace{ seed_answers: [u64(7), 11] })
	services := unsafe { seed_services(FakeSeeds{ trace: trace.clone() }) }
	all := cases(&services)
	assert all.len == 24
	assert trace.get().seed_calls == 1 && trace.get().seed_iterations == 2
	assert trace.get().seed_explicit.len == 0
	for batch, count in [256, 1024, 4096] {
		base := batch * 8
		assert all[base].str() == 'random-${count}-seed-7'
		assert all[base + 1].str() == 'random-${count}-seed-11'
		for offset, kind in [PatternKind.grid, .stripes, .overlap, .nested, .clusters, .overlay] {
			assert all[base + 2 + offset].pattern.kind == kind
			assert all[base + 2 + offset].str() == '${kind}-${count}'
		}
	}
	drop_owned(services)
	assert trace.get().seed_drops == 1 && trace.strong_count() == 1
}

fn test_all_fixed_geometry_patterns_and_periodic_overlay() {
	trace := arc.new(FixtureTrace{})
	mut services := fake_fixture_services(&trace)
	grid := rectangles(&Case{ pattern: Pattern{ kind: .grid }, count: 5 }, 120, mut services)
	for index, origin in [Point{ x: 32, y: 32 }, Point{ x: 72, y: 32 }, Point{ x: 112, y: 32 },
		Point{ x: 32, y: 72 }, Point{ x: 72, y: 72 }] {
		item := &grid.get().items[index]
		assert_bounds(item.bounds, origin.x, origin.y, 16, 16)
		assert item.kind is QuadKind && item.background == item.color
		assert item.color == Color{ h: f32(index) / 5, s: 1, l: 0.5, a: 1 }
	}
	stripes := rectangles(&Case{ pattern: Pattern{ kind: .stripes }, count: 5 }, 12, mut services)
	for index, y in [f32(32), 36, 40, 32, 36] {
		assert_bounds(stripes.get().items[index].bounds, 32, y, 12, 2)
	}
	overlap := rectangles(&Case{ pattern: Pattern{ kind: .overlap }, count: 4 }, 100, mut services)
	for index in 0 .. 4 { assert_bounds(overlap.get().items[index].bounds, 32, 32, 100, 100) }
	nested := rectangles(&Case{ pattern: Pattern{ kind: .nested }, count: 4 }, 100, mut services)
	for index, inset in [f32(0), 7.5, 15, 22.5] {
		assert_bounds(nested.get().items[index].bounds, 32 + inset, 32 + inset, 100 - inset * 2, 100 - inset * 2)
	}
	clusters := rectangles(&Case{ pattern: Pattern{ kind: .clusters }, count: 4 }, 100, mut services)
	for index, origin in [f32(32), 87, 32, 87] {
		assert_bounds(clusters.get().items[index].bounds, origin, origin, 40, 40)
	}
	overlay := rectangles(&Case{ pattern: Pattern{ kind: .overlay }, count: 65 }, 128, mut services)
	assert_bounds(overlay.get().items[0].bounds, 32, 32, 128, 128)
	assert_bounds(overlay.get().items[64].bounds, 32, 32, 128, 128)
	assert_bounds(overlay.get().items[1].bounds, 32 + f32(128) / 9, 32, f32(128) / 9 * 0.4, f32(128) / 9 * 0.4)
	assert_bounds(overlay.get().items[63].bounds, 32, 32 + f32(128) / 9 * 7, f32(128) / 9 * 0.4, f32(128) / 9 * 0.4)
	assert trace.get().seeds.len == 0 && trace.get().paths.len == 0
	drop_owned(services)
	assert trace.get().fixture_drops == 1 && trace.strong_count() == 1
}

fn test_triangle_vertices_fill_close_and_native_failure() {
	trace := arc.new(FixtureTrace{ fail_path_at: 1 })
	mut services := fake_fixture_services(&trace)
	bounds := Bounds{ origin: Point{ x: 10, y: 20 }, size: Size{ width: 30, height: 40 } }
	built := triangle(bounds, mut services) or { panic('first triangle should succeed') }
	assert built.fill && built.closed
	assert built.vertices == [Point{ x: 10, y: 20 }, Point{ x: 40, y: 20 }, Point{ x: 25, y: 60 }]
	assert triangle(bounds, mut services) == none
	assert trace.get().paths.len == 2
	drop_owned(services)
	assert trace.get().fixture_drops == 1
}

fn test_random_ranges_draw_order_thresholds_and_path_fallback() {
	mut floats := []f32{}
	for _ in 0 .. 10 { floats << [f32(math.log(10)), f32(math.log(20)), 3, 4, 0.75] }
	trace := arc.new(FixtureTrace{ float_values: floats, int_values: [0, 8, 9, 10, 11, 12, 13,
		15, 16, 1, 19, 11], fail_path_at: 1 })
	mut services := fake_fixture_services(&trace)
	values := rectangles(&Case{ pattern: Pattern{ kind: .random, seed: 0x1234 }, count: 10 }, 100, mut services)
	assert trace.get().seeds == [u64(0x1234)] && trace.get().rng_drops == 1
	assert trace.get().float_index == 50 && trace.get().int_index == 12
	assert trace.get().random_calls.len == 62
	mut cursor := 0
	for index in 0 .. 10 {
		item := &values.get().items[index]
		assert_bounds(item.bounds, 35, 36, 10, 20)
		assert item.color == Color{ h: 0.75, s: 0.8, l: 0.5, a: 1 } && item.background == item.color
		for offset in 0 .. 5 {
			assert trace.get().random_calls[cursor + offset].kind == 0
		}
		close_f32(trace.get().random_calls[cursor].low, f32(math.log(2)))
		close_f32(trace.get().random_calls[cursor].high, f32(math.log(60)))
		assert trace.get().random_calls[cursor + 1] == trace.get().random_calls[cursor]
		close_f32(trace.get().random_calls[cursor + 2].low, 0)
		close_f32(trace.get().random_calls[cursor + 2].high, 90)
		close_f32(trace.get().random_calls[cursor + 3].high, 80)
		assert trace.get().random_calls[cursor + 4].low == 0 && trace.get().random_calls[cursor + 4].high == 1
		assert trace.get().random_calls[cursor + 5] == RandomCall{ kind: 1, int_low: 0, int_high: 20 }
		cursor += 6
		if index >= 8 {
			assert trace.get().random_calls[cursor] == RandomCall{ kind: 1, int_low: 1, int_high: 12 }
			cursor++
		}
	}
	for index in [0, 1, 7] {
		assert values.get().items[index].kind is QuadKind
	}
	for index in [2, 3] {
		assert values.get().items[index].kind is ShadowKind
	}
	for index in [4, 5] {
		assert values.get().items[index].kind is UnderlineKind
	}
	kind := &values.get().items[6].kind
	match kind {
		PathKind {
			assert kind.path.closed && kind.path.fill
			assert kind.painted.scale == 1
			assert kind.painted.content_mask == scene_content_mask()
			assert kind.painted.background == values.get().items[6].color
			assert kind.painted.bins == [u8(17), 23]
		}
		else {
			assert false
		}
	}
	first_text := &values.get().items[8].kind
	match first_text {
		TextKind {
			assert *first_text.text.get() == 'A'
		}
		else {
			assert false
		}
	}
	last_text := &values.get().items[9].kind
	match last_text {
		TextKind {
			assert *last_text.text.get() == 'Ag3 Wq7 fix'
		}
		else {
			assert false
		}
	}
	assert trace.get().paths.len == 2 && trace.get().prepared.len == 1
	drop_owned(services)
	assert trace.get().fixture_drops == 1 && trace.strong_count() == 1
}

struct PaintTrace {
mut:
	events            []string
	quads             []QuadPaint
	shadow_bounds     []Bounds
	corner_radii      []f32
	shadows           []BoxShadow
	underline_origins []Point
	underline_widths  []f32
	underlines        []UnderlineStyle
	paths             []Path
	path_colors       []Color
	runs              []TextRun
	font_sizes        []f32
	line_origins      []Point
	line_heights      []f32
	line_fonts        []string
	text_counts       []u64
	text_values       []string
	errors            []string
	fail_line         bool
	drops             int
}

struct FakePainter implements Owned, Drop {
mut:
	trace arc.Arc[PaintTrace]
}

fn (mut host FakePainter) drop() {
	mut trace := unsafe { host.trace.get() }
	trace.drops++
	host.trace.drop()
}

fn (mut host FakePainter) paint_quad(quad QuadPaint) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'quad'
	trace.quads << quad
}

fn (mut host FakePainter) paint_drop_shadows(bounds Bounds, corner_radius f32, shadows &[]BoxShadow) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'shadow'
	trace.shadow_bounds << bounds
	trace.corner_radii << corner_radius
	for item in shadows { trace.shadows << item }
}

fn (mut host FakePainter) paint_underline(origin Point, width f32, style &UnderlineStyle) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'underline'
	trace.underline_origins << origin
	trace.underline_widths << width
	trace.underlines << *style
}

fn (mut host FakePainter) paint_path(path Path, color Color) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'path'
	trace.paths << path
	trace.path_colors << color
}

fn (mut host FakePainter) font() string {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'font'
	return 'Inter'.clone()
}

fn (mut host FakePainter) shape_line(text arc.Arc[string], font_size f32, run TextRun) ShapedLine {
	font := run.font.clone()
	mut trace := unsafe { host.trace.get() }
	trace.events << 'shape'
	trace.runs << run
	trace.font_sizes << font_size
	return ShapedLine{ text: text, font: font, font_size: font_size, glyph_data: [
		u8(42),
		7,
	] }
}

fn (mut host FakePainter) paint_line(line &ShapedLine, origin Point, line_height f32, alignment TextAlign) ! {
	assert alignment == .left && line.glyph_data == [u8(42), 7]
	mut trace := unsafe { host.trace.get() }
	trace.events << 'line'
	trace.line_origins << origin
	trace.line_heights << line_height
	trace.line_fonts << line.font.clone()
	trace.text_counts << line.text.strong_count()
	trace.text_values << line.text.get().clone()
	if trace.fail_line { return error('native paint failure') }
}

fn (mut host FakePainter) log_error(message string) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'error'
	trace.errors << message
}

fn fake_paint_services(trace &arc.Arc[PaintTrace]) Painter {
	return unsafe { painter(FakePainter{ trace: trace.clone() }) }
}

fn fixture_bounds(height f32) Bounds {
	return Bounds{ origin: Point{ x: 11, y: 13 }, size: Size{ width: 31, height: height } }
}

fn fixture_color() Color { return Color{ h: 0.2, s: 0.3, l: 0.4, a: 0.5 } }

fn fixture_path() Path {
	return Path{ closed: true, fill: true, vertices: [Point{ x: 1, y: 2 }, Point{ x: 3, y: 4 },
		Point{ x: 5, y: 6 }] }
}

fn test_paint_all_kinds_and_exact_shadow_underline_path_values() {
	trace := arc.new(PaintTrace{})
	mut target := fake_paint_services(&trace)
	bounds := fixture_bounds(9)
	color := fixture_color()
	background := Color{ h: 0.8, s: 1, l: 0.2, a: 1 }
	paint(&Rectangle{ bounds: bounds, color: color, background: background }, mut target)
	paint(&Rectangle{ bounds: bounds, color: color, kind: ShadowKind{} }, mut target)
	paint(&Rectangle{ bounds: bounds, color: color, kind: UnderlineKind{} }, mut target)
	paint(&Rectangle{ bounds: fixture_bounds(2), color: color, kind: UnderlineKind{} }, mut target)
	original := fixture_path()
	paint(&Rectangle{ bounds: bounds, color: color, kind: PathKind{ path: original.clone() } }, mut target)
	assert trace.get().events == ['quad', 'shadow', 'underline', 'underline', 'path']
	assert trace.get().quads == [QuadPaint{ bounds: bounds, background: background }]
	assert trace.get().shadow_bounds == [bounds] && trace.get().corner_radii == [f32(4)]
	assert trace.get().shadows == [BoxShadow{ color: color, offset: Point{ x: 0, y: 2 }, blur_radius: 6, spread_radius: 0, inset: false }]
	assert trace.get().underline_origins == [bounds.origin, bounds.origin]
	assert trace.get().underline_widths == [f32(31), 31]
	assert trace.get().underlines[0] == UnderlineStyle{ thickness: 4, color: color, wavy: false }
	assert trace.get().underlines[1].thickness == 2
	assert trace.get().paths[0] == original && trace.get().path_colors == [color]
	drop_owned(original)
	assert trace.get().paths[0].vertices == [Point{ x: 1, y: 2 }, Point{ x: 3, y: 4 }, Point{ x: 5, y: 6 }]
	drop_owned(target)
	assert trace.get().drops == 1 && trace.strong_count() == 1
}

fn test_text_paint_clamping_byte_length_error_logging_and_line_release() {
	trace := arc.new(PaintTrace{})
	mut target := fake_paint_services(&trace)
	text := arc.new('λa'.clone())
	for index, height in [f32(3), 12, 70] {
		item := Rectangle{ bounds: fixture_bounds(height), color: fixture_color(), kind: TextKind{ text: text.clone() } }
		assert text.strong_count() == 2
		paint(&item, mut target)
		paint(&item, mut target)
		assert text.strong_count() == 2
		for offset in 0 .. 2 {
			at := index * 2 + offset
			assert trace.get().font_sizes[at] == [f32(8), 12, 32][index]
			assert trace.get().runs[at].len == 3 && trace.get().runs[at].font == 'Inter'
			assert trace.get().runs[at].color == fixture_color()
			assert trace.get().runs[at].background_color == none && trace.get().runs[at].underline == none && trace.get().runs[at].strikethrough == none
			assert trace.get().line_origins[at] == item.bounds.origin
			assert trace.get().line_heights[at] == trace.get().font_sizes[at]
			assert trace.get().line_fonts[at] == 'Inter' && trace.get().text_values[at] == 'λa'
			assert trace.get().text_counts[at] == 3
		}
		drop_owned(item)
	}
	assert text.strong_count() == 1
	mut record := unsafe { trace.get() }
	record.fail_line = true
	failure_item := Rectangle{ bounds: fixture_bounds(8), color: fixture_color(), kind: TextKind{ text: text.clone() } }
	paint(&failure_item, mut target)
	drop_owned(failure_item)
	assert trace.get().errors == ['failed to paint text: native paint failure']
	assert trace.get().events[trace.get().events.len - 4..] == ['font', 'shape', 'line', 'error']
	assert text.strong_count() == 1
	drop_owned(target)
	assert trace.get().drops == 1 && trace.strong_count() == 1
}

struct SceneTrace {
mut:
	events     []string
	primitives []ScenePrimitive
	finishes   int
	drops      int
}

struct FakeScene implements Owned, Drop {
mut:
	trace arc.Arc[SceneTrace]
}

fn (mut host FakeScene) drop() {
	mut trace := unsafe { host.trace.get() }
	trace.drops++
	host.trace.drop()
}

fn (mut host FakeScene) clear() {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'clear'
	trace.primitives.clear()
}

fn (mut host FakeScene) insert(primitive ScenePrimitive) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'insert'
	trace.primitives << primitive
}

fn (mut host FakeScene) finish() {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'finish'
	trace.finishes++
}

fn (mut host FakeScene) batches() int { return host.trace.get().primitives.len }

fn fake_scene_services(trace &arc.Arc[SceneTrace]) Scene {
	return unsafe { scene(FakeScene{ trace: trace.clone() }) }
}

fn test_scene_primitive_fields_order_glyph_bytes_and_finish_boundary() {
	trace := arc.new(SceneTrace{})
	mut target := fake_scene_services(&trace)
	bounds := fixture_bounds(3)
	color := fixture_color()
	background := Color{ h: 0.8, s: 0.9, l: 1, a: 0.7 }
	prepared := PaintedPath{ path: fixture_path(), scale: 2, content_mask: fixture_bounds(10), background: background, bins: [
		u8(4),
		5,
	] }
	values := RectangleSet{ items: [
		Rectangle{ bounds: bounds, color: color, background: background },
		Rectangle{ bounds: bounds, color: color, kind: ShadowKind{} },
		Rectangle{ bounds: bounds, color: color, kind: UnderlineKind{} },
		Rectangle{ bounds: bounds, color: color, kind: PathKind{ path: fixture_path(), painted: prepared.clone() } },
		Rectangle{ bounds: bounds, color: color, kind: TextKind{ text: arc.new('λa'.clone()) } },
	] }
	insert_primitives(mut target, &values)
	assert trace.get().events == ['clear', 'insert', 'insert', 'insert', 'insert', 'insert', 'insert',
		'insert']
	assert trace.get().finishes == 0 && trace.get().primitives.len == 7
	quad := &trace.get().primitives[0]
	match quad {
		Quad {
			assert quad.order == 0 && quad.border_style == 0
			assert quad.bounds == bounds && quad.content_mask == scene_content_mask() && quad.background == background
			assert quad.border_color == Color{} && quad.corner_radii == [f32(0), 0, 0, 0]! && quad.border_widths == [
				f32(0),
				0,
				0,
				0,
			]!
		}
		else {
			assert false
		}
	}
	shadow := &trace.get().primitives[1]
	match shadow {
		Shadow {
			assert shadow.order == 0 && shadow.blur_radius == 6
			assert_bounds(shadow.bounds, -7, -5, 67, 39)
			assert shadow.corner_radii == [f32(0), 0, 0, 0]! && shadow.content_mask == scene_content_mask()
			assert shadow.color == color && shadow.shape_bounds == bounds && shadow.shape_corner_radii == [
				f32(4),
				4,
				4,
				4,
			]!
			assert !shadow.inset && shadow.pad == 0
		}
		else {
			assert false
		}
	}
	underline := &trace.get().primitives[2]
	match underline {
		Underline {
			assert underline.order == 0 && underline.pad == 0 && underline.bounds == bounds && underline.content_mask == scene_content_mask()
			assert underline.color == color && underline.thickness == 3 && !underline.wavy
		}
		else {
			assert false
		}
	}
	path := &trace.get().primitives[3]
	match path {
		PaintedPath {
			assert path.path == prepared.path && path.scale == prepared.scale
			assert path.content_mask == prepared.content_mask && path.background == prepared.background
			assert path.bins == prepared.bins
		}
		else {
			assert false
		}
	}
	for glyph in 0 .. 3 {
		sprite := &trace.get().primitives[4 + glyph]
		match sprite {
			MonochromeSprite {
				assert sprite.order == 0 && sprite.animation == 0xffffffff
				assert sprite.tile == glyph_tile(4 + glyph)
				assert_bounds(sprite.bounds, 11 + f32(glyph) * 1.8, 13, 1.8, 3)
				assert sprite.content_mask == scene_content_mask() && sprite.color == color
				assert sprite.transformation == [f32(1), 0, 0, 1, 0, 0]!
			}
			else {
				assert false
			}
		}
	}
	build_scene(mut target, &values)
	assert trace.get().finishes == 1 && trace.get().primitives.len == 7
	assert trace.get().events.last() == 'finish'
	tile := glyph_tile(8)
	assert tile.texture_id == AtlasTextureId{ index: 2, kind: .monochrome } && tile.tile_id == 8
	assert tile.padding == 0 && tile.origin == PixelPoint{} && tile.size == PixelSize{ width: 16, height: 16 }
	assert scene_content_mask() == Bounds{ size: Size{ width: 1024, height: 1024 } }
	tall := RectangleSet{ items: [
		Rectangle{ bounds: fixture_bounds(70), color: color, kind: UnderlineKind{} },
		Rectangle{ bounds: fixture_bounds(70), color: color, kind: TextKind{ text: arc.new('ab'.clone()) } },
	] }
	build_scene(mut target, &tall)
	assert trace.get().finishes == 2 && trace.get().primitives.len == 3
	tall_underline := &trace.get().primitives[0]
	match tall_underline {
		Underline {
			assert tall_underline.thickness == 4
		}
		else {
			assert false
		}
	}
	for glyph in 0 .. 2 {
		tall_sprite := &trace.get().primitives[1 + glyph]
		match tall_sprite {
			MonochromeSprite {
				assert_bounds(tall_sprite.bounds, 11 + f32(glyph) * 19.2, 13, 19.2, 32)
				assert tall_sprite.tile == glyph_tile(1 + glyph)
			}
			else {
				assert false
			}
		}
	}
	drop_owned(target)
	assert trace.get().drops == 1 && trace.strong_count() == 1
}

fn test_canvas_captures_share_the_fixture_and_release_after_view_drop() {
	trace := arc.new(PaintTrace{})
	mut target := fake_paint_services(&trace)
	rectangles := rectangle_set([Rectangle{ bounds: fixture_bounds(8) },
		Rectangle{ bounds: fixture_bounds(11) }])
	weak := rectangles.downgrade()
	view := new_ordering_view(rectangles)
	plan := view.render()
	other := view.render()
	assert plan.size_full && other.size_full && plan.rectangles.strong_count() == 3
	assert arc.ptr_eq(&plan.rectangles, &other.rectangles)
	drop_owned(view)
	assert plan.rectangles.strong_count() == 2
	plan.prepaint()
	assert trace.get().events.len == 0
	plan.paint(mut target)
	assert trace.get().quads.len == 2 && trace.get().quads[0].bounds.size.height == 8 && trace.get().quads[1].bounds.size.height == 11
	drop_owned(plan)
	assert other.rectangles.strong_count() == 1
	drop_owned(other)
	assert weak.upgrade() == none
	drop_owned(target)
	assert trace.get().drops == 1 && trace.strong_count() == 1
}

struct HarnessSceneRecord {
mut:
	clears   int
	inserts  int
	finishes int
}

struct HarnessTrace {
mut:
	events          []string
	groups          []string
	names           []string
	initialized     []bool
	scenes          []HarnessSceneRecord
	scene_drops     []int
	reports         int
	report_drops    []int
	report_prints   []string
	metric_calls    int
	black_boxes     int
	logs            []string
	harness_drops   int
	criterion_drops int
	bencher_drops   int
	context_drops   int
	viewport        Size
	update_depth    int
	views           []OrderingView
	fixture_weaks   []arc.Weak[RectangleSet]
	root_bounds     []Bounds
	notifications   int
	window_releases int
	root_releases   int
}

struct HarnessScene implements Owned, Drop {
	id int
mut:
	trace arc.Arc[HarnessTrace]
}

fn (mut host HarnessScene) drop() {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'scene.${host.id}.drop'
	trace.scene_drops << host.id
	host.trace.drop()
}

fn (mut host HarnessScene) clear() {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'scene.${host.id}.clear'
	trace.scenes[host.id].clears++
	trace.scenes[host.id].inserts = 0
}

fn (mut host HarnessScene) insert(primitive ScenePrimitive) {
	defer { drop_owned(primitive) }
	mut trace := unsafe { host.trace.get() }
	trace.events << 'scene.${host.id}.insert'
	trace.scenes[host.id].inserts++
}

fn (mut host HarnessScene) finish() {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'scene.${host.id}.finish'
	trace.scenes[host.id].finishes++
}

fn (mut host HarnessScene) batches() int { return host.trace.get().scenes[host.id].inserts }

struct HarnessMetrics implements Owned, Drop {
	id int
mut:
	trace arc.Arc[HarnessTrace]
}

fn (mut host HarnessMetrics) drop() {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'report.${host.id}.drop'
	trace.report_drops << host.id
	host.trace.drop()
}

fn (mut host HarnessMetrics) iter(mut target Bencher, mut operation OrderingIteration) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'metric.begin'
	trace.metric_calls++
	target.iter(mut operation)
	trace.events << 'metric.end'
}

fn (mut host HarnessMetrics) print(prefix &string) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'report.${host.id}.print'
	trace.report_prints << prefix.clone()
}

struct HarnessNative implements Owned, Drop {
mut:
	trace arc.Arc[HarnessTrace]
}

fn (mut host HarnessNative) drop() {
	mut trace := unsafe { host.trace.get() }
	trace.harness_drops++
	host.trace.drop()
}

fn (mut host HarnessNative) new_scene() Scene {
	mut trace := unsafe { host.trace.get() }
	id := trace.scenes.len
	trace.scenes << HarnessSceneRecord{}
	trace.events << 'scene.${id}.new'
	return unsafe { scene(HarnessScene{ id: id, trace: host.trace.clone() }) }
}

fn (mut host HarnessNative) new_report() MetricReport {
	mut trace := unsafe { host.trace.get() }
	id := trace.reports
	trace.reports++
	trace.events << 'report.${id}.new'
	return unsafe { metric_report(HarnessMetrics{ id: id, trace: host.trace.clone() }) }
}

fn (mut host HarnessNative) black_box_scene(value &SceneHandle) {
	assert value.batches() == 256
	mut trace := unsafe { host.trace.get() }
	trace.events << 'black_box'
	trace.black_boxes++
}

fn (mut host HarnessNative) stderr(line string) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'stderr'
	trace.logs << line
}

struct HarnessBencher implements Owned, Drop {
mut:
	trace arc.Arc[HarnessTrace]
}

fn (mut host HarnessBencher) drop() {
	mut trace := unsafe { host.trace.get() }
	trace.bencher_drops++
	host.trace.drop()
}

fn (mut host HarnessBencher) iter_batched_ref(mut operation FinishBatch, size BatchSize) {
	assert size == .large_input
	for _ in 0 .. 2 {
		prepared := operation.setup()
		mut trace := unsafe { host.trace.get() }
		id := trace.scenes.len - 1
		assert trace.scenes[id].clears == 1 && trace.scenes[id].inserts == 256 && trace.scenes[id].finishes == 0
		before := trace.events.len
		trace.events << 'timing.begin'
		operation.measure(&prepared)
		trace.events << 'timing.end'
		assert trace.events[before..] == ['timing.begin', 'scene.${id}.finish', 'timing.end']
		assert trace.scenes[id].finishes == 1
		drop_owned(prepared)
		assert trace.scene_drops.last() == id
	}
}

fn (mut host HarnessBencher) iter(mut operation OrderingIteration) {
	for _ in 0 .. 2 {
		mut trace := unsafe { host.trace.get() }
		trace.events << 'ordering.begin'
		operation.run()
		trace.events << 'ordering.end'
		assert trace.events[trace.events.len - 3..] == ['scene.0.finish', 'black_box', 'ordering.end']
	}
}

struct HarnessCriterion implements Owned, Drop {
	run_selected bool
mut:
	trace  arc.Arc[HarnessTrace]
	runner Bencher @[required]
}

fn (mut host HarnessCriterion) drop() {
	host.runner.drop()
	mut trace := unsafe { host.trace.get() }
	trace.criterion_drops++
	host.trace.drop()
}

fn (mut host HarnessCriterion) begin_group(name string) {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'group.begin'
	trace.groups << name
}

fn (mut host HarnessCriterion) bench_finish(name string, mut callback FinishCase) {
	defer { drop_owned(name) }
	mut trace := unsafe { host.trace.get() }
	trace.names << name.clone()
	assert !callback.initialized()
	if host.run_selected && name == 'random-256-seed-7' {
		callback.run(mut host.runner)
		callback.run(mut host.runner)
		assert callback.initialized()
	}
	trace.initialized << callback.initialized()
}

fn (mut host HarnessCriterion) bench_ordering(name string, mut callback OrderingCase) {
	defer { drop_owned(name) }
	mut trace := unsafe { host.trace.get() }
	trace.names << name.clone()
	assert !callback.initialized()
	if host.run_selected && name == 'random-256-seed-7' {
		callback.run(mut host.runner)
		callback.run(mut host.runner)
		assert callback.initialized() && callback.batches() == 256
	}
	trace.initialized << callback.initialized()
}

fn (mut host HarnessCriterion) finish_group() {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'group.end'
}

fn harness_criterion(trace &arc.Arc[HarnessTrace], run_selected bool) Criterion {
	runner := unsafe { bencher(HarnessBencher{ trace: trace.clone() }) }
	return unsafe { criterion(HarnessCriterion{ trace: trace.clone(), runner: runner, run_selected: run_selected }) }
}

fn harness_fixture_trace() arc.Arc[FixtureTrace] {
	mut floats := []f32{}
	for _ in 0 .. 256 { floats << [f32(math.log(10)), f32(math.log(20)), 3, 4, 0.75] }
	return arc.new(FixtureTrace{ float_values: floats, int_values: []int{len: 256}, seed_answers: [u64(7)] })
}

fn harness_native_services(trace &arc.Arc[HarnessTrace], fixtures &arc.Arc[FixtureTrace]) HarnessServices {
	return unsafe { harness_services(fake_fixture_services(fixtures), HarnessNative{ trace: trace.clone() }) }
}

fn test_finish_benchmark_laziness_setup_measurement_boundary_and_fresh_scenes() {
	for selected in [false, true] {
		trace := arc.new(HarnessTrace{})
		fixture_trace := harness_fixture_trace()
		services := harness_native_services(&trace, &fixture_trace)
		seeds := unsafe { seed_services(FakeSeeds{ trace: fixture_trace.clone() }) }
		mut criterion := harness_criterion(&trace, selected)
		scene_finish(mut criterion, &seeds, &services)
		assert trace.get().groups == ['Primitives/finish'] && trace.get().names.len == 21
		assert trace.get().names[0] == 'random-256-seed-7' && trace.get().names.last() == 'overlay-4096'
		assert trace.get().initialized[0] == selected
		for index in 1 .. 21 {
			assert !trace.get().initialized[index]
		}
		assert trace.get().scenes.len == if selected { 4 } else { 0 }
		assert trace.get().scene_drops.len == trace.get().scenes.len
		assert fixture_trace.get().seeds == if selected { [u64(7)] } else { []u64{} }
		assert fixture_trace.get().rng_drops == if selected { 1 } else { 0 }
		assert trace.get().reports == 0 && trace.get().logs.len == 0
		drop_owned(criterion)
		drop_owned(seeds)
		drop_owned(services)
		assert fixture_trace.get().fixture_drops == 1 && fixture_trace.get().seed_drops == 1
		assert fixture_trace.strong_count() == 1
		assert trace.get().harness_drops == 1 && trace.get().criterion_drops == 1 && trace.get().bencher_drops == 1
		assert trace.strong_count() == 1
	}
}

fn test_ordering_benchmark_cached_scene_metrics_filtering_stats_and_release_order() {
	previous := os.getenv_opt('GPUI_BENCH_SCENE_STATS')
	defer { if value := previous {
		os.setenv('GPUI_BENCH_SCENE_STATS', value, true)
	} else {
		os.unsetenv('GPUI_BENCH_SCENE_STATS')
	} }
	for run in 0 .. 4 {
		selected := run != 0
		setting := if run <= 1 {
			'1'
		} else if run == 2 {
			'01'
		} else {
			''
		}
		os.setenv('GPUI_BENCH_SCENE_STATS', setting.clone(), true)
		trace := arc.new(HarnessTrace{})
		fixture_trace := harness_fixture_trace()
		services := harness_native_services(&trace, &fixture_trace)
		seeds := unsafe { seed_services(FakeSeeds{ trace: fixture_trace.clone() }) }
		mut criterion := harness_criterion(&trace, selected)
		scene_ordering(mut criterion, &seeds, &services)
		assert trace.get().groups == ['Primitives/scene'] && trace.get().names.len == 21
		assert trace.get().reports == 21 && trace.get().report_drops.len == 21 && trace.get().report_prints.len == 21
		for prefix in trace.get().report_prints {
			assert prefix == '  '
		}
		assert trace.get().scenes.len == if selected { 1 } else { 0 }
		assert trace.get().metric_calls == if selected { 2 } else { 0 }
		assert trace.get().black_boxes == if selected { 4 } else { 0 }
		assert fixture_trace.get().rng_drops == if selected { 1 } else { 0 }
		if selected {
			assert trace.get().scenes[0].clears == 4 && trace.get().scenes[0].finishes == 4 && trace.get().scenes[0].inserts == 256
			assert trace.get().scene_drops == [0]
			assert trace.get().events.index('report.0.drop') < trace.get().events.index('scene.0.drop')
		}
		if run == 1 {
			assert trace.get().logs == ['scene stats Primitives/scene/random-256-seed-7: batches=256']
		} else {
			assert trace.get().logs.len == 0
		}
		drop_owned(criterion)
		drop_owned(seeds)
		drop_owned(services)
		assert fixture_trace.get().fixture_drops == 1 && fixture_trace.get().seed_drops == 1 && fixture_trace.strong_count() == 1
		assert trace.get().harness_drops == 1 && trace.get().criterion_drops == 1 && trace.get().bencher_drops == 1 && trace.strong_count() == 1
	}
}

// This is an actual owned native-ID allocation, not an address of a caller's
// local. The admitted release function destroys its Arc capture and allocation
// when the last BenchHandle disappears, just as a native reference-counted ID.
@[heap]
struct WindowLease implements Owned, Drop {
	kind int
mut:
	trace arc.Arc[HarnessTrace]
}

fn (mut lease WindowLease) drop() {
	mut trace := unsafe { lease.trace.get() }
	if lease.kind == 0 {
		trace.events << 'window.release'
		trace.window_releases++
	} else {
		trace.events << 'root.release'
		trace.root_releases++
	}
	lease.trace.drop()
}

fn release_window_lease(id u64) {
	mut lease := unsafe { &WindowLease(voidptr(uint(id))) }
	lease.drop()
	unsafe { free(lease) }
}

@[manualfree]
fn owned_window_handle(trace &arc.Arc[HarnessTrace], kind int) BenchHandle {
	lease := &WindowLease{ kind: kind, trace: trace.clone() }
	return unsafe { bench_handle(u64(uint(lease)), release_window_lease) }
}

fn notify_window_root(root &BenchHandle) {
	lease := unsafe { &WindowLease(voidptr(uint(root.id))) }
	assert lease.kind == 1
	mut trace := unsafe { lease.trace.get() }
	trace.events << 'notify'
	trace.notifications++
}

struct HarnessWindow implements Owned, Drop {
mut:
	trace arc.Arc[HarnessTrace]
}

fn (mut host HarnessWindow) drop() {
	mut trace := unsafe { host.trace.get() }
	assert trace.views.len == 0 && trace.update_depth == 0
	trace.context_drops++
	host.trace.drop()
}

fn (mut host HarnessWindow) add_empty_window() BenchHandle {
	mut trace := unsafe { host.trace.get() }
	trace.events << 'window.new'
	return owned_window_handle(&host.trace, 0)
}

fn (mut host HarnessWindow) begin_update(window &BenchHandle) {
	assert window.id != 0
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 0
	trace.update_depth = 1
	trace.events << 'update.begin'
}

fn (mut host HarnessWindow) end_update(window &BenchHandle) {
	assert window.id != 0
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 1
	trace.update_depth = 0
	trace.events << 'update.end'
}

fn (mut host HarnessWindow) viewport_size(window &BenchHandle) Size {
	assert window.id != 0
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 1
	trace.events << 'viewport'
	return trace.viewport
}

fn (mut host HarnessWindow) replace_root(window &BenchHandle, view OrderingView) BenchHandle {
	assert window.id != 0
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 1
	trace.events << 'root.replace'
	assert view.rectangles.get().items.len == 1
	trace.root_bounds << view.rectangles.get().items[0].bounds
	trace.fixture_weaks << view.rectangles.downgrade()
	trace.views << view
	return owned_window_handle(&host.trace, 1)
}

fn (mut host HarnessWindow) run_until_idle() {
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 0
	trace.events << 'idle'
}

fn (mut host HarnessWindow) refresh(window &BenchHandle) {
	assert window.id != 0
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 1
	trace.events << 'refresh'
}

fn (mut host HarnessWindow) bench_renderer(root BenchHandle, callback NotifyIteration) {
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 0
	trace.events << 'renderer.begin'
	retained := root.clone()
	mut context := unsafe { notify_context(root, notify_window_root) }
	for _ in 0 .. 3 { callback.run(&context) }
	context.drop()
	assert trace.root_releases == 0
	drop_owned(retained)
	assert trace.root_releases == 1
	trace.events << 'renderer.end'
}

fn (mut host HarnessWindow) rendered_scene_batches(window &BenchHandle) int {
	assert window.id != 0
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 1
	trace.events << 'window.batches'
	return 37
}

fn (mut host HarnessWindow) remove_window(window &BenchHandle) {
	assert window.id != 0
	mut trace := unsafe { host.trace.get() }
	assert trace.update_depth == 1
	trace.events << 'window.remove'
	for trace.views.len > 0 {
		view := trace.views.pop()
		drop_owned(view)
	}
}

fn test_paint_benchmark_extent_update_order_renderer_notifications_and_window_release() {
	previous := os.getenv_opt('GPUI_BENCH_SCENE_STATS')
	defer { if value := previous {
		os.setenv('GPUI_BENCH_SCENE_STATS', value, true)
	} else {
		os.unsetenv('GPUI_BENCH_SCENE_STATS')
	} }
	for index, viewport in [Size{ width: 1000, height: 800 }, Size{ width: 300, height: 200 }] {
		os.setenv('GPUI_BENCH_SCENE_STATS', if index == 0 { '1' } else { 'true' }, true)
		trace := arc.new(HarnessTrace{ viewport: viewport })
		fixture_trace := arc.new(FixtureTrace{})
		services := harness_native_services(&trace, &fixture_trace)
		mut context := unsafe { bench_context(HarnessWindow{ trace: trace.clone() }) }
		paint_rectangles(&Case{ pattern: Pattern{ kind: .grid }, count: 1 }, mut context, &services)
		assert_bounds(trace.get().root_bounds[0], 32, 32, if index == 0 { 204.8 } else { 54.4 }, if index == 0 {
			204.8
		} else {
			54.4
		})
		expected_start := ['window.new', 'update.begin', 'viewport', 'update.end', 'update.begin',
			'root.replace', 'update.end', 'idle', 'update.begin', 'refresh', 'update.end', 'idle',
			'renderer.begin', 'notify', 'notify', 'notify', 'root.release', 'renderer.end',
			'update.begin']
		assert trace.get().events[..expected_start.len] == expected_start
		expected_end := if index == 0 {
			['window.batches', 'stderr', 'update.end', 'update.begin', 'window.remove', 'update.end',
				'idle', 'window.release']
		} else {
			['update.end', 'update.begin', 'window.remove', 'update.end', 'idle', 'window.release']
		}
		assert trace.get().events[expected_start.len..] == expected_end
		assert trace.get().notifications == 3 && trace.get().window_releases == 1 && trace.get().root_releases == 1
		assert trace.get().views.len == 0 && trace.get().fixture_weaks[0].upgrade() == none
		assert trace.get().scenes.len == 0 && trace.get().reports == 0 && fixture_trace.get().seeds.len == 0
		if index == 0 {
			assert trace.get().logs == ['scene stats Primitives/paint/grid-1: batches=37']
		} else {
			assert trace.get().logs.len == 0
		}
		drop_owned(context)
		drop_owned(services)
		assert trace.get().context_drops == 1 && trace.get().harness_drops == 1 && trace.strong_count() == 1
		assert fixture_trace.get().fixture_drops == 1 && fixture_trace.strong_count() == 1
	}
}

fn test_registration_and_exact_environment_flag() {
	registration := benchmark_registration()
	assert registration.name == 'benches' && registration.config == BenchmarkConfig{ warm_up_ms: 500, measurement_ms: 1000, sample_size: 20 }
	assert registration.targets == [BenchmarkTarget.paint_rectangles, .scene_ordering, .scene_finish]
	assert registration.paint_group == 'Primitives/paint' && registration.paint_input_name == 'case' && registration.paint_fps == 120
	previous := os.getenv_opt('GPUI_BENCH_SCENE_STATS')
	defer { if value := previous {
		os.setenv('GPUI_BENCH_SCENE_STATS', value, true)
	} else {
		os.unsetenv('GPUI_BENCH_SCENE_STATS')
	} }
	os.unsetenv('GPUI_BENCH_SCENE_STATS')
	assert !scene_stats_enabled()
	for setting in ['', '0', 'true', '01', '1 ', '1'] {
		os.setenv('GPUI_BENCH_SCENE_STATS', setting.clone(), true)
		assert scene_stats_enabled() == (setting == '1')
	}
}
