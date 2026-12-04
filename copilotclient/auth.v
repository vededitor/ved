// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import sync.arc

pub fn sign_in(owner &arc.Arc[copilotclient.ClientCell]) !ClientTask {
	cell := owner.get()
	{
		guard := cell.borrow_mut()
		if guard.data.server[0].kind != .running {
			drop_owned(guard)
			return ClientTask{ shared: ready_task("copilot hasn't started yet") }
		}
		if guard.data.server[0].running[0].sign_in.kind == .authorized {
			drop_owned(guard)
			return ClientTask{ shared: ready_task('') }
		}
		if guard.data.server[0].running[0].sign_in.kind == .signing_in {
			task := guard.data.server[0].running[0].sign_in.tasks[0].clone()
			drop_owned(guard)
			cell.host.notify(cell.id)
			return ClientTask{ shared: task }
		}
		drop_owned(guard)
	}
	server := lsp_owner(cell, false)!
	task := schedule(owner, JobData{ kind: .sign_in, resources: [server], timeout_ms: cell.host.settings().request_timeout_ms })!
	{
		mut guard := cell.borrow_mut()
		guard.data.server[0].running[0].sign_in = SignInState{ kind: .signing_in, tasks: [task.clone()] }
		drop_owned(guard)
	}
	cell.host.notify(cell.id)
	return ClientTask{ shared: task }
}

pub fn sign_out(owner &arc.Arc[copilotclient.ClientCell]) !ClientTask {
	update_sign_in_status(owner, NativeSignInStatus{ kind: .not_signed_in })
	cell := owner.get()
	if server := lsp_owner(cell, false) {
		return ClientTask{ shared: schedule(owner, JobData{ kind: .sign_out, resources: [server], timeout_ms: cell.host.settings().request_timeout_ms })! }
	}
	guard := cell.borrow_mut()
	disabled := guard.data.server[0].kind == .disabled
	drop_owned(guard)
	return ClientTask{ shared: ready_task(if disabled { '' } else { "copilot hasn't started yet" }) }
}

pub fn update_sign_in_status(owner &arc.Arc[copilotclient.ClientCell], status NativeSignInStatus) {
	cell := owner.get()
	mut live := []arc.Arc[copilotclient.Resource]{}
	defer { drop_owned(live) }
	mut authorize := false
	mut emit := false
	mut event := Event.signed_out
	{
		mut guard := cell.borrow_mut()
		mut retained := []TrackedBuffer{}
		for guard.data.buffers.len > 0 {
			tracked := guard.data.buffers.pop()
			if buffer := tracked.weak.upgrade() {
				live << buffer
				retained << tracked
			} else {
				drop_owned(tracked)
			}
		}
		guard.data.buffers = retained
		if guard.data.server[0].kind != .running {
			drop_owned(guard)
			return
		}
		authorize = (status.kind == .ok && status.user.present) || status.kind in [
			.maybe_ok,
			.already_signed_in,
		]
		if authorize {
			guard.data.server[0].running[0].sign_in = SignInState{ kind: .authorized }
			emit = true
			event = .signed_in
		} else if status.kind == .not_authorized {
			guard.data.server[0].running[0].sign_in = SignInState{ kind: .unauthorized }
		} else {
			if guard.data.server[0].running[0].sign_in.kind != .signed_out {
				guard.data.server[0].running[0].sign_in = SignInState{ kind: .signed_out, awaiting_signing_in: false }
			}
			emit = true
		}
		drop_owned(guard)
	}
	if emit { cell.host.emit(cell.id, event) }
	apply_status_to_buffers(owner, &live, authorize)
	cell.host.notify(cell.id)
}

fn apply_status_to_buffers(owner &arc.Arc[copilotclient.ClientCell], buffers &[]arc.Arc[copilotclient.Resource], authorize bool) {
	for buffer in buffers {
		if authorize {
			register_buffer(owner, buffer) or {
				message := err.msg()
				owner.get().host.log(&message)
			}
		} else {
			unregister_buffer(owner, buffer.get().id)
		}
	}
}
