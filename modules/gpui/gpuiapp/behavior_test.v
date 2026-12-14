// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals
module gpuiapp

import modules.gpui.gpuiplatform
import json2

__global (
	gpuiapp_releases = map[u64]int{}
)

fn count_release(id u64) { gpuiapp_releases[id] = (gpuiapp_releases[id] or { 0 }) + 1 }

fn with_fixture_app(callback fn (mut App) int) {
	cell := new_app(new_platform(PlatformSnapshot{ family: .linux }), new_resource(11, unsafe { static_resource_release(no_release) }), new_resource(12, unsafe { static_resource_release(no_release) }))
	borrow := cell.borrow_mut(@FILE_LINE)
	assert borrow.update(callback) == 0
}

fn fixture_window(handle WindowHandle, _ WindowOptions, mut _ App) !Window {
	return Window{ handle: handle }
}

fn fixture_root(mut _ Window, mut app App) Entity {
	return app.new_entity('i64', fn (_ &Entity, mut _ App) Value { return IntValue{ value: 7 } })
}

fn test_display_changes_and_event_order() {
	previous := {
		u64(1): DisplayState{ bounds: Bounds{ width: 100 }, refresh_interval_ns: i64(10) }
		u64(2): DisplayState{}
	}
	current := {
		u64(1): DisplayState{ bounds: Bounds{ width: 101 }, refresh_interval_ns: i64(20) }
		u64(3): DisplayState{}
	}
	events := display_events(&previous, &current)
	assert events.len == 3
	assert events[0].kind == .removed && events[0].id == 2
	assert events[1].kind == .changed && events[1].changes.has(.bounds) && events[1].changes.has(.refresh_interval)
	assert events[2].kind == .added && events[2].id == 3
	assert display_events(&current, &current).len == 0
	with_fixture_app(fn (mut app App) int {
		mut snapshot := app.platform.snapshot()
		snapshot.power = .high_power
		snapshot.platform_debug = '{"native":"fixture","nested":{"count":2}}'
		snapshot.displays = [Display{ id: 9, state: DisplayState{ bounds: Bounds{ width: 100, height: 50 }, refresh_interval_ns: i64(16_000_000) } }]
		app.platform.set_snapshot(snapshot)
		app.windows_by_id[99] = []Window{}
		document := json2.decode[map[string]json2.Any](app.debug_state()) or { panic(err) }
		power := document['power_mode'] as map[string]json2.Any
		assert power['cached'] == json2.Any('Unknown')
		assert power['platform'] == json2.Any('HighPower')
		assert document['window_stack'] is json2.Null
		native := document['platform'] as map[string]json2.Any
		assert native['native'] == json2.Any('fixture')
		displays := document['displays'] as []json2.Any
		display := displays[0] as map[string]json2.Any
		assert display['refresh_interval_seconds'] == json2.Any(f64(0.016))
		assert display['uuid'] is json2.Null
		windows := document['windows'] as []json2.Any
		updating := windows[0] as map[string]json2.Any
		assert updating.len == 2 && updating['updating'] == json2.Any(true)
		return 0
	})
}

fn test_tabs_position_groups_and_visibility() {
	mut controller := new_tab_controller()
	controller.init_visible(true)
	controller.init_visible(false)
	assert controller.is_visible()
	controller.add_tab(1, [new_tab('one', WindowHandle{ id: 1 }, 10)])
	controller.add_tab(2, [new_tab('one', WindowHandle{ id: 1 }, 10),
		new_tab('two', WindowHandle{ id: 2 }, 20)])
	assert controller.groups.len == 1
	controller.update_tab_position(2, 0)
	assert controller.groups[0][0].id == 2
	controller.update_tab_title(1, 'first')
	assert controller.groups[0][1].title == 'first'
	controller.move_tab_to_new_window(2)
	assert controller.groups.len == 2
	assert (controller.get_next_tab_group_window(1) or { panic('missing') }).id == 2
	controller.merge_all_windows(1)
	assert controller.groups.len == 1 && controller.groups[0].len == 2
	removed := controller.remove_tab(1)
	assert removed.len == 1 && removed[0].title == 'first'
}

