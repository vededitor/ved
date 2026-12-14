// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/gpui_platform/benches/atlas_upload.rs.
module atlasuploadbench

import modules.platform.macos.metalatlas as ma
import modules.telemetry.benchmetrics

@[heap]
pub struct Entry implements Owned {
pub:
	key ma.AtlasKey
	bytes []u8
}

pub fn make_entry(kind ma.TextureKind, size ma.Size, index int) Entry {
	identity := match kind {
		.monochrome { 'atlas-upload-${index}:${size.width}x${size.height}' }
		.polychrome { 'image:${index}:0' }
		.subpixel { panic('unsupported subpixel texture') }
	}
	channels := if kind == .monochrome { 1 } else { 4 }
	mut bytes := []u8{cap: size.width * size.height * channels}
	for row in 0 .. size.height {
		for col in 0 .. size.width {
			value := u8(index * 73 + row * 31 + col * 17)
			bytes << value
			if kind == .polychrome {
				bytes << u8(int(value) + 53)
				bytes << u8(int(value) + 107)
				bytes << u8(255)
			}
		}
	}
	return Entry{ma.AtlasKey{kind, identity}, bytes}
}

pub struct Scene {
pub:
	tile ma.AtlasTile
	bounds ma.Bounds
	content_mask ma.Bounds
	// One sprite at order zero, with no animation or corner rounding.
	white_tint bool
	identity_transform bool
	grayscale bool
	opacity f32 = 1
}

fn tile_scene(tile ma.AtlasTile) Scene {
	bounds := ma.Bounds{size: tile.bounds.size}
	mono := tile.texture_id.kind == .monochrome
	return Scene{tile: tile, bounds: bounds, content_mask: bounds,
		white_tint: mono, identity_transform: mono}
}

struct Fixture implements Owned {
	atlas ma.MetalAtlas
	size ma.Size
	seed Entry
	entries []Entry
}

fn new_fixture(atlas ma.MetalAtlas, kind ma.TextureKind, size ma.Size, count int) Fixture {
	mut entries := []Entry{cap: count}
	for index in 0 .. count {
		entries << make_entry(kind, size, index)
	}
	return Fixture{atlas, size, make_entry(kind, size, count), entries}
}

struct Builder['a] {
	entry &'a Entry
	size ma.Size
mut:
	calls int
}

