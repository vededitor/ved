// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import math
import sync.arc

// The Rust binding takes a slice containing one Option. A missing object
// still clears that native slot, whereas an empty slice binds no slots.
fn optional_binding_ids(handles &[]arc.Arc[directxrenderer.NativeHandle]) []u64 {
	if handles.len == 0 { return [u64(0)] }
	return ids(handles)
}

fn create_constant_buffer(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, size u32) ![]arc.Arc[directxrenderer.NativeHandle] {
	if size == 0 || size % 16 != 0 {
		return error('constant buffer size must be a nonzero multiple of 16')
	}
	return native_optional(backend, NativeCall{ op: .create_buffer, target: device.id(), buffer: BufferDescriptor{ byte_width: size, constant_buffer: true } })
}

fn create_buffer(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, element_size u64, count u64) !arc.Arc[directxrenderer.NativeHandle] {
	if element_size != 0 && count > u64(0xffffffff) / element_size {
		return error('structured buffer size overflows u32')
	}
	if element_size > u64(0xffffffff) { return error('structured buffer stride overflows u32') }
	desc := BufferDescriptor{ byte_width: u32(element_size * count), shader_resource: true, structured: true, stride: u32(element_size) }
	return native_handle(backend, NativeCall{ op: .create_buffer, target: device.id(), buffer: desc })
}

fn create_buffer_view(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, buffer &NativeHandle) ![]arc.Arc[directxrenderer.NativeHandle] {
	return native_optional(backend, NativeCall{ op: .create_buffer_view, target: device.id(), other: buffer.id() })
}

fn update_buffer(backend &arc.Arc[directxrenderer.Backend], context &NativeHandle, buffer_id u64, bytes &[]u8) ! {
	_ := native_call(backend, NativeCall{ op: .map_write, target: context.id(), other: buffer_id, write_mode_discard: true })!
	defer {
		_ := native_call(backend, NativeCall{ op: .unmap, target: context.id(), other: buffer_id }) or { NativeReply{} }
	}
	_ := native_call(backend, NativeCall{ op: .write_mapped, target: context.id(), other: buffer_id, bytes: bytes.clone(), count: u64(bytes.len) })!
}

fn append_u32(mut bytes []u8, value u32) {
	bytes << u8(value)
	bytes << u8(value >> 8)
	bytes << u8(value >> 16)
	bytes << u8(value >> 24)
}

fn update_batch_start(backend &arc.Arc[directxrenderer.Backend], context &NativeHandle, buffer_id u64, first u32) ! {
	mut bytes := []u8{cap: 16}
	append_u32(mut bytes, first)
	for _ in 0 .. 3 { append_u32(mut bytes, 0) }
	update_buffer(backend, context, buffer_id, &bytes)!
}

fn global_params_bytes(info FontInfo, viewport Viewport, depth_scale f32) []u8 {
	mut bytes := []u8{cap: 48}
	for value in info.gamma_ratios { append_u32(mut bytes, math.f32_bits(value)) }
	for value in [viewport.width, viewport.height, info.grayscale_enhanced_contrast,
		info.subpixel_enhanced_contrast] {
		append_u32(mut bytes, math.f32_bits(value))
	}
	append_u32(mut bytes, if info.is_bgr { u32(1) } else { u32(0) })
	append_u32(mut bytes, math.f32_bits(depth_scale))
	append_u32(mut bytes, 0)
	append_u32(mut bytes, 0)
	return bytes
}

pub fn new_structured_buffer(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, label string, stride u64, capacity u64) !StructuredBuffer {
	buffer := create_buffer(backend, device, stride, capacity)!
	view := create_buffer_view(backend, device, buffer.get())!
	return StructuredBuffer{ label: label, stride: stride, buffer: buffer, capacity: capacity, view: view }
}

pub fn (buffer &StructuredBuffer) capacity() u64 { return buffer.capacity }

pub fn (buffer &'a StructuredBuffer) label['a]() &'a string { return &buffer.label }

pub fn (mut buffer StructuredBuffer) ensure_capacity(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, len u64) ! {
	if buffer.capacity >= len { return }
	element_size := if buffer.stride == 0 { u64(1) } else { buffer.stride }
	if len > max_instance_buffer_size / element_size {
		return error(buffer.label + ' buffer needs ' + len.str() + ' elements of ' + element_size.str() + ' bytes, above the maximum of ' + max_instance_buffer_size.str() + ' bytes')
	}
	mut next := u64(1)
	for next < len { next *= 2 }
	maximum := max_instance_buffer_size / element_size
	if next > maximum { next = maximum }
	native_log(backend, .debug_level, 'Updating ' + buffer.label + ' buffer size from ' + buffer.capacity.str() + ' to ' + next.str())
	replacement := create_buffer(backend, device, buffer.stride, next)!
	defer { drop_owned(replacement) }
	view := create_buffer_view(backend, device, replacement.get())!
	buffer.buffer = replacement.clone()
	buffer.view = view
	buffer.capacity = next
}

pub fn (mut buffer StructuredBuffer) write(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, context &NativeHandle, data &InstanceArray) ! {
	if data.stride != buffer.stride || data.stride == 0 || u64(data.bytes.len) % data.stride != 0 {
		return error('invalid packed instance layout for ' + buffer.label)
	}
	buffer.ensure_capacity(backend, device, u64(data.len()))!
	update_buffer(backend, context, buffer.buffer.get().id(), &data.bytes)!
}
