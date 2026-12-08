module debugstackframes

pub fn (mut list StackFrameList) expand_collapsed_entry(ix int) {
	if ix < 0 || ix >= list.entries.len || list.entries[ix].kind != .collapsed { return }
	frames := list.entries[ix].frames.clone()
	// HERE
	entries_len := frames.len
	mut expanded := []StackFrameEntry{cap: list.entries.len + entries_len - 1}
	for index in 0 .. list.entries.len {
		if index == ix {
			for frame_index in 0 .. frames.len {
				expanded << StackFrameEntry{ kind: .normal, frame: frames[frame_index].clone() }
			}
		} else {
			expanded << list.entries[index].clone()
		}
	}
	drop_owned(frames)
	list.entries = expanded
	// binary_search's insertion position is the first filtered index >= ix.
	for index, value in list.filter_entries_indices {
		if value >= ix { list.filter_entries_indices[index] += entries_len - 1 }
	}
	list.selected_ix = ix
	list.list_state.count = list.entries.len
	list.list_state.scroll_to = none
	list.emit_built()
}

pub fn (mut list StackFrameList) select_ix(ix ?int) {
	list.selected_ix = ix
	list.notifications++
}

pub fn (mut list StackFrameList) select_next() {
	if list.entries.len == 0 {
		list.select_ix(none)
		return
	}
	current := list.selected_ix or { -1 }
	list.select_ix(if current == list.entries.len - 1 { 0 } else { current + 1 })
}

pub fn (mut list StackFrameList) select_previous() {
	if list.entries.len == 0 {
		list.select_ix(none)
		return
	}
	current := list.selected_ix or { 0 }
	list.select_ix(if current == 0 { list.entries.len - 1 } else { current - 1 })
}

pub fn (mut list StackFrameList) select_first() {
	list.select_ix(if list.entries.len > 0 { ?int(0) } else { none })
}

pub fn (mut list StackFrameList) select_last() {
	list.select_ix(if list.entries.len > 0 { ?int(list.entries.len - 1) } else { none })
}

pub fn (mut list StackFrameList) activate_selected_entry(mut backend Backend) {
	ix := list.selected_ix or { return }
	if ix < 0 || ix >= list.entries.len { return }
	kind := list.entries[ix].kind
	match kind {
		.normal {
			frame := list.entries[ix].frame.clone()
			list.go_to_stack_frame_inner(frame, mut backend) or {
				message := err.msg()
				backend.log_error(&message)
			}
		}
		.label {
			message := 'You should not be able to select a label stack frame'
			backend.debug_panic(&message)
		}
		.collapsed { list.expand_collapsed_entry(ix) }
	}
	list.notifications++
}

pub fn (mut list StackFrameList) confirm(mut backend Backend) {
	list.activate_selected_entry(mut backend)
}

pub fn (mut list StackFrameList) click_entry(ix int, mut backend Backend) {
	list.selected_ix = ix
	list.activate_selected_entry(mut backend)
}

pub fn (mut list StackFrameList) toggle_frame_filter(thread_status ?ThreadStatus, mut backend Backend) {
	list.list_filter = if list.list_filter == .all { .only_user_frames } else { .all }
	if workspace := workspace_snapshot(&list.workspace, mut backend) {
		if database_id := workspace.database_id {
			key := stack_frame_filter_key(&list.session.get().adapter, database_id)
			backend.write_kvp(key, list.list_filter.str())
		}
	}
	if status := thread_status {
		if status == .stopped {
			list.list_state.count = if list.list_filter == .all {
				list.entries.len
			} else {
				list.filter_entries_indices.len
			}
			list.list_state.scroll_to = none
			if list.list_filter == .only_user_frames {
				if ix := list.selected_ix {
					if ix !in list.filter_entries_indices { list.selected_ix = none }
				}
			}
			if ix := list.selected_ix {
				if list.list_filter == .all {
					list.list_state.scroll_to = ix
				} else {
					for filtered_index, full_index in list.filter_entries_indices {
						if full_index == ix {
							list.list_state.scroll_to = filtered_index
							break
						}
					}
				}
			}
			list.emit_built()
		}
	}
}
