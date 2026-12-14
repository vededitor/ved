// SPDX-License-Identifier: Apache-2.0
module gpuiimage

import sync.arc

pub const loading_delay_ms = i64(200)

pub struct Lease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[Lease] @[required]
}

pub fn handle(id u64, release fn (u64)) Handle { return Handle{arc.new(Lease{id, release})} }

pub fn (h &Handle) clone() Handle { return Handle{h.owner.clone()} }

pub fn (h &Handle) id() u64 { return h.owner.get().id }

@[markused]
pub fn (mut h Handle) drop() { h.owner.drop() }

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

pub enum ObjectFit {
	contain
	cover
	fill
	none
	scale_down
}

pub fn (fit ObjectFit) get_bounds(bounds Bounds, size Size) Bounds {
	if fit == .fill { return bounds }
	if fit == .none { return Bounds{bounds.x, bounds.y, size.width, size.height} }
	ratio := size.width / size.height
	available := bounds.width / bounds.height
	mut result := size
	if fit == .contain || (fit == .scale_down && (size.width > bounds.width || size.height > bounds.height)) {
		result = if available > ratio {
			Size{size.width * (bounds.height / size.height), bounds.height}
		} else {
			Size{bounds.width, size.height * (bounds.width / size.width)}
		}
	} else if fit == .cover {
		result = if available > ratio {
			Size{bounds.width, size.height * (bounds.width / size.width)}
		} else {
			Size{size.width * (bounds.height / size.height), bounds.height}
		}
	}
	return Bounds{bounds.x + (bounds.width - result.width) / 2, bounds.y + (bounds.height - result.height) / 2, result.width, result.height}
}

pub enum LengthKind {
	auto
	pixels
	rems
	relative
}

pub struct Length {
pub:
	kind  LengthKind
	value f32
}

pub fn (value Length) absolute_pixels(rem_size f32) ?f32 {
	return match value.kind {
		.pixels { value.value }
		.rems { value.value * rem_size }
		else { none }
	}
}

pub struct Style {
pub mut:
	width           Length
	height          Length
	aspect_ratio    ?f32
	corner_radii    [4]f32
	native_style_id u64
}

pub struct Frame implements IClone {
pub:
	size         Size
	display_size ?Size
	delay_ms     i64
	pixels       []u8
}

pub struct RenderImage implements IClone {
pub:
	frames []Frame
}

pub fn (image &RenderImage) frame_count() int { return image.frames.len }

pub fn (image &RenderImage) render_size(index int) Size {
	return image.frames[index].display_size or { image.frames[index].size }
}

pub fn (image &RenderImage) size(index int) Size { return image.frames[index].size }

pub fn (image &RenderImage) delay(index int) i64 { return image.frames[index].delay_ms }

pub struct Image implements IClone {
pub:
	id     u64
	format string
	bytes  []u8
}

pub enum ResourceKind {
	uri
	path
	embedded
}

pub struct Resource implements IClone {
pub:
	kind  ResourceKind
	value string
}

pub enum ErrorKind {
	other
	io
	bad_status
	asset
	image
	svg
}

pub struct ImageCacheError implements IClone {
pub:
	kind        ErrorKind
	description string
	uri         string
	status      int
	body        string
}

pub fn (e &ImageCacheError) code() int { return int(e.kind) }

pub fn (e &ImageCacheError) msg() string {
	return match e.kind {
		.other { 'error: ${e.description}' }
		.io { 'IO error: ${e.description}' }
		.bad_status { 'unexpected http status for ${e.uri}: ${e.status}, body: ${e.body}' }
		.asset { 'asset error: ${e.description}' }
		.image { 'image error: ${e.description}' }
		.svg { 'svg error: ${e.description}' }
	}
}

pub fn error_other(message string) ImageCacheError {
	return ImageCacheError{ kind: .other, description: message }
}

pub fn error_io(message string) ImageCacheError {
	return ImageCacheError{ kind: .io, description: message }
}

pub fn error_svg(message string) ImageCacheError {
	return ImageCacheError{ kind: .svg, description: message }
}

pub fn error_image(message string) ImageCacheError {
	return ImageCacheError{ kind: .image, description: message }
}

pub enum LoadStatus {
	pending
	ready
	failed
}

pub struct ImageResponse implements Owned {
pub:
	status  LoadStatus
	images  []arc.Arc[RenderImage]
	failure ImageCacheError
}

