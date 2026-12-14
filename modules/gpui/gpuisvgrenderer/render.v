// SPDX-License-Identifier: Apache-2.0
module gpuisvgrenderer

import math
import sync.arc

pub const smooth_svg_scale_factor = f32(2)
pub struct Size { pub: width int height int }
pub struct WidthSize { pub: size Size }
pub struct ExactSize { pub: size Size }
pub struct ScaleFactor { pub: factor f32 }
pub type SvgSize = WidthSize | ExactSize | ScaleFactor
pub fn from_scale_factor(scale_factor f32) SvgSize { return ScaleFactor{scale_factor} }
pub struct RenderSvgParams implements IClone { pub: path string size Size }
pub struct SvgTextFont['a] {
pub:
	family &'a string
	size f32
	weight &'a string
	style &'a string
}
pub struct Span { pub: underline ?f32 }
pub struct TextNode implements IClone { pub: spans []Span }
pub struct Group implements IClone { pub: children []Node }
pub struct PathNode {}
pub struct ImageNode {}
pub type Node = TextNode | Group | PathNode | ImageNode
struct TreeResource implements Drop { id u64 release fn (u64) @[required] }
fn (mut resource TreeResource) drop() { resource.release(resource.id) }
pub struct ParsedSvg implements Owned, Drop {
pub:
	width f32
	height f32
	root Group
mut:
	owner arc.Arc[TreeResource]
}
pub fn parsed_svg(width f32, height f32, root Group, native_id u64, release fn (u64)) ParsedSvg {
	return ParsedSvg{width: width, height: height, root: root, owner: arc.new(TreeResource{id: native_id, release: release})}
}
pub fn (svg &ParsedSvg) native_id() u64 { return svg.owner.get().id }
pub fn (mut svg ParsedSvg) drop() { svg.owner.drop(); drop_owned(svg.root) }
pub struct Pixmap implements Owned { pub: size Size pub mut: pixels []u8 }
pub struct RenderImage implements Owned { pub: size Size scale_factor f32 bytes []u8 }
pub struct AlphaMask implements Owned { pub: size Size bytes []u8 }
pub struct MaskResult implements Owned { pub: mask ?AlphaMask }
pub struct XmlBuffer { pub mut: text string }
pub struct Asset implements Owned { pub: data ?[]u8 }
pub struct Transform { pub: x_scale f32 y_scale f32 }

pub struct Host implements Owned {
pub:
	system_fonts arc.Arc[SystemFonts] @[required]
	load_asset fn (&string) !Asset = missing_asset
	parse fn (&[]u8, &SvgRenderer) !ParsedSvg = missing_parse
	render fn (&ParsedSvg, Transform, mut Pixmap) ! = missing_render
	convert_pixel fn (mut []u8) = missing_convert
	file_size fn (&string) !u64 = missing_file_size
	read_file fn (&string) ![]u8 = missing_read
	load_font_source fn (&FontCollection, arc.Arc[[]u8]) ![]FontFace = missing_font_source
	query_font fn (&FontCollection, &FontRequest) ?u64 = missing_query
	select_font fn (&FontCollection, &FontRequest) ?u64 = missing_query
	select_fallback fn (rune, &[]u64, &FontCollection) ?u64 = missing_fallback
	face_has_char fn (&FontFace, rune) bool = missing_glyph
	emoji_presentation fn (rune) bool = missing_emoji
	warn fn (&string) = default_warn
}
fn missing_asset(_ &string) !Asset { return error('missing AssetSource.load adapter') }
fn missing_parse(_ &[]u8, _ &SvgRenderer) !ParsedSvg { return error('missing usvg parser adapter') }
fn missing_render(_ &ParsedSvg, _ Transform, mut _ Pixmap) ! { return error('missing resvg rasterizer adapter') }
fn missing_convert(mut _ []u8) { panic('missing GPUI swap_rgba_pa_to_bgra adapter') }
fn missing_file_size(_ &string) !u64 { return error('missing font-file metadata adapter') }
fn missing_read(_ &string) ![]u8 { return error('missing font-file reader adapter') }
fn missing_font_source(_ &FontCollection, _ arc.Arc[[]u8]) ![]FontFace { return error('missing fontdb load_font_source adapter') }
fn missing_query(_ &FontCollection, _ &FontRequest) ?u64 { panic('missing fontdb font-query adapter') }
fn missing_fallback(_ rune, _ &[]u64, _ &FontCollection) ?u64 { panic('missing usvg fallback-font adapter') }
fn missing_glyph(_ &FontFace, _ rune) bool { panic('missing ttf_parser face/glyph adapter') }
fn missing_emoji(_ rune) bool { panic('missing Unicode Emoji_Presentation regex adapter') }
fn default_warn(message &string) { eprintln(*message) }

pub fn underline_width(group &Group) f32 {
	mut width := f32(0)
	for node in group.children {
		match node {
			TextNode { for span in node.spans { if underline := span.underline { width += underline } } }
			Group { width += underline_width(&node) }
			else {}
		}
	}
	return width
}

pub fn push_xml_escaped(mut xml XmlBuffer, text &string) {
	for character in text.runes() {
		match character {
			`&` { xml.text += '&amp;' } `<` { xml.text += '&lt;' } `>` { xml.text += '&gt;' } `"` { xml.text += '&quot;' }
			`\t`, `\n`, `\r` { xml.text += character.str() }
			else { if int(character) >= 0x20 && character !in [rune(0xfffe), rune(0xffff)] { xml.text += character.str() } }
		}
	}
}

