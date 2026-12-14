// Zed crates/picker/src/highlighted_match_with_paths.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module highlightedmatchpaths

import ui
import strings

pub enum Color { default_color muted accent }
pub struct HighlightedMatch implements IClone {
pub:
	text string
	highlight_positions []int
pub mut:
	color Color
}
pub struct HighlightedMatchWithPaths implements IClone {
pub:
	prefix ?string
	match_label HighlightedMatch
	paths []HighlightedMatch
pub mut:
	active bool
}
pub fn join(components []HighlightedMatch, separator &string) HighlightedMatch {
	// Track a running byte offset and insert separators between parts.
	mut first := true
	mut byte_offset := 0
	mut text := strings.new_builder(0)
	mut positions := []int{}
	for i in 0 .. components.len {
		component := &components[i]
		if !first {
			text.write_string(*separator)
			byte_offset += separator.len
		}
		first = false
		for position in component.highlight_positions { positions << position + byte_offset }
		text.write_string(component.text)
		byte_offset += component.text.len
	}
	return HighlightedMatch{text: text.str(), highlight_positions: positions}
}
pub fn (mut m HighlightedMatch) color(color Color) { m.color = color }
pub fn (mut m HighlightedMatchWithPaths) is_active(active bool) { m.active = active }

// The sibling highlighted label provides UTF-8 byte-position styling,
// truncation, measurement and font rendering using V UI.
pub interface HighlightHost {
	label(text &string, positions &[]int, color Color, size f64, truncate bool, frame ui.Rect) ui.Element
	measure(text &string, size f64) f64
}
pub fn (m &HighlightedMatch) render(frame ui.Rect, host &HighlightHost) ui.Element {
	return host.label(&m.text, &m.highlight_positions, m.color, 14, true, frame)
}
pub fn (m &HighlightedMatchWithPaths) render_paths_children(frame ui.Rect, host &HighlightHost) []ui.Element {
	mut children := []ui.Element{cap: m.paths.len}
	for i in 0 .. m.paths.len {
		p := &m.paths[i]
		children << host.label(&p.text, &p.highlight_positions, .muted, 12, false, ui.rect(0, f64(i) * 18, frame.width, 18))
	}
	return children
}
pub fn (m &HighlightedMatchWithPaths) render(frame ui.Rect, host &HighlightHost) ui.Element {
	mut children := []ui.Element{}
	mut prefix := ''
	if value := m.prefix { prefix = '(${value})' }
	prefix_width := if prefix == '' { 0.0 } else { host.measure(&prefix, 12) + 4 }
	active_width := if m.active { 20.0 } else { 0.0 }
	available := frame.width - prefix_width - active_width
	width := if available < 0 { 0.0 } else { available }
	label_width := host.measure(&m.match_label.text, 14)
	text_width := if label_width < width { label_width } else { width }
	children << m.match_label.render(ui.rect(0, 0, text_width, 22), host)
	mut x := text_width + 4
	if prefix != '' {
		children << ui.label('', prefix, ui.rect(x, 0, prefix_width, 22), ui.TextStyle{size: 12, color: 0x999999})
		x += prefix_width
	}
	if m.active {
		children << ui.label('', '✓', ui.rect(x, 0, 16, 22), ui.TextStyle{color: 0x77aaff})
	}
	if m.paths.len > 0 {
		children << ui.view('', ui.rect(0, 22, frame.width, f64(m.paths.len) * 18), ui.BoxStyle{transparent: true}, m.render_paths_children(frame, host))
	}
	return ui.view('', frame, ui.BoxStyle{transparent: true}, children)
}
