module cosmictext

import sync.arc

struct State {
mut:
	context NativeContext
	pending_glyph_images map[string]GlyphImage
	loaded_fonts []LoadedFont
	loaded_font_ids_by_key map[string]FontId
	font_ids_by_family_cache map[string][]FontId
	system_font_fallback string
	missing_glyph_sink ?arc.Arc[cosmictext.MissingGlyphSink]
	fontkit bool
}

fn (state &'a State) loaded_font['a](id FontId) &'a LoadedFont { return &state.loaded_fonts[id.value] }

fn (state &State) font_match_properties(id FontId, mut host Host) !OptionalProperties {
	loaded := state.loaded_font(id)
	result := host.face(&state.context, loaded.font.get().database_id)!
	face := result.value or { host.log_event(.warn, 'font face not found in database for font_id ${id.value}'); return OptionalProperties{} }
	if face.families.len == 0 { host.log_event(.warn, 'font face has no family names for font_id ${id.value}'); return OptionalProperties{} }
	return OptionalProperties{value: FontMatchProperties{primary_family_name: face.families[0].clone(), stretch: face.stretch, style: face.style, weight: face.weight, features: loaded.features.clone(), fallback_chain: loaded.user_fallback_chain.clone()}}
}
struct OptionalProperties { value ?FontMatchProperties }

fn (mut state State) prewarm_fonts(ids &[]FontId, mut host Host) ! {
	for id in ids {
		result := state.font_match_properties(id, mut host)!
		properties := result.value or { continue }
		attributes := properties.attributes(id, &properties.primary_family_name)
		host.get_font_matches(&state.context, &attributes)!
		for entry in properties.fallback_chain.get().entries {
			fallback := properties.attributes(entry.font_id, &entry.family)
			host.get_font_matches(&state.context, &fallback)!
		}
	}
}

fn (mut state State) add_fonts(fonts [][]u8, mut host Host) ! {
	state.font_ids_by_family_cache.clear()
	for bytes in fonts { host.load_font_source(&state.context, bytes)! }
}

fn clone_fallbacks(value ?&FontFallbacks) ?FontFallbacks { if fallback := value { return fallback.clone() }; return none }
fn (state &State) cached_family(key &string) ?[]FontId { if ids := state.font_ids_by_family_cache[*key] { return ids.clone() }; return none }
fn (state &State) known_font(key &string) ?FontId { return state.loaded_font_ids_by_key[*key] or { return none } }

fn (mut state State) load_family(name &string, features &[]Feature, fallbacks ?&FontFallbacks, mut host Host) ![]FontId {
	loaded_key := new_font_key(name.clone(), features.clone(), clone_fallbacks(fallbacks))
	mut chain := []FallbackEntry{}
	if requested := fallbacks {
		for fallback_name in requested.families {
			key := new_font_key(fallback_name.clone(), features.clone(), none).identity()
			mut ids := []FontId{}
			if cached := state.cached_family(&key) { ids = cached.clone() }
			else { ids = state.load_family(&fallback_name, features, none, mut host)!; state.font_ids_by_family_cache[key] = ids.clone() }
			if ids.len == 0 { continue }
			fallback_id := ids[0]
			face_result := host.face(&state.context, state.loaded_fonts[fallback_id.value].font.get().database_id)!
			if face := face_result.value { if face.families.len > 0 { chain << FallbackEntry{font_id: fallback_id, family: face.families[0].clone()} } }
		}
	}
	chain_owner := arc.new(FallbackChain{entries: chain})
	resolved_name := host.font_name_with_fallbacks(name, &state.system_font_fallback)!
	faces := host.faces(&state.context)!
	cosmic_features := cosmic_font_features(features)!
	mut loaded_ids := []FontId{}
	for face in faces {
		if !face.families.contains(resolved_name) { continue }
		key := '${face.database_id}/${loaded_key.identity()}'
		if id := state.known_font(&key) {
			state.loaded_fonts[id.value].user_fallback_chain = chain_owner.clone()
			loaded_ids << id
			continue
		}
		font := host.get_font(&state.context, face.database_id, 400) or { return error('Could not load font: ${err}') }
		if host.glyph_id(font.get(), `m`)! == 0 && face.postscript_name !in ['SegoeFluentIcons', 'Segoe Fluent Icons'] { continue }
		id := FontId{value: state.loaded_fonts.len}
		loaded_ids << id
		state.loaded_fonts << LoadedFont{font: font, features: cosmic_features.clone(), is_known_emoji_font: check_is_known_emoji_font(&face.postscript_name), user_fallback_chain: chain_owner.clone()}
		state.loaded_font_ids_by_key[key] = id
	}
	return loaded_ids
}

