module pathbuilder

import math
import sync.arc

struct TestGeometry {
	calls arc.Atomic[int]
	monotone_pieces []Quadratic
	cubic_pieces []Quadratic
	finish_missing bool
	dash_invalid bool
	dash_missing bool
	stroke_missing bool
	stroke_segments []Segment
	expected_options StrokeOptions
}

fn fixture_geometry() TestGeometry { return TestGeometry{calls: arc.new_atomic(0)} }

fn (api &TestGeometry) normalize(raw &RawPath) []Event {
	api.calls.add(1)
	mut result := []Event{cap: raw.command_count() + raw.polygon_point_count()}
	for index in 0 .. raw.command_count() {
		command := raw.command(index)
		match command.kind {
			.move_to { result << Event{kind: .begin, to: command.to} }
			.line_to { result << Event{kind: .line, to: command.to} }
			.quadratic { result << Event{kind: .quadratic, to: command.to, control_a: command.control_a} }
			.cubic { result << Event{kind: .cubic, to: command.to, control_a: command.control_a, control_b: command.control_b} }
			.close { result << Event{kind: .end, close: true} }
			.polygon {
				for offset in 0 .. command.polygon_len {
					point := raw.polygon_point(command.polygon_start + offset)
					result << Event{kind: if offset == 0 { EventKind.begin } else { EventKind.line }, to: point}
				}
				result << Event{kind: .end, close: command.closed}
			}
			.arc_to, .relative_arc_to { panic('arc normalization belongs to the native test adapter') }
		}
	}
	return result
}

fn (api &TestGeometry) monotonic(curve Quadratic) []Quadratic {
	api.calls.add(2)
	if api.monotone_pieces.len > 0 { return api.monotone_pieces.clone() }
	return [curve]
}

fn (api &TestGeometry) quadratics(curve Cubic, tolerance f32) []Quadratic {
	api.calls.add(4)
	assert tolerance == 0.25
	assert curve.from == Point{1, 1} && curve.to == Point{8, 4}
	assert curve.control_a == Point{2, 5} && curve.control_b == Point{7, -2}
	return api.cubic_pieces.clone()
}

fn (api &TestGeometry) skia_finish(segments []Segment) ?SkiaPath {
	api.calls.add(8)
	if api.finish_missing { return none }
	return SkiaPath{segments: segments}
}

fn (api &TestGeometry) new_dash(lengths []f32, offset f32) ?StrokeDash {
	api.calls.add(16)
	assert offset == 0
	if api.dash_invalid { return none }
	return StrokeDash{lengths: lengths, offset: offset}
}

fn (api &TestGeometry) dash(path &SkiaPath, dash &StrokeDash, scale f32) ?SkiaPath {
	api.calls.add(32)
	assert scale == 2 && dash.offset == 0
	assert path.segments.len > 0
	if api.dash_missing { return none }
	return SkiaPath{segments: path.segments.clone()}
}

fn (api &TestGeometry) stroke(path &SkiaPath, options StrokeOptions, scale f32) ?SkiaPath {
	api.calls.add(64)
	assert scale == 2 && options == api.expected_options
	if api.stroke_missing { return none }
	if api.stroke_segments.len > 0 { return SkiaPath{segments: api.stroke_segments.clone()} }
	return SkiaPath{segments: path.segments.clone()}
}

struct TestBins {}
fn (_ TestBins) bin(curves &[]PathCurve, even_odd bool, scale f32) PathTiles {
	assert curves.len == 2 && !even_odd && scale == 1.75
	return PathTiles{values: [u32(23), 41]}
}

fn near(left f32, right f32) bool { return math.abs(left - right) < 0.0001 }

fn test_defaults_owned_dash_copy_and_complete_svg_forwarding() {
	assert default_stroke_options() == StrokeOptions{line_width: 1, line_cap: .butt, line_join: .miter, miter_limit: 4}
	assert default_fill_options().fill_rule == .even_odd
	mut values := [f32(5), 3, 2]
	mut builder := stroke(7).dash_array(&values)
	values[0] = 99
	assert builder.style().kind == .stroke && builder.style().stroke.line_width == 7
	assert *builder.dash_values() == [f32(5), 3, 2, 5, 3, 2]
	assert builder.has_dashes()
	builder.move_to(Point{1, 2})
	builder.line_to(Point{3, 4})
	builder.curve_to(Point{5, 6}, Point{7, 8})
	builder.cubic_bezier_to(Point{9, 10}, Point{11, 12}, Point{13, 14})
	builder.arc_to(Point{15, 16}, 35, true, false, Point{17, 18})
	builder.relative_arc_to(Point{19, 20}, -25, false, true, Point{21, 22})
	mut polygon := [Point{1, 2}, Point{3, 4}]
	builder.add_polygon(&polygon, false)
	polygon[0] = Point{100, 200}
	builder.close()
	raw := builder.raw_path()
	assert raw.command_count() == 8
	assert raw.command(2).control_a == Point{7, 8} && raw.command(2).to == Point{5, 6}
	assert raw.command(3).control_b == Point{13, 14}
	assert raw.command(4).kind == .arc_to && raw.command(4).radii == Point{15, 16}
	assert raw.command(4).rotation_degrees == 35 && raw.command(4).large_arc && !raw.command(4).sweep
	assert raw.command(5).kind == .relative_arc_to && raw.command(5).sweep && !raw.command(5).large_arc
	assert raw.command(6).polygon_len == 2 && !raw.command(6).closed
	assert builder.raw_path().polygon_point(0) == Point{1, 2}
	assert raw.command(7).kind == .close
	even := fill().dash_array(&[f32(4), 1])
	assert *even.dash_values() == [f32(4), 1]
	empty := fill().dash_array(&[]f32{})
	assert empty.has_dashes() && empty.dash_values().len == 0
	point := Point{2.5, -8}
	assert point_from_native(point_to_native(point)) == point
	assert point_to_vector(point) == Vector{2.5, -8}
	assert point_to_euclid(point) == EuclidPoint{2.5, -8}
}

