// SPDX-License-Identifier: Apache-2.0
module main

import modules.gpui.gpuiapp

__global (
	released = map[u64]int{}
)

fn release_native(id u64) { released[id] = (released[id] or { 0 }) + 1 }

fn launch(mut capture gpuiapp.CallbackCapture, mut app gpuiapp.App) {
	assert capture.resources[0].id == 1
	app.set_global(gpuiapp.IntValue{ value: 42 })
}

fn run_async(mut capture gpuiapp.CallbackCapture, mut _ gpuiapp.AsyncApp) gpuiapp.Value {
	assert capture.resources[0].id == 2
	return gpuiapp.IntValue{ value: 7 }
}

fn schedule(mut app gpuiapp.App) gpuiapp.Task {
	return app.spawn_owned(gpuiapp.new_owned_async_callback(gpuiapp.CallbackCapture{
		resources: [gpuiapp.new_resource(2, unsafe { gpuiapp.static_resource_release(release_native) })]
	}, unsafe { gpuiapp.static_async_dispatch(run_async) }))
}

fn read_launch(mut app gpuiapp.App) int {
	key := 'i64'
	return app.read_global(&key, fn (value &gpuiapp.Value, _ &gpuiapp.App) int {
		if value is gpuiapp.IntValue { return int(value.value) }
		return -1
	})
}

fn main() {
	// This host deliberately implements only a deterministic launch/executor
	// fixture. A native adapter must execute the corresponding real operations.
	platform := gpuiapp.new_platform(gpuiapp.PlatformSnapshot{})
	application := gpuiapp.with_platform(platform.clone())
	handle := gpuiapp.run_embedded_owned(application, gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{
		resources: [gpuiapp.new_resource(1, unsafe { gpuiapp.static_resource_release(release_native) })]
	}, unsafe { gpuiapp.static_app_dispatch(launch) }))
	mut requests := platform.take_requests()
	for requests.len > 0 {
		mut request := requests.pop_left()
		if request.operation == .run {
			gpuiapp.launch_request(mut request) or { panic(err) }
		} else {
			platform.complete(request.id)
		}
	}
	assert handle.update(read_launch) == 42
	assert released[1] == 1
	mut task := handle.update(schedule)
	assert task.poll() == .pending
	requests = platform.take_requests()
	for requests.len > 0 {
		mut request := requests.pop_left()
		if request.operation == .spawn_foreground {
			gpuiapp.run_scheduled_request(mut request) or { panic(err) }
		} else {
			platform.complete(request.id)
		}
	}
	assert task.poll() == .complete
	mut values := task.take_async_result() or { panic(err) }
	assert values.len == 1
	assert released[2] == 1
	values.clear()
	println('GPUI app: delayed launch, shared state, owned callback captures and one-shot task output passed.')
}
