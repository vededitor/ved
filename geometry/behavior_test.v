// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership
module geometry

import math

struct OwningCoordinate {
	label string
}

fn (c &OwningCoordinate) clone() OwningCoordinate { return OwningCoordinate{c.label.clone()} }

fn test_generic_owned_coordinates_and_callbacks() {
	eprintln('geometry: test_generic_owned_coordinates_and_callbacks')
	p := point('left'.to_owned(), 'right'.to_owned())
	copy := p.clone()
	mapped := p.map[int](fn (text string) int { return text.len })
	assert p.x == 'left' && copy.y == 'right'
	assert mapped.x == 4 && mapped.y == 5
	axis := p.along(.horizontal)
	assert axis == 'left' && p.x == 'left'
	changed := p.apply_along(.vertical, fn (text string) string { return text + '!' })
	assert changed.y == 'right!' && p.y == 'right'
	owned := point(OwningCoordinate{'x'.to_owned()}, OwningCoordinate{'yy'.to_owned()})
	owned_copy := owned.clone()
	lengths := owned.map[int](fn (c OwningCoordinate) int { return c.label.len })
	assert owned.x.label == 'x' && owned_copy.y.label == 'yy'
	assert lengths == point(1, 2)
	owned_edges := edges_all('edge'.to_owned())
	borrowed_lengths := owned_edges.map[int](fn (text &string) int { return text.len })
	assert borrowed_lengths == Edges[int]{4, 4, 4, 4}
	assert owned_edges.top == 'edge'
	assert owned_edges.any(fn (text &string) bool { return text.len == 4 })
}

fn test_generic_points_sizes_and_bounds() {
	eprintln('geometry: test_generic_points_sizes_and_bounds')
	a := point(3, 7)
	b := point(5, 2)
	assert a.max(&b) == point(5, 7)
	assert a.min(&b) == point(3, 2)
	assert point(-5, 30).clamp(point(0, 5), point(15, 25)) == point(0, 25)
	assert a.relative_to(&b) == point(-2, 5)
	assert a.mul(2).div(2) == a
	mut am := a
	am.mul_assign(3)
	assert am == point(9, 21)
	assert a + b == point(8, 9)
	assert a - b == point(-2, 5)
	assert a.neg() == point(-3, -7)
	s := size(9, 6)
	assert s.center() == point(4, 3)
	assert s.along(.vertical) == 6
	assert s.apply_along(.horizontal, fn (x int) int { return x + 2 }) == size(11, 6)
	assert s.map[f32](fn (x int) f32 { return f32(x) }) == size(f32(9), f32(6))
	assert s.min(size(5, 8)) == size(5, 6)
	assert s.max(size(5, 8)) == size(9, 8)
	assert s.mul(2) == size(18, 12)
	mut sm := s
	sm.mul_assign(2)
	assert sm.div(2) == s
	assert point_from_size(size_from_point(a)) == a
	box := bounds(point(5, 5), size(10, 20))
	assert box.center() == point(10, 15)
	assert box.half_perimeter() == 30
	assert box.top_right() == point(15, 5)
	assert box.bottom_right() == point(15, 25)
	assert box.bottom_left() == point(5, 25)
	assert box.contains(point(5, 5))
	assert !box.contains(point(15, 5))
	assert !box.contains(point(5, 25))
	assert !box.is_contained_within(&box)
	assert box.is_contained_within(box.dilate(1))
	assert box.localize(point(7, 8))? == point(2, 3)
	assert box.localize(point(15, 5)) == none
	assert box.dilate(2) == bounds(point(3, 3), size(14, 24))
	assert box.inset(2) == bounds(point(7, 7), size(6, 16))
	assert box.extend(Edges[int]{1, 2, 3, 4}) == bounds(point(1, 4), size(16, 24))
	assert box.space_within(bounds(point(0, 0), size(30, 40))) == Edges[int]{5, 15, 15, 5}
	other := bounds(point(10, 15), size(15, 20))
	assert box.intersect(&other) == bounds(point(10, 15), size(5, 10))
	assert box.union(&other) == bounds(point(5, 5), size(20, 30))
	assert box.intersects(&other)
	assert !box.intersects(bounds(point(15, 5), size(4, 4)))
	assert box.intersect(bounds(point(100, 100), size(4, 4))).is_empty()
	empty := bounds(point(0, 0), size(0, 10))
	assert box.join(&empty) == box && empty.join(&box) == box
	assert box.add(point(2, 3)).sub(point(2, 3)) == box
	assert box.mul(2).div(2) == box
	mut bm := box
	bm.mul_assign(2)
	assert bm == box.mul(2)
	assert box.map[f32](fn (n int) f32 { return f32(n) }).size == size(f32(10), f32(20))
	assert box.map_origin(fn (n int) int { return n + 1 }).origin == point(6, 6)
	assert box.map_size(fn (n int) int { return n + 1 }).size == size(11, 21)
	assert size(0, 1).is_zero() && !point(0, 1).is_zero()
	for anchor in [Anchor.top_left, .top_right, .bottom_left, .bottom_right, .top_center,
		.bottom_center, .left_center, .right_center] {
		assert bounds_from_anchor_and_size(anchor, box.corner(anchor), box.size) == box
		assert anchor.opposite().opposite() == anchor
		assert anchor.other_side_along(.horizontal).other_side_along(.horizontal) == anchor
		assert anchor.other_side_along(.vertical).other_side_along(.vertical) == anchor
	}
	assert bounds_centered_at(point(10, 15), size(10, 20)) == box
	assert bounds_from_corners(point(5, 5), point(15, 25)) == box
}

