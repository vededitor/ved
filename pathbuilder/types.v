module pathbuilder

import sync.arc

pub struct Point {
pub:
	x f32
	y f32
}

pub struct NativePoint {
pub:
	x f32
	y f32
}

pub struct Vector {
pub:
	x f32
	y f32
}

pub struct EuclidPoint {
pub:
	x f32
	y f32
}

pub fn point_from_native(value NativePoint) Point { return Point{value.x, value.y} }
pub fn point_to_native(value Point) NativePoint { return NativePoint{value.x, value.y} }
pub fn point_to_vector(value Point) Vector { return Vector{value.x, value.y} }
pub fn point_to_euclid(value Point) EuclidPoint { return EuclidPoint{value.x, value.y} }

pub enum FillRule { even_odd non_zero }
pub enum LineCap { butt square round }
pub enum LineJoin { miter miter_clip round bevel }
pub enum StyleKind { fill stroke }

pub struct StrokeOptions {
pub:
	line_width f32 = 1
	line_cap LineCap = .butt
	line_join LineJoin = .miter
	miter_limit f32 = 4
}

pub fn default_stroke_options() StrokeOptions { return StrokeOptions{} }

pub struct FillOptions {
pub:
	fill_rule FillRule = .even_odd
}

pub fn default_fill_options() FillOptions { return FillOptions{} }

pub struct PathStyle implements Owned {
pub:
	kind StyleKind
	stroke StrokeOptions
	fill FillOptions
}

pub fn stroke_style(options StrokeOptions) PathStyle {
	return PathStyle{kind: .stroke, stroke: options}
}

pub fn fill_style(options FillOptions) PathStyle {
	return PathStyle{kind: .fill, fill: options}
}

pub enum CommandKind { move_to line_to quadratic cubic arc_to relative_arc_to polygon close }

pub struct Command {
pub:
	kind CommandKind
	to Point
	control_a Point
	control_b Point
	radii Point
	rotation_degrees f32
	large_arc bool
	sweep bool
	polygon_start int
	polygon_len int
	closed bool
}

pub struct RawPath implements Owned, Drop {
mut:
	commands_ []Command
	polygon_points_ []Point
}

pub fn raw_path(commands []Command, polygon_points []Point) RawPath {
	mut raw := RawPath{commands_: commands, polygon_points_: polygon_points}
	// These private owning buffers expose scalar copies only, never array slices.
	// Resizing therefore cannot invalidate an alias to a previous allocation.
	unsafe { raw.commands_.flags.set(.noslices); raw.polygon_points_.flags.set(.noslices) }
	return raw
}

pub fn (raw &RawPath) command_count() int { return raw.commands_.len }
pub fn (raw &RawPath) command(index int) Command { return raw.commands_[index] }
pub fn (raw &RawPath) polygon_point_count() int { return raw.polygon_points_.len }
pub fn (raw &RawPath) polygon_point(index int) Point { return raw.polygon_points_[index] }
fn (mut raw RawPath) drop() {
	unsafe { raw.commands_.free(); raw.polygon_points_.free() }
}

pub enum EventKind { begin line quadratic cubic end }

pub struct Event {
pub mut:
	kind EventKind
	to Point
	control_a Point
	control_b Point
	close bool
}

pub enum SegmentKind { move_to line_to quadratic cubic close }

pub struct Segment {
pub:
	kind SegmentKind
	to Point
	control_a Point
	control_b Point
}

pub struct SkiaPath implements Owned {
pub:
	segments []Segment
}

pub struct StrokeDash implements Owned {
pub:
	lengths []f32
	offset f32
}

pub struct Quadratic {
pub:
	from Point
	control Point
	to Point
}

pub struct Cubic {
pub:
	from Point
	control_a Point
	control_b Point
	to Point
}

// The missing lyon/tiny-skia operations are borrowed, synchronous services.
// Every returned collection is a new owner. Implementations must not retain
// references into RawPath, SkiaPath, dash arrays, or other borrowed arguments.
pub interface GeometryApi {
	normalize(raw &RawPath) []Event
	monotonic(curve Quadratic) []Quadratic
	quadratics(curve Cubic, tolerance f32) []Quadratic
	skia_finish(segments []Segment) ?SkiaPath
	new_dash(lengths []f32, offset f32) ?StrokeDash
	dash(path &SkiaPath, dash &StrokeDash, scale f32) ?SkiaPath
	stroke(path &SkiaPath, options StrokeOptions, scale f32) ?SkiaPath
}

// Typed placeholders fail at the missing native operation instead of claiming
// that a different tessellation or arc approximation is the upstream result.
pub struct MissingGeometry {}
pub fn (_ MissingGeometry) normalize(_ &RawPath) []Event { panic('lyon SVG builder adapter is not installed') }
pub fn (_ MissingGeometry) monotonic(_ Quadratic) []Quadratic { panic('lyon monotonic quadratic adapter is not installed') }
pub fn (_ MissingGeometry) quadratics(_ Cubic, _ f32) []Quadratic { panic('lyon cubic approximation adapter is not installed') }
pub fn (_ MissingGeometry) skia_finish(_ []Segment) ?SkiaPath { panic('tiny-skia path adapter is not installed') }
pub fn (_ MissingGeometry) new_dash(_ []f32, _ f32) ?StrokeDash { panic('tiny-skia dash adapter is not installed') }
pub fn (_ MissingGeometry) dash(_ &SkiaPath, _ &StrokeDash, _ f32) ?SkiaPath { panic('tiny-skia dash expansion adapter is not installed') }
pub fn (_ MissingGeometry) stroke(_ &SkiaPath, _ StrokeOptions, _ f32) ?SkiaPath { panic('tiny-skia stroke adapter is not installed') }

pub struct PathCurve {
pub:
	p0 Point
	p1 Point
	a Point
	b Point
	sign f32
	pad u32
}

pub struct CurveSet implements Owned, Drop {
mut:
	values []PathCurve
}

fn (mut curves CurveSet) drop() { unsafe { curves.values.free() } }

pub struct Path implements Owned, Drop {
mut:
	owner arc.Arc[CurveSet]
	even_odd_ bool
}

pub fn path_from_curves(curves []PathCurve, fill_rule FillRule) Path {
	return Path{owner: arc.new(CurveSet{values: curves}), even_odd_: fill_rule == .even_odd}
}

pub fn (path &Path) clone() Path { return Path{owner: path.owner.clone(), even_odd_: path.even_odd_} }
pub fn (path &'a Path) curves['a]() &'a []PathCurve { return &path.owner.get().values }
pub fn (path &Path) even_odd() bool { return path.even_odd_ }
pub fn (path &Path) strong_count() int { return path.owner.strong_count() }
pub fn (path &Path) downgrade() arc.Weak[CurveSet] { return path.owner.downgrade() }
fn (mut path Path) drop() { path.owner.drop() }

pub struct PathTiles implements Owned {
pub:
	values []u32
}

pub interface BinApi {
	bin(curves &[]PathCurve, even_odd bool, scale f32) PathTiles
}

pub fn (path &Path) bin(scale f32, api &BinApi) PathTiles {
	return api.bin(path.curves(), path.even_odd_, scale)
}