fn shared_borrow_scope(cell &AppCell) {
	first := cell.borrow('first') or { panic(err) }
	second := cell.borrow('second') or { panic(err) }
	if _ := cell.try_borrow_mut('third') {
		assert false, 'exclusive borrow must fail with readers'
	}
	assert first.read(fn (app &App) int { return app.pending_updates }) == 0
	assert second.read(fn (app &App) int { return app.pending_updates }) == 0
}

fn test_shared_exclusive_borrow_groups() {
	cell := new_app(new_platform(PlatformSnapshot{}), new_resource(1, unsafe { static_resource_release(no_release) }), new_resource(2, unsafe { static_resource_release(no_release) }))
	shared_borrow_scope(&cell)
	borrowed := cell.try_borrow_mut('exclusive') or { panic(err) }
	if _ := cell.borrow('read-during-write') {
		assert false, 'reader must fail with exclusive borrow'
	}
	assert borrowed.update(fn (mut app App) int {
		app.reduced_motion = true
		return 0
	}) == 0
}

fn test_effect_coalescing_and_reentrant_notification() {
	with_fixture_app(fn (mut app App) int {
		app.flush_effects()
		entity := app.new_entity('i64', fn (_ &Entity, mut _ App) Value {
			return IntValue{ value: 1 }
		})
		subscription := app.observe_owned(&entity, new_owned_observer_callback(CallbackCapture{}, unsafe { static_observer_dispatch(effect_notify_callback) }))
		assert subscription.active.load() == 0
		app.start_update()
		app.notify(entity.id)
		app.notify(entity.id)
		app.finish_update()
		assert app.logs == ['notify', 'notify']
		assert app.pending_effects.len == 0 && app.pending_notifications.len == 0
		return 0
	})
}

fn replacement_glyph(mut _ CallbackCapture, _ &[]MissingGlyph, mut app App) {
	app.logs << 'replacement'
}

fn first_glyph(mut _ CallbackCapture, glyphs &[]MissingGlyph, mut app App) {
	app.logs << 'first'
	app.invoke_missing_glyphs(glyphs)
	mut replacement := app.on_missing_glyphs_owned(new_owned_glyph_callback(CallbackCapture{}, unsafe { static_glyph_dispatch(replacement_glyph) }))
	replacement.detach()
}

fn install_first_glyph(mut app App) {
	original := app.on_missing_glyphs_owned(new_owned_glyph_callback(CallbackCapture{}, unsafe { static_glyph_dispatch(first_glyph) }))
	app.invoke_missing_glyphs(&[MissingGlyph{ grapheme: 'x' }])
	assert original.id > 0
}

fn test_missing_glyph_replacement_and_subscription_identity() {
	with_fixture_app(fn (mut app App) int {
		install_first_glyph(mut app)
		app.invoke_missing_glyphs(&[MissingGlyph{ grapheme: 'y' }])
		assert app.logs == ['first', 'replacement']
		requests := app.platform.take_requests()
		mut disabled := 0
		for index in 0 .. requests.len {
			if requests[index].operation == .disable_missing_glyphs { disabled++ }
		}
		assert disabled == 0, 'dropping superseded registration must not disable its replacement'
		return 0
	})
}

fn test_global_lease_and_restore() {
	with_fixture_app(fn (mut app App) int {
		app.set_global(IntValue{ value: 9 })
		type_id := 'i64'
		mut lease := app.lease_global(&type_id)
		assert !app.has_global(&type_id)
		lease.deref_mut(fn (mut value Value) { value = IntValue{ value: 10 } })
		app.end_global_lease(mut lease)
		app.global(&type_id, fn (stored &Value) {
			assert stored is IntValue
			if stored is IntValue {
				assert stored.value == 10
			}
		})
		return 0
	})
}

