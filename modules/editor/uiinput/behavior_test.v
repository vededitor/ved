// SPDX-License-Identifier: GPL-3.0-or-later
module uiinput

import modules.ui.buttonlike as ui
import sync.arc

fn release(_ u64) {}

struct TestHost {
mut:
	next u64
	placeholder string
	value string
	masked bool
	focused u64
	notifications []u64
	actions []ToggleMasked
}

fn (mut h TestHost) single_line_editor() arc.Arc[ui.NativeLease] {
	h.next++
	return arc.new(ui.NativeLease{id: h.next, release: release})
}

fn (mut h TestHost) set_placeholder(_ u64, placeholder &string) {
	h.placeholder = placeholder.clone()
}

fn (mut h TestHost) editor_text(_ u64) string { return h.value.clone() }
fn (mut h TestHost) clear_editor(_ u64) { h.value = '' }
fn (mut h TestHost) set_editor_text(_ u64, text &string) { h.value = text.clone() }
fn (mut h TestHost) mask_editor(_ u64, masked bool) { h.masked = masked }
fn (mut h TestHost) editor_focus(id u64) arc.Arc[ui.NativeLease] {
	return arc.new(ui.NativeLease{id: id + 10, release: release})
}
fn (mut h TestHost) contains_focused(focus u64) bool { return focus == h.focused }
fn (mut h TestHost) render_editor(id u64) ui.Node {
	return ui.Node{kind: .native, native_handles: [ui.NativeLease{id: id, release: release}]}
}
fn (mut h TestHost) bind_click(handler ToggleMasked) ui.Callback {
	h.actions << handler
	return ui.native_callback(u64(h.actions.len), release)
}
fn (mut h TestHost) notify(id u64) { h.notifications << id }

fn theme() ui.Theme {
	return ui.Theme{
		text: ui.hsla(0, 0, 0.9, 1)
		editor_background: ui.hsla(0, 0, 0.1, 1)
		border_variant: ui.hsla(0, 0, 0.3, 1)
		border_focused: ui.hsla(0.5, 1, 0.5, 1)
		error_border: ui.hsla(0, 1, 0.5, 1)
	}
}

fn test_editor_delegation_and_unicode_blank_text() {
	mut h := TestHost{}
	field := new('Find'.to_owned(), mut h)
	assert h.placeholder == 'Find'
	assert field.editor().get().id == 1
	focus := field.focus_handle(mut h)
	assert focus.get().id == 11
	field.set_text(' \t\u00a0\u3000', mut h)
	blank := field.is_empty(mut h)
	assert blank
	field.set_text(' λ '.to_owned(), mut h)
	value := field.text(mut h)
	assert value == ' λ '
	nonempty := !field.is_empty(mut h)
	assert nonempty
	field.clear(mut h)
	assert h.value == ''
	field.set_masked(true, mut h)
	t := theme()
	tree := field.render(&t, mut h)
	assert h.masked && h.actions.len == 0
	assert tree.children.len == 1 && tree.children[0].children.len == 1
	assert tree.children[0].children[0].kind == .native
}

fn test_layout_theme_and_navigation() {
	mut h := TestHost{}
	t := theme()
	field := new('Search', mut h).label('Files'.to_owned()).start_icon('Search'.to_owned()).tab_index(-2).tab_stop(false)
	tree := field.render(&t, mut h)
	assert tree.ids[0].key() == ui.element_id('Search').key()
	assert tree.style.direction == .column
	assert tree.children[0].text == 'Files' && tree.children[0].label_size == .small
	row := &tree.children[1]
	assert row.focus_handles[0].get().id == 11
	assert (row.accessibility.tab_index or { panic('missing tab_index') }) == -2 && !row.accessibility.tab_stop
	assert (row.style.min_width or { panic('missing min_width') }) == ui.px(192) && (row.style.min_height or { panic('missing min_height') }) == ui.rem(2)
	assert (row.style.padding_y or { panic('missing padding_y') }) == ui.rem(0.375) && (row.style.padding_x or { panic('missing padding_x') }) == ui.rem(0.5)
	assert row.style.rounding == .medium && row.style.flex_grow == 1
	assert (row.style.background or { panic('missing background') }) == t.editor_background && (row.style.text_color or { panic('missing text_color') }) == t.text
	assert (row.style.border_color or { panic('missing border_color') }) == t.border_variant
	assert row.children[0].text == 'Search' && row.children[0].label_color == .muted
	assert row.children[1].native_handles[0].id == 1
}

