module primitivesbench

import sync.arc

pub enum PatternKind { grid stripes overlap nested clusters overlay random }
pub struct Pattern implements Copy { pub: kind PatternKind seed u64 }
pub struct Case implements Owned { pub: pattern Pattern count int }
pub struct Point implements Copy { pub: x f32 y f32 }
pub struct Size implements Copy { pub: width f32 height f32 }
pub struct Bounds implements Copy { pub: origin Point size Size }
pub struct Color implements Copy { pub: h f32 s f32 l f32 a f32 }
pub struct Path implements IClone { pub: vertices []Point closed bool fill bool }
pub struct PaintedPath implements IClone {
pub:
	path Path
	scale f32
	content_mask Bounds
	background Color
	bins []u8
}
pub struct QuadKind implements Copy {}
pub struct ShadowKind implements Copy {}
pub struct UnderlineKind implements Copy {}
pub struct PathKind implements IClone { pub: path Path painted PaintedPath }
pub struct TextKind implements IClone { pub: text arc.Arc[string] }
pub type Kind = QuadKind | ShadowKind | UnderlineKind | PathKind | TextKind
pub struct Rectangle implements IClone {
pub:
	bounds Bounds
	background Color
	color Color
	kind Kind = QuadKind{}
}
pub struct RectangleSet implements Owned { pub: items []Rectangle }
pub fn rectangle_set(items []Rectangle) arc.Arc[RectangleSet] { return arc.new(RectangleSet{items: items}) }

// These are the missing StdRng and GPUI path preparation operations. Their
// outputs are closed owning values; no borrowed native pointer enters a fixture.
pub interface RandomSource {
mut:
	uniform_f32(low f32, high f32) f32
	range_int(low int, high int) int
}
pub interface FixtureApi {
mut:
	new_rng(seed u64) RandomSource
	build_path(path Path) ?Path
	prepare_path(path Path, scale f32, content_mask Bounds, background Color) PaintedPath
}
pub interface SeedApi { calculate_seeds(default_iterations int, explicit &[]u64) []u64 }
pub struct FixtureServices { mut: api FixtureApi @[required] }
pub struct SeedServices { api SeedApi @[required] }
// Erased interfaces currently cannot prove ownership of captured references.
// Adapters must own all captures and every interface object they return. Static
// references are permitted; references to a caller's stack or owned locals are not.
@[unsafe]
pub fn fixture_services(api FixtureApi) FixtureServices { return FixtureServices{api: api} }
@[unsafe]
pub fn seed_services(api SeedApi) SeedServices { return SeedServices{api: api} }

pub struct QuadPaint implements Copy { pub: bounds Bounds background Color }
pub struct BoxShadow implements Copy { pub: color Color offset Point blur_radius f32 spread_radius f32 inset bool }
pub struct UnderlineStyle implements Copy { pub: thickness f32 color ?Color wavy bool }
pub struct TextRun implements Owned {
pub:
	len int
	font string
	color Color
	background_color ?Color
	underline ?UnderlineStyle
	strikethrough ?bool
}
pub struct ShapedLine implements Owned {
pub:
	text arc.Arc[string]
	font string
	font_size f32
	glyph_data []u8
}
pub enum TextAlign { left }
pub interface PaintApi {
mut:
	paint_quad(quad QuadPaint)
	paint_drop_shadows(bounds Bounds, corner_radius f32, shadows &[]BoxShadow)
	paint_underline(origin Point, width f32, style &UnderlineStyle)
	paint_path(path Path, color Color)
	font() string
	shape_line(text arc.Arc[string], font_size f32, run TextRun) ShapedLine
	paint_line(line &ShapedLine, origin Point, line_height f32, alignment TextAlign) !
	log_error(message string)
}
pub struct Painter { mut: api PaintApi @[required] }
@[unsafe]
pub fn painter(api PaintApi) Painter { return Painter{api: api} }

pub struct OrderingView implements Owned { pub: rectangles arc.Arc[RectangleSet] }
pub fn new_ordering_view(rectangles arc.Arc[RectangleSet]) OrderingView { return OrderingView{rectangles: rectangles} }
pub struct CanvasPlan implements Owned { pub: rectangles arc.Arc[RectangleSet] size_full bool = true }
pub fn (view &OrderingView) render() CanvasPlan { return CanvasPlan{rectangles: view.rectangles.clone()} }
pub fn (_ &CanvasPlan) prepaint() {}
pub fn (plan &CanvasPlan) paint(mut target Painter) {
	items := plan.rectangles.get()
	for index in 0 .. items.items.len { paint(&items.items[index], mut target) }
}

pub enum AtlasTextureKind { monochrome }
pub struct AtlasTextureId implements Copy { pub: index u32 kind AtlasTextureKind }
pub struct PixelPoint implements Copy { pub: x int y int }
pub struct PixelSize implements Copy { pub: width int height int }
pub struct AtlasTile implements Copy {
pub:
	texture_id AtlasTextureId
	tile_id u32
	padding int
	origin PixelPoint
	size PixelSize
}
pub struct Quad implements Copy {
pub:
	order int
	border_style int
	bounds Bounds
	content_mask Bounds
	background Color
	border_color Color
	corner_radii [4]f32
	border_widths [4]f32
}
pub struct Shadow implements Copy {
pub:
	order int
	blur_radius f32
	bounds Bounds
	corner_radii [4]f32
	content_mask Bounds
	color Color
	shape_bounds Bounds
	shape_corner_radii [4]f32
	inset bool
	pad int
}
pub struct Underline implements Copy {
pub:
	order int
	pad int
	bounds Bounds
	content_mask Bounds
	color Color
	thickness f32
	wavy bool
}
pub struct MonochromeSprite implements Copy {
pub:
	order int
	animation u64
	tile AtlasTile
	bounds Bounds
	content_mask Bounds
	color Color
	transformation [6]f32 = [f32(1), 0, 0, 1, 0, 0]!
}
pub type ScenePrimitive = Quad | Shadow | Underline | PaintedPath | MonochromeSprite
pub interface SceneApi {
mut:
	clear()
	insert(primitive ScenePrimitive)
	finish()
	batches() int
}
pub struct Scene { mut: api SceneApi @[required] }
@[unsafe]
pub fn scene(api SceneApi) Scene { return Scene{api: api} }