pub fn ready(image arc.Arc[RenderImage]) ImageResponse {
	return ImageResponse{ status: .ready, images: [image] }
}

pub fn pending() ImageResponse { return ImageResponse{} }

pub fn failed(error ImageCacheError) ImageResponse {
	return ImageResponse{ status: .failed, failure: error }
}

pub struct CustomLoader implements Owned, IClone {
pub:
	owner   Handle @[required]
	load_fn fn (&Handle, &Handle) ImageResponse @[required]
}

pub enum SourceKind {
	resource
	render
	image
	custom
}

pub struct ImageSource implements Owned, IClone {
pub:
	kind     SourceKind
	resource Resource
	renders  []arc.Arc[RenderImage]
	images   []arc.Arc[Image]
	loaders  []CustomLoader
}

pub type UriValidator = fn (&string) bool

pub fn is_uri(value &string, validate UriValidator) bool { return validate(value) }

pub fn source_uri(value string) ImageSource {
	return ImageSource{ resource: Resource{.uri, value} }
}

pub fn source_str(value &string, validate UriValidator) ImageSource {
	return source_string(value.clone(), validate)
}

pub fn source_string(value string, validate UriValidator) ImageSource {
	kind := if is_uri(&value, validate) { ResourceKind.uri } else { ResourceKind.embedded }
	return ImageSource{ resource: Resource{kind, value} }
}

pub fn source_shared_string(value &string, validate UriValidator) ImageSource {
	return source_str(value, validate)
}

pub fn source_path_ref(value &string) ImageSource { return source_path(value.clone()) }

pub fn source_shared_path(value arc.Arc[string]) ImageSource {
	return source_path(value.get().clone())
}

pub fn source_path(value string) ImageSource {
	return ImageSource{ resource: Resource{.path, value} }
}

pub fn source_render(value arc.Arc[RenderImage]) ImageSource {
	return ImageSource{ kind: .render, renders: [value] }
}

pub fn source_image(value arc.Arc[Image]) ImageSource {
	return ImageSource{ kind: .image, images: [value] }
}

pub fn source_custom(loader CustomLoader) ImageSource {
	return ImageSource{ kind: .custom, loaders: [loader] }
}

pub struct Element implements Owned {
pub:
	owner             Handle                    @[required]
	request_layout_fn fn (&Handle, &Handle) u64 @[required]
	prepaint_fn       fn (&Handle, &Handle)     @[required]
	paint_fn          fn (&Handle, &Handle)     @[required]
}

pub struct ElementFactory implements Owned, IClone {
pub:
	owner     Handle               @[required]
	create_fn fn (&Handle) Element @[required]
}

pub struct ImageStyle implements Owned {
pub mut:
	grayscale  bool
	object_fit ObjectFit
	fallback   []ElementFactory
	loading    []ElementFactory
}

pub fn default_image_style() ImageStyle { return ImageStyle{} }

pub struct Interactivity implements IClone {
pub mut:
	element_id      ?u64
	source_location ?string
	native          []Handle
	base_style      Style
}

pub struct Img implements Owned {
pub mut:
	interaction Interactivity
	source      ImageSource
	style       ImageStyle
	cache       []Handle
}

pub fn img(source ImageSource) Img { return Img{ source: source, style: default_image_style() } }

pub fn extensions() []string {
	return ['avif', 'jpg', 'jpeg', 'png', 'gif', 'webp', 'tif', 'tiff', 'tga', 'dds', 'bmp', 'ico',
		'hdr', 'exr', 'pbm', 'pam', 'ppm', 'pgm', 'ff', 'farbfeld', 'qoi', 'svg']
}

pub fn (mut image Img) image_style() &ImageStyle { return &image.style }

pub fn (mut image Img) grayscale(value bool) { image.style.grayscale = value }

pub fn (mut image Img) object_fit(value ObjectFit) { image.style.object_fit = value }

pub fn (mut image Img) with_fallback(factory ElementFactory) {
	image.style.fallback.clear()
	image.style.fallback << factory
}

pub fn (mut image Img) with_loading(factory ElementFactory) {
	image.style.loading.clear()
	image.style.loading << factory
}

pub fn (mut image Img) image_cache(cache &Handle) {
	image.cache.clear()
	image.cache << cache.clone()
}

pub struct StatefulImg implements Owned {
pub mut:
	element Img
}

