module gpuisvgrenderer
import sync.arc

#include "@VMODROOT/modules/gpui/gpuisvgrenderer/fixture.h"
fn C.svg_reset()
fn C.svg_create() u64
fn C.svg_release(u64)
fn C.svg_live_count() int
fn C.svg_read()
fn C.svg_read_count() int
fn C.svg_select()
fn C.svg_select_count() int
fn C.svg_system_load()
fn C.svg_system_load_count() int

fn release_tree(id u64) { C.svg_release(id) }
fn parse(bytes &[]u8, _ &SvgRenderer) !ParsedSvg {
	assert bytes.len > 0
	return parsed_svg(24, 12, Group{children: [Node(TextNode{spans: [Span{underline: f32(4)}, Span{}, Span{underline: f32(3)}]}), Node(Group{children: [Node(TextNode{spans: [Span{underline: f32(2)}]})]})]}, C.svg_create(), release_tree)
}
fn render(_ &ParsedSvg, transform Transform, mut pixmap Pixmap) ! {
	assert transform.x_scale > 0 && transform.y_scale > 0
	for offset := 0; offset < pixmap.pixels.len; offset += 4 {
		pixmap.pixels[offset] = 1; pixmap.pixels[offset+1] = 2; pixmap.pixels[offset+2] = 3; pixmap.pixels[offset+3] = 255
	}
}
fn convert(mut pixel []u8) { red := pixel[0]; pixel[0] = pixel[2]; pixel[2] = red }
fn load_asset(path &string) !Asset { return if *path == 'icon' { Asset{data: [u8(1)]} } else { Asset{} } }
fn file_size(_ &string) !u64 { return 8 }
fn read_file(_ &string) ![]u8 { C.svg_read(); return []u8{len: 8, init: 42} }
fn load_font(_ &FontCollection, data arc.Arc[[]u8]) ![]FontFace {
	return [FontFace{id: 3, index: 0, families: ['IBM Plex Sans'], source: BinarySource{data: data.clone()}}, FontFace{id: 4, index: 1, families: ['Lilex'], source: BinarySource{data: data}}]
}
fn system_load() !FontCollection {
	C.svg_system_load()
	return FontCollection{faces: [FontFace{id: 1, index: 0, families: ['IBM Plex Sans'], source: FileSource{'font.ttf'}}, FontFace{id: 2, index: 1, families: ['Lilex'], source: FileSource{'font.ttf'}}]}
}
fn query(database &FontCollection, request &FontRequest) ?u64 {
	for family in request.families {
		name := database.generic_families[family] or { family }
		for face in database.faces { if name in face.families { return face.id } }
	}
	return none
}
fn fallback(_ rune, fonts &[]u64, _ &FontCollection) ?u64 { return if u64(2) in fonts { ?u64(none) } else { ?u64(2) } }
fn glyph(face &FontFace, _ rune) bool { return face.id == 2 }
fn emoji(character rune) bool { return character == `😀` }
fn warn(_ &string) {}
fn host() Host {
	return Host{system_fonts: system_fonts(system_load), parse: parse, render: render, convert_pixel: convert, load_asset: load_asset, file_size: file_size, read_file: read_file, load_font_source: load_font, query_font: query, select_font: query, select_fallback: fallback, face_has_char: glyph, emoji_presentation: emoji, warn: warn}
}

