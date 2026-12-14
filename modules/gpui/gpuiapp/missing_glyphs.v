// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc

@[unsafe]
pub fn (mut slot MissingGlyphCallbackSlot) replace(callback MissingGlyphCallback, platform &PlatformHost) MissingGlyphSubscription {
	slot.next_id++
	slot.current.store(slot.next_id)
	active := arc.new_atomic(1)
	slot.entry = [MissingGlyphEntry{ id: slot.next_id, callback: [callback], active: active.clone() }]
	return MissingGlyphSubscription{ active: active, current: slot.current.clone(), id: slot.next_id, platform: platform.clone() }
}

pub fn (mut slot MissingGlyphCallbackSlot) remove(registration_id u64) bool {
	if slot.entry.len > 0 && slot.entry[0].id == registration_id {
		slot.entry.clear()
		slot.current.store(0)
		return true
	}
	return false
}

pub fn (mut app App) invoke_missing_glyphs(glyphs &[]MissingGlyph) {
	if app.missing_glyph_callback.entry.len == 0 { return }
	if app.missing_glyph_callback.entry[0].active.load() < 0 {
		app.missing_glyph_callback.entry.clear()
		app.missing_glyph_reporting = false
		app.platform.command(.disable_missing_glyphs)
		return
	}
	if app.missing_glyph_callback.entry[0].owned_callback.len > 0 {
		registration := app.missing_glyph_callback.entry[0].id
		mut pending := []OwnedGlyphCallback{}
		pending << app.missing_glyph_callback.entry[0].owned_callback.pop()
		pending[0].invoke(glyphs, mut app)
		if app.missing_glyph_callback.entry.len > 0 && app.missing_glyph_callback.entry[0].id == registration && app.missing_glyph_callback.entry[0].active.load() == 1 {
			app.missing_glyph_callback.entry[0].owned_callback << pending.pop()
		}
		pending.clear()
		return
	}
	if app.missing_glyph_callback.entry[0].callback.len == 0 { return }
	registration := app.missing_glyph_callback.entry[0].id
	callback := app.missing_glyph_callback.entry[0].callback.pop()
	// The callback is temporarily absent. Reentrancy returns immediately, and a
	// replacement made by the callback must not be overwritten with this callback.
	callback(glyphs, mut app)
	if app.missing_glyph_callback.entry.len > 0 && app.missing_glyph_callback.entry[0].id == registration {
		app.missing_glyph_callback.entry[0].callback << callback
	}
}

@[unsafe]
pub fn (mut app App) on_missing_glyphs(callback MissingGlyphCallback) MissingGlyphSubscription {
	registration := app.missing_glyph_callback.replace(callback, &app.platform)
	if !app.missing_glyph_receiver_started {
		app.platform.command(.receive_missing_glyphs)
		app.missing_glyph_receiver_started = true
	}
	app.missing_glyph_reporting = true
	app.platform.command(.enable_missing_glyphs)
	return registration
}
