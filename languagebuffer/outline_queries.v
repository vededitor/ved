// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

pub struct Outline implements IClone {
pub:
	items []AnchorOutlineItem
}

// Returns the buffer outline; an optional theme highlights the symbol text.
pub fn (snapshot &BufferSnapshot) outline(theme ?&Theme) Outline {
	return Outline{items: snapshot.outline_items_containing(OffsetRange{0, snapshot.text.len()}, true, theme)}
}

// Returns the nested symbols containing the position, with optional highlighting.
pub fn (snapshot &BufferSnapshot) symbols_containing(position int, theme ?&Theme) []AnchorOutlineItem {
	start := snapshot.text.clip_offset(max(0, position - 1), .left)
	end := snapshot.text.clip_offset(position + 1, .right)
	items := snapshot.outline_items_containing(OffsetRange{start, end}, false, theme)
	mut result := []AnchorOutlineItem{}
	mut previous_depth := ?int(none)
	for item in items {
		keep := if previous := previous_depth { item.item.depth > previous } else { true }
		previous_depth = item.item.depth
		if keep { result << item }
	}
	return result
}

pub fn (snapshot &BufferSnapshot) outline_ranges_containing(range OffsetRange) []PointRange {
	mut result := []PointRange{}
	for mat in snapshot.matches(range, .outline, QueryOptions{}) {
		config := snapshot.syntax.layers[mat.layer].language.get().outline_config or { continue }
		for capture in mat.captures {
			if capture.index != config.item_capture { continue }
			node := &snapshot.syntax.layers[capture.layer].nodes[capture.node]
			if node.range.end >= range.start && node.range.start <= range.end {
				result << PointRange{node.start_point, node.end_point}
			}
			break
		}
	}
	return result
}

pub fn (snapshot &BufferSnapshot) outline_range_containing(range OffsetRange) ?PointRange {
	values := snapshot.outline_ranges_containing(range)
	if values.len == 0 { return none }
	return values[0]
}

fn (snapshot &BufferSnapshot) outline_anchor_range(range OffsetRange) AnchorRange {
	return AnchorRange{snapshot.text.anchor_after(range.start), snapshot.text.anchor_before(range.end)}
}

pub fn (snapshot &BufferSnapshot) outline_items_containing(range OffsetRange, extra bool, theme ?&Theme) []AnchorOutlineItem {
	mut result := []AnchorOutlineItem{}
	for item in snapshot.outline_items_containing_internal(range, extra, theme) {
		mut body := ?AnchorRange(none)
		mut annotation := ?AnchorRange(none)
		if r := item.body_range { body = snapshot.outline_anchor_range(r) }
		if r := item.annotation_range { annotation = snapshot.outline_anchor_range(r) }
		result << AnchorOutlineItem{range: snapshot.outline_anchor_range(item.range),
			selection_range: snapshot.outline_anchor_range(item.selection_range),
			source_range_for_text: snapshot.outline_anchor_range(item.source_range_for_text),
			body_range: body, annotation_range: annotation, item: item}
	}
	return result
}

pub fn (snapshot &BufferSnapshot) outline_items_as_points_containing(range OffsetRange, extra bool, theme ?&Theme) []PointOutlineItem {
	mut result := []PointOutlineItem{}
	for item in snapshot.outline_items_containing_internal(range, extra, theme) {
		mut body := ?PointRange(none)
		mut annotation := ?PointRange(none)
		if r := item.body_range { body = r.to_point(&snapshot.text) }
		if r := item.annotation_range { annotation = r.to_point(&snapshot.text) }
		result << PointOutlineItem{range: item.range.to_point(&snapshot.text),
			selection_range: item.selection_range.to_point(&snapshot.text),
			source_range_for_text: item.source_range_for_text.to_point(&snapshot.text),
			body_range: body, annotation_range: annotation, item: item}
	}
	return result
}

pub fn (snapshot &BufferSnapshot) outline_items_as_offsets_containing(range OffsetRange, extra bool, theme ?&Theme) []OutlineItem {
	return snapshot.outline_items_containing_internal(range, extra, theme)
}