pub fn (mut value StatefulImg) image_style() &ImageStyle { return &value.element.style }

pub fn (value &'a StatefulImg) deref['a]() &'a Img { return &value.element }

pub fn (mut value StatefulImg) deref_mut() &Img { return &value.element }

pub fn (image &Img) id() ?u64 { return image.interaction.element_id }

pub fn (image &Img) source_location() ?string {
	return if value := image.interaction.source_location { value.clone() } else { none }
}

pub fn (mut image Img) style() &Style { return &image.interaction.base_style }

pub fn (mut image Img) interactivity() &Interactivity { return &image.interaction }

pub struct LoadingTask implements Owned {
pub:
	started_ms i64
	task       Handle @[required]
}

pub struct ImgState implements Owned {
pub mut:
	frame_index     int
	last_frame_ms   ?i64
	started_loading []LoadingTask
}

pub struct ImgLayoutState implements Owned {
pub mut:
	frame_index int
	replacement []Element
}

pub struct LayoutResult implements Owned {
pub mut:
	id             u64
	state          ImgLayoutState
	computed_style Style
}

pub struct HttpResponse implements IClone {
pub:
	status     int
	body       []u8
	body_error ?string
}

pub struct EmbeddedBytes implements IClone {
pub:
	found bool
	bytes []u8
}

pub enum RasterFormat {
	gif
	webp
	png
	jpeg
	other
}

pub struct PaintImage {
pub:
	bounds       Bounds
	fitted       Bounds
	corner_radii [4]f32
	frame_index  int
	grayscale    bool
}

pub struct ImageBindings implements Owned {
pub:
	owner              Handle @[required]
	resource_fn        fn (&Handle, &Resource, ?u64, bool) ImageResponse @[required]
	image_fn           fn (&Handle, &Image, bool) ImageResponse          @[required]
	remove_resource_fn fn (&Handle, &Resource)                    @[required]
	remove_image_fn    fn (&Handle, &Image)                       @[required]
	decode_image_fn    fn (&Handle, &Image) !arc.Arc[RenderImage] @[required]
	read_file_fn       fn (&Handle, &string) ![]u8                @[required]
	fetch_fn           fn (&Handle, &string, bool) !HttpResponse  @[required]
	embedded_fn        fn (&Handle, &string) !EmbeddedBytes       @[required]
	lossy_utf8_fn      fn (&[]u8) string                                      @[required]
	guess_format_fn    fn (&[]u8) ?RasterFormat                               @[required]
	decode_gif_fn      fn (&[]u8) !RenderImage                                @[required]
	decode_webp_fn     fn (&[]u8) !RenderImage                                @[required]
	decode_static_fn   fn (&[]u8, RasterFormat) !RenderImage                  @[required]
	svg_fn             fn (&Handle, &[]u8, f32) !arc.Arc[RenderImage]         @[required]
	effective_style_fn fn (&Handle, &Interactivity, ?u64, ?u64) Style         @[required]
	layout_fn          fn (&Handle, &Style, ?u64) u64                         @[required]
	prepaint_fn        fn (&Handle, &Interactivity, ?u64, ?u64, &Bounds) ?u64 @[required]
	paint_fn           fn (&Handle, &PaintImage, &RenderImage) !              @[required]
	animation_frame_fn fn (&Handle)                  @[required]
	notify_after_fn    fn (&Handle, u64, i64) Handle @[required]
	finish_layout_fn   fn (&Handle)                  @[required]
	finish_prepaint_fn fn (&Handle)                  @[required]
	paint_style_fn     fn (&Handle, &Interactivity, ?u64, ?u64, &Bounds, ?u64) ?Style @[required]
	finish_paint_fn    fn (&Handle) @[required]
}

pub struct Window implements Owned {
pub:
	bindings arc.Arc[ImageBindings] @[required]
pub mut:
	now_ms        i64
	active        bool = true
	reduce_motion bool
	rem_size      f32 = 16
	current_view  u64
	cache_stack   []Handle
	errors        []string
}

fn (image &Img) selected_cache(window &Window) ?u64 {
	if image.cache.len > 0 { return image.cache[0].id() }
	if window.cache_stack.len > 0 { return window.cache_stack.last().id() }
	return none
}

pub fn (source &ImageSource) use_data(cache ?u64, bindings &ImageBindings) ImageResponse {
	return source.data(cache, bindings, true)
}