fn test_unit_geometry_and_edges_corners() {
	eprintln('geometry: test_unit_geometry_and_edges_corners')
	p := point(px(3), px(4))
	assert p.magnitude() == 5
	assert p.scale(2) == point(ScaledPixels{6}, ScaledPixels{8})
	assert p.mul(f32(2)).div(f32(2)) == p
	assert p.min(point(px(4), px(3))) == point(px(3), px(3))
	s := size(px(10.5), px(-2.5))
	assert s.to_device_pixels(1) == size(DevicePixels{11}, DevicePixels{-3})
	assert size(DevicePixels{20}, DevicePixels{30}).to_pixels(2) == size(px(10), px(15))
	box := bounds(point(px(1.5), px(-1.5)), size(px(10.5), px(2.5)))
	assert box.to_device_pixels(1) == bounds(point(DevicePixels{2}, DevicePixels{-2}), size(DevicePixels{11}, DevicePixels{3}))
	assert box.scale(2).origin.x.value == 3
	assert box.to_device_pixels(2).to_pixels(2) == box
	assert size_to_absolute(s).width == absolute_pixels(px(10.5))
	assert size_to_definite(s).height == definite_pixels(px(-2.5))
	assert size_full().width == length_definite(relative(1))
	assert size_auto().height.is_auto
	e := Edges[int]{1, 2, 3, 4}
	assert e.along(.horizontal) == 6 && e.along(.vertical) == 4
	assert e.apply_along(.horizontal, fn (n int) int { return n * 2 }) == Edges[int]{1, 4, 3, 8}
	assert e + e == Edges[int]{2, 4, 6, 8}
	assert e * e == Edges[int]{1, 4, 9, 16}
	mut em := e
	em.mul_assign(3)
	assert em == Edges[int]{3, 6, 9, 12}
	assert edges_from_f32(2).max() == px(2)
	assert edges_from_pixels(px(2)).scale(3).left == ScaledPixels{6}
	c := Corners[int]{10, 20, 40, 30}
	assert c.corner(.top_center) == 15 && c.corner(.bottom_center) == 35
	assert c.corner(.left_center) == 20 && c.corner(.right_center) == 30
	assert c.map[int](fn (n &int) int { return *n + 1 }) == Corners[int]{11, 21, 41, 31}
	assert c * corners_all(2) == Corners[int]{20, 40, 80, 60}
	mut cm := c
	cm.mul_assign(2)
	assert cm == Corners[int]{20, 40, 80, 60}
	assert corners_from_f32(8).clamp_radii_for_quad_size(size(px(10), px(20))).top_left == px(5)
	assert corners_from_pixels(px(8)).max() == px(8)
	assert corners_from_pixels(px(8)).scale(2).top_left == ScaledPixels{16}
	assert corners_all(absolute_rems(rems(2))).to_pixels(px(16)).top_left == px(32)
	assert corners_all(px(0)).is_zero()
	assert edges_absolute_to_pixels(edges_all(absolute_rems(rems(2))), px(16)).top == px(32)
	definite := Edges[DefiniteLength]{definite_pixels(px(10)), relative(0.5), definite_rems(rems(2)), relative(0.25)}
	parent := size(absolute_pixels(px(200)), absolute_pixels(px(100)))
	assert edges_definite_to_pixels(definite, parent, px(16)) == Edges[Pixels]{px(10), px(100), px(32), px(50)}
}

