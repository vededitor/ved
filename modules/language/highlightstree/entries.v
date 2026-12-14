module highlightstree

pub struct FormattedRange {
pub:
	display   string
	buffer_id u64
	points    PointRange
}

pub fn format_anchor_range(range AnchorRange, snapshot &Snapshot) ?FormattedRange {
	if !range.start.valid || !range.end.valid { return none }
	mut start_found := false
	mut end_found := false
	for excerpt in snapshot.excerpts {
		if excerpt.buffer_id == range.start.buffer_id && excerpt.id == range.start.excerpt_id {
			start_found = true
		}
		if excerpt.buffer_id == range.end.buffer_id && excerpt.id == range.end.excerpt_id {
			end_found = true
		}
	}
	if !start_found || !end_found { return none }
	start := range.start.point
	end := range.end.point
	return FormattedRange{
		display:   '[${start.row + 1}:${start.column + 1} - ${end.row + 1}:${end.column + 1}]'
		buffer_id: range.start.buffer_id
		points:    PointRange{start, end}
	}
}

pub fn excerpt_label_for(entry &HighlightEntry, snapshot &Snapshot) string {
	for excerpt in snapshot.excerpts {
		if excerpt.id == entry.range.start.excerpt_id && excerpt.buffer_id == entry.range.start.buffer_id {
			if path := excerpt.path { return path.clone() }
		}
	}
	return 'untitled'.to_owned()
}

fn optional_compare(a ?string, b ?string) int {
	if av := a {
		if bv := b {
			return if av == bv {
				0
			} else if av < bv {
				-1
			} else {
				1
			}
		}
		return 1
	}
	if _ := b { return -1 }
	return 0
}

fn compare_categories(a &HighlightCategory, b &HighlightCategory) int {
	if a.kind != b.kind { return if int(a.kind) < int(b.kind) { -1 } else { 1 } }
	if a.key != b.key { return if a.key < b.key { -1 } else { 1 } }
	if a.capture_name != b.capture_name {
		return if a.capture_name < b.capture_name { -1 } else { 1 }
	}
	for comparison in [optional_compare(a.token_type, b.token_type),
		optional_compare(a.token_modifiers, b.token_modifiers),
		optional_compare(a.theme_key, b.theme_key)] {
		if comparison != 0 { return comparison }
	}
	return 0
}

fn compare_entries(a &HighlightEntry, b &HighlightEntry) int {
	if a.buffer_id != b.buffer_id { return if a.buffer_id < b.buffer_id { -1 } else { 1 } }
	start := compare_point(a.buffer_point_range.start, b.buffer_point_range.start)
	if start != 0 { return start }
	end := compare_point(a.buffer_point_range.end, b.buffer_point_range.end)
	if end != 0 { return end }
	return compare_categories(&a.category, &b.category)
}

pub fn build_highlight_entries(input HighlightRefreshInput) []HighlightEntry {
	mut entries := []HighlightEntry{}
	for group_ix in 0 .. input.text_highlights.len {
		highlight := input.text_highlights[group_ix].get()
		for range in highlight.ranges {
			formatted := format_anchor_range(range, &input.snapshot) or { continue }
			entries << HighlightEntry{ range: range, buffer_id: formatted.buffer_id, buffer_point_range: formatted.points, range_display: formatted.display, style: highlight.style, category: HighlightCategory{ kind: .text, key: highlight.key.clone() } }
		}
	}
	for highlight in input.semantic_highlights {
		formatted := format_anchor_range(highlight.range, &input.snapshot) or { continue }
		entries << HighlightEntry{ range: highlight.range, buffer_id: formatted.buffer_id, buffer_point_range: formatted.points, range_display: formatted.display, style: highlight.style, category: highlight.category.clone() }
	}
	for excerpt in input.snapshot.excerpts {
		for capture in excerpt.captures {
			if capture.range.end.offset < excerpt.start_offset || capture.range.start.offset > excerpt.end_offset {
				continue
			}
			id := capture.highlight_id or { continue }
			mut found := false
			mut style := HighlightStyle{}
			mut key := ?string(none)
			for entry in input.syntax_theme.get().entries {
				if entry.id == id {
					found = true
					style = entry.style
					key = entry.name.clone()
					break
				}
			}
			if !found || !input.snapshot.contains(capture.range) { continue }
			formatted := format_anchor_range(capture.range, &input.snapshot) or { continue }
			name := capture.capture_name or { 'unknown' }
			entries << HighlightEntry{ range: capture.range, buffer_id: formatted.buffer_id, buffer_point_range: formatted.points, range_display: formatted.display, style: style, category: HighlightCategory{ kind: .syntax, capture_name: name.clone(), theme_key: key } }
		}
	}
	entries.sort_with_compare(compare_entries)
	mut deduplicated := []HighlightEntry{}
	for entry in entries {
		if deduplicated.len > 0 {
			last := deduplicated[deduplicated.len - 1].clone()
			if compare_entries(&last, &entry) == 0 { continue }
		}
		deduplicated << entry.clone()
	}
	return deduplicated
}

pub fn render_style_preview(style HighlightStyle, selected bool) Node {
	color := style.color or { style.background_color or { Hsla{ a: -1 } } }
	has_color := color.a >= 0
	mut attrs := ['px-1', 'rounded-sm']
	if has_color {
		hex := format_hsla_as_hex(color)
		if selected {
			attrs << ['border-1', 'border:${hex}', 'text:${hex}']
		} else {
			attrs << 'background:${hex}'
		}
	} else {
		attrs << 'background:element_background'
	}
	mut parts := []string{}
	if has_color { parts << format_hsla_as_hex(color) }
	if _ := style.font_weight { parts << 'bold' }
	if _ := style.font_style { parts << 'italic' }
	if _ := style.strikethrough { parts << 'strike' }
	if _ := style.underline { parts << 'underline' }
	text := if parts.len == 0 { 'none'.to_owned() } else { parts.join(' ') }
	return Node{ kind: 'style-preview', text: text, attrs: attrs }
}