pub fn (source &ImageSource) get_data(cache ?u64, bindings &ImageBindings) ImageResponse {
	return source.data(cache, bindings, false)
}

fn (source &ImageSource) data(cache ?u64, bindings &ImageBindings, watch bool) ImageResponse {
	return match source.kind {
		.resource {
			bindings.resource_fn(&bindings.owner, &source.resource, cache, if cache != none {
				true
			} else {
				watch
			})
		}
		.custom { source.loaders[0].load_fn(&source.loaders[0].owner, &bindings.owner) }
		.render { ready(source.renders[0].clone()) }
		.image { bindings.image_fn(&bindings.owner, source.images[0].get(), watch) }
	}
}

pub fn (source &ImageSource) remove_asset(bindings &ImageBindings) {
	match source.kind {
		.resource { bindings.remove_resource_fn(&bindings.owner, &source.resource) }
		.image { bindings.remove_image_fn(&bindings.owner, source.images[0].get()) }
		else {}
	}
}

pub fn (mut image Img) request_layout(global_id ?u64, inspector_id ?u64, mut state ImgState, mut window Window) LayoutResult {
	mut layout := ImgLayoutState{}
	mut frame_index := if global_id != none { state.frame_index } else { 0 }
	mut style := window.bindings.get().effective_style_fn(&window.bindings.get().owner, &image.interaction, global_id, inspector_id)
	defer { window.bindings.get().finish_layout_fn(&window.bindings.get().owner) }
	response := image.source.use_data(image.selected_cache(window), window.bindings.get())
	mut replacement_id := ?u64(none)
	match response.status {
		.ready {
			data := response.images[0].get()
			count := data.frame_count()
			maximum := if count > 0 { count - 1 } else { 0 }
			if global_id != none {
				state.frame_index = if state.frame_index < maximum {
					state.frame_index
				} else {
					maximum
				}
				if count > 1 && !window.reduce_motion {
					if window.active {
						if previous := state.last_frame_ms {
							elapsed := window.now_ms - previous
							duration := data.delay(state.frame_index)
							if elapsed >= duration {
								state.frame_index = (state.frame_index + 1) % count
								state.last_frame_ms = window.now_ms - (elapsed - duration)
							}
						} else {
							state.last_frame_ms = window.now_ms
						}
					} else {
						state.last_frame_ms = none
					}
				} else {
					state.last_frame_ms = none
				}
				state.started_loading.clear()
				frame_index = state.frame_index
			}
			size := data.render_size(frame_index)
			if style.aspect_ratio == none { style.aspect_ratio = size.width / size.height }
			if style.width.kind == .auto {
				width := if height := style.height.absolute_pixels(window.rem_size) {
					size.width * height / size.height
				} else {
					size.width
				}
				style.width = Length{.pixels, width}
			}
			if style.height.kind == .auto {
				height := if width := style.width.absolute_pixels(window.rem_size) {
					size.height * width / size.width
				} else {
					size.height
				}
				style.height = Length{.pixels, height}
			}
			if global_id != none && count > 1 && window.active && !window.reduce_motion {
				window.bindings.get().animation_frame_fn(&window.bindings.get().owner)
			}
		}
		.failed {
			if image.style.fallback.len > 0 {
				element := image.style.fallback[0].create_fn(&image.style.fallback[0].owner)
				replacement_id = element.request_layout_fn(&element.owner, &window.bindings.get().owner)
				layout.replacement << element
			}
			if global_id != none { state.started_loading.clear() }
		}
		.pending {
			if global_id != none {
				if state.started_loading.len > 0 {
					if window.now_ms - state.started_loading[0].started_ms > loading_delay_ms && image.style.loading.len > 0 {
						element := image.style.loading[0].create_fn(&image.style.loading[0].owner)
						replacement_id = element.request_layout_fn(&element.owner, &window.bindings.get().owner)
						layout.replacement << element
					}
				} else {
					task := window.bindings.get().notify_after_fn(&window.bindings.get().owner, window.current_view, loading_delay_ms)
					state.started_loading << LoadingTask{window.now_ms, task}
				}
			}
		}
	}
	layout.frame_index = frame_index
	id := window.bindings.get().layout_fn(&window.bindings.get().owner, &style, replacement_id)
	return LayoutResult{id, layout, style}
}

