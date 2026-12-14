// vtest vflags: -ownership
module directxatlas

struct Counters {
mut:
	textures_created    int
	textures_released   int
	views_created       int
	views_released      int
	allocators_released int
	devices_released    int
	uploads             int
	deallocations       int
	fail_texture        bool
	fail_view           bool
	fail_allocator      bool
	null_view           bool
	descriptors         []TextureDescriptor
}

@[heap]
struct FakeTexture {
	stats &Counters @[required]
mut:
	references int = 1
}

@[heap]
struct FakeView {
	texture &FakeTexture @[required]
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
	mut texture := unsafe { &FakeTexture(voidptr(id)) }
	texture.references--
	if texture.references == 0 {
		mut counts := unsafe { texture.stats }
		counts.textures_released++
		unsafe { free(texture) }
	}
}

fn release_view(id u64) {
	view := unsafe { &FakeView(voidptr(id)) }
	mut counts := unsafe { view.texture.stats }
	counts.views_released++
	release_texture(u64(voidptr(view.texture)))
	unsafe { free(view) }
}

fn release_allocator(id u64) {
	value := unsafe { &FakeAllocator(voidptr(id)) }
	mut counts := unsafe { value.stats }
	counts.allocators_released++
	unsafe { free(value) }
}

fn create_texture(id u64, descriptor &TextureDescriptor) !NativeHandle {
	mut counts := unsafe { &Counters(voidptr(id)) }
	if counts.fail_texture { return error('device lost') }
	assert descriptor.mip_levels == 1 && descriptor.array_size == 1
	assert descriptor.sample_count == 1 && descriptor.sample_quality == 0
	assert descriptor.default_usage && descriptor.shader_resource
	assert descriptor.cpu_access_flags == 0 && descriptor.misc_flags == 0
	counts.textures_created++
	counts.descriptors << *descriptor
	texture := &FakeTexture{ stats: counts }
	return native_handle(u64(voidptr(texture)), release_texture)
}

fn create_view(id u64, texture_id u64) ![]NativeHandle {
	mut counts := unsafe { &Counters(voidptr(id)) }
	if counts.fail_view { return error('view creation failed') }
	if counts.null_view { return []NativeHandle{} }
	mut texture := unsafe { &FakeTexture(voidptr(texture_id)) }
	texture.references++
	counts.views_created++
	view := &FakeView{ texture: texture }
	return [native_handle(u64(voidptr(view)), release_view)]
}

