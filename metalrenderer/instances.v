module metalrenderer

import math
import sync.arc

fn default_instance_buffer_pool() InstanceBufferPool { return InstanceBufferPool{} }

fn (mut pool InstanceBufferPool) reset(size u64) {
	pool.buffer_size = size
	for pool.buffers.len > 0 {
		buffer := pool.buffers.pop()
		drop_owned(buffer)
	}
}

fn (mut pool InstanceBufferPool) acquire(backend &arc.Arc[metalrenderer.Backend], device &NativeHandle, unified bool) !InstanceBuffer {
	if pool.buffers.len > 0 { return pool.buffers.pop() }
	buffer := native_handle(backend, NativeCall{ op: .new_buffer, target: device.id(), count: pool.buffer_size, storage: if unified {
		.shared
	} else {
		.managed
	}, write_combined: unified }) or { return error('allocating ${pool.buffer_size}-byte instance buffer: ${err}') }
	return InstanceBuffer{ metal_buffer: buffer, size: pool.buffer_size }
}

fn (mut pool InstanceBufferPool) release(buffer InstanceBuffer) {
	if buffer.size == pool.buffer_size {
		pool.buffers << buffer
	} else {
		drop_owned(buffer)
	}
}

fn new_instance_writer(backend &arc.Arc[metalrenderer.Backend], device &arc.Arc[metalrenderer.NativeHandle], pool &Context, unified bool) !InstanceBufferWriter {
	mut guard := pool.owner.get().borrow_mut()
	buffer := guard.data.acquire(backend, device.get(), unified) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return InstanceBufferWriter{ device: device.clone(), pool: pool.clone(), backend: backend.clone(), unified_memory: unified, current: [buffer] }
}

fn next_power_of_two(value u64) u64 {
	mut power := u64(1)
	for power < value { power *= 2 }
	return power
}

pub fn aligned_instance_offset(offset u64) u64 {
	return (offset + instance_buffer_alignment - 1) & ~(instance_buffer_alignment - 1)
}

fn (mut writer InstanceBufferWriter) allocate(stride u64, count u64) !InstanceBinding {
	if writer.current.len == 0 { return error('instance writer has already finished') }
	if stride != 0 && count > max_instance_buffer_size / stride {
		return error('instance buffer needs more than the maximum of ${max_instance_buffer_size} bytes')
	}
	size := stride * count
	mut offset := aligned_instance_offset(writer.offset)
	if offset + size > writer.current[0].size {
		writer.grow(size)!
		offset = 0
	}
	writer.offset = offset + size
	return InstanceBinding{ buffer: writer.current[0].metal_buffer.clone(), offset: offset }
}

fn (mut writer InstanceBufferWriter) write(values &InstanceArray) !InstanceBinding {
	if values.stride == 0 || u64(values.bytes.len) % values.stride != 0 {
		return error('invalid packed instance array stride or byte length')
	}
	binding := writer.allocate(values.stride, u64(values.len()))!
	if values.bytes.len > 0 {
		_ := native_call(&writer.backend, NativeCall{ op: .write_buffer, target: binding.buffer.get().id(), offset: binding.offset, bytes: values.bytes.clone() })!
	}
	return binding
}

fn append_u32(mut bytes []u8, value u32) {
	bytes << u8(value)
	bytes << u8(value >> 8)
	bytes << u8(value >> 16)
	bytes << u8(value >> 24)
}

fn surface_bounds_bytes(value SurfaceBounds) []u8 {
	mut bytes := []u8{cap: 32}
	for number in [value.bounds.origin.x, value.bounds.origin.y, value.bounds.size.width,
		value.bounds.size.height, value.content_mask.bounds.origin.x,
		value.content_mask.bounds.origin.y, value.content_mask.bounds.size.width,
		value.content_mask.bounds.size.height] {
		append_u32(mut bytes, math.f32_bits(number))
	}
	return bytes
}

