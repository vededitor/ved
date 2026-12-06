// vtest vflags: -ownership
module metalatlas

import sync.arc

struct Counters {
mut:
	textures_created    int
	textures_released   int
	allocators_released int
	devices_released    int
	uploads             int
	deallocations       int
	fail_texture        bool
	fail_upload         bool
	descriptors         []TextureDescriptor
}

@[heap]
struct FakeTexture {
	stats &Counters @[required]
}

@[heap]
struct FakeAllocator {
	stats &Counters @[required]
	size  Size
mut:
	next u32
}

fn release_device(id u64) {
	mut counts := unsafe { &Counters(voidptr(id)) }
	counts.devices_released++
}

fn release_texture(id u64) {
	texture := unsafe { &FakeTexture(voidptr(id)) }
	mut counts := unsafe { texture.stats }
	counts.textures_released++
	unsafe { free(texture) }
}

fn release_allocator(id u64) {
	value := unsafe { &FakeAllocator(voidptr(id)) }
	mut counts := unsafe { value.stats }
	counts.allocators_released++
	unsafe { free(value) }
}

fn create_texture(id u64, descriptor &TextureDescriptor) !NativeHandle {
	mut counts := unsafe { &Counters(voidptr(id)) }
	if counts.fail_texture { return error('device unavailable') }
	counts.textures_created++
	counts.descriptors << *descriptor
	value := &FakeTexture{ stats: counts }
	return native_handle(u64(voidptr(value)), release_texture)
}

fn create_allocator(id u64, size Size) !Allocator {
	counts := unsafe { &Counters(voidptr(id)) }
	value := &FakeAllocator{ stats: counts, size: size }
	handle := native_handle(u64(voidptr(value)), release_allocator)
	return allocator(handle, AllocatorApi{ allocate: allocate_rectangle, deallocate: deallocate_rectangle })
}

fn allocate_rectangle(id u64, size Size) ?Allocation {
	mut value := unsafe { &FakeAllocator(voidptr(id)) }
	if size.width <= 0 || size.height <= 0 || size.height > value.size.height || value.next >= 2 || (u64(value.next) + 1) * u64(size.width) > u64(value.size.width) {
		return none
	}
	allocation := Allocation{ id: value.next, origin: Point{ x: int(value.next) * size.width } }
	value.next++
	return allocation
}

fn deallocate_rectangle(id u64, tile u32) {
	value := unsafe { &FakeAllocator(voidptr(id)) }
	assert tile < value.next
	mut counts := unsafe { value.stats }
	counts.deallocations++
}

fn upload_texture(id u64, origin Point, size Size, bytes &[]u8, row u64) ! {
	texture := unsafe { &FakeTexture(voidptr(id)) }
	mut counts := unsafe { texture.stats }
	assert origin.x >= 0 && origin.y >= 0 && u64(bytes.len) >= row * u64(size.height)
	if counts.fail_upload { return error('upload failed') }
	counts.uploads++
}

fn make_atlas(counts &Counters, shared bool) MetalAtlas {
	return new(native_handle(u64(voidptr(counts)), release_device), shared, TextureApi{ create_texture: create_texture, create_allocator: create_allocator, upload: upload_texture })
}

struct TileBuilder {
mut:
	calls int
	size  Size = Size{ width: 16, height: 16 }
	bytes []u8 = []u8{len: 256, init: 7}
	empty bool
	fail  bool
}

fn (mut build TileBuilder) build() ![]AtlasBuild {
	build.calls++
	if build.fail { return error('build failed') }
	if build.empty { return []AtlasBuild{} }
	return [AtlasBuild{ size: build.size, bytes: build.bytes.clone() }]
}

fn test_cache_reuses_tiles_and_searches_textures_in_reverse() {
	mut counts := Counters{}
	atlas := make_atlas(&counts, true)
	mut builder := TileBuilder{}
	first := atlas.get_or_insert_with(AtlasKey{ identity: 'first' }, mut builder) or { panic(err) }
	again := atlas.get_or_insert_with(AtlasKey{ identity: 'first' }, mut builder) or { panic(err) }
	assert first == again && builder.calls == 1 && counts.uploads == 1
	second := atlas.get_or_insert_with(AtlasKey{ identity: 'second' }, mut builder) or { panic(err) }
	assert second[0].texture_id == first[0].texture_id
	third := atlas.get_or_insert_with(AtlasKey{ identity: 'third' }, mut builder) or { panic(err) }
	assert third[0].texture_id.index == 1 && counts.textures_created == 2
	fourth := atlas.get_or_insert_with(AtlasKey{ identity: 'fourth' }, mut builder) or { panic(err) }
	assert fourth[0].texture_id.index == 1 && counts.textures_created == 2
	assert counts.descriptors[0].size == Size{ width: 1024, height: 1024 }
	assert counts.descriptors[0].format == .a8_unorm && counts.descriptors[0].storage == .shared
}

