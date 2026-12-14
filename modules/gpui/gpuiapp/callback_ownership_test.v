// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals
module gpuiapp

__global (
	callback_release_counts     = map[u64]int{}
	callback_cancel_during_call = []CallbackOwner{}
)

fn callback_count_release(id u64) {
	callback_release_counts[id] = (callback_release_counts[id] or { 0 }) + 1
}

fn callback_release_count(id u64) int {
	return callback_release_counts[id] or { 0 }
}

fn callback_fixture(callback fn (mut App) int) {
	cell := new_app(new_platform(PlatformSnapshot{}), new_resource(0, unsafe { static_resource_release(no_release) }), new_resource(0, unsafe { static_resource_release(no_release) }))
	borrow := cell.borrow_mut(@FILE_LINE)
	assert borrow.update(callback) == 0
}

fn record_capture(mut capture CallbackCapture, mut app App) {
	capture.ids[0]++
	assert capture.resources.len == 1
	app.logs << '${capture.resources[0].id}:${capture.ids[0]}'
}

fn record_observer(mut capture CallbackCapture, event &ObserverEvent, _ &[]Value, mut app App) bool {
	record_capture(mut capture, mut app)
	assert event.entity_id == 42
	return capture.ids[0] < 2
}

fn callback_container_scope(mut app App) CallbackOwner {
	callback := new_owned_app_callback(CallbackCapture{
		resources: [new_resource(8101, unsafe { static_resource_release(callback_count_release) })]
		ids:       [u64(0)]
	}, unsafe { static_app_dispatch(record_capture) })
	callback.invoke(mut app)
	callback.invoke(mut app)
	assert callback_release_count(8101) == 0
	return callback.owner.clone()
}

fn test_callback_container_drop_cancels_even_with_external_owner() {
	callback_fixture(fn (mut app App) int {
		token := callback_container_scope(mut app)
		assert !token.is_active()
		assert callback_release_count(8101) == 1
		assert app.logs == ['8101:1', '8101:2']
		token.cancel()
		assert callback_release_count(8101) == 1
		return 0
	})
	assert callback_release_count(8101) == 1
}

fn test_callback_cancellation_releases_capture_before_app_or_record_drop() {
	callback_fixture(fn (mut app App) int {
		callback := new_owned_app_callback(CallbackCapture{
			resources: [new_resource(8102, unsafe { static_resource_release(callback_count_release) })]
			ids:       [u64(0)]
		}, unsafe { static_app_dispatch(record_capture) })
		token := callback.owner.clone()
		assert token.is_active()
		token.cancel()
		assert callback_release_count(8102) == 1
		callback.invoke(mut app)
		assert app.logs.len == 0
		assert !callback.owner.is_active()
		return 0
	})
	assert callback_release_count(8102) == 1
}

fn test_observer_return_false_drops_mutated_capture_once() {
	callback_fixture(fn (mut app App) int {
		callback := new_owned_observer_callback(CallbackCapture{
			resources: [new_resource(8103, unsafe { static_resource_release(callback_count_release) })]
			ids:       [u64(0)]
		}, unsafe { static_observer_dispatch(record_observer) })
		assert callback.invoke(&ObserverEvent{ entity_id: 42 }, &[]Value{}, mut app)
		assert callback_release_count(8103) == 0
		assert !callback.invoke(&ObserverEvent{ entity_id: 42 }, &[]Value{}, mut app)
		assert callback_release_count(8103) == 1
		assert !callback.invoke(&ObserverEvent{ entity_id: 42 }, &[]Value{}, mut app)
		assert app.logs == ['8103:1', '8103:2']
		return 0
	})
	assert callback_release_count(8103) == 1
}

fn cancel_running_capture(mut capture CallbackCapture, mut app App) {
	assert capture.resources[0].id == 8104
	callback_cancel_during_call[0].cancel()
	assert callback_release_count(8104) == 0
	assert !callback_cancel_during_call[0].is_active()
	app.logs << 'cancelled while capture is borrowed by invocation'
}

fn test_cancellation_during_invocation_releases_on_return() {
	callback_fixture(fn (mut app App) int {
		callback := new_owned_app_callback(CallbackCapture{
			resources: [new_resource(8104, unsafe { static_resource_release(callback_count_release) })]
		}, unsafe { static_app_dispatch(cancel_running_capture) })
		callback_cancel_during_call << callback.owner.clone()
		callback.invoke(mut app)
		assert callback_release_count(8104) == 1
		callback.invoke(mut app)
		assert app.logs.len == 1
		callback_cancel_during_call.clear()
		return 0
	})
	assert callback_release_count(8104) == 1
}

