// SPDX-License-Identifier: Apache-2.0
module gpuiscene

import math
import sync.arc

// Value adapters for GPUI geometry, color, atlas, path and animation modules.
// These have no native pointers; the platform adapters below own native resources.
pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub struct ContentMask {
pub:
	bounds Bounds
}

pub struct Corners {
pub:
	top_left     f32
	top_right    f32
	bottom_right f32
	bottom_left  f32
}

pub struct Edges {
pub:
	top    f32
	right  f32
	bottom f32
	left   f32
}

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Background {
pub:
	color      Hsla
	kind       u32
	parameters [8]f32
}

pub struct AtlasTextureId {
pub:
	index u32
	kind  u32
}

pub struct AtlasTile {
pub:
	texture_id AtlasTextureId
	tile_id    u32
	bounds     Bounds
}

pub struct IndexRange {
pub mut:
	start int
	end   int
}

pub fn (b Bounds) is_empty() bool { return b.width <= 0 || b.height <= 0 }

pub fn (b Bounds) join(other Bounds) Bounds {
	if b.is_empty() { return other }
	if other.is_empty() { return b }
	x := f32(math.min(b.x, other.x))
	y := f32(math.min(b.y, other.y))
	return Bounds{x, y, f32(math.max(b.x + b.width, other.x + other.width)) - x, f32(math.max(b.y + b.height, other.y + other.height)) - y}
}

pub fn (b Bounds) intersect(other Bounds) Bounds {
	x := f32(math.max(b.x, other.x))
	y := f32(math.max(b.y, other.y))
	return Bounds{x, y, f32(math.max(0, math.min(b.x + b.width, other.x + other.width) - x)), f32(math.max(0, math.min(b.y + b.height, other.y + other.height) - y))}
}

pub fn (b Bounds) scaled(factor f32) Bounds {
	return Bounds{b.x * factor, b.y * factor, b.width * factor, b.height * factor}
}

pub fn (color Hsla) opacity(factor f32) Hsla {
	return Hsla{color.h, color.s, color.l, color.a * factor}
}

pub struct PaddedBool32 {
	value u32
}

pub fn padded_bool(value bool) PaddedBool32 { return PaddedBool32{u32(value)} }

pub fn (value PaddedBool32) as_bool() bool { return value.value != 0 }

pub enum PrimitiveKind {
	shadow
	quad
	path
	underline
	monochrome_sprite
	subpixel_sprite
	polychrome_sprite
	surface
	native_view
}

pub fn (kind PrimitiveKind) max_shared_kind() PrimitiveKind {
	return match kind {
		.monochrome_sprite { .underline }
		.subpixel_sprite { .monochrome_sprite }
		.polychrome_sprite { .subpixel_sprite }
		else { kind }
	}
}

pub enum BorderStyle {
	solid
	dashed
}

pub struct TransformationMatrix {
pub:
	rotation_scale [2][2]f32
	translation    [2]f32
}

pub fn unit_matrix() TransformationMatrix {
	return TransformationMatrix{
		rotation_scale: [[f32(1), 0]!, [f32(0), 1]!]!
		translation:    [
			f32(0),
			0,
		]!
	}
}

pub fn default_matrix() TransformationMatrix { return unit_matrix() }

pub fn (self TransformationMatrix) translate(point Point) TransformationMatrix {
	return self.compose(TransformationMatrix{
		rotation_scale: [[f32(1), 0]!, [f32(0), 1]!]!
		translation:    [
			point.x,
			point.y,
		]!
	})
}

pub fn (self TransformationMatrix) rotate(angle f32) TransformationMatrix {
	c := f32(math.cos(angle))
	s := f32(math.sin(angle))
	return self.compose(TransformationMatrix{ rotation_scale: [[c, -s]!, [s, c]!]! })
}

pub fn (self TransformationMatrix) scale(size Size) TransformationMatrix {
	return self.compose(TransformationMatrix{
		rotation_scale: [[size.width, f32(0)]!, [f32(0), size.height]!]!
	})
}

