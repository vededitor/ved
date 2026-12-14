// SPDX-License-Identifier: GPL-3.0-or-later
// Owning suspension states for text_diff_view.rs.
module textdiffview

import sync.arc

struct OpenCapture implements Drop {
mut:
	source_editor    arc.Arc[NativeHandle]
	source_buffer    arc.Arc[NativeHandle]
	clipboard_buffer arc.Arc[NativeHandle]
	diff             arc.Arc[NativeHandle]
	workspace        arc.Weak[NativeHandle]
	selection        AnchorRange
}

@[markused]
fn (mut capture OpenCapture) drop() {
	capture.source_editor.drop()
	capture.source_buffer.drop()
	capture.clipboard_buffer.drop()
	capture.diff.drop()
	capture.workspace.drop()
}

@[noinit]
pub struct OpenTask implements Drop {
mut:
	captures []OpenCapture
	updates  []DiffUpdateTask
	results  []arc.Arc[NativeHandle]
	done     bool
	dropped  bool
}

pub fn (mut task OpenTask) poll(mut host Host) !bool {
	if task.dropped { return error('diff open task has been dropped') }
	if task.done { return true }
	if task.updates.len == 0 {
		capture := &task.captures[0]
		task.updates << update_diff_buffer(&capture.diff, &capture.source_buffer, &capture.clipboard_buffer)
	}
	if !task.updates[0].poll(mut host) { return false }
	mut update := task.updates.pop()
	update.drop()
	mut capture := task.captures.pop()
	defer { capture.drop() }
	task.done = true
	mut workspace := capture.workspace.upgrade() or { return error('workspace is closed') }
	defer { workspace.drop() }
	range := host.anchor_range_to_points(capture.source_buffer.get().id, capture.selection)
	project := host.workspace_project(workspace.get().id)
	identity := host.allocate_view_identity()
	view := new_text_diff_view(capture.clipboard_buffer.clone(), capture.source_editor.clone(),
		capture.source_buffer.clone(), range, capture.diff.clone(), project, workspace.clone(),
		&identity, mut host)
	host.install_view(identity.get(), view)
	host.add_to_active_pane(workspace.get().id, identity.clone(), true, true)
	task.results << identity
	return true
}

pub fn (mut task OpenTask) take_result() !arc.Arc[NativeHandle] {
	if !task.done || task.results.len != 1 { return error('diff view is not available') }
	return task.results.pop()
}

@[markused]
fn (mut task OpenTask) drop() {
	if task.dropped { return }
	task.dropped = true
	for task.updates.len > 0 {
		mut update := task.updates.pop()
		update.drop()
	}
	for task.captures.len > 0 {
		mut capture := task.captures.pop()
		capture.drop()
	}
	release_handles(mut task.results)
	unsafe {
		task.updates.free()
		task.captures.free()
		task.results.free()
	}
}

@[noinit]
pub struct DiffUpdateTask implements Drop {
mut:
	entities   []arc.Arc[NativeHandle]
	snapshots  []arc.Arc[NativeHandle]
	base_texts []arc.Arc[string]
	waits      []arc.Arc[NativeHandle]
	done       bool
	dropped    bool
}

pub fn update_diff_buffer(diff &arc.Arc[NativeHandle], source_buffer &arc.Arc[NativeHandle], clipboard_buffer &arc.Arc[NativeHandle]) DiffUpdateTask {
	return DiffUpdateTask{ entities: [diff.clone(), source_buffer.clone(), clipboard_buffer.clone()] }
}

