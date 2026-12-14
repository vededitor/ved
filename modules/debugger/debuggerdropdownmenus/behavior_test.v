module debuggerdropdownmenus

import sync.arc

#include "@VMODROOT/modules/debugger/debuggerdropdownmenus/ownership_checks/counters.h"

fn C.dropdown_reset()
fn C.dropdown_release(u64)
fn C.dropdown_released(u64) int
fn C.dropdown_action(int, i64)
fn C.dropdown_count(int) int
fn C.dropdown_selected_thread() i64

fn release(id u64) { C.dropdown_release(id) }

fn session_state(id u64) !SessionSnapshot {
	name := match id {
		1 { 'Root'.clone() }
		2 { 'Child'.clone() }
		3 { 'Next'.clone() }
		4 { 'Terminated'.clone() }
		5 { 'Stopped'.clone() }
		7 { 'é'.repeat(160) }
		else { ''.clone() }
	}
	return SessionSnapshot{
		id:            id + 100
		parent_id:     if id == 3 { ?u64(102) } else { ?u64(none) }
		label:         if id == 6 { ?string(none) } else { ?string(name) }
		compact:       id == 2
		terminated:    id == 4
		started:       id != 6
		thread_status: if id == 5 { ?ThreadStatus(.stopped) } else { ?ThreadStatus(none) }
	}
}

fn running_state(id u64) !RunningSnapshot {
	return RunningSnapshot{ session_id: 102, thread_id: if id == 502 { ?i64(none) } else { ?i64(7) }, terminated: id == 501, thread_status: .stopped }
}

fn new_menu() !arc.Arc[Entity] { return entity(600, release) }

fn activate(panel u64, session arc.Arc[Entity]) ! {
	assert panel == 900
	assert session.get().id == 2
	C.dropdown_action(0, 0)
}

fn close_session(panel u64, id u64) ! {
	assert panel == 900
	assert id == 2
	C.dropdown_action(1, 0)
}

fn cancel_menu(id u64) ! {
	assert id == 600
	C.dropdown_action(2, 0)
}

fn select_thread(id u64, selected_id i64) ! {
	assert id in [u64(500), 501]
	C.dropdown_action(3, selected_id)
}

fn host() Host {
	return Host{
		session:          session_state
		running:          running_state
		new_context_menu: new_menu
		activate_session: activate
		close_session:    close_session
		cancel_menu:      cancel_menu
		select_thread:    select_thread
	}
}

fn panel(root &arc.Arc[Entity], child &arc.Arc[Entity], next &arc.Arc[Entity]) DebugPanel {
	return DebugPanel{
		owner:                  entity(900, release)
		session_picker_handle:  entity(901, release)
		thread_picker_handle:   entity(902, release)
		sessions_with_children: [
			SessionTree{ root: root.clone(), children: [child.downgrade()] },
			SessionTree{ root: child.clone() },
			SessionTree{ root: next.clone() },
		]
	}
}

fn test_compact_child_skips_next_entry_and_preserves_parent_depth() {
	C.dropdown_reset()
	root := entity(1, release)
	child := entity(2, release)
	next := entity(3, release)
	running := entity(500, release)
	panel := panel(&root, &child, &next)
	host := host()
	menus := panel.render_session_menu([child.clone()], [running.clone()], &host) or { panic(err) }
	assert menus.len == 1 && menus[0].entries.len == 2
	assert root.strong_count() == 2
	assert child.strong_count() == 3
	assert menus[0].entries[0].depth == 0 && menus[0].entries[1].depth == 1
	assert menus[0].trigger.label == 'Child' && menus[0].trigger.indicator == .conflict
	first := render_session_menu_entry(&menus[0].entries[0], &host) or { panic(err) }
	assert first.label.text == 'Root » Child' && first.group == 'debug-session-102'
	assert first.close_visible_on_hover == first.group && first.label.margin_left_px == 0
	second := render_session_menu_entry(&menus[0].entries[1], &host) or { panic(err) }
	assert second.label.text == 'Next' && second.label.margin_left_px == 16
	menus[0].entries[0].activate(&host)
	first.close_actions[0].click(&host)
	assert C.dropdown_count(0) == 1 && C.dropdown_count(1) == 1 && C.dropdown_count(2) == 1
}

fn test_labels_defaults_truncation_and_status_indicators() {
	host := host()
	terminated := SessionListEntry{ leaf: entity(4, release) }
	label := terminated.label_element(2, &host) or { panic(err) }
	assert label.strikethrough && label.indicator == .error && label.margin_left_px == 32
	stopped := SessionListEntry{ leaf: entity(5, release) }
	stopped_label := stopped.label_element(0, &host) or { panic(err) }
	assert stopped_label.indicator == .conflict
	unnamed := SessionListEntry{ leaf: entity(6, release) }
	unnamed_label := unnamed.label_element(0, &host) or { panic(err) }
	assert unnamed_label.text == '(child)' && unnamed_label.indicator == .success
	long := SessionListEntry{ leaf: entity(7, release) }
	long_label := long.label_element(0, &host) or { panic(err) }
	assert long_label.text.runes().len == 151 && long_label.text.ends_with('…')
	assert dropdown_label('é'.repeat(60)).runes().len == 51
}

fn test_trigger_loading_termination_and_absent_running_state() {
	root := entity(1, release)
	child := entity(2, release)
	next := entity(3, release)
	running := entity(500, release)
	panel := panel(&root, &child, &next)
	host := host()
	loading := panel.render_session_menu([]arc.Arc[Entity]{}, [running.clone()], &host) or { panic(err) }
	assert loading[0].trigger.label == 'Unknown Session' && loading[0].trigger.indicator == .loading
	assert loading[0].trigger.rotation_seconds == 2 && loading[0].trigger.loading_icon == 'LoadCircle'
	terminated := entity(501, release)
	closed := panel.render_session_menu([child.clone()], [terminated.clone()], &host) or { panic(err) }
	assert closed[0].trigger.strikethrough && closed[0].trigger.indicator == .error
	absent := panel.render_session_menu([]arc.Arc[Entity]{}, []arc.Arc[Entity]{}, &host) or { panic(err) }
	assert absent.len == 0
}

