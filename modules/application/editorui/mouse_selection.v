// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform

enum MouseSelectionMode {
	none
	character
	word
	line
}

struct MouseSelection implements Copy {
	mode        MouseSelectionMode
	origin      editorapp.SelectionRange
	from_gutter bool
mut:
	recorded bool
}

struct MouseHit implements Copy {
	range       editorapp.SelectionRange
	at_wrap_end bool
	line        DisplayLine
	glyph       int = -1
}

fn (mut editor Editor) begin_mouse_selection(event &editorplatform.Event) ! {
	active := editor.active_tab
	extend := event.modifiers & editorplatform.mod_shift != 0
	from_gutter := !extend && !editor.tabs[active].hide_line_numbers
		&& event.x >= editor.editor_left() && event.x < editor.text_view_left()
	mode := if from_gutter || (!extend && event.click_count >= 3) {
		MouseSelectionMode.line
	} else if !extend && event.click_count == 2 {
		MouseSelectionMode.word
	} else {
		MouseSelectionMode.character
	}
	modifiers := event.modifiers & (editorplatform.mod_shift | editorplatform.mod_control
		| editorplatform.mod_super | editorplatform.mod_alt)
	can_drag := mode == .character && modifiers in [u32(0), text_drag_copy_modifier()] && !editor.tabs[active].document.read_only
		&& editor.tabs[active].document.has_selection() && event.x >= editor.text_view_left()
	hit := editor.mouse_hit(event.x, event.y, mode, can_drag)!
	if can_drag {
		selected := editor.tabs[active].document.selection_range()
		if hit.glyph >= selected.start && hit.glyph < selected.end {
			editor.text_drag = TextDrag{
				active: true
				activation: editor.tabs[active].last_activation
				revision: editor.tabs[active].document.revision()
				source: selected
				origin: hit
				x: event.x
				y: event.y
			}
			return
		}
	}
	// The document snapshots and clears Select Next on the first selection change.
	editor.vertical_goal = none
	$if macos {
		// Zed's multi-cursor modifier is Alt: Alt+click adds a caret.
		if modifiers == editorplatform.mod_alt && mode == .character && event.x >= editor.text_view_left() {
			editor.add_caret_at_click(hit.range.start)
			return
		}
	}
	range := hit.range
	anchor := if mode == .character && extend { editor.tabs[active].document.anchor } else { range.start }
	recorded := editor.tabs[active].document.update_selection(anchor, range.end, true)
	editor.mouse_selection = MouseSelection{
		mode: mode
		origin: range
		from_gutter: from_gutter
		recorded: recorded
	}
	editor.tabs[active].preferred_x = -1
	editor.tabs[active].caret_at_wrap_end = hit.at_wrap_end
	editor.changed()
	// Selecting a wrapped line can put the caret below the visible rows.
	if from_gutter { editor.follow_cursor = false }
}

fn (mut editor Editor) update_mouse_selection(x f64, y f64) ! {
	editor.cancel_paste()
	active := editor.active_tab
	gesture := editor.mouse_selection
	bottom := editor.text_view_top() + editor.text_view_height() - 1
	hit := editor.mouse_hit(editor.document_drag_hit_x(x), fmin(y, bottom), gesture.mode, false)!
	target := hit.range
	mut anchor := gesture.origin.start
	mut cursor := imax(gesture.origin.end, target.end)
	if gesture.mode == .character {
		anchor = editor.tabs[active].document.anchor
		cursor = target.start
	} else if target.start < gesture.origin.start {
		anchor = gesture.origin.end
		cursor = target.start
	}
	changed := editor.tabs[active].document.update_selection(anchor, cursor, !gesture.recorded)
	editor.mouse_selection.recorded = gesture.recorded || changed
	editor.tabs[active].caret_at_wrap_end = hit.at_wrap_end
	editor.changed()
	scroll := editor.document_drag_scroll
	if gesture.from_gutter || scroll.vertical != 0 || scroll.horizontal != 0 { editor.follow_cursor = false }
}

fn (mut editor Editor) mouse_hit(x f64, y f64, mode MouseSelectionMode, locate_glyph bool) !MouseHit {
	active := editor.active_tab
	line := editor.display_line_at_y(y)!
	start := editor.tabs[active].document.line_start(line.row)
	if mode == .line {
		return MouseHit{ range: editorapp.SelectionRange{ start: start, end: editor.tabs[active].document.line_start(line.row + 1) } }
	}
	text := editor.display_text(line)
	defer { drop_owned(text) }
	local_x := fmax(0, x - editor.text_view_left() + editor.tabs[active].scroll_x)
	index := editor.window.hit_test(&text, editor.font_size, local_x)!
	mut glyph := -1
	if mode == .word || locate_glyph {
		glyph = editor.hit_glyph(&text, editor.font_size, local_x, index)!
		if mode == .word && glyph < text.len {
			logical := editor.tabs[active].document.line(line.row)
			defer { drop_owned(logical) }
			range := editor.word_range(&logical, line.start + glyph, false)!
			return MouseHit{ range: editorapp.SelectionRange{ start: start + range.start, end: start + range.end } }
		}
		if glyph == text.len {
			glyph = -1
			if locate_glyph && line.end == line.line_end && line.row + 1 < editor.tabs[active].document.line_count() {
				line_end_x := editor.window.caret_x(&text, editor.font_size, index)!
				if local_x >= line_end_x && local_x < line_end_x + editor.line_break_selection_width() { glyph = index }
			}
		}
	}
	offset := start + line.start + index
	return MouseHit{
		range: editorapp.SelectionRange{ start: offset, end: offset }
		at_wrap_end: index == text.len && line.end < line.line_end
		line: line
		glyph: if glyph >= 0 { start + line.start + glyph } else { -1 }
	}
}

// The trailing half of a grapheme can resolve to the next insertion point.
// Word selection needs the glyph under the pointer instead.
fn (mut editor Editor) hit_glyph(text &string, size f64, x f64, index int) !int {
	if index > 0 {
		previous := editor.window.cluster_boundary(text, index, -1)!
		left := editor.window.caret_x(text, size, previous)!
		right := editor.window.caret_x(text, size, index)!
		if x >= fmin(left, right) && x < fmax(left, right) { return previous }
	}
	return index
}
