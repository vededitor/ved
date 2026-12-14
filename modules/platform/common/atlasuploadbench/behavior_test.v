// vtest vflags: -ownership
module atlasuploadbench

import modules.platform.macos.metalatlas as ma

fn test_wrapping_pixels_and_keys() {
	size := ma.Size{3, 2}
	a := make_entry(.monochrome, size, 3)
	assert a.key.identity == 'atlas-upload-3:3x2'
	assert a.bytes == [u8(219), 236, 253, 250, 11, 28]
	b := make_entry(.polychrome, size, 3)
	assert b.key.identity == 'image:3:0'
	assert b.bytes[..4] == [u8(219), 16, 70, 255]
	assert b.bytes[20..] == [u8(28), 81, 135, 255]
}

// Native handles borrow the test driver's storage until the fixture is dropped.
@[heap]
struct Storage {
mut:
	next int
	pixels [][]u8
	uploads int
}

fn release(_ u64) {}

fn texture(id u64, _ &ma.TextureDescriptor) !ma.NativeHandle {
	mut s := unsafe { &Storage(voidptr(id)) }
	s.next = 0
	s.pixels.clear()
	return ma.native_handle(id, release)
}

fn allocate(id u64, size ma.Size) ?ma.Allocation {
	mut s := unsafe { &Storage(voidptr(id)) }
	cols := 1024 / size.width
	index := s.next
	s.next++
	return ma.Allocation{u32(index), ma.Point{index % cols * size.width, index / cols * size.height}}
}

fn deallocate(_ u64, _ u32) {}

fn allocator(id u64, _ ma.Size) !ma.Allocator {
	return ma.allocator(ma.native_handle(id, release), ma.AllocatorApi{
		allocate: allocate
		deallocate: deallocate
	})
}

fn upload(id u64, origin ma.Point, size ma.Size, bytes &[]u8, stride u64) ! {
	mut s := unsafe { &Storage(voidptr(id)) }
	assert int(stride) * size.height == bytes.len
	assert origin.x / size.width + origin.y / size.height * (1024 / size.width) == s.pixels.len
	s.pixels << bytes.clone()
	s.uploads++
}

struct TestDriver {
mut:
	storage &Storage = &Storage{}
	cases int
	atlases int
	readbacks int
	samples int
	timed bool
	timers int
	before int
	expected int
	finished bool
	corrupt bool
}

fn (mut d TestDriver) sprite_atlas() !ma.MetalAtlas {
	d.atlases++
	return ma.new(ma.native_handle(u64(voidptr(d.storage)), release), true,
		ma.TextureApi{create_texture: texture, create_allocator: allocator, upload: upload})
}

fn (mut d TestDriver) render_scene_to_image(scene &Scene, size ma.Size) ![]u8 {
	assert !d.timed && scene.bounds == scene.content_mask
	assert scene.bounds.origin == ma.Point{} && scene.bounds.size == size
	assert !scene.grayscale && scene.opacity == 1
	mono := scene.tile.texture_id.kind == .monochrome
	assert scene.white_tint == mono && scene.identity_transform == mono
	d.readbacks++
	bytes := &d.storage.pixels[scene.tile.tile_id]
	mut result := []u8{cap: size.width * size.height * 4}
	for i in 0 .. size.width * size.height {
		if mono {
			value := (*bytes)[i]
			result << value
			result << value
			result << value
		} else {
			result << (*bytes)[i * 4 + 2]
			result << (*bytes)[i * 4 + 1]
			result << (*bytes)[i * 4]
		}
		result << u8(255)
	}
	if d.corrupt { result[0] ^= 1 }
	return result
}

fn (mut d TestDriver) begin_group(config Config) {
	assert config.group == 'atlas_upload' && config.sample_size == 30
	assert config.warm_up_seconds == 1 && config.measurement_seconds == 2 && !config.plots
}

fn (mut d TestDriver) begin_case(id string, elements int) {
	mode := if d.cases % 2 == 0 { 'miss' } else { 'hit' }
	format := if d.cases < 8 { 'a8' } else { 'bgra8' }
	dimensions := ['1x1', '3x2', '16x16', '256x256']
	index := d.cases / 2 % 4
	assert elements == if index == 3 { 8 } else { 128 }
	assert id == '${mode}_${format}/${dimensions[index]}_${elements}'
	d.expected = if mode == 'miss' { elements } else { 0 }
	d.cases++
	d.samples = 0
}

fn (mut d TestDriver) next_sample() int {
	d.samples++
	return if d.samples == 1 { 2 } else { 0 }
}

fn (mut d TestDriver) start_timer() {
	assert !d.timed
	d.timed = true
	d.before = d.storage.uploads
}

fn (mut d TestDriver) stop_timer() {
	assert d.timed
	assert d.storage.uploads - d.before == d.expected
	d.timed = false
	d.timers++
}

fn (mut d TestDriver) finish_group() {
	assert !d.timed
	d.finished = true
}

fn test_all_cases_with_metal_atlas() ! {
	mut driver := TestDriver{}
	$if macos && prod {
		atlas_upload(mut driver)!
	} $else {
		run_group(mut driver)!
	}
	assert driver.finished && driver.cases == 16 && driver.atlases == 8
	assert driver.timers == 32 && driver.readbacks == 784
}

fn test_corrupt_readback_stops_before_timing() {
	mut driver := TestDriver{corrupt: true}
	run_group(mut driver) or {
		assert err.msg().contains('pixel mismatch')
		assert driver.finished && driver.cases == 0 && driver.timers == 0
		return
	}
	assert false
}
