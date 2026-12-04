// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import sync.arc

fn registered_index(buffers &[]RegisteredBuffer, id u64) int {
	for index := 0; index < buffers.len; index++ { if buffers[index].id == id { return index } }
	return -1
}

fn take_registered(mut buffers []RegisteredBuffer, id u64) []RegisteredBuffer {
	mut found := []RegisteredBuffer{}
	mut retained := []RegisteredBuffer{}
	for buffers.len > 0 {
		value := buffers.pop()
		if value.id == id { found << value } else { retained << value }
	}
	for retained.len > 0 { buffers << retained.pop() }
	return found
}

pub fn register_buffer(owner &arc.Arc[copilotclient.ClientCell], buffer &arc.Arc[copilotclient.Resource]) ! {
	cell := owner.get()
	id := buffer.get().id
	{
		mut guard := cell.borrow_mut()
		mut tracked := false
		for i := 0; i < guard.data.buffers.len; i++ {
			if guard.data.buffers[i].id == id {
				tracked = true
				break
			}
		}
		if !tracked { guard.data.buffers << TrackedBuffer{ id: id, weak: buffer.downgrade() } }
		if guard.data.server[0].kind != .running || guard.data.server[0].running[0].sign_in.kind != .authorized {
			drop_owned(guard)
			return
		}
		if registered_index(&guard.data.server[0].running[0].registered, id) >= 0 {
			drop_owned(guard)
			return
		}
		drop_owned(guard)
	}
	uri := uri_for_buffer(buffer, &cell.host) or { return }
	info := cell.host.buffer_info(buffer.get())!
	language_id := id_for_language(&info.language_id)
	snapshot := cell.host.snapshot(buffer.get())!
	server := lsp_owner(cell, true)!
	defer { drop_owned(server) }
	cell.host.notify_lsp(server.get(), Notification{ kind: .did_open, uri: OptionalText{ present: true, value: uri.clone() }, language_id: language_id.clone(), version: 0, text: snapshot.text.clone() }) or {}
	subscriptions := [subscription(owner, .buffer_event, id)!,
		subscription(owner, .buffer_release, id)!]
	registered := RegisteredBuffer{ id: id, uri: uri, language_id: language_id, snapshot: snapshot, snapshot_version: 0, subscriptions: subscriptions, pending: [ClientTask{ shared: ready_task('') }] }
	{
		mut guard := cell.borrow_mut()
		if guard.data.server[0].kind == .running && guard.data.server[0].running[0].sign_in.kind == .authorized {
			guard.data.server[0].running[0].registered << registered
		}
		drop_owned(guard)
	}
}

pub fn report_changes(owner &arc.Arc[copilotclient.ClientCell], buffer &arc.Arc[copilotclient.Resource]) !ReportReceiver {
	mut output := []ReportReceiver{}
	report_changes_to(owner, buffer, mut output)!
	return output.pop()
}

fn report_changes_to(owner &arc.Arc[copilotclient.ClientCell], buffer &arc.Arc[copilotclient.Resource], mut output []ReportReceiver) ! {
	id := buffer.get().id
	version := owner.get().host.buffer_info(buffer.get())!.version
	mut previous := []ClientTask{}
	{
		mut guard := owner.get().borrow_mut()
		guard.data.server[0].as_running() or {
			drop_owned(guard)
			return err
		}
		index := registered_index(&guard.data.server[0].running[0].registered, id)
		if index < 0 {
			drop_owned(guard)
			return error('buffer not registered')
		}
		if guard.data.server[0].running[0].registered[index].snapshot.version == version {
			reported := ReportedSnapshot{ version: guard.data.server[0].running[0].registered[index].snapshot_version, snapshot: guard.data.server[0].running[0].registered[index].snapshot.clone() }
			drop_owned(guard)
			output << immediate_report(reported)
			return
		}
		if guard.data.server[0].running[0].registered[index].pending.len > 0 {
			previous << guard.data.server[0].running[0].registered[index].pending.pop()
		}
		drop_owned(guard)
	}
	task := schedule(owner, JobData{ kind: .report_changes, previous: previous, buffer_weaks: [buffer.downgrade()], buffer_id: id })!
	signal := task.lease.get().signal.clone()
	{
		mut guard := owner.get().borrow_mut()
		if guard.data.server[0].kind == .running {
			index := registered_index(&guard.data.server[0].running[0].registered, id)
			if index >= 0 {
				cancel_pending(mut guard.data.server[0].running[0].registered[index].pending)
				guard.data.server[0].running[0].registered[index].pending << ClientTask{ shared: task }
			}
		}
		drop_owned(guard)
	}
	output << ReportReceiver{ signal: signal }
}