fn test_raw_builder_conversions_transform_order_and_fill_rule() {
	api := fixture_geometry()
	raw := raw_path([Command{kind: .move_to, to: Point{1, 2}}, Command{kind: .line_to, to: Point{4, 2}}], []Point{})
	mut builder := from_raw_builder(raw).with_style(fill_style(FillOptions{fill_rule: .non_zero}))
	builder.translate(Point{2, 3})
	builder.scale(2)
	builder.rotate(90)
	path := builder.build(&api) or { panic(err) }
	assert !path.even_odd() && path.curves().len == 2
	assert near((*path.curves())[0].p0.x, -10) && near((*path.curves())[0].p0.y, 6)
	assert near((*path.curves())[0].p1.x, -10) && near((*path.curves())[0].p1.y, 12)
	assert (*path.curves())[1].sign == -1
	mut from_svg := from_svg_builder(raw_path([Command{kind: .move_to, to: Point{0, 1}}, Command{kind: .line_to, to: Point{0, 2}}], []Point{}))
	from_svg.transform(Transform{m31: 9, m32: 4})
	from_svg.translate(Point{1, 1})
	translated := from_svg.build(&api) or { panic(err) }
	assert (*translated.curves())[0].p0 == Point{10, 6}
	assert translated.even_odd()
}

fn test_contours_close_at_move_end_and_consuming_finish() {
	api := fixture_geometry()
	events := [Event{kind: .begin, to: Point{1, 1}}, Event{kind: .line, to: Point{4, 1}},
		Event{kind: .begin, to: Point{8, 2}}, Event{kind: .line, to: Point{8, 5}}, Event{kind: .end, close: false}]
	curves := fill_outline(&events, &api) or { panic(err) }
	assert curves.len == 4
	assert curves[0].p0 == Point{1, 1} && curves[0].p1 == Point{4, 1}
	assert curves[1].p0 == Point{4, 1} && curves[1].p1 == Point{1, 1}
	assert curves[2].p0 == Point{8, 2} && curves[2].p1 == Point{8, 5}
	assert curves[3].sign == -1
	mut output := new_outline()
	output.move_to(Point{2, 3})
	output.line_to(Point{2, 3})
	output.curve_to(Point{2, 3}, Point{2, 3}, &api)
	assert (output.into_curves() or { panic(err) }).len == 0
}

fn test_nonfinite_points_poison_outline_and_do_not_recover() {
	api := fixture_geometry()
	mut output := new_outline()
	output.line_to(Point{1, 2})
	output.curve_to(Point{2, 3}, Point{f32(math.nan()), 4}, &api)
	output.move_to(Point{5, 6})
	output.line_to(Point{7, 8})
	if _ := output.into_curves() { assert false } else { assert err.msg() == 'path has a non-finite point' }
	mut cubic := new_outline()
	cubic.cubic_to(Point{2, 3}, Point{1, 2}, Point{0, f32(math.inf(1))}, &api)
	if _ := cubic.into_curves() { assert false } else { assert err.msg() == 'path has a non-finite point' }
	assert api.calls.load() == 0
}

