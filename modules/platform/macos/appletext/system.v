// SPDX-License-Identifier: Apache-2.0
module appletext

import modules.project.lsplogstore as native
import sync.arc
import math

/// Apple text system using CoreText for font shaping.
/// Create a new AppleTextSystem.
pub fn new_apple_text_system(backend Backend) AppleTextSystem {
	mut macos := false
	$if macos {
		macos = true
	}
	return new_apple_text_system_for_platform(backend, macos)
}

pub fn default_apple_text_system(backend Backend) AppleTextSystem {
	return new_apple_text_system(backend)
}

pub fn new_apple_text_system_for_platform(backend Backend, macos bool) AppleTextSystem {
	memory := backend.new_memory_source()
	system := backend.new_system_source()
	shared state := AppleTextSystemState{ backends: [backend], macos: macos, memory_source: [memory], system_source: [system] }
	return AppleTextSystem{ state: state }
}

fn (mut system AppleTextSystem) drop() {
	lock system.state {
		system.state.fonts = []FontFace{}
		system.state.memory_source = []native.Entity{}
		system.state.system_source = []native.Entity{}
		system.state.font_selections = []FontSelection{}
		system.state.font_ids_by_font_key = []FamilySelection{}
		system.state.font_ids_by_postscript_name = map[string]FontId{}
		system.state.postscript_names_by_font_id = map[int]string{}
		system.state.backends = []Backend{}
	}
}

pub fn (system &AppleTextSystem) add_fonts(fonts []FontBytes) ! {
	lock system.state {
		system.state.add_fonts(fonts)!
	}
}

pub fn ct_font_collection_create_matching_font_descriptors(collection &native.Entity, backend &Backend) ?DescriptorArray {
	return backend.matching_descriptors(collection)
}

// NOTE: We intentionally avoid using `collection.get_descriptors()` here because
// it has a memory leak bug in core-text v21.0.0. The upstream code uses
// `wrap_under_get_rule` but `CTFontCollectionCreateMatchingFontDescriptors`
// follows the Create Rule (caller owns the result), so it should use
// `wrap_under_create_rule`. We call the function directly with correct memory management.
pub fn (system &AppleTextSystem) all_font_names() []string {
	rlock system.state {
		return collect_font_names(&system.state)
	}
}

fn collect_font_names(state &AppleTextSystemState) []string {
	mut names := []string{}
	mut collection := state.backends[0].all_families_collection()
	defer { collection.release() }
	mut arrays := [ct_font_collection_create_matching_font_descriptors(&collection, &state.backends[0]) or { return names }]
	defer { arrays = []DescriptorArray{} }
	for i in 0 .. arrays[0].descriptors.len {
		if name := family_name(&arrays[0].descriptors[i], &state.backends[0]) { names << name }
	}
	if memory_names := state.backends[0].memory_families(&state.memory_source[0]) {
		names << memory_names
	}
	return names
}

fn (font &Font) key() FontKey {
	fallbacks := if value := font.fallbacks { ?FontFallbacks(value.clone()) } else { none }
	return FontKey{ family: font.family.clone(), features: font.features.clone(), fallbacks: fallbacks }
}

pub fn (system &AppleTextSystem) font_id(font &Font) !FontId {
	lock system.state {
		for selection in system.state.font_selections {
			if selection.font == *font { return selection.id }
		}
		key := font.key()
		mut candidates := []FontId{}
		mut found := false
		for selection in system.state.font_ids_by_font_key {
			if selection.key == key {
				candidates = selection.ids.clone()
				found = true
				break
			}
		}
		if !found {
			fallbacks := if value := font.fallbacks { ?FontFallbacks(value.clone()) } else { none }
			candidates = system.state.load_family(&font.family, &font.features, fallbacks)!
			system.state.font_ids_by_font_key << FamilySelection{ key: key, ids: candidates.clone() }
		}
		mut properties := []FontProperties{}
		for id in candidates { properties << system.state.fonts[id.value].properties }
		index := system.state.backends[0].best_match(&properties, FontProperties{ style: fontkit_style(font.style), weight: fontkit_weight(font.weight) })!
		id := candidates[index]
		system.state.font_selections << FontSelection{ font: font.clone(), id: id }
		return id
	}
}

