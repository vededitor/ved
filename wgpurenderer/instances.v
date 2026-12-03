// SPDX-License-Identifier: Apache-2.0
module wgpurenderer

pub fn instance_bytes(instances &InstanceArray) &[]u8 { return &instances.bytes }

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.instance_allocation_layout
// Source L156: Where one array of instance data was written this frame.
// Source L1761: The alignment of an allocation of `byte_len` bytes of `stride`-sized
// Source L1762: records, and the bytes it takes up from that aligned offset.
// Source L1764: wgpu rejects zero-sized bindings, so empty primitive arrays still
// Source L1765: reserve the 16-byte minimum.
// Source L1768: The texture transport has no binding offset: the shader indexes
// Source L1769: the instance texture absolutely, so each allocation must start on
// Source L1770: a whole instance (a stride multiple) and a whole texel, and must
// Source L1771: end on a texel boundary so the zero padding of its final partial
// Source L1772: texel cannot overlap the next allocation.
// END WGPU SOURCE COMMENTS
pub fn (core &WgpuRendererCore) instance_allocation_layout(stride u64, byte_len u64) (u64, u64) {
	size := max(byte_len, u64(16))
	if core.uses_texture_instance_data {
		return least_common_multiple(core.instance_data_alignment, stride), next_multiple(size, instance_texture_texel_size)
	}
	return max(core.instance_data_alignment, u64(1)), size
}

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.instance_allocation_bound
// Source L1782: The most space `instances` can take up, including alignment padding.
// END WGPU SOURCE COMMENTS
pub fn (core &WgpuRendererCore) instance_allocation_bound(instances &InstanceArray) u64 {
	alignment, size := core.instance_allocation_layout(max(instances.stride, u64(1)), u64(instances.bytes.len))
	return alignment + size
}

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.reserve_instance_data
// Source L1790: Grows the instance data up front if `size` more bytes won't fit, so the
// Source L1791: allocations that follow land in the same buffer or texture.
// END WGPU SOURCE COMMENTS
pub fn (mut core WgpuRendererCore) reserve_instance_data(mut cursor InstanceCursor, size u64) ! {
	wgpu_renderer_core_reserve_instance_data_impl(mut core, mut cursor, size)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_reserve_instance_data_impl(mut core WgpuRendererCore, mut cursor InstanceCursor, size u64) ! {
	if cursor.offset + size > core.instance_data_capacity {
		core.grow_instance_data(size)!
		cursor.offset = 0
	}
}

pub fn (mut core WgpuRendererCore) write_instance_data(mut cursor InstanceCursor, instances &InstanceArray) !InstanceAllocation {
	return wgpu_renderer_core_write_instance_data_impl(mut core, mut cursor, instances)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_write_instance_data_impl(mut core WgpuRendererCore, mut cursor InstanceCursor, instances &InstanceArray) !InstanceAllocation {
	data := instance_bytes(instances)
	stride := max(instances.stride, u64(1))
	alignment, size := core.instance_allocation_layout(stride, u64(data.len))
	mut offset := next_multiple(cursor.offset, alignment)
	if offset + size > core.instance_data_capacity {
		core.grow_instance_data(size)!
		offset = 0
	}
	cursor.offset = offset + size
	mut first := u32(0)
	if core.uses_texture_instance_data {
		index := offset / stride
		if index > 0xffffffff { return error('instance index exceeds u32 range') }
		first = u32(index)
	}
	if data.len > 0 {
		if core.res.instance_data.transport == .storage {
			host := core.res.queue.host()
			host.core.get().api().write_buffer(core.res.queue.id(), core.res.instance_data.resource.id(), offset, data)
		} else {
			write_instance_texture(&core.res, offset, data)
		}
	}
	return InstanceAllocation{ offset: offset, size: max(u64(data.len), u64(16)), first_instance: first }
}

pub fn (core &WgpuRendererCore) instance_binding_resource(allocation &InstanceAllocation, binding u32) BindingResource {
	if core.res.instance_data.transport == .storage {
		return BindingResource{ binding: binding, kind: .storage_buffer, id: core.res.instance_data.resource.id(), offset: allocation.offset, size: allocation.size }
	}
	return BindingResource{ binding: binding, kind: .uint_texture, id: core.res.instance_data.view[0].id() }
}

fn (core &WgpuRendererCore) instance_dependency() Resource {
	return if core.res.instance_data.transport == .storage {
		core.res.instance_data.resource.clone()
	} else {
		core.res.instance_data.view[0].clone()
	}
}

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.write_instance_binding
// Source L139: One frame allocation of instance data, ready to bind.
// Source L142: Index of the allocation's first instance within the bound data. Always
// Source L143: zero on the storage-buffer path, where the binding offset already
// Source L144: positions the array; on the texture path the shader indexes the
// Source L145: shared instance texture absolutely, so draws must offset their
// Source L146: instance (or vertex) ranges by this value.
// END WGPU SOURCE COMMENTS
pub fn (mut core WgpuRendererCore) write_instance_binding(label string, mut cursor InstanceCursor, instances &InstanceArray) !InstanceBinding {
	return wgpu_renderer_core_write_instance_binding_impl(mut core, label, mut cursor, instances)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_write_instance_binding_impl(mut core WgpuRendererCore, label string, mut cursor InstanceCursor, instances &InstanceArray) !InstanceBinding {
	allocation := core.write_instance_data(mut cursor, instances)!
	binding := make_resource(&core.res.device, BindGroupDescriptor{
		label:   label
		layout:  core.res.bind_group_layouts.instances.id()
		entries: [core.instance_binding_resource(&allocation, 0)]
	},
		[core.instance_dependency(), core.res.bind_group_layouts.instances.clone()])
	return InstanceBinding{ bind_group: binding, first_instance: allocation.first_instance }
}

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.write_path_tiles
// Source L1888: All three arrays are bound together, so they must not be split by a
// Source L1889: grow partway through.
// END WGPU SOURCE COMMENTS
pub fn (mut core WgpuRendererCore) write_path_tiles(scene &Scene, mut cursor InstanceCursor) !PathTileBinding {
	return wgpu_renderer_core_write_path_tiles_impl(mut core, scene, mut cursor)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_write_path_tiles_impl(mut core WgpuRendererCore, scene &Scene, mut cursor InstanceCursor) !PathTileBinding {
	mut arrays := PathArrays{ paints: InstanceArray{ stride: 112 }, curves: InstanceArray{ stride: 40 }, tiles: InstanceArray{ stride: 56 } }
	host := core.res.device.host()
	for path in scene.paths { host.core.get().api().append_path(path.id, mut arrays) }
	reserved := core.instance_allocation_bound(&arrays.paints) + core.instance_allocation_bound(&arrays.curves) + core.instance_allocation_bound(&arrays.tiles)
	core.reserve_instance_data(mut cursor, reserved)!
	paints := core.write_instance_data(mut cursor, &arrays.paints)!
	curves := core.write_instance_data(mut cursor, &arrays.curves)!
	tiles := core.write_instance_data(mut cursor, &arrays.tiles)!
	mut entries := [core.instance_binding_resource(&tiles, 0)]
	if !core.uses_texture_instance_data {
		entries << core.instance_binding_resource(&curves, 1)
		entries << core.instance_binding_resource(&paints, 2)
	}
	binding := make_resource(&core.res.device, BindGroupDescriptor{
		label:   'path_tiles_bind_group'
		layout:  core.res.bind_group_layouts.path_tiles.id()
		entries: entries
	},
		[core.instance_dependency(), core.res.bind_group_layouts.path_tiles.clone()])
	return PathTileBinding{
		tiles:      InstanceBinding{ bind_group: binding, first_instance: tiles.first_instance }
		paint_base: paints.first_instance
		curve_base: curves.first_instance
	}
}

// BEGIN WGPU SOURCE COMMENTS write_instance_texture
// Source L1959: The capacity check in write_instance_binding should make this
// Source L1960: unreachable. Truncating silently would leave stale bytes in the
// Source L1961: texture and draw garbage for the remaining instances.
// END WGPU SOURCE COMMENTS
pub fn write_instance_texture(resources &WgpuResources, offset u64, data &[]u8) {
	if resources.instance_data.transport != .texture { return }
	texture := &resources.instance_data
	host := resources.queue.host()
	mut byte_offset := 0
	mut texel_offset := offset / instance_texture_texel_size
	for byte_offset < data.len {
		x := u32(texel_offset % texture.width)
		y := u32(texel_offset / texture.width)
		if y >= texture.height {
			$if !prod {
				assert false, 'instance texture write out of bounds'
			}
			resources.queue.log('error', 'instance texture write out of bounds; dropping ${data.len - byte_offset} bytes of instance data')
			return
		}
		remaining := data.len - byte_offset
		texels := min(u64(remaining) / instance_texture_texel_size, u64(texture.width - x))
		if texels > 0 {
			count := int(texels * instance_texture_texel_size)
			part := &(*data)[byte_offset..byte_offset + count]
			host.core.get().api().write_texture(resources.queue.id(), texture.resource.id(), x, y, u32(texels), part, u32(count))
			byte_offset += count
			texel_offset += texels
			continue
		}
		mut final_texel := []u8{len: 16}
		for index in 0 .. remaining { final_texel[index] = (*data)[byte_offset + index] }
		host.core.get().api().write_texture(resources.queue.id(), texture.resource.id(), x, y, 1, &final_texel, 16)
		break
	}
}

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.grow_instance_data
// Source L2046: Bind groups created earlier in the frame keep the previous buffer or
// Source L2047: texture alive, so allocations written before the grow remain valid;
// Source L2048: only subsequent writes land in the new allocation.
// END WGPU SOURCE COMMENTS
pub fn (mut core WgpuRendererCore) grow_instance_data(required u64) ! {
	wgpu_renderer_core_grow_instance_data_impl(mut core, required)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_grow_instance_data_impl(mut core WgpuRendererCore, required u64) ! {
	mut next_power := u64(1)
	for next_power < required && next_power < u64(1) << 63 { next_power <<= 1 }
	capacity := min(max(core.instance_data_capacity * 2, next_power), core.max_instance_data_size)
	if capacity < required {
		return error('instance data needs ${required} bytes, above the maximum of ${core.max_instance_data_size}')
	}
	if capacity <= core.instance_data_capacity {
		return error('frame instance data exceeds the ${core.max_instance_data_size}-byte maximum')
	}
	core.res.device.log('debug', 'instance data grown from ${core.instance_data_capacity} to ${capacity}')
	if core.uses_texture_instance_data {
		data, actual := create_instance_texture(&core.res.device, capacity, core.max_texture_dimension)
		core.res.instance_data = data
		core.instance_data_capacity = actual
	} else {
		buffer := make_resource(&core.res.device, BufferDescriptor{ label: 'instance_buffer', size: capacity, storage: true, copy_dst: true }, [])
		core.res.instance_data = InstanceData{ transport: .storage, resource: buffer }
		core.instance_data_capacity = capacity
	}
}

pub fn (mut core WgpuRendererCore) write_instances(scene &Scene, mut cursor InstanceCursor) !InstanceBindings {
	return wgpu_renderer_core_write_instances_impl(mut core, scene, mut cursor)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_write_instances_impl(mut core WgpuRendererCore, scene &Scene, mut cursor InstanceCursor) !InstanceBindings {
	quads := core.write_instance_binding('quads_bind_group', mut cursor, &scene.quads)!
	shadows := core.write_instance_binding('shadows_bind_group', mut cursor, &scene.shadows)!
	paths := core.write_path_tiles(scene, mut cursor)!
	underlines := core.write_instance_binding('underlines_bind_group', mut cursor, &scene.underlines)!
	mono := core.write_instance_binding('monochrome_sprites_bind_group', mut cursor, &scene.monochrome_sprites)!
	subpixel := core.write_instance_binding('subpixel_sprites_bind_group', mut cursor, &scene.subpixel_sprites)!
	poly := core.write_instance_binding('polychrome_sprites_bind_group', mut cursor, &scene.polychrome_sprites)!
	return InstanceBindings{
		quads:              quads
		shadows:            shadows
		path_tiles:         paths
		underlines:         underlines
		monochrome_sprites: mono
		subpixel_sprites:   subpixel
		polychrome_sprites: poly
	}
}
