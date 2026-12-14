// SPDX-License-Identifier: GPL-3.0-or-later
module customhighlights

pub struct CustomHighlightsChunks['a] {
	multibuffer_snapshot      &'a MultiBufferSnapshot
	text_highlights           TextHighlights
	has_text_highlights       bool
	semantic_token_highlights SemanticTokensHighlights
	has_semantic_highlights   bool
	style_host                StyleHost
mut:
	buffer_chunks       MultiBufferChunks
	buffer_chunk        ?InternalChunk
	offset              int
	highlight_endpoints []HighlightEndpoint
	active_highlights   []ActiveHighlight
}

struct HighlightEndpoint {
	offset int
	tag    HighlightKey
	style  ?HighlightStyle
}

struct ActiveHighlight {
	tag   HighlightKey
	style HighlightStyle
}

pub fn (snapshot &'a MultiBufferSnapshot) new_chunks['a](range ByteRange, language_aware LanguageAwareStyling, text_highlights ?&'a TextHighlights, semantic_token_highlights ?&'a SemanticTokensHighlights, style_host StyleHost) CustomHighlightsChunks['a] {
	mut endpoints := []HighlightEndpoint{}
	create_highlight_endpoints(&range, text_highlights, semantic_token_highlights, snapshot.storage.get(), mut endpoints)
	return CustomHighlightsChunks['a]{
		multibuffer_snapshot:      snapshot
		text_highlights:           if h := text_highlights { h.clone() } else { TextHighlights{} }
		has_text_highlights:       text_highlights != none
		semantic_token_highlights: if h := semantic_token_highlights {
			h.clone()
		} else {
			SemanticTokensHighlights{}
		}
		has_semantic_highlights:   semantic_token_highlights != none
		style_host:                style_host
		buffer_chunks:             MultiBufferChunks{ storage: snapshot.storage.clone(), language_aware: language_aware, range: range.clone() }
		offset:                    range.start
		highlight_endpoints:       endpoints
	}
}