fn test_float_order_casts_parsing_and_lengths() {
	eprintln('geometry: test_float_order_casts_parsing_and_lengths')
	positive_zero := px(0)
	negative_zero := px(math.f32_from_bits(0x80000000))
	assert negative_zero.cmp(&positive_zero) == 0
	assert negative_zero.hash_bits() == positive_zero.hash_bits()
	assert math.f32_bits(negative_zero.max(positive_zero).value) == 0
	assert math.f32_bits(positive_zero.max(negative_zero).value) == 0x80000000
	assert math.f32_bits(negative_zero.min(positive_zero).value) == 0x80000000
	assert math.f32_bits(point(negative_zero, negative_zero).max(point(positive_zero, positive_zero)).x.value) == 0
	assert math.f32_bits(size(negative_zero, negative_zero).max(size(positive_zero, positive_zero)).width.value) == 0x80000000
	sp := ScaledPixels{0}
	sn := ScaledPixels{math.f32_from_bits(0x80000000)}
	assert sn.cmp(&sp) == -1 && sp.cmp(&sn) == 1
	assert sn == sp
	assert negative_zero.signum() == -1 && positive_zero.signum() == 1
	nan_value := px(math.f32_from_bits(0x7fc12345))
	assert nan_value.hash_bits() == 0x7fc12345
	assert nan_value.cmp(&positive_zero) == 1
	assert nan_value.to_i32() == 0 && nan_value.to_u32() == 0 && nan_value.to_usize() == 0
	assert px(f32(math.inf(1))).to_i32() == 2147483647
	assert px(f32(math.inf(-1))).to_i32() == i32(-2147483648)
	assert px(12.9).to_i32() == 12 && px(-12.9).to_i32() == -12
	assert px(f32(math.inf(1))).to_u32() == u32(0xffffffff)
	assert px(-2).to_u32() == 0
	assert DevicePixels{-1}.to_u64() == ~u64(0)
	assert DevicePixels{-1}.to_usize() == ~uint(0)
	assert device_pixels_from_u64(0x100000002).value == 2
	assert DevicePixels{10}.to_bytes(4) == 40
	assert DevicePixels{-1}.to_bytes(1) == u32(0xffffffff)
	assert DevicePixels{-1}.to_bytes(0) == 0
	assert DevicePixels{2147483646} + DevicePixels{1} == DevicePixels{2147483647}
	assert DevicePixels{-2147483647} - DevicePixels{1} == DevicePixels{i32(-2147483648)}
	assert DevicePixels{-7}.div_scalar(i32(2)) == DevicePixels{-3}
	mut divided := px(8)
	divided.div_assign_scalar(2)
	divided.div_assign(px(2))
	assert divided == px(2)
	assert device_pixels_from_scaled(ScaledPixels{-2.5}) == DevicePixels{-2}
	assert px(2.5).round() == px(3) && px(-2.5).round() == px(-3)
	assert px(2.5).floor() == px(2) && px(2.5).ceil() == px(3)
	assert px(-2).abs() == px(2) && px(2).pow(3) == px(8)
	assert px(7).rem(px(2)) == px(1)
	assert px(8).ratio(px(2)) == 4
	assert pixels_sum([px(1), px(2)]) == px(3)
	values := [px(1), px(2)]
	assert pixels_sum_ref(&values) == px(3)
	input_1 := '1.25px'
	assert parse_pixels(&input_1)! == px(1.25)
	input_2 := '-.5rem'
	assert parse_rems(&input_2)! == rems(-0.5)
	for invalid in [' 1px', '1 px', '1px ', '1_0px', '0x1px', 'px', '1e+px'] {
		if _ := parse_pixels(&invalid) {
			assert false, invalid
		}
	}
	input_3 := '2rem'
	assert parse_absolute_length(&input_3)!.to_pixels(px(16)) == px(32)
	input_4 := '12.5%'
	assert parse_definite_length(&input_4)! == relative(0.125)
	assert relative(0.125).str() == '12%'
	input_5 := 'auto'
	assert parse_length(&input_5)!.is_auto
	assert !auto().is_zero() && length_default().is_zero()
	input_6 := '"2rem"'
	assert absolute_deserialize(&input_6)! == absolute_rems(rems(2))
	assert absolute_rems(rems(2)).serialize() == '"2rem"'
	input_7 := '"50%"'
	assert definite_deserialize(&input_7)! == relative(0.5)
	input_8 := '"auto"'
	assert length_deserialize(&input_8)! == auto()
	input_9 := '23'
	if _ := length_deserialize(&input_9) {
		assert false
	}
	midpoint := '1.0000000596046448px'
	assert math.f32_bits(parse_pixels(&midpoint)!.value) == 0x3f800001
	negative_nan := '-NaNpx'
	assert math.f32_bits(parse_pixels(&negative_nan)!.value) >> 31 == 1
	assert radians_from_percentage(percentage(0.5)).value == f32(math.pi)
}

