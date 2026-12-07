// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui_wgpu/src/wgpu_atlas.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module wgpuatlas

import math
import sync
import sync.arc

pub enum AtlasTextureKind {
	monochrome
	subpixel
	polychrome
}

pub enum TextureFormat {
	r8_unorm
	bgra8_unorm
	rgba8_unorm
	other
}

pub struct Size {
pub:
	width  int
	height int
}

pub struct Point {
pub:
	x int
	y int
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct AtlasTextureId {
pub:
	index u32
	kind  AtlasTextureKind
}

pub struct AtlasTile {
pub:
	texture_id AtlasTextureId
	tile_id    u64
	padding    int
	bounds     Bounds
}

pub struct AtlasKey implements IClone {
pub:
	name string
	kind AtlasTextureKind
}

pub fn device_size_to_etagere(size Size) Size { return size }

pub fn etagere_point_to_device(point Point) Point { return point }

pub struct TextureDescriptor {
pub:
	label                 string = 'atlas'
	size                  Size
	depth_or_array_layers u32    = 1
	mip_level_count       u32    = 1
	sample_count          u32    = 1
	dimension             string = 'D2'
	format                TextureFormat
	texture_binding       bool = true
	copy_destination      bool = true
	view_formats          []TextureFormat
}

pub struct TextureWrite {
pub:
	texture               u64
	mip_level             u32
	origin                Point
	origin_z              u32
	aspect                string = 'All'
	data                  []u8
	offset                u64
	bytes_per_row         u32
	rows_per_image        ?u32
	size                  Size
	depth_or_array_layers u32 = 1
}

// GpuApi is the explicit native WGPU placeholder. Calls borrow descriptors;
// implementations must retain independent data if they defer a write.
pub interface GpuApi {
	create_texture(descriptor &TextureDescriptor) u64
	create_view(texture u64) u64
	write_texture(write &TextureWrite)
	release_texture(texture u64)
	release_view(view u64)
}

struct Driver {
	api GpuApi
}

pub struct Device {
	driver arc.Arc[Driver]
pub:
	max_texture_dimension_2d u32
}

pub struct Queue {
	driver arc.Arc[Driver]
}

pub struct WgpuContext {
pub:
	device               arc.Arc[Device]
	queue                arc.Arc[Queue]
	color_texture_format TextureFormat
}

pub fn new_context(api GpuApi, max_texture_size u32, format TextureFormat) WgpuContext {
	driver := arc.new(Driver{api})
	device := Device{driver.clone(), max_texture_size}
	queue := Queue{driver}
	return WgpuContext{arc.new(device), arc.new(queue), format}
}

struct TextureLease implements Drop {
	id u64
mut:
	driver arc.Arc[Driver]
}

fn (mut lease TextureLease) drop() {
	lease.driver.get().api.release_texture(lease.id)
	lease.driver.drop()
}

struct ViewLease implements Drop {
	id u64
mut:
	texture arc.Arc[TextureLease]
}

fn (mut lease ViewLease) drop() {
	lease.texture.get().driver.get().api.release_view(lease.id)
	lease.texture.drop()
}

pub struct TextureView {
	lease arc.Arc[ViewLease]
}

pub fn (view &TextureView) clone() TextureView { return TextureView{view.lease.clone()} }

pub fn (view &TextureView) id() u64 { return view.lease.get().id }

pub struct WgpuTextureInfo {
pub:
	view TextureView
	/// Distinguishes new textures that reuse an [`AtlasTextureId`].
	generation u64
}

struct Allocation {
	id        u64
	rectangle Bounds
}

// The missing etagere dependency is a typed rectangle-allocation adapter.
// This guillotine implementation preserves allocation/deallocation and reuse;
// exact packing coordinates may differ from BucketedAtlasAllocator.
struct RectAllocator {
mut:
	free_rectangles []Bounds
	allocations     map[u64]Bounds
	next_id         u64 = 1
}

fn new_allocator(size Size) RectAllocator {
	return RectAllocator{ free_rectangles: [Bounds{ size: size }] }
}

fn (mut allocator RectAllocator) allocate(size Size) ?Allocation {
	if size.width <= 0 || size.height <= 0 { return none }
	for index, free_rect in allocator.free_rectangles {
		if size.width > free_rect.size.width || size.height > free_rect.size.height { continue }
		allocator.free_rectangles.delete(index)
		if free_rect.size.width > size.width {
			allocator.free_rectangles << Bounds{Point{free_rect.origin.x + size.width, free_rect.origin.y}, Size{free_rect.size.width - size.width, size.height}}
		}
		if free_rect.size.height > size.height {
			allocator.free_rectangles << Bounds{Point{free_rect.origin.x, free_rect.origin.y + size.height}, Size{free_rect.size.width, free_rect.size.height - size.height}}
		}
		id := allocator.next_id
		allocator.next_id++
		bounds := Bounds{free_rect.origin, size}
		allocator.allocations[id] = bounds
		return Allocation{id, bounds}
	}
	return none
}

fn (mut allocator RectAllocator) deallocate(id u64) {
	if bounds := allocator.allocations[id] {
		allocator.allocations.delete(id)
		allocator.free_rectangles << bounds
	}
}

struct WgpuAtlasTexture {
mut:
	active          bool
	id              AtlasTextureId
	generation      u64
	allocator       RectAllocator
	texture         ?arc.Arc[TextureLease]
	view            ?TextureView
	native_id       u64
	format          TextureFormat
	live_atlas_keys u32
}

fn (mut texture WgpuAtlasTexture) allocate(size Size) ?AtlasTile {
	allocation := texture.allocator.allocate(device_size_to_etagere(size)) or { return none }
	texture.live_atlas_keys++
	return AtlasTile{texture.id, allocation.id, 0, Bounds{etagere_point_to_device(allocation.rectangle.origin), size}}
}

fn (texture &WgpuAtlasTexture) bytes_per_pixel() u8 {
	return if texture.format == .r8_unorm { u8(1) } else { u8(4) }
}

fn (mut texture WgpuAtlasTexture) decrement_ref_count() { texture.live_atlas_keys-- }

fn (texture &WgpuAtlasTexture) is_unreferenced() bool { return texture.live_atlas_keys == 0 }

struct TextureList {
mut:
	textures  []WgpuAtlasTexture
	free_list []int
}

struct WgpuAtlasStorage {
mut:
	monochrome_textures TextureList
	subpixel_textures   TextureList
	polychrome_textures TextureList
}

fn (storage &'a WgpuAtlasStorage) index['a](kind AtlasTextureKind) &'a TextureList {
	return match kind {
		.monochrome { &storage.monochrome_textures }
		.subpixel { &storage.subpixel_textures }
		.polychrome { &storage.polychrome_textures }
	}
}

