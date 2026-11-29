// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub struct EventOffsetRange {
pub:
	start int
	end   int
}

pub struct EventUtf16Selection {
pub:
	id    u64
	start int
	end   int
}

fn event_utf16_length(text string) int {
	mut length := 0
	for character in text.runes() { length += if u32(character) > 0xffff { 2 } else { 1 } }
	return length
}

fn event_clip_utf16(text string, offset i64, right bool) int {
	maximum := event_utf16_length(text)
	// Rust casts a negative signed result back to usize before clipping, making
	// it an out-of-bounds positive offset rather than clamping it to zero.
	if offset < 0 || offset >= i64(maximum) { return maximum }
	mut position := 0
	for character in text.runes() {
		length := if u32(character) > 0xffff { 2 } else { 1 }
		if i64(position) == offset { return position }
		if i64(position + length) > offset {
			return if right { position + length } else { position }
		}
		position += length
	}
	return maximum
}

// editor.rs:10826. Apply the newest selection's UTF-16 deltas to every
// selection, preserving left/right clipping at surrogate-pair boundaries.
pub fn event_selection_replacement_ranges(text string, range EventOffsetRange, selections []EventUtf16Selection) []EventOffsetRange {
	if selections.len == 0 { return []EventOffsetRange{} }
	mut newest := 0
	for index in 1 .. selections.len {
		if selections[index].id >= selections[newest].id { newest = index }
	}
	start_delta := i64(range.start) - i64(selections[newest].start)
	end_delta := i64(range.end) - i64(selections[newest].end)
	mut result := []EventOffsetRange{cap: selections.len}
	for selection in selections {
		result << EventOffsetRange{
			start: event_clip_utf16(text, i64(selection.start) + start_delta, false)
			end:   event_clip_utf16(text, i64(selection.end) + end_delta, true)
		}
	}
	return result
}