fn (state &State) advance(font_id FontId, glyph_id GlyphId, mut host Host) !Size { return host.glyph_advance(state.loaded_font(font_id).font.get(), u16(glyph_id.value)) }
fn (state &State) glyph_for_char(font_id FontId, character rune, mut host Host) !OptionalGlyph {
	id := host.glyph_id(state.loaded_font(font_id).font.get(), character)!
	return OptionalGlyph{value: if id == 0 { none } else { GlyphId{value: u32(id)} }}
}
pub struct OptionalGlyph { pub: value ?GlyphId }

fn (mut state State) font_id_for_cosmic_id(id u64, mut host Host) !FontId {
	for index in 0 .. state.loaded_fonts.len { if state.loaded_fonts[index].font.get().database_id == id { return FontId{value: index} } }
	font := host.get_font(&state.context, id, 400) or { return error('failed to get fallback font from cosmic-text font system: ${err}') }
	result := host.face(&state.context, id)!
	face := result.value or { return error('fallback font face not found in cosmic-text database') }
	font_id := FontId{value: state.loaded_fonts.len}
	state.loaded_fonts << LoadedFont{font: font, features: []Feature{}, is_known_emoji_font: check_is_known_emoji_font(&face.postscript_name), user_fallback_chain: arc.new(FallbackChain{})}
	return font_id
}

pub fn cosmic_font_features(features &[]Feature) ![]Feature {
	mut result := []Feature{}
	for feature in features {
		if feature.tag.len != 4 { return error('Incorrect feature flag format') }
		mut replaced := false
		for index in 0 .. result.len { if result[index].tag == feature.tag { result[index] = feature.clone(); replaced = true; break } }
		if !replaced { result << feature.clone() }
	}
	return result
}
pub fn check_is_known_emoji_font(name &string) bool { return *name == 'NotoColorEmoji' }
pub fn font_into_properties(font &Font) FontProperties { return FontProperties{style: font.style, weight: font.weight, stretch: 1} }
pub fn face_info_into_properties(face &FaceInfo) FontProperties {
	stretch := match face.stretch { .ultra_condensed { f32(0.5) } .extra_condensed { f32(0.625) } .condensed { f32(0.75) } .semi_condensed { f32(0.875) } .normal { f32(1) } .semi_expanded { f32(1.125) } .expanded { f32(1.25) } .extra_expanded { f32(1.5) } .ultra_expanded { f32(2) } }
	return FontProperties{style: face.style, weight: f32(face.weight), stretch: stretch}
}

fn find_best_match_fontkit(font &Font, candidates &[]FontId, state &State, mut host Host) !int {
	mut properties := []FontProperties{}
	for id in candidates {
		result := host.face(&state.context, state.loaded_font(id).font.get().database_id)!
		face := result.value or { return error('font face not found in database') }
		properties << face_info_into_properties(&face)
	}
	desired := font_into_properties(font)
	return host.fontkit_find_best_match(&properties, &desired) or { return error('requested font family contains no font matching the other parameters: ${err}') }
}

fn find_best_match(font &Font, candidates &[]FontId, state &State, mut host Host) !int {
	if state.fontkit { return find_best_match_fontkit(font, candidates, state, mut host) }
	if candidates.len == 0 { return error('requested font family contains no font matching the other parameters') }
	if candidates.len == 1 { return 0 }
	target_italic := font.style in [.italic, .oblique]
	mut best_index := 0
	mut best_score := u32(0xffffffff)
	for index, id in candidates {
		result := host.face(&state.context, state.loaded_font(id).font.get().database_id)!
		face := result.value or { return error('font face not found in database') }
		is_italic := face.style in [.italic, .oblique]
		penalty := if is_italic == target_italic { u32(0) } else { u32(1000) }
		weight_delta := i64(face.weight) - i64(rust_f32_to_i32(font.weight))
		difference := u32(if weight_delta < 0 { -weight_delta } else { weight_delta })
		score := penalty + difference
		if score < best_score { best_score = score; best_index = index }
	}
	return best_index
}
fn rust_f32_to_i32(value f32) int { if value != value { return 0 }; if value >= f32(2147483647) { return 2147483647 }; if value <= f32(-2147483648) { return -2147483648 }; return int(value) }