fn (mut storage WgpuAtlasStorage) index_mut(kind AtlasTextureKind) &TextureList {
	return match kind {
		.monochrome { &storage.monochrome_textures }
		.subpixel { &storage.subpixel_textures }
		.polychrome { &storage.polychrome_textures }
	}
}

fn (storage &'a WgpuAtlasStorage) get['a](id AtlasTextureId) ?&'a WgpuAtlasTexture {
	list := storage.index(id.kind)
	if int(id.index) >= list.textures.len || !list.textures[int(id.index)].active { return none }
	return &list.textures[int(id.index)]
}

struct PendingUpload {
	id     AtlasTextureId
	bounds Bounds
	data   []u8
}

struct WgpuAtlasTextures {
mut:
	device                  arc.Arc[Device]
	queue                   arc.Arc[Queue]
	max_texture_size        u32
	color_texture_format    TextureFormat
	storage                 WgpuAtlasStorage
	pending_uploads         []PendingUpload
	next_texture_generation u64
}

fn (mut textures WgpuAtlasTextures) insert(kind AtlasTextureKind, size Size, bytes &[]u8) !AtlasTile {
	tile := textures.allocate(size, kind) or { return error('failed to allocate') }
	textures.upload_texture(tile.texture_id, tile.bounds, bytes)
	return tile
}

