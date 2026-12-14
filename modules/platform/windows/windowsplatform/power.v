module windowsplatform

pub struct PowerRequest implements Owned, Drop {
mut:
	backend  Environment
	handle   u64
	reason   []u16
	released bool
}

pub fn prevent_idle_sleep(environment &Environment, reason &string) !PowerRequest {
	mut wide_reason := nul_terminated(reason)
	handle := environment.owner.get().power_create(&environment.owner.get().resource, 0, 1, &wide_reason) or {
		return error('Failed to create a Windows power request: ${err.msg()}')
	}
	_ := environment.call(NativeCall{ op: .power_set_request, hwnd: handle, values: [u64(1)] }) or {
		log_power_call(environment, .close_handle, handle, 'Failed to close the Windows power request')
		return error('Failed to set the Windows power request: ${err.msg()}')
	}
	return PowerRequest{ backend: environment.clone(), handle: handle, reason: wide_reason }
}

@[markused]
fn (mut request PowerRequest) drop() {
	if request.released { return }
	request.released = true
	log_power_call(&request.backend, .power_clear_request, request.handle, 'Failed to clear the Windows power request')
	log_power_call(&request.backend, .close_handle, request.handle, 'Failed to close the Windows power request')
	// The native request retains this allocation until CloseHandle has returned.
	unsafe { request.reason.free() }
	request.reason = []u16{}
	request.backend.drop()
}

fn log_power_call(environment &Environment, op NativeOp, handle u64, context string) {
	_ := environment.call(NativeCall{ op: op, hwnd: handle, values: [u64(1)] }) or {
		environment.log(.error, '${context}: ${err.msg()}')
		return
	}
}

pub fn power_saving_status(setting &PowerSetting) ?bool {
	if !setting.present || !setting.guid_is_power_saving || setting.data_length != 4 { return none }
	if setting.data.len < 4 { return none }
	value := u32(setting.data[0]) | (u32(setting.data[1]) << 8) | (u32(setting.data[2]) << 16) | (u32(setting.data[3]) << 24)
	if value == 0 { return false }
	if value == 1 { return true }
	return none
}
