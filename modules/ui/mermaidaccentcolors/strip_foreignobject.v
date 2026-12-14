// Zed crates/mermaid_render/src/postprocess/strip_foreignobject.rs.
module mermaidaccentcolors

// Strips <foreignObject> elements and de-duplicates redundant fallback label
// groups from the SVG.
//
// merman's raster-safe SVG pipeline converts <foreignObject> labels into
// native <text> fallback groups (data-merman-foreignobject="fallback") and
// removes the original <foreignObject> elements before Zed-specific
// post-processing runs. For most diagram types the fallback <text> group is
// the only remaining copy of a label, so it must be preserved.
//
// However, some diagram types (e.g. user journey) render a label as a real
// native <text> element and also wrap it in a <foreignObject> that
// becomes a fallback group. Rasterizing both produces the same label twice at
// slightly different sizes. To avoid that, we drop a fallback group only when
// its text content duplicates a native (non-fallback) <text> elsewhere in the
// diagram. Fallback groups whose label has no native twin are always kept.
//
// Before: <text class="task">Make tea</text>
// <g data-merman-foreignobject="fallback"><text>Make tea</text></g>
// After: <text class="task">Make tea</text>
const fallback_text_class = 'merman-foreignobject-fallback-text'

fn is_fallback_text(element &Element) bool {
	attr := element.attribute('class') or { return false }
	if !attr.present { return false }
	value := normalize_attribute(&attr.raw) or { return false }
	return fallback_text_class in unicode_fields(&value)
}
fn is_fallback_group(element &Element) bool {
	attr := element.attribute('data-merman-foreignobject') or { return false }
	return attr.present && attr.raw == 'fallback'
}
// Collects the trimmed text content of every native (non-fallback) <text>
// element. Fallback groups whose label matches one of these are duplicates.
fn collect_native_text_contents(events &[]Event) map[string]bool {
	mut contents := map[string]bool{}
	mut in_native_text := false
	mut current := ''
	for i in 0 .. events.len {
		e := &(*events)[i]
		if e.kind == .start && e.element.name == 'text' {
			in_native_text = !is_fallback_text(&e.element)
			current = ''
		} else if e.kind == .text && in_native_text {
			current += e.text
		} else if e.kind == .end && e.element.name == 'text' {
			if in_native_text {
				trimmed := current.trim_space()
				if trimmed != '' { contents[trimmed] = true }
			}
			in_native_text = false
		}
	}
	return contents
}
pub struct StripForeignObject {
mut:
	inner EventSource
	// Depth inside a <foreignObject> element being stripped.
	foreign_depth int
	// Trimmed contents of native <text> elements; fallback groups whose label
	// matches one of these are dropped as duplicates.
	native_text_contents map[string]bool
	// Buffered events of the fallback group currently being inspected, plus the
	// nesting depth within it and its accumulated text content.
	buffer []Event
	fallback_depth int
	buffered_text string
	// Events ready to emit (a flushed, non-duplicate fallback group).
	output []Event
}
fn (mut s StripForeignObject) buffer_fallback_event(event Event) {
	match event.kind {
		.start { s.fallback_depth++ }
		.end { if s.fallback_depth > 0 { s.fallback_depth-- } }
		.text { s.buffered_text += event.text }
		else {}
	}
	s.buffer << event
	if s.fallback_depth == 0 {
		if s.buffered_text.trim_space() !in s.native_text_contents {
			s.output = s.buffer.clone()
			s.output.reverse_in_place()
		}
		s.buffer.clear()
	}
}
pub fn (mut s StripForeignObject) next() ?EventItem {
	for {
		if s.output.len > 0 { return EventItem{event:s.output.pop()} }
		item := s.inner.next() or { return none }
		if item.error_text != none { return item }
		event := item.event
		// Strip foreignObject elements and their contents (defensive: merman
		// already removes them, but a stray one cannot be rasterized).
		if event.kind == .start && (event.element.name == 'foreignObject' || s.foreign_depth > 0) {
			s.foreign_depth++
			continue
		}
		if s.foreign_depth > 0 {
			if event.kind == .end { s.foreign_depth-- }
			continue
		}
		if event.kind == .empty && event.element.name == 'foreignObject' { continue }
		if s.fallback_depth > 0 { s.buffer_fallback_event(event); continue }
		// Start buffering a fallback group so we can decide whether it is a
		// duplicate of a native label once we have seen its text.
		if event.kind == .start && event.element.name == 'g' && is_fallback_group(&event.element) {
			s.fallback_depth = 1
			s.buffered_text = ''
			s.buffer << event
			continue
		}
		return EventItem{event:event}
	}
}
// The sibling XML parser provides a second event snapshot of the SVG.
pub fn strip_foreignobject(inner EventSource,svg &string,scan &[]Event) StripForeignObject {
	// if there's no foreignobjects,
	contents := if svg.contains('data-merman-foreignobject="fallback"') {collect_native_text_contents(scan)} else {map[string]bool{}}
	return StripForeignObject{inner:inner,native_text_contents:contents}
}
