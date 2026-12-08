// SPDX-License-Identifier: Apache-2.0
module gpuisvgrenderer

import sync.arc

pub const max_owned_font_bytes = u64(64 * 1024 * 1024)
pub const max_cached_fallback_faces = 16 * 1024

pub struct FileSource implements IClone { pub: path string }
pub struct BinarySource implements IClone { pub: data arc.Arc[[]u8] }
pub type FontSource = FileSource | BinarySource
pub struct FontFace implements IClone {
pub:
	id u64
	index u32
	families []string
	source FontSource
}
pub struct FontCollection implements IClone {
pub mut:
	faces []FontFace
	generic_families map[string]string
}
pub struct SelectedFont { pub: id ?u64 }

pub struct FontRequest implements IClone {
pub:
	families []string
	weight int = 400
	stretch string = 'normal'
	style string = 'normal'
}
pub struct FontDatabase {
pub mut:
	database arc.Arc[FontCollection]
	owned_faces map[u64]u64
	remaining_owned_bytes u64 = max_owned_font_bytes
}
struct CacheEntry { id ?u64 }
struct CacheState { mut: faces map[string]CacheEntry }
pub struct FallbackCache { mut: state shared CacheState }
pub fn new_fallback_cache() FallbackCache { return FallbackCache{state: CacheState{}} }

pub fn emoji_font_families() []string {
	$if macos { return ['Apple Color Emoji', '.AppleColorEmojiUI'] }
	$if windows { return ['Segoe UI Emoji', 'Segoe UI Symbol'] }
	$if linux || freebsd { return ['Noto Color Emoji', 'Emoji One', 'Twitter Color Emoji', 'JoyPixels'] }
	return []string{}
}

pub fn is_emoji_presentation(character rune, host &Host) bool { return host.emoji_presentation(character) }

pub fn font_has_char(database &FontCollection, id u64, character rune, host &Host) bool {
	for face in database.faces {
		if face.id == id { return host.face_has_char(&face, character) }
	}
	return false
}

pub fn select_emoji_font(character rune, excluded &[]u64, database &FontCollection, families &[]string, host &Host) ?u64 {
	for family in families {
		request := FontRequest{families: [family.clone()]}
		id := host.query_font(database, &request) or { continue }
		if id in excluded || !font_has_char(database, id, character, host) { continue }
		return id
	}
	return none
}

pub fn (mut fonts FontDatabase) owned_face(mut database arc.Arc[FontCollection], id u64, host &Host) u64 {
	mut path := ''
	mut file_backed := false
	for face in database.get().faces {
		if face.id == id {
			if face.source is FileSource { path = face.source.path.clone(); file_backed = true }
			break
		}
	}
	if !file_backed { return id }
	if id !in fonts.owned_faces { fonts.own_font_file(&path, host) }
	database = fonts.database.clone()
	return fonts.owned_faces[id] or { id }
}

pub fn (mut fonts FontDatabase) own_font_file(path &string, host &Host) {
	mut file_faces := [][2]u64{}
	for face in fonts.database.get().faces {
		if face.source is FileSource {
			if face.source.path == *path { file_faces << [face.id, u64(face.index)]! }
		}
	}
	budget := fonts.remaining_owned_bytes
	mut owned_ids := []u64{}
	if size := host.file_size(path) {
		if size <= budget {
			if data := host.read_file(path) {
				if u64(data.len) <= budget {
					length := u64(data.len)
					owned := arc.new(data)
					if faces := host.load_font_source(fonts.database.get(), owned) {
						mut updated := fonts.database.get().clone()
						for face in faces {
							owned_ids << face.id
							updated.faces << face.clone()
						}
						fonts.database = arc.new(updated)
						if owned_ids.len > 0 { fonts.remaining_owned_bytes -= length }
					} else { message := 'Failed to load font ${*path}: ${err}'; host.warn(&message) }
				}
			} else { message := 'Failed to read font ${*path}: ${err}'; host.warn(&message) }
		}
	} else { message := 'Failed to read font ${*path}: ${err}'; host.warn(&message) }
	for pair in file_faces {
		mut selected := pair[0]
		for candidate in owned_ids {
			mut matching := false
			for face in fonts.database.get().faces { if face.id == candidate && u64(face.index) == pair[1] { matching = true; break } }
			if matching { selected = candidate; break }
		}
		fonts.owned_faces[pair[0]] = selected
	}
}

pub fn cached_fallback_face(cache &FallbackCache, character rune, fonts &[]u64, selector fn (&[]u64) ?u64) ?u64 {
	if fonts.len == 0 { return selector(fonts) }
	key := '${fonts[0]}:${int(character)}'
	mut found := false
	mut face := ?u64(none)
	rlock cache.state {
		if entry := cache.state.faces[key] { found = true; face = entry.id }
	}
	if !found {
		base := [fonts[0]]
		face = selector(&base)
		lock cache.state {
			if cache.state.faces.len < max_cached_fallback_faces { cache.state.faces[key.clone()] = CacheEntry{id: face} }
		}
	}
	if id := face { if id in fonts { return selector(fonts) } }
	return face
}

