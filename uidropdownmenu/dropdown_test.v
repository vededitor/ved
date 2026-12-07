// vtest vflags: -ownership
module uidropdownmenu

import sync.arc

fn test_text_trigger_defaults_styles_and_accessibility() {
	for index, style in [DropdownStyle.solid, .outlined, .subtle, .ghost] {
		menu := new_menu([MenuItem{ label: 'First' }])
		popover := new_dropdown('choice', 'Visible value', menu).style(style).render()
		assert popover.trigger.style == [ButtonStyle.filled, .outlined, .subtle, .transparent][index]
		assert popover.trigger.aria_value == ?string('Visible value')
		assert popover.trigger.aria_role == 'ComboBox'
		assert popover.trigger.icon or { panic('missing icon') } == .chevron_up_down
		assert popover.attach == .bottom_left && popover.anchor == .top_left
		assert !popover.handle.is_deployed()
		popover.expand()
		assert popover.handle.is_deployed() && popover.menu().selected() == 0
		popover.collapse()
		assert !popover.handle.is_deployed()
	}
}

fn tooltip_content(mut cx TooltipContext) Element {
	cx.requests++
	return Element{ kind: 'Tooltip', text: 'Helpful' }
}

fn test_customization_handle_and_tooltip_for_both_trigger_kinds() {
	shared_menu := new_menu([MenuItem{ label: 'First' }, MenuItem{ separator: true },
		MenuItem{ label: 'Chosen', toggled: true }])
	handle := new_handle()
	handle.show()
	text_menu := shared_menu.clone()
	mut configured := new_dropdown('choice', 'Label', text_menu)
	configured = configured.style(.outlined)
	configured = configured.trigger_size(.small)
	configured = configured.trigger_icon(.settings)
	configured = configured.full_width(true)
	configured = configured.handle(handle.clone())
	configured = configured.attach(.bottom_right)
	configured = configured.offset(Point{3, 4})
	configured = configured.tab_index(-1)
	configured = configured.aria_label('Name')
	configured = configured.aria_description('Description')
	configured = configured.aria_value('Announced')
	configured = configured.trigger_tooltip(tooltip_content)
	text := configured.render()
	assert text.trigger.aria_expanded
	assert text.trigger.icon or { panic('missing icon') } == .settings
	assert text.full_width && text.trigger.full_width && text.trigger.size == .small
	assert text.attach == .bottom_right && text.anchor == .top_right
	assert text.offset or { panic('missing offset') } == Point{3, 4}
	assert text.trigger.tab_index or { panic('missing tab index') } == -1
	assert text.trigger.aria_label == ?string('Name')
	assert text.trigger.aria_description == ?string('Description')
	assert text.trigger.aria_value == ?string('Announced')
	text.collapse()
	assert !handle.is_deployed()
	text.expand()
	assert shared_menu.selected() == 2
	mut tooltip_cx := TooltipContext{}
	view := text.tooltip_view(mut tooltip_cx) or { panic('missing tooltip') }
	assert view.text == 'Helpful' && tooltip_cx.requests == 1
	element := new_with_element('custom', Element{ text: 'Custom' }, shared_menu.clone())
		.trigger_icon(.settings).trigger_tooltip(tooltip_content).render()
	assert element.trigger.text == none && element.trigger.aria_value == none
	assert element.trigger.icon or { panic('missing icon') } == .chevron_up_down
	assert element.trigger.element == ?Element(Element{text: 'Custom'})
	_ := element.tooltip_view(mut tooltip_cx)
	assert tooltip_cx.requests == 2
	factory_menu := element.menu()
	assert arc.ptr_eq(&shared_menu.state, &factory_menu.state)
}

fn test_disabled_click_empty_menu_and_anchor_flip() {
	menu := new_menu([])
	popover := new_dropdown('off', 'Disabled', menu).disabled(true).attach(.top_right).render()
	popover.click()
	assert !popover.handle.is_deployed()
	assert popover.anchor == .bottom_right
	assert Anchor.top_left.other_side_vertical() == .bottom_left
	popover.expand()
	assert popover.menu().selected() == -1
	mut cx := TooltipContext{}
	assert popover.tooltip_view(mut cx) == none
}

fn test_component_preview_menu_structure_and_shared_entities() {
	assert scope() == 'Input' && name() == 'DropdownMenu'
	assert description().contains('keybinding')
	samples := preview()
	assert samples.groups.len == 4
	assert samples.groups[0].examples.len == 2
	assert samples.groups[3].examples[0].dropdown.trigger.disabled
	submenu := samples.groups[1].examples[0].dropdown.menu()
	items := submenu.items()
	assert items.len == 8
	assert items[1].submenu.len == 4 && items[1].submenu[2].separator
	assert items[6].submenu[0].label == 'Contact…'
	assert items[7].icon or { panic('missing submenu icon') } == .zed_predict
	assert items[7].submenu[3].label == 'Over There'
	first := samples.groups[0].examples[0].dropdown.menu()
	second := samples.groups[2].examples[0].dropdown.menu()
	assert arc.ptr_eq(&first.state, &second.state)
}