fn create_allocator(id u64, size Size) !Allocator {
	counts := unsafe { &Counters(voidptr(id)) }
	if counts.fail_allocator { return error('allocator failed') }
	value := &FakeAllocator{ stats: counts, size: size }
	return allocator(native_handle(u64(voidptr(value)), release_allocator), AllocatorApi{ allocate: allocate_rectangle, deallocate: deallocate_rectangle })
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

fn upload_texture(context_id u64, texture_id u64, bounds Bounds, bytes &[]u8, row u32) {
	mut counts := unsafe { &Counters(voidptr(context_id)) }
	texture := unsafe { &FakeTexture(voidptr(texture_id)) }
	assert voidptr(texture.stats) == voidptr(counts)
	assert bounds.origin.x >= 0 && bounds.origin.y >= 0
	assert u64(bytes.len) >= u64(row) * u64(bounds.size.height)
	counts.uploads++
}

fn make_atlas(counts &Counters) DirectXAtlas {
	device := native_handle(u64(voidptr(counts)), release_device)
	context := native_handle(u64(voidptr(counts)), release_device)
	return new(&device, &context, TextureApi{ create_texture: create_texture, create_view: create_view, create_allocator: create_allocator, upload: upload_texture })
}

struct TileBuilder {
mut:
	calls int
	size  Size = Size{ width: 16, height: 16 }
	bytes []u8 = []u8{len: 1024, init: 5}
	empty bool
}

fn (mut build TileBuilder) build() ![]AtlasBuild {
	build.calls++
	if build.empty { return []AtlasBuild{} }
	return [AtlasBuild{ size: build.size, bytes: build.bytes.clone() }]
}

fn test_three_formats_cache_and_reverse_allocation() {
	mut counts := Counters{}
	atlas := make_atlas(&counts)
	mut builder := TileBuilder{}
	for kind in [TextureKind.monochrome, .polychrome, .subpixel] {
		key := AtlasKey{ kind: kind, identity: 'same' }
		first := atlas.get_or_insert_with(key.clone(), mut builder) or { panic(err) }
		again := atlas.get_or_insert_with(key.clone(), mut builder) or { panic(err) }
		assert first == again && first[0].texture_id.kind == kind
	}
	assert builder.calls == 3 && counts.uploads == 3
	assert counts.descriptors[0].format == .r8_unorm
	assert counts.descriptors[1].format == .bgra8_unorm
	assert counts.descriptors[2].format == .rgba8_unorm
	atlas.get_or_insert_with(AtlasKey{ identity: 'second' }, mut builder) or { panic(err) }
	third := (atlas.get_or_insert_with(AtlasKey{ identity: 'third' }, mut builder) or { panic(err) })[0]
	fourth := (atlas.get_or_insert_with(AtlasKey{ identity: 'fourth' }, mut builder) or { panic(err) })[0]
	assert third.texture_id.index == 1 && fourth.texture_id.index == 1
}

fn retained_view_after_removal(counts &Counters) TextureView {
	atlas := make_atlas(counts)
	mut builder := TileBuilder{}
	key := AtlasKey{ identity: 'only' }
	tile := (atlas.get_or_insert_with(key.clone(), mut builder) or { panic(err) })[0]
	view := atlas.get_texture_view(tile.texture_id) or { panic('view') }
	atlas.remove(&key)
	assert atlas.get_texture_view(tile.texture_id) == none
	assert counts.views_released == 0 && counts.textures_released == 0
	assert counts.allocators_released == 1
	return view
}

fn test_view_outlives_atlas_and_releases_native_resources_once() {
	mut counts := Counters{}
	mut view := retained_view_after_removal(&counts)
	assert (view.native_id() or { 0 }) != 0
	assert counts.devices_released == 2 && counts.views_released == 0
	view.drop()
	assert counts.views_released == 1 && counts.textures_released == 1, '${counts}'
}

fn test_partial_removal_slot_reuse_and_nullable_view() {
	mut counts := Counters{ null_view: true }
	atlas := make_atlas(&counts)
	mut builder := TileBuilder{}
	a := AtlasKey{ identity: 'a' }
	b := AtlasKey{ identity: 'b' }
	first := (atlas.get_or_insert_with(a.clone(), mut builder) or { panic(err) })[0]
	atlas.get_or_insert_with(b.clone(), mut builder) or { panic(err) }
	view := atlas.get_texture_view(first.texture_id) or { panic('outer view') }
	assert view.native_id() == none
	atlas.remove(&a)
	assert counts.textures_released == 0
	atlas.remove(&b)
	assert counts.textures_released == 1
	reused := (atlas.get_or_insert_with(AtlasKey{ identity: 'c' }, mut builder) or { panic(err) })[0]
	assert reused.texture_id.index == first.texture_id.index
}

fn test_short_upload_skips_copy_but_preserves_inserted_tile() {
	mut counts := Counters{}
	atlas := make_atlas(&counts)
	mut builder := TileBuilder{ bytes: [u8(1)] }
	key := AtlasKey{ kind: .polychrome, identity: 'short' }
	first := atlas.get_or_insert_with(key.clone(), mut builder) or { panic(err) }
	assert first.len == 1 && counts.uploads == 0
	again := atlas.get_or_insert_with(key.clone(), mut builder) or { panic(err) }
	assert again == first && builder.calls == 1
}

fn test_native_creation_failures_release_partial_resources() {
	mut counts := Counters{ fail_texture: true }
	atlas := make_atlas(&counts)
	mut builder := TileBuilder{}
	if _ := atlas.get_or_insert_with(AtlasKey{ identity: 'failed' }, mut builder) {
		assert false
	}
	assert counts.textures_created == 0
	counts.fail_texture = false
	counts.fail_view = true
	if _ := atlas.get_or_insert_with(AtlasKey{ identity: 'failed' }, mut builder) {
		assert false
	}
	assert counts.textures_created == 1 && counts.textures_released == 1, '${counts}'
	counts.fail_view = false
	counts.fail_allocator = true
	if _ := atlas.get_or_insert_with(AtlasKey{ identity: 'failed' }, mut builder) {
		assert false
	}
	assert counts.views_released == 1 && counts.textures_released == 2
	counts.fail_allocator = false
	assert (atlas.get_or_insert_with(AtlasKey{ identity: 'failed' }, mut builder) or { panic(err) }).len == 1
	assert builder.calls == 4
}

fn test_device_loss_clears_cache_and_old_view_stays_alive() {
	mut old_counts := Counters{}
	mut new_counts := Counters{}
	atlas := make_atlas(&old_counts)
	mut builder := TileBuilder{}
	key := AtlasKey{ identity: 'image' }
	old := (atlas.get_or_insert_with(key.clone(), mut builder) or { panic(err) })[0]
	mut view := atlas.get_texture_view(old.texture_id) or { panic('view') }
	device := native_handle(u64(voidptr(&new_counts)), release_device)
	context := native_handle(u64(voidptr(&new_counts)), release_device)
	atlas.handle_device_lost(&device, &context)
	assert atlas.get_texture_view(old.texture_id) == none
	assert old_counts.devices_released == 2 && old_counts.allocators_released == 1
	assert old_counts.views_released == 0 && old_counts.textures_released == 0
	assert (view.native_id() or { 0 }) != 0
	view.drop()
	assert old_counts.views_released == 1 && old_counts.textures_released == 1, '${old_counts}'
	assert (atlas.get_or_insert_with(key.clone(), mut builder) or { panic(err) }).len == 1
	assert builder.calls == 2 && new_counts.textures_created == 1 && new_counts.uploads == 1
}
