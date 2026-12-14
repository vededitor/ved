// SPDX-License-Identifier: Apache-2.0
module appletext

import sync.arc

fn font_handle(bytes FontBytes, backend &Backend) !FontHandle {
	if bytes.embedded {
		return backend.font_from_embedded(arc.new(bytes.bytes)) or { return error('Could not load an embedded font.') }
	}
	return backend.font_from_memory(arc.new(bytes.bytes), 0)
}

fn (mut state AppleTextSystemState) add_fonts(fonts []FontBytes) ! {
	mut pending := fonts.clone()
	mut handles := []FontHandle{}
	for pending.len > 0 { handles << font_handle(pending.pop_left(), &state.backends[0])! }
	state.backends[0].add_memory_fonts(&state.memory_source[0], handles)!
}

fn concrete_family(name &string) string {
	return match *name {
		'.SystemUIFont' { '.AppleSystemUIFont' }
		'.ZedSans', 'Zed Plex Sans' { 'IBM Plex Sans' }
		'.ZedMono', 'Zed Plex Mono' { 'Lilex' }
		else { name.clone() }
	}
}

// This block contains a precautionary fix to guard against loading fonts
// that might cause panics due to `.unwrap()`s up the chain.
// We use the 'm' character for text measurements in various spots
// (e.g., the editor). However, at time of writing some of those usages
// will panic if the font has no 'm' glyph.
//
// Therefore, we check up front that the font has the necessary glyph.
// HACK: The 'Segoe Fluent Icons' font does not have an 'm' glyph,
// but we need to be able to load it for rendering Windows icons in
// the Storybook (on macOS).
// I spent far too long trying to track down why a font missing the 'm'
// character wasn't loading. This log statement will hopefully save
// someone else from suffering the same fate.
// We've seen a number of panics in production caused by calling font.properties()
// which unwraps a downcast to CFNumber. This is an attempt to avoid the panic,
// and to try and identify the incalcitrant font.
// Dedup is scoped to this single `load_family` call (issue #55472).
// The same family can be reloaded later under a different `FontKey`
// (different features/fallbacks); a global check against
// `font_ids_by_postscript_name` would skip every already-registered
// font and leave the second call's `font_ids` empty.
fn (mut state AppleTextSystemState) load_family(name &string, features &FontFeatures, fallbacks ?FontFallbacks) ![]FontId {
	family := concrete_family(name)
	preferences := FontKey{ fallbacks: fallbacks }
	mut handles := state.backends[0].select_memory_family(&state.memory_source[0], &family) or { state.backends[0].select_system_family(&state.system_source[0], &family)! }
	defer { handles = []FontHandle{} }
	mut ids := []FontId{}
	mut seen := []string{}
	for handles.len > 0 {
		fallback := preferences.fallbacks_copy()
		font := load_family_face(handles.pop_left(), &state.backends[0], features, fallback)!
		if id := state.register_family_font(font, &family, mut seen) { ids << id }
	}
	return ids
}

fn load_family_face(handle FontHandle, backend &Backend, features &FontFeatures, fallbacks ?FontFallbacks) !FontFace {
	mut owners := [handle]
	defer { owners = []FontHandle{} }
	loaded := load_guarded_font(&owners, backend)!
	return backend.apply_features(loaded, features, fallbacks)
}

fn load_guarded_font(owners &[]FontHandle, backend &Backend) !FontFace {
	return backend.load_font(&(*owners)[0])
}

fn (key &FontKey) fallbacks_copy() ?FontFallbacks {
	if value := key.fallbacks { return value.clone() }
	return none
}

fn (mut state AppleTextSystemState) register_family_font(font FontFace, family &string, mut seen []string) ?FontId {
	mut owners := [font]
	defer { owners = []FontFace{} }
	postscript := state.checked_family_postscript(&owners, family, &seen) or { return none }
	seen << postscript.clone()
	id := FontId{ value: state.fonts.len }
	state.font_ids_by_postscript_name[postscript] = id
	state.postscript_names_by_font_id[id.value] = postscript.clone()
	state.fonts << owners.pop()
	return id
}

