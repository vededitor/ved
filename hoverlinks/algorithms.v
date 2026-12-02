// SPDX-License-Identifier: GPL-3.0-or-later
module hoverlinks

import encoding.utf8

pub fn (r &RangeInEditor) as_text_range() ?AnchorRange {
	if r.kind == .text { return r.text }
	return none
}

pub fn (r &RangeInEditor) point_within_range(point &TriggerPoint, snapshot &Snapshot, host &Host) bool {
	if r.kind == .text && point.kind == .text {
		c := host.core.get()
		if !c.api.can_resolve(c.id, snapshot, r.text.start)
			|| !c.api.can_resolve(c.id, snapshot, r.text.end)
			|| !c.api.can_resolve(c.id, snapshot, point.text) {
			return false
		}
		return c.api.compare(c.id, snapshot, r.text.start, point.text) <= 0
			&& c.api.compare(c.id, snapshot, r.text.end, point.text) >= 0
	}
	if r.kind == .inlay && point.kind == .inlay_hint {
		// Rust Range.contains is half-open for both endpoints of the hint part.
		return r.inlay.inlay == point.inlay.inlay
			&& r.inlay.range.start <= point.inlay.range.start && point.inlay.range.start < r.inlay.range.end
			&& r.inlay.range.start <= point.inlay.range.end && point.inlay.range.end < r.inlay.range.end
	}
	return false
}

pub fn (p &TriggerPoint) anchor() Anchor {
	if p.kind == .text { return p.text }
	return p.inlay.inlay_position
}

// Document-link file URIs use the LSP location pipeline and its optional
// line/column fragment; other schemes retain the regular URL navigation path.
// hover_links.rs adapted L109-L112
// Convert a `documentLink` target URI into a [`HoverLink`], reusing the
// existing navigation paths: `file://` URIs go through the LSP location
// pipeline (so an optional `#line[,column]` fragment is honored), while
// any other scheme is opened as a regular URL.
// end hover_links.rs adapted
pub fn document_link_target_to_hover_link(target &string, server_id u64, host &Host) HoverLink {
	c := host.core.get()
	if facts := c.api.parse_uri(c.id, target) {
		if facts.is_file && facts.valid_lsp_uri {
			mut position := LspPosition{}
			if fragment := facts.fragment {
				if parsed := c.api.source_position(c.id, &fragment) { position = parsed }
			}
			return HoverLink{ kind: .lsp_location, lsp: LspLocation{ uri: target.clone(), start: position, end: position }, server_id: server_id }
		}
	}
	return HoverLink{ kind: .url, url: target.clone() }
}

// hover_links.rs adapted L162-L163
// Exclude definition links that points back to cursor position.
// (i.e., currently cursor upon definition).
// end hover_links.rs adapted
pub fn exclude_link_to_position(buffer &Entity, current_position Anchor, link &LocationLink, host &Host) bool {
	// Exclude a definition whose target includes the current cursor position.
	// The lower-bound comparison biases only the cursor's start check right.
	snapshot := host.buffer_snapshot(buffer)
	if buffer.id() != link.target.buffer.id() { return true }
	c := host.core.get()
	biased := c.api.bias(c.id, &snapshot, current_position, .right)
	// A buffer snapshot's native token is also a valid CRDT comparison snapshot.
	s := Snapshot{ native: snapshot.native.clone() }
	return !(c.api.compare(c.id, &s, biased, link.target.range.start) >= 0
		&& c.api.compare(c.id, &s, current_position, link.target.range.end) <= 0)
}

struct RuneSpan implements Copy {
	value rune
	start int
	end   int
}

// Decode only the requested character. Zed buffer snapshots guarantee valid
// UTF-8 and anchor boundaries; scanning never materializes the whole buffer.
fn rune_at(text &string, start int) RuneSpan {
	first := (*text)[start]
	mut width := 1
	mut value := u32(first)
	if first >= 0xf0 {
		width = 4
		value = u32(first & 7)
	} else if first >= 0xe0 {
		width = 3
		value = u32(first & 15)
	} else if first >= 0xc0 {
		width = 2
		value = u32(first & 31)
	}
	assert start + width <= text.len
	for i in 1 .. width { value = (value << 6) | u32((*text)[start + i] & 63) }
	return RuneSpan{ value: rune(value), start: start, end: start + width }
}

fn rune_before(text &string, end int) RuneSpan {
	mut start := end - 1
	for start > 0 && ((*text)[start] & 0xc0) == 0x80 { start-- }
	return rune_at(text, start)
}

pub fn find_url(buffer &Entity, position Anchor, host &Host) ?FoundText {
	snapshot := host.buffer_snapshot(buffer)
	return find_url_in_snapshot(&snapshot, position, host)
}

