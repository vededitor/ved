// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

const tab_drag_threshold = 6.0

struct TabDrag implements Copy {
mut:
	source   int = -1
	start_x  f64
	first    int
	moved    bool
	boundary int = -1
}

fn (mut editor Editor) cancel_tab_drag() {
	if editor.tab_drag.source < 0 { return }
	editor.tab_drag = TabDrag{}
	editor.needs_redraw = true
}

fn (mut editor Editor) update_tab_drag(x f64, y f64) {
	if editor.tab_drag.source < 0 { return }
	start := editor.tab_drag.start_x
	if !editor.tab_drag.moved && x > start - tab_drag_threshold && x < start + tab_drag_threshold { return }
	editor.tab_drag.moved = true
	boundary := editor.tab_drop_boundary(x, y) or { -1 }
	if boundary != editor.tab_drag.boundary {
		editor.tab_drag.boundary = boundary
		editor.needs_redraw = true
	}
}

fn (editor &Editor) tab_drop_boundary(x f64, y f64) ?int {
	if y < 0 || y >= tab_bar_height { return none }
	layout := editor.tab_layout()
	if x < 0 || x >= layout.arrows_x { return none }
	// The halves of a tab offer insertion on its near or far side.
	boundary := layout.first + imin(layout.count, int(x / f64(layout.width) + 0.5))
	if boundary == editor.tab_drag.source || boundary == editor.tab_drag.source + 1 { return none }
	return boundary
}

fn (mut editor Editor) finish_tab_drag(x f64, y f64) {
	if editor.tab_drag.source < 0 { return }
	if !editor.tab_drag.moved {
		editor.cancel_tab_drag()
		return
	}
	editor.update_tab_drag(x, y)
	source := editor.tab_drag.source
	boundary := editor.tab_drag.boundary
	editor.cancel_tab_drag()
	if boundary < 0 { return }
	target := if boundary > source { boundary - 1 } else { boundary }
	editor.reorder_tab(source, target)
}