fn (snapshot &BufferSnapshot) outline_items_containing_internal(range OffsetRange, extra bool, theme ?&Theme) []OutlineItem {
	mut items := []OutlineItem{}
	mut annotations := []RowRange{}
	for mat in snapshot.matches(range, .outline, QueryOptions{}) {
		config := snapshot.syntax.layers[mat.layer].language.get().outline_config or { continue }
		if item := snapshot.next_outline_item(&config, &mat, range, extra, theme) {
			items << item
		} else if annotation_index := config.annotation_capture {
			for capture in mat.captures {
				if capture.index != annotation_index { continue }
				node := &snapshot.syntax.layers[capture.layer].nodes[capture.node]
				mut rows := RowRange{node.start_point.row, node.end_point.row}
				if node.end_point.row > node.start_point.row && node.end_point.column == 0 { rows.end-- }
				if annotations.len > 0 && annotations.last().end >= if rows.start > 0 { rows.start - 1 } else { 0 } {
					annotations[annotations.len - 1].end = rows.end
				} else { annotations << rows }
				break
			}
		}
	}
	items.sort_with_compare(fn (a &OutlineItem, b &OutlineItem) int {
		if a.range.start != b.range.start { return compare_int(a.range.start, b.range.start) }
		return compare_int(b.range.end, a.range.end)
	})
	// Assign depths from containment and convert each accompanying range together.
	mut ends := []int{}
	mut annotation_index := 0
	for i in 0 .. items.len {
		for ends.len > 0 && ends.last() < items[i].range.end { ends.pop() }
		items[i].depth = ends.len
		point := snapshot.text.point(items[i].range.start+0)
		preceding_row := if point.row > 0 { point.row - 1 } else { 0 }
		for annotation_index < annotations.len {
			annotation := annotations[annotation_index]
			if annotation.end < preceding_row { annotation_index++; continue }
			if annotation.end == preceding_row {
				items[i].annotation_range = PointRange{Point{row: annotation.start}, Point{row: annotation.end, column: snapshot.text.line_len(annotation.end)}}.to_offset(&snapshot.text)
				annotation_index++
			}
			break
		}
		ends << items[i].range.end+0
	}
	return items
}

struct OutlineTextRange {
	range OffsetRange
	is_name bool
}

fn (snapshot &BufferSnapshot) next_outline_item(config &OutlineConfig, mat &SyntaxMatch, query OffsetRange, extra bool, theme ?&Theme) ?OutlineItem {
	mut item_range := ?OffsetRange(none)
	for capture in mat.captures {
		if capture.index == config.item_capture { item_range = OffsetRange{start:snapshot.syntax.layers[capture.layer].nodes[capture.node].range.start,end:snapshot.syntax.layers[capture.layer].nodes[capture.node].range.end}; break }
	}
	range := item_range or { return none }
	if range.end < query.start || range.start > query.end { return none }
	mut open_offset := ?int(none)
	mut close_offset := ?int(none)
	mut ranges := []OutlineTextRange{}
	for capture in mat.captures {
		node := &snapshot.syntax.layers[capture.layer].nodes[capture.node]
		is_name := capture.index == config.name_capture
		is_context := option_is_u32(config.context_capture,capture.index) || (extra && option_is_u32(config.extra_context_capture,capture.index))
		if is_name || is_context {
			mut span := copy_range(&node.range)
			if node.end_point.row > node.start_point.row { span.end = span.start + int(snapshot.text.line_len(node.start_point.row)) - int(node.start_point.column) }
			if span.len() > 0 { ranges << OutlineTextRange{span, is_name} }
		} else if option_is_u32(config.open_capture,capture.index) { open_offset = node.range.end+0
		} else if option_is_u32(config.close_capture,capture.index) { close_offset = node.range.start+0 }
	}
	if ranges.len == 0 { return none }
	source_range := OffsetRange{ranges[0].range.start, ranges.last().range.end}
	mut selection := ?OffsetRange(none)
	for part in ranges {
		if !part.is_name { continue }
		if old := selection { selection = OffsetRange{old.start, part.range.end} } else { selection = part.range }
	}
	selection_range := selection or { return none }
	mut text := ''
	mut highlights := []StyledRange{}
	mut names := []OffsetRange{}
	mut chunks := snapshot.raw_chunks(source_range, LanguageAwareStyling{tree_sitter: true, diagnostics: true})
	mut last_end := 0
	for part in ranges {
		space_added := text.len > 0 && part.range.start > last_end
		if space_added { text += ' ' }
		before := text.len
		mut offset := part.range.start
		chunks.seek(part.range)
		for {
			chunk := chunks.next() or { break }
			length := min(chunk.text.len, part.range.end - offset)
			if highlight := chunk.syntax_highlight_id {
				if t := theme { if style := t.syntax[highlight] { highlights << StyledRange{OffsetRange{text.len, text.len + length}, style} } }
			}
			text += (*chunk.text)[..length]
			offset += length
			if offset >= part.range.end { break }
		}
		if part.is_name { names << OffsetRange{if space_added && names.len > 0 { before - 1 } else { before }, text.len} }
		last_end = part.range.end
	}
	mut body := ?OffsetRange(none)
	if open := open_offset { if close := close_offset { body = OffsetRange{open, close} } }
	// The depth is assigned after the enclosing items have been sorted.
	return OutlineItem{range: range, selection_range: selection_range, source_range_for_text: source_range, text: text,
		highlight_ranges: highlights, name_ranges: names, body_range: body}
}