fn test_quadratic_coefficients_extrema_clamping_and_horizontal_pieces() {
	api := TestGeometry{calls: arc.new_atomic(0), monotone_pieces: [
		Quadratic{from: Point{8, 6}, control: Point{-3, 12}, to: Point{2, 1}},
		Quadratic{from: Point{5, 2}, control: Point{10, -7}, to: Point{1, 2}},
		Quadratic{from: Point{4, 4}, control: Point{9, 9}, to: Point{4, 4}}]}
	mut curves := []PathCurve{}
	push_monotone(mut curves, Point{}, Point{1, 1}, Point{2, 2}, &api)
	assert curves.len == 2
	assert curves[0].p0 == Point{2, 1} && curves[0].p1 == Point{8, 6}
	assert curves[0].a == Point{6, -5} && curves[0].b == Point{0, 10} && curves[0].sign == -1
	assert curves[1].p0 == Point{5, 2} && curves[1].p1 == Point{1, 2}
	assert curves[1].a == Point{-4, 0} && curves[1].b == Point{} && curves[1].sign == 1
	line := curve_line(Point{9, 5}, Point{2, 1})
	assert line.a == Point{} && line.b == Point{7, 4} && line.sign == -1 && line.pad == 0
	assert curve_new(Point{1, 2}, Point{3, 5}, Point{8, 9}, 1).a == Point{3, 1}
}

fn test_cubic_native_tolerance_and_local_quadratic_pipeline() {
	api := TestGeometry{calls: arc.new_atomic(0), cubic_pieces: [
		Quadratic{from: Point{1, 1}, control: Point{2, 2}, to: Point{4, 3}},
		Quadratic{from: Point{4, 3}, control: Point{6, 4}, to: Point{8, 4}}]}
	mut output := new_outline()
	output.move_to(Point{1, 1})
	output.cubic_to(Point{8, 4}, Point{2, 5}, Point{7, -2}, &api)
	curves := output.into_curves() or { panic(err) }
	assert curves.len == 3 && curves[0].p0 == Point{1, 1} && curves[1].p1 == Point{8, 4}
	assert curves[2].sign == -1
	assert api.calls.load() == 8
}

fn test_skia_segment_mapping_dash_fallback_and_empty_strokes() {
	base := [Event{kind: .begin, to: Point{1, 1}}, Event{kind: .line, to: Point{3, 2}},
		Event{kind: .quadratic, to: Point{4, 3}, control_a: Point{3, 3}},
		Event{kind: .cubic, to: Point{7, 6}, control_a: Point{4, 4}, control_b: Point{5, 5}},
		Event{kind: .end, close: false}, Event{kind: .end, close: true}]
	api := fixture_geometry()
	sk := skia_path(&base, &api) or { panic('missing skia path') }
	assert sk.segments.len == 5
	assert sk.segments[2].kind == .quadratic && sk.segments[2].control_a == Point{3, 3}
	assert sk.segments[3].kind == .cubic && sk.segments[3].control_b == Point{5, 5}
	assert sk.segments[4].kind == .close
	line_events := [Event{kind: .begin, to: Point{1, 1}}, Event{kind: .line, to: Point{3, 2}}]
	for kind in [0, 1, 2] {
		options := StrokeOptions{line_width: 9, line_cap: .round, line_join: .miter_clip, miter_limit: 7}
		backend := TestGeometry{calls: arc.new_atomic(0), dash_invalid: kind == 0, dash_missing: kind == 1, expected_options: options}
		curves := stroke_outline(&line_events, options, true, &[f32(4), 2], &backend) or { panic(err) }
		assert curves.len == 2
		assert backend.calls.load() == if kind == 0 { 88 } else { 120 }
	}
	missing := TestGeometry{calls: arc.new_atomic(0), finish_missing: true}
	assert (stroke_outline(&line_events, StrokeOptions{}, true, &[]f32{}, &missing) or { panic(err) }).len == 0
	assert missing.calls.load() == 8
	no_stroke := TestGeometry{calls: arc.new_atomic(0), stroke_missing: true}
	assert (stroke_outline(&line_events, StrokeOptions{}, false, &[]f32{}, &no_stroke) or { panic(err) }).len == 0
	assert no_stroke.calls.load() == 72
	mut builder := stroke(1).dash_array(&[f32(1), 2])
	builder.move_to(Point{1, 1}); builder.line_to(Point{2, 2})
	stroke_path := builder.build(&api) or { panic(err) }
	assert !stroke_path.even_odd()
	mut fill_builder := fill().dash_array(&[f32(1), 2])
	fill_builder.move_to(Point{1, 1}); fill_builder.line_to(Point{2, 2})
	before := api.calls.load()
	filled := fill_builder.build(&api) or { panic(err) }
	assert filled.even_odd() && api.calls.load() == before + 1
}

fn test_shared_curve_owner_borrowed_binning_and_final_weak_expiration() {
	mut path := path_from_curves([curve_line(Point{1, 1}, Point{2, 3}), curve_line(Point{2, 3}, Point{1, 1})], .non_zero)
	mut retained := path.clone()
	mut weak := path.downgrade()
	assert path.strong_count() == 2
	tiles := path.bin(1.75, &TestBins{})
	assert tiles.values == [u32(23), 41]
	path.drop()
	assert retained.curves().len == 2 && retained.strong_count() == 1
	retained.drop()
	assert weak.upgrade() == none
	weak.drop()
}
