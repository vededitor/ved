// SPDX-License-Identifier: GPL-3.0-or-later
module codecontextmenus

#include "@VMODROOT/modules/editor/codecontextmenus/action_fixture.h"

fn C.cam_reset()
fn C.cam_release(u64)
fn C.cam_count(int) int
fn C.cam_flipped(int)
fn C.cam_is_flipped() int
fn C.cam_truncated(int)
fn C.cam_is_truncated() int
fn C.cam_set_reply(int)
fn C.cam_get_reply() int
fn C.cam_event(int)
fn C.cam_events() int
fn C.cam_set_scroll(u64)
fn C.cam_get_scroll() u64
fn C.cam_notify()
fn C.cam_notifications() int

fn action_test_release(r &ActionResource) { C.cam_release(r.id) }

fn action_test_handle(id u64) ActionHandle {
	return action_handle(ActionResource{ id: id, kind: 'native owning value'.repeat(2), release: action_test_release })
}

fn action_test_contents() CodeActionContents {
	return code_action_contents(ActionContentsInit{
		tasks_present:   true
		tasks:           ResolvedTasks{
			templates: [TaskEntry{ kind: TaskSourceKind{ native: action_test_handle(1) }, task: ResolvedTask{ resolved_label: 'run\n\rtest'.to_owned(), native: action_test_handle(2) } }]
			native:    [action_test_handle(3)]
		}
		actions_present: true
		actions:         [AvailableCodeAction{ action: CodeAction{ title: 'fix\nsource'.to_owned(), native: action_test_handle(4) }, provider: action_test_handle(5) }]
		debug_scenarios: [DebugScenario{ label: 'dé\nbug'.to_owned(), native: action_test_handle(6) }]
		context:         action_test_handle(8)
	})
}

fn action_test_menu(source ?CodeActionSource) CodeActionsMenu {
	return CodeActionsMenu{ actions: action_test_contents(), buffer: action_test_handle(9), scroll_handle: action_test_handle(10), deployed_from: source }
}

fn action_test_flip(_ &ActionResource, _ &ActionHandle) !bool { return C.cam_is_flipped() != 0 }

fn action_test_scroll(_ &ActionResource, _ &ActionHandle, index u64, strategy ActionScrollStrategy) ! {
	assert strategy == .top
	C.cam_set_scroll(index)
}

fn action_test_notify(_ &ActionResource) ! { C.cam_notify() }

fn action_test_stop(_ &ActionResource) ! { C.cam_event(1) }

fn action_test_confirm(_ &ActionResource, index u64) !ActionConfirmation {
	assert index == 1
	C.cam_event(2)
	return if C.cam_get_reply() == 0 {
		ActionConfirmation{}
	} else {
		ActionConfirmation{ tasks: [action_test_handle(12)] }
	}
}

fn action_test_detach(_ &ActionResource, task &ActionHandle) ! {
	assert task.resource().id == 12
	C.cam_event(3)
	if C.cam_get_reply() == 2 { return error('native detach failed') }
}

fn action_test_truncate(_ &ActionResource, label &string, width f32, ellipsis &string, from ActionTruncateFrom) !bool {
	assert label.len > 0 && width == 540 && *ellipsis == '…' && from == .end
	return C.cam_is_truncated() != 0
}

fn action_test_host() ActionHost {
	return ActionHost{ resource: action_test_handle(11), y_flipped: action_test_flip, scroll_to: action_test_scroll, notify: action_test_notify, stop_propagation: action_test_stop, confirm_code_action: action_test_confirm, detach_and_log_err: action_test_detach, should_truncate: action_test_truncate }
}

fn action_assert_all_released() {
	for id in [1, 2, 3, 4, 5, 6, 8] {
		assert C.cam_count(id) == 1
	}
}

fn test_action_contents_flatten_order_labels_and_retained_iterator() {
	C.cam_reset()
	mut contents := action_test_contents()
	assert contents.len() == 3 && !contents.is_empty()
	tasks := contents.tasks() or { panic('missing tasks') }
	assert tasks.templates.len == 1
	assert contents.get(3) == none && contents.get(~u64(0)) == none
	mut iterator := contents.iter()
	contents.drop()
	mut first := iterator.next() or { panic('missing task') }
	assert first.kind == .task && first.label() == 'run\n\rtest' && first.menu_label() == 'run\rtest'
	first.drop()
	mut second := iterator.next() or { panic('missing action') }
	assert second.kind == .code_action && second.label() == 'fix\nsource' && second.menu_label() == 'fixsource'
	second.drop()
	mut third := iterator.next() or { panic('missing scenario') }
	assert third.kind == .debug_scenario && third.label() == 'dé\nbug' && third.menu_label() == 'debug: dé\nbug'
	third.drop()
	assert iterator.next() == none
	iterator.drop()
	action_assert_all_released()
}