fn remove_with_retained_view(counts &Counters) arc.Weak[NativeLease] {
	atlas := make_atlas(counts, false)
	mut builder := TileBuilder{}
	key := AtlasKey{ identity: 'only' }
	tile := (atlas.get_or_insert_with(key.clone(), mut builder) or { panic(err) })[0]
	view := atlas.metal_texture(tile.texture_id) or { panic('view') }
	weak := view.native.lease.downgrade()
	atlas.remove(&key)
	assert atlas.metal_texture(tile.texture_id) == none
	assert counts.textures_released == 0 && view.native_id() != 0
	assert counts.allocators_released == 1 && counts.deallocations == 1
	return weak
}

fn test_last_tile_removal_preserves_retained_view_then_releases_once() {
	mut counts := Counters{}
	weak := remove_with_retained_view(&counts)
	assert weak.upgrade() == none
	assert counts.textures_released == 1 && counts.devices_released == 1
}

fn test_partial_removal_and_free_slot_reuse() {
	mut counts := Counters{}
	atlas := make_atlas(&counts, false)
	mut builder := TileBuilder{}
	first_key := AtlasKey{ identity: 'a' }
	second_key := AtlasKey{ identity: 'b' }
	first := (atlas.get_or_insert_with(first_key.clone(), mut builder) or { panic(err) })[0]
	atlas.get_or_insert_with(second_key.clone(), mut builder) or { panic(err) }
	atlas.remove(&first_key)
	check_texture_present(&atlas, first.texture_id)
	atlas.remove(&second_key)
	assert atlas.metal_texture(first.texture_id) == none && counts.textures_released == 1
	reused := (atlas.get_or_insert_with(AtlasKey{ identity: 'c' }, mut builder) or { panic(err) })[0]
	assert reused.texture_id.index == first.texture_id.index
	atlas.remove(&first_key)
	assert counts.deallocations == 2
}

fn test_upload_layout_positive_dimensions_lengths_and_bounds() {
	for size in [Size{}, Size{ width: -1, height: 2 }, Size{ width: 2, height: 0 }] {
		bytes := []u8{}
		if _ := new_upload(.monochrome, size, &bytes) {
			assert false
		}
	}
	short := []u8{len: 15}
	if _ := new_upload(.polychrome, Size{ width: 2, height: 2 }, &short) {
		assert false
	}
	bytes := []u8{len: 16}
	upload := new_upload(.polychrome, Size{ width: 2, height: 2 }, &bytes) or { panic(err) }
	assert upload.bytes_per_row == 8 && upload.bytes.len == 16
	mut counts := Counters{}
	atlas := make_atlas(&counts, false)
	mut builder := TileBuilder{ bytes: []u8{len: 16 * 16 * 4} }
	tile := (atlas.get_or_insert_with(AtlasKey{ kind: .polychrome, identity: 'color' }, mut builder) or { panic(err) })[0]
	core := atlas.core.get()
	texture := &core.backend.lists[1].textures[int(tile.texture_id.index)].value[0]
	mut failed_origin := false
	texture.upload(Point{ x: -1 }, &upload) or { failed_origin = true }
	assert failed_origin
	mut failed_bounds := false
	texture.upload(Point{ x: 1023 }, &upload) or { failed_bounds = true }
	assert failed_bounds
	mono := new_upload(.monochrome, Size{ width: 2, height: 2 }, &bytes) or { panic(err) }
	mut failed_kind := false
	texture.upload(Point{}, &mono) or { failed_kind = true }
	assert failed_kind
	assert counts.descriptors[0].format == .bgra8_unorm && counts.descriptors[0].storage == .managed
}

fn test_empty_failed_build_and_failed_native_allocation_do_not_cache() {
	mut counts := Counters{}
	atlas := make_atlas(&counts, true)
	mut empty := TileBuilder{ empty: true }
	assert (atlas.get_or_insert_with(AtlasKey{ identity: 'empty' }, mut empty) or { panic(err) }).len == 0
	mut failing := TileBuilder{ fail: true }
	if _ := atlas.get_or_insert_with(AtlasKey{ identity: 'error' }, mut failing) {
		assert false
	}
	assert counts.textures_created == 0
	counts.fail_texture = true
	mut builder := TileBuilder{}
	if _ := atlas.get_or_insert_with(AtlasKey{ identity: 'retry' }, mut builder) {
		assert false
	}
	counts.fail_texture = false
	assert (atlas.get_or_insert_with(AtlasKey{ identity: 'retry' }, mut builder) or { panic(err) }).len == 1
	assert builder.calls == 2
}

fn test_clamp_and_oversize_allocation_failure() {
	mut counts := Counters{}
	atlas := make_atlas(&counts, false)
	core := atlas.core.get()
	mut backend := unsafe { core.backend }
	if _ := backend.allocate(Size{ width: 20000, height: 1 }, .monochrome) {
		assert false
	}
	assert counts.descriptors[0].size == Size{ width: 16384, height: 1024 }
}

fn check_texture_present(atlas &MetalAtlas, id TextureId) {
	view := atlas.metal_texture(id) or { panic('missing retained texture') }
	assert view.native_id() != 0
}
