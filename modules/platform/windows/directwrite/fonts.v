module directwrite

import sync.arc

fn (font &Font) fallbacks_copy() ?FontFallbacks {
	if fallbacks := font.fallbacks { return fallbacks.clone() }
	return none
}

fn generate_font_features(components &Components, features &[]Feature) !arc.Arc[directwrite.NativeHandle] {
	typography := components.handle(NativeCall{ op: .create_typography, target: components.factory.get().id() })!
	apply_font_features(components, typography.get(), features)!
	return typography
}

fn generate_font_fallbacks(components &Components, fallbacks &FontFallbacks, system_collection &NativeHandle) ![]arc.Arc[directwrite.NativeHandle] {
	if fallbacks.families.len == 0 { return []arc.Arc[directwrite.NativeHandle]{} }
	builder := components.handle(NativeCall{ op: .create_fallback_builder, target: components.factory.get().id() })!
	defer { drop_owned(builder) }
	font_set := components.handle(NativeCall{ op: .font_set, target: system_collection.id() })!
	defer { drop_owned(font_set) }
	for index in 0 .. fallbacks.families.len {
		add_fallback_family(components, font_set.get(), builder.get(), &fallbacks.families[index])!
	}
	system := components.handle(NativeCall{ op: .system_fallback, target: components.factory.get().id() })!
	defer { drop_owned(system) }
	_ := components.call(NativeCall{ op: .add_fallback_mappings, target: builder.get().id(), other: system.get().id() })!
	result := components.handle(NativeCall{ op: .create_fallback, target: builder.get().id() })!
	return [result]
}

fn add_fallback_family(components &Components, font_set &NativeHandle, builder &NativeHandle, family &string) ! {
	fonts := components.handle(NativeCall{ op: .matching_fonts, target: font_set.id(), text: family.clone(), weight: 400, style: .normal }) or {
		components.log(.error, err.msg())
		return
	}
	defer { drop_owned(fonts) }
	reference := components.handle(NativeCall{ op: .face_reference, target: fonts.get().id(), index: 0 }) or { return }
	defer { drop_owned(reference) }
	face := components.handle(NativeCall{ op: .create_font_face, target: reference.get().id() })!
	defer { drop_owned(face) }
	count := (components.call(NativeCall{ op: .unicode_range_count, target: face.get().id() }) or { NativeReply{} }).count
	if count == 0 { return }
	ranges := components.call(NativeCall{ op: .unicode_ranges, target: face.get().id(), count: count }) or {
		components.log(.error, err.msg())
		return
	}
	defer { drop_owned(ranges) }
	_ := components.call(NativeCall{ op: .add_fallback_mapping, target: builder.id(), ranges: ranges.ranges.clone(), text: family.clone(), number: 1 })!
}

fn resolve_family(components &Components, family &string) !string {
	if *family == '.SystemUIFont' { return components.system_ui_font_name.clone() }
	result := components.call(NativeCall{ op: .resolve_family, text: family.clone(), other_text: components.system_ui_font_name.clone() })!
	return result.text.clone()
}

fn make_font_from_font_collection(components &Components, font &Font, collection &arc.Arc[directwrite.NativeHandle], system_collection &NativeHandle) !FontInfo {
	family := resolve_family(components, &font.family)!
	set := components.handle(NativeCall{ op: .font_set, target: collection.get().id() })!
	defer { drop_owned(set) }
	matching := components.handle(NativeCall{ op: .matching_fonts, target: set.get().id(), text: family.clone(), weight: font_weight_to_dwrite(font.weight), style: font_style_to_dwrite(font.style) })!
	defer { drop_owned(matching) }
	count := (components.call(NativeCall{ op: .font_count, target: matching.get().id() })!).count
	for index in 0 .. count {
		info := font_from_match(components, font, &family, collection, system_collection, matching.get(), index) or {
			components.log(.error, err.msg())
			continue
		}
		return info
	}
	return error('No matching font face for ${family}')
}

fn font_from_match(components &Components, font &Font, family &string, collection &arc.Arc[directwrite.NativeHandle], system_collection &NativeHandle, matching &NativeHandle, index u32) !FontInfo {
	reference := components.handle(NativeCall{ op: .face_reference, target: matching.id(), index: index })!
	defer { drop_owned(reference) }
	face := components.handle(NativeCall{ op: .create_font_face, target: reference.get().id() })!
	features := generate_font_features(components, &font.features)!
	mut fallback_owners := []arc.Arc[directwrite.NativeHandle]{}
	if fallbacks := font.fallbacks_copy() {
		fallback_owners = generate_font_fallbacks(components, &fallbacks, system_collection) or {
			components.log(.error, err.msg())
			[]arc.Arc[directwrite.NativeHandle]{}
		}
	}
	defer { drop_owned(fallback_owners) }
	return FontInfo{ family: family.clone(), face: face, features: features, fallbacks: if fallback_owners.len > 0 {
		fallback_owners[0].clone()
	} else {
		none
	}, collection: collection.clone() }
}

