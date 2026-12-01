// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

fn detach(host &Host, task Task, log_errors bool) {
	ticket := spawn_task(host, task)
	command(host, Command{ kind: .detach_task, target: ticket.id, natives: [clone_native(&ticket)], flag: log_errors })
}

fn save_editor(editor &Editor) {
	if editor.project.len == 0 { return }
	reply := create(&editor.host, CreateRequest{
		kind:       .save_editor
		target:     editor.entity.id
		natives:    [
			clone_native(&editor.entity),
			clone_native(&editor.project[0]),
		]
		flag:       true
		other_flag: false
		third_flag: false
	})
	detach(&editor.host, Task{ kind: .save_only, receivers: reply.natives.clone(), host: editor.host.clone() }, true)
}

pub fn save_buffers_for_ranges_if_needed(editor &Editor, ranges &AnchorRanges) Task {
	snapshot := editor_snapshot(editor)
	mut ids := []u64{}
	for range in ranges.values {
		reply := query(&editor.host, Query{ kind: .buffer_ids_for_range, target: snapshot.owner.id, anchor_range: range })
		for id in reply.ids { if id !in ids { ids << id } }
	}
	mut buffers := Natives{}
	for id in ids {
		for info in snapshot.buffers {
			if info.id == id && info.has_file && info.file_exists && info.dirty {
				mut present := false
				for value in buffers.values {
					if value.id == info.owner.id {
						present = true
						break
					}
				}
				if !present { buffers.values << clone_native(&info.owner) }
				break
			}
		}
	}
	if editor.project.len == 0 { return Task{ kind: .ready, host: editor.host.clone() } }
	mut entity_ids := []u64{}
	for value in buffers.values { entity_ids << value.id }
	ordered := query(&editor.host, Query{ kind: .hash_order, ids: entity_ids.clone(), text: 'Entity<Buffer>/HashSet' })
	mut owners := Natives{ values: [clone_native(&editor.project[0])] }
	for id in ordered.ids {
		for value in buffers.values {
			if value.id == id {
				owners.values << clone_native(&value)
				break
			}
		}
	}
	reply := create(&editor.host, CreateRequest{ kind: .save_buffers, natives: owners.values.clone(), flag: true, other_flag: false, third_flag: false })
	return Task{ kind: .save_only, receivers: reply.natives.clone(), host: editor.host.clone() }
}

pub fn toggle_staged_selected_diff_hunks(mut editor Editor) {
	snapshot := editor_snapshot(editor)
	ranges := AnchorRanges{ values: snapshot.disjoint.clone() }
	save := save_buffers_for_ranges_if_needed(editor, &ranges)
	detach(&editor.host, Task{ kind: .toggle_stage, weak_editor: [weak_editor(editor)], ranges: ranges.values.clone(), receivers: save.receivers.clone(), host: editor.host.clone(), message: save.message.clone() }, true)
}

pub fn stage_or_unstage_diff_hunks(mut editor Editor, stage bool, ranges AnchorRanges) {
	save := save_buffers_for_ranges_if_needed(editor, &ranges)
	detach(&editor.host, Task{ kind: .stage, weak_editor: [weak_editor(editor)], ranges: ranges.values.clone(), receivers: save.receivers.clone(), host: editor.host.clone(), stage: stage, message: save.message.clone() }, true)
}

pub fn stage_and_next(mut editor Editor) { do_stage_or_unstage_and_next(mut editor, true) }

pub fn unstage_and_next(mut editor Editor) { do_stage_or_unstage_and_next(mut editor, false) }

pub fn do_stage_or_unstage_and_next(mut editor Editor, stage bool) {
	snapshot := editor_snapshot(editor)
	ranges := AnchorRanges{ values: snapshot.disjoint.clone() }
	mut has_selection := false
	for range in ranges.values {
		if !equal_anchor(range.start, range.end) {
			has_selection = true
			break
		}
	}
	stage_or_unstage_diff_hunks(mut editor, stage, AnchorRanges{ values: ranges.values.clone() })
	if has_selection { return }
	after := editor_snapshot(editor)
	go_to_hunk_before_or_after_position(editor, &after, after.newest_cursor, true, !after.all_expanded)
}

