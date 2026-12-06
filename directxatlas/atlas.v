// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/gpui_windows/src/directx_atlas.rs.
module directxatlas

import sync
import sync.arc

pub struct TextureDescriptor {
pub:
	size             Size
	format           PixelFormat
	mip_levels       u32 = 1
	array_size       u32 = 1
	sample_count     u32 = 1
	sample_quality   u32
	default_usage    bool = true
	shader_resource  bool = true
	cpu_access_flags u32
	misc_flags       u32
}

pub struct TextureApi {
pub:
	create_texture   fn (u64, &TextureDescriptor) !NativeHandle = unavailable_texture
	create_view      fn (u64, u64) ![]NativeHandle              = unavailable_view
	create_allocator fn (u64, Size) !Allocator                  = unavailable_allocator
	upload           fn (u64, u64, Bounds, &[]u8, u32)          = unavailable_upload
	log_short_upload fn (int, Size, u64)                        = ignore_short_upload
}

fn unavailable_texture(_ u64, _ &TextureDescriptor) !NativeHandle {
	return error('Direct3D11 CreateTexture2D adapter is not connected')
}

fn unavailable_view(_ u64, _ u64) ![]NativeHandle {
	return error('Direct3D11 CreateShaderResourceView adapter is not connected')
}

fn unavailable_allocator(_ u64, _ Size) !Allocator {
	return error('etagere allocator adapter is not connected')
}

fn unavailable_upload(_ u64, _ u64, _ Bounds, _ &[]u8, _ u32) {
	panic('Direct3D11 UpdateSubresource adapter is not connected')
}

fn ignore_short_upload(_ int, _ Size, _ u64) {}

// One outer value corresponds to the source [Option<View>; 1]. The owned list
// contains zero or one retained native view, preserving its nullable slot.
pub struct TextureView implements Drop {
mut:
	handles []NativeHandle
}

pub fn (view &TextureView) native_id() ?u64 {
	if view.handles.len == 0 { return none }
	return view.handles[0].id()
}

pub fn (view &TextureView) clone() TextureView {
	mut handles := []NativeHandle{}
	for i in 0 .. view.handles.len { handles << view.handles[i].clone() }
	return TextureView{ handles: handles }
}

pub fn (mut view TextureView) drop() {
	for view.handles.len > 0 {
		mut handle := view.handles.pop()
		handle.drop()
	}
	unsafe { view.handles.free() }
}

struct DirectXAtlasTexture implements Drop {
	id              TextureId
	bytes_per_pixel u32
	native          NativeHandle
	api             TextureApi
mut:
	allocator       Allocator
	view            TextureView
	live_atlas_keys u32
}

fn (mut texture DirectXAtlasTexture) drop() {
	texture.allocator.drop()
	texture.view.drop()
	texture.native.drop()
}

fn (mut texture DirectXAtlasTexture) allocate(size Size) ?AtlasTile {
	allocation := texture.allocator.api.allocate(texture.allocator.native.id(), device_size_to_etagere(size))?
	texture.live_atlas_keys++
	return AtlasTile{ texture_id: texture.id, tile_id: allocation.id, bounds: Bounds{ origin: etagere_point_to_device(allocation.origin), size: size }, padding: 0 }
}

fn (texture &DirectXAtlasTexture) upload(context &NativeHandle, bounds Bounds, bytes &[]u8) {
	// `UpdateSubresource` reads `row_pitch * height` bytes from `bytes` based on the
	// `D3D11_BOX` below. If the caller hands us a slice shorter than that, the driver would
	// over-read past the end of the source buffer (potentially by multiple megabytes), so bail
	// out instead. This is a first-insert path rather than a per-frame one, so the check is
	// effectively free.
	row := u32(bounds.size.width) * texture.bytes_per_pixel
	height := if bounds.size.height < 0 { 0 } else { bounds.size.height }
	expected := u64(row) * u64(height)
	if u64(bytes.len) < expected {
		texture.api.log_short_upload(bytes.len, bounds.size, expected)
		return
	}
	texture.api.upload(context.id(), texture.native.id(), bounds, bytes, row)
}

fn (mut texture DirectXAtlasTexture) decrement_ref_count() { texture.live_atlas_keys-- }

fn (texture &DirectXAtlasTexture) is_unreferenced() bool { return texture.live_atlas_keys == 0 }