pub fn find_url_in_snapshot(snapshot &BufferSnapshot, position Anchor, host &Host) ?FoundText {
	offset := host.offset(snapshot, position)
	assert offset >= 0 && offset <= snapshot.text.len
	mut token_start := offset
	mut token_end := offset
	mut found_start := false
	mut found_end := false
	mut count := 0
	for token_start > 0 && count < 2048 {
		span := rune_before(&snapshot.text, token_start)
		count++
		if utf8.is_space(span.value) {
			found_start = true
			break
		}
		token_start -= span.end - span.start
	}
	// hover_links.rs adapted L786-L786
	// Check if we didn't find the starting whitespace or if we didn't reach the start of the buffer
	// end hover_links.rs adapted
	// A truncated left token is not a complete candidate unless it reaches BOF.
	if !found_start && token_start != 0 { return none }
	mut forward_count := u64(0)
	budget := u64(2048) - u64(offset - token_start)
	for token_end < snapshot.text.len && forward_count < budget {
		span := rune_at(&snapshot.text, token_end)
		forward_count++
		if utf8.is_space(span.value) {
			found_end = true
			break
		}
		token_end += span.end - span.start
	}
	// hover_links.rs adapted L801-L802
	// Check if we didn't find the ending whitespace or if we read more or equal than LIMIT
	// which at this point would happen only if we reached the end of buffer
	// end hover_links.rs adapted
	// If EOF ends the token, the whole token must still fit below LIMIT.
	if !found_end && token_end - token_start >= 2048 { return none }
	input := snapshot.text[token_start..token_end]
	c := host.core.get()
	links := c.api.find_url_ranges(c.id, &input)
	relative := offset - token_start
	for link in links {
		assert 0 <= link.start && link.start <= link.end && link.end <= input.len
		if link.start <= relative && link.end >= relative {
			return FoundText{
				range: AnchorRange{ start: host.anchor_at(snapshot, token_start + link.start, .left), end: host.anchor_at(snapshot, token_start + link.end, .right) }
				text:  input[link.start..link.end]
			}
		}
	}
	return none
}

pub fn find_url_from_range(buffer &Entity, range AnchorRange, host &Host) ?string {
	snapshot := host.buffer_snapshot(buffer)
	start := host.offset(&snapshot, range.start)
	end := host.offset(&snapshot, range.end)
	mut token_start := if start < end { start } else { end }
	mut token_end := if start > end { start } else { end }
	range_len := token_end - token_start
	if range_len >= 2048 { return none }
	assert token_start >= 0 && token_end <= snapshot.text.len
	mut count := 0
	// hover_links.rs adapted L845-L845
	// Skip leading whitespace
	// end hover_links.rs adapted
	// Trim leading whitespace, using the source's character-counted take.
	for token_start < snapshot.text.len && count < range_len {
		span := rune_at(&snapshot.text, token_start)
		count++
		if !utf8.is_space(span.value) { break }
		token_start += span.end - span.start
	}
	count = 0
	// hover_links.rs adapted L853-L853
	// Skip trailing whitespace
	// end hover_links.rs adapted
	// Trim trailing whitespace before requiring one link to cover all text.
	for token_end > 0 && count < range_len {
		span := rune_before(&snapshot.text, token_end)
		count++
		if !utf8.is_space(span.value) { break }
		token_end -= span.end - span.start
	}
	if token_start >= token_end { return none }
	text := snapshot.text[token_start..token_end]
	c := host.core.get()
	links := c.api.find_url_ranges(c.id, &text)
	if links.len > 0 && links[0].start == 0 && links[0].end == text.len { return text }
	return none
}

// Strip common prose and Markdown wrappers. Keep punctuation-trimmed matches
// first, then the first ](...) capture, then the raw candidate as fallback.
// hover_links.rs adapted L1041-L1044
// Generates candidate file paths by stripping common punctuation wrappers.
// Handles markdown patterns like [title](path), `path`, (path), as well as
// partial wrappers where punctuation only appears on one side (e.g. path) or path`).
// Returns candidates ordered from most-specific (most trimmed) to least-specific (raw).
// end hover_links.rs adapted
pub fn link_pattern_file_candidates(candidate &string) []FileCandidate {
	mut result := []FileCandidate{}
	// hover_links.rs adapted L1058-L1058
	// Trim leading and trailing punctuation iteratively
	// end hover_links.rs adapted
	mut start := 0
	mut end := candidate.len
	// hover_links.rs adapted L1049-L1049
	// Punctuation that commonly wraps file paths in prose/markdown
	// end hover_links.rs adapted
	// Wrapper punctuation is ASCII; slicing still uses UTF-8 byte offsets.
	// hover_links.rs adapted L1062-L1062
	// Trim leading punctuation
	// end hover_links.rs adapted
	for start < candidate.len && (*candidate)[start] in [u8(96), `(`, `[`, `{`, `<`, `"`, `'`] {
		start++
	}
	// hover_links.rs adapted L1071-L1071
	// Trim trailing punctuation
	// end hover_links.rs adapted
	for end > 0 && (*candidate)[end - 1] in [u8(96), `)`, `]`, `}`, `>`, `"`, `'`, `.`, `,`, `:`,
		`;`, `!`, `?`] {
		end--
	}
	// hover_links.rs adapted L1080-L1080
	// Add trimmed candidate first (highest priority) if it differs from original
	// end hover_links.rs adapted
	// Add the most trimmed candidate only when trimming changed the token.
	if start < end && (start > 0 || end < candidate.len) {
		result << FileCandidate{ path: candidate[start..end], range: OffsetRange{ start: start, end: end } }
	}
	// hover_links.rs adapted L1085-L1086
	// Extract markdown link destination: [title](path) or ](path) -> path
	// This also handles bare (path) wrapping.
	// end hover_links.rs adapted
	// This is the exact first-match language of regex ]\(([^)]*)\).
	// An unterminated earlier opening can include a later opening in its capture.
	if begin := candidate.index('](') {
		capture_start := begin + 2
		if close := candidate[capture_start..].index(')') {
			capture_end := capture_start + close
			text := candidate[capture_start..capture_end]
			mut duplicate := false
			for item in result {
				if item.path == text {
					duplicate = true
					break
				}
			}
			// hover_links.rs adapted L1091-L1091
			// Avoid duplicate if punctuation trimming already found this
			// end hover_links.rs adapted
			// The regex candidate is deduplicated by text, not by source range.
			if !duplicate {
				result << FileCandidate{ path: text, range: OffsetRange{ start: capture_start, end: capture_end } }
			}
		}
	}
	// hover_links.rs adapted L1098-L1098
	// Always include the raw candidate as fallback (lowest priority)
	// end hover_links.rs adapted
	// The raw token is always retained, even if another candidate has its text.
	result << FileCandidate{ path: candidate.clone(), range: OffsetRange{ start: 0, end: candidate.len } }
	return result
}

