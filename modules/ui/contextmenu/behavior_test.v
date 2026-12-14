// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenu

struct Record {
	kind   EffectKind
	target u64
	action string
}

struct Fixture {
mut:
	next      u64 = 1
	live      map[u64]HandleKind
	released  int
	records   []Record
	handled   int
	secondary int
	end_slot  int
	revision  int
	builds    int
}

__global fixture = Fixture{}

fn reset_fixture() {
	assert fixture.live.len == 0, 'native resources retained from previous scope: ${fixture.live}'
	fixture = Fixture{}
}

fn fixture_release(kind HandleKind, id u64) {
	assert id in fixture.live, 'double native release ${id}'
	assert fixture.live[id] == kind
	fixture.live.delete(id)
	fixture.released++
}

fn fixture_create(kind HandleKind) !NativeHandle {
	id := fixture.next
	fixture.next++
	fixture.live[id] = kind
	return new_native_handle(id, kind, fixture_release)
}

fn fixture_subscribe(request SubscriptionRequest) !NativeHandle {
	_ = request.menu.id
	return fixture_create(.subscription)
}

fn fixture_effect(effect Effect) ! {
	name := if effect.action.len > 0 { effect.action[0].name.clone() } else { '' }
	fixture.records << Record{ kind: effect.kind, target: effect.target, action: name }
}

fn fixture_binding(action &Action, context ?u64) !string {
	return if context != none { 'Context+${action.name}' } else { 'Key+${action.name}' }
}

fn fixture_host() Host {
	return Host{ create: fixture_create, subscribe: fixture_subscribe, effect: fixture_effect, binding: fixture_binding }
}

fn primary_handler(_ u64, focus ?u64, mut _ Host) ! {
	assert focus == none
	fixture.handled++
}

fn secondary_handler(_ u64, _ ?u64, mut _ Host) ! { fixture.secondary++ }

fn slot_handler(_ u64, focus ?u64, mut _ Host) ! {
	assert focus == none
	fixture.end_slot++
}

fn render_documentation(_ u64, mut _ Host) !Element {
	return label_element('Detailed help', .default_color, false)
}

fn passthrough(menu ContextMenu, _ &Builder, mut _ Host) !ContextMenu { return menu }

fn basic_builder(menu ContextMenu, _ &Builder, mut _ Host) !ContextMenu {
	mut result := menu
	menu_push_item(mut result, ContextMenuItem{ kind: .header, text: 'Commands' })
	menu_push_item(mut result, item_from_entry(entry_handler(entry_new('First'), Handler{ callback: primary_handler })))
	menu_push_item(mut result, item_from_entry(entry_disabled(entry_new('Disabled'), true)))
	menu_push_item(mut result, item_from_entry(entry_secondary_handler(entry_handler(entry_toggleable(entry_new('Checked'), .start, true), Handler{ callback: primary_handler }), Handler{ callback: secondary_handler })))
	return result
}

fn child_builder(menu ContextMenu, _ &Builder, mut _ Host) !ContextMenu {
	fixture.builds++
	if fixture.revision == 4 { return menu }
	return menu_entry(menu, 'Child', []Action{}, Handler{ callback: primary_handler })
}

fn persistent_builder(menu ContextMenu, _ &Builder, mut _ Host) !ContextMenu {
	mut result := menu
	if fixture.revision > 0 { menu_push_item(mut result, ContextMenuItem{ kind: .separator }) }
	menu_push_item(mut result, item_from_entry(entry_new('Before')))
	if fixture.revision != 3 {
		menu_push_item(mut result, item_from_submenu(submenu_disabled(submenu_id(submenu_new('Submenu', Builder{ callback: child_builder }), 'stable-child'), fixture.revision == 2)))
	}
	menu_push_item(mut result, item_from_entry(entry_new('After')))
	return result
}

fn selection(entity &MenuRef) ?int {
	core := entity.core.get()
	rlock core.state {
		return core.state.values[0].selected_index
	}
}

fn focus_of(entity &MenuRef) u64 {
	core := entity.core.get()
	rlock core.state {
		return core.state.values[0].focus_handle[0].id
	}
}