fn test_window_constructor_failure_draw_stack_and_cleanup() {
	with_fixture_app(fn (mut app App) int {
		if _ := app.open_window(WindowOptions{}, fixture_root) {
			assert false, 'missing native adapter must return error'
		}
		assert app.windows_by_id.len == 0
		app.window_new = fixture_window
		handle := app.open_window(WindowOptions{}, fixture_root) or { panic(err) }
		assert app.windows_by_id[handle.id][0].frames_drawn == 1
		assert app.windows_by_id[handle.id][0].operations[0].kind == .draw
		root_id := app.windows_by_id[handle.id][0].root[0].id
		assert app.current_window_by_entity[root_id] == handle.id
		app.update_window(handle, fn (mut window Window, mut cx App) {
			entity_id := window.root[0].id
			assert !cx.with_window(entity_id, fn (mut _ Window, mut _ App) {})
			window.removed = true
		}) or { panic(err) }
		assert app.window_update_stack.len == 0 && app.windows_by_id.len == 0
		assert root_id !in app.entities, 'closing the window must release its root entity before the effect drain ends'
		requests := app.platform.take_requests()
		mut saw_quit := false
		for index in 0 .. requests.len { if requests[index].operation == .quit { saw_quit = true } }
		assert saw_quit
		return 0
	})
}

fn test_drag_handoff_restoration_and_end() {
	with_fixture_app(fn (mut app App) int {
		entity := app.new_entity('i64', fn (_ &Entity, mut _ App) Value { return IntValue{} })
		app.active_drag = [AnyDrag{ view: entity.clone(), value: new_resource(20, unsafe { static_resource_release(no_release) }) }]
		assert app.hand_active_drag_to_platform(7)
		assert !app.has_active_drag()
		assert !app.restore_platform_drag(8)
		assert app.restore_platform_drag(7)
		assert !app.restore_platform_drag(7)
		assert app.has_active_drag()
		assert app.hand_restored_drag_to_platform(7)
		assert !app.has_active_drag()
		assert app.end_platform_drag(7)
		assert !app.end_platform_drag(7)
		return 0
	})
}

fn test_global_action_capture_bubble_and_registered_during_dispatch() {
	with_fixture_app(fn (mut app App) int {
		app.global_action_listeners['test'] = [
			ActionListener{
				action_type: 'test'
				callback:    fn (_ &Action, phase DispatchPhase, mut cx App) {
					cx.logs << 'first:${phase}'
				}
			},
			ActionListener{
				action_type: 'test'
				callback:    fn (_ &Action, phase DispatchPhase, mut cx App) {
					cx.logs << 'second:${phase}'
				}
			},
		]
		action := Action{ type_id: 'test', name: 'test' }
		app.dispatch_global_action(&action)
		assert app.logs == ['first:capture', 'second:capture', 'second:bubble', 'first:bubble']
		assert app.global_action_listeners['test'].len == 2
		return 0
	})
}

fn test_native_payloads_and_delayed_task_completion() {
	with_fixture_app(fn (mut app App) int {
		clipboard := gpuiplatform.ClipboardItem{
			entries: [
				gpuiplatform.ClipboardEntry(gpuiplatform.ClipboardString{ text: 'text', metadata: ['{"id":1}'] }),
				gpuiplatform.ClipboardEntry(gpuiplatform.ExternalPaths{
					paths: [
						'/a',
						'/b',
					]
				}),
			]
		}
		app.write_to_clipboard(ClipboardItem(clipboard))
		mut task := app.read_from_clipboard_async()
		assert task.status() == .pending
		assert (task.clipboard_result() or { panic(err) }).len == 0
		app.platform.resolve(task.id, ClipboardReply{ items: [gpuiplatform.clipboard_string_with_metadata('read', 'm')] }) or { panic(err) }
		assert task.status() == .complete
		results := task.clipboard_result() or { panic(err) }
		assert results.len == 1 && results[0].items[0].entries.len == 1
		requests := app.platform.take_requests()
		mut found := false
		for index in 0 .. requests.len {
			if requests[index].operation == .write_clipboard {
				assert requests[index].clipboard[0].entries.len == 2
				found = true
			}
		}
		assert found
		return 0
	})
}