fn test_consuming_callback_drops_capture_before_return_to_caller() {
	callback_fixture(fn (mut app App) int {
		callback := new_owned_app_callback(CallbackCapture{
			resources: [new_resource(8105, unsafe { static_resource_release(callback_count_release) })]
			ids:       [u64(0)]
		}, unsafe { static_app_dispatch(record_capture) })
		token := callback.owner.clone()
		invoke_app_callback_once(callback, mut app)
		assert callback_release_count(8105) == 1
		assert !token.is_active()
		assert app.logs == ['8105:1']
		return 0
	})
	assert callback_release_count(8105) == 1
}

fn return_captured_value(mut capture CallbackCapture, mut _ AsyncApp) Value {
	assert capture.resources.len == 2
	return ResourceValue{ type_id: 'CapturedResource', resource: capture.resources.pop() }
}

fn callback_result_scope(mut app App) {
	callback := new_owned_async_callback(CallbackCapture{
		resources: [
			new_resource(8107, unsafe { static_resource_release(callback_count_release) }),
			new_resource(8106, unsafe { static_resource_release(callback_count_release) }),
		]
	}, unsafe { static_async_dispatch(return_captured_value) })
	mut context := app.to_async()
	output := invoke_async_callback_once(callback, mut context)
	assert callback_release_count(8107) == 1
	assert callback_release_count(8106) == 0
	assert output.values.len == 1 && output.values[0].type_key() == 'CapturedResource'
}

fn test_callback_output_transfers_owned_value_without_retaining_environment() {
	callback_fixture(fn (mut app App) int {
		callback_result_scope(mut app)
		assert callback_release_count(8106) == 1
		assert callback_release_count(8107) == 1
		return 0
	})
}

fn test_callback_cancelled_while_taken_is_never_restored() {
	owner := new_callback_owner(CallbackCapture{ resources: [new_resource(8108, unsafe { static_resource_release(callback_count_release) })] })
	mut first := take_callback_capture(&owner, false)
	assert first.len == 1
	assert take_callback_capture(&owner, false).len == 0
	owner.cancel()
	assert callback_release_count(8108) == 0
	restore_callback_capture(&owner, first.pop())
	assert callback_release_count(8108) == 1
	assert take_callback_capture(&owner, false).len == 0
}

fn test_closed_capture_values_release_owned_resource_on_cancellation() {
	owner := new_callback_owner(CallbackCapture{
		values: [CallbackValue(ResourceValue{
			type_id:  'external state'
			resource: new_resource(8109, unsafe { static_resource_release(callback_count_release) })
		})]
	})
	owner.cancel()
	assert callback_release_count(8109) == 1
	assert !owner.is_active()
}

fn keep_registered_capture(mut capture CallbackCapture, event &ObserverEvent, _ &[]Value, mut app App) bool {
	capture.ids[0]++
	app.logs << 'entity:${event.entity_id}:${capture.ids[0]}'
	return true
}

fn registered_observer_scope(entity &Entity, mut app App) {
	subscription := app.observe_owned(entity, new_owned_observer_callback(CallbackCapture{
		resources: [new_resource(8110, unsafe { static_resource_release(callback_count_release) })]
		ids:       [u64(0)]
	}, unsafe { static_observer_dispatch(keep_registered_capture) }))
	app.flush_effects()
	app.notify(entity.id)
	app.flush_effects()
	assert callback_release_count(8110) == 0
	assert subscription.active.load() == 1
}

fn test_registered_subscription_releases_capture_before_registry_cleanup() {
	callback_fixture(fn (mut app App) int {
		entity := app.new_entity('i64', fn (_ &Entity, mut _ App) Value { return IntValue{} })
		registered_observer_scope(&entity, mut app)
		assert callback_release_count(8110) == 1
		count := app.logs.len
		app.notify(entity.id)
		app.flush_effects()
		assert app.logs.len == count
		return 0
	})
}

fn test_deferred_registration_runs_and_releases_environment() {
	callback_fixture(fn (mut app App) int {
		app.start_update()
		app.defer_owned(new_owned_app_callback(CallbackCapture{
			resources: [new_resource(8111, unsafe { static_resource_release(callback_count_release) })]
			ids:       [u64(0)]
		}, unsafe { static_app_dispatch(record_capture) }))
		assert callback_release_count(8111) == 0
		app.finish_update()
		assert callback_release_count(8111) == 1
		assert app.logs == ['8111:1']
		return 0
	})
}

fn owned_glyph(mut capture CallbackCapture, _ &[]MissingGlyph, mut app App) {
	app.logs << 'glyph:${capture.resources[0].id}'
}