fn (mut textures WgpuAtlasTextures) remove(tile AtlasTile) {
	id := tile.texture_id
	mut list := textures.storage.index_mut(id.kind)
	if int(id.index) >= list.textures.len || !list.textures[int(id.index)].active { return }
	mut texture := &list.textures[int(id.index)]
	texture.allocator.deallocate(tile.tile_id)
	texture.decrement_ref_count()
	if texture.is_unreferenced() {
		for i := textures.pending_uploads.len - 1; i >= 0; i-- {
			if textures.pending_uploads[i].id == id { textures.pending_uploads.delete(i) }
		}
		texture.active = false
		texture.view = none
		texture.texture = none
		list.free_list << int(id.index)
	}
}

fn (mut textures WgpuAtlasTextures) allocate(size Size, kind AtlasTextureKind) ?AtlasTile {
	{
		mut list := textures.storage.index_mut(kind)
		for i := list.textures.len - 1; i >= 0; i-- {
			if !list.textures[i].active { continue }
			if tile := list.textures[i].allocate(size) { return tile }
		}
	}
	index := textures.push_texture(size, kind)
	mut list := textures.storage.index_mut(kind)
	return list.textures[index].allocate(size)
}

fn (mut textures WgpuAtlasTextures) push_texture(min_size Size, kind AtlasTextureKind) int {
	maximum := int(textures.max_texture_size)
	size := Size{math.max(math.min(min_size.width, maximum), 1024), math.max(math.min(min_size.height, maximum), 1024)}
	format := if kind == .monochrome {
		TextureFormat.r8_unorm
	} else {
		textures.color_texture_format
	}
	descriptor := TextureDescriptor{ size: size, format: format }
	driver := textures.device.get().driver.clone()
	native_id := driver.get().api.create_texture(&descriptor)
	native := arc.new(TextureLease{ id: native_id, driver: driver })
	view_id := native.get().driver.get().api.create_view(native_id)
	view_lease := ViewLease{ id: view_id, texture: native.clone() }
	view := TextureView{arc.new(view_lease)}
	mut list := textures.storage.index_mut(kind)
	reused := list.free_list.len > 0
	index := if reused { list.free_list.pop() } else { list.textures.len }
	generation := textures.next_texture_generation
	textures.next_texture_generation += u64(1)
	atlas_texture := WgpuAtlasTexture{
		active:     true
		id:         AtlasTextureId{u32(index), kind}
		generation: generation
		allocator:  new_allocator(device_size_to_etagere(size))
		format:     format
		texture:    native
		view:       view
		native_id:  native_id
	}
	if reused { list.textures[index] = atlas_texture } else { list.textures << atlas_texture }
	return index
}

fn (mut textures WgpuAtlasTextures) upload_texture(id AtlasTextureId, bounds Bounds, bytes &[]u8) {
	data := if texture := textures.storage.get(id) {
		swizzle_upload_data(bytes, texture.format)
	} else {
		bytes.clone()
	}
	textures.pending_uploads << PendingUpload{id, bounds, data}
}

fn (mut textures WgpuAtlasTextures) flush_uploads() {
	for textures.pending_uploads.len > 0 {
		upload := textures.pending_uploads.pop_left()
		texture := textures.storage.get(upload.id) or {
			drop_owned(upload)
			continue
		}
		// Draining transfers the retained buffer to this write descriptor. The
		// GPU service borrows it only until write_texture returns.
		write := TextureWrite{
			texture:       texture.native_id
			origin:        upload.bounds.origin
			data:          upload.data
			bytes_per_row: u32(upload.bounds.size.width) * u32(texture.bytes_per_pixel())
			size:          upload.bounds.size
		}
		textures.queue.get().driver.get().api.write_texture(&write)
		drop_owned(write)
	}
}

pub fn swizzle_upload_data(bytes &[]u8, format TextureFormat) []u8 {
	mut data := bytes.clone()
	if format == .rgba8_unorm {
		for offset := 0; offset + 4 <= data.len; offset += 4 {
			first := data[offset]
			data[offset] = data[offset + 2]
			data[offset + 2] = first
		}
	}
	return data
}

pub struct BuildData {
pub:
	present bool
	size    Size
	bytes   []u8
}

pub struct TileResult {
pub:
	tile ?AtlasTile
}

pub interface TileBuilder {
mut:
	build() !BuildData
}

struct AtlasState {
mut:
	backend WgpuAtlasTextures
	tiles   map[string]AtlasTile
}