fn exercise_raster() {
	renderer := new_renderer(host())
	bytes := [u8(1)]
	svg := renderer.parse_svg(&bytes) or { panic(err) }
	exact := renderer.render_parsed(&svg, ExactSize{Size{24, 24}}) or { panic(err) }
	assert exact.get().size == Size{24,24} && exact.get().scale_factor == 1
	assert exact.get().bytes[..4] == [u8(3),2,1,255]
	width := renderer.render_parsed(&svg, WidthSize{Size{24,24}}) or { panic(err) }
	assert width.get().size == Size{24,12}
	smooth := renderer.render_single_frame(&bytes, 1) or { panic(err) }
	assert smooth.get().size == Size{48,24} && smooth.get().scale_factor == 2
	params := RenderSvgParams{path: 'icon', size: Size{2,2}}
	mask := renderer.render_alpha_mask(&params, none) or { panic(err) }
	if value := mask.mask { assert value.size == Size{2,1} && value.bytes == [u8(255),255] } else { assert false }
	absent := renderer.render_alpha_mask(&RenderSvgParams{path: 'missing', size: Size{1,1}}, none) or { panic(err) }
	assert absent.mask == none
	if _ := renderer.render_alpha_mask(&RenderSvgParams{}, none) { assert false } else { assert err.msg().contains('zero size') }
	core := renderer.core.get()
	capped := raster_dimensions(&svg, ExactSize{Size{16384,8192}}, &core.host) or { panic(err) }
	assert capped == Size{8192,4096}
	plan := raster_plan(&svg, ScaleFactor{0.13}, &core.host) or { panic(err) }
	assert plan.size == Size{3,1} && plan.transform.x_scale == f32(0.13)
}
fn test_render_scaling_pixel_conversion_masks_and_native_lifetime() {
	C.svg_reset(); exercise_raster(); assert C.svg_live_count() == 0
}

fn test_xml_escaping_and_text_measurement() {
	mut xml := XmlBuffer{}
	text := '<&>"\x01\t\n\r'
	push_xml_escaped(mut xml, &text)
	assert xml.text == '&lt;&amp;&gt;&quot;\t\n\r'
	renderer := new_renderer(host())
	family := 'A&B'; weight := 'normal'; style := 'normal'
	font := SvgTextFont{family: &family, size: 12, weight: &weight, style: &style}
	assert renderer.measure_text_width(&text, &font) or { panic(err) } == f32(9)
}

fn test_font_file_ownership_budget_and_shared_snapshot() {
	C.svg_reset()
	backend := host()
	initial := arc.new(system_load() or { panic(err) })
	mut current := initial.clone()
	mut fonts := FontDatabase{database: initial.clone(), remaining_owned_bytes: 8}
	assert fonts.owned_face(mut current, 1, &backend) == 3
	assert fonts.remaining_owned_bytes == 0 && C.svg_read_count() == 1
	assert fonts.owned_face(mut current, 2, &backend) == 4
	assert C.svg_read_count() == 1 && initial.get().faces.len == 2 && current.get().faces.len == 4
	for face in current.get().faces {
		if face.id == 3 { if face.source is BinarySource { assert face.source.data.get().len == 8 } else { assert false } }
	}
	mut tight := FontDatabase{database: initial.clone(), remaining_owned_bytes: 4}
	mut original := initial.clone()
	assert tight.owned_face(mut original, 1, &backend) == 1
	assert C.svg_read_count() == 1
}

fn choose(excluded &[]u64) ?u64 { C.svg_select(); return if u64(2) in excluded { ?u64(none) } else { ?u64(2) } }
fn test_fallback_cache_excludes_used_faces_and_caches_none() {
	C.svg_reset()
	cache := new_fallback_cache()
	base := [u64(1)]; both := [u64(1),2]
	assert cached_fallback_face(&cache, `x`, &base, choose) or { panic('fallback') } == 2
	assert cached_fallback_face(&cache, `x`, &base, choose) or { panic('fallback') } == 2
	assert C.svg_select_count() == 1
	assert cached_fallback_face(&cache, `x`, &both, choose) == none
	assert cached_fallback_face(&cache, `y`, &both, choose) == none
	assert C.svg_select_count() == 4
	assert cached_fallback_face(&cache, `y`, &base, choose) or { panic('fallback') } == 2
	assert C.svg_select_count() == 4
}

fn test_lazy_system_fonts_generic_fallbacks_and_glyph_checks() {
	C.svg_reset()
	renderer := new_renderer(host())
	assert C.svg_system_load_count() == 0
	mut database := arc.new(FontCollection{})
	request := FontRequest{families: ['system-ui']}
	selected := renderer.select_font(&request, mut database) or { panic(err) }
	assert selected.id or { panic('font') } == 3
	assert C.svg_system_load_count() == 1
	for family in ['sans-serif','serif','monospace','cursive','fantasy'] { assert family in database.get().generic_families }
	backend := host()
	families := ['IBM Plex Sans','Lilex']; none_used := []u64{}
	assert select_emoji_font(`│`, &none_used, database.get(), &families, &backend) or { panic('glyph fallback') } == 2
}