struct TestDisplays {
	selected ?DisplaySnapshot
	primary  ?DisplaySnapshot
}

fn (d &TestDisplays) find_display(id u64) ?DisplaySnapshot {
	return if id == 7 { d.selected } else { none }
}

fn (d &TestDisplays) primary_display() ?DisplaySnapshot { return d.primary }

struct TestWindow {}

fn (w &TestWindow) rem_size() Pixels { return px(20) }

struct TestGridFactory {}

fn (g &TestGridFactory) from_line_index(index i16) !TaffyGridPlacement {
	return TaffyGridPlacement{ kind: .line, line: index }
}

fn (g &TestGridFactory) from_span(span u16) !TaffyGridPlacement {
	return TaffyGridPlacement{ kind: .span, span: span }
}

fn test_external_geometry_contracts() {
	eprintln('geometry: test_external_geometry_contracts')
	visible := bounds(point(px(10), px(20)), size(px(100), px(80)))
	full := bounds(point(px(0), px(0)), size(px(120), px(100)))
	app := TestDisplays{ primary: DisplaySnapshot{ bounds: full, visible_bounds: visible } }
	assert bounds_centered(none, size(px(200), px(20)), &app) == bounds(point(px(10), px(50)), size(px(100), px(20)))
	assert bounds_maximized(u64(999), &app) == full
	missing := TestDisplays{}
	assert bounds_centered(none, size(px(5), px(6)), &missing) == bounds(point(px(0), px(0)), size(px(5), px(6)))
	assert bounds_maximized(none, &missing).size == size(px(1024), px(768))
	window := TestWindow{}
	assert rems_from_pixels(px(40), &window) == rems(2)
	factory := TestGridFactory{}
	assert grid_line(-3).to_taffy(&factory)!.line == -3
	assert grid_span(4).to_taffy(&factory)!.span == 4
	assert grid_auto().to_taffy(&factory)!.kind == .auto
	unbound := MissingGridPlacementFactory{}
	if _ := grid_line(1).to_taffy(&unbound) {
		assert false
	}
}

struct TestSchemaProvider {}

fn (provider &TestSchemaProvider) schema_for(_ &string) !string { return pixels_json_schema() }

struct TestHash {
mut:
	values []u32
}

fn (mut hash TestHash) write_u32(value u32) { hash.values << value }

fn hash_pixels(value &Pixels, mut sink HashSink) { value.hash(mut sink) }

