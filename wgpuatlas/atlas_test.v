// vtest vflags: -ownership
module wgpuatlas

import sync.arc

struct Recorder {
	created       arc.Atomic[int]
	texture_drops arc.Atomic[int]
	view_drops    arc.Atomic[int]
	writes        arc.Atomic[int]
	row_bytes     arc.Atomic[int]
	first_byte    arc.Atomic[int]
	last_width    arc.Atomic[int]
	last_format   arc.Atomic[int]
}

fn new_recorder() Recorder {
	return Recorder{arc.new_atomic(0), arc.new_atomic(0), arc.new_atomic(0), arc.new_atomic(0), arc.new_atomic(0), arc.new_atomic(0), arc.new_atomic(0), arc.new_atomic(0)}
}

fn (record &Recorder) clone() Recorder {
	return Recorder{record.created.clone(), record.texture_drops.clone(), record.view_drops.clone(), record.writes.clone(), record.row_bytes.clone(), record.first_byte.clone(), record.last_width.clone(), record.last_format.clone()}
}

fn (record &Recorder) create_texture(descriptor &TextureDescriptor) u64 {
	assert descriptor.label == 'atlas' && descriptor.dimension == 'D2'
	assert descriptor.depth_or_array_layers == 1 && descriptor.mip_level_count == 1 && descriptor.sample_count == 1
	assert descriptor.texture_binding && descriptor.copy_destination && descriptor.view_formats.len == 0
	record.last_width.store(descriptor.size.width)
	record.last_format.store(int(descriptor.format))
	return u64(record.created.add(1) + 1)
}

fn (_ &Recorder) create_view(texture u64) u64 { return texture + 1000 }

fn (record &Recorder) release_texture(_ u64) { record.texture_drops.add(1) }

fn (record &Recorder) release_view(_ u64) { record.view_drops.add(1) }

fn (record &Recorder) write_texture(write &TextureWrite) {
	assert write.mip_level == 0 && write.origin_z == 0 && write.aspect == 'All'
	assert write.offset == 0 && write.rows_per_image == none && write.depth_or_array_layers == 1
	record.writes.add(1)
	record.row_bytes.store(int(write.bytes_per_row))
	if write.data.len > 0 { record.first_byte.store(int(write.data[0])) }
}

struct Builder {
mut:
	count   int
	size    Size = Size{1, 1}
	bytes   []u8 = [u8(0x10), 0x20, 0x30, 0x40]
	present bool = true
	fail    bool
}

fn (mut builder Builder) build() !BuildData {
	builder.count++
	if builder.fail { return error('rasterization failed') }
	return BuildData{builder.present, builder.size, builder.bytes.clone()}
}

fn insert_tile(atlas &WgpuAtlas, key AtlasKey, mut builder Builder) AtlasTile {
	result := atlas.get_or_insert_with(key, mut builder) or { panic(err) }
	return result.tile or { panic('expected a tile') }
}

fn test_cache_swizzling_and_upload_layout() {
	record := new_recorder()
	context := new_context(record.clone(), 4096, .rgba8_unorm)
	atlas := from_context(&context)
	key := AtlasKey{'image', .polychrome}
	mut builder := Builder{}
	first := insert_tile(&atlas, key.clone(), mut builder)
	second := insert_tile(&atlas, key.clone(), mut builder)
	assert first == second && builder.count == 1
	assert record.created.load() == 1 && record.writes.load() == 0
	atlas.before_frame()
	assert record.writes.load() == 1 && record.row_bytes.load() == 4
	assert record.first_byte.load() == 0x30
	atlas.before_frame()
	assert record.writes.load() == 1
	assert atlas.get_texture_info(first.texture_id) != none
	atlas.remove(&key)
	assert atlas.get_texture_info(first.texture_id) == none
}

fn test_removed_texture_upload_is_cancelled_and_ids_get_new_generations() {
	record := new_recorder()
	context := new_context(record.clone(), 4096, .bgra8_unorm)
	atlas := from_context(&context)
	key := AtlasKey{'old', .polychrome}
	mut builder := Builder{}
	old_tile := insert_tile(&atlas, key.clone(), mut builder)
	old_info := atlas.get_texture_info(old_tile.texture_id) or { panic('missing texture') }
	atlas.remove(&key)
	atlas.before_frame()
	assert record.writes.load() == 0
	assert atlas.get_texture_info(old_tile.texture_id) == none
	new_tile := insert_tile(&atlas, AtlasKey{'new', .polychrome}, mut builder)
	new_info := atlas.get_texture_info(new_tile.texture_id) or { panic('missing reused texture') }
	assert old_tile.texture_id == new_tile.texture_id
	assert old_info.generation != new_info.generation
	assert old_info.view.id() != new_info.view.id()
}

fn test_deallocated_space_is_reused_without_releasing_keeper_texture() {
	record := new_recorder()
	context := new_context(record.clone(), 4096, .bgra8_unorm)
	atlas := from_context(&context)
	mut small := Builder{ size: Size{64, 64}, bytes: []u8{len: 64 * 64 * 4} }
	mut large := Builder{ size: Size{700, 700}, bytes: []u8{len: 700 * 700 * 4} }
	keeper := insert_tile(&atlas, AtlasKey{'keeper', .polychrome}, mut small)
	first_key := AtlasKey{'first', .polychrome}
	first := insert_tile(&atlas, first_key.clone(), mut large)
	assert first.texture_id == keeper.texture_id
	atlas.remove(&first_key)
	second := insert_tile(&atlas, AtlasKey{'second', .polychrome}, mut large)
	assert second.texture_id == keeper.texture_id
	assert record.created.load() == 1 && record.texture_drops.load() == 0
}