pub fn (mut chunks CustomHighlightsChunks['a]) seek['a](new_range ByteRange) {
	create_highlight_endpoints(&new_range, if chunks.has_text_highlights {
		?&TextHighlights(&chunks.text_highlights)
	} else {
		none
	}, if chunks.has_semantic_highlights {
		?&SemanticTokensHighlights(&chunks.semantic_token_highlights)
	} else {
		none
	}, chunks.buffer_chunks.storage.get(), mut chunks.highlight_endpoints)
	chunks.offset = new_range.start
	chunks.buffer_chunks.seek(new_range)
	chunks.buffer_chunk = none
	chunks.active_highlights.clear()
}

fn create_highlight_endpoints(range &ByteRange, text_highlights ?&TextHighlights, semantic_token_highlights ?&SemanticTokensHighlights, buffer &SnapshotStorage, mut endpoints []HighlightEndpoint) {
	endpoints.clear()
	if highlights := text_highlights {
		for group in highlights.entries {
			// Exclude touching intervals, preserving Rust's comparator tie breaks.
			mut lo := 0
			mut hi := group.ranges.len
			for lo < hi {
				mid := lo + (hi - lo) / 2
				if group.ranges[mid].end.offset <= range.start { lo = mid + 1 } else { hi = mid }
			}
			start_ix := lo
			hi = group.ranges.len
			for lo < hi {
				mid := lo + (hi - lo) / 2
				if group.ranges[mid].start.offset < range.end { lo = mid + 1 } else { hi = mid }
			}
			// Anchor summaries are resolved by the host snapshot adapter. End
			// sorting remains explicit because source batches may nest.
			mut selected := group.ranges[start_ix..lo].clone()
			selected.sort_with_compare(fn (a &AnchorRange, b &AnchorRange) int {
				return compare_int(a.end.offset, b.end.offset)
			})
			for interval in selected {
				if interval.start.offset == interval.end.offset { continue }
				endpoints << HighlightEndpoint{interval.start.offset, group.tag, group.style}
				endpoints << HighlightEndpoint{interval.end.offset, group.tag, none}
			}
		}
	}
	if highlights := semantic_token_highlights {
		for buffer_id in buffer.buffer_ids_for_range(range.clone()) {
			for group in highlights.buffers {
				if group.buffer_id != buffer_id { continue }
				mut lo := 0
				mut hi := group.tokens.len
				for lo < hi {
					mid := lo + (hi - lo) / 2
					if group.tokens[mid].range.end.offset <= range.start {
						lo = mid + 1
					} else {
						hi = mid
					}
				}
				start_ix := lo
				hi = group.tokens.len
				for lo < hi {
					mid := lo + (hi - lo) / 2
					if group.tokens[mid].range.start.offset < range.end {
						lo = mid + 1
					} else {
						hi = mid
					}
				}
				mut selected := group.tokens[start_ix..lo].clone()
				selected.sort_with_compare(fn (a &SemanticToken, b &SemanticToken) int {
					return compare_int(a.range.end.offset, b.range.end.offset)
				})
				for token in selected {
					if token.range.start.offset == token.range.end.offset { continue }
					tag := HighlightKey{.semantic_token, token.precedence}
					endpoints << HighlightEndpoint{token.range.start.offset, tag, group.interner[token.style]}
					endpoints << HighlightEndpoint{token.range.end.offset, tag, none}
				}
				break
			}
		}
	}
	endpoints.sort_with_compare(fn (a &HighlightEndpoint, b &HighlightEndpoint) int {
		return -a.cmp(b)
	})
}

fn compare_int(a int, b int) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn (a &HighlightEndpoint) partial_cmp(b &HighlightEndpoint) ?int { return a.cmp(b) }

fn (a &HighlightEndpoint) cmp(b &HighlightEndpoint) int {
	position := compare_int(a.offset, b.offset)
	if position != 0 { return position }
	a_start := a.style != none
	b_start := b.style != none
	if a_start != b_start { return if a_start { 1 } else { -1 } }
	return a.tag.cmp(b.tag)
}

fn (mut chunks CustomHighlightsChunks['a]) activate['a](tag HighlightKey, style ?HighlightStyle) {
	mut index := 0
	for index < chunks.active_highlights.len && chunks.active_highlights[index].tag.cmp(tag) < 0 {
		index++
	}
	if index < chunks.active_highlights.len && chunks.active_highlights[index].tag == tag {
		chunks.active_highlights.delete(index)
	}
	if value := style { chunks.active_highlights.insert(index, ActiveHighlight{tag, value}) }
}

pub fn (mut chunks CustomHighlightsChunks['a]) next['a]() ?Chunk {
	mut next_highlight_endpoint := int(0x7fffffff)
	for chunks.highlight_endpoints.len > 0 {
		endpoint := chunks.highlight_endpoints.last()
		if endpoint.offset > chunks.offset {
			next_highlight_endpoint = endpoint.offset
			break
		}
		chunks.activate(endpoint.tag, endpoint.style)
		chunks.highlight_endpoints.delete_last()
	}
	mut chunk := chunks.buffer_chunk or { chunks.buffer_chunks.next() or { return none } }
	for chunk.length == 0 { chunk = chunks.buffer_chunks.next() or { return none } }
	split_idx := min_int(chunk.length, next_highlight_endpoint - chunks.offset)
	assert split_idx >= 0
	// Rust str::split_at rejects boundaries inside a UTF-8 character.
	assert split_idx == chunk.length || chunk.chars.has(split_idx)
	chunks.offset += split_idx
	chars := chunk.chars.prefix(split_idx)
	tabs := chunk.tabs.prefix(split_idx)
	newlines := chunk.newlines.prefix(split_idx)
	mut highlight := chunk.highlight_style
	chunks.buffer_chunk = InternalChunk{
		source_index:    chunk.source_index
		source_start:    chunk.source_start + split_idx
		length:          chunk.length - split_idx
		chars:           chunk.chars.shift_right(split_idx)
		tabs:            chunk.tabs.shift_right(split_idx)
		newlines:        chunk.newlines.shift_right(split_idx)
		highlight_style: chunk.highlight_style
		metadata:        chunk.metadata
	}
	for index, active in chunks.active_highlights {
		overridden_by_later_semantic_token := active.tag.kind == .semantic_token
			&& index + 1 < chunks.active_highlights.len
			&& chunks.active_highlights[index + 1].tag.kind == .semantic_token
		if overridden_by_later_semantic_token { continue }
		highlight = if previous := highlight {
			chunks.style_host.highlight(previous, active.style)
		} else {
			active.style
		}
	}
	return Chunk{ text: SharedTextRange{ owner: chunks.buffer_chunks.storage.clone(), source_index: chunk.source_index, start: chunk.source_start, end: chunk.source_start + split_idx }, chars: chars, tabs: tabs, newlines: newlines, highlight_style: highlight, metadata: chunk.metadata }
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }
