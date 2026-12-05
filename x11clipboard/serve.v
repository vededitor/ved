// SPDX-License-Identifier: Apache-2.0 OR MIT
module x11clipboard

import sync.arc

fn (inner &Inner) handle_selection_request(event &Event) ! {
	kind := inner.kind_of(event.selection) or {
		inner.log(.warning, 'Received a selection request to a selection other than the CLIPBOARD, PRIMARY or SECONDARY. This is unexpected.')
		return
	}
	index := inner.selection_of(kind)
	h := inner.host.get()
	mut success := false
	if event.target == inner.atoms.targets {
		inner.log(.trace, 'Handling TARGETS, dst property is ${inner.atom_name(event.property)}')
		mut targets := [inner.atoms.targets, inner.atoms.save_targets]
		rlock inner.data {
			if inner.data.selections[index].present {
				for data in inner.data.selections[index].data {
					targets << data.format
					if data.format == inner.atoms.utf8_string {
						targets << inner.atoms.utf8_mime_0
						targets << inner.atoms.utf8_mime_1
					}
				}
			}
			h.api.change_property32(&h.native, &inner.server.connection, event.requestor, event.property, inner.atoms.atom, &targets) or { return into_unknown(err) }
			h.api.flush(&h.native, &inner.server.connection) or { return into_unknown(err) }
		}
		success = true
	} else {
		inner.log(.trace, 'Handling request for (probably) the clipboard contents.')
		rlock inner.data {
			if inner.data.selections[index].present {
				for data in inner.data.selections[index].data {
					if data.format == event.target {
						h.api.change_property8(&h.native, &inner.server.connection, event.requestor, event.property, event.target, &data.bytes) or { return into_unknown(err) }
						h.api.flush(&h.native, &inner.server.connection) or { return into_unknown(err) }
						success = true
						break
					}
				}
			}
		}
	}
	property := if success { event.property } else { u32(0) }
	h.api.send_selection_notify(&h.native, &inner.server.connection, Event{ kind: .selection_notify, requestor: event.requestor, selection: event.selection, target: event.target, property: property, sequence: event.sequence, time: event.time }) or { return into_unknown(err) }
	h.api.flush(&h.native, &inner.server.connection) or { return into_unknown(err) }
}

fn (inner &Inner) ask_clipboard_manager_to_request_our_data() ! {
	if inner.server.win_id == 0 {
		inner.log(.error, "The server's window id was 0. This is unexpected")
		return
	}
	if !inner.is_owner(.clipboard)! { return }
	rlock inner.data {
		if !inner.data.selections[int(ClipboardKind.clipboard)].present { return }
	}
	h := inner.host.get()
	mut epoch := u64(0)
	lock inner.data {
		inner.log(.trace, 'Sending the data to the clipboard manager')
		epoch = h.api.condition_epoch(&h.native, &inner.handover_signal)
		h.api.convert_selection(&h.native, &inner.server.connection, inner.server.win_id, inner.atoms.clipboard_manager, inner.atoms.save_targets, inner.atoms.arboard_clipboard, 0) or { return into_unknown(err) }
		h.api.flush(&h.native, &inner.server.connection) or { return into_unknown(err) }
		inner.data.handover = .in_progress
	}
	result := h.api.wait_condition(&h.native, &inner.handover_signal, epoch, WaitConfig{ kind: .until, deadline_ms: h.api.now_ms(&h.native) + 100 })
	rlock inner.data {
		if inner.data.handover == .finished { return }
	}
	if result == .timed_out {
		inner.log(.warning, 'Could not hand the clipboard contents over to the clipboard manager. The request timed out.')
		return
	}
	return unknown("The handover was not finished and the condvar didn't time out, yet the condvar wait ended. This should be unreachable.")
}

pub struct ServerTask implements Owned, Drop {
mut:
	contexts []arc.Arc[Inner]
	written  bool
	notified bool
	stopped  bool
}

fn new_server_task(context arc.Arc[Inner]) ServerTask { return ServerTask{ contexts: [context] } }

pub fn (mut task ServerTask) drop() {
	if task.stopped { return }
	task.stopped = true
	for task.contexts.len > 0 {
		mut owner := task.contexts.pop()
		inner := owner.get()
		lock inner.data {
			inner.data.stopped = true
		}
		owner.drop()
	}
	task.contexts = []arc.Arc[Inner]{}
}

fn handover_finished(inner &Inner) {
	inner.log(.trace, 'Finishing clipboard manager handover.')
	lock inner.data {
		inner.data.handover = .finished
	}
	h := inner.host.get()
	h.api.notify_all(&h.native, &inner.handover_signal)
}

// The executor drives this same event loop on its dedicated Clipboard thread.
pub fn serve_requests(task ServerTask) ! {
	mut owned := task
	defer { owned.drop() }
	if owned.contexts.len == 0 { return }
	inner := owned.contexts[0].get()
	inner.log(.trace, 'Started serve requests thread.')
	for {
		h := inner.host.get()
		event := h.api.wait_event(&h.native, &inner.server.connection) or { return into_unknown(err) }
		if !owned.step(event)! { return }
	}
}

// One event is exposed for deterministic native adapters; it has the exact loop body.
pub fn (mut task ServerTask) step(event Event) !bool {
	if task.contexts.len == 0 { return false }
	inner := task.contexts[0].get()
	h := inner.host.get()
	match event.kind {
		.destroy_notify {
			inner.log(.trace, 'Clipboard server window is being destroyed x_x')
			return false
		}
		.selection_clear {
			inner.log(.trace, 'Somebody else owns the clipboard now')
			if kind := inner.kind_of(event.selection) {
				index := inner.selection_of(kind)
				lock inner.data {
					inner.data.selections[index].data = []ClipboardData{}
					inner.data.selections[index].present = false
					h.api.notify_all(&h.native, &inner.changes[index])
				}
			}
		}
		.selection_request {
			inner.log(.trace, 'SelectionRequest - selection is: ${inner.atom_name(event.selection)}, target is ${inner.atom_name(event.target)}')
			inner.handle_selection_request(&event) or { return into_unknown(err) }
			mut finish := false
			rlock inner.data {
				if inner.data.handover == .in_progress && event.target != inner.atoms.targets {
					inner.log(.trace, 'The contents were written to the clipboard manager.')
					task.written = true
					finish = task.notified
				}
			}
			if finish { handover_finished(inner) }
		}
		.selection_notify {
			if event.selection != inner.atoms.clipboard_manager {
				inner.log(.error, 'Received a `SelectionNotify` from a selection other than the CLIPBOARD_MANAGER. This is unexpected in this thread.')
				return true
			}
			mut finish := false
			rlock inner.data {
				if inner.data.handover == .in_progress {
					inner.log(.trace, "The clipboard manager indicated that it's done requesting the contents from us.")
					task.notified = true
					finish = task.written
				}
			}
			if finish { handover_finished(inner) }
		}
		else {}
	}
	return true
}

// The thread entry point retains the logging adapter while serve_requests consumes
// its Arc; it does not add a fourth Inner owner that would alter last-client Drop.
pub fn run_server(task ServerTask) {
	if task.contexts.len == 0 {
		drop_owned(task)
		return
	}
	mut host := task.contexts[0].get().host.clone()
	defer { host.drop() }
	serve_requests(task) or {
		h := host.get()
		message := 'Worker thread errored with: ${err.msg()}'
		h.api.log(&h.native, .error, &message)
	}
}
