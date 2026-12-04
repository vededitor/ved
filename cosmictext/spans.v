module cosmictext

pub fn is_paragraph_separator(character rune, mut host Host) !bool { return host.bidi_paragraph_separator(character) }
pub fn contains_paragraph_separator(text &string, mut host Host) !bool {
	mut ascii := true
	for byte in text.bytes() { if byte in [u8(10), 13, 28, 29, 30] { return true }; if byte >= 128 { ascii = false } }
	if ascii { return false }
	for character in text.runes() { if is_paragraph_separator(character, mut host)! { return true } }
	return false
}

pub fn clip_font_runs(runs &[]FontRun, range ByteRange) []FontRun {
	mut result := []FontRun{}
	mut offset := 0
	for run in runs {
		start := offset
		offset += run.len
		if offset <= range.start { continue }
		if start >= range.end { break }
		clipped_start := if start > range.start { start } else { range.start }
		clipped_end := if offset < range.end { offset } else { range.end }
		if clipped_start < clipped_end { result << FontRun{len: clipped_end - clipped_start, font_id: run.font_id} }
	}
	return result
}

pub fn slot_font_id(slot ?int, primary FontId, chain &[]FallbackEntry) FontId { if index := slot { return chain[index].font_id }; return primary }

pub fn charmap_covers(fonts &[]LoadedFont, id FontId, character rune, mut host Host) !bool {
	if id.value < 0 || id.value >= fonts.len { return false }
	return host.glyph_id(fonts[id.value].font.get(), character)! != 0
}

pub fn pick_covering_slot(character rune, current ?int, primary FontId, chain &[]FallbackEntry, fonts &[]LoadedFont, mut host Host) !OptionalSlot {
	if u32(character) <= 0x7f { return OptionalSlot{} }
	if charmap_covers(fonts, primary, character, mut host)! { return OptionalSlot{} }
	current_id := slot_font_id(current, primary, chain)
	if charmap_covers(fonts, current_id, character, mut host)! { return OptionalSlot{value: current} }
	for index, entry in chain { if charmap_covers(fonts, entry.font_id, character, mut host)! { return OptionalSlot{value: index} } }
	return OptionalSlot{}
}
pub struct OptionalSlot { pub: value ?int }

pub fn compute_run_spans(text &string, run_offset int, run_len int, primary FontId, chain &[]FallbackEntry, fonts &[]LoadedFont, mut host Host) ![]RunSpan {
	mut spans := []RunSpan{}
	end := run_offset + run_len
	if end <= run_offset { return spans }
	if chain.len == 0 { return [RunSpan{start: run_offset, end: end, font_id: primary}] }
	run_text := text[run_offset..end].clone()
	graphemes := host.grapheme_ranges(&run_text)!
	mut span_start := run_offset
	mut span_slot := ?int(none)
	mut span_font := primary
	for grapheme in graphemes {
		absolute := run_offset + grapheme.start
		runes := run_text[grapheme.start..grapheme.end].runes()
		character := if runes.len == 0 { rune(0) } else { runes[0] }
		selected := pick_covering_slot(character, span_slot, primary, chain, fonts, mut host)!
		if selected.value == span_slot { continue }
		if absolute > span_start { spans << RunSpan{start: span_start, end: absolute, slot: span_slot, font_id: span_font} }
		span_start = absolute
		span_slot = selected.value
		span_font = slot_font_id(span_slot, primary, chain)
	}
	if span_start < end { spans << RunSpan{start: span_start, end: end, slot: span_slot, font_id: span_font} }
	return spans
}
