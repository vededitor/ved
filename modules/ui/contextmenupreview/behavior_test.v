module contextmenupreview

#include "@VMODROOT/modules/ui/contextmenupreview/fixture.h"

fn C.cmp_focus_reset()
fn C.cmp_focus_next() int
fn C.cmp_focus_release()
fn C.cmp_focus_releases() int

fn release_focus(id u64) {
	assert id == 42
}

fn create_focus() !FocusHandle { return new_focus(42, release_focus) }

fn notify(id u64) ! {
	assert id == 42
}

fn preview_host() Host { return Host{ create_focus: create_focus, notify: notify } }

fn test_all_titles_defaults_and_standard_entries() {
	assert all_examples.len == 8
	assert Example.parent_refresh.title() == 'Refreshing the parent'
	assert Example.placement.title() == 'Placement and right-click menus'
	values := default_values()
	assert !values.archived && values.confirmations == 0 && !values.trigger_moved
	assert values.trigger_state == .enabled
	assert values.filters == ['Assigned to me', 'In progress', 'Updated today']
	host := preview_host()
	preview := new_preview(.standard, &host)!
	menu := open_menu(&preview, .dense, none)
	assert !menu.persistent && menu.items.len == 8 && menu.focus_owners[0].id() == 42
	assert menu.items[1].kind == .action && menu.items[2].disabled
	assert menu.items[3].kind == .label && menu.items[4].kind == .separator
	child := menu.items[5].open_submenu()!
	assert child.items[0].text == 'Run child command'
	if _ := menu.items[6].open_submenu() {
		assert false
	}
	if _ := menu.items[2].confirm(&host) {
		assert false
	}
	menu.items[7].confirm(&host)!
	assert preview.values().confirmations == 1
	preview.dispatch_preview_action(&host)!
	assert preview.values().confirmations == 2
}

fn test_persistent_filters_refresh_current_state() {
	host := preview_host()
	preview := new_preview(.persistent, &host)!
	menu := open_menu(&preview, .extra_dense, f32(240))
	assert menu.persistent && menu.keep_open_on_confirm && menu.width? == 240
	assert !menu.items[1].toggle?.checked && menu.items[2].disabled
	menu.items[1].confirm(&host)!
	rebuilt := menu.builder.build()
	assert rebuilt.persistent && rebuilt.spacing == .extra_dense && rebuilt.width? == 240
	assert rebuilt.items[0].text == 'Confirmed 1 times'
	assert rebuilt.items[1].toggle?.checked && !rebuilt.items[2].disabled
	assert rebuilt.items[4].custom_content[0].children[1].text == '1'
	rebuilt.items[4].confirm(&host)!
	assert preview.values().confirmations == 2
}

fn test_persistent_submenu_and_filter_removal() {
	host := preview_host()
	preview := new_preview(.submenu, &host)!
	menu := open_menu(&preview, .dense, none)
	assert menu.items[0].icon == 'Filter'
	filters := menu.items[0].open_submenu()!
	assert filters.keep_open_on_confirm
	filters.items[1].confirm(&host)!
	assert preview.values().archived
	removal := new_preview(.removal, &host)!
	parent := open_menu(&removal, .dense, none)
	child := parent.items[0].open_submenu()!
	assert child.items[0].text == '3 remaining'
	assert child.items[2].toggle?.position == .end
	child.items[2].confirm(&host)!
	again := parent.items[0].open_submenu()!
	assert again.items[0].text == '2 remaining'
	assert again.items[2].text == 'In progress'
	assert removal.values().confirmations == 1
}

fn test_parent_refresh_stable_id_move_disable_remove() {
	host := preview_host()
	preview := new_preview(.parent_refresh, &host)!
	menu := open_menu(&preview, .dense, none)
	assert menu.persistent && !menu.keep_open_on_confirm
	assert menu.items[1].id == 'filters'
	child := menu.items[1].open_submenu()!
	assert child.rebuild_parent_on_confirm && child.keep_open_on_confirm
	child.items[6].confirm(&host)!
	moved := menu.builder.build()
	assert moved.items[1].text == 'Inserted neighbor'
	assert moved.items[2].id == 'filters'
	assert moved.items[2].text == 'Filters (1 changes)'
	child.items[7].confirm(&host)!
	disabled := menu.builder.build()
	assert disabled.items[2].disabled
	assert disabled.items[2].custom_trigger[0].children[0].style.color == .disabled
	if _ := disabled.items[2].open_submenu() {
		assert false
	}
	child.items[8].confirm(&host)!
	removed := menu.builder.build()
	assert removed.items.len == 3
	assert removed.items[2].text == 'After filters'
	assert preview.values().confirmations == 3
}