fn test_launch_waits_for_native_callback() {
	platform := new_platform(PlatformSnapshot{})
	application := with_platform(platform.clone())
	handle := run_embedded_owned(application, new_owned_app_callback(CallbackCapture{}, unsafe { static_app_dispatch(launch_test_callback) }))
	assert handle.update(fn (mut app App) int { return app.logs.len }) == 0
	mut requests := platform.take_requests()
	for requests.len > 0 {
		mut request := requests.pop_left()
		if request.operation == .run {
			launch_request(mut request) or { panic(err) }
			assert request.launch_context.len == 0
		}
	}
	assert handle.update(fn (mut app App) int { return app.logs.len }) == 1
}

fn resource_lifetime_scope() WeakResource {
	owner := new_resource(500, unsafe { static_resource_release(count_release) })
	other := owner.clone()
	weak := owner.downgrade()
	assert owner.core.strong_count() == 2
	assert other.core.strong_count() == 2
	return weak
}

fn test_resource_final_release_and_weak_upgrade() {
	weak := resource_lifetime_scope()
	assert gpuiapp_releases[500] == 1
	assert weak.upgrade().len == 0
}

fn task_result_drop_scope(platform &PlatformHost) {
	mut task := platform.submit(PlatformRequest{ operation: .prevent_idle_sleep })
	platform.resolve(task.id, ActivityReply{ guard: new_resource(6001, unsafe { static_resource_release(count_release) }) }) or { panic(err) }
	assert task.status() == .complete && task.poll() == .complete
	assert (gpuiapp_releases[6001] or { 0 }) == 0
	task.drop()
	assert gpuiapp_releases[6001] == 1
}

fn task_result_take_scope(platform &PlatformHost) {
	mut task := platform.submit(PlatformRequest{ operation: .prevent_idle_sleep })
	platform.resolve(task.id, ActivityReply{ guard: new_resource(6002, unsafe { static_resource_release(count_release) }) }) or { panic(err) }
	mut results := task.take_result() or { panic(err) }
	assert results.len == 1
	if _ := task.take_result() {
		assert false, 'output must move out exactly once'
	}
	task.drop()
	assert (gpuiapp_releases[6002] or { 0 }) == 0
	results.clear()
	assert gpuiapp_releases[6002] == 1
}

fn test_completed_task_releases_payload_with_platform_alive() {
	platform := new_platform(PlatformSnapshot{})
	task_result_drop_scope(&platform)
	task_result_take_scope(&platform)
	assert platform.take_requests().len == 0
	assert gpuiapp_releases[6001] == 1 && gpuiapp_releases[6002] == 1
}

fn cancelled_async(mut _ CallbackCapture, mut _ AsyncApp) Value { return IntValue{ value: 1 } }

fn test_cancelled_task_releases_callback_while_host_holds_request() {
	with_fixture_app(fn (mut app App) int {
		mut task := app.spawn_owned(new_owned_async_callback(CallbackCapture{ resources: [new_resource(6003, unsafe { static_resource_release(count_release) })] }, unsafe { static_async_dispatch(cancelled_async) }))
		mut requests := app.platform.take_requests()
		assert requests.len > 0
		task.drop()
		assert gpuiapp_releases[6003] == 1
		for requests.len > 0 {
			mut request := requests.pop_left()
			if request.operation == .spawn_foreground {
				if _ := run_scheduled_request(mut request) {
					assert false, 'cancelled callback must not run'
				}
			}
		}
		return 0
	})
	assert gpuiapp_releases[6003] == 1
}

fn guard_lifetime_scope() AppRef {
	cell := new_app(new_platform(PlatformSnapshot{}), new_resource(6004, unsafe { static_resource_release(count_release) }), new_resource(6005, unsafe { static_resource_release(count_release) }))
	return cell.borrow('retained-owner') or { panic(err) }
}