pub fn surrounding_filename(snapshot &BufferSnapshot, position Anchor, host &Host) ?FoundText {
	offset := host.offset(snapshot, position)
	assert offset >= 0 && offset <= snapshot.text.len
	mut token_start := offset
	mut token_end := offset
	mut found_start := false
	mut found_end := false
	mut inside_quotes := false
	mut reverse_chars := []rune{}
	mut count := 0
	mut cursor := offset
	for cursor > 0 && count < 2048 {
		span := rune_before(&snapshot.text, cursor)
		cursor = span.start
		count++
		// hover_links.rs adapted L1121-L1121
		// Escaped whitespace
		// end hover_links.rs adapted
		// Remove the escape before whitespace while retaining both source bytes.
		if utf8.is_space(span.value) && cursor > 0 && count < 2048 && rune_before(&snapshot.text, cursor).value == `\\` {
			reverse_chars << span.value
			token_start -= span.end - span.start
			cursor--
			count++
			token_start--
			continue
		}
		if utf8.is_space(span.value) {
			found_start = true
			break
		}
		// hover_links.rs adapted L1133-L1137
		// Quote characters open a quoted region that is stripped from the
		// returned filename. Backticks and parens are NOT treated this way —
		// they are kept as part of the token so that downstream candidate
		// generation (link_pattern_file_candidates) can trim them and produce
		// a tight highlight range via make_range.
		// end hover_links.rs adapted
		// Quotes delimit a region and are stripped. Backticks and parentheses
		// remain in the token for candidate generation and tight highlighting.
		if span.value in [`"`, `'`] && !inside_quotes {
			found_start = true
			inside_quotes = true
			break
		}
		reverse_chars << span.value
		token_start -= span.end - span.start
	}
	if !found_start && token_start != 0 { return none }
	mut chars := []rune{}
	for j := reverse_chars.len - 1; j >= 0; j-- { chars << reverse_chars[j] }
	mut forward_count := u64(0)
	budget := u64(2048) - u64(offset - token_start)
	cursor = offset
	for cursor < snapshot.text.len && forward_count < budget {
		span := rune_at(&snapshot.text, cursor)
		cursor = span.end
		forward_count++
		// hover_links.rs adapted L1158-L1158
		// Skip escaped whitespace
		// end hover_links.rs adapted
		// A backslash followed by whitespace consumes two source characters.
		if span.value == `\\` && cursor < snapshot.text.len && forward_count < budget && utf8.is_space(rune_at(&snapshot.text, cursor).value) {
			token_end += span.end - span.start
			space := rune_at(&snapshot.text, cursor)
			cursor = space.end
			forward_count++
			token_end += space.end - space.start
			chars << space.value
			continue
		}
		if utf8.is_space(span.value) {
			found_end = true
			break
		}
		if span.value in [`"`, `'`] {
			// hover_links.rs adapted L1172-L1172
			// If we're inside quotes, we stop when we come across the next quote
			// end hover_links.rs adapted
			// The next quote closes a region; an opening forward quote is skipped.
			if inside_quotes {
				found_end = true
				break
			}
			// hover_links.rs adapted L1177-L1177
			// Otherwise, we skip the quote
			// end hover_links.rs adapted
			// Skip an opening quote encountered while scanning forward.
			inside_quotes = true
			token_end += span.end - span.start
			continue
		}
		chars << span.value
		token_end += span.end - span.start
	}
	if !found_end && token_end - token_start >= 2048 { return none }
	if chars.len == 0 { return none }
	return FoundText{
		range: AnchorRange{ start: host.anchor_at(snapshot, token_start, .left), end: host.anchor_at(snapshot, token_end, .right) }
		text:  chars.string()
	}
}