pub fn (self TransformationMatrix) compose(other TransformationMatrix) TransformationMatrix {
	if other == unit_matrix() { return self }
	a := self.rotation_scale
	b := other.rotation_scale
	return TransformationMatrix{
		rotation_scale: [
			[a[0][0] * b[0][0] + a[0][1] * b[1][0], a[0][0] * b[0][1] + a[0][1] * b[1][1]]!,
			[a[1][0] * b[0][0] + a[1][1] * b[1][0], a[1][0] * b[0][1] + a[1][1] * b[1][1]]!,
		]!
		translation:    [
			self.translation[0] + a[0][0] * other.translation[0] + a[0][1] * other.translation[1],
			self.translation[1] + a[1][0] * other.translation[0] + a[1][1] * other.translation[1],
		]!
	}
}

pub fn (self &TransformationMatrix) apply(point Point) Point {
	return Point{self.translation[0] + self.rotation_scale[0][0] * point.x + self.rotation_scale[0][1] * point.y, self.translation[1] + self.rotation_scale[1][0] * point.x + self.rotation_scale[1][1] * point.y}
}

pub fn (self &TransformationMatrix) transform_bounds(bounds Bounds) Bounds {
	if *self == unit_matrix() { return bounds }
	corners := [self.apply(Point{bounds.x, bounds.y}),
		self.apply(Point{bounds.x + bounds.width, bounds.y}),
		self.apply(Point{bounds.x, bounds.y + bounds.height}),
		self.apply(Point{bounds.x + bounds.width, bounds.y + bounds.height})]!
	mut x := corners[0].x
	mut y := corners[0].y
	mut right := x
	mut bottom := y
	for corner in corners[1..] {
		x = f32(math.min(x, corner.x))
		y = f32(math.min(y, corner.y))
		right = f32(math.max(right, corner.x))
		bottom = f32(math.max(bottom, corner.y))
	}
	return Bounds{x, y, right - x, bottom - y}
}

pub struct Quad {
pub mut:
	order         u32
	border_style  BorderStyle
	bounds        Bounds
	content_mask  ContentMask
	background    Background
	border_color  Hsla
	corner_radii  Corners
	border_widths Edges
}

pub struct Underline {
pub mut:
	order        u32
	pad          u32
	bounds       Bounds
	content_mask ContentMask
	color        Hsla
	thickness    f32
	wavy         PaddedBool32
}

pub struct Shadow {
pub mut:
	order              u32
	blur_radius        f32
	bounds             Bounds
	corner_radii       Corners
	content_mask       ContentMask
	color              Hsla
	shape_bounds       Bounds
	shape_corner_radii Corners
	inset              PaddedBool32
	pad                u32
}

pub struct SpriteAnimationId {
pub:
	value u32 = u32(0xffffffff)
}

pub fn no_animation() SpriteAnimationId { return SpriteAnimationId{} }

pub struct MonochromeSprite {
pub mut:
	order          u32
	animation      SpriteAnimationId
	tile           AtlasTile
	bounds         Bounds
	content_mask   ContentMask
	color          Hsla
	transformation TransformationMatrix = unit_matrix()
}

pub struct SubpixelSprite {
pub mut:
	order          u32
	pad            u32
	tile           AtlasTile
	bounds         Bounds
	content_mask   ContentMask
	color          Hsla
	transformation TransformationMatrix = unit_matrix()
}

pub struct PolychromeSprite {
pub mut:
	order        u32
	pad          u32
	tile         AtlasTile
	grayscale    PaddedBool32
	opacity      f32
	bounds       Bounds
	content_mask ContentMask
	corner_radii Corners
}

pub struct PaintNativeView {
pub mut:
	order        u32
	id           u64
	hitbox_id    u64
	bounds       Bounds
	content_mask ContentMask
	background   Hsla
}

// CFRetained<CVPixelBuffer> boundary. The final shared owner calls the platform
// release function. Linux surfaces may carry no image, matching the Rust cfg.
pub struct SurfaceImage implements Drop {
	handle  u64
	release fn (u64) @[required]
}

pub fn new_surface_image(handle u64, release fn (u64)) arc.Arc[SurfaceImage] {
	return arc.new(SurfaceImage{handle, release})
}

fn (mut image SurfaceImage) drop() { image.release(image.handle) }

