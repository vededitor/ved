module directwrite

import sync.arc

pub fn font_style_to_dwrite(style FontStyle) NativeFontStyle {
	return match style {
		.normal { NativeFontStyle.normal }
		.italic { NativeFontStyle.italic }
		.oblique { NativeFontStyle.oblique }
	}
}

pub fn font_style_from_dwrite(value int) FontStyle {
	return match value {
		0 { FontStyle.normal }
		1 { FontStyle.italic }
		2 { FontStyle.oblique }
		else { panic('unreachable DirectWrite font style ${value}') }
	}
}

pub fn font_weight_to_dwrite(weight f32) int { return int(weight) }

pub fn font_weight_from_dwrite(value int) f32 { return f32(value) }

pub fn make_open_type_tag(name &string) !u32 {
	if name.len != 4 { return error('OpenType feature tags must contain four bytes') }
	return u32((*name)[0]) | u32((*name)[1]) << 8 | u32((*name)[2]) << 16 | u32((*name)[3]) << 24
}

pub fn make_direct_write_tag(name &string) !u32 { return make_open_type_tag(name) }

pub fn make_direct_write_feature(name &string, parameter u32) !NativeFeature {
	return NativeFeature{ tag: make_direct_write_tag(name)!, parameter: parameter }
}

fn apply_font_features(components &Components, typography &NativeHandle, features &[]Feature) ! {
	liga := 'liga'
	clig := 'clig'
	calt := 'calt'
	mut feature_liga := make_direct_write_feature(&liga, 1)!
	mut feature_clig := make_direct_write_feature(&clig, 1)!
	mut feature_calt := make_direct_write_feature(&calt, 1)!
	for i in 0 .. features.len {
		feature := &(*features)[i]
		if feature.tag == 'liga' && feature.value == 0 {
			feature_liga = NativeFeature{ tag: feature_liga.tag, parameter: 0 }
			continue
		}
		if feature.tag == 'clig' && feature.value == 0 {
			feature_clig = NativeFeature{ tag: feature_clig.tag, parameter: 0 }
			continue
		}
		if feature.tag == 'calt' && feature.value == 0 {
			feature_calt = NativeFeature{ tag: feature_calt.tag, parameter: 0 }
			continue
		}
		_ := components.call(NativeCall{ op: .add_font_feature, target: typography.id(), feature: make_direct_write_feature(&feature.tag, feature.value)! })!
	}
	for feature in [feature_liga, feature_clig, feature_calt] {
		_ := components.call(NativeCall{ op: .add_font_feature, target: typography.id(), feature: feature })!
	}
}

pub fn utf16_lossy(units &[]u16) string {
	mut result := ''
	mut index := 0
	for index < units.len {
		first := u32((*units)[index])
		index++
		if first >= 0xd800 && first <= 0xdbff {
			if index < units.len {
				second := u32((*units)[index])
				if second >= 0xdc00 && second <= 0xdfff {
					result += rune(0x10000 + ((first - 0xd800) << 10) + second - 0xdc00).str()
					index++
					continue
				}
			}
			result += rune(0xfffd).str()
		} else if first >= 0xdc00 && first <= 0xdfff {
			result += rune(0xfffd).str()
		} else {
			result += rune(first).str()
		}
	}
	return result
}

fn encode_utf16(text &string) []u16 {
	mut result := []u16{}
	for character in text.runes() {
		value := u32(character)
		if value <= 0xffff {
			result << u16(value)
		} else {
			rest := value - 0x10000
			result << u16(0xd800 + (rest >> 10))
			result << u16(0xdc00 + (rest & 0x3ff))
		}
	}
	return result
}

fn utf16_length(text &string) int {
	mut count := 0
	for character in text.runes() { count += if u32(character) > 0xffff { 2 } else { 1 } }
	return count
}

fn utf8_length(character rune) int {
	value := u32(character)
	return if value < 0x80 {
		1
	} else if value < 0x800 {
		2
	} else if value < 0x10000 {
		3
	} else {
		4
	}
}

pub fn is_line_separator(character rune) bool {
	return character == rune(0x2028) || character == rune(0x2029)
}

fn get_system_subpixel_rendering(backend &arc.Arc[directwrite.Backend]) bool {
	reply := native_call(backend, NativeCall{ op: .font_smoothing }) or {
		message := err.msg()
		backend.get().log(&backend.get().resource, .error, &message)
		return true
	}
	defer { drop_owned(reply) }
	return reply.boolean
}