fn (mut b Builder['a]) build['a]() ![]ma.AtlasBuild {
	b.calls++
	return [ma.AtlasBuild{size: b.size, bytes: b.entry.bytes.clone()}]
}

fn (f &Fixture) insert['a](entry &'a Entry) !(ma.AtlasTile, int) {
	mut builder := Builder['a]{entry: entry, size: f.size}
	tiles := f.atlas.get_or_insert_with(ma.AtlasKey{entry.key.kind, entry.key.identity.clone()}, mut builder)!
	if tiles.len != 1 { return error('missing atlas tile') }
	return tiles[0], builder.calls
}

struct Batch['a] {
	fixture &'a Fixture
	texture ma.TextureId
	misses bool
mut:
	calls int
	tiles []ma.AtlasTile
}

fn (f &'a Fixture) prepare['a](misses bool) !Batch['a] {
	for entry in f.entries { f.atlas.remove(&entry.key) }
	f.atlas.remove(&f.seed.key)
	seed, mut calls := f.insert(&f.seed)!
	if calls != 1 { return error('seed was cached') }
	if !misses {
		for entry in f.entries {
			tile, built := f.insert(&entry)!
			calls += built
			if tile.texture_id != seed.texture_id { return error('preload split across textures') }
		}
		if calls != f.entries.len + 1 { return error('incomplete preload') }
	}
	return Batch{fixture: f, texture: seed.texture_id, misses: misses,
		tiles: []ma.AtlasTile{cap: f.entries.len}}
}

fn (mut b Batch['a]) run['a]() ! {
	for entry in b.fixture.entries {
		tile, built := b.fixture.insert(&entry)!
		b.calls += built
		b.tiles << tile
	}
}

// Explicitly check successful batches outside the timed region. Propagate
// insertion errors without masking them with a partial batch assertion.
fn (b &Batch['a]) check_batch['a]() ! {
	count := b.fixture.entries.len
	expected := if b.misses { count } else { 0 }
	if b.tiles.len != count || b.calls != expected { return error('unexpected atlas lookup counts') }
	for tile in b.tiles {
		if tile.texture_id != b.texture || tile.bounds.size != b.fixture.size {
			return error('unexpected atlas tile')
		}
	}
}

pub interface Renderer {
mut:
	render_scene_to_image(scene &Scene, size ma.Size) ![]u8
}

fn (f &Fixture) validate_pixels(mut renderer Renderer) ! {
	mut batch := f.prepare(true)!
	batch.run()!
	batch.check_batch()!
	for i, tile in batch.tiles {
		scene := tile_scene(tile)
		image := renderer.render_scene_to_image(&scene, f.size)!
		if image.len != f.size.width * f.size.height * 4 { return error('wrong readback size') }
		entry := &f.entries[i]
		for offset := 0; offset < image.len; offset += 4 {
			mono := tile.texture_id.kind == .monochrome
			base := if mono { offset / 4 } else { offset }
			if image[offset] != entry.bytes[base + if mono { 0 } else { 2 }]
				|| image[offset + 1] != entry.bytes[base + if mono { 0 } else { 1 }]
				|| image[offset + 2] != entry.bytes[base] || image[offset + 3] != 255 {
				return error('atlas pixel mismatch at entry ${i}, pixel ${offset / 4}')
			}
		}
	}
	mut hit := f.prepare(false)!
	hit.run()!
	hit.check_batch()!
}

pub struct Config {
pub:
	group string = 'atlas_upload'
	sample_size int = 30
	warm_up_seconds int = 1
	measurement_seconds int = 2
	plots bool
}

// The driver retains the current headless renderer, supplies its sprite atlas
// and returns zero iterations when the current Criterion case is finished.
pub interface Driver {
	Renderer
mut:
	begin_group(config Config)
	sprite_atlas() !ma.MetalAtlas
	begin_case(id string, elements int)
	next_sample() int
	start_timer()
	stop_timer()
	finish_group()
}

fn measure(f &Fixture, misses bool, name &string, mut driver Driver) ! {
	report := benchmetrics.metric_report()
	for {
		iterations := driver.next_sample()
		if iterations <= 0 { break }
		report.discard_pending()
		for _ in 0 .. iterations {
			mut batch := f.prepare(misses)!
			driver.start_timer()
			batch.run() or {
				driver.stop_timer()
				return err
			}
			driver.stop_timer()
			batch.check_batch()!
		}
		report.record_sample(u64(iterations) * u64(f.entries.len))
	}
	eprintln('${*name}: secondary metrics per atlas lookup')
	indent := '  '
	report.print(&indent)
}

fn run_group(mut driver Driver) ! {
	driver.begin_group(Config{})
	defer { driver.finish_group() }
	for kind in [ma.TextureKind.monochrome, .polychrome] {
		format := if kind == .monochrome { 'a8' } else { 'bgra8' }
		for size in [ma.Size{1, 1}, ma.Size{3, 2}, ma.Size{16, 16}, ma.Size{256, 256}] {
			count := if size.width == 256 { 8 } else { 128 }
			fixture := new_fixture(driver.sprite_atlas()!, kind, size, count)
			fixture.validate_pixels(mut driver)!
			for misses in [true, false] {
				mode := if misses { 'miss' } else { 'hit' }
				name := '${mode}_${format}/${size.width}x${size.height}'
				driver.begin_case('${name}_${count}', count)
				measure(&fixture, misses, &name, mut driver)!
			}
		}
	}
}

pub fn atlas_upload(mut driver Driver) ! {
	$if !macos { return error('this benchmark requires Metal') }
	$if !prod { return error('use a production build for atlas upload benchmarks') }
	run_group(mut driver)!
}