pub fn (image &SurfaceImage) native_handle() u64 { return image.handle }

pub struct PaintSurface {
mut:
	sort_index int
pub mut:
	order        u32
	bounds       Bounds
	content_mask ContentMask
pub:
	image_buffer []arc.Arc[SurfaceImage]
}

pub fn (surface &PaintSurface) clone() PaintSurface {
	mut images := []arc.Arc[SurfaceImage]{}
	for i in 0 .. surface.image_buffer.len { images << surface.image_buffer[i].clone() }
	return PaintSurface{ order: surface.order, bounds: surface.bounds, content_mask: surface.content_mask, image_buffer: images }
}

pub struct PathCurve {
pub:
	p0   Point
	p1   Point
	a    Point
	b    Point
	sign f32
	pad  u32
}

pub struct PathPaint {
pub:
	bounds       Bounds
	content_mask ContentMask
	color        Background
	even_odd     PaddedBool32
	pad          u32
}

pub struct PathTile {
pub:
	paint               u32
	curve_start         u32
	curve_count         u32
	backdrop            i32
	top_left            Point
	bottom_right        Point
	reference           Point
	curves_top_left     Point
	curves_bottom_right Point
}

pub struct PathTiles {
pub:
	curves          []PathCurve
	original_bounds Bounds
pub mut:
	tiles []PathTile
}

pub fn (mut tiles PathTiles) retain_visible(mask Bounds) {
	mut kept := []PathTile{}
	for tile in tiles.tiles {
		bounds := Bounds{tile.top_left.x, tile.top_left.y, tile.bottom_right.x - tile.top_left.x, tile.bottom_right.y - tile.top_left.y}
		if !bounds.intersect(mask).is_empty() { kept << tile }
	}
	tiles.tiles = kept
}

pub fn (tiles &PathTiles) painted_bounds() Bounds {
	mut bounds := Bounds{}
	for tile in tiles.tiles {
		bounds = bounds.join(Bounds{tile.top_left.x, tile.top_left.y, tile.bottom_right.x - tile.top_left.x, tile.bottom_right.y - tile.top_left.y})
	}
	return bounds
}

// Missing path-module dependency. An implementation must perform binning at the
// requested scale and report the path's fill rule. No fake tessellation is used.
pub interface PathSource {
	bin(scale_factor f32) PathTiles
	even_odd() bool
}

pub struct PaintedPath {
mut:
	sort_index int
pub mut:
	order u32
pub:
	bounds Bounds
	tiles  arc.Arc[PathTiles]
	paint  PathPaint
}

pub fn new_painted_path(path PathSource, scale_factor f32, content_mask ContentMask, color Background) PaintedPath {
	mask := ContentMask{content_mask.bounds.scaled(scale_factor)}
	mut tiles := path.bin(scale_factor)
	tiles.retain_visible(mask.bounds)
	paint := PathPaint{ bounds: tiles.original_bounds, content_mask: mask, color: color, even_odd: padded_bool(path.even_odd()) }
	bounds := tiles.painted_bounds()
	return PaintedPath{ bounds: bounds, tiles: arc.new(tiles), paint: paint }
}

pub fn (path &PaintedPath) clone() PaintedPath {
	return PaintedPath{ order: path.order, bounds: path.bounds, tiles: path.tiles.clone(), paint: path.paint }
}

pub fn (path &PaintedPath) tile_count() int { return path.tiles.get().tiles.len }

pub fn (path &PaintedPath) append_to(mut paints []PathPaint, mut curves []PathCurve, mut tiles []PathTile) {
	paint_index := u32(paints.len)
	curve_start := u32(curves.len)
	paints << path.paint
	data := path.tiles.get()
	for curve in data.curves { curves << curve }
	for tile in data.tiles {
		tiles << PathTile{ ...tile, paint: paint_index, curve_start: curve_start + tile.curve_start }
	}
}

// Typed, copyable boundary for the external TimedTransformation value. The
// backend supplies pose evaluation; its data is stored inline, never borrowed.
pub struct TimedTransformation {
pub:
	parameters   [16]f32
	min_interval ?u64
	pose_at      fn (&TimedTransformation, u64) TransformationPose = identity_pose
}