fn get_system_ui_font_name(backend &arc.Arc[directwrite.Backend]) string {
	family := system_ui_font_name_value(backend)
	message := 'Use ${family} as UI font.'
	backend.get().log(&backend.get().resource, .info, &message)
	return family
}

fn system_ui_font_name_value(backend &arc.Arc[directwrite.Backend]) string {
	reply := native_call(backend, NativeCall{ op: .icon_title_font }) or {
		message := err.msg()
		backend.get().log(&backend.get().resource, .error, &message)
		return 'Segoe UI'
	}
	defer { drop_owned(reply) }
	return utf16_lossy(&reply.wide).trim('\x00')
}

fn get_name(components &Components, strings arc.Arc[directwrite.NativeHandle], locale &string) !string {
	defer { drop_owned(strings) }
	first := components.call(NativeCall{ op: .find_locale_name, target: strings.get().id(), text: locale.clone() })!
	mut index := first.count
	if !first.boolean {
		fallback := components.call(NativeCall{ op: .find_locale_name, target: strings.get().id(), text: 'en-US' })!
		if !fallback.boolean { return error('No localised string for ${*locale}') }
		index = fallback.count
	}
	length := (components.call(NativeCall{ op: .string_length, target: strings.get().id(), index: index })!).count
	reply := components.call(NativeCall{ op: .get_string, target: strings.get().id(), index: index, count: length + 1 })!
	defer { drop_owned(reply) }
	if reply.wide.len < int(length) {
		return error('DirectWrite returned a localized string shorter than its declared length')
	}
	units := reply.wide[..int(length)]
	return utf16_lossy(&units)
}

fn get_font_names_from_collection(components &Components, collection &NativeHandle, locale &string) []string {
	mut names := []string{}
	count := (components.call(NativeCall{ op: .family_count, target: collection.id() }) or {
		components.log(.error, err.msg())
		return names
	}).count
	for index in 0 .. count {
		name := collection_family_name(components, collection, locale, index) or {
			components.log(.error, err.msg())
			continue
		}
		names << name
	}
	return names
}

fn collection_family_name(components &Components, collection &NativeHandle, locale &string, index u32) !string {
	family := components.handle(NativeCall{ op: .family, target: collection.id(), index: index })!
	defer { drop_owned(family) }
	strings := components.handle(NativeCall{ op: .family_names, target: family.get().id() })!
	return get_name(components, strings, locale)
}

fn font_face_to_font(components &Components, face &NativeHandle, locale &string) !Font {
	strings := components.handle(NativeCall{ op: .family_names, target: face.id() })!
	name := get_name(components, strings, locale)!
	weight := (components.call(NativeCall{ op: .font_weight, target: face.id() })!).integer
	style := (components.call(NativeCall{ op: .font_style, target: face.id() })!).integer
	return Font{ family: name, weight: font_weight_from_dwrite(weight), style: font_style_from_dwrite(style) }
}

pub fn slice_from_nullable(is_null bool, length int, available int, message &string) !int {
	if is_null {
		if length != 0 {
			return error_with_code(message.clone(), int(NativeErrorCode.invalid_argument))
		}
		return 0
	}
	if length < 0 || available < length {
		return error_with_code('DirectWrite native array is shorter than its declared length', int(NativeErrorCode.invalid_argument))
	}
	return length
}

pub fn (renderer &TextRenderer) is_pixel_snapping_disabled() bool { return false }

pub fn (renderer &TextRenderer) current_transform() [6]f32 { return [f32(1), 0, 0, 1, 0, 0]! }

pub fn (renderer &TextRenderer) pixels_per_dip() f32 { return 1 }

pub fn (renderer &TextRenderer) draw_underline() ! {
	return error_with_code('DrawUnderline unimplemented', int(NativeErrorCode.not_implemented))
}

pub fn (renderer &TextRenderer) draw_strikethrough() ! {
	return error_with_code('DrawStrikethrough unimplemented', int(NativeErrorCode.not_implemented))
}

pub fn (renderer &TextRenderer) draw_inline_object() ! {
	return error_with_code('DrawInlineObject unimplemented', int(NativeErrorCode.not_implemented))
}
