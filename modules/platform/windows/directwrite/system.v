module directwrite

import sync.arc

pub fn new_text_system(backend Backend) !DirectWriteTextSystem {
	owner := arc.new(backend)
	factory := native_handle(&owner, NativeCall{ op: .create_factory })!
	loader := native_handle(&owner, NativeCall{ op: .create_loader, target: factory.get().id() })!
	_ := native_call(&owner, NativeCall{ op: .register_loader, target: factory.get().id(), other: loader.get().id() })!
	registration := Registration{ backend: owner.clone(), factory: factory.clone(), loader: loader.clone(), registered: true }
	builder := native_handle(&owner, NativeCall{ op: .create_font_set_builder, target: factory.get().id() })!
	locale_reply := native_call(&owner, NativeCall{ op: .default_locale }) or { NativeReply{} }
	defer { drop_owned(locale_reply) }
	locale := utf16_lossy(&locale_reply.wide)
	subpixel := get_system_subpixel_rendering(&owner)
	ui_font := get_system_ui_font_name(&owner)
	components := Components{ registration: registration, backend: owner, factory: factory, loader: loader, builder: builder, locale: locale.clone(), renderer: new_text_renderer_wrapper(locale), system_ui_font_name: ui_font, system_subpixel_rendering: subpixel }
	system_collection := components.handle(NativeCall{ op: .system_font_collection, target: components.factory.get().id() }) or { return error('Failed to get system font collection: ${err}') }
	set := components.handle(NativeCall{ op: .create_font_set, target: components.builder.get().id() })!
	defer { drop_owned(set) }
	custom := components.handle(NativeCall{ op: .collection_from_set, target: components.factory.get().id(), other: set.get().id() })!
	return DirectWriteTextSystem{ components: components, state: new_state_cell(State{ system_collection: system_collection, custom_collection: custom }) }
}

pub fn (system &DirectWriteTextSystem) add_fonts(fonts [][]u8) ! {
	mut guard := system.state.get().borrow_mut()
	guard.data.add_fonts(&system.components, fonts) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
}

pub fn (system &DirectWriteTextSystem) all_font_names() []string {
	guard := system.state.get().borrow_mut()
	result := guard.data.all_font_names(&system.components)
	drop_owned(guard)
	return result
}

pub fn (system &DirectWriteTextSystem) font_id(font &Font) !FontId {
	mut guard := system.state.get().borrow_mut()
	if id := guard.data.font_ids[font.identity()] {
		drop_owned(guard)
		return id
	}
	id := guard.data.select_and_cache_font(&system.components, font) or {
		drop_owned(guard)
		return error('Failed to select font: ${font.family}')
	}
	drop_owned(guard)
	return id
}

pub fn (system &DirectWriteTextSystem) font_metrics(id FontId) !FontMetrics {
	guard := system.state.get().borrow_mut()
	value := guard.data.font_metrics(&system.components, id) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return value
}

pub fn (system &DirectWriteTextSystem) typographic_bounds(id FontId, glyph GlyphId) !Bounds {
	guard := system.state.get().borrow_mut()
	value := guard.data.get_typographic_bounds(&system.components, id, glyph) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return value
}

pub fn (system &DirectWriteTextSystem) advance(id FontId, glyph GlyphId) !Size {
	guard := system.state.get().borrow_mut()
	value := guard.data.get_advance(&system.components, id, glyph) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return value
}

pub fn (system &DirectWriteTextSystem) glyph_for_char(id FontId, character rune) ?GlyphId {
	guard := system.state.get().borrow_mut()
	value := guard.data.glyph_for_char(&system.components, id, character)
	drop_owned(guard)
	return value
}

pub fn (system &DirectWriteTextSystem) recommended_rendering_mode(_ FontId, _ f32) TextRenderingMode {
	return if system.components.system_subpixel_rendering { .subpixel } else { .grayscale }
}