fn orphaned_menu(host &Host) []SessionMenu {
	root := entity(1, release)
	child := entity(2, release)
	next := entity(3, release)
	running := entity(500, release)
	panel := panel(&root, &child, &next)
	return panel.render_session_menu([child.clone()], [running.clone()], host) or { panic(err) }
}

fn test_weak_ancestor_expiry_and_dead_panel_callbacks() {
	C.dropdown_reset()
	host := host()
	menus := orphaned_menu(&host)
	assert C.dropdown_released(1) == 1
	assert C.dropdown_released(900) == 1
	entry := render_session_menu_entry(&menus[0].entries[0], &host) or { panic(err) }
	assert entry.empty
	menus[0].entries[0].activate(&host)
	assert C.dropdown_count(0) == 0
	assert C.dropdown_released(2) == 0
	drop_owned(menus)
	assert C.dropdown_released(2) == 1 && C.dropdown_released(600) == 1
}

fn test_thread_selection_names_disabled_state_and_retained_running_owner() {
	C.dropdown_reset()
	root := entity(1, release)
	child := entity(2, release)
	next := entity(3, release)
	panel := panel(&root, &child, &next)
	host := host()
	running := entity(500, release)
	weak := running.downgrade()
	menus := panel.render_thread_dropdown(&running, [Thread{ id: 7 },
		Thread{ id: 9, name: 'é'.repeat(160) }], &host) or { panic(err) }
	assert menus[0].trigger == 'Tid: 7' && menus[0].session_id == 102 && !menus[0].disabled
	assert menus[0].entries[1].label.runes().len == 151
	drop_owned(running)
	menus[0].entries[1].activate(&host) or { panic(err) }
	assert C.dropdown_selected_thread() == 9
	drop_owned(menus)
	assert weak.upgrade() == none && C.dropdown_released(500) == 1
	terminated := entity(501, release)
	closed := panel.render_thread_dropdown(&terminated, [Thread{ id: 7, name: 'named' }], &host) or { panic(err) }
	assert closed[0].disabled && closed[0].trigger == 'named'
	missing := entity(502, release)
	absent := panel.render_thread_dropdown(&missing, [Thread{ id: 7, name: 'named' }], &host) or { panic(err) }
	assert absent.len == 0
}

fn run_and_release_menu_callbacks() {
	root := entity(1, release)
	child := entity(2, release)
	next := entity(3, release)
	running := entity(500, release)
	panel := panel(&root, &child, &next)
	host := host()
	menus := panel.render_session_menu([child.clone()], [running.clone()], &host) or { panic(err) }
	menus[0].entries[0].activate(&host)
	entry := render_session_menu_entry(&menus[0].entries[0], &host) or { panic(err) }
	entry.close_actions[0].click(&host)
}

fn test_callback_upgrades_release_every_temporary_owner() {
	C.dropdown_reset()
	run_and_release_menu_callbacks()
	assert C.dropdown_count(0) == 1 && C.dropdown_count(1) == 1 && C.dropdown_count(2) == 1
	assert C.dropdown_released(1) == 1 && C.dropdown_released(2) == 1
	assert C.dropdown_released(900) == 1 && C.dropdown_released(600) == 1
}

fn detached_leaf_renderer(host &Host) SessionRenderTarget {
	panel := entity(900, release)
	menu := entity(600, release)
	entry := SessionMenuEntry{
		depth:        3
		leaf:         entity(2, release)
		panel:        panel.downgrade()
		context_menu: menu.downgrade()
	}
	target := entry.render_target()
	live := render_session_target(&target, host) or { panic(err) }
	assert !live.empty && live.label.text == 'Child' && live.label.margin_left_px == 48
	assert entry.leaf.strong_count() == 1
	return target
}

fn test_independent_weak_renderer_does_not_retain_leaf_or_callbacks() {
	C.dropdown_reset()
	host := host()
	target := detached_leaf_renderer(&host)
	assert C.dropdown_released(2) == 1 && C.dropdown_released(900) == 1 && C.dropdown_released(600) == 1
	row := render_session_target(&target, &host) or { panic(err) }
	assert row.empty && row.close_actions.len == 0
}

fn dead_weak(id u64) arc.Weak[Entity] {
	owner := entity(id, release)
	return owner.downgrade()
}

fn test_failed_renderer_upgrade_releases_partial_ancestor_owners() {
	C.dropdown_reset()
	host := host()
	ancestor := entity(1, release)
	leaf := entity(2, release)
	panel := entity(900, release)
	menu := entity(600, release)
	missing_ancestor := SessionRenderTarget{
		ancestors:    [ancestor.downgrade(), dead_weak(3)]
		leaf:         leaf.downgrade()
		panel:        panel.downgrade()
		context_menu: menu.downgrade()
	}
	row := render_session_target(&missing_ancestor, &host) or { panic(err) }
	assert row.empty && ancestor.strong_count() == 1 && leaf.strong_count() == 1
	missing_leaf := SessionRenderTarget{
		ancestors:    [ancestor.downgrade()]
		leaf:         dead_weak(4)
		panel:        panel.downgrade()
		context_menu: menu.downgrade()
	}
	row2 := render_session_target(&missing_leaf, &host) or { panic(err) }
	assert row2.empty && ancestor.strong_count() == 1
}