pub fn (mut task DiffUpdateTask) poll(mut host Host) bool {
	if task.done || task.dropped { return true }
	if task.waits.len == 0 {
		source_snapshot := host.snapshot(task.entities[1].get().id)
		base_snapshot := host.snapshot(task.entities[2].get().id)
		base_text := arc.new(host.snapshot_text(base_snapshot.get().id))
		wait := host.start_diff_update(task.entities[0].get().id, source_snapshot.clone(),
			base_snapshot.clone(), base_text.clone())
		task.snapshots << source_snapshot
		task.snapshots << base_snapshot
		task.base_texts << base_text
		task.waits << wait
	}
	mut result := host.poll_diff_update(task.waits[0].get().id)
	if !result.ready { return false }
	assert result.updates.len == 1
	host.set_diff_snapshot(task.entities[0].get().id, result.updates.pop())
	task.done = true
	task.release_captures()
	return true
}

fn (mut task DiffUpdateTask) release_captures() {
	release_handles(mut task.waits)
	release_handles(mut task.snapshots)
	for task.base_texts.len > 0 {
		mut text := task.base_texts.pop()
		text.drop()
	}
	release_handles(mut task.entities)
}

@[markused]
fn (mut task DiffUpdateTask) drop() {
	if task.dropped { return }
	task.dropped = true
	task.release_captures()
	unsafe {
		task.entities.free()
		task.snapshots.free()
		task.base_texts.free()
		task.waits.free()
	}
}

struct RecalculateCapture implements Drop {
mut:
	diff      arc.Arc[NativeHandle]
	source    arc.Arc[NativeHandle]
	clipboard arc.Arc[NativeHandle]
	receiver  arc.Arc[NativeHandle]
}

@[markused]
fn (mut capture RecalculateCapture) drop() {
	capture.diff.drop()
	capture.source.drop()
	capture.clipboard.drop()
	capture.receiver.drop()
}

enum RecalculatePhase {
	receiving
	debouncing
	updating
	done
}

@[noinit]
pub struct RecalculateTask implements Drop {
mut:
	captures []RecalculateCapture
	timers   []arc.Arc[NativeHandle]
	updates  []DiffUpdateTask
	phase    RecalculatePhase
	dropped  bool
}

pub fn (mut task RecalculateTask) poll(mut host Host) bool {
	if task.dropped { return true }
	for {
		match task.phase {
			.receiving {
				match host.poll_buffer_changes(task.captures[0].receiver.get().id) {
					.pending { return false }
					.closed {
						task.phase = .done
						task.release_captures()
						return true
					}
					.changed {
						task.timers << host.start_timer(recalculate_diff_debounce_ms)
						task.phase = .debouncing
					}
				}
			}
			.debouncing {
				// select_biased! polls the timer first, even if a watch event is ready.
				if host.poll_timer(task.timers[0].get().id) {
					release_handles(mut task.timers)
					host.log(.trace, 'start recalculating')
					capture := &task.captures[0]
					task.updates << update_diff_buffer(&capture.diff, &capture.source, &capture.clipboard)
					task.phase = .updating
					continue
				}
				match host.poll_buffer_changes(task.captures[0].receiver.get().id) {
					.pending { return false }
					.changed, .closed {
						// The source ignores the inner recv result and restarts the timer.
						// Requeue before yielding so the replacement timer is polled even
						// when receiving the ready watch value registered no wakeup.
						release_handles(mut task.timers)
						task.timers << host.start_timer(recalculate_diff_debounce_ms)
						host.wake_current_task()
						return false
					}
				}
			}
			.updating {
				if !task.updates[0].poll(mut host) { return false }
				mut update := task.updates.pop()
				update.drop()
				host.log(.trace, 'finish recalculating')
				task.phase = .receiving
			}
			.done { return true }
		}
	}
	return true
}

fn (mut task RecalculateTask) release_captures() {
	release_handles(mut task.timers)
	for task.updates.len > 0 {
		mut update := task.updates.pop()
		update.drop()
	}
	for task.captures.len > 0 {
		mut capture := task.captures.pop()
		capture.drop()
	}
}

@[markused]
fn (mut task RecalculateTask) drop() {
	if task.dropped { return }
	task.dropped = true
	task.release_captures()
	unsafe {
		task.captures.free()
		task.timers.free()
		task.updates.free()
	}
}
