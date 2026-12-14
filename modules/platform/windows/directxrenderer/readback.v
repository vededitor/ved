// SPDX-License-Identifier: Apache-2.0
module directxrenderer

pub fn (mut renderer DirectXRenderer) render_to_image(scene &Scene, background BackgroundAppearance) !Image {
	if renderer.skip_draws {
		return error('render_to_image unavailable while recovering from a lost device')
	}
	renderer.render(scene, background)!
	devices := renderer.devices_ref()!
	resources := renderer.resources_ref()!
	target := required_id(&resources.render_target, 'render target')!
	reply := native_call(&renderer.backend, NativeCall{ op: .texture_description, target: target })!
	defer { drop_owned(reply) }
	desc := TextureDescriptor{
		...reply.texture
		usage:              .staging
		bind_depth_stencil: false
		bind_render_target: false
		cpu_read:           true
		cpu_write:          false
		misc_flags:         0
		mip_levels:         1
		array_size:         1
		sample_count:       1
		sample_quality:     0
	}
	staging := native_handle(&renderer.backend, NativeCall{ op: .create_staging_texture, target: devices.device.get().id(), texture: desc }) or { return error('creating staging texture: ' + err.msg()) }
	defer { drop_owned(staging) }
	context := devices.device_context.get()
	_ := native_call(&renderer.backend, NativeCall{ op: .copy_resource, target: context.id(), other: staging.get().id(), third: target })!
	mapped := native_call(&renderer.backend, NativeCall{ op: .map_read, target: context.id(), other: staging.get().id(), index: 0 })!
	defer { drop_owned(mapped) }
	defer {
		_ := native_call(&renderer.backend, NativeCall{ op: .unmap, target: context.id(), other: staging.get().id() }) or { NativeReply{} }
	}
	row_bytes := u64(desc.width) * 4
	total := row_bytes * u64(desc.height)
	if total > u64(0x7fffffff) || mapped.row_pitch < row_bytes || (desc.height > 0 && mapped.row_pitch > u64(mapped.bytes.len) / u64(desc.height)) {
		return error('invalid staging texture dimensions or row pitch')
	}
	mut pixels := []u8{len: int(total)}
	for row in 0 .. int(desc.height) {
		for column in 0 .. int(row_bytes) {
			pixels[row * int(row_bytes) + column] = mapped.bytes[int(u64(row) * mapped.row_pitch) + column]
		}
	}
	for offset := 0; offset < pixels.len; offset += 4 {
		blue := pixels[offset]
		pixels[offset] = pixels[offset + 2]
		pixels[offset + 2] = blue
	}
	return Image{ width: desc.width, height: desc.height, pixels: pixels }
}