pub fn (renderer &SvgRenderer) parse_svg(bytes &[]u8) !ParsedSvg { return renderer.core.get().host.parse(bytes, renderer) }
pub fn (renderer &SvgRenderer) measure_text_width['a](text &string, font &SvgTextFont['a]) !f32 {
	mut svg := XmlBuffer{text: '<svg xmlns="http://www.w3.org/2000/svg"><text xml:space="preserve" text-decoration="underline" font-family="'.to_owned()}
	push_xml_escaped(mut svg, font.family)
	svg.text += '" font-weight="'
	push_xml_escaped(mut svg, font.weight)
	svg.text += '" font-style="'
	push_xml_escaped(mut svg, font.style)
	svg.text += '" font-size="${font.size}">'
	push_xml_escaped(mut svg, text)
	svg.text += '</text></svg>'
	bytes := svg.text.bytes()
	tree := renderer.parse_svg(&bytes)!
	width := underline_width(&tree.root)
	drop_owned(tree)
	return width
}

struct RasterPlan { size Size transform Transform }

fn raster_plan(tree &ParsedSvg, size SvgSize, host &Host) !RasterPlan {
	mut width := f32(0)
	mut height := f32(0)
	match size {
		WidthSize { scale := f32(size.size.width) / tree.width; width = tree.width * scale; height = tree.height * scale }
		ExactSize { width = f32(size.size.width); height = f32(size.size.height) }
		ScaleFactor { width = tree.width * size.factor; height = tree.height * size.factor }
	}
	if width > 8192 { message := 'Attempted to render pixmap where width (${width}) > MAX_SIZE (8192)'; host.warn(&message) }
	if height > 8192 { message := 'Attempted to render pixmap where height (${height}) > MAX_SIZE (8192)'; host.warn(&message) }
	scale := math.min(math.min(f32(8192) / width, f32(8192) / height), f32(1))
	width *= scale
	height *= scale
	if !math.is_finite(f64(width)) || !math.is_finite(f64(height)) || width < 1 || height < 1 { return error('InvalidSize') }
	return RasterPlan{size: Size{int(width), int(height)}, transform: Transform{width / tree.width, height / tree.height}}
}

pub fn raster_dimensions(tree &ParsedSvg, size SvgSize, host &Host) !Size {
	plan := raster_plan(tree, size, host)!
	return plan.size
}

pub fn rasterize_tree(tree &ParsedSvg, size SvgSize, host &Host) !Pixmap {
	plan := raster_plan(tree, size, host)!
	dimensions := plan.size
	mut pixmap := Pixmap{size: dimensions, pixels: []u8{len: dimensions.width * dimensions.height * 4}}
	host.render(tree, plan.transform, mut pixmap)!
	return pixmap
}

pub fn (renderer &SvgRenderer) render_parsed(svg &ParsedSvg, size SvgSize) !arc.Arc[RenderImage] {
	mut raster_size := size
	mut image_scale := f32(1)
	if size is ScaleFactor { raster_size = ScaleFactor{size.factor * smooth_svg_scale_factor}; image_scale = smooth_svg_scale_factor }
	mut pixmap := rasterize_tree(svg, raster_size, &renderer.core.get().host)!
	dimensions := pixmap.size
	for offset := 0; offset + 4 <= pixmap.pixels.len; offset += 4 {
		mut pixel := pixmap.pixels[offset .. offset + 4].clone()
		renderer.core.get().host.convert_pixel(mut pixel)
		if pixel.len != 4 { return error('pixel conversion adapter changed pixel length') }
		for index in 0 .. 4 { pixmap.pixels[offset + index] = pixel[index] }
	}
	return arc.new(RenderImage{size: dimensions, scale_factor: image_scale, bytes: pixmap.pixels})
}
pub fn (renderer &SvgRenderer) render_single_frame(bytes &[]u8, scale_factor f32) !arc.Arc[RenderImage] {
	svg := renderer.parse_svg(bytes)!
	image := renderer.render_parsed(&svg, ScaleFactor{scale_factor}) or { drop_owned(svg); return err }
	drop_owned(svg)
	return image
}
pub fn (renderer &SvgRenderer) render_pixmap(bytes &[]u8, size SvgSize) !Pixmap {
	svg := renderer.parse_svg(bytes)!
	pixmap := rasterize_tree(&svg, size, &renderer.core.get().host) or { drop_owned(svg); return err }
	drop_owned(svg)
	return pixmap
}
fn alpha_mask(pixmap Pixmap) AlphaMask {
	mut alpha := []u8{cap: pixmap.pixels.len / 4}
	for offset := 3; offset < pixmap.pixels.len; offset += 4 { alpha << pixmap.pixels[offset] }
	return AlphaMask{size: pixmap.size, bytes: alpha}
}
pub fn (renderer &SvgRenderer) render_alpha_mask(params &RenderSvgParams, bytes ?&[]u8) !MaskResult {
	if params.size.width == 0 || params.size.height == 0 { return error("can't render at a zero size") }
	if supplied := bytes { return MaskResult{mask: alpha_mask(renderer.render_pixmap(supplied, WidthSize{params.size})!)} }
	asset := renderer.core.get().host.load_asset(&params.path)!
	if data := asset.data { return MaskResult{mask: alpha_mask(renderer.render_pixmap(&data, WidthSize{params.size})!)} }
	return MaskResult{}
}