pub fn load_bundled_fonts(mut database FontCollection, host &Host) {
	for path in ['fonts/ibm-plex-sans/IBMPlexSans-Regular.ttf', 'fonts/lilex/Lilex-Regular.ttf'] {
		loaded := host.load_asset(&path) or { message := 'Failed to load bundled font ${path}: ${err}'; host.warn(&message); continue }
		if bytes := loaded.data {
			data := arc.new(bytes.clone())
			if faces := host.load_font_source(&database, data) {
				for face in faces { database.faces << face.clone() }
			} else { message := 'Failed to load bundled font ${path}: ${err}'; host.warn(&message) }
		} else { message := 'Bundled font not found: ${path}'; host.warn(&message) }
	}
}

pub fn fix_generic_font_families(mut database FontCollection, host &Host) {
	for family in ['sans-serif', 'serif', 'monospace', 'cursive', 'fantasy'] {
		request := FontRequest{families: [family.clone()]}
		if host.query_font(&database, &request) == none {
			database.generic_families[family.clone()] = if family == 'monospace' { 'Lilex' } else { 'IBM Plex Sans' }
		}
	}
}

struct SystemState { mut: databases []arc.Arc[FontCollection] }
pub struct SystemFonts {
	load fn () !FontCollection @[required]
mut:
	state shared SystemState
}
pub fn system_fonts(load fn () !FontCollection) arc.Arc[SystemFonts] {
	return arc.new(SystemFonts{load: load, state: SystemState{}})
}
fn (system &SystemFonts) get() !arc.Arc[FontCollection] {
	lock system.state {
		if system.state.databases.len == 0 { system.state.databases << arc.new(system.load()!) }
		return system.state.databases[0].clone()
	}
	return error('unreachable system-font lock')
}

struct RendererFonts { mut: databases []FontDatabase }
struct RendererCore {
	host Host
	cache FallbackCache
mut:
	fonts shared RendererFonts
}
pub struct SvgRenderer implements Owned, IClone, Drop { mut: core arc.Arc[RendererCore] }

pub fn new_renderer(host Host) SvgRenderer {
	return SvgRenderer{core: arc.new(RendererCore{host: host, cache: new_fallback_cache(), fonts: RendererFonts{}})}
}
pub fn (renderer &SvgRenderer) clone() SvgRenderer { return SvgRenderer{core: renderer.core.clone()} }
pub fn (mut renderer SvgRenderer) drop() { renderer.core.drop() }

pub fn (renderer &SvgRenderer) select_font(request &FontRequest, mut database arc.Arc[FontCollection]) !SelectedFont {
	core := renderer.core.get()
	lock core.fonts {
		if core.fonts.databases.len == 0 {
			system := core.host.system_fonts.get().get()!
			mut enriched := system.get().clone()
			load_bundled_fonts(mut enriched, &core.host)
			fix_generic_font_families(mut enriched, &core.host)
			core.fonts.databases << FontDatabase{database: arc.new(enriched)}
		}
		if database.get().faces.len == 0 { database = core.fonts.databases[0].database.clone() }
	}
	mut id := core.host.select_font(database.get(), request)
	if id == none {
		fallback_request := FontRequest{families: ['sans-serif']}
		id = core.host.query_font(database.get(), &fallback_request)
		if id == none && database.get().faces.len > 0 { id = database.get().faces[0].id }
	}
	selected := id or { return SelectedFont{} }
	lock core.fonts { return SelectedFont{id: core.fonts.databases[0].owned_face(mut database, selected, &core.host)} }
	return SelectedFont{}
}

fn select_fallback_without_cache(character rune, fonts &[]u64, database &FontCollection, host &Host) ?u64 {
	if is_emoji_presentation(character, host) {
		families := emoji_font_families()
		if id := select_emoji_font(character, fonts, database, &families, host) { return id }
	}
	return host.select_fallback(character, fonts, database)
}

pub fn (renderer &SvgRenderer) select_fallback(character rune, fonts &[]u64, mut database arc.Arc[FontCollection]) ?u64 {
	core := renderer.core.get()
	mut initialized := false
	rlock core.fonts { initialized = core.fonts.databases.len > 0 }
	if !initialized { return select_fallback_without_cache(character, fonts, database.get(), &core.host) }
	retained_renderer := renderer.clone()
	retained_database := database.clone()
	selector := fn [retained_renderer, retained_database, character] (excluded &[]u64) ?u64 {
		return select_fallback_without_cache(character, excluded, retained_database.get(), &retained_renderer.core.get().host)
	}
	face := cached_fallback_face(&core.cache, character, fonts, selector) or { return none }
	lock core.fonts {
		owned := core.fonts.databases[0].owned_face(mut database, face, &core.host)
		return if owned in fonts { face } else { owned }
	}
	return none
}