fn (mut writer InstanceBufferWriter) write_iter(values &[]SurfaceBounds) !InstanceBinding {
	binding := writer.allocate(32, u64(values.len))!
	for index in 0 .. values.len {
		_ := native_call(&writer.backend, NativeCall{ op: .write_buffer, target: binding.buffer.get().id(), offset: binding.offset + u64(index) * 32, bytes: surface_bounds_bytes((*values)[index]) })!
	}
	return binding
}

fn (mut writer InstanceBufferWriter) grow(required u64) ! {
	if required > max_instance_buffer_size {
		return error('instance buffer needs ${required} bytes, above the maximum of ${max_instance_buffer_size}')
	}
	mut guard := writer.pool.owner.get().borrow_mut()
	doubled := guard.data.buffer_size * 2
	power := next_power_of_two(required)
	mut size := if doubled > power { doubled } else { power }
	if size > max_instance_buffer_size { size = max_instance_buffer_size }
	if size < required {
		drop_owned(guard)
		return error('instance buffer needs ${required} bytes, above the maximum of ${max_instance_buffer_size}')
	}
	if size <= writer.current[0].size {
		drop_owned(guard)
		return error('frame instance data exceeds the ${max_instance_buffer_size}-byte maximum')
	}
	if size != guard.data.buffer_size {
		native_log(&writer.backend, .info, 'increased instance buffer size to ${size}')
		guard.data.reset(size)
	}
	buffer := guard.data.acquire(&writer.backend, writer.device.get(), writer.unified_memory) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	filled := writer.current.pop()
	writer.current << buffer
	writer.filled << FilledBuffer{ buffer: filled, written: writer.offset }
	writer.offset = 0
}

fn (mut writer InstanceBufferWriter) finish() !InstanceBuffer {
	if writer.current.len == 0 { return error('instance writer has already finished') }
	if !writer.unified_memory {
		for index in 0 .. writer.filled.len {
			if writer.filled[index].written == 0 { continue }
			_ := native_call(&writer.backend, NativeCall{ op: .did_modify_range, target: writer.filled[index].buffer.metal_buffer.get().id(), count: writer.filled[index].written })!
		}
		if writer.offset > 0 {
			_ := native_call(&writer.backend, NativeCall{ op: .did_modify_range, target: writer.current[0].metal_buffer.get().id(), count: writer.offset })!
		}
	}
	for writer.filled.len > 0 {
		old := writer.filled.pop()
		drop_owned(old)
	}
	return writer.current.pop()
}

fn write_instances(scene &Scene, mut writer InstanceBufferWriter) !InstanceBindings {
	mut paths := PathArrays{}
	for index in 0 .. scene.paths.len {
		writer.backend.get().append_path(&writer.backend.get().resource, &scene.paths[index], mut paths)!
	}
	quads := writer.write(&scene.quads)!
	tiles := writer.write(&paths.tiles)!
	curves := writer.write(&paths.curves)!
	paints := writer.write(&paths.paints)!
	shadows := writer.write(&scene.shadows)!
	underlines := writer.write(&scene.underlines)!
	monochrome := writer.write(&scene.monochrome_sprites)!
	polychrome := writer.write(&scene.polychrome_sprites)!
	mut surfaces := []SurfaceBounds{cap: scene.surfaces.len}
	for index in 0 .. scene.surfaces.len {
		surfaces << SurfaceBounds{ bounds: scene.surfaces[index].bounds, content_mask: scene.surfaces[index].content_mask }
	}
	surface_binding := writer.write_iter(&surfaces)!
	mut views := []SurfaceBounds{cap: scene.native_views.len}
	for view in scene.native_views {
		views << SurfaceBounds{ bounds: view.bounds, content_mask: view.content_mask }
	}
	view_binding := writer.write_iter(&views)!
	return InstanceBindings{ quads: quads, path_tiles: tiles, path_curves: curves, path_paints: paints, shadows: shadows, underlines: underlines, monochrome_sprites: monochrome, polychrome_sprites: polychrome, surfaces: surface_binding, native_views: view_binding }
}