pub fn (mut image Img) prepaint(global_id ?u64, inspector_id ?u64, bounds Bounds, mut layout ImgLayoutState, window &Window) ?u64 {
	hitbox := window.bindings.get().prepaint_fn(&window.bindings.get().owner, &image.interaction, global_id, inspector_id, &bounds)
	defer { window.bindings.get().finish_prepaint_fn(&window.bindings.get().owner) }
	if layout.replacement.len > 0 {
		element := &layout.replacement[0]
		element.prepaint_fn(&element.owner, &window.bindings.get().owner)
	}
	return hitbox
}

pub fn (mut image Img) paint(global_id ?u64, inspector_id ?u64, bounds Bounds, layout &ImgLayoutState, hitbox ?u64, mut window Window) {
	style := window.bindings.get().paint_style_fn(&window.bindings.get().owner, &image.interaction, global_id, inspector_id, &bounds, hitbox) or { return }
	defer { window.bindings.get().finish_paint_fn(&window.bindings.get().owner) }
	response := image.source.use_data(image.selected_cache(window), window.bindings.get())
	if response.status == .ready {
		data := response.images[0].get()
		if data.frame_count() == 0 { return }
		fitted := image.style.object_fit.get_bounds(bounds, data.size(layout.frame_index))
		command := PaintImage{bounds, fitted, style.corner_radii, layout.frame_index, image.style.grayscale}
		window.bindings.get().paint_fn(&window.bindings.get().owner, &command, data) or { window.errors << err.msg() }
	} else if layout.replacement.len > 0 {
		element := &layout.replacement[0]
		element.paint_fn(&element.owner, &window.bindings.get().owner)
	}
}

pub fn decode_image(source arc.Arc[Image], bindings &ImageBindings) !arc.Arc[RenderImage] {
	return bindings.decode_image_fn(&bindings.owner, source.get()) or { return error_other(err.msg()) }
}

fn unicode_space(value rune) bool {
	return (value >= 0x9 && value <= 0xd) || value == 0x20 || value == 0x85 || value == 0xa0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a) || value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}

fn first_line(bytes &[]u8, lossy fn (&[]u8) string) string {
	value := lossy(bytes)
	line := value.split('\n')[0]
	chars := line.runes()
	mut end := chars.len
	for end > 0 && unicode_space(chars[end - 1]) { end-- }
	return chars[..end].string()
}

pub fn load_asset(source Resource, bindings &ImageBindings) !arc.Arc[RenderImage] {
	bytes := match source.kind {
		.path {
			bindings.read_file_fn(&bindings.owner, &source.value) or { return error_io(err.msg()) }
		}
		.uri {
			response := bindings.fetch_fn(&bindings.owner, &source.value, true) or { return error_other('loading image asset from "${source.value}": ${err.msg()}') }
			if failure := response.body_error { return error_io(failure) }
			if response.status < 200 || response.status >= 300 {
				return ImageCacheError{ kind: .bad_status, uri: source.value.clone(), status: response.status, body: first_line(&response.body, bindings.lossy_utf8_fn) }
			}
			response.body.clone()
		}
		.embedded {
			data := bindings.embedded_fn(&bindings.owner, &source.value) or { EmbeddedBytes{} }
			if !data.found {
				return ImageCacheError{ kind: .asset, description: 'Embedded resource not found: ${source.value}' }
			}
			data.bytes.clone()
		}
	}
	if format := bindings.guess_format_fn(&bytes) {
		decoded := match format {
			.gif { bindings.decode_gif_fn(&bytes) or { return error_image(err.msg()) } }
			.webp { bindings.decode_webp_fn(&bytes) or { return error_image(err.msg()) } }
			else { bindings.decode_static_fn(&bytes, format) or { return error_image(err.msg()) } }
		}
		return arc.new(decoded)
	}
	return bindings.svg_fn(&bindings.owner, &bytes, 1) or { return error_other(err.msg()) }
}

pub fn (mut image StatefulImg) grayscale(value bool) { image.element.grayscale(value) }

pub fn (mut image StatefulImg) object_fit(value ObjectFit) { image.element.object_fit(value) }

pub fn (mut image StatefulImg) with_fallback(factory ElementFactory) {
	image.element.with_fallback(factory)
}

pub fn (mut image StatefulImg) with_loading(factory ElementFactory) {
	image.element.with_loading(factory)
}
