module uibutton

import modules.ui.buttonlike
import sync.arc

fn test_accessibility_defaults_and_overrides() {
	context := RenderContext{}
	rendered := new_button('theme', 'One Dark').aria_role(.combobox).render(&context)
	assert rendered.base.accessibility.label or { '' } == 'One Dark'
	assert rendered.base.accessibility.value or { '' } == 'One Dark'
	assert rendered.base.accessibility.role == .combobox
	overridden := new_button('id', 'Visible').aria_label('Spoken').aria_value('Value').aria_description('Help').aria_role(.combobox).render(&context)
	assert overridden.base.accessibility.label or { '' } == 'Spoken'
	assert overridden.base.accessibility.value or { '' } == 'Value'
	assert overridden.base.accessibility.description or { '' } == 'Help'
}

fn test_selected_disabled_and_loading() {
	context := RenderContext{}
	selected := new_button('id', 'Off').selected_label('On').selected_label_color(.accent).toggle_state(true).render(&context)
	assert selected.label == 'On'
	assert selected.label_color == .accent
	disabled := new_button('disabled', 'Disabled').toggle_state(true).disabled(true).start_icon(Icon{ name: 'Check', color: .success }).end_icon(Icon{ name: 'Down', color: .accent }).render(&context)
	assert disabled.label_color == .disabled
	assert (disabled.start_icon or { panic('start') }).color == .disabled
	assert (disabled.end_icon or { panic('end') }).color == .disabled
	loading := new_button('loading', 'Wait').start_icon(Icon{ name: 'Check' }).loading(true).disabled(true).render(&context)
	assert loading.spinner
	assert loading.spinner_period_seconds == 2
	assert (loading.start_icon or { panic('spinner') }).name == 'LoadCircle'
}

fn test_keybinding_wrapping_order_and_hidden_setting() {
	context := RenderContext{}
	wrapped := new_button('id', 'Save').key_binding(KeyBinding{ shortcut: 'Ctrl-S', label: 'Ctrl S' }).wrap_key_binding(true).key_binding_position(.start).truncate(true).render(&context)
	assert wrapped.wrapped_key_binding
	assert wrapped.key_binding_visible
	assert wrapped.key_binding != none
	assert wrapped.wrapper_order == ['key_binding', 'content']
	assert wrapped.base.accessibility.keyshortcuts or { '' } == 'Ctrl-S'
	assert (wrapped.base.style.height or { panic('height') }).unit == .auto
	assert wrapped.row_min_height_rems > 0
	hidden := RenderContext{ show_keybindings: false }
	normal := new_button('id', 'Save').key_binding(KeyBinding{ shortcut: 'Ctrl-S' }).wrap_key_binding(true).render(&hidden)
	assert !normal.wrapped_key_binding
	assert !normal.key_binding_visible
	assert normal.key_binding != none
	assert normal.base.accessibility.keyshortcuts or { '' } == 'Ctrl-S'
}

fn consume_rendered(rendered RenderedButton) {
	assert rendered.label == 'Focus'
}

fn test_focus_owner_is_retained_until_render_is_dropped() {
	context := RenderContext{}
	owner := arc.new(buttonlike.NativeLease{ id: 77, release: fn (_ u64) {} })
	result := new_button('focus', 'Focus').track_focus(&owner).render(&context)
	assert owner.strong_count() == 2
	consume_rendered(result)
	assert owner.strong_count() == 1
}

fn test_style_dimensions_and_preview() {
	context := RenderContext{}
	result := new_button('id', 'Button').width(buttonlike.px(100)).size(.large).label_size(.small).alpha(0.3).render(&context)
	assert (result.base.style.width or { panic('width') }).value == 100
	assert result.label_size == .small
	assert result.label_alpha or { f32(0) } == 0.3
	groups := preview()
	assert groups.len == 4
	assert groups[0].buttons.len == 5
	assert groups[1].buttons.len == 4
	assert groups[2].buttons.len == 3
	assert groups[3].buttons.len == 4
	assert scope() == 'Input'
	assert sort_name() == 'ButtonA'
}