fn test_owning_borrow_guard_keeps_app_alive_after_original_cell_drops() {
	mut guard := guard_lifetime_scope()
	assert (gpuiapp_releases[6004] or { 0 }) == 0
	assert guard.read(fn (app &App) int { return app.pending_updates }) == 0
	guard.drop()
	assert gpuiapp_releases[6004] == 1 && gpuiapp_releases[6005] == 1
}

fn effect_notify_callback(mut _ CallbackCapture, event &ObserverEvent, _ &[]Value, mut app App) bool {
	app.logs << 'notify'
	if app.logs.len == 1 { app.notify(event.entity_id) }
	return true
}

fn launch_test_callback(mut _ CallbackCapture, mut app App) { app.logs << 'launched' }

fn release_between_effects(mut _ CallbackCapture, mut value Value, mut app App) {
	assert value is ResourceValue
	app.logs << 'released'
}

fn drop_entity_capture(mut capture CallbackCapture, mut app App) {
	capture.values.clear()
	app.logs << 'dropped handle'
}

fn after_release_effect(mut _ CallbackCapture, mut app App) {
	assert app.logs == ['dropped handle', 'released']
	assert gpuiapp_releases[7001] == 1 && gpuiapp_releases[7002] == 1
	app.logs << 'next effect'
}

fn queue_release_between_effects(mut app App) {
	entity := app.new_entity('owned', fn (_ &Entity, mut _ App) Value {
		return ResourceValue{ type_id: 'owned', resource: new_resource(7001, unsafe { static_resource_release(count_release) }) }
	})
	mut subscription := app.observe_release_owned(&entity, new_owned_release_callback(CallbackCapture{ resources: [new_resource(7002, unsafe { static_resource_release(count_release) })] }, unsafe { static_release_dispatch(release_between_effects) }))
	subscription.detach()
	app.defer_owned(new_owned_app_callback(CallbackCapture{ values: [CallbackValue(entity.clone())], ids: [entity.id] }, unsafe { static_app_dispatch(drop_entity_capture) }))
	app.defer_owned(new_owned_app_callback(CallbackCapture{}, unsafe { static_app_dispatch(after_release_effect) }))
}

fn test_flush_releases_entities_between_queued_effects() {
	with_fixture_app(fn (mut app App) int {
		queue_release_between_effects(mut app)
		app.flush_effects()
		assert app.logs == ['dropped handle', 'released', 'next effect']
		return 0
	})
}

fn never_called_observer(mut _ CallbackCapture, _ &ObserverEvent, _ &[]Value, mut _ App) bool {
	assert false, 'cancelled subscription invoked'
	return false
}

fn test_observer_subscription_drops_capture_before_app() {
	with_fixture_app(fn (mut app App) int {
		entity := app.new_entity('i64', fn (_ &Entity, mut _ App) Value { return IntValue{} })
		mut subscription := app.observe_owned(&entity, new_owned_observer_callback(CallbackCapture{ resources: [new_resource(7003, unsafe { static_resource_release(count_release) })] }, unsafe { static_observer_dispatch(never_called_observer) }))
		app.flush_effects()
		subscription.drop()
		assert gpuiapp_releases[7003] == 1
		app.notify(entity.id)
		app.flush_effects()
		return 0
	})
	assert gpuiapp_releases[7003] == 1
}

fn remove_owned_global_scope(mut app App) {
	app.set_global(ResourceValue{ type_id: 'owned-global', resource: new_resource(7004, unsafe { static_resource_release(count_release) }) })
	key := 'owned-global'
	removed := app.remove_global(&key)
	assert removed.values.len == 1
	assert !app.has_global(&key)
	assert (gpuiapp_releases[7004] or { 0 }) == 0
}

fn test_removed_global_output_owns_and_drops_value() {
	with_fixture_app(fn (mut app App) int {
		remove_owned_global_scope(mut app)
		assert gpuiapp_releases[7004] == 1
		return 0
	})
}