fn test_glyph_replacement_cancels_old_capture_while_old_subscription_lives() {
	callback_fixture(fn (mut app App) int {
		first := app.on_missing_glyphs_owned(new_owned_glyph_callback(CallbackCapture{
			resources: [new_resource(8112, unsafe { static_resource_release(callback_count_release) })]
		}, unsafe { static_glyph_dispatch(owned_glyph) }))
		second := app.on_missing_glyphs_owned(new_owned_glyph_callback(CallbackCapture{
			resources: [new_resource(8113, unsafe { static_resource_release(callback_count_release) })]
		}, unsafe { static_glyph_dispatch(owned_glyph) }))
		assert callback_release_count(8112) == 1
		assert callback_release_count(8113) == 0
		assert first.id != second.id
		app.invoke_missing_glyphs(&[MissingGlyph{ grapheme: 'x' }])
		assert app.logs == ['glyph:8113']
		return 0
	})
	assert callback_release_count(8112) == 1
	assert callback_release_count(8113) == 1
}

fn scheduled_value(mut capture CallbackCapture, mut _ AsyncApp) Value {
	return IntValue{ value: i64(capture.resources[0].id) }
}

fn scheduled_cancel_scope(mut app App) u64 {
	task := app.spawn_owned(new_owned_async_callback(CallbackCapture{
		resources: [new_resource(8114, unsafe { static_resource_release(callback_count_release) })]
	}, unsafe { static_async_dispatch(scheduled_value) }))
	assert callback_release_count(8114) == 0
	return task.id
}

fn test_dropped_task_cancels_capture_and_retires_queued_request() {
	callback_fixture(fn (mut app App) int {
		id := scheduled_cancel_scope(mut app)
		assert callback_release_count(8114) == 1
		mut requests := app.platform.take_requests()
		mut found := false
		for requests.len > 0 {
			mut request := requests.pop_left()
			if request.id == id {
				found = true
				if _ := run_scheduled_request(mut request) {
					assert false, 'cancelled task must not run'
				}
			}
		}
		assert !found, 'cancelled task request must be retired'
		return 0
	})
}

fn scheduled_resource(mut capture CallbackCapture, mut _ AsyncApp) Value {
	return ResourceValue{ type_id: 'scheduled resource', resource: capture.resources.pop() }
}

fn take_scheduled_resource(mut task Task) {
	values := task.take_async_result() or { panic(err) }
	assert values.len == 1 && values[0].type_key() == 'scheduled resource'
	assert callback_release_count(8115) == 0
}

fn test_scheduled_owned_callback_moves_result_into_task_slot_once() {
	callback_fixture(fn (mut app App) int {
		mut task := app.spawn_owned(new_owned_async_callback(CallbackCapture{
			resources: [new_resource(8115, unsafe { static_resource_release(callback_count_release) })]
		}, unsafe { static_async_dispatch(scheduled_resource) }))
		mut requests := app.platform.take_requests()
		mut ran := false
		for requests.len > 0 {
			mut request := requests.pop_left()
			if request.id == task.id {
				run_scheduled_request(mut request) or { panic(err) }
				ran = true
			}
		}
		assert ran && task.status() == .complete
		assert callback_release_count(8115) == 0
		take_scheduled_resource(mut task)
		assert callback_release_count(8115) == 1
		if _ := task.take_async_result() {
			assert false, 'result must move only once'
		}
		return 0
	})
}

fn visible_tooltip(mut capture CallbackCapture, _ Bounds, mut _ Window, mut app App) bool {
	app.logs << 'tooltip:${capture.resources[0].id}'
	return true
}

fn cloned_tooltip(mut app App) AnyTooltip {
	view := app.new_entity('i64', fn (_ &Entity, mut _ App) Value { return IntValue{} })
	tooltip := new_tooltip(view, Point{}, new_owned_tooltip_callback(CallbackCapture{
		resources: [new_resource(8116, unsafe { static_resource_release(callback_count_release) })]
	}, unsafe { static_tooltip_dispatch(visible_tooltip) }))
	return tooltip.clone()
}

fn use_cloned_tooltip(mut app App) {
	tooltip := cloned_tooltip(mut app)
	assert callback_release_count(8116) == 0
	mut window := Window{}
	assert tooltip.check_visible(Bounds{}, mut window, mut app)
	assert callback_release_count(8116) == 0
}

fn test_cloned_tooltip_keeps_shared_callback_until_last_tooltip_drops() {
	callback_fixture(fn (mut app App) int {
		use_cloned_tooltip(mut app)
		assert callback_release_count(8116) == 1
		assert app.logs == ['tooltip:8116']
		return 0
	})
}
