// vtest vflags: -ownership
module customhighlights

fn fixture_host() StyleHost {
	return StyleHost{
		highlight: fn (base HighlightStyle, top HighlightStyle) HighlightStyle {
			return HighlightStyle{base.id * 10 + top.id}
		}
	}
}

fn one_buffer(text string) MultiBufferSnapshot {
	length := text.len
	return new_snapshot([source_chunk(0, text, none, ChunkMetadata{})], [BufferSpan{1, ByteRange{0, length}}])
}

fn interval(start int, end int) AnchorRange { return AnchorRange{Anchor{start}, Anchor{end}} }

fn test_overlaps_and_deterministic_key_order() {
	snapshot := one_buffer('abcdefgh'.to_owned())
	highlights := TextHighlights{
		entries: [
			TextHighlight{HighlightKey{.editor, 0}, HighlightStyle{2}, [interval(1, 5)]},
			TextHighlight{HighlightKey{.buffer_search_highlights, 0}, HighlightStyle{1}, [interval(3, 7)]},
		]
	}
	mut chunks := snapshot.new_chunks(ByteRange{0, 8}, LanguageAwareStyling{}, &highlights, none, fixture_host())
	mut texts := []string{}
	mut styles := []u64{}
	for {
		chunk := chunks.next() or { break }
		texts << chunk.text.copy_value()
		styles << if style := chunk.highlight_style { style.id } else { 0 }
	}
	assert texts == ['a', 'bc', 'de', 'fg', 'h']
	assert styles == [u64(0), 2, 12, 1, 0]
}

fn test_semantic_tokens_take_only_highest_precedence() {
	snapshot := one_buffer('abcdef'.to_owned())
	semantic := SemanticTokensHighlights{
		buffers: [BufferSemanticHighlights{
			buffer_id: 1
			tokens:    [SemanticToken{interval(0, 6), 1, 0}, SemanticToken{interval(0, 6), 9, 1}]
			interner:  [HighlightStyle{3}, HighlightStyle{4}]
		}]
	}
	highlights := TextHighlights{ entries: [TextHighlight{HighlightKey{.editor, 0}, HighlightStyle{5}, [interval(0, 6)]}] }
	mut chunks := snapshot.new_chunks(ByteRange{0, 6}, LanguageAwareStyling{}, &highlights, &semantic, fixture_host())
	chunk := chunks.next() or { panic('missing chunk') }
	assert (chunk.highlight_style or { panic('missing style') }).id == 45
	assert chunks.next() == none
}

fn test_equal_endpoints_remove_before_inserting_same_tag() {
	snapshot := one_buffer('abcd'.to_owned())
	highlights := TextHighlights{
		entries: [TextHighlight{HighlightKey{.editor, 0}, HighlightStyle{7}, [
			interval(0, 2),
			interval(2, 4),
		]}]
	}
	mut chunks := snapshot.new_chunks(ByteRange{0, 4}, LanguageAwareStyling{}, &highlights, none, fixture_host())
	first := chunks.next() or { panic('missing first') }
	second := chunks.next() or { panic('missing second') }
	assert first.text.copy_value() == 'ab' && second.text.copy_value() == 'cd'
	assert (first.highlight_style or { panic('style') }).id == 7
	assert (second.highlight_style or { panic('style') }).id == 7
}

fn test_seek_clears_active_styles_and_rebuilds_endpoints() {
	snapshot := one_buffer('abcdefgh'.to_owned())
	highlights := TextHighlights{ entries: [TextHighlight{HighlightKey{.editor, 0}, HighlightStyle{7}, [interval(0, 3)]}] }
	mut chunks := snapshot.new_chunks(ByteRange{0, 8}, LanguageAwareStyling{}, &highlights, none, fixture_host())
	first := chunks.next() or { panic('missing first') }
	assert (first.highlight_style or { panic('style') }).id == 7
	chunks.seek(ByteRange{5, 8})
	last := chunks.next() or { panic('missing seek output') }
	assert last.text.copy_value() == 'fgh' && last.highlight_style == none
	assert chunks.next() == none
	assert first.text.copy_value() == 'abc'
}