fn child_of(entity &MenuRef) MenuRef {
	core := entity.core.get()
	rlock core.state {
		return clone_menu(&core.state.values[0].submenu_state[0].entity)
	}
}

fn open_child_id(entity &MenuRef) u64 {
	core := entity.core.get()
	rlock core.state {
		return if core.state.values[0].submenu_state.len > 0 {
			core.state.values[0].submenu_state[0].entity.id
		} else {
			0
		}
	}
}

fn event(entity &MenuRef, kind EventKind, mut host Host) {
	deliver(entity, &Event{ kind: kind }, mut host) or { panic(err) }
}

fn count_effect(kind EffectKind) int {
	mut count := 0
	for item in fixture.records { if item.kind == kind { count++ } }
	return count
}

fn test_navigation_and_confirmation() {
	reset_fixture()
	navigation_scope()
	assert fixture.live.len == 0
}

fn navigation_scope() {
	mut host := fixture_host()
	menu := menu_build(Builder{ callback: basic_builder }, mut host) or { panic(err) }
	event(&menu, .select_first, mut host)
	assert selection(&menu) == ?int(1)
	event(&menu, .select_next, mut host)
	assert selection(&menu) == ?int(3)
	event(&menu, .select_next, mut host)
	assert selection(&menu) == ?int(1)
	event(&menu, .select_previous, mut host)
	assert selection(&menu) == ?int(3)
	event(&menu, .secondary_confirm, mut host)
	assert fixture.secondary == 1
	assert fixture.handled == 0
	event(&menu, .confirm, mut host)
	assert fixture.handled == 1
	assert count_effect(.dismiss) == 2
	mut core := menu.core.get()
	lock core.state {
		assert menu_select_index(mut core.state.values[0], 0) == ?int(0)
		assert core.state.values[0].selected_index == ?int(3)
		menu_select_nearest(mut core.state.values[0], 2)
		assert core.state.values[0].selected_index == ?int(1)
		menu_clear_selected(mut core.state.values[0])
	}
	event(&menu, .secondary_confirm, mut host)
	assert count_effect(.dismiss) == 2
	event(&menu, .confirm, mut host)
	assert count_effect(.dismiss) == 3
}

fn test_persistent_submenu_identity_rebuild_and_focus() {
	reset_fixture()
	persistent_scope()
	assert fixture.live.len == 0
}

fn persistent_scope() {
	mut host := fixture_host()
	menu := menu_build_persistent(Builder{ callback: persistent_builder }, mut host) or { panic(err) }
	event(&menu, .select_next, mut host)
	event(&menu, .select_next, mut host)
	event(&menu, .confirm, mut host)
	child := child_of(&menu)
	assert host.focused == focus_of(&child)
	assert fixture.builds == 1
	mut core := menu.core.get()
	lock core.state {
		fixture_set_trigger(&core.state.values[0], 1, Bounds{ origin: Point{ x: 10, y: 20 }, size: Size{ width: 100, height: 24 } })
	}
	fixture.revision = 1
	rebuild(&menu, mut host) or { panic(err) }
	assert open_child_id(&menu) == child.id
	assert selection(&menu) == ?int(2)
	assert fixture.builds == 2
	rlock core.state {
		assert trigger_bounds(&core.state.values[0], 2) == ?Bounds(Bounds{ origin: Point{ x: 10, y: 20 }, size: Size{ width: 100, height: 24 } })
		assert trigger_bounds(&core.state.values[0], 1) == none
	}
	fixture.revision = 2
	rebuild(&menu, mut host) or { panic(err) }
	assert open_child_id(&menu) == 0
	assert selection(&menu) == ?int(1)
	assert host.focused == focus_of(&menu)
}

fn test_empty_child_is_deferred_and_rechecked() {
	reset_fixture()
	empty_child_scope()
	assert fixture.live.len == 0
}