fn retained_view(record &Recorder) WgpuTextureInfo {
	context := new_context(record.clone(), 4096, .bgra8_unorm)
	atlas := from_context(&context)
	mut builder := Builder{}
	key := AtlasKey{'retained', .polychrome}
	tile := insert_tile(&atlas, key.clone(), mut builder)
	view := atlas.get_texture_info(tile.texture_id) or { panic('missing view') }
	atlas.remove(&key)
	assert record.texture_drops.load() == 0
	assert view.view.lease.strong_count() == 1, 'retained owners=${view.view.lease.strong_count()}'
	return view
}

fn release_view(info WgpuTextureInfo) {
	assert info.view.id() > 1000
}

fn test_cloned_native_view_retains_texture_after_atlas_drop() {
	record := new_recorder()
	view := retained_view(&record)
	assert view.view.lease.strong_count() == 1, 'returned owners=${view.view.lease.strong_count()}'
	assert record.texture_drops.load() == 0 && record.view_drops.load() == 0
	release_view(view)
	assert record.texture_drops.load() == 1 && record.view_drops.load() == 1, 'textures=${record.texture_drops.load()} views=${record.view_drops.load()}'
}

fn test_clear_device_loss_formats_limits_and_builder_outcomes() {
	first_record := new_recorder()
	first_context := new_context(first_record.clone(), 2048, .bgra8_unorm)
	atlas := from_context(&first_context)
	mut builder := Builder{}
	monochrome := insert_tile(&atlas, AtlasKey{'mono', .monochrome}, mut builder)
	assert first_record.last_format.load() == int(TextureFormat.r8_unorm)
	atlas.before_frame()
	assert first_record.row_bytes.load() == 1
	atlas.clear()
	assert atlas.get_texture_info(monochrome.texture_id) == none
	second_record := new_recorder()
	second_context := new_context(second_record.clone(), 4096, .rgba8_unorm)
	atlas.handle_device_lost(&second_context)
	subpixel := insert_tile(&atlas, AtlasKey{'subpixel', .subpixel}, mut builder)
	assert subpixel.texture_id.kind == .subpixel
	assert second_record.last_format.load() == int(TextureFormat.rgba8_unorm)
	atlas.before_frame()
	assert second_record.writes.load() == 1 && first_record.writes.load() == 1
	mut empty := Builder{ present: false }
	missing := atlas.get_or_insert_with(AtlasKey{'empty', .monochrome}, mut empty) or { panic(err) }
	assert missing.tile == none && empty.count == 1
	mut failed := Builder{ fail: true }
	atlas.get_or_insert_with(AtlasKey{'failed', .monochrome}, mut failed) or {
		assert err.msg() == 'rasterization failed'
	}
	mut oversized := Builder{ size: Size{2500, 2500}, bytes: []u8{} }
	atlas.get_or_insert_with(AtlasKey{'oversized', .polychrome}, mut oversized) or {
		assert err.msg() == 'failed to allocate'
		assert second_record.last_width.load() == 2048
		return
	}
	assert false
}

fn test_swizzle_copies_only_complete_pixels_and_conversions_are_exact() {
	bytes := [u8(0x10), 0x20, 0x30, 0x40, 0xaa, 0xbb, 0xcc, 0xdd, 0xee]
	assert swizzle_upload_data(&bytes, .rgba8_unorm) == [u8(0x30), 0x20, 0x10, 0x40, 0xcc, 0xbb,
		0xaa, 0xdd, 0xee]
	assert swizzle_upload_data(&bytes, .bgra8_unorm) == bytes
	assert swizzle_upload_data(&bytes, .r8_unorm) == bytes
	assert bytes[0] == 0x10
	assert device_size_to_etagere(Size{3, 5}) == Size{3, 5}
	assert etagere_point_to_device(Point{7, 9}) == Point{7, 9}
}

fn concurrent_insert(atlas &WgpuAtlas) AtlasTile {
	mut builder := Builder{}
	return insert_tile(atlas, AtlasKey{'concurrent', .polychrome}, mut builder)
}

fn test_mutex_serializes_concurrent_cache_misses() {
	thread_record := new_recorder()
	thread_context := new_context(thread_record.clone(), 4096, .bgra8_unorm)
	thread_atlas := from_context(&thread_context)
	first := spawn concurrent_insert(&thread_atlas)
	second := spawn concurrent_insert(&thread_atlas)
	first_tile := first.wait()
	second_tile := second.wait()
	assert first_tile == second_tile
	assert thread_record.created.load() == 1
	thread_atlas.before_frame()
	assert thread_record.writes.load() == 1
}

fn test_stale_upload_without_a_texture_is_drained() {
	record := new_recorder()
	context := new_context(record.clone(), 4096, .bgra8_unorm)
	mut textures := WgpuAtlasTextures{
		device: context.device.clone()
		queue: context.queue.clone()
		pending_uploads: [PendingUpload{
			id: AtlasTextureId{0, .polychrome}
			bounds: Bounds{ size: Size{1, 1} }
			data: [u8(1), 2, 3, 4]
		}]
	}
	textures.flush_uploads()
	assert textures.pending_uploads.len == 0
	assert record.writes.load() == 0
}