fn test_action_selection_flipping_and_origin() {
	C.cam_reset()
	mut menu := action_test_menu(CodeActionSource{ kind: .run_menu, row: 19 })
	host := action_test_host()
	assert menu.visible() && menu.origin() == ContextMenuOrigin{ kind: .gutter_indicator, row: 19 }
	menu.select_last(&host) or { panic(err) }
	assert menu.selected_item == 2
	menu.select_next(&host) or { panic(err) }
	assert menu.selected_item == 0
	menu.select_prev(&host) or { panic(err) }
	assert menu.selected_item == 2
	menu.select_first(&host) or { panic(err) }
	assert menu.selected_item == 0
	C.cam_flipped(1)
	menu.select_first(&host) or { panic(err) }
	assert menu.selected_item == 2
	menu.select_next(&host) or { panic(err) }
	assert menu.selected_item == 1
	menu.select_prev(&host) or { panic(err) }
	assert menu.selected_item == 2
	menu.select_last(&host) or { panic(err) }
	assert menu.selected_item == 0
	assert C.cam_get_scroll() == 0 && C.cam_notifications() == 8
	menu.drop()
	drop_owned(host)
	action_assert_all_released()
	assert C.cam_count(9) == 1 && C.cam_count(10) == 1 && C.cam_count(11) == 1
}

fn test_action_lazy_view_retains_data_after_menu_and_preserves_render_policy() {
	C.cam_reset()
	mut menu := action_test_menu(CodeActionSource{ kind: .quick_action_bar })
	menu.selected_item = 1
	mut view := menu.render(5, 16)
	assert (view.width_from_item or { panic('missing width') }) == 2
	assert view.max_height == 80 && view.popover && view.occlude && view.infer_sizing
	menu.drop()
	assert C.cam_count(9) == 1 && C.cam_count(10) == 0 && C.cam_count(5) == 0
	rows := view.rows(&ByteRange{ start: 1, end: 9 })
	assert rows.len == 2 && rows[0].item_ix == 1 && rows[0].selected && rows[0].text_accent && rows[0].text_ui
	assert rows[0].label == 'fixsource' && rows[0].min_width == 220 && rows[0].max_width == 540
	assert rows[1].label == 'debug: dé\nbug' && !rows[1].selected
	view.drop()
	action_assert_all_released()
	assert C.cam_count(10) == 1
}

fn test_action_click_order_and_returned_task_cleanup() {
	for mode in 0 .. 3 {
		C.cam_reset()
		C.cam_set_reply(mode)
		host := action_test_host()
		row := ActionMenuRow{ item_ix: 1, label: 'click'.to_owned() }
		if mode == 2 {
			if _ := row.click(&host) {
				assert false
			} else {
				assert err.msg() == 'native detach failed'
			}
		} else {
			row.click(&host) or { panic(err) }
		}
		assert C.cam_events() == if mode == 0 { 12 } else { 123 }
		assert C.cam_count(12) == if mode == 0 { 0 } else { 1 }
		drop_owned(host)
		assert C.cam_count(11) == 1
	}
}

fn test_action_aside_uses_native_truncation_and_reports_missing_boundaries() {
	C.cam_reset()
	mut menu := action_test_menu(none)
	host := action_test_host()
	assert menu.origin().kind == .cursor
	hidden := menu.render_aside(ActionSize{ width: 300, height: 200 }, &host) or { panic(err) }
	assert !hidden.present
	C.cam_truncated(1)
	aside := menu.render_aside(ActionSize{ width: 300, height: 200 }, &host) or { panic(err) }
	assert aside.present && aside.view.label == 'run\rtest' && aside.view.padding_x == 8
	assert aside.view.max_width == 300 && aside.view.max_height == 200 && aside.view.occlude
	menu.selected_item = ~u64(0)
	absent := menu.render_aside(ActionSize{}, &host) or { panic(err) }
	assert !absent.present
	missing := ActionHost{}
	if _ := menu.select_first(&missing) {
		assert false
	} else {
		assert err.msg().contains('connect scroll y_flipped')
	}
	menu.drop()
	drop_owned(host)
	drop_owned(missing)
	action_assert_all_released()
}

fn test_action_width_uses_unicode_scalars_and_last_equal_key() {
	C.cam_reset()
	mut contents := code_action_contents(ActionContentsInit{
		actions_present: true
		actions:         [
			AvailableCodeAction{ action: CodeAction{ title: 'é🙂'.to_owned(), native: action_test_handle(1) }, provider: action_test_handle(2) },
			AvailableCodeAction{ action: CodeAction{ title: 'xy'.to_owned(), native: action_test_handle(3) }, provider: action_test_handle(4) },
		]
		context:         action_test_handle(8)
	})
	assert contents.tasks() == none
	mut menu := CodeActionsMenu{ actions: contents.clone(), buffer: action_test_handle(9), scroll_handle: action_test_handle(10) }
	contents.drop()
	mut view := menu.render(3, 12)
	assert (view.width_from_item or { panic('missing width') }) == 1
	menu.drop()
	view.drop()
	for id in [1, 2, 3, 4, 8, 9, 10] {
		assert C.cam_count(id) == 1
	}
	mut empty := code_action_contents(ActionContentsInit{ context: action_test_handle(11) })
	assert empty.is_empty() && empty.len() == 0 && empty.get(0) == none && empty.tasks() == none
	mut iterator := empty.iter()
	assert iterator.next() == none
	iterator.drop()
	empty.drop()
	assert C.cam_count(11) == 1
}