fn empty_child_scope() {
	mut host := fixture_host()
	menu := menu_build_persistent(Builder{ callback: persistent_builder }, mut host) or { panic(err) }
	event(&menu, .select_first, mut host)
	event(&menu, .select_next, mut host)
	event(&menu, .confirm, mut host)
	fixture.revision = 4
	rebuild(&menu, mut host) or { panic(err) }
	assert open_child_id(&menu) > 0
	assert host.tasks.len == 1
	child := child_of(&menu)
	mut child_core := child.core.get()
	lock child_core.state {
		menu_push_item(mut child_core.state.values[0], item_from_entry(entry_new('Returned')))
	}
	run_due_tasks(mut host) or { panic(err) }
	assert open_child_id(&menu) == child.id
	rebuild(&menu, mut host) or { panic(err) }
	run_due_tasks(mut host) or { panic(err) }
	assert open_child_id(&menu) == 0
}

fn test_accessibility_and_blur_deadlines() {
	reset_fixture()
	focus_scope()
	assert fixture.live.len == 0
}

fn focus_scope() {
	mut host := fixture_host()
	host.a11y_enabled = true
	menu := menu_build(Builder{ callback: basic_builder }, mut host) or { panic(err) }
	event(&menu, .focus_in, mut host)
	assert selection(&menu) == ?int(3)
	mut core := menu.core.get()
	lock core.state {
		core.state.values[0].ignore_blur_until = 100
		core.state.values[0].suppress_focus_selection = true
		menu_clear_selected(mut core.state.values[0])
	}
	event(&menu, .focus_in, mut host)
	assert selection(&menu) == none
	event(&menu, .focus_in, mut host)
	assert selection(&menu) == ?int(3)
	host.now_ms = 99
	event(&menu, .blur, mut host)
	assert count_effect(.dismiss) == 0
	host.now_ms = 100
	event(&menu, .blur, mut host)
	assert count_effect(.dismiss) == 1
	rlock core.state {
		assert core.state.values[0].ignore_blur_until == none
	}
}

fn action_builder(menu ContextMenu, _ &Builder, mut _ Host) !ContextMenu {
	return menu_action(menu, 'Copy', Action{ name: 'Copy' })
}

fn test_action_dispatch_delay_and_expired_weak_capture() {
	reset_fixture()
	action_scope()
	assert fixture.live.len == 0
}

fn action_scope() {
	mut host := fixture_host()
	queue_action(mut host)
	assert host.tasks.len == 1
	host.now_ms = 100
	run_due_tasks(mut host) or { panic(err) }
	assert count_effect(.dispatch) == 0
	menu := menu_build(Builder{ callback: action_builder }, mut host) or { panic(err) }
	deliver(&menu, &Event{ kind: .action_dispatch, action: [Action{ name: 'Copy' }] }, mut host) or { panic(err) }
	host.now_ms = 149
	run_due_tasks(mut host) or { panic(err) }
	assert count_effect(.dispatch) == 0
	host.now_ms = 150
	run_due_tasks(mut host) or { panic(err) }
	assert count_effect(.dispatch) == 1
	assert fixture.records[fixture.records.len - 2].kind == .dismiss
}

fn queue_action(mut host Host) {
	menu := menu_build(Builder{ callback: action_builder }, mut host) or { panic(err) }
	deliver(&menu, &Event{ kind: .action_dispatch, action: [Action{ name: 'Copy' }] }, mut host) or { panic(err) }
}

fn fixture_set_trigger(menu &ContextMenu, index int, bounds Bounds) {
	mut geometry := menu.geometry[0].core.get()
	lock geometry.state {
		geometry.state.triggers[index] = bounds
	}
}

fn visual_builder(menu ContextMenu, _ &Builder, mut _ Host) !ContextMenu {
	mut result := menu
	result.end_slot_action = [Action{ name: 'Slot' }]
	result.action_context = [fixture_create(.focus)!]
	entry := entry_documentation_aside(entry_action(entry_disabled(entry_custom_icon_path(entry_toggleable(entry_new('Unavailable'), .start, false), ''), true), Action{ name: 'Blocked' }), .right, Renderer{ callback: render_documentation })
	menu_push_item(mut result, item_from_entry(entry))
	menu_push_item(mut result, ContextMenuItem{ kind: .custom_entry, entry_render: Renderer{ callback: render_documentation }, handler: Handler{ callback: primary_handler, captures: [fixture_create(.callback)!] }, selectable: true })
	return menu_entry_with_end_slot_on_hover(result, 'Slot row', []Action{}, Handler{ callback: primary_handler }, 'Close', '', Handler{ callback: slot_handler })
}

