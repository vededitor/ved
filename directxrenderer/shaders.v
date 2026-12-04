// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import sync.arc

pub struct RawShaderBytes implements Owned, Drop {
	bytes []u8
	blob  []arc.Arc[directxrenderer.NativeHandle]
mut:
	released bool
}

// A concrete destructor keeps the byte borrow tied to this owner and releases
// both its owned byte storage and any retained native compilation blob.
fn release_shader_bytes(mut values []u8) { drop_owned(values) }

fn release_shader_blobs(mut values []arc.Arc[directxrenderer.NativeHandle]) { drop_owned(values) }

@[markused]
fn (mut shader RawShaderBytes) drop() {
	if shader.released { return }
	shader.released = true
	mut bytes := unsafe { &shader.bytes }
	release_shader_bytes(mut bytes)
	mut blob := unsafe { &shader.blob }
	release_shader_blobs(mut blob)
}

pub fn (module_id ShaderModule) as_str() string {
	return match module_id {
		.quad { 'quad' }
		.opaque_quad { 'opaque_quad' }
		.shadow { 'shadow' }
		.underline { 'underline' }
		.path_tile { 'path_tile' }
		.monochrome_sprite { 'monochrome_sprite' }
		.subpixel_sprite { 'subpixel_sprite' }
		.polychrome_sprite { 'polychrome_sprite' }
	}
}

pub fn new_shader_bytes(backend &arc.Arc[directxrenderer.Backend], module_id ShaderModule, target ShaderTarget) !RawShaderBytes {
	if !backend.get().debug { return shader_from_bytes(backend, module_id, target) }
	blob := build_shader_blob(backend, module_id, target)!
	reply := native_call(backend, NativeCall{ op: .shader_blob_bytes, target: blob.get().id() })!
	defer { drop_owned(reply) }
	return RawShaderBytes{ bytes: reply.bytes.clone(), blob: [blob] }
}

pub fn (shader &'a RawShaderBytes) as_bytes['a]() &'a []u8 { return &shader.bytes }

fn shader_from_bytes(backend &arc.Arc[directxrenderer.Backend], module_id ShaderModule, target ShaderTarget) !RawShaderBytes {
	// Generated release bytecode is an imported build product. The exact
	// module/target pair selects its original shader instead of a fallback.
	data := backend.get().shader_bytes(&backend.get().resource, module_id, target)!
	return RawShaderBytes{ bytes: data.bytes.clone() }
}

fn build_shader_blob(backend &arc.Arc[directxrenderer.Backend], module_id ShaderModule, target ShaderTarget) !arc.Arc[directxrenderer.NativeHandle] {
	entry := module_id.as_str() + '_' + if target == .vertex { 'vertex' } else { 'fragment' } + '\x00'
	profile := if target == .vertex { 'vs_4_1\x00' } else { 'ps_4_1\x00' }
	path := native_call(backend, NativeCall{ op: .canonicalize_shader_path, text: backend.get().shader_directory + '/shaders.hlsl' })!
	defer { drop_owned(path) }
	// The adapter provides D3D_COMPILE_STANDARD_FILE_INCLUDE, preserving the
	// source's special include-handler value without forging a V owner.
	reply := native_call(backend, NativeCall{ op: .compile_shader, text: path.text.clone(), entry: entry, profile: profile, flags: 5, boolean: true })!
	defer { drop_owned(reply) }
	if reply.compile_failed {
		if reply.error_blob.len == 0 { return error(reply.text) }
		native_log(backend, .error, 'Shader compile error: ' + reply.text)
		return error('Compile error: ' + reply.text)
	}
	return reply.handle() or { return error('shader compiler returned no bytecode blob') }
}

fn create_vertex_shader(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, bytes &[]u8) !arc.Arc[directxrenderer.NativeHandle] {
	return native_handle(backend, NativeCall{ op: .create_vertex_shader, target: device.id(), bytes: bytes.clone() })
}

fn create_fragment_shader(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, bytes &[]u8) !arc.Arc[directxrenderer.NativeHandle] {
	return native_handle(backend, NativeCall{ op: .create_fragment_shader, target: device.id(), bytes: bytes.clone() })
}
