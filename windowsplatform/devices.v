module windowsplatform

pub fn (platform &Platform) attach_gpu() ! {
	devices := platform.owner.get().backend.object(NativeCall{ op: .directx_new }) or { return error('Creating DirectX devices: ${err.msg()}') }
	mut guard := platform.owner.get().inner.owner.get().borrow_mut()
	mut old := []Object{}
	for guard.data.devices.len > 0 { old << guard.data.devices.pop() }
	guard.data.devices << devices
	drop_owned(guard)
	drop_owned(old)
	platform.begin_vsync_thread()
}

pub fn (platform &Platform) detach_gpu() {
	mut guard := platform.owner.get().borrow_mut()
	mut stops := []Flag{}
	for guard.data.stops.len > 0 { stops << guard.data.stops.pop() }
	drop_owned(guard)
	for index in 0 .. stops.len { stops[index].store(true) }
	// Do not join: the worker may be synchronously sending to the UI thread.
	mut inner := platform.owner.get().inner.owner.get().borrow_mut()
	mut old := []Object{}
	for inner.data.devices.len > 0 { old << inner.data.devices.pop() }
	drop_owned(inner)
	drop_owned(old)
}

pub fn (platform &Platform) begin_vsync_thread() {
	inner := platform.owner.get().inner.owner.get().borrow_mut()
	if inner.data.devices.len == 0 {
		drop_owned(inner)
		return
	}
	devices := inner.data.devices[0].clone()
	drop_owned(inner)
	stop := new_flag(false)
	mut guard := platform.owner.get().borrow_mut()
	guard.data.stops = [stop.clone()]
	drop_owned(guard)
	worker := VSyncWorker{
		devices:           [devices]
		stop:              stop
		windows:           platform.owner.get().windows.downgrade()
		invalidate:        platform.owner.get().invalidate.clone()
		platform_window:   platform.owner.get().handle
		validation_number: platform.owner.get().inner.owner.get().validation
		backend:           platform.owner.get().backend.clone()
	}
	platform.owner.get().backend.owner.get().spawn_vsync(&platform.owner.get().backend.owner.get().resource, worker) or { panic(err) }
}

fn recreate_devices(environment &Environment) !Object {
	return environment.object(NativeCall{ op: .directx_new }) or { return error('Failed to recreate new DirectX devices after device lost: ${err.msg()}') }
}

pub fn handle_gpu_device_lost(environment &Environment, mut devices []Object, platform_window u64, validation_number u64, windows &WeakWindows) ! {
	_ := environment.call(NativeCall{ op: .sleep_millis, values: [u64(350)] })!
	replacement := environment.owner.get().recover_devices(&environment.owner.get().resource, environment, recreate_devices)!
	old := devices.pop()
	devices << replacement
	drop_owned(old)
	environment.log(.info, 'DirectX devices successfully recreated.')
	environment.send(Message{ hwnd: platform_window, kind: .gpu_device_lost, wparam: validation_number, objects: [devices[0].clone()] })!
	if all := windows.upgrade() {
		defer { drop_owned(all) }
		mut current := all.owner.get().borrow_read()
		defer { drop_owned(current) }
		for index in 0 .. current.data.windows.len {
			environment.send(Message{ hwnd: current.data.windows[index].handle, kind: .gpu_device_lost, wparam: validation_number, objects: [devices[0].clone()] })!
		}
		current.drop()
		_ := environment.call(NativeCall{ op: .sleep_millis, values: [u64(200)] })!
		refreshed := all.owner.get().borrow_read()
		defer { drop_owned(refreshed) }
		for index in 0 .. refreshed.data.windows.len {
			environment.send(Message{ hwnd: refreshed.data.windows[index].handle, kind: .force_update_window, wparam: validation_number })!
		}
	}
}

pub fn (mut worker VSyncWorker) run() ! {
	provider := worker.backend.object(NativeCall{ op: .vsync_provider_new })!
	defer { drop_owned(provider) }
	for worker.step(&provider)! {
	}
}

pub fn (mut worker VSyncWorker) step(provider &Object) !bool {
	source := worker.backend.call(NativeCall{ op: .wait_vsync, objects: [provider.clone()] })!
	signal := worker.backend.call(NativeCall{ op: .capture_frame_signal })!
	if worker.stop.load() { return false }
	if check_device_lost(&worker.backend, &worker.devices[0]) || worker.invalidate.swap(false) {
		handle_gpu_device_lost(&worker.backend, mut worker.devices, worker.platform_window, worker.validation_number, &worker.windows) or { panic('Device lost: ${err.msg()}') }
	}
	all := worker.windows.upgrade() or { return false }
	defer { drop_owned(all) }
	windows := all.owner.get().borrow_read()
	defer { drop_owned(windows) }
	for index in 0 .. windows.data.windows.len {
		presentable := worker.backend.call(NativeCall{ op: .window_is_presentable, hwnd: windows.data.windows[index].handle })!.boolean
		if windows.data.windows[index].presentable.swap(presentable) != presentable {
			worker.backend.post(Message{ hwnd: windows.data.windows[index].handle, kind: .presentability_changed, wparam: worker.validation_number }) or { worker.backend.log(.error, err.msg()) }
		}
		if signal.present {
			if presentable {
				worker.backend.log_call(NativeCall{
					op:      .record_frame_signal
					objects: [windows.data.windows[index].frame_signal.clone()]
					values:  [
						signal.number,
						source.number,
					]
				})
			} else {
				worker.backend.log_call(NativeCall{ op: .take_frame_signal, objects: [windows.data.windows[index].frame_signal.clone()] })
			}
		}
		worker.backend.log_call(NativeCall{ op: .redraw_window, hwnd: windows.data.windows[index].handle, values: [u64(1)] })
	}
	return true
}

pub fn (worker &VSyncWorker) stopped() bool { return worker.stop.load() }

@[markused]
fn (mut worker VSyncWorker) drop() {
	if worker.released { return }
	worker.released = true
	for worker.devices.len > 0 { drop_owned(worker.devices.pop()) }
	unsafe { worker.devices.free() }
	worker.stop.drop()
	worker.windows.drop()
	worker.invalidate.drop()
	worker.backend.drop()
}