fn point_difference(end Point, start Point) Point {
	return Point{ row: end.row - start.row, column: if end.row == start.row {
		end.column - start.column
	} else {
		end.column
	} }
}

fn point_add(start Point, delta Point) Point {
	return Point{ row: start.row + delta.row, column: if delta.row == 0 {
		start.column + delta.column
	} else {
		delta.column
	} }
}

fn (job &Job) report_changes() !TaskResult {
	if job.data.get().previous.len > 0 {
		await_completion(&job.data.get().previous[0], &job.host) or {}
	}
	job.checkpoint()!
	owner := job.target.upgrade() or { return TaskResult{ done: true } }
	mut old_version := u64(0)
	{
		guard := owner.get().borrow_mut()
		guard.data.server[0].as_authenticated() or {
			message := err.msg()
			drop_owned(guard)
			drop_owned(owner)
			job.host.log(&message)
			return TaskResult{ done: true }
		}
		index := registered_index(&guard.data.server[0].running[0].registered, job.data.get().buffer_id)
		if index < 0 {
			drop_owned(guard)
			drop_owned(owner)
			return TaskResult{ done: true }
		}
		old_version = guard.data.server[0].running[0].registered[index].snapshot.version
		drop_owned(guard)
	}
	drop_owned(owner)
	buffer := job.data.get().buffer_weaks[0].upgrade() or { return TaskResult{ done: true } }
	snapshot_owner := arc.new(job.host.snapshot(buffer.get())!)
	defer { drop_owned(snapshot_owner) }
	snapshot := snapshot_owner.get()
	drop_owned(buffer)
	job.checkpoint()!
	mut changes := []ContentChange{}
	for edit in job.host.edits_since(snapshot, old_version)! {
		if edit.new_start_offset < 0 || edit.new_end_offset < edit.new_start_offset || edit.new_end_offset > snapshot.text.len {
			return error('native edit range is outside its snapshot')
		}
		start := edit.new_start
		end := point_add(start, point_difference(edit.old_end, edit.old_start))
		changes << ContentChange{ range: PointRange{ start: start, end: end }, text: snapshot.text[edit.new_start_offset..edit.new_end_offset].clone() }
	}
	job.checkpoint()!
	receiver := job.target.upgrade() or { return TaskResult{ done: true } }
	defer { drop_owned(receiver) }
	mut servers := []arc.Arc[copilotclient.Resource]{}
	defer { drop_owned(servers) }
	mut notification_uri := ''
	mut notification_version := i32(0)
	mut reported := []ReportedSnapshot{}
	{
		mut guard := receiver.get().borrow_mut()
		guard.data.server[0].as_authenticated() or {
			message := err.msg()
			drop_owned(guard)
			job.host.log(&message)
			return TaskResult{ done: true }
		}
		index := registered_index(&guard.data.server[0].running[0].registered, job.data.get().buffer_id)
		if index < 0 {
			drop_owned(guard)
			return TaskResult{ done: true }
		}
		if changes.len > 0 {
			guard.data.server[0].running[0].registered[index].snapshot_version++
			guard.data.server[0].running[0].registered[index].snapshot = snapshot.clone()
			servers << guard.data.server[0].running[0].lsp.clone()
			notification_uri = guard.data.server[0].running[0].registered[index].uri.clone()
			notification_version = guard.data.server[0].running[0].registered[index].snapshot_version
		}
		reported << ReportedSnapshot{ version: guard.data.server[0].running[0].registered[index].snapshot_version, snapshot: guard.data.server[0].running[0].registered[index].snapshot.clone() }
		drop_owned(guard)
	}
	if servers.len > 0 {
		message := Notification{ kind: .did_change, uri: OptionalText{ present: true, value: notification_uri }, version: notification_version, changes: changes }
		job.host.notify_lsp(servers[0].get(), message) or {}
	}
	return TaskResult{ done: true, snapshots: reported }
}

