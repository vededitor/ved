module metalrenderer

import math
import sync.arc

pub fn (mut renderer MetalRenderer) render_to_image(scene &Scene) !Image {
	if renderer.layer_owner.len == 0 {
		return error('render_to_image requires a layer-backed renderer')
	}
	size := renderer.call(NativeCall{ op: .layer_size, target: renderer.layer_ptr() })!.float_size
	return renderer.render_offscreen(scene, Size{ width: int(math.ceil(size.width)), height: int(math.ceil(size.height)) })
}

pub fn (mut renderer MetalRenderer) render_scene_to_image(scene &Scene, size Size) !Image {
	if size.width <= 0 || size.height <= 0 {
		return error('Invalid size for render_scene_to_image: ${size}')
	}
	pool := renderer.call(NativeCall{ op: .autorelease_pool_begin })!.count
	defer { _ := renderer.call(NativeCall{ op: .autorelease_pool_end, target: pool }) or { NativeReply{} } }
	return renderer.render_offscreen(scene, size)
}

fn (mut renderer MetalRenderer) render_offscreen(scene &Scene, size Size) !Image {
	if size.width <= 0 || size.height <= 0 {
		return error('Invalid size for render_offscreen: ${size}')
	}
	shared_storage := renderer.backend.get().platform == .ios || renderer.is_apple_gpu
	descriptor := TextureDescriptor{ size: size, format: .bgra8_unorm, render_target: true, shader_read: true, storage: if shared_storage {
		.shared
	} else {
		.managed
	} }
	texture := renderer.handle(NativeCall{ op: .new_texture, target: renderer.device.get().id(), texture: descriptor }) or { return error('allocating offscreen render target: ${err}') }
	defer { drop_owned(texture) }
	command := renderer.render_frame(scene, texture.get().id(), size)!
	defer { drop_owned(command) }
	if !shared_storage {
		blit := renderer.handle(NativeCall{ op: .new_blit_encoder, target: command.get().id() }) or { return error('creating blit command encoder: ${err}') }
		defer { drop_owned(blit) }
		_ := renderer.call(NativeCall{ op: .synchronize_resource, target: blit.get().id(), other: texture.get().id() })!
		_ := renderer.call(NativeCall{ op: .end_encoding, target: blit.get().id() })!
	}
	_ := renderer.call(NativeCall{ op: .commit, target: command.get().id() })!
	_ := renderer.call(NativeCall{ op: .wait_completed, target: command.get().id() })!
	return read_texture_to_image(&renderer.backend, texture.get().id())
}

pub fn (mut renderer MetalRenderer) render_scene(scene &Scene, size Size) ! {
	if size.width <= 0 || size.height <= 0 {
		return error('Invalid size for render_scene: ${size}')
	}
	pool := renderer.call(NativeCall{ op: .autorelease_pool_begin })!.count
	defer { _ := renderer.call(NativeCall{ op: .autorelease_pool_end, target: pool }) or { NativeReply{} } }
	renderer.render_cached_target(scene, size)!
}

fn (mut renderer MetalRenderer) render_cached_target(scene &Scene, size Size) ! {
	needs_target := renderer.headless_target.len == 0 || renderer.call(NativeCall{ op: .texture_size, target: renderer.headless_target[0].get().id() })!.size != size
	if needs_target {
		descriptor := TextureDescriptor{ size: size, format: .bgra8_unorm, render_target: true, shader_read: true, storage: .private_storage }
		texture := renderer.handle(NativeCall{ op: .new_texture, target: renderer.device.get().id(), texture: descriptor }) or { return error('allocating headless render target: ${err}') }
		for renderer.headless_target.len > 0 {
			old := renderer.headless_target.pop()
			drop_owned(old)
		}
		renderer.headless_target << texture
	}
	if renderer.headless_target.len == 0 { return error('retrieving headless render target') }
	texture := renderer.headless_target[0].clone()
	defer { drop_owned(texture) }
	command := renderer.render_frame(scene, texture.get().id(), size)!
	defer { drop_owned(command) }
	_ := renderer.call(NativeCall{ op: .commit, target: command.get().id() })!
}

fn read_texture_to_image(backend &arc.Arc[metalrenderer.Backend], texture u64) !Image {
	size := native_call(backend, NativeCall{ op: .texture_size, target: texture })!.size
	if size.width < 0 || size.height < 0 || u64(size.width) * u64(size.height) > u64(max_int) / 4 {
		return error('creating RGBA image from pixel data: invalid dimensions')
	}
	row := u64(size.width) * 4
	reply := native_call(backend, NativeCall{ op: .read_texture, target: texture, size: size, bytes_per_row: row, count: u64(size.height) * row })!
	defer { drop_owned(reply) }
	if reply.bytes.len != size.height * int(row) {
		return error('creating RGBA image from pixel data: invalid byte count')
	}
	mut pixels := reply.bytes.clone()
	for index := 0; index + 3 < pixels.len; index += 4 {
		blue := pixels[index]
		pixels[index] = pixels[index + 2]
		pixels[index + 2] = blue
	}
	return Image{ size: size, pixels: pixels }
}

pub fn new_metal_headless_renderer(backend Backend) !MetalHeadlessRenderer {
	return MetalHeadlessRenderer{ renderer: new_headless(backend, new_context())! }
}

pub fn (mut headless MetalHeadlessRenderer) render_scene(scene &Scene, size Size) ! {
	headless.renderer.render_scene(scene, size)!
}

pub fn (mut headless MetalHeadlessRenderer) render_scene_to_image(scene &Scene, size Size) !Image {
	return headless.renderer.render_scene_to_image(scene, size)
}

pub fn (headless &MetalHeadlessRenderer) sprite_atlas() arc.Arc[metalrenderer.NativeHandle] {
	return headless.renderer.atlas.clone()
}