pub fn (system &AppleTextSystem) font_metrics(id FontId) FontMetrics {
	rlock system.state {
		return font_kit_metrics_to_metrics(system.state.fonts[id.value].metrics)
	}
}

pub fn (system &AppleTextSystem) typographic_bounds(id FontId, glyph GlyphId) !Bounds {
	rlock system.state {
		return bounds_from_rect(system.state.backends[0].typographic_bounds(&system.state.fonts[id.value], glyph.value)!)
	}
}

pub fn (system &AppleTextSystem) advance(id FontId, glyph GlyphId) !Size {
	rlock system.state {
		return system.state.advance(id, glyph)
	}
}

pub fn (system &AppleTextSystem) glyph_for_char(id FontId, ch rune) ?GlyphId {
	rlock system.state {
		return system.state.glyph_for_char(id, ch)
	}
}

pub fn (system &AppleTextSystem) glyph_raster_bounds(params &RenderGlyphParams) !BoundsI {
	rlock system.state {
		return system.state.raster_bounds(params)
	}
}

pub fn (system &AppleTextSystem) rasterize_glyph(params &RenderGlyphParams, bounds BoundsI) !RasterizedGlyph {
	rlock system.state {
		return system.state.rasterize_glyph(params, bounds)
	}
}

pub fn (system &AppleTextSystem) layout_line(text &string, font_size f32, runs &[]FontRun) LineLayout {
	lock system.state {
		return system.state.layout_line(text, font_size, runs)
	}
}

pub fn (system &AppleTextSystem) recommended_rendering_mode(_ FontId, _ f32) TextRenderingMode {
	return .grayscale
}

// When font smoothing is enabled, CoreGraphics thickens glyph strokes by an amount that
// depends on the foreground color's luminance. We replicate the logic used by CoreGraphics
// to select between the different levels of dilation.
pub fn (system &AppleTextSystem) glyph_dilation_for_color(color Hsla) u8 {
	rlock system.state {
		if !font_smoothing_allowed_by_user(&system.state.backends[0]) { return 0 }
		rgba := system.state.backends[0].hsla_to_rgba(color)
		luminance := f32(0.2126) * rgba.r + f32(0.7152) * rgba.g + f32(0.0722) * rgba.b
		level := math.floorf(4 * luminance + f32(0.5))
		if math.is_nan(f64(level)) || level < 0 { return 0 }
		if level > 4 { return 4 }
		return u8(level)
	}
}

struct SmoothingSetting {
mut:
	initialized bool
	allowed     bool
}

struct SharedSmoothingSetting {
mut:
	value shared SmoothingSetting
}

const smoothing_setting = arc.new(SharedSmoothingSetting{})

pub fn preference_allows_smoothing(attribute &NativeAttribute) bool {
	if attribute.kind != .number { return true }
	if value := attribute.number { return value != 0 }
	return true
}

// Only an explicit value of `0` means that font smoothing is disabled.
pub fn font_smoothing_allowed_by_user(backend &Backend) bool {
	state := smoothing_setting.get()
	lock state.value {
		if !state.value.initialized {
			state.value.allowed = if attribute := backend.font_smoothing_preference() {
				preference_allows_smoothing(&attribute)
			} else {
				true
			}
			state.value.initialized = true
		}
		return state.value.allowed
	}
}

// Some fonts may have no attributes despite `core_text` requiring them (and panicking).
// This is the same version as `core_text` has without `expect` calls.
pub fn family_name(descriptor &FontDescriptor, backend &Backend) ?string {
	key := 'kCTFontFamilyNameAttribute'
	return get_string_attribute(descriptor, &key, backend)
}

pub fn get_string_attribute(descriptor &FontDescriptor, key &string, backend &Backend) ?string {
	attribute := backend.copy_attribute(descriptor, key) or { return none }
	assert attribute.kind == .string_value, 'expected CFString attribute'
	value := wrap_under_get_rule(&attribute)
	return value.text.clone()
}

pub fn wrap_under_get_rule(attribute &NativeAttribute) NativeString {
	assert attribute.owner.id() != 0, 'Attempted to create a NULL object.'
	return NativeString{ owner: attribute.owner.clone(), text: attribute.text.clone() }
}