pub fn handle_buffer_event(owner &arc.Arc[copilotclient.ClientCell], buffer arc.Arc[copilotclient.Resource], event BufferEvent) ! {
	defer { drop_owned(buffer) }
	id := buffer.get().id
	{
		guard := owner.get().borrow_mut()
		exists := guard.data.server[0].kind == .running && registered_index(&guard.data.server[0].running[0].registered, id) >= 0
		drop_owned(guard)
		if !exists { return }
	}
	if event == .edited {
		receiver := report_changes(owner, &buffer)!
		drop_owned(receiver)
		return
	}
	mut new_uri := ''
	mut new_language := ''
	if event in [.file_handle_changed, .language_changed] {
		info := owner.get().host.buffer_info(buffer.get())!
		new_language = id_for_language(&info.language_id)
		new_uri = uri_for_buffer(&buffer, &owner.get().host) or { return }
	}
	server := lsp_owner(owner.get(), false)!
	defer { drop_owned(server) }
	mut messages := []Notification{}
	{
		mut guard := owner.get().borrow_mut()
		index := registered_index(&guard.data.server[0].running[0].registered, id)
		if index < 0 {
			drop_owned(guard)
			return
		}
		if event == .saved {
			messages << Notification{ kind: .did_save, uri: OptionalText{ present: true, value: guard.data.server[0].running[0].registered[index].uri.clone() } }
		} else if event in [.file_handle_changed, .language_changed] {
			if new_uri != guard.data.server[0].running[0].registered[index].uri || new_language != guard.data.server[0].running[0].registered[index].language_id {
				messages << Notification{ kind: .did_close, uri: OptionalText{ present: true, value: guard.data.server[0].running[0].registered[index].uri.clone() } }
				guard.data.server[0].running[0].registered[index].uri = new_uri
				guard.data.server[0].running[0].registered[index].language_id = new_language
				messages << Notification{ kind: .did_open, uri: OptionalText{ present: true, value: guard.data.server[0].running[0].registered[index].uri.clone() }, language_id: guard.data.server[0].running[0].registered[index].language_id.clone(), version: guard.data.server[0].running[0].registered[index].snapshot_version, text: guard.data.server[0].running[0].registered[index].snapshot.text.clone() }
			}
		}
		drop_owned(guard)
	}
	// Pop from a reversed queue to preserve Close then Open order while moving.
	messages.reverse_in_place()
	for messages.len > 0 { owner.get().host.notify_lsp(server.get(), messages.pop()) or {} }
}

pub fn unregister_buffer(owner &arc.Arc[copilotclient.ClientCell], id u64) {
	server := lsp_owner(owner.get(), false) or { return }
	defer { drop_owned(server) }
	mut removed := []RegisteredBuffer{}
	{
		mut guard := owner.get().borrow_mut()
		removed = take_registered(mut guard.data.server[0].running[0].registered, id)
		drop_owned(guard)
	}
	if removed.len > 0 {
		owner.get().host.notify_lsp(server.get(), Notification{ kind: .did_close, uri: OptionalText{ present: true, value: removed[0].uri.clone() } }) or {}
	}
}

pub fn on_buffer_released(owner &arc.Arc[copilotclient.ClientCell], id u64) {
	{
		mut guard := owner.get().borrow_mut()
		mut retained := []TrackedBuffer{}
		for guard.data.buffers.len > 0 {
			tracked := guard.data.buffers.pop()
			if tracked.id != id { retained << tracked } else { drop_owned(tracked) }
		}
		guard.data.buffers = retained
		drop_owned(guard)
	}
	unregister_buffer(owner, id)
}