pub fn get_permalink_to_line(editor &Editor) Task {
	snapshot := editor_snapshot(editor)
	if !snapshot.has_newest_selection {
		return failed_task(&editor.host, 'failed to determine buffer and selection')
	}
	selection := snapshot.newest_selection
	spans := query(&editor.host, Query{ kind: .range_to_buffers, target: snapshot.owner.id, points: selection.points })
	if spans.spans.len == 0 {
		return failed_task(&editor.host, 'failed to determine buffer and selection')
	}
	index := if selection.reversed { 0 } else { spans.spans.len - 1 }
	span := &spans.spans[index]
	selected := query(&editor.host, Query{ kind: .buffer_for_id, target: editor.buffer.id, auxiliary: span.remote_id })
	if selected.natives.len == 0 {
		return failed_task(&editor.host, 'failed to determine buffer and selection')
	}
	diff := query(&editor.host, Query{ kind: .diff_for_buffer, target: editor.buffer.id, auxiliary: span.remote_id })
	mut rows := RowRange{ start: span.points.start.row, end: span.points.end.row }
	if diff.natives.len > 0 {
		start := query(&editor.host, Query{ kind: .base_point, target: diff.natives[0].id, natives: [clone_native(&span.buffer)], point: span.points.start })
		end := query(&editor.host, Query{ kind: .base_point, target: diff.natives[0].id, natives: [clone_native(&span.buffer)], point: span.points.end })
		rows = RowRange{ start: start.point.row, end: end.point.row }
	}
	if editor.project.len == 0 { return failed_task(&editor.host, 'editor does not have project') }
	reply := create(&editor.host, CreateRequest{
		kind:    .get_permalink
		natives: [
			clone_native(&editor.project[0]),
			clone_native(&selected.natives[0]),
		]
		rows:    rows
	})
	return Task{ kind: .save_only, receivers: reply.natives.clone(), host: editor.host.clone() }
}

fn failed_task(host &Host, message string) Task {
	return Task{ kind: .ready, message: message.clone(), host: host.clone() }
}

pub fn copy_permalink_to_line(editor &Editor) {
	task := get_permalink_to_line(editor)
	detach(&editor.host, Task{ kind: .permalink_copy, receivers: task.receivers.clone(), message: task.message.clone(), captures: editor.workspace.clone(), host: editor.host.clone() }, false)
}

pub fn open_permalink_to_line(editor &Editor) {
	task := get_permalink_to_line(editor)
	detach(&editor.host, Task{ kind: .permalink_open, receivers: task.receivers.clone(), message: task.message.clone(), captures: editor.workspace.clone(), host: editor.host.clone() }, false)
}

pub fn update_uncommitted_diff_for_buffer(editor &Editor, project &Native, buffers Buffers) Task {
	mut tasks := Natives{}
	// The caller chooses both the project and the buffer iterator. Borrowing the
	// editor does not authorize replacing that iterator with all editor buffers.
	for buffer in buffers.values {
		file := query(&editor.host, Query{ kind: .buffer_project_file, target: buffer.id })
		if !file.flag { continue }
		reply := create(&editor.host, CreateRequest{
			kind:    .open_display_diff
			natives: [clone_native(project), clone_native(&buffer)]
			target:  project.id
		})
		assert reply.natives.len == 1
		tasks.values << clone_native(&reply.natives[0])
	}
	return Task{ kind: .uncommitted_diff, strong_editor: [editor_owner(editor)], captures: [clone_native(&editor.buffer)], receivers: tasks.values.clone(), host: editor.host.clone() }
}

fn try_command(host &Host, value Command) bool {
	host.command(host.owner.id, &value) or { return false }
	return true
}

fn finish_permalink(task &Task, result &PollReply) {
	if result.kind == .ready {
		kind := if task.kind == .permalink_copy {
			CommandKind.clipboard
		} else {
			CommandKind.open_url
		}
		try_command(&task.host, Command{ kind: kind, text: result.text.clone() })
		return
	}
	log_error(&task.host, result.message.clone())
	verb := if task.kind == .permalink_copy { 'copy' } else { 'open' }
	message := 'Failed to ${verb} permalink to line: ${result.message}'
	if task.captures.len > 0 {
		unique := if task.kind == .permalink_copy {
			'CopyPermalinkToLine'
		} else {
			'OpenPermalinkToLine'
		}
		try_command(&task.host, Command{ kind: .toast, target: task.captures[0].id, text: message.clone(), secondary_text: unique.clone() })
	}
}