pub struct TransformationPose {
pub:
	rotation    f32
	scale       Size = Size{1, 1}
	translation Point
	alpha       f32 = 1
}

fn identity_pose(_ &TimedTransformation, _ u64) TransformationPose { return TransformationPose{} }

pub fn (pose TransformationPose) into_matrix(center Point, factor f32) TransformationMatrix {
	c := Point{center.x * factor, center.y * factor}
	return unit_matrix().translate(Point{c.x + pose.translation.x * factor, c.y + pose.translation.y * factor}).rotate(pose.rotation).scale(pose.scale).translate(Point{-c.x, -c.y})
}

pub struct SpriteAnimation {
pub:
	transformation TimedTransformation
	center         Point
	scale_factor   f32
pub mut:
	base_color   Hsla
	sprite_index int = -1
}

pub fn new_sprite_animation(transformation TimedTransformation, center Point, scale_factor f32) SpriteAnimation {
	return SpriteAnimation{ transformation: transformation, center: center, scale_factor: scale_factor }
}

pub type Primitive = Shadow
	| Quad
	| PaintedPath
	| Underline
	| MonochromeSprite
	| SubpixelSprite
	| PolychromeSprite
	| PaintSurface
	| PaintNativeView

pub fn (p &Primitive) clone() Primitive {
	return match p {
		Shadow { Primitive(p) }
		Quad { Primitive(p) }
		PaintedPath { Primitive(p.clone()) }
		Underline { Primitive(p) }
		MonochromeSprite { Primitive(p) }
		SubpixelSprite { Primitive(p) }
		PolychromeSprite { Primitive(p) }
		PaintSurface { Primitive(p.clone()) }
		PaintNativeView { Primitive(p) }
	}
}

pub fn (p &Primitive) kind() PrimitiveKind {
	return match p {
		Shadow { .shadow }
		Quad { .quad }
		PaintedPath { .path }
		Underline { .underline }
		MonochromeSprite { .monochrome_sprite }
		SubpixelSprite { .subpixel_sprite }
		PolychromeSprite { .polychrome_sprite }
		PaintSurface { .surface }
		PaintNativeView { .native_view }
	}
}

pub fn (p &'a Primitive) bounds['a]() &'a Bounds {
	return match p {
		Shadow { &p.bounds }
		Quad { &p.bounds }
		PaintedPath { &p.bounds }
		Underline { &p.bounds }
		MonochromeSprite { &p.bounds }
		SubpixelSprite { &p.bounds }
		PolychromeSprite { &p.bounds }
		PaintSurface { &p.bounds }
		PaintNativeView { &p.bounds }
	}
}

pub fn (p &'a Primitive) content_mask['a]() &'a ContentMask {
	return match p {
		Shadow { &p.content_mask }
		Quad { &p.content_mask }
		PaintedPath { &p.paint.content_mask }
		Underline { &p.content_mask }
		MonochromeSprite { &p.content_mask }
		SubpixelSprite { &p.content_mask }
		PolychromeSprite { &p.content_mask }
		PaintSurface { &p.content_mask }
		PaintNativeView { &p.content_mask }
	}
}

pub fn (p &Primitive) transformation() TransformationMatrix {
	return match p {
		MonochromeSprite { p.transformation }
		SubpixelSprite { p.transformation }
		else { unit_matrix() }
	}
}

pub fn (p &Primitive) clipped_bounds() Bounds {
	return p.transformation().transform_bounds(*p.bounds()).intersect(p.content_mask().bounds)
}

pub fn quad_primitive(value Quad) Primitive { return value }

pub fn shadow_primitive(value Shadow) Primitive { return value }

pub fn underline_primitive(value Underline) Primitive { return value }

pub fn monochrome_primitive(value MonochromeSprite) Primitive { return value }

pub fn subpixel_primitive(value SubpixelSprite) Primitive { return value }

pub fn polychrome_primitive(value PolychromeSprite) Primitive { return value }

pub fn surface_primitive(value PaintSurface) Primitive { return value }

pub fn native_view_primitive(value PaintNativeView) Primitive { return value }

pub fn path_primitive(value PaintedPath) Primitive { return value }