fn (state &AppleTextSystemState) checked_family_postscript(owners &[]FontFace, family &string, seen &[]string) ?string {
	font := &(*owners)[0]
	has_m := state.backends[0].glyph_for_char(font, `m`) != none
	if !has_m && font.full_name != 'Segoe Fluent Icons' {
		message := "font '${font.full_name}' has no 'm' character and was not loaded"
		state.backends[0].warn(&message)
		return none
	}
	if !font.traits_are_numbers[0] || !font.traits_are_numbers[1] || !font.traits_are_numbers[2] || !font.traits_are_numbers[3] {
		message := 'Failed to read traits for font "${font.full_name}" (PostScript name ${font.postscript()})'
		state.backends[0].log_error(&message)
		return none
	}
	postscript := font.postscript() or {
		message := 'font "${font.full_name}" in family "${*family}" has no PostScript name; skipping'
		state.backends[0].warn(&message)
		return none
	}
	if postscript in *seen {
		message := 'skipping duplicate font "${font.full_name}" with PostScript name "${postscript}" in family "${*family}"'
		state.backends[0].warn(&message)
		return none
	}
	return postscript
}

fn (state &AppleTextSystemState) advance(id FontId, glyph GlyphId) !Size {
	return size_from_vector2f(state.backends[0].advance(&state.fonts[id.value], glyph.value)!)
}

fn (state &AppleTextSystemState) glyph_for_char(id FontId, ch rune) ?GlyphId {
	return GlyphId{ value: state.backends[0].glyph_for_char(&state.fonts[id.value], ch) or { return none } }
}

fn (mut state AppleTextSystemState) id_for_native_font(font NativeFont) FontId {
	mut owners := [font]
	defer { owners = []NativeFont{} }
	return state.lookup_native_font(&owners)
}

fn (mut state AppleTextSystemState) lookup_native_font(owners &[]NativeFont) FontId {
	font := &(*owners)[0]
	if id := state.font_ids_by_postscript_name[font.postscript_name] { return id }
	id := FontId{ value: state.fonts.len }
	state.font_ids_by_postscript_name[font.postscript_name] = id
	state.postscript_names_by_font_id[id.value] = font.postscript_name.clone()
	state.fonts << state.backends[0].font_from_native(font)
	return id
}

fn (state &AppleTextSystemState) is_emoji(id FontId) bool {
	name := state.postscript_names_by_font_id[id.value] or { return false }
	return name == 'AppleColorEmoji' || name == '.AppleColorEmojiUI'
}

pub fn font_kit_metrics_to_metrics(metrics Metrics) FontMetrics {
	return FontMetrics{ units_per_em: metrics.units_per_em, ascent: metrics.ascent, descent: metrics.descent, line_gap: metrics.line_gap, underline_position: metrics.underline_position, underline_thickness: metrics.underline_thickness, cap_height: metrics.cap_height, x_height: metrics.x_height, bounding_box: bounds_from_rect(metrics.bounding_box) }
}

pub fn bounds_from_rect(rect Rect) Bounds {
	return Bounds{ origin: Point{ x: rect.x, y: rect.y }, size: Size{ width: rect.width, height: rect.height } }
}

pub fn bounds_from_rect_i(rect RectI) BoundsI {
	return BoundsI{ origin: PointI{ x: rect.x, y: rect.y }, size: SizeI{ width: rect.width, height: rect.height } }
}

// impl From<Vector2I> for Size<DevicePixels> {
//     fn from(value: Vector2I) -> Self {
//         size(value.x().into(), value.y().into())
//     }
// }
// impl From<RectI> for Bounds<i32> {
//     fn from(rect: RectI) -> Self {
//         Bounds {
//             origin: point(rect.origin_x(), rect.origin_y()),
//             size: size(rect.width(), rect.height()),
//         }
//     }
// }
// impl From<Point<u32>> for Vector2I {
//     fn from(size: Point<u32>) -> Self {
//         Vector2I::new(size.x as i32, size.y as i32)
//     }
// }
pub fn size_from_vector2f(vector Vector2) Size { return Size{ width: vector.x, height: vector.y } }

pub fn fontkit_weight(value f32) f32 { return value }

pub fn fontkit_style(style FontStyle) FontkitStyle {
	return match style {
		.normal { .normal }
		.italic { .italic }
		.oblique { .oblique }
	}
}
