module uilistitem

import modules.ui.buttonlike
import sync.arc

fn test_indent_focus_and_selection_placement() {
	theme := Theme{ Theme: buttonlike.Theme{ border_focused: buttonlike.hsla(0.1, 0.2, 0.3, 1) }, ghost_element_selected: buttonlike.hsla(0.2, 0.3, 0.4, 1) }
	normal := new_item('normal').indent_level(2).focused(true).dock(.left).toggle_state(true).render(&theme)
	assert normal.outer.margin_left == 0
	assert normal.inner.margin_left == 24
	assert normal.outer.left_border_width == 2
	assert normal.outer.background != none
	assert normal.inner.background == none
	inset := new_item('inset').indent_level(2).inset(true).focused(true).toggle_state(true).render(&theme)
	assert inset.outer.margin_left == 24
	assert inset.inner.margin_left == 0
	assert inset.outer.background == none
	assert inset.inner.background != none
	assert inset.inner.rounded
}

fn test_accessible_checked_overrides_disclosure_and_focus_requires_role() {
	theme := Theme{}
	item := new_item('item').aria_role('MenuItemCheckBox').aria_label('Enabled').aria_keyshortcuts('Ctrl-E').aria_checked(false).aria_active_descendant().toggle(true).toggle_state(true).render(&theme)
	assert item.accessibility.checked or { true } == false
	assert item.accessibility.selected or { false }
	assert item.accessibility.active_descendant
	assert item.disclosure or { false }
	assert item.disclosure_hover_only
	without_role := new_item('no-role').aria_active_descendant().toggle(true).render(&theme)
	assert !without_role.accessibility.active_descendant
	assert without_role.accessibility.checked == none
}

fn test_slots_spacing_outlines_and_overflow() {
	theme := Theme{}
	item := new_item('slots').start_slot(buttonlike.Node{ kind: .icon, text: 'File' }).child(buttonlike.Node{ kind: .label, text: 'Row' }).end_slot(buttonlike.Node{ text: 'End' }).end_slot_on_hover(buttonlike.Node{ text: 'Hover' }).spacing(.extra_dense).outlined().overflow_x().render(&theme)
	assert item.content.len == 2
	assert item.content[0].text == 'File'
	assert item.content[1].text == 'Row'
	assert item.end_visibility == .swap_on_hover
	assert (item.hover_slot or { panic('hover') }).text == 'Hover'
	assert item.justify_between
	assert item.inner.padding_y_pixels == -1
	assert item.inner.overflow_hidden
	assert !item.content_overflow_hidden
}

struct Recorder {
mut:
	clicks    []u64
	hovers    []u64
	secondary []u64
}

fn (mut recorder Recorder) click(id u64, _ &buttonlike.ClickEvent) { recorder.clicks << id }

fn (mut recorder Recorder) hover(id u64, _ bool) { recorder.hovers << id }

fn (mut recorder Recorder) secondary(id u64, _ &buttonlike.MouseDownEvent) {
	recorder.secondary << id
}

fn (mut recorder Recorder) tooltip(id u64) buttonlike.NativeView {
	return buttonlike.NativeView{ owner: arc.new(buttonlike.NativeLease{ id: id, release: fn (_ u64) {} }) }
}

fn callback(id u64) buttonlike.Callback {
	return buttonlike.native_callback(id, fn (_ u64) {})
}

fn test_disabled_filters_click_but_preserves_source_hover_secondary_toggle() {
	theme := Theme{}
	item := new_item('disabled').disabled(true).on_click(callback(1)).on_hover(callback(2)).on_secondary_mouse_down(callback(3)).on_toggle(callback(4)).toggle(true).render(&theme)
	assert !item.pointer_cursor
	mut runtime := Recorder{}
	item.click(&buttonlike.ClickEvent{}, mut runtime)
	item.hover(true, mut runtime)
	item.secondary_mouse_down(&buttonlike.MouseDownEvent{ button: .right }, mut runtime)
	item.toggle_click(&buttonlike.ClickEvent{}, mut runtime)
	assert runtime.clicks == [u64(4)]
	assert runtime.hovers == [u64(2)]
	assert runtime.secondary == [u64(3)]
}

fn test_previews_and_empty_swap_slot() {
	groups := preview()
	assert groups.len == 4
	assert groups[0].items.len == 3
	assert groups[1].items.len == 3
	assert groups[2].items.len == 2
	assert groups[3].items.len == 2
	theme := Theme{}
	item := new_item('hover-only').end_slot_on_hover(buttonlike.Node{ text: 'Hover' }).render(&theme)
	assert item.end_slot == none
	assert item.hover_slot != none
	assert !item.justify_between
	assert scope() == 'DataDisplay'
}
