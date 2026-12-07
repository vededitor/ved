module pathbuilder

import math

pub struct Outline implements Owned {
mut:
	curves []PathCurve
	start Point
	current Point
	non_finite bool
}

pub fn new_outline() Outline {
	mut output := Outline{}
	// Only this owner mutates the buffer; no slice value aliases its allocation.
	unsafe { output.curves.flags.set(.noslices) }
	return output
}

fn (mut output Outline) accepts(points [3]Point, count int) bool {
	for index in 0 .. count {
		point := points[index]
		if !math.is_finite(f64(point.x)) || !math.is_finite(f64(point.y)) { output.non_finite = true }
	}
	return !output.non_finite
}

pub fn (mut output Outline) move_to(to Point) {
	if !output.accepts([to, Point{}, Point{}]!, 1) { return }
	output.close()
	output.start = to
	output.current = to
}

pub fn (mut output Outline) line_to(to Point) {
	if output.accepts([to, Point{}, Point{}]!, 1) && to != output.current {
		output.curves << curve_line(output.current, to)
		output.current = to
	}
}

pub fn (mut output Outline) curve_to(to Point, control Point, api &GeometryApi) {
	if !output.accepts([to, control, Point{}]!, 2) || (to == output.current && control == output.current) { return }
	push_monotone(mut output.curves, output.current, control, to, api)
	output.current = to
}

pub fn (mut output Outline) cubic_to(to Point, control_a Point, control_b Point, api &GeometryApi) {
	if !output.accepts([to, control_a, control_b]!, 3) { return }
	curve := Cubic{from: output.current, control_a: control_a, control_b: control_b, to: to}
	quadratics := api.quadratics(curve, 0.25)
	for quadratic in quadratics { output.curve_to(quadratic.to, quadratic.control, api) }
}

pub fn (mut output Outline) close() { output.line_to(output.start) }

pub fn (output Outline) into_curves() ![]PathCurve {
	mut owned := output
	if owned.non_finite { return error('path has a non-finite point') }
	owned.close()
	return owned.curves
}

pub fn curve_new(p0 Point, control Point, p1 Point, sign f32) PathCurve {
	return PathCurve{p0: p0, p1: p1,
		a: Point{p0.x - 2 * control.x + p1.x, p0.y - 2 * control.y + p1.y},
		b: Point{2 * (control.x - p0.x), 2 * (control.y - p0.y)}, sign: sign, pad: 0}
}

pub fn downward(from Point, to Point) (Point, Point, f32) {
	if from.y > to.y { return to, from, f32(-1) }
	return from, to, f32(1)
}

pub fn curve_line(from Point, to Point) PathCurve {
	p0, p1, sign := downward(from, to)
	return PathCurve{p0: p0, p1: p1, a: Point{}, b: Point{p1.x - p0.x, p1.y - p0.y}, sign: sign, pad: 0}
}

pub fn push_monotone(mut curves []PathCurve, from Point, control Point, to Point, api &GeometryApi) {
	pieces := api.monotonic(Quadratic{from: from, control: control, to: to})
	for piece in pieces {
		if piece.from == piece.to { continue }
		p0, p1, sign := downward(piece.from, piece.to)
		clamped := Point{
			x: f32(math.clamp(piece.control.x, math.min(p0.x, p1.x), math.max(p0.x, p1.x)))
			y: f32(math.clamp(piece.control.y, p0.y, p1.y))
		}
		curves << curve_new(p0, clamped, p1, sign)
	}
}