struct AtlasMutex implements Drop {
mut:
	mutex &sync.Mutex
}

fn (mut gate AtlasMutex) drop() {
	gate.mutex.destroy()
	// The mutex was allocated by sync.new_mutex and has one owning AtlasCore.
	unsafe { free(gate.mutex) }
}

struct AtlasCore {
mut:
	gate  AtlasMutex
	state AtlasState
}

pub struct WgpuAtlas {
	core arc.Arc[AtlasCore]
}

pub fn new_atlas(device arc.Arc[Device], queue arc.Arc[Queue], format TextureFormat) WgpuAtlas {
	maximum := device.get().max_texture_dimension_2d
	backend := WgpuAtlasTextures{ device: device, queue: queue, max_texture_size: maximum, color_texture_format: format }
	core := AtlasCore{ gate: AtlasMutex{sync.new_mutex()}, state: AtlasState{ backend: backend } }
	return WgpuAtlas{ core: arc.new(core) }
}

pub fn from_context(context &WgpuContext) WgpuAtlas {
	return new_atlas(context.device.clone(), context.queue.clone(), context.color_texture_format)
}

pub fn (atlas &WgpuAtlas) before_frame() {
	// Interior mutation is confined to this mutex-protected Arc payload, as in
	// Rust Mutex<AtlasState>. No mutable pointer escapes the call.
	mut core := unsafe { atlas.core.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	core.state.backend.flush_uploads()
}

/// Returns the view backing `id`, or `None` once every tile in it has been
/// removed. A scene can still reference such a texture when a cached view
/// replays a paint from before the image was dropped, so callers must skip
/// those sprites rather than assume the texture exists.
pub fn (atlas &WgpuAtlas) get_texture_info(id AtlasTextureId) ?WgpuTextureInfo {
	// Only the mutex and protected payload are mutably accessed.
	mut core := unsafe { atlas.core.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	texture := core.state.backend.storage.get(id) or { return none }
	view := texture.view or { return none }
	return WgpuTextureInfo{view, texture.generation}
}

/// Clears all cached textures and tiles, forcing them to be recreated.
/// Use this for incremental recovery when the device is still valid.
pub fn (atlas &WgpuAtlas) clear() {
	// Only the mutex and protected payload are mutably accessed.
	mut core := unsafe { atlas.core.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	core.state.tiles.clear()
	core.state.backend.storage = WgpuAtlasStorage{}
	core.state.backend.pending_uploads.clear()
}

/// Handles device lost by clearing all textures and cached tiles.
/// The atlas will lazily recreate textures as needed on subsequent frames.
pub fn (atlas &WgpuAtlas) handle_device_lost(context &WgpuContext) {
	// Only the mutex and protected payload are mutably accessed.
	mut core := unsafe { atlas.core.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	core.state.tiles.clear()
	core.state.backend.device = context.device.clone()
	core.state.backend.queue = context.queue.clone()
	core.state.backend.color_texture_format = context.color_texture_format
	core.state.backend.storage = WgpuAtlasStorage{}
	core.state.backend.pending_uploads.clear()
}

pub fn (atlas &WgpuAtlas) get_or_insert_with(key AtlasKey, mut builder TileBuilder) !TileResult {
	// The builder executes while locked, matching AtlasState's Rust contract.
	mut core := unsafe { atlas.core.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	cache_key := '${key.kind}:${key.name}'
	if tile := core.state.tiles[cache_key] { return TileResult{tile} }
	built := builder.build()!
	if !built.present { return TileResult{} }
	tile := core.state.backend.insert(key.kind, built.size, &built.bytes)!
	core.state.tiles[cache_key] = tile
	return TileResult{tile}
}

pub fn (atlas &WgpuAtlas) remove(key &AtlasKey) {
	// Only the mutex and protected payload are mutably accessed.
	mut core := unsafe { atlas.core.get() }
	core.gate.mutex.lock()
	defer { core.gate.mutex.unlock() }
	cache_key := '${key.kind}:${key.name}'
	if tile := core.state.tiles[cache_key] {
		core.state.tiles.delete(cache_key)
		core.state.backend.remove(tile)
	}
}