fn test_nested_menus_content_variants_and_end_slots() {
	host := preview_host()
	preview := new_preview(.nested, &host)!
	menu := open_menu(&preview, .dense, none)
	level_one := menu.items[0].open_submenu()!
	assert level_one.items[0].text == 'Status'
	level_two := level_one.items[0].open_submenu()!
	level_two.items[1].confirm(&host)!
	assert preview.values().archived
	content := new_preview(.content, &host)!
	items := open_menu(&content, .sparse, f32(360))
	assert items.items.len == 12 && items.end_slot_action
	assert items.items[1].icon == 'Filter' && items.items[1].icon_color == .accent
	assert items.items[2].icon_position == .end
	assert items.items[3].toggle?.checked
	assert items.items[5].documentation[0].side == .right
	assert items.items[6].disabled && items.items[6].documentation[0].side == .left
	assert items.items[7].kind == .custom_row && items.items[7].handlers.len == 0
	assert items.items[8].custom_content[0].children[0].style.color == .success
	assert !items.items[10].end_slot_on_hover && items.items[11].end_slot_on_hover
	items.items[10].end_slot_handlers[0].run(&host)!
	assert content.values().confirmations == 1
}

fn test_placement_triggers_sizes_anchors_and_right_click() {
	host := preview_host()
	preview := new_preview(.placement, &host)!
	view := preview.render()
	assert view.id == 'context-menu-example' && view.focus_owners[0].id() == 42
	controls := &view.children[0]
	left_element := &controls.children[0].children[0]
	assert left_element.debug_selector == 'Left edge'
	assert left_element.children[0].kind == .popover && left_element.children[0].id == 'Left edge'
	assert left_element.children[0].children[0].kind == .button
	assert left_element.children[0].children[0].id == 'Left edge'
	assert left_element.children[0].children[0].style.outlined
	left := &controls.children[0].children[0].triggers[0]
	right := &controls.children[0].children[1].triggers[0]
	assert left.anchor == .top_left && left.attach == .bottom_left
	assert right.anchor == .top_right && right.attach == .bottom_right
	assert controls.children[1].style.height_pixels == 160
	assert controls.children[1].triggers[0].right_click
	menu := right.open()
	assert menu.items[0].text == 'Window edges'
	child := menu.items[2].open_submenu()!
	assert child.items.len == 2
	content := new_preview(.content, &host)!
	content_view := content.render()
	assert content_view.children[0].children[0].triggers[0].width? == 240
	assert content_view.children[0].children[1].triggers[0].width == none
	assert content_view.children[0].children[2].triggers[0].spacing == .sparse
}

fn test_keyed_preview_cache_keeps_state_between_renders() {
	host := preview_host()
	mut cache := PreviewCache{}
	first := cache.preview(&host)!
	assert first.children.len == 8 && scope() == 'Input' && description() == ''
	preview := cache.example(0)!
	preview.dispatch_preview_action(&host)!
	second := cache.preview(&host)!
	assert second.children.len == 8
	assert cache.example(0)!.values().confirmations == 1
	if _ := cache.example(8) {
		assert false
	}
}

fn consume_preview(value MenuPreview) {
	assert value.example() == .persistent
}

fn consume_handler(value Handler, host &Host) ! { value.run(host)! }

fn consume_menu(value Menu) {
	assert value.items.len > 0
}

fn test_callback_keeps_entity_alive_and_releases_it() {
	host := preview_host()
	preview := new_preview(.persistent, &host)!
	weak := preview.downgrade()
	callback := handler(&preview, .toggle_archived, '')
	assert preview.strong_count() == 2
	consume_menu(open_menu(&preview, .dense, none))
	assert preview.strong_count() == 2
	consume_preview(preview)
	assert callback.preview.strong_count() == 1
	assert !weak.expired()
	consume_handler(callback, &host)!
	assert weak.expired()
}

fn release_partial_focus(id u64) {
	assert id == 42
	C.cmp_focus_release()
}

fn create_partial_focus() !FocusHandle {
	if C.cmp_focus_next() > 2 { return error('third focus allocation failed') }
	return new_focus(42, release_partial_focus)
}

fn test_partial_preview_initialization_releases_native_focus_owners() {
	C.cmp_focus_reset()
	host := Host{ create_focus: create_partial_focus, notify: notify }
	mut cache := PreviewCache{}
	if _ := cache.preview(&host) {
		assert false
	} else {
		assert err.msg() == 'third focus allocation failed'
	}
	assert C.cmp_focus_releases() == 2
	if _ := cache.example(0) {
		assert false
	}
}
