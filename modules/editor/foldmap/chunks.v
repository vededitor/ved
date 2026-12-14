// SPDX-License-Identifier: GPL-3.0-or-later
module foldmap

struct CachedChunk implements Owned, Drop {
	start int
	chunk Chunk
}

@[markused]
fn (mut cached CachedChunk) drop() { cached.chunk.drop() }

pub struct FoldChunks implements Owned, Drop {
	snapshot FoldSnapshot
mut:
	index             int
	inlay_chunks      InlayChunks
	cached            []CachedChunk
	inlay_offset      int
	output_offset     int
	max_output_offset int
}

pub fn (snapshot &FoldSnapshot) chunks(range OffsetRange, language_aware LanguageAwareStyling, highlights &Highlights) FoldChunks {
	found := seek_offset(&snapshot.transforms, range.start, false, .right)
	start := found.start.input.len + range.start - found.start.output.len
	end := if found.index >= snapshot.transforms.len || snapshot.transforms[found.index].is_fold() {
		start
	} else if range.end < found.end.output.len {
		found.start.input.len + range.end - found.start.output.len
	} else {
		found.end.input.len
	}
	return FoldChunks{ snapshot: snapshot.clone(), index: found.index, inlay_chunks: new_inlay_chunks(&snapshot.inlay_snapshot, OffsetRange{start, end}, language_aware, highlights), inlay_offset: start, output_offset: range.start, max_output_offset: range.end }
}

pub fn (snapshot &FoldSnapshot) chunks_at(start FoldPoint) FoldChunks {
	return snapshot.chunks(OffsetRange{start.to_offset(snapshot).value, snapshot.len().value}, LanguageAwareStyling{}, &Highlights{})
}

@[markused]
pub fn (mut chunks FoldChunks) drop() {
	chunks.snapshot.drop()
	chunks.inlay_chunks.drop()
	chunks.cached.clear()
	unsafe { chunks.cached.free() }
}

pub fn (mut chunks FoldChunks) seek(range OffsetRange) {
	found := seek_offset(&chunks.snapshot.transforms, range.start, false, .right)
	start := found.start.input.len + range.start - found.start.output.len
	end := if found.index >= chunks.snapshot.transforms.len || chunks.snapshot.transforms[found.index].is_fold() {
		start
	} else if range.end < found.end.output.len {
		found.start.input.len + range.end - found.start.output.len
	} else {
		found.end.input.len
	}
	chunks.index = found.index
	chunks.inlay_chunks.seek(OffsetRange{start, end})
	chunks.cached.clear()
	chunks.inlay_offset = start
	chunks.output_offset = range.start
	chunks.max_output_offset = range.end
}

pub fn (chunks &FoldChunks) offset() FoldOffset { return FoldOffset{chunks.output_offset} }

pub fn (mut chunks FoldChunks) next() ?Chunk {
	if chunks.output_offset >= chunks.max_output_offset || chunks.index >= chunks.snapshot.transforms.len {
		return none
	}
	transform := &chunks.snapshot.transforms[chunks.index]
	if transform.is_fold() {
		placeholder := &transform.placeholders[0]
		chunks.cached.clear()
		chunks.inlay_offset += transform.value.input.len
		for chunks.index < chunks.snapshot.transforms.len {
			end := prefix(&chunks.snapshot.transforms, chunks.index + 1).input.len
			if chunks.inlay_offset < end { break }
			chunks.index++
		}
		chunks.output_offset += placeholder.text.len
		return Chunk{ text: placeholder.text.clone(), chars: placeholder.chars, renderers: [placeholder.renderer.clone()] }
	}
	position := at(&chunks.snapshot.transforms, chunks.index)
	if chunks.inlay_offset == position.start.input.len && chunks.inlay_chunks.position != chunks.inlay_offset {
		end := if chunks.max_output_offset < position.end.output.len {
			position.start.input.len + chunks.max_output_offset - position.start.output.len
		} else {
			position.end.input.len
		}
		chunks.inlay_chunks.seek(OffsetRange{chunks.inlay_offset, end})
	}
	if chunks.cached.len == 0 {
		start := chunks.inlay_chunks.position
		chunk := chunks.inlay_chunks.next() or { return none }
		chunks.cached << CachedChunk{ start: start, chunk: chunk }
	}
	cached := &chunks.cached[0]
	chunk := &cached.chunk
	buffer_end := cached.start + chunk.text.len
	transform_end := position.end.input.len
	end := min_int(buffer_end, transform_end)
	bit_start := chunks.inlay_offset - cached.start
	bit_end := end - cached.start
	mask := bitmap_mask(bit_end)
	result := Chunk{ text: chunk.text[bit_start..bit_end], tabs: bitmap_and(chunk.tabs.shifted_right(bit_start), mask), chars: bitmap_and(chunk.chars.shifted_right(bit_start), mask), newlines: bitmap_and(chunk.newlines.shifted_right(bit_start), mask), syntax_highlight_id: chunk.syntax_highlight_id, highlight_style: chunk.highlight_style, diagnostic_severity: chunk.diagnostic_severity, is_unnecessary: chunk.is_unnecessary, is_tab: chunk.is_tab, is_inlay: chunk.is_inlay, underline: chunk.underline, renderers: chunk.renderers.clone(), owners: chunk.owners.clone() }
	if end == transform_end {
		chunks.index++
	} else if end == buffer_end {
		chunks.cached.clear()
	}
	chunks.inlay_offset = end
	chunks.output_offset += result.text.len
	return result
}

fn bitmap_mask(end int) Bitmap {
	if end >= 128 { return Bitmap{ low: ~u64(0), high: ~u64(0) } }
	if end >= 64 {
		return Bitmap{ low: ~u64(0), high: if end == 64 {
			u64(0)
		} else {
			(u64(1) << (end - 64)) - 1
		} }
	}
	return Bitmap{ low: if end == 0 { u64(0) } else { (u64(1) << end) - 1 } }
}

fn bitmap_and(a Bitmap, b Bitmap) Bitmap {
	return Bitmap{ low: a.low & b.low, high: a.high & b.high }
}

pub struct FoldChars implements Owned, Drop {
mut:
	chunks  FoldChunks
	current []rune
	index   int
}

pub fn (snapshot &FoldSnapshot) chars_at(start FoldPoint) FoldChars {
	return FoldChars{ chunks: snapshot.chunks_at(start) }
}

@[markused]
pub fn (mut chars FoldChars) drop() {
	chars.chunks.drop()
	unsafe { chars.current.free() }
}

pub fn (mut chars FoldChars) next() ?rune {
	for chars.index >= chars.current.len {
		mut chunk := chars.chunks.next() or { return none }
		chars.current = chunk.text.runes()
		chunk.drop()
		chars.index = 0
	}
	value := chars.current[chars.index]
	chars.index++
	return value
}

pub fn (snapshot &FoldSnapshot) text() string {
	mut chunks := snapshot.chunks_at(FoldPoint{})
	defer { chunks.drop() }
	mut output := ''.to_owned()
	for {
		mut chunk := chunks.next() or { break }
		output += chunk.text
		chunk.drop()
	}
	return output
}