struct TextureSlot {
mut:
	value []DirectXAtlasTexture
}

struct TextureList {
mut:
	textures  []TextureSlot
	free_list []int
}

@[heap]
struct DirectXAtlasTextures {
mut:
	device         NativeHandle
	device_context NativeHandle
	api            TextureApi
	lists          []TextureList
	cache          map[string]AtlasTile
}

fn kind_index(kind TextureKind) int { return int(kind) }

fn cache_key(key &AtlasKey) string { return '${int(key.kind)}:${key.identity}' }

fn (mut backend DirectXAtlasTextures) insert(kind TextureKind, size Size, bytes &[]u8) !AtlasTile {
	tile := backend.allocate(size, kind) or { return error('failed to allocate') }
	list_index := kind_index(tile.texture_id.kind)
	index := int(tile.texture_id.index)
	if index >= backend.lists[list_index].textures.len || backend.lists[list_index].textures[index].value.len == 0 {
		return error('allocated tile refers to a missing texture')
	}
	backend.lists[list_index].textures[index].value[0].upload(&backend.device_context, tile.bounds, bytes)
	return tile
}

fn (mut backend DirectXAtlasTextures) remove(tile AtlasTile) {
	list_index := kind_index(tile.texture_id.kind)
	index := int(tile.texture_id.index)
	if index >= backend.lists[list_index].textures.len || backend.lists[list_index].textures[index].value.len == 0 {
		return
	}
	mut texture := backend.lists[list_index].textures[index].value.pop()
	texture.allocator.api.deallocate(texture.allocator.native.id(), tile.tile_id)
	texture.decrement_ref_count()
	if texture.is_unreferenced() {
		backend.lists[list_index].free_list << int(texture.id.index)
		texture.drop()
	} else {
		backend.lists[list_index].textures[index].value << texture
	}
}

fn (mut backend DirectXAtlasTextures) allocate(size Size, kind TextureKind) ?AtlasTile {
	list_index := kind_index(kind)
	for offset in 0 .. backend.lists[list_index].textures.len {
		index := backend.lists[list_index].textures.len - 1 - offset
		if backend.lists[list_index].textures[index].value.len > 0 {
			if tile := backend.lists[list_index].textures[index].value[0].allocate(size) {
				return tile
			}
		}
	}
	index := backend.push_texture(size, kind)?
	return backend.lists[list_index].textures[index].value[0].allocate(size)
}

fn (mut backend DirectXAtlasTextures) push_texture(min_size Size, kind TextureKind) ?int {
	// Max texture size for DirectX. See:
	// https://learn.microsoft.com/en-us/windows/win32/direct3d11/overviews-direct3d-11-resources-limits
	size := Size{ width: clamp_atlas_size(min_size.width), height: clamp_atlas_size(min_size.height) }
	format := match kind {
		.monochrome { PixelFormat.r8_unorm }
		.polychrome { PixelFormat.bgra8_unorm }
		.subpixel { PixelFormat.rgba8_unorm }
	}
	bytes_per_pixel := if kind == .monochrome { u32(1) } else { u32(4) }
	descriptor := TextureDescriptor{ size: size, format: format }
	// This only returns None if the device is lost, which we will recreate later.
	// So it's ok to return None here.
	mut native := backend.api.create_texture(backend.device.id(), &descriptor) or { return none }
	list_index := kind_index(kind)
	index := if backend.lists[list_index].free_list.len > 0 {
		backend.lists[list_index].free_list.pop()
	} else {
		-1
	}
	handles := backend.api.create_view(backend.device.id(), native.id()) or {
		native.drop()
		return none
	}
	mut view := TextureView{ handles: handles }
	owned_allocator := backend.api.create_allocator(backend.device.id(), device_size_to_etagere(size)) or {
		view.drop()
		native.drop()
		return none
	}
	actual_index := if index >= 0 { index } else { backend.lists[list_index].textures.len }
	texture := DirectXAtlasTexture{ id: TextureId{ index: u32(actual_index), kind: kind }, bytes_per_pixel: bytes_per_pixel, native: native, api: backend.api, allocator: owned_allocator, view: view }
	if index >= 0 {
		backend.lists[list_index].textures[index].value << texture
	} else {
		backend.lists[list_index].textures << TextureSlot{ value: [texture] }
	}
	return actual_index
}

