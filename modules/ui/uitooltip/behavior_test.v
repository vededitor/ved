// SPDX-License-Identifier: GPL-3.0-or-later
module uitooltip

import modules.ui.buttonlike as ui
import modules.ui.uikeybinding as keys

fn test_text_factory_layout_and_meta() {
	mut cx := Context{ui_font: 'Inter', theme: ui.Theme{ui_font_size: 14}}
	factory := text('Save')
	first := factory.build(&cx.app).meta('Write changes').render(mut cx)
	second := factory.build(&cx.app).render(mut cx)
	assert first.font == 'Inter' && first.font_size == 14
	assert first.elevation == 2 && first.padding_top_rem == 0.625 && first.padding_left_rem == 0.5
	assert first.column.children.len == 2
	assert first.column.children[0].children[0].children[0].text == 'Save'
	assert first.column.children[0].children[0].style.max_width? == ui.rem(18)
	assert first.column.children[1].children[0].label_color == .muted
	assert first.column.children[1].children[0].label_size == .small
	assert first.column.children[1].children[0].text == 'Write changes'
	assert second.column.children.len == 1
	assert second.binding == none
	assert second.column.children[0].style.justify != .between
}

fn dynamic_title(mut cx Context) ui.Node {
	cx.app.refreshed_windows++
	mut title := ui.row()
	title.children << ui.label(cx.app.refreshed_windows.str())
	return title
}

fn test_callback_runs_on_every_render() {
	mut cx := Context{}
	factory := element(dynamic_title)
	tip := factory.build(&cx.app)
	assert cx.app.refreshed_windows == 0
	for i in 1 .. 4 {
		view := tip.render(mut cx)
		assert view.column.children[0].children[0].children[0].children[0].text == i.str()
	}
	assert cx.app.refreshed_windows == 3
}

fn test_focus_and_binding_visibility() {
	mut cx := Context{window: keys.BindingWindow{bindings: [
		keys.Binding{action: 'save', keystrokes: [keys.Keystroke{key: 's'}]},
		keys.Binding{action: 'save', focus: 7, keystrokes: [keys.Keystroke{key: 'x'}]},
	]}}
	action := 'save'
	global := for_action_title('Save', &action).build(&cx.app).render(mut cx)
	assert global.binding?.debug_selector == 'KEY_BINDING-s'
	focused := for_action_title_in('Save', &action, 7).build(&cx.app)
	view := focused.render(mut cx)
	assert view.binding?.debug_selector == 'KEY_BINDING-x'
	assert view.column.children[0].style.justify == .between
	assert view.column.children[0].children[1].kind == .keybinding
	cx.app.visible = false
	hidden := focused.render(mut cx)
	assert hidden.binding?.empty
}

fn test_optional_metadata_action_and_clearing() {
	mut cx := Context{}
	plain := with_meta('A', none, '', &cx.app).render(mut cx)
	assert plain.column.children.len == 2 && plain.binding == none
	tip := with_meta_in('A', 'save', 'details', 7, &cx.app)
	bound := tip.render(mut cx)
	assert bound.binding?.empty
	cleared := tip.key_binding(none).render(mut cx)
	assert cleared.binding == none && cleared.column.children.len == 2
}

fn test_link_preview_unicode_boundaries() {
	cx := Context{}
	line := '😺'.repeat(100)
	assert new_link_preview(&line).link == line
	full := line.repeat(5)
	expected := (line + '\n').repeat(4) + line
	assert new_link_preview(&full).link == expected
	long_url := full + '終'
	link := new_link_preview(&long_url)
	assert link.link == expected + '…'
	view := link.render_link(&cx)
	assert view.column.children[0].label_size == .xsmall
	assert view.column.children[0].label_color == .muted
	assert view.column.children[0].text == link.link
}

fn test_component_preview() {
	cx := Context{}
	group := preview(&cx)
	assert scope() == 'DataDisplay'
	assert description().contains('hovering')
	assert group.children[0].text == 'Text only'
	assert group.children[0].children[0].tooltip_text? == 'This is a tooltip!'
	assert group.children[0].children[0].children[0].text == 'Delete'
}