fn (mut state State) select_from_collections(components &Components, font &Font) ?FontId {
	for index in 0 .. 2 {
		collection := if index == 0 {
			state.custom_collection.clone()
		} else {
			state.system_collection.clone()
		}
		defer { drop_owned(collection) }
		info := make_font_from_font_collection(components, font, &collection, state.system_collection.get()) or {
			components.log(.error, err.msg())
			continue
		}
		id := FontId{ value: state.fonts.len }
		identity := info.face.get().identity
		state.fonts << info
		state.face_ids[identity] = id
		return id
	}
	return none
}

fn (mut state State) select_and_cache_font(components &Components, font &Font) ?FontId {
	mut selected := state.select_from_collections(components, font)
	if selected == none {
		if collection := components.handle(NativeCall{ op: .system_font_collection, target: components.factory.get().id(), update: true }) {
			state.system_collection = collection
		} else {
			components.log(.error, err.msg())
		}
		selected = state.select_from_collections(components, font)
	}
	id := selected or { return none }
	state.font_ids[font.identity()] = id
	return id
}

fn (mut state State) add_fonts(components &Components, fonts [][]u8) ! {
	for index in 0 .. fonts.len { add_font_data(components, &fonts[index])! }
	set := components.handle(NativeCall{ op: .create_font_set, target: components.builder.get().id() })!
	defer { drop_owned(set) }
	state.custom_collection = components.handle(NativeCall{ op: .collection_from_set, target: components.factory.get().id(), other: set.get().id() })!
}

fn add_font_data(components &Components, data &[]u8) ! {
	file := components.handle(NativeCall{ op: .memory_font_reference, target: components.loader.get().id(), factory: components.factory.get().id(), data: data.clone() })!
	defer { drop_owned(file) }
	_ := components.call(NativeCall{ op: .builder_add_font_file, target: components.builder.get().id(), other: file.get().id() })!
}

fn (state &State) font_metrics(components &Components, id FontId) !FontMetrics {
	metrics := (components.call(NativeCall{ op: .font_metrics, target: state.fonts[id.value].face.get().id() })!).metrics
	return FontMetrics{ units_per_em: metrics.units_per_em, ascent: metrics.ascent, descent: -f32(metrics.descent), line_gap: metrics.line_gap, underline_position: metrics.underline_position, underline_thickness: metrics.underline_thickness, cap_height: metrics.cap_height, x_height: metrics.x_height, bounding_box: Bounds{ origin: Point{ x: metrics.glyph_left, y: metrics.glyph_bottom }, size: Size{ width: int(metrics.glyph_right) - int(metrics.glyph_left), height: int(metrics.glyph_top) - int(metrics.glyph_bottom) } } }
}

fn (state &State) get_typographic_bounds(components &Components, id FontId, glyph GlyphId) !Bounds {
	metrics := (components.call(NativeCall{ op: .glyph_metrics, target: state.fonts[id.value].face.get().id(), index: u16(glyph.value) })!).glyph_metrics
	return Bounds{ origin: Point{ x: metrics.left_side_bearing, y: metrics.vertical_origin_y + metrics.bottom_side_bearing - int(metrics.advance_height) }, size: Size{ width: int(metrics.advance_width) - metrics.left_side_bearing - metrics.right_side_bearing, height: int(metrics.advance_height) - metrics.top_side_bearing - metrics.bottom_side_bearing } }
}

fn (state &State) get_advance(components &Components, id FontId, glyph GlyphId) !Size {
	metrics := (components.call(NativeCall{ op: .glyph_metrics, target: state.fonts[id.value].face.get().id(), index: u16(glyph.value) })!).glyph_metrics
	return Size{ width: metrics.advance_width }
}

fn (state &State) glyph_for_char(components &Components, id FontId, character rune) ?GlyphId {
	result := components.call(NativeCall{ op: .glyph_indices, target: state.fonts[id.value].face.get().id(), index: u32(character) }) or {
		components.log(.error, err.msg())
		return none
	}
	defer { drop_owned(result) }
	return GlyphId{ value: u16(result.count) }
}

fn (state &State) all_font_names(components &Components) []string {
	mut names := get_font_names_from_collection(components, state.system_collection.get(), &components.locale)
	names << get_font_names_from_collection(components, state.custom_collection.get(), &components.locale)
	return names
}
