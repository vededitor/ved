// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticsview

import modules.project.lsplogstore as native

fn compare_excerpts(snapshot &BufferSnapshot, a &ExcerptRange, b &ExcerptRange, mut host Host) int {
	aa := [a.context.start, a.context.end, a.primary.start, a.primary.end]
	bb := [b.context.start, b.context.end, b.primary.start, b.primary.end]
	for i in 0 .. aa.len {
		left := host.offset(snapshot, aa[i])
		right := host.offset(snapshot, bb[i])
		if left < right { return -1 }
		if left > right { return 1 }
	}
	return 1
}

fn (mut task Work) finish(message string) PollState {
	task.error_message = message
	task.done = true
	task.phase = .done
	task.requests = []native.Entity{}
	return .ready
}

fn (mut task Work) prepare(mut view DiagnosticsView, mut host Host) bool {
	snapshot := task.snapshot[0].clone()
	id := snapshot.buffer_id
	if existing := view.diagnostics[id] {
		if view.diagnostics_are_unchanged(&existing, &snapshot.diagnostics, &snapshot, mut host) {
			return false
		}
	}
	view.diagnostics[id] = snapshot.diagnostics.clone()
	mut groups := map[u64][]PointDiagnosticEntry{}
	for entry in snapshot.diagnostics {
		mut group := if old := groups[entry.diagnostic.group_id] {
			old.clone()
		} else {
			[]PointDiagnosticEntry{}
		}
		group << PointDiagnosticEntry{ range: PointRange{ start: host.point(&snapshot, entry.range.start), end: host.point(&snapshot, entry.range.end) }, diagnostic: entry.diagnostic.clone() }
		groups[entry.diagnostic.group_id] = group
	}
	for _, group in groups {
		mut minimum := Severity.hint
		for entry in group {
			if int(entry.diagnostic.severity) < int(minimum) { minimum = entry.diagnostic.severity }
		}
		if group.len == 0 || int(minimum) > int(task.max_severity) { continue }
		more := host.diagnostic_blocks(group.clone(), &snapshot, Toolbar{ view: task.view.clone() }, &task.project)
		for block in more { task.blocks << block.clone() }
	}
	mut dirty := true
	if existing := host.buffer_for_id(&view.multibuffer, id) {
		dirty = host.buffer_dirty(&existing)
	}
	if task.retain == .all || dirty {
		state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
		for excerpt in state.excerpts {
			if excerpt.buffer_id != id { continue }
			mut at := task.ranges.len
			for at > 0 && compare_excerpts(&snapshot, &excerpt.range, &task.ranges[at - 1], mut host) < 0 {
				at--
			}
			task.ranges.insert(at, excerpt.range)
		}
	}
	task.result_blocks = []BlockSlot{len: task.ranges.len}
	task.context_lines = host.context_lines()
	return true
}

fn (mut task Work) apply(mut view DiagnosticsView, mut host Host) {
	id := task.snapshot[0].buffer_id
	if ids := view.blocks[id] {
		host.remove_blocks(&view.editor, ids.clone())
		view.blocks.delete(id)
	}
	buffer := task.buffer[0].clone()
	snapshot := host.buffer_snapshot(&buffer)
	mut ranges := []PointExcerptRange{}
	for range in task.ranges {
		ranges << PointExcerptRange{ context: PointRange{ start: host.point(&snapshot, range.context.start), end: host.point(&snapshot, range.context.end) }, primary: PointRange{ start: host.point(&snapshot, range.primary.start), end: host.point(&snapshot, range.primary.end) } }
	}
	// TODO(cole): maybe should use the nonshrinking API?
	host.set_excerpt_ranges(&view.multibuffer, host.path_key(&buffer), buffer.clone(), &snapshot, ranges.clone())
	mut anchors := []MultiRange{}
	for range in ranges {
		start := host.anchor_in_multibuffer(&view.multibuffer, host.anchor(&snapshot, range.primary.start, .right)) or { continue }
		end := host.anchor_in_multibuffer(&view.multibuffer, host.anchor(&snapshot, range.primary.end, .left)) or { continue }
		anchors << MultiRange{ start: start, end: end }
	}
	if task.was_empty && anchors.len > 0 {
		_ := host.command(&view.editor, EditorCommand{ kind: .select_anchor_range, selection: MultiRange{ start: anchors[0].start, end: anchors[0].start } })
		state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
		if state.focus_is_focused { _ := host.command(&view.editor, EditorCommand{ kind: .focus }) }
	}
	assert anchors.len == task.result_blocks.len, 'zip_eq requires one anchor range per excerpt'
	mut editor_blocks := []EditorBlock{}
	for i, range in anchors {
		if task.result_blocks[i].blocks.len == 0 { continue }
		editor_blocks << EditorBlock{ placement: range.start, block: task.result_blocks[i].blocks[0].clone(), editor: view.editor.downgrade() }
	}
	ids := host.insert_blocks(&view.editor, editor_blocks)
	view.blocks[id] = ids
	host.notify()
}

