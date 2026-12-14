// SPDX-License-Identifier: Apache-2.0
// Imported-module ownership control: keep the App and cancellation tokens alive
// while checking that each discarded callback environment releases immediately.
module main

import modules.gpui.gpuiapp

__global (
	releases = map[u64]int{}
)

fn released(id u64) { releases[id] = (releases[id] or { 0 }) + 1 }

fn release_count(id u64) int { return releases[id] or { 0 } }

fn ignore_release(_ u64) {}

fn record(mut capture gpuiapp.CallbackCapture, mut app gpuiapp.App) {
	app.logs << capture.resources[0].id.str()
}

fn finish_observer(mut capture gpuiapp.CallbackCapture, _ &gpuiapp.ObserverEvent, _ &[]gpuiapp.Value, mut app gpuiapp.App) bool {
	record(mut capture, mut app)
	return false
}

fn once_scope(mut app gpuiapp.App) {
	callback := gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{ resources: [gpuiapp.new_resource(9201, unsafe { gpuiapp.static_resource_release(released) })] }, unsafe { gpuiapp.static_app_dispatch(record) })
	token := callback.owner.clone()
	gpuiapp.invoke_app_callback_once(callback, mut app)
	assert release_count(9201) == 1
	assert !token.is_active()
}

fn record_scope(mut app gpuiapp.App) gpuiapp.CallbackOwner {
	callback := gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{ resources: [gpuiapp.new_resource(9202, unsafe { gpuiapp.static_resource_release(released) })] }, unsafe { gpuiapp.static_app_dispatch(record) })
	callback.invoke(mut app)
	assert release_count(9202) == 0
	return callback.owner.clone()
}

fn scheduled_resource(mut capture gpuiapp.CallbackCapture, mut _ gpuiapp.AsyncApp) gpuiapp.Value {
	return gpuiapp.ResourceValue{ type_id: 'result', resource: capture.resources.pop() }
}

fn take_output(mut task gpuiapp.Task) {
	values := task.take_async_result() or { panic(err) }
	assert values.len == 1 && values[0].type_key() == 'result'
}

fn run_callbacks(mut app gpuiapp.App) int {
	once_scope(mut app)
	token := record_scope(mut app)
	assert release_count(9202) == 1 && !token.is_active()
	observer := gpuiapp.new_owned_observer_callback(gpuiapp.CallbackCapture{ resources: [gpuiapp.new_resource(9203, unsafe { gpuiapp.static_resource_release(released) })] }, unsafe { gpuiapp.static_observer_dispatch(finish_observer) })
	assert !observer.invoke(&gpuiapp.ObserverEvent{}, &[]gpuiapp.Value{}, mut app)
	assert release_count(9203) == 1
	cancelled := gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{ resources: [gpuiapp.new_resource(9204, unsafe { gpuiapp.static_resource_release(released) })] }, unsafe { gpuiapp.static_app_dispatch(record) })
	cancelled.owner.cancel()
	assert release_count(9204) == 1
	cancelled.invoke(mut app)
	assert app.logs == ['9201', '9202', '9203']
	app.start_update()
	app.defer_owned(gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{
		resources: [gpuiapp.new_resource(9205, unsafe { gpuiapp.static_resource_release(released) })]
	}, unsafe { gpuiapp.static_app_dispatch(record) }))
	assert release_count(9205) == 0
	app.finish_update()
	assert release_count(9205) == 1
	assert app.logs == ['9201', '9202', '9203', '9205']
	mut task := app.spawn_owned(gpuiapp.new_owned_async_callback(gpuiapp.CallbackCapture{
		resources: [gpuiapp.new_resource(9206, unsafe { gpuiapp.static_resource_release(released) })]
	}, unsafe { gpuiapp.static_async_dispatch(scheduled_resource) }))
	mut requests := app.platform.take_requests()
	mut ran := false
	for requests.len > 0 {
		mut request := requests.pop_left()
		if request.id == task.id {
			gpuiapp.run_scheduled_request(mut request) or { panic(err) }
			ran = true
		}
	}
	assert ran && release_count(9206) == 0
	take_output(mut task)
	assert release_count(9206) == 1
	if _ := task.take_async_result() {
		assert false, 'result cannot be taken twice'
	}

	return 0
}

fn main() {
	cell := gpuiapp.new_app(gpuiapp.new_platform(gpuiapp.PlatformSnapshot{}), gpuiapp.new_resource(0, unsafe { gpuiapp.static_resource_release(ignore_release) }), gpuiapp.new_resource(0, unsafe { gpuiapp.static_resource_release(ignore_release) }))
	borrow := cell.borrow_mut('imported callback lifetime example')
	assert borrow.update(run_callbacks) == 0
	for id in [u64(9201), 9202, 9203, 9204, 9205, 9206] {
		assert release_count(id) == 1
	}
	println('gpuiapp: callback invocation, cancellation and replacement owners released once while App remains alive')
}
