module uichoicecard

import math
import sync.arc

#include "@VMODROOT/modules/ui/uichoicecard/ownership_checks/counters.h"
fn C.zed_choice_capture_reset()
fn C.zed_choice_capture_release(u64)
fn C.zed_choice_capture_count() int

fn theme() Theme {
	return Theme{border: Color{a: 0.5}, border_focused: Color{g: 1},
		editor_background: Color{r: 0.2, g: 0.2, b: 0.2}, element_background: Color{r: 0.4},
		editor_foreground: Color{r: 1, g: 1, b: 1}, accent: Color{b: 1}, error_color: Color{r: 1}}
}
fn metrics() Metrics { return Metrics{checkbox_container_size: 16, spacing_3: 12} }
fn close(a f32, b f32) bool { return math.abs(a - b) < 0.00001 }

fn test_card_roles_accessibility_and_styles() {
	view := radio('id'.to_owned(), 'Choice'.to_owned(), true).description('Details'.to_owned()).render(theme(), metrics())
	assert view.role == .radio_button && view.selected && view.label == 'Choice'
	assert view.description or { '' } == 'Details'
	assert view.tab_index == none && !view.cursor_pointer
	assert view.min_height_rems == 1.75
	assert view.styles == ['h_flex', 'w_full', 'items_start', 'gap_1p5', 'rounded_sm', 'border_1', 'px_2', 'py_1']
	assert view.text_container_styles == ['v_flex', 'min_w_0', 'flex_1', 'gap_0p5']
	assert view.description_styles == ['size_small', 'color_muted']
	assert view.indicator.slot_size == 16 && view.indicator.circle_size == 12
	assert close(view.border_color.a, 0.2)
	assert close(view.background.b, 0.264) && close(view.hover_background.b, 0.28)
	assert view.checkbox_id == none
}
fn test_checkbox_ids_colors_and_invalid_focus_border() {
	view := checkbox('parent:checkbox'.to_owned(), 'Check'.to_owned(), false).invalid(true).render(theme(), metrics())
	assert view.role == .check_box && view.checkbox_state == .unselected
	id := view.checkbox_id or { panic('missing compound id') }
	assert id.parent == 'parent:checkbox' && id.child == 'checkbox'
	assert view.border_color.r == 1 && view.border_color.a == 0.5
	assert view.focused_border_color.g == 1
	assert view.background.r == 0.2 && close(view.hover_background.r, 0.415)
	assert view.description == none
	selected := radio('error'.to_owned(), 'Error'.to_owned(), true).invalid(true).render(theme(), metrics())
	assert selected.indicator.border_color.r == 1
	assert selected.indicator.border_color.a == 1
}

struct RecordingCanvas {
mut:
	quads []Quad
	scale f32 = 1
	snaps int
}
fn (mut canvas RecordingCanvas) pixel_snap_bounds(bounds Rect) Rect {
	canvas.snaps++
	return bounds
}
fn (mut canvas RecordingCanvas) scale_factor() f32 { return canvas.scale }
fn (mut canvas RecordingCanvas) paint_quad(quad Quad) ! { canvas.quads << quad }
fn test_radio_rounding_keeps_circles_concentric() {
	for scale in [f32(1), 1.25, 1.5, 2] {
		mut canvas := RecordingCanvas{scale: scale}
		view := radio('paint'.to_owned(), 'Paint'.to_owned(), true).render(theme(), metrics())
		view.indicator.paint(Rect{x: 2, y: 3, width: 13, height: 11}, mut canvas) or { panic(err) }
		assert canvas.snaps == 1 && canvas.quads.len == 2
		outer := canvas.quads[0]
		dot := canvas.quads[1]
		assert outer.corner_radius == 5.5 && outer.border_width == 1
		assert dot.border_width == 0 && dot.border_color.a == 0
		assert close(outer.bounds.x + outer.bounds.width / 2, dot.bounds.x + dot.bounds.width / 2)
		assert close(outer.bounds.y + outer.bounds.height / 2, dot.bounds.y + dot.bounds.height / 2)
		assert close((dot.bounds.x - outer.bounds.x) * scale, f32(math.round(5.5 * scale / 2)))
	}
	mut canvas := RecordingCanvas{}
	unselected := radio('plain'.to_owned(), 'Plain'.to_owned(), false).render(theme(), metrics())
	unselected.indicator.paint(Rect{width: 12, height: 12}, mut canvas) or { panic(err) }
	assert canvas.quads.len == 1
}

fn released(id u64) { C.zed_choice_capture_release(id) }
fn clicked(capture &ClickCapture, event &ClickEvent, mut window Window, mut app App) ! {
	assert capture.text == 'retained capture'
	window.native_id += u64(event.count)
	app.native_id += capture.native_id
}
fn callback_scope() arc.Weak[ClickCapture] {
	handler := click_handler(ClickCapture{text: 'retained capture'.to_owned(), native_id: 77, release: released}, clicked)
	weak := handler.downgrade()
	view := checkbox('click'.to_owned(), 'Click'.to_owned(), true).on_click(handler).render(theme(), metrics())
	assert view.tab_index or { -1 } == 0 && view.cursor_pointer
	mut window := Window{}
	mut app := App{}
	assert view.dispatch(&ClickEvent{count: 2}, mut window, mut app) or { panic(err) }
	assert view.dispatch(&ClickEvent{count: 3}, mut window, mut app) or { panic(err) }
	assert window.native_id == 5 && app.native_id == 154
	assert view.selected
	assert C.zed_choice_capture_count() == 0
	return weak
}
fn test_callback_capture_moves_and_releases_after_view() {
	C.zed_choice_capture_reset()
	weak := callback_scope()
	assert weak.upgrade() == none
	assert C.zed_choice_capture_count() == 1
	view := checkbox('inert'.to_owned(), 'Inert'.to_owned(), false).render(theme(), metrics())
	mut window := Window{}
	mut app := App{}
	assert !(view.dispatch(&ClickEvent{}, mut window, mut app) or { panic(err) })
}
fn test_complete_preview_and_missing_native_boundaries() {
	result := preview(theme(), metrics())
	assert result.styles == ['v_flex', 'gap_6'] && result.groups.len == 3
	assert result.groups[0].title == 'Radio' && result.groups[0].examples.len == 5
	assert result.groups[1].title == 'Checkbox' && result.groups[1].examples.len == 5
	assert result.groups[2].examples.len == 2
	assert result.groups[2].examples[1].view.id == 'choice-checkbox-long-text'
	assert result.groups[2].examples[0].view.description or { '' } == 'The agent will be able to create, edit, and delete files without asking for confirmation each time. You can revoke this permission at any point from the agent settings.'
	assert scope() == 'Input' && description().contains('optional description')
	MissingRenderer{}.render(radio('native'.to_owned(), 'Native'.to_owned(), false).render(theme(), metrics())) or {
		assert err.msg() == 'GPUI choice-card renderer adapter is not connected'
		return
	}
	assert false
}
