// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc

pub fn new_app(platform PlatformHost, asset_source Resource, http_client Resource) AppCell {
	$if !ownership ? {
		$compile_error('gpuiapp requires V -ownership')
	}
	snapshot := platform.snapshot()
	assert snapshot.main_thread, 'must construct App on main thread'
	state := App{
		platform:               platform
		asset_source_resource:  asset_source.clone()
		svg_renderer_resource:  asset_source
		http_client_resource:   http_client
		text_system_resource:   new_resource(1, unsafe { static_resource_release(no_release) })
		background:             new_resource(2, unsafe { static_resource_release(no_release) })
		foreground:             new_resource(3, unsafe { static_resource_release(no_release) })
		keyboard_layout_name:   snapshot.keyboard_layout.clone()
		keyboard_mapper_name:   snapshot.keyboard_mapper.clone()
		cached_power:           snapshot.power
		synced_animation_epoch: snapshot.timestamp
		displays_by_id:         read_displays(&snapshot.displays)
		missing_glyph_callback: new_missing_glyph_slot()
		profiler_enabled:       snapshot.profiler_enabled
	}
	cell := AppCell{ core: arc.new(AppCore{ state: state, borrow_count: arc.new_atomic(0) }) }
	core := cell.core.get()
	lock core.state {
		core.state.app_weak << cell.core.downgrade()
		core.state.platform.command(.init_text_system)
		core.state.platform.command(.init_menus)
		core.state.set_global(SystemWindowTabControllerValue{ controller: new_tab_controller() })
		if core.state.profiler_enabled {
			core.state.foreground_journal_id = core.state.platform.request(.profiler_install, [], [], [], false, 0).id
			core.state.platform.command(.profiler_observe_power)
		}
		core.state.platform.command(.register_callbacks)
	}
	return cell
}

pub fn with_platform(platform PlatformHost) Application {
	return Application{ cells: [new_app(platform, new_resource(0, unsafe { static_resource_release(no_release) }), new_resource(0, unsafe { static_resource_release(no_release) }))] }
}

pub fn new_inaccessible(platform PlatformHost) Application {
	application := with_platform(platform)
	mut borrow := application.cells[0].borrow_mut(@FILE_LINE)
	borrow.update(fn (mut app App) int {
		app.accessibility_force_disabled = true
		return 0
	})
	borrow.drop()
	return application
}

pub fn with_assets(application Application, assets Resource) Application {
	core := application.cells[0].core.get()
	lock core.state {
		core.state.asset_source_resource = assets.clone()
		core.state.svg_renderer_resource = assets
	}
	return application
}

pub fn with_restart_arguments(application Application, arguments []string) Application {
	core := application.cells[0].core.get()
	lock core.state {
		core.state.restart_arguments = arguments
	}
	return application
}

pub fn with_http_client(application Application, client Resource) Application {
	core := application.cells[0].core.get()
	lock core.state {
		core.state.http_client_resource = client
	}
	return application
}

pub fn with_quit_mode(application Application, mode QuitMode) Application {
	core := application.cells[0].core.get()
	lock core.state {
		core.state.quit_mode = mode
	}
	return application
}

pub fn with_windowing(application Application, request WindowingRequest) Application {
	core := application.cells[0].core.get()
	rlock core.state {
		core.state.platform.submit(PlatformRequest{ operation: .set_initial_windowing, windowing: [request] })
	}
	return application
}

// The platform owns its run loop. The embedder calls launch once its connection
// exists and retains ApplicationHandle for exactly the intended app lifetime.
@[unsafe]
pub fn run_embedded(application Application, on_finish_launching fn (mut App)) ApplicationHandle {
	mut incoming := application
	handle := ApplicationHandle{ cell: incoming.cells.pop() }
	core := handle.cell.core.get()
	rlock core.state {
		core.state.platform.submit(PlatformRequest{ operation: .run, launch_context: [handle.cell.clone()], launch_callback: on_finish_launching })
	}
	return handle
}

@[unsafe]
pub fn run(application Application, on_finish_launching fn (mut App)) ApplicationHandle {
	return run_embedded(application, on_finish_launching)
}

// The native run-loop adapter invokes this only when fully launched. Consuming
// the captured AppCell makes the launch callback one-shot and releases its owner.
pub fn launch_request(mut request PlatformRequest) ! {
	if request.operation != .run || request.launch_context.len != 1 {
		return error('launch callback is absent or already invoked')
	}
	cell := request.launch_context.pop()
	mut borrow := cell.borrow_mut(@FILE_LINE)
	core := borrow.core.get()
	lock core.state {
		core.state.displays_changed()
		$if gpui_hot_reload ? {
			core.state.platform.command(.hot_reload_init)
		}
		if request.owned_launch_callback.len > 0 {
			invoke_app_callback_once(request.owned_launch_callback.pop(), mut core.state)
		} else {
			request.launch_callback(mut core.state)
		}
	}
	borrow.drop()
	retire_request(&request)
	request.completion.clear()
}

pub fn (application &Application) background_executor() Resource {
	mut borrow := application.cells[0].borrow(@FILE_LINE) or { panic(err) }
	result := borrow.read(fn (app &App) Resource { return app.background.clone() })
	borrow.drop()
	return result
}

