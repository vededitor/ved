// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

// The public cursor carries a direct loan of the snapshot. The source's private
// iterator keeps its stack/cache state separately; neither layer replaces the
// owning snapshot with an ID or an untracked pointer.
pub struct BufferChunks[^a] {
	owner &^a BufferSnapshot
mut:
	iterator InternalBufferChunks[^a]
}

// A yielded chunk retains the same Arc string as its snapshot. The byte range
// remains valid after the borrowed cursor and the original snapshot are gone.
pub struct SharedTextRange implements IClone, Owned {
	text SharedText
	range OffsetRange
}

pub fn (view &SharedTextRange) len() int { return view.range.len() }
pub fn (view &SharedTextRange) at(index int) u8 {
	assert index >= 0 && index < view.len()
	return (*view.text.get())[view.range.start + index]
}
pub fn (view &SharedTextRange) copy_value() string {
	return (*view.text.get())[view.range.start..view.range.end].clone()
}

pub struct Chunk implements Owned {
pub:
	text SharedTextRange
	syntax_highlight_id ?u32
	highlight_style ?Style
	diagnostic_severity ?DiagnosticSeverity
	tabs Bitmap128
	chars Bitmap128
	newlines Bitmap128
	is_unnecessary bool
	is_tab bool
	is_inlay bool
	underline bool
}

pub fn (snapshot &^a BufferSnapshot) chunks[^a](range OffsetRange, styling LanguageAwareStyling) BufferChunks[^a] {
	return BufferChunks[^a]{owner:snapshot,iterator:snapshot.raw_chunks(range,styling)}
}

pub fn (mut chunks BufferChunks[^a]) seek[^a](range OffsetRange) {
	chunks.iterator.seek(range)
}

pub fn (chunks &BufferChunks) range() OffsetRange {
	return chunks.iterator.range()
}

pub fn (chunks &BufferChunks) offset() int {
	return chunks.iterator.offset()
}

pub fn (mut chunks BufferChunks[^a]) next[^a]() ?Chunk {
	start:=chunks.iterator.offset()
	chunk:=chunks.iterator.next() or {return none}
	return Chunk{text:SharedTextRange{text:chunks.owner.text.content.clone(),range:OffsetRange{start,start+chunk.text.len}},
		syntax_highlight_id:chunk.syntax_highlight_id,highlight_style:chunk.highlight_style,
		diagnostic_severity:chunk.diagnostic_severity,tabs:chunk.tabs,chars:chunk.chars,newlines:chunk.newlines,
		is_unnecessary:chunk.is_unnecessary,is_tab:chunk.is_tab,is_inlay:chunk.is_inlay,underline:chunk.underline}
}
