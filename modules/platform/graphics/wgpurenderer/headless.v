// SPDX-License-Identifier: Apache-2.0
module wgpurenderer

pub fn (target &HeadlessRenderTarget) size() Size {
	return Size{ width: int(target.texture.width()), height: int(target.texture.height()) }
}

// BEGIN WGPU SOURCE COMMENTS new_headless_renderer
// Source L2292: The device may be shared with earlier renderers; observe only errors raised from
// Source L2293: here on, including any while this renderer builds its pipelines.
// END WGPU SOURCE COMMENTS
pub fn new_headless_renderer(host &Host) !WgpuHeadlessRenderer {
	snapshot := host.core.get().api().new_headless_context()!
	context := adopt_context(host, snapshot)
	observed := host.core.get().api().error_generation(context.errors.id())
	atlas := new_atlas(&context)
	core := new_renderer_core(&context, atlas, context.headless_format, .opaque)
	return WgpuHeadlessRenderer{ context: context, core: core, observed_error_generation: observed }
}

pub fn (mut renderer WgpuHeadlessRenderer) ensure_render_target(size Size) ! {
	wgpu_headless_renderer_ensure_render_target_impl(mut renderer, size)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_headless_renderer_ensure_render_target_impl(mut renderer WgpuHeadlessRenderer, size Size) ! {
	if size.width <= 0 || size.height <= 0 {
		return error('invalid headless render target size: ${size}')
	}
	if u32(size.width) > renderer.core.max_texture_dimension || u32(size.height) > renderer.core.max_texture_dimension {
		return error('headless render target size ${size} exceeds maximum texture dimension ${renderer.core.max_texture_dimension}')
	}
	if renderer.render_target.len > 0 && renderer.render_target[0].size() == size { return }
	texture := make_resource(&renderer.core.res.device, TextureDescriptor{
		label:             'headless_render_target'
		width:             u32(size.width)
		height:            u32(size.height)
		format:            renderer.core.target_format
		render_attachment: true
		copy_src:          true
	}, [])
	view := texture_view(&renderer.core.res.device, &texture)
	renderer.render_target = [HeadlessRenderTarget{ texture: texture, view: view }]
}

pub fn (mut renderer WgpuHeadlessRenderer) check_gpu_errors() ! {
	wgpu_headless_renderer_check_gpu_errors_impl(mut renderer)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_headless_renderer_check_gpu_errors_impl(mut renderer WgpuHeadlessRenderer) ! {
	host := renderer.context.errors.host()
	if host.core.get().api().device_lost(renderer.context.errors.id()) {
		return error('GPU device was lost during headless rendering')
	}
	observation := host.core.get().api().observe_error(renderer.context.errors.id(), renderer.observed_error_generation)
	renderer.observed_error_generation = observation.generation
	if message := observation.message {
		return error('GPU error during headless rendering: ${message}')
	}
}

pub fn (mut renderer WgpuHeadlessRenderer) render(scene &Scene, size Size) ! {
	wgpu_headless_renderer_render_impl(mut renderer, scene, size)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_headless_renderer_render_impl(mut renderer WgpuHeadlessRenderer, scene &Scene, size Size) ! {
	renderer.check_gpu_errors()!
	renderer.ensure_render_target(size)!
	if renderer.render_target.len == 0 { return error('Headless render target was not created') }
	view := renderer.render_target[0].view.clone()
	renderer.core.render_frame(scene, &view, size, [f64(0), 0, 0, 1]!)!
}

pub struct ReadbackLayout {
pub:
	bytes_per_row        u32
	padded_bytes_per_row u32
	buffer_size          u64
}

pub fn readback_layout(width u32, height u32, maximum u64) !ReadbackLayout {
	if width > u32(0xffffffff) / 4 { return error('Headless render target row size overflowed') }
	bytes_per_row := width * 4
	if bytes_per_row > u32(0xffffffff) - 255 { return error('Headless padded row size overflowed') }
	padded := u32(next_multiple(bytes_per_row, 256))
	if height != 0 && u64(padded) > ~u64(0) / u64(height) {
		return error('Headless readback buffer size overflowed')
	}
	size := u64(padded) * u64(height)
	if size > maximum {
		return error('Headless readback buffer size ${size} exceeds maximum buffer size ${maximum}')
	}
	return ReadbackLayout{ bytes_per_row: bytes_per_row, padded_bytes_per_row: padded, buffer_size: size }
}

pub fn unpack_image(width u32, height u32, layout ReadbackLayout, mapped &[]u8, format TextureFormat) !RgbaImage {
	capacity := u64(layout.bytes_per_row) * u64(height)
	// V arrays use signed int lengths, unlike Rust's usize-indexed Vec.
	if capacity > (u64(1) << (sizeof(int) * 8 - 1)) - 1 {
		return error('Headless image size exceeds addressable memory')
	}
	mut pixels := []u8{cap: int(capacity)}
	if layout.padded_bytes_per_row != 0 {
		rows := min(u64(mapped.len) / layout.padded_bytes_per_row, height)
		for row in 0 .. int(rows) {
			start := row * int(layout.padded_bytes_per_row)
			pixels << (*mapped)[start..start + int(layout.bytes_per_row)]
		}
	}
	if format == bgra8_unorm {
		for index := 0; index + 3 < pixels.len; index += 4 {
			first := pixels[index]
			pixels[index] = pixels[index + 2]
			pixels[index + 2] = first
		}
	}
	if u64(pixels.len) != capacity {
		return error('Failed to create image from headless pixel data')
	}
	return RgbaImage{ width: width, height: height, pixels: pixels }
}

// BEGIN WGPU SOURCE COMMENTS WgpuHeadlessRenderer.read_image
// Source L2382: Copies the current render target back to the CPU. Dimensions come from the
// Source L2383: target texture itself, so the copy can never disagree with what was rendered.
// END WGPU SOURCE COMMENTS
pub fn (mut renderer WgpuHeadlessRenderer) read_image() !RgbaImage {
	return wgpu_headless_renderer_read_image_impl(mut renderer)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_headless_renderer_read_image_impl(mut renderer WgpuHeadlessRenderer) !RgbaImage {
	if renderer.render_target.len == 0 { return error('Headless render target was not created') }
	width := renderer.render_target[0].texture.width()
	height := renderer.render_target[0].texture.height()
	layout := readback_layout(width, height, renderer.context.limits.max_buffer_size)!
	buffer := make_resource(&renderer.core.res.device, BufferDescriptor{
		label:    'headless_readback_buffer'
		size:     layout.buffer_size
		copy_dst: true
		map_read: true
	}, [])
	encoder := make_resource(&renderer.core.res.device, EncoderDescriptor{ label: 'headless_readback_encoder' }, [])
	host := renderer.core.res.device.host()
	host.core.get().api().copy_texture_to_buffer(encoder.id(), renderer.render_target[0].texture.id(), buffer.id(), width, height, layout.padded_bytes_per_row)
	submission := host.core.get().api().submit(renderer.core.res.queue.id(), encoder.id())
	ticket_id := host.core.get().api().start_mapping(buffer.id())
	// The callback/channel ticket owns the buffer through completion or cancellation.
	ticket := Resource{ core: new_mapping_ticket(&host, ticket_id, &buffer) }
	host.core.get().api().poll(renderer.core.res.device.id(), submission, 30) or { return error('Failed to wait for headless rendering: ${err}') }
	mapping_result := host.core.get().api().await_mapping(ticket.id(), 30) or { return error('Failed to receive headless mapping result: ${err}') }
	if message := mapping_result.map_error {
		return error('Failed to map headless readback buffer: ${message}')
	}
	renderer.check_gpu_errors()!
	// The native adapter snapshots the borrowed range and drops its map guard
	// before returning. No borrowed native view can survive the subsequent unmap.
	mapped := host.core.get().api().mapped_bytes(buffer.id())!
	image := unpack_image(width, height, layout, &mapped, renderer.core.target_format) or {
		host.core.get().api().unmap(buffer.id())
		return err
	}
	host.core.get().api().unmap(buffer.id())
	return image
}

pub fn (mut renderer WgpuHeadlessRenderer) render_scene_to_image(scene &Scene, size Size) !RgbaImage {
	return wgpu_headless_renderer_render_scene_to_image_impl(mut renderer, scene, size)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_headless_renderer_render_scene_to_image_impl(mut renderer WgpuHeadlessRenderer, scene &Scene, size Size) !RgbaImage {
	renderer.render(scene, size)!
	return renderer.read_image()
}

pub fn (mut renderer WgpuHeadlessRenderer) render_scene(scene &Scene, size Size) ! {
	wgpu_headless_renderer_render_scene_impl(mut renderer, scene, size)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_headless_renderer_render_scene_impl(mut renderer WgpuHeadlessRenderer, scene &Scene, size Size) ! {
	renderer.render(scene, size)!
}

pub fn (renderer &WgpuHeadlessRenderer) sprite_atlas() Resource {
	return renderer.core.atlas.clone()
}