pub fn (application &Application) foreground_executor() Resource {
	mut borrow := application.cells[0].borrow(@FILE_LINE) or { panic(err) }
	result := borrow.read(fn (app &App) Resource { return app.foreground.clone() })
	borrow.drop()
	return result
}

pub fn (application &Application) text_system() Resource {
	mut borrow := application.cells[0].borrow(@FILE_LINE) or { panic(err) }
	result := borrow.read(fn (app &App) Resource { return app.text_system_resource.clone() })
	borrow.drop()
	return result
}

pub fn (application &Application) path_for_auxiliary_executable(name &string) !string {
	core := application.cells[0].core.get()
	rlock core.state {
		return core.state.path_for_auxiliary_executable(name)
	}
}

pub fn (mut app App) shutdown() {
	mut futures := []Task{}
	if app.hang_monitor_task.len > 0 {
		futures << app.platform.request(.flush_hang_monitor, [], [], [app.hang_monitor_task[0].id], false, 0)
	}
	mut observers := []QuitObserver{}
	for app.quit_observers.len > 0 { observers << app.quit_observers.pop_left() }
	for observers.len > 0 {
		mut pending := []QuitObserver{}
		pending << observers.pop_left()
		if pending[0].active.load() >= 0 {
			if pending[0].owned_callback.len > 0 {
				futures << pending[0].owned_callback[0].invoke(mut app)
			} else {
				futures << pending[0].callback(mut app)
			}
		}
		pending.clear()
	}
	app.windows_by_id.clear()
	app.window_handles.clear()
	app.flush_effects()
	app.quitting = true
	mut ids := []u64{}
	// The loop bounds validate each index; the address is borrowed only for this scalar read.
	for i in 0 .. futures.len { ids << task_id(unsafe { &futures[i] }) }
	if app.platform.snapshot().family == .wasm {
		app.platform.submit(PlatformRequest{ operation: .detach_tasks, ids: ids, task_owners: futures })
	} else {
		app.platform.request(.wait_shutdown, [], [], ids, false, shutdown_timeout_ms)
		if !app.platform.wait_for_tasks(&futures, shutdown_timeout_ms) {
			app.logs << 'timed out waiting on app_will_quit'
		}
	}
	app.quitting = false
}

pub fn (mut app App) restart() {
	app.invoke_observers(.restart, 0, '', ObserverEvent{})
	mut restart_args := []string{}
	for app.restart_path.len > 0 { restart_args << app.restart_path.pop_left() }
	for app.restart_arguments.len > 0 { restart_args << app.restart_arguments.pop_left() }
	app.platform.request(.restart, restart_args, [], [], false, 0)
}

pub fn (mut app App) start_hang_monitor(interval_ms i64, threshold_ms i64, frame_budget_ms i64) ! {
	if app.hang_monitor_task.len > 0 { return error('the hang monitor was started twice') }
	app.hang_monitor_task << app.platform.request(.start_hang_monitor, [], [], [
		u64(threshold_ms),
		u64(frame_budget_ms),
		app.foreground_journal_id,
	], false, interval_ms)
}

pub fn (app &App) prepare_spawn() AsyncApp {
	assert !app.quitting, "Can't spawn on main thread after on_app_quit"
	return app.to_async()
}

@[unsafe]
pub fn (app &App) spawn_value(callback fn (mut AsyncApp) Value) Task {
	context := app.prepare_spawn()
	return app.platform.submit(PlatformRequest{ operation: .spawn_foreground, async_context: [context], async_callback: callback })
}

@[unsafe]
pub fn (app &App) spawn_with_priority(priority Priority, callback fn (mut AsyncApp) Value) Task {
	context := app.prepare_spawn()
	return app.platform.submit(PlatformRequest{ operation: .spawn_priority, number: i64(priority), async_context: [context], async_callback: callback })
}

@[unsafe]
pub fn (app &App) background_spawn(callback fn (mut AsyncApp) Value) Task {
	return app.platform.submit(PlatformRequest{ operation: .spawn_background, async_context: [app.to_async()], async_callback: callback })
}

// The host invokes this continuation when its executor schedules the request.
pub fn run_scheduled_request(mut request PlatformRequest) ! {
	if request.async_context.len != 1 || request.completion.len != 1 {
		return error('request has no async continuation')
	}
	core := request.completion[0].core.get()
	rlock core.state {
		if core.state.status != .pending { return error('task is no longer pending') }
	}
	mut context := request.async_context.pop()
	mut output := if request.owned_async_callback.len > 0 {
		invoke_async_callback_once(request.owned_async_callback.pop(), mut context)
	} else {
		new_callback_output(request.async_callback(mut context))
	}
	lock core.state {
		if core.state.status == .pending {
			if output.values.len == 0 {
				core.state.status = .cancelled
			} else {
				for output.values.len > 0 { core.state.async_output << output.values.pop_left() }
				core.state.status = .complete
			}
		}
	}
	output.values.clear()
	retire_request(&request)
	request.completion.clear()
}

pub fn (_ GpuiMode) skip_drawing() bool { return false }

pub struct NullHttpClient {}

pub fn (_ &NullHttpClient) send(_ &[]u8) Task {
	return Task{ ready: true, error_message: 'No HttpClient available' }
}

pub fn (_ &NullHttpClient) user_agent() ?string { return none }

pub fn (_ &NullHttpClient) proxy() ?string { return none }