fn test_derived_refinements_and_wire_shapes() {
	eprintln('geometry: test_derived_refinements_and_wire_shapes')
	mut p := point('a'.to_owned(), 'b'.to_owned())
	refine := PointRefinement[string]{ x: 'changed'.to_owned() }
	p.refine(&refine)
	assert p.x == 'changed' && refine.x? == 'changed'
	assert p.is_superset_of(&refine)
	rest := p.subtract(&refine)
	assert rest.x == none && rest.y? == 'b'
	assert !rest.is_empty() && rest.is_some()
	copied := rest.clone()
	assert copied.y? == 'b' && rest.y? == 'b'
	finished := p.refined(PointRefinement[string]{ y: 'done'.to_owned() })
	assert finished.x == 'changed' && finished.y == 'done'
	mut partial := PointRefinement[string]{ x: 'left'.to_owned() }
	extra := PointRefinement[string]{ y: 'right'.to_owned() }
	partial.refine(&extra)
	assert partial.is_superset_of(&extra)
	assert partial.subtract(&extra).y == none
	both := partial.refined(PointRefinement[string]{ x: 'override'.to_owned() })
	assert point_from_refinement(both) == point('override', 'right')
	mut sz := size(10, 20)
	sz.refine(&SizeRefinement[int]{ width: 11 })
	assert sz == size(11, 20)
	assert sz.refined(SizeRefinement[int]{ height: 21 }) == size(11, 21)
	mut box := bounds(point(1, 2), size(3, 4))
	box.refine(&BoundsRefinement[int]{ origin: point(4, 5) })
	assert box.origin == point(4, 5)
	assert box.refined(BoundsRefinement[int]{ size: size(6, 7) }).size == size(6, 7)
	mut edges := Edges[int]{1, 2, 3, 4}
	edges.refine(&EdgesRefinement[int]{ right: 7 })
	assert edges.refined(EdgesRefinement[int]{ left: 8 }) == Edges[int]{1, 7, 3, 8}
	mut corners := corners_all(2)
	corners.refine(&CornersRefinement[int]{ top_left: 5 })
	assert corners.refined(CornersRefinement[int]{ bottom_right: 6 }) == Corners[int]{5, 2, 6, 2}
	// JSON derives retain transparent scalar units rather than {value: ...}.
	numeric := point(px(1.5), px(2))
	wire := numeric.serialize()
	assert wire == '{"x":1.5,"y":2}' || wire == '{"x":1.5,"y":2.0}'
	assert point_deserialize[Pixels](&wire)! == numeric
	missing := '{"x":1}'
	if _ := point_deserialize[Pixels](&missing) {
		assert false
	}
	escaped := '"2\\u0072em"'
	assert absolute_deserialize(&escaped)! == absolute_rems(rems(2))
	axis_wire := Axis.vertical.serialize()
	assert axis_deserialize(&axis_wire)! == .vertical
	grid := GridLocation{ row: GridRange{grid_line(-1), grid_span(2)}, column: GridRange{grid_auto(), grid_line(3)} }
	for encoded in [' "Auto" ', '"\\u0041uto"'] {
		assert grid_placement_deserialize(&encoded)! == grid_auto()
	}
	grid_wire := grid.serialize()
	assert grid_location_deserialize(&grid_wire)! == grid
	mut hash := TestHash{}
	numeric.hash(mut hash, hash_pixels)
	assert hash.values == [numeric.x.hash_bits(), numeric.y.hash_bits()]
	provider := TestSchemaProvider{}
	schema := point_json_schema[Pixels](&provider)!
	assert schema.contains('"required":["x","y"]')
}

fn test_f32_parser_restores_rounding_mode() {
	previous := C.fegetround()
	assert C.fesetround(C.FE_DOWNWARD) == 0
	defer { C.fesetround(previous) }
	decimal := '1.0000000596046448px'
	assert math.f32_bits(parse_pixels(&decimal)!.value) == 0x3f800001
	assert C.fegetround() == C.FE_DOWNWARD
}

struct AssignedCoordinate {
	label string
mut:
	value       int
	assignments int
}

fn (v &AssignedCoordinate) clone() AssignedCoordinate {
	return AssignedCoordinate{v.label.clone(), v.value, v.assignments}
}

fn (mut v AssignedCoordinate) add_assign(rhs AssignedCoordinate) {
	v.value += rhs.value
	v.assignments++
}

fn (mut v AssignedCoordinate) sub_assign(rhs AssignedCoordinate) {
	v.value -= rhs.value
	v.assignments++
}

fn test_point_generated_assignment_operations() {
	mut numbers := point(px(1), px(2))
	numbers.add_assign(point(px(3), px(4)))
	numbers.sub_assign(point(px(1), px(1)))
	assert numbers == point(px(3), px(5))
	mut custom := point(AssignedCoordinate{'x'.to_owned(), 2, 0}, AssignedCoordinate{'y'.to_owned(), 5, 0})
	custom.add_assign(point(AssignedCoordinate{'a'.to_owned(), 3, 0}, AssignedCoordinate{'b'.to_owned(), 7, 0}))
	custom.sub_assign(point(AssignedCoordinate{'a'.to_owned(), 1, 0}, AssignedCoordinate{'b'.to_owned(), 2, 0}))
	assert custom.x.value == 4 && custom.y.value == 10
	assert custom.x.assignments == 2 && custom.y.assignments == 2
	assert custom.x.label == 'x' && custom.y.label == 'y'
}