fn (backend &DirectXAtlasTextures) texture(id TextureId) ?TextureView {
	list_index := kind_index(id.kind)
	index := int(id.index)
	if index >= backend.lists[list_index].textures.len || backend.lists[list_index].textures[index].value.len == 0 {
		return none
	}
	return backend.lists[list_index].textures[index].value[0].view.clone()
}

fn (mut backend DirectXAtlasTextures) clear_textures() {
	for mut list in backend.lists {
		for mut slot in list.textures {
			for slot.value.len > 0 {
				mut texture := slot.value.pop()
				texture.drop()
			}
		}
	}
	backend.lists.clear()
	backend.cache.clear()
}

fn (mut backend DirectXAtlasTextures) dispose() {
	backend.clear_textures()
	unsafe {
		backend.lists.free()
		backend.cache.free()
	}
	backend.device.drop()
	backend.device_context.drop()
}

struct AtlasCore implements Drop {
mut:
	mutex   &sync.Mutex           @[required]
	backend &DirectXAtlasTextures @[required]
}

fn (mut core AtlasCore) drop() {
	core.backend.dispose()
	core.mutex.destroy()
	unsafe {
		free(core.backend)
		free(core.mutex)
	}
}

pub struct DirectXAtlas implements Drop {
	core arc.Arc[AtlasCore]
}

pub fn new(device &NativeHandle, context &NativeHandle, api TextureApi) DirectXAtlas {
	backend := &DirectXAtlasTextures{
		device:         device.clone()
		device_context: context.clone()
		api:            api
		lists:          [
			TextureList{},
			TextureList{},
			TextureList{},
		]
	}
	return DirectXAtlas{ core: arc.new(AtlasCore{ mutex: sync.new_mutex(), backend: backend }) }
}

pub fn (atlas &DirectXAtlas) clone() DirectXAtlas {
	return DirectXAtlas{ core: atlas.core.clone() }
}

pub fn (mut atlas DirectXAtlas) drop() { atlas.core.drop() }

/// Returns the view backing `id`, or `None` once every tile in it has been
/// removed. A scene can still reference such a texture when a cached view
/// replays a paint from before the image was dropped, so callers must skip
/// those sprites rather than assume the texture exists.
pub fn (atlas &DirectXAtlas) get_texture_view(id TextureId) ?TextureView {
	core := atlas.core.get()
	mut mutex := unsafe { core.mutex }
	mutex.lock()
	defer { mutex.unlock() }
	return core.backend.texture(id)
}

pub fn (atlas &DirectXAtlas) handle_device_lost(device &NativeHandle, context &NativeHandle) {
	core := atlas.core.get()
	mut mutex := unsafe { core.mutex }
	mutex.lock()
	defer { mutex.unlock() }
	mut backend := unsafe { core.backend }
	backend.clear_textures()
	backend.device.drop()
	backend.device_context.drop()
	backend.device = device.clone()
	backend.device_context = context.clone()
	backend.lists = [TextureList{}, TextureList{}, TextureList{}]
}

pub fn (atlas &DirectXAtlas) get_or_insert_with(key AtlasKey, mut build Builder) ![]AtlasTile {
	core := atlas.core.get()
	mut mutex := unsafe { core.mutex }
	mutex.lock()
	defer { mutex.unlock() }
	mut backend := unsafe { core.backend }
	lookup := cache_key(&key)
	if tile := backend.cache[lookup] { return [tile] }
	mut result := build.build()!
	if result.len == 0 { return []AtlasTile{} }
	value := result.pop()
	tile := backend.insert(key.kind, value.size, &value.bytes)!
	backend.cache[lookup] = tile
	return [tile]
}

pub fn (atlas &DirectXAtlas) remove(key &AtlasKey) {
	core := atlas.core.get()
	mut mutex := unsafe { core.mutex }
	mutex.lock()
	defer { mutex.unlock() }
	mut backend := unsafe { core.backend }
	lookup := cache_key(key)
	if tile := backend.cache[lookup] {
		backend.cache.delete(lookup)
		backend.remove(tile)
	}
}

pub fn device_size_to_etagere(size Size) Size { return size }

pub fn etagere_point_to_device(value Point) Point { return value }

fn clamp_atlas_size(value int) int {
	return if value < 1024 {
		1024
	} else if value > 16384 {
		16384
	} else {
		value
	}
}