fn test_render_choices_geometry_and_retained_callbacks() {
	reset_fixture()
	render_scope()
	assert fixture.live.len == 0
}

fn render_scope() {
	mut host := fixture_host()
	menu := menu_build(Builder{ callback: visual_builder }, mut host) or { panic(err) }
	tree := render(&menu, mut host) or { panic(err) }
	assert tree.kind == .div
	assert tree.children[0].style.line_height == host.comfortable_line_height
	assert tree.children[0].children[0].style.min_width == ?f32(200)
	inspect_visual_rows(&tree, mut host)
	assert fixture.handled == 0
	mut core := menu.core.get()
	lock core.state {
		core.state.values[0].documentation_aside = [SelectedAside{ index: 0, aside: clone_documentation(&core.state.values[0].items[0].entry.documentation_aside[0]) }]
	}
	no_bounds := render(&menu, mut host) or { panic(err) }
	assert no_bounds.children.len == 1
	measure_tree(&tree, mut host)
	with_bounds := render(&menu, mut host) or { panic(err) }
	assert with_bounds.children.len == 2
	assert with_bounds.children[1].style.top == ?f32(20)
	assert with_bounds.children[1].style.height == ?f32(24)
	assert with_bounds.children[1].style.left_full
	host.viewport_size = Size{ width: 799, height: 600 }
	narrow := render(&menu, mut host) or { panic(err) }
	assert narrow.kind == .v_flex
	assert narrow.children.len == 2
	assert narrow.children[0].style.max_width_rem == ?f32(12)
}

fn inspect_visual_rows(tree &Element, mut host Host) {
	list := &tree.children[0].children[0].children[1]
	row := &list.children[0].children[1]
	assert row.style.disabled
	assert row.style.role == .menu_item_check_box
	assert row.style.aria_checked == ?bool(false)
	assert row.style.keyboard_shortcut == 'Context+Blocked'
	assert row.start_slot[0].style.invisible
	assert row.children[0].children[1].style.invisible
	assert row.children[0].children[2].text == 'Info'
	for binding in row.bindings {
		if binding.kind == .entry_click {
			dispatch_element_event(&binding, &Event{ kind: .click }, mut host) or { panic(err) }
		}
	}
	slot_row := &list.children[2].children[0]
	assert slot_row.end_slot[0].style.visible_on_hover == 'label_container'
	assert slot_row.end_slot[0].children[0].tooltip_title == ''
	dispatch_element_event(&slot_row.end_slot[0].children[0].bindings[0], &Event{ kind: .click }, mut host) or { panic(err) }
	assert fixture.end_slot == 1
}

fn measure_tree(tree &Element, mut host Host) {
	dispatch_element_event(&tree.children[0].children[0].children[0].bindings[0], &Event{ kind: .layout, bounds: Bounds{ origin: Point{ y: 100 }, size: Size{ width: 200, height: 90 } } }, mut host) or { panic(err) }
	dispatch_element_event(&tree.children[0].children[0].children[1].children[0].children[0].bindings[0], &Event{ kind: .layout, bounds: Bounds{ origin: Point{ y: 120 }, size: Size{ width: 200, height: 24 } } }, mut host) or { panic(err) }
}

fn test_rendered_handler_outlives_menu_without_retaining_it() {
	reset_fixture()
	retained_scope()
	assert fixture.live.len == 0
}

fn retained_scope() {
	mut host := fixture_host()
	tree := detached_render(mut host)
	assert fixture.live.len > 0
	dispatch_retained_custom(&tree, mut host)
	assert fixture.handled == 1
	assert count_effect(.dismiss) == 0
	measure_tree(&tree, mut host)
}

fn detached_render(mut host Host) Element {
	menu := menu_build(Builder{ callback: visual_builder }, mut host) or { panic(err) }
	return render(&menu, mut host) or { panic(err) }
}