fn test_empty_and_outside_intervals_produce_no_extra_chunks() {
	snapshot := one_buffer('abcdefgh'.to_owned())
	highlights := TextHighlights{
		entries: [TextHighlight{HighlightKey{.editor, 0}, HighlightStyle{7}, [
			interval(0, 2),
			interval(3, 3),
			interval(6, 8),
		]}]
	}
	mut chunks := snapshot.new_chunks(ByteRange{2, 6}, LanguageAwareStyling{}, &highlights, none, fixture_host())
	chunk := chunks.next() or { panic('missing chunk') }
	assert chunk.text.copy_value() == 'cdef' && chunk.highlight_style == none
	assert chunks.next() == none
}

fn test_semantics_scoped_to_buffers_intersecting_range() {
	snapshot := one_buffer('abc'.to_owned())
	semantic := SemanticTokensHighlights{
		buffers: [BufferSemanticHighlights{
			buffer_id: 99
			tokens:    [SemanticToken{interval(0, 3), 1, 0}]
			interner:  [HighlightStyle{8}]
		}]
	}
	mut chunks := snapshot.new_chunks(ByteRange{0, 3}, LanguageAwareStyling{}, none, &semantic, fixture_host())
	chunk := chunks.next() or { panic('missing') }
	assert chunk.highlight_style == none
}

fn test_bitmaps_preserve_utf8_tabs_newlines_after_splitting() {
	snapshot := one_buffer('α\tβ\nxyz'.to_owned())
	highlights := TextHighlights{ entries: [TextHighlight{HighlightKey{.editor, 0}, HighlightStyle{7}, [interval(2, 6)]}] }
	mut chunks := snapshot.new_chunks(ByteRange{0, 9}, LanguageAwareStyling{}, &highlights, none, fixture_host())
	for {
		chunk := chunks.next() or { break }
		for index in 0 .. chunk.text.len() {
			byte := chunk.text.at(index)
			assert chunk.chars.has(index) == (byte & 0xc0 != 0x80)
			assert chunk.tabs.has(index) == (byte == `\t`)
			assert chunk.newlines.has(index) == (byte == `\n`)
		}
	}
}

fn test_full_width_bitmap_and_split_across_halves() {
	snapshot := one_buffer('x'.repeat(128))
	mut plain := snapshot.new_chunks(ByteRange{0, 128}, LanguageAwareStyling{}, none, none, fixture_host())
	all := plain.next() or { panic('missing') }
	assert all.chars.low == ~u64(0) && all.chars.high == ~u64(0)
	assert plain.next() == none
	highlights := TextHighlights{ entries: [TextHighlight{HighlightKey{.editor, 0}, HighlightStyle{7}, [interval(64, 65)]}] }
	mut split := snapshot.new_chunks(ByteRange{0, 128}, LanguageAwareStyling{}, &highlights, none, fixture_host())
	first := split.next() or { panic('first') }
	second := split.next() or { panic('second') }
	third := split.next() or { panic('third') }
	assert first.text.len() == 64 && first.chars.low == ~u64(0) && first.chars.high == 0
	assert second.text.len() == 1 && second.chars.low == 1 && second.chars.high == 0
	assert third.text.len() == 63 && third.chars.low == (u64(1) << 63) - 1
}

fn test_chunk_boundaries_and_metadata_are_preserved() {
	snapshot := new_snapshot([
		source_chunk(0, 'abc'.to_owned(), HighlightStyle{1}, ChunkMetadata{ is_tab: true }),
		source_chunk(3, 'def'.to_owned(), none, ChunkMetadata{ is_inlay: true }),
	], [BufferSpan{1, ByteRange{0, 6}}])
	mut chunks := snapshot.new_chunks(ByteRange{1, 5}, LanguageAwareStyling{}, none, none, fixture_host())
	first := chunks.next() or { panic('first') }
	second := chunks.next() or { panic('second') }
	assert first.text.copy_value() == 'bc' && first.metadata.is_tab
	assert second.text.copy_value() == 'de' && second.metadata.is_inlay
}

fn retained_chunk_after_source_scope() Chunk {
	snapshot := one_buffer('retained'.to_owned())
	mut chunks := snapshot.new_chunks(ByteRange{0, 8}, LanguageAwareStyling{}, none, none, fixture_host())
	return chunks.next() or { panic('missing') }
}

fn test_chunk_retains_snapshot_bytes_after_iterator_and_snapshot_drop() {
	chunk := retained_chunk_after_source_scope()
	assert chunk.text.copy_value() == 'retained'
	assert chunk.text.len() == 8
}