fn compare_int(a int, b int) int { return if a < b { -1 } else if a > b { 1 } else { 0 } }

pub fn (snapshot &BufferSnapshot) debug_variables_query(range OffsetRange) []ObjectRange {
	return snapshot.object_ranges(OffsetRange{snapshot.text.clip_offset(range.start, .left), snapshot.text.clip_offset(range.end, .right)}, .debug_variables, QueryOptions{})
}

pub fn (snapshot &BufferSnapshot) text_object_ranges(range OffsetRange, options QueryOptions) []ObjectRange {
	return snapshot.object_ranges(OffsetRange{snapshot.text.clip_offset(range.start, .left), min(snapshot.text.len(), snapshot.text.clip_offset(range.end, .right))}, .text_objects, options)
}

fn (snapshot &BufferSnapshot) object_ranges(range OffsetRange, query QueryKind, options QueryOptions) []ObjectRange {
	mut result := []ObjectRange{}
	for mat in snapshot.matches(range, query, options) {
		language := snapshot.syntax.layers[mat.layer].language.get()
		mut captures := []ObjectRange{}
		for capture in mat.captures {
			kind := if query == .debug_variables { language.debug_objects[capture.index] or { continue } } else { language.text_objects[capture.index] or { continue } }
			span := snapshot.syntax.layers[capture.layer].nodes[capture.node].range
			mut found := false
			for i in 0 .. captures.len {
				if captures[i].kind == kind { captures[i].range.start = min(captures[i].range.start, span.start); captures[i].range.end = max(captures[i].range.end, span.end); found = true; break }
			}
			if !found { captures << ObjectRange{range: span, kind: kind} }
		}
		for captures.len > 0 { capture := captures.pop(); if capture.range.start < range.end && capture.range.end > range.start { result << capture } }
	}
	return result
}

// Each language's redaction query runs only over its associated buffer section.
pub fn (snapshot &BufferSnapshot) redacted_ranges(range OffsetRange) []OffsetRange {
	mut result := []OffsetRange{}
	for mat in snapshot.matches(range, .redactions, QueryOptions{}) {
		index := snapshot.syntax.layers[mat.layer].language.get().redaction_capture or { break }
		mut found := ?OffsetRange(none)
		for capture in mat.captures { if capture.index == index { found = snapshot.syntax.layers[capture.layer].nodes[capture.node].range; break } }
		// Rust from_fn ends when this match lacks the requested capture.
		result << found or { break }
	}
	return result
}

pub struct InjectionRange implements IClone {
pub:
	range OffsetRange
	language Language
}

pub fn (snapshot &BufferSnapshot) injections_intersecting_range(range OffsetRange) []InjectionRange {
	mut result := []InjectionRange{}
	for mat in snapshot.matches(range, .injections, QueryOptions{}) {
		index := snapshot.syntax.layers[mat.layer].language.get().content_capture or { break }
		mut found := ?OffsetRange(none)
		for capture in mat.captures { if capture.index == index { found = snapshot.syntax.layers[capture.layer].nodes[capture.node].range; break } }
		span := found or { break }
		language := snapshot.language_at(span.start) or { break }
		result << InjectionRange{span, language}
	}
	return result
}

pub fn (snapshot &BufferSnapshot) words_in_range(query WordsQuery) map[string]AnchorRange {
	mut words := map[string]AnchorRange{}
	mut query_chars := []rune{}
	if text := query.fuzzy_contents { if text.len == 0 { return words }; query_chars = text.runes() }
	mut scope := ?LanguageScope(none)
	if language := snapshot.language_value { scope = LanguageScope{language: language.clone()} }
	classifier := CharClassifier.new(scope)
	mut query_index := 0
	mut word_start := ?int(none)
	mut offset := query.range.start
	mut chunks := snapshot.raw_chunks(query.range, LanguageAwareStyling{})
	for {
		chunk := chunks.next() or { break }
		for ch in chunk.text.runes() {
			if classifier.is_word(ch) {
				if word_start == none { word_start = offset }
				if query_index < query_chars.len && rust_lowercase(ch) == rust_lowercase(query_chars[query_index]) { query_index++ }
			} else {
				if start := word_start {
					if query_index == query_chars.len {
						text := snapshot.text.view(OffsetRange{start, offset}).clone()
						// Skip digit-leading words as a heuristic against useless completions.
						if !query.skip_digits || text.len == 0 || text[0] < `0` || text[0] > `9` { words[text] = AnchorRange{snapshot.text.anchor_before(start), snapshot.text.anchor_after(offset)} }
					}
				}
				word_start = none
				query_index = 0
			}
			offset += ch.str().len
		}
	}
	// Delimiter processing above intentionally does not flush a final word at EOF.
	return words
}