fn dispatch_retained_custom(tree &Element, mut host Host) {
	row := &tree.children[0].children[0].children[1].children[1].children[0]
	assert row.style.role == .menu_item
	assert expired(upgrade_menu(&row.bindings[0].menu[0]))
	dispatch_element_event(&row.bindings[0], &Event{ kind: .click }, mut host) or { panic(err) }
}

fn expired(owners []MenuRef) bool {
	defer { drop_owned(owners) }
	return owners.len == 0
}

fn test_pointer_hover_padding_and_mouse_capture() {
	reset_fixture()
	pointer_scope()
	assert fixture.live.len == 0
}

fn pointer_scope() {
	mut host := fixture_host()
	menu := menu_build_persistent(Builder{ callback: persistent_builder }, mut host) or { panic(err) }
	hover := EventBinding{ kind: .submenu_trigger_hover, event: .hover, index: 1, menu: [downgrade_menu(&menu)] }
	dispatch_element_event(&hover, &Event{ kind: .hover, hovered: true }, mut host) or { panic(err) }
	assert open_child_id(&menu) > 0
	assert host.focused == focus_of(&menu)
	mut core := menu.core.get()
	lock core.state {
		assert core.state.values[0].ignore_blur_until == none
		set_submenu_bounds(&core.state.values[0], Bounds{ origin: Point{ x: 200, y: 100 }, size: Size{ width: 100, height: 100 } })
		core.state.values[0].submenu_trigger_mouse_down = true
	}
	host.mouse_position = Point{ x: 0, y: 0 }
	dispatch_element_event(&hover, &Event{ kind: .hover }, mut host) or { panic(err) }
	assert open_child_id(&menu) > 0
	lock core.state {
		core.state.values[0].submenu_trigger_mouse_down = false
	}
	host.mouse_position = Point{ x: 150, y: 50 }
	dispatch_element_event(&hover, &Event{ kind: .hover }, mut host) or { panic(err) }
	assert open_child_id(&menu) > 0
	host.mouse_position = Point{ x: 350, y: 250 }
	dispatch_element_event(&hover, &Event{ kind: .hover }, mut host) or { panic(err) }
	assert open_child_id(&menu) == 0
}

fn test_native_handle_clone_and_builder_capture_release() {
	reset_fixture()
	ownership_scope()
	assert fixture.live.len == 0
	assert fixture.released == 3
}

fn ownership_scope() {
	mut host := fixture_host()
	capture := fixture_create(.callback) or { panic(err) }
	assert native_strong_count(&capture) == 1
	weak_lifetime_scope(&capture, mut host)
	assert native_strong_count(&capture) == 1
}

fn weak_lifetime_scope(capture &NativeHandle, mut host Host) {
	menu := menu_build_persistent(Builder{ callback: passthrough, captures: [clone_native(capture)] }, mut host) or { panic(err) }
	assert native_strong_count(capture) == 2
	assert menu_strong_count(&menu) == 1
	weak := downgrade_menu(&menu)
	assert !expired(upgrade_menu(&weak))
	assert menu_strong_count(&menu) == 1
}

fn test_missing_adapter_and_builder_errors_release_partial_owners() {
	reset_fixture()
	missing_adapter_scope()
	assert fixture.live.len == 0
	assert fixture.released == 2
	failing_builder_scope()
	assert fixture.live.len == 0
	assert fixture.released == 4
}

fn missing_adapter_scope() {
	mut host := Host{ create: fixture_create, subscribe: fixture_subscribe }
	menu := menu_build(Builder{ callback: passthrough }, mut host) or {
		assert err.msg().contains('missing GPUI adapter')
		return
	}
	assert false, 'unexpected successful native menu ${menu.id}'
}

fn failing_builder_scope() {
	mut host := fixture_host()
	menu := menu_build(Builder{ callback: failing_builder }, mut host) or {
		assert err.msg() == 'builder failure'
		return
	}
	assert false, 'unexpected successful builder ${menu.id}'
}

fn failing_builder(menu ContextMenu, _ &Builder, mut _ Host) !ContextMenu {
	assert menu.focus_handle.len == 1
	return error('builder failure')
}
