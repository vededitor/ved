// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/gpui_apple/src/metal_atlas.rs.
module metalatlas

import sync
import sync.arc

pub enum TextureKind {
	monochrome
	polychrome
	subpixel
}

pub enum PixelFormat {
	a8_unorm
	bgra8_unorm
}

pub enum StorageMode {
	shared
	managed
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

pub struct TextureId {
pub:
	index u32
	kind  TextureKind
}

pub struct AtlasTile {
pub:
	texture_id TextureId
	tile_id    u32
	bounds     Bounds
	padding    int
}

pub struct AtlasKey implements IClone {
pub:
	kind     TextureKind
	identity string
}

pub struct AtlasBuild {
pub:
	size  Size
	bytes []u8
}

pub interface Builder {
mut:
	build() ![]AtlasBuild
}

pub struct NativeLease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct NativeHandle implements Drop {
	lease arc.Arc[NativeLease]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{arc.new(NativeLease{id, release})}
}

pub fn (handle &NativeHandle) clone() NativeHandle { return NativeHandle{handle.lease.clone()} }

pub fn (handle &NativeHandle) id() u64 { return handle.lease.get().id }

pub fn (mut handle NativeHandle) drop() { handle.lease.drop() }

pub struct Allocation {
pub:
	id     u32
	origin Point
}

pub struct AllocatorApi {
pub:
	allocate   fn (u64, Size) ?Allocation = unavailable_allocate
	deallocate fn (u64, u32)              = unavailable_deallocate
}

fn unavailable_allocate(_ u64, _ Size) ?Allocation { return none }

fn unavailable_deallocate(_ u64, _ u32) { panic('etagere deallocate adapter is not connected') }

pub struct Allocator implements Drop {
	native NativeHandle
	api    AllocatorApi
}

pub fn allocator(native NativeHandle, api AllocatorApi) Allocator { return Allocator{native, api} }

pub fn (mut allocator Allocator) drop() { allocator.native.drop() }

pub struct TextureDescriptor {
pub:
	size        Size
	format      PixelFormat
	storage     StorageMode
	shader_read bool = true
}

pub struct TextureApi {
pub:
	create_texture   fn (u64, &TextureDescriptor) !NativeHandle = unavailable_texture
	create_allocator fn (u64, Size) !Allocator                  = unavailable_allocator
	upload           fn (u64, Point, Size, &[]u8, u64) !        = unavailable_upload
}

fn unavailable_texture(_ u64, _ &TextureDescriptor) !NativeHandle {
	return error('Metal newTextureWithDescriptor adapter is not connected')
}

fn unavailable_allocator(_ u64, _ Size) !Allocator {
	return error('etagere allocator adapter is not connected')
}

fn unavailable_upload(_ u64, _ Point, _ Size, _ &[]u8, _ u64) ! {
	return error('Metal replaceRegion adapter is not connected')
}

pub struct TextureView implements Drop {
	native NativeHandle
pub:
	size Size
	kind TextureKind
}

pub fn (view &TextureView) native_id() u64 { return view.native.id() }

pub fn (view &TextureView) clone() TextureView {
	return TextureView{ native: view.native.clone(), size: view.size, kind: view.kind }
}

pub fn (mut view TextureView) drop() { view.native.drop() }

pub struct AtlasUpload {
pub:
	kind          TextureKind
	size          Size
	bytes         []u8
	bytes_per_row u64
}

pub fn new_upload(kind TextureKind, size Size, bytes &[]u8) !AtlasUpload {
	if size.width <= 0 || size.height <= 0 { return error('atlas dimensions must be positive') }
	bytes_per_pixel := match kind {
		.monochrome { u64(1) }
		.polychrome { u64(4) }
		.subpixel { panic('subpixel Metal atlas is unreachable') }
	}
	if u64(size.width) > ~u64(0) / bytes_per_pixel {
		return error('calculating atlas row byte count')
	}
	row := u64(size.width) * bytes_per_pixel
	if u64(size.height) > ~u64(0) / row { return error('calculating atlas byte count') }
	count := row * u64(size.height)
	if u64(bytes.len) < count {
		return error('atlas upload byte length is ${bytes.len}, expected at least ${count}')
	}
	return AtlasUpload{ kind: kind, size: size, bytes: bytes.clone(), bytes_per_row: row }
}

struct MetalAtlasTexture implements Drop {
	id     TextureId
	size   Size
	native NativeHandle
	api    TextureApi
mut:
	allocator       Allocator
	live_atlas_keys u32
}

fn (mut texture MetalAtlasTexture) drop() {
	texture.allocator.drop()
	texture.native.drop()
}

fn (mut texture MetalAtlasTexture) allocate(size Size) ?AtlasTile {
	allocation := texture.allocator.api.allocate(texture.allocator.native.id(), size_to_etagere(size))?
	texture.live_atlas_keys++
	return AtlasTile{ texture_id: texture.id, tile_id: allocation.id, bounds: Bounds{ origin: point_from_etagere(allocation.origin), size: size }, padding: 0 }
}

fn (texture &MetalAtlasTexture) upload(origin Point, upload &AtlasUpload) ! {
	if texture.id.kind != upload.kind { return error('atlas upload kind does not match texture') }
	if origin.x < 0 || origin.y < 0 || u64(origin.x) + u64(upload.size.width) > u64(texture.size.width) || u64(origin.y) + u64(upload.size.height) > u64(texture.size.height) {
		return error('atlas upload is outside texture bounds')
	}
	// SAFETY: Validated bytes cover every row of the checked region in this CPU-accessible texture.
	// The borrowed bytes remain live for the copy; GPU ordering is a separate caller requirement.
	texture.api.upload(texture.native.id(), origin, upload.size, &upload.bytes, upload.bytes_per_row)!
}

fn (mut texture MetalAtlasTexture) decrement_ref_count() { texture.live_atlas_keys-- }

fn (texture &MetalAtlasTexture) is_unreferenced() bool { return texture.live_atlas_keys == 0 }

struct TextureSlot {
mut:
	value []MetalAtlasTexture
}

struct TextureList {
mut:
	textures  []TextureSlot
	free_list []int
}

@[heap]
struct MetalAtlasTextures {
	device                  NativeHandle
	supports_shared_storage bool
	api                     TextureApi
mut:
	lists []TextureList
	cache map[string]AtlasTile
}

fn kind_index(kind TextureKind) int {
	return match kind {
		.monochrome { 0 }
		.polychrome { 1 }
		.subpixel { panic('subpixel Metal atlas is unreachable') }
	}
}

fn cache_key(key &AtlasKey) string { return '${int(key.kind)}:${key.identity}' }

fn (mut backend MetalAtlasTextures) insert(kind TextureKind, size Size, bytes &[]u8) !AtlasTile {
	upload := new_upload(kind, size, bytes)!
	tile := backend.allocate(size, kind)!
	list_index := kind_index(tile.texture_id.kind)
	index := int(tile.texture_id.index)
	if index >= backend.lists[list_index].textures.len || backend.lists[list_index].textures[index].value.len == 0 {
		return error('looking up allocated atlas texture')
	}
	backend.lists[list_index].textures[index].value[0].upload(tile.bounds.origin, &upload)!
	return tile
}

fn (mut backend MetalAtlasTextures) remove(tile AtlasTile) {
	list_index := kind_index(tile.texture_id.kind)
	for i in 0 .. backend.lists[list_index].textures.len {
		if backend.lists[list_index].textures[i].value.len == 0 || backend.lists[list_index].textures[i].value[0].id != tile.texture_id {
			continue
		}
		mut texture := backend.lists[list_index].textures[i].value.pop()
		texture.allocator.api.deallocate(texture.allocator.native.id(), tile.tile_id)
		texture.decrement_ref_count()
		if texture.is_unreferenced() {
			backend.lists[list_index].free_list << int(tile.texture_id.index)
			texture.drop()
		} else {
			backend.lists[list_index].textures[i].value << texture
		}
		return
	}
}

fn (mut backend MetalAtlasTextures) allocate(size Size, kind TextureKind) !AtlasTile {
	list_index := kind_index(kind)
	for offset in 0 .. backend.lists[list_index].textures.len {
		index := backend.lists[list_index].textures.len - 1 - offset
		if backend.lists[list_index].textures[index].value.len > 0 {
			if tile := backend.lists[list_index].textures[index].value[0].allocate(size) {
				return tile
			}
		}
	}
	index := backend.push_texture(size, kind)!
	return backend.lists[list_index].textures[index].value[0].allocate(size) or { return error('allocating atlas tile') }
}

fn (mut backend MetalAtlasTextures) push_texture(min_size Size, kind TextureKind) !int {
	// Max texture size on all modern Apple GPUs. Anything bigger than that crashes in validateWithDevice.
	size := Size{ width: clamp_atlas_size(min_size.width), height: clamp_atlas_size(min_size.height) }
	// SAFETY: Both dimensions are clamped to the existing 1024..=16384 atlas size limits.
	format := match kind {
		.monochrome { PixelFormat.a8_unorm }
		.polychrome { PixelFormat.bgra8_unorm }
		.subpixel { panic('subpixel Metal atlas is unreachable') }
	}
	// Shared memory mode can be used only on Apple GPU families
	// https://developer.apple.com/documentation/metal/mtlresourceoptions/storagemodeshared
	descriptor := TextureDescriptor{
		size:    size
		format:  format
		storage: if backend.supports_shared_storage {
			.shared
		} else {
			.managed
		}
	}
	native := backend.api.create_texture(backend.device.id(), &descriptor) or { return error('allocating atlas texture: ${err.msg()}') }
	owned_allocator := backend.api.create_allocator(backend.device.id(), size_to_etagere(size))!
	list_index := kind_index(kind)
	index := if backend.lists[list_index].free_list.len > 0 {
		backend.lists[list_index].free_list.pop()
	} else {
		value := backend.lists[list_index].textures.len
		backend.lists[list_index].textures << TextureSlot{}
		value
	}
	texture := MetalAtlasTexture{ id: TextureId{ index: u32(index), kind: kind }, size: size, native: native, api: backend.api, allocator: owned_allocator }
	backend.lists[list_index].textures[index].value << texture
	return index
}

fn (backend &MetalAtlasTextures) texture(id TextureId) ?TextureView {
	list_index := kind_index(id.kind)
	index := int(id.index)
	if index >= backend.lists[list_index].textures.len || backend.lists[list_index].textures[index].value.len == 0 {
		return none
	}
	texture := &backend.lists[list_index].textures[index].value[0]
	return TextureView{ native: texture.native.clone(), size: texture.size, kind: id.kind }
}

fn (mut backend MetalAtlasTextures) dispose() {
	// Drain owned texture slots explicitly; native resource release cannot depend
	// on the unported allocator or a garbage-collection cycle.
	for mut list in backend.lists {
		for mut slot in list.textures {
			for slot.value.len > 0 {
				mut texture := slot.value.pop()
				texture.drop()
			}
		}
	}
	unsafe {
		backend.lists.free()
		backend.cache.free()
	}
	backend.device.drop()
}

struct AtlasCore implements Drop {
mut:
	mutex   &sync.Mutex         @[required]
	backend &MetalAtlasTextures @[required]
}

fn (mut core AtlasCore) drop() {
	core.backend.dispose()
	core.mutex.destroy()
	unsafe {
		free(core.backend)
		free(core.mutex)
	}
}

pub struct MetalAtlas implements Drop {
	core arc.Arc[AtlasCore]
}

pub fn new(device NativeHandle, supports_shared_storage bool, api TextureApi) MetalAtlas {
	backend := &MetalAtlasTextures{
		device:                  device
		supports_shared_storage: supports_shared_storage
		api:                     api
		lists:                   [
			TextureList{},
			TextureList{},
		]
	}
	return MetalAtlas{ core: arc.new(AtlasCore{ mutex: sync.new_mutex(), backend: backend }) }
}

pub fn (atlas &MetalAtlas) clone() MetalAtlas { return MetalAtlas{ core: atlas.core.clone() } }

pub fn (mut atlas MetalAtlas) drop() { atlas.core.drop() }

/// Returns the GPU texture backing `id`, or `None` once every tile in it
/// has been removed. A scene can still reference such a texture when a
/// cached view replays a paint from before the image was dropped, so
/// callers must skip those sprites rather than assume the texture exists.
pub fn (atlas &MetalAtlas) metal_texture(id TextureId) ?TextureView {
	core := atlas.core.get()
	mut mutex := unsafe { core.mutex }
	mutex.lock()
	defer { mutex.unlock() }
	return core.backend.texture(id)
}

pub fn (atlas &MetalAtlas) get_or_insert_with(key AtlasKey, mut build Builder) ![]AtlasTile {
	core := atlas.core.get()
	mut mutex := unsafe { core.mutex }
	mutex.lock()
	defer { mutex.unlock() }
	// The only mutable alias is scoped under the mutex; returned tiles are values
	// and returned texture views retain their own native Arc.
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

pub fn (atlas &MetalAtlas) remove(key &AtlasKey) {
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

pub fn size_to_etagere(size Size) Size { return size }

pub fn point_from_etagere(value Point) Point { return value }

fn clamp_atlas_size(value int) int {
	return if value < 1024 {
		1024
	} else if value > 16384 {
		16384
	} else {
		value
	}
}
