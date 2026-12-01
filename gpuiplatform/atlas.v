// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import sync.arc

pub fn atlas_texture_kind(key &AtlasKey) AtlasTextureKind {
	return match key {
		RenderGlyphParams {
			if key.is_emoji {
				.polychrome
			} else if key.subpixel_rendering {
				.subpixel
			} else {
				.monochrome
			}
		}
		RenderSvgParams { .monochrome }
		RenderImageParams { .polychrome }
	}
}

pub fn atlas_glyph_key(value RenderGlyphParams) AtlasKey { return AtlasKey(value) }

pub fn atlas_svg_key(value RenderSvgParams) AtlasKey { return AtlasKey(value) }

pub fn atlas_image_key(value RenderImageParams) AtlasKey { return AtlasKey(value) }

pub fn clone_atlas_key(value &AtlasKey) AtlasKey {
	return match value {
		RenderGlyphParams { AtlasKey(value) }
		RenderImageParams { AtlasKey(value) }
		RenderSvgParams {
			AtlasKey(RenderSvgParams{ path: value.path.clone(), width: value.width, height: value.height })
		}
	}
}

pub struct AtlasBuild {
pub:
	size  DeviceSize
	bytes []u8
}

pub interface AtlasBuilder {
mut:
	build() ![]AtlasBuild
}

pub interface AtlasBackend {
mut:
	insert(kind AtlasTextureKind, size DeviceSize, bytes &[]u8) !AtlasTile
	remove(tile AtlasTile)
}

pub interface PlatformAtlas {
	get_or_insert_with(key AtlasKey, mut build AtlasBuilder) ![]AtlasTile
	remove(key &AtlasKey)
	contains(key &AtlasKey) bool
}

struct AtlasEntry {
	key  AtlasKey
	tile AtlasTile
}

pub struct AtlasState[B] {
mut:
	tiles []AtlasEntry
pub mut:
	backend B
}

pub fn new_atlas_state[B](backend B) AtlasState[B] { return AtlasState[B]{ backend: backend } }

pub fn default_atlas_state[B]() AtlasState[B] { return new_atlas_state(B{}) }

pub fn atlas_contains[B](state &AtlasState[B], key &AtlasKey) bool {
	for entry in state.tiles { if entry.key == *key { return true } }
	return false
}

pub fn clear_atlas[B](mut state AtlasState[B], reset_backend fn (mut B)) {
	state.tiles.clear()
	reset_backend(mut state.backend)
}

pub fn atlas_get_or_insert[B](mut state AtlasState[B], key AtlasKey, mut build AtlasBuilder) ![]AtlasTile {
	for entry in state.tiles { if entry.key == key { return [entry.tile] } }
	profile_atlas_new_tile()
	mut built := build.build()!
	if built.len == 0 { return []AtlasTile{} }
	// The key is installed only after both builder and backend succeed.
	value := built.pop()
	tile := state.backend.insert(atlas_texture_kind(&key), value.size, &value.bytes)!
	state.tiles << AtlasEntry{ key: key, tile: tile }
	return [tile]
}

pub fn atlas_remove[B](mut state AtlasState[B], key &AtlasKey) {
	for i, entry in state.tiles {
		if entry.key == *key {
			tile := entry.tile
			state.tiles.delete(i)
			state.backend.remove(tile)
			return
		}
	}
}

pub struct HeadlessAtlasBackend {
pub mut:
	next_id u32
}

pub fn (mut backend HeadlessAtlasBackend) insert(kind AtlasTextureKind, size DeviceSize, bytes &[]u8) !AtlasTile {
	backend.next_id++
	texture_id := backend.next_id
	backend.next_id++
	return AtlasTile{ texture_id: AtlasTextureId{ index: texture_id, kind: kind }, tile_id: TileId{ value: backend.next_id }, bounds: DeviceBounds{ size: size } }
}

pub fn (mut backend HeadlessAtlasBackend) remove(tile AtlasTile) {}

struct HeadlessAtlasData {
mut:
	state AtlasState[HeadlessAtlasBackend]
}

struct HeadlessAtlasCore implements Drop {
mut:
	state shared HeadlessAtlasData
}

pub struct HeadlessAtlas implements Drop {
	core arc.Arc[HeadlessAtlasCore]
}

pub fn new_headless_atlas() HeadlessAtlas {
	return HeadlessAtlas{ core: arc.new(HeadlessAtlasCore{}) }
}

pub fn clone_headless_atlas(atlas &HeadlessAtlas) HeadlessAtlas {
	return HeadlessAtlas{ core: atlas.core.clone() }
}

pub fn (atlas &HeadlessAtlas) clone() HeadlessAtlas { return clone_headless_atlas(atlas) }

pub fn headless_get_or_insert(atlas &HeadlessAtlas, key AtlasKey, mut build AtlasBuilder) ![]AtlasTile {
	core := atlas.core.get()
	lock core.state {
		return atlas_get_or_insert(mut core.state.state, key, mut build)
	}
}

pub fn (atlas &HeadlessAtlas) get_or_insert_with(key AtlasKey, mut build AtlasBuilder) ![]AtlasTile {
	return headless_get_or_insert(atlas, key, mut build)
}

pub fn headless_remove(atlas &HeadlessAtlas, key &AtlasKey) {
	core := atlas.core.get()
	lock core.state {
		atlas_remove(mut core.state.state, key)
	}
}

pub fn (atlas &HeadlessAtlas) remove(key &AtlasKey) { headless_remove(atlas, key) }

pub fn headless_contains(atlas &HeadlessAtlas, key &AtlasKey) bool {
	core := atlas.core.get()
	rlock core.state {
		return atlas_contains(&core.state.state, key)
	}
}

@[markused]
fn (mut core HeadlessAtlasCore) drop() {
	lock core.state {
		core.state.state.tiles.clear()
	}
}

@[markused]
pub fn (mut atlas HeadlessAtlas) drop() { atlas.core.drop() }

// A zero-or-one owning slot retains Option<T> semantics while allowing explicit
// transfers from a drained texture list. A scoped callback replaces iter_mut;
// indices can be visited in either direction and no mutable borrow escapes.
pub struct TextureSlot[T] {
pub mut:
	value []T
}

pub struct AtlasTextureList[T] {
pub mut:
	textures  []TextureSlot[T]
	free_list []int
}

pub fn new_texture_list[T]() AtlasTextureList[T] { return AtlasTextureList[T]{} }

pub fn texture_at[T, R](list &AtlasTextureList[T], index int, mut reader R) {
	reader.read(&list.textures[index])
}

pub fn drain_textures[T](mut list AtlasTextureList[T]) []TextureSlot[T] {
	list.free_list.clear()
	mut values := []TextureSlot[T]{}
	for list.textures.len > 0 { values << list.textures.pop_left() }
	return values
}

pub fn for_each_texture_mut[T, R](mut list AtlasTextureList[T], reverse bool, mut visitor R) {
	for offset in 0 .. list.textures.len {
		i := if reverse { list.textures.len - 1 - offset } else { offset }
		if list.textures[i].value.len > 0 { visitor.visit(mut list.textures[i].value[0]) }
	}
}

pub fn default_platform_atlas_contains(key &AtlasKey) bool { return false }

pub fn (atlas &HeadlessAtlas) contains(key &AtlasKey) bool { return headless_contains(atlas, key) }

// The profiling crate is an external instrumentation dependency. A host may
// replace this hook; it is called only for the cache-miss allocation scope.
pub fn profile_atlas_new_tile() {}
