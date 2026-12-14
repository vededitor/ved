// Zed crates/gpui/examples/view_example/example_input.rs, rank 1381.
// Input — a single-line text input. The shaping layer over Editor.
//
// Construct it two ways, depending on how much state you want to own:
// * new(value): you hold just the string; the input allocates the Editor
//   internally through use_state. Value readable, cursor hidden.
// * editor(editor): you hold the editor; cursor/selection are yours to read
//   and drive too.
//
// Either way the chrome is identical. Because the string (or editor) is the
// input's identity, the internal use_state(Editor) is collision-safe across
// any number of inputs.
module viewinputexample

import ui

pub enum SourceKind {
	value
	editor
}

pub struct Source {
pub:
	kind SourceKind
	id u64
}

pub struct Input {
pub:
	source Source
mut:
	width_value ?f64
	color_value ?u32
}

// Backed by a bare string; the editor is allocated internally.
pub fn new(value u64) Input {
	return Input{source: Source{kind: .value, id: value}}
}

// Backed by an editor you own (so you can read/drive its cursor).
pub fn editor(editor_id u64) Input {
	return Input{source: Source{kind: .editor, id: editor_id}}
}

pub fn (input Input) width(width f64) Input {
	mut result := input
	result.width_value = width
	return result
}

pub fn (input Input) color(color u32) Input {
	mut result := input
	result.color_value = color
	return result
}

pub fn (input &Input) entity_id() u64 {
	return input.source.id
}

// The view host owns string/editor entities, persistent state, key contexts,
// focus handles, actions and cached V UI rendering. Stable IDs are borrowed
// by the input and the host must not invalidate them during render.
pub interface InputHost {
	focused(editor_id u64) bool
mut:
	use_editor_over(value_id u64) u64
	track_focus(editor_id u64)
	register_standard_actions(editor_id u64)
	set_input_chrome(editor_id u64, key_context &string, ibeam bool, focused bool)
	cached_editor(editor_id u64, frame ui.Rect, color u32, line_height f64, text_size f64) ui.Element
}

pub fn (input Input) render(frame ui.Rect, mut host InputHost) ui.Element {
	// Get the editor: use the one we were handed, or allocate it under our
	// own (string-derived) identity so it persists and never collides.
	editor_id := if input.source.kind == .value { host.use_editor_over(input.source.id) } else { input.source.id }
	is_focused := host.focused(editor_id)
	text_color := input.color_value or { u32(0x191919) }
	box_width := input.width_value or { f64(300) }
	border := if is_focused { u32(0x195de6) } else { u32(0xbfbfbf) }
	key_context := 'TextInput'
	host.track_focus(editor_id)
	host.register_standard_actions(editor_id)
	// The host supplies clipping, I-beam and the focused blue 4px shadow.
	host.set_input_chrome(editor_id, &key_context, true, is_focused)
	child := host.cached_editor(editor_id, ui.rect(8, 0, box_width - 16, 36), text_color, 20, 14)
	return ui.view('input-${input.source.id}', ui.rect(frame.x, frame.y, box_width, 36),
		ui.BoxStyle{bg: 0xffffff, border_color: border, border_left: 1, border_right: 1, border_top: 1, border_bottom: 1, radius: 4}, [child])
}
