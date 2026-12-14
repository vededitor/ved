// Zed crates/gpui/examples/view_example/example_text_area.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module exampletextarea

import ui

// TextArea — a multi-line text box. Same Editor workhorse, taller chrome,
// and Enter inserts a newline instead of being ignored. Constructible from a
// string or an editor, exactly like Input.

pub enum SourceKind { value editor }
pub struct Source {
pub:
	kind SourceKind
	entity_id u64
}
pub struct TextArea {
	source Source
	rows int
mut:
	color ?u32
}
pub fn new(value u64, rows int) TextArea { return TextArea{source: Source{kind: .value, entity_id: value}, rows: rows} }
pub fn editor(editor_id u64, rows int) TextArea { return TextArea{source: Source{kind: .editor, entity_id: editor_id}, rows: rows} }
pub fn (mut area TextArea) color(color u32) { area.color = color }
pub fn (area &TextArea) entity_id() u64 { return area.source.entity_id }
// V UI editor host owns entities, persistent view state, focus and caches.
pub interface EditorHost {
	is_focused(editor_id u64) bool
	cached_editor(editor_id u64, frame ui.Rect, line_height f64, text_size f64, color u32) ui.Element
mut:
	editor_over_value(value u64) u64
	register_standard_actions(editor_id u64)
	register_enter(editor_id u64)
	insert_newline(editor_id u64)
}
pub fn (area &TextArea) editor_id(mut host EditorHost) u64 {
	return if area.source.kind == .value { host.editor_over_value(area.source.entity_id) } else { area.source.entity_id }
}
pub fn on_enter(editor_id u64, mut host EditorHost) { host.insert_newline(editor_id) }
pub fn (area &TextArea) render(frame ui.Rect, mut host EditorHost) ui.Element {
	id := area.editor_id(mut host)
	focused := host.is_focused(id)
	text_color := area.color or { u32(0x191919) }
	row_height := 20.0
	box_height := row_height * f64(area.rows) + 16
	border := if focused { u32(0x195ee6) } else { u32(0xbfbfbf) }
	host.register_standard_actions(id)
	// Enter is the one binding that differs from a single-line input.
	host.register_enter(id)
	// The cache style is computed from the rows prop: change rows and
	// the editor's cached bounds change, busting its cache and re-laying
	// out the text. (Input just uses size_full() — nothing to vary.)
	child := host.cached_editor(id, ui.rect(8, 8, 384, row_height * f64(area.rows)), row_height, 14, text_color)
	// V UI host provides I-beam cursor, TextInput key context, clipping
	// and focus shadow; native rendering remains in the UI toolkit.
	return ui.view('text-area', ui.rect(frame.x, frame.y, 400, box_height), ui.BoxStyle{
		bg: 0xffffff
		border_color: border
		border_left: 1
		border_right: 1
		border_top: 1
		border_bottom: 1
		radius: 4
	}, [child])
}