fn test_validation_overrides_focus_and_can_be_cleared() {
	mut h := TestHost{focused: 11}
	t := theme()
	mut field := new('Name', mut h).tab_stop(false)
	field.set_error('Invalid'.to_owned(), mut h)
	invalid := field.render(&t, mut h)
	assert (invalid.children[0].style.border_color or { panic('missing border_color') }) == t.error_border
	assert invalid.children[0].accessibility.tab_index == none
	assert !invalid.children[0].accessibility.tab_stop
	assert invalid.children[1].text == 'Invalid'
	assert invalid.children[1].label_color == .error && invalid.children[1].label_size == .small
	field.set_error(none, mut h)
	valid := field.render(&t, mut h)
	assert valid.children.len == 1 && (valid.children[0].style.border_color or { panic('missing border_color') }) == t.border_focused
	assert h.notifications == [u64(1), 1]
}

struct Runtime {
mut:
	clicked u64
}

fn (mut r Runtime) invoke_click(id u64, _ &ui.ClickEvent) { r.clicked = id }
fn (mut r Runtime) invoke_toggle(_ u64, _ ui.ToggleState, _ &ui.ClickEvent, _ bool) {}
fn (mut r Runtime) invoke_accessibility(_ u64, _ &[]ui.ActionData) {}
fn (mut r Runtime) invoke_tooltip(id u64) ui.NativeView {
	return ui.NativeView{owner: arc.new(ui.NativeLease{id: id, release: release})}
}
fn (mut r Runtime) prevent_default() {}
fn (mut r Runtime) stop_propagation() {}

fn test_mask_button_dispatch_and_editor_identity() {
	mut h := TestHost{}
	t := theme()
	mut field := new('Secret', mut h).masked(true)
	mut other := new('Other', mut h).masked(false)
	mut tree := field.render(&t, mut h)
	assert h.masked && tree.children[0].children[1].text == 'Eye'
	assert (tree.children[0].children[1].tooltip_text or { panic('missing tooltip_text') }) == 'Show'
	mut runtime := Runtime{}
	event := ui.InputEvent{kind: .click}
	handled := tree.children[0].children[1].dispatch(&event, mut runtime)
	assert handled && runtime.clicked == 1
	action := h.actions[int(runtime.clicked) - 1]
	action.invoke(mut other, mut h)
	assert h.notifications.len == 0 && h.masked
	action.invoke(mut field, mut h)
	assert !h.masked && h.notifications == [u64(1)]
	shown := field.render(&t, mut h)
	assert shown.children[0].children[1].text == 'EyeOff'
	assert (shown.children[0].children[1].tooltip_text or { panic('missing tooltip_text') }) == 'Hide'
	action.invoke(mut field, mut h)
	assert h.masked && h.notifications.len == 2
}

fn test_preview_label_sizes_and_default_tab_stop() {
	mut h := TestHost{}
	t := theme()
	tree := preview(&t, mut h)
	assert scope() == 'Input' && description().contains('single-line')
	assert h.next == 2
	examples := &tree.children[0]
	assert examples.kind == .example_group && examples.children.len == 2
	assert examples.children[0].children[0].children[0].label_size == .small
	assert examples.children[1].children[0].children[0].label_size == .default_
	assert examples.children[0].children[0].children[1].accessibility.tab_stop
}