pub fn (mut task Work) poll(mut view DiagnosticsView, mut host Host) PollState {
	if task.done { return .ready }
	mut owner := task.view.upgrade() or { return task.finish('diagnostics view was released') }
	defer { owner.release() }
	assert owner.id() == view.identity.id
	for {
		match task.phase {
			.start {
				if task.kind == .excerpts {
					if !task.prepare(mut view, mut host) { return task.finish('') }
					task.phase = .context
				} else {
					task.requests = [host.timer(if task.kind == .summary {
						diagnostics_summary_update_debounce
					} else {
						diagnostics_update_debounce
					})]
					task.phase = .debounce
				}
			}
			.debounce {
				result := host.poll_native(&task.requests[0])
				if result.state == .pending { return .pending }
				if result.error_message.len > 0 { return task.finish(result.error_message.clone()) }
				task.requests = []native.Entity{}
				if task.kind == .summary {
					view.update_diagnostic_summary(mut host)
					return task.finish('')
				}
				task.phase = .open_buffer
			}
			.open_buffer {
				if task.requests.len > 0 {
					mut result := host.poll_native(&task.requests[0])
					if result.state == .pending { return .pending }
					task.requests = []native.Entity{}
					if result.error_message.len > 0 {
						host.log_error(result.error_message.clone())
					} else {
						assert result.owners.len == 1, 'open_buffer must return a buffer'
						buffer := result.owners.pop()
						state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
						retain := if state.editor_contains_focused || state.focus_contains_focused {
							RetainExcerpts.all
						} else {
							RetainExcerpts.dirty
						}
						task.nested = [view.update_excerpts(buffer, retain, mut host)]
						task.phase = .update
						continue
					}
				}
				if view.paths_to_update.len == 0 {
					view.update_excerpts_task = []native.Entity{}
					host.notify()
					return task.finish('')
				}
				path := view.paths_to_update.pop_left()
				task.requests = [host.open_buffer(&task.project, path)]
			}
			.update {
				mut nested := task.nested.pop()
				if nested.poll(mut view, mut host) == .pending {
					task.nested << nested
					return .pending
				}
				if nested.error_message.len > 0 { return task.finish(nested.error_message.clone()) }
				task.phase = .open_buffer
			}
			.context {
				if task.block_index >= task.blocks.len {
					task.phase = .apply
					continue
				}
				if task.context_tasks.len == 0 {
					task.context_tasks << context_range_for_entry(task.blocks[task.block_index].initial_range, task.context_lines, task.snapshot[0].clone())
				}
				mut context := task.context_tasks.pop()
				result := context.poll(mut host)
				if !result.ready {
					task.context_tasks << context
					return .pending
				}
				block := task.blocks[task.block_index].clone()
				snapshot := task.snapshot[0].clone()
				range := ExcerptRange{ context: result.range, primary: AnchorRange{ start: host.anchor(&snapshot, block.initial_range.start, .right), end: host.anchor(&snapshot, block.initial_range.end, .left) } }
				mut low := 0
				mut high := task.ranges.len
				for low < high {
					mid := low + (high - low) / 2
					if compare_excerpts(&snapshot, &task.ranges[mid], &range, mut host) < 0 {
						low = mid + 1
					} else {
						high = mid
					}
				}
				task.ranges.insert(low, range)
				task.result_blocks.insert(low, BlockSlot{ blocks: [block.clone()] })
				task.block_index++
			}
			.apply {
				task.apply(mut view, mut host)
				return task.finish('')
			}
			.done { return .ready }
		}
	}
	return .pending
}
