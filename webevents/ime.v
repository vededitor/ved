// SPDX-License-Identifier: GPL-3.0-or-later
module webevents

fn utf16_units(text &string) []u16 {
	mut result := []u16{}
	for r in text.runes() {
		if r <= 0xffff {
			result << u16(r)
		} else {
			n := u32(r) - 0x10000
			result << u16(0xd800 + (n >> 10))
			result << u16(0xdc00 + (n & 0x3ff))
		}
	}
	return result
}

fn utf16_lossy(units &[]u16) string {
	mut runes := []rune{}
	mut i := 0
	for i < units.len {
		unit := units[i]
		if unit >= 0xd800 && unit <= 0xdbff {
			if i + 1 < units.len && units[i + 1] >= 0xdc00 && units[i + 1] <= 0xdfff {
				runes << rune(0x10000 + ((u32(unit) - 0xd800) << 10) + (u32(units[i + 1]) - 0xdc00))
				i += 2
				continue
			}
			runes << rune(0xfffd)
		} else if unit >= 0xdc00 && unit <= 0xdfff {
			runes << rune(0xfffd)
		} else {
			runes << rune(unit)
		}
		i++
	}
	return runes.string()
}

fn saturating_sub(value int, amount int) int {
	return if value > amount { value - amount } else { 0 }
}

pub struct Edit {
pub:
	range Range
	text  string
}

pub fn diff_ime(snapshot &Snapshot) ?Edit {
	if snapshot.mirror_value == snapshot.mirror_stored { return none }
	old := utf16_units(&snapshot.mirror_stored)
	updated := utf16_units(&snapshot.mirror_value)
	mut suffix := -1
	if caret := snapshot.selection_start {
		candidate := saturating_sub(updated.len, caret)
		if candidate <= old.len && old[old.len - candidate..] == updated[updated.len - candidate..] {
			suffix = candidate
		}
	}
	if suffix < 0 {
		suffix = 0
		for suffix < old.len && suffix < updated.len && old[old.len - suffix - 1] == updated[updated.len - suffix - 1] {
			suffix++
		}
	}
	mut prefix := 0
	for prefix < old.len - suffix && prefix < updated.len - suffix && old[prefix] == updated[prefix] {
		prefix++
	}
	text := utf16_lossy(&updated[prefix..updated.len - suffix])
	before := saturating_sub(snapshot.stored_selection.start, prefix)
	after := saturating_sub(old.len - suffix, snapshot.stored_selection.end)
	selected := snapshot.selected_range or { return none }
	return Edit{Range{saturating_sub(selected.start, before), selected.end + after}, text}
}

pub fn import_input(event &DomEvent, state &WindowState, mut services Services) {
	if state.composing || event.composing { return }
	snapshot := services.query()
	if !snapshot.input_handler { return }
	if edit := diff_ime(&snapshot) {
		services.perform(Action{ kind: .replace_text, range: edit.range, text: edit.text })
		services.perform(Action{ kind: .adopt_mirror })
	}
}

pub fn import_selection(state &WindowState, mut services Services) {
	snapshot := services.query()
	if state.composing || !snapshot.mirror_focused || snapshot.mirror_value != snapshot.mirror_stored {
		return
	}
	start := snapshot.selection_start or { return }
	end := snapshot.selection_end or { start }
	if start == snapshot.stored_selection.start && end == snapshot.stored_selection.end { return }
	if selected := snapshot.selected_range {
		if selected.start >= snapshot.stored_selection.start && selected.end >= snapshot.stored_selection.end {
			alignment := selected.start - snapshot.stored_selection.start
			if alignment == selected.end - snapshot.stored_selection.end && snapshot.input_handler {
				services.perform(Action{ kind: .set_selection, range: Range{alignment + start, alignment + end} })
				services.perform(Action{ kind: .adopt_mirror })
				return
			}
		}
	}
	services.perform(Action{ kind: .reject_selection })
	schedule_ime_mirror_sync(mut services)
}

pub fn (window &Window) paste(event &DomEvent, mut services Services) ?PasteWork {
	if !event.clipboard_available { return none }
	mut text := ?string(none)
	if value := event.clipboard_text {
		if value.len > 0 { text = value.clone() }
	}
	mut files := []ImageFile{}
	for file in event.images {
		if file.format in ['png', 'jpeg', 'jpg', 'gif', 'webp', 'bmp', 'tiff', 'svg', 'ico'] {
			files << file.clone()
		}
	}
	if text == none && files.len == 0 { return none }
	prevent(mut services)
	if files.len == 0 {
		if value := text {
			services.perform(Action{ kind: .paste, entries: [ClipboardEntry{ text: value }] })
		}
		return none
	}
	return PasteWork{window.clone(), text, files}
}