// Poll every child on the same executor turn, retaining completed values until
// the join is complete. Failure of one display diff does not cancel siblings.
fn poll_uncommitted(mut task Task) PollReply {
	if task.joined.len == 0 {
		for _ in task.receivers { task.joined << PollReply{ kind: .pending } }
	}
	mut all_done := true
	for i in 0 .. task.receivers.len {
		if !task.receivers[i].valid { continue }
		reply := receiver_poll(&task.host, &task.receivers[i])
		if reply.kind == .pending {
			all_done = false
			continue
		}
		task.joined[i] = reply.clone()
		task.receivers[i] = Native{}
	}
	if !all_done { return PollReply{ kind: .pending } }
	for reply in task.joined {
		if reply.kind == .ready {
			for value in reply.natives { task.results << clone_native(&value) }
		}
	}
	assert task.strong_editor.len == 1 && task.captures.len == 1
	core := task.strong_editor[0].core[0].get()
	lock core.state {
		if core.state.values[0].renderer.len == 0 {
			// One buffer update runs even when flattening all results yields no diffs.
			command(&task.host, Command{ kind: .add_diff, target: task.captures[0].id, natives: task.results.clone() })
		}
	}
	return complete_task(mut task, PollReply{ kind: .ready })
}

fn poll_receivers(mut task Task) PollReply {
	if task.message.len > 0 { return PollReply{ kind: .failed, message: task.message.clone() } }
	if task.receivers.len == 0 { return PollReply{ kind: .ready } }
	assert task.receivers.len == 1
	return receiver_poll(&task.host, &task.receivers[0])
}

fn prepare_timer(mut task Task) {
	if task.phase != 0 { return }
	if task.kind in [.hide_popover, .inline_delay] || (task.kind == .show_popover && !task.ignore_timeout) {
		timer := create(&task.host, CreateRequest{ kind: .timer, number: task.delay_ms })
		assert timer.natives.len == 1
		task.receivers = timer.natives.clone()
	}
	task.phase = 1
}

pub fn poll_task(mut task Task) PollReply {
	if task.phase == 0xffffffff { return PollReply{ kind: .ready } }
	if task.kind == .uncommitted_diff { return poll_uncommitted(mut task) }
	prepare_timer(mut task)
	result := poll_receivers(mut task)
	if result.kind == .pending { return result.clone() }
	if task.kind in [.permalink_copy, .permalink_open] {
		finish_permalink(task, &result)
		return complete_task(mut task, PollReply{ kind: .ready })
	}
	if result.kind == .failed { return complete_task(mut task, result.clone()) }
	if task.kind in [.ready, .save_only] { return complete_task(mut task, result.clone()) }
	assert task.weak_editor.len == 1
	targets := upgrade_editor(&task.weak_editor[0])
	if targets.values.len == 0 {
		if task.kind == .inline_delay {
			log_error(&task.host, 'entity has been released')
			return complete_task(mut task, PollReply{ kind: .ready })
		}
		if task.kind in [.hide_popover, .show_popover] {
			return complete_task(mut task, PollReply{ kind: .ready })
		}
		return complete_task(mut task, PollReply{ kind: .failed, message: 'entity has been released' })
	}
	core := targets.values[0].core[0].get()
	lock core.state {
		if task.kind == .hide_popover {
			core.state.values[0].popover.clear()
			notify(&core.state.values[0])
		} else if task.kind == .show_popover {
			finish_show_popover(mut core.state.values[0], task)
		} else if task.kind == .inline_delay {
			core.state.values[0].show_inline_blame = true
			notify(&core.state.values[0])
		} else {
			snapshot := editor_snapshot(&core.state.values[0])
			hunks := diff_hunks_in_ranges(&core.state.values[0], &snapshot, AnchorRanges{ values: task.ranges.clone() })
			if task.kind == .toggle_stage {
				apply_toggle(mut core.state.values[0], hunks)
			} else {
				apply_stage_or_unstage(mut core.state.values[0], task.stage, hunks)
			}
		}
	}
	return complete_task(mut task, PollReply{ kind: .ready })
}

fn complete_task(mut task Task, result PollReply) PollReply {
	task.phase = 0xffffffff
	release_task(mut task)
	return result.clone()
}
