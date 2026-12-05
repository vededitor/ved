module gpuitextsystem

import sync.arc

// Placeholder state adapter for the sibling line_wrapper module. It retains the
// strong TextSystem owner while in use; only CharWidthCache returns to the pool.
pub struct LineWrapper {
pub:
	font_id   FontId
	font_size f32
mut:
	text_system arc.Arc[TextSystem]
	char_widths CharWidthCache
}

pub struct LineWrapperHandle implements Drop {
mut:
	wrapper     LineWrapper
	text_system arc.Arc[TextSystem]
	returned    bool
}

pub fn line_wrapper(system &arc.Arc[TextSystem], font Font, size f32) LineWrapperHandle {
	inner := system.get()
	id := inner.resolve_font(&font)
	key := '${id}:${size}'
	mut widths := CharWidthCache{}
	lock inner.cache {
		if key !in inner.cache.wrapper_pool { inner.cache.wrapper_pool[key] = []CharWidthCache{} }
		if inner.cache.wrapper_pool[key].len > 0 { widths = inner.cache.wrapper_pool[key].pop() }
	}
	return LineWrapperHandle{ wrapper: LineWrapper{ font_id: id, font_size: size, text_system: system.clone(), char_widths: widths }, text_system: system.clone() }
}

@[markused]
pub fn (mut handle LineWrapperHandle) drop() {
	if handle.returned { return }
	inner := handle.text_system.get()
	key := '${handle.wrapper.font_id}:${handle.wrapper.font_size}'
	lock inner.cache {
		inner.cache.wrapper_pool[key] << handle.wrapper.char_widths.clone()
	}
	handle.returned = true
	handle.wrapper.text_system.drop()
	handle.wrapper.char_widths = CharWidthCache{}
	handle.text_system.drop()
}

pub fn (handle &'a LineWrapperHandle) deref['a]() &'a LineWrapper { return &handle.wrapper }

pub fn (mut handle LineWrapperHandle) deref_mut() &LineWrapper { return &handle.wrapper }
