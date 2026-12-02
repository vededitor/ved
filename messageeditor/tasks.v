// SPDX-License-Identifier: GPL-3.0-or-later
module messageeditor

// Poll returns true only after the continuation and every awaited child have
// completed. The native foreground executor owns detached tasks until then.
pub fn (mut task BackgroundTask) poll() !bool {
	if task.done { return true }
	match task.kind {
		.ready { task.done = true }
		.prefix {
			snapshot := task.host.snapshot(&task.editor[0])
			offset := newest(&snapshot).head.offset
			has_prefix := offset >= task.text.len && offset <= snapshot.text.len && snapshot.text[offset - task.text.len..offset] == task.text
			if !(snapshot.completions_visible && has_prefix) {
				task.host.insert(&task.editor[0], &task.text)
				task.host.effect(NativeRequest{ op: .show_completions, handles: [task.editor[0].clone()] })
			}
			task.done = true
		}
		.paste_raw {
			task.host.effect(NativeRequest{ op: .paste, handles: [task.editor[0].clone()] })
			task.done = true
		}
		.markdown { task.poll_markdown()! }
		.branch_diff { task.poll_branch_diff()! }
		.image_picker { task.poll_image_picker()! }
		.clipboard_context { task.poll_clipboard_context()! }
		.insert_context { task.poll_insert_context()! }
		.selection_mention {
			task.poll_selection_mention() or {
				task.host.effect(NativeRequest{ op: .complete_mention_task, handles: task.sender.clone(), text: err.msg(), boolean: false })
				task.sender.clear()
				task.done = true
			}
		}
		.join {
			mut index := 0
			for index < task.joined_tasks.len {
				if task_ready(&task.host, &task.joined_tasks[index])! {
					task.joined_tasks.delete(index)
				} else {
					index++
				}
			}
			if task.joined_tasks.len == 0 {
				task.added_worktrees.clear()
				task.done = true
			}
		}
	}
	return task.done
}

fn (mut task BackgroundTask) poll_markdown() ! {
	if task.stage == 0 {
		mut reply := task.host.call(NativeRequest{ op: .language_for_name, handles: task.project.clone(), text: 'Markdown' })!
		task.task_handles = reply.handles
		task.stage = 1
		return
	}
	if task.task_handles.len != 1 { return error('language_for_name must return one future') }
	reply := task.host.call(NativeRequest{ op: .poll_task, handles: [task.task_handles[0].clone()] })!
	defer { drop_owned(reply) }
	if !reply.ready { return }
	if task.host.snapshot(&task.editor[0]).singleton {
		mut handles := task.editor.clone()
		for i in 0 .. reply.handles.len { handles << reply.handles[i].clone() }
		task.host.effect(NativeRequest{ op: .set_buffer_language, handles: handles })
	}
	task.task_handles.clear()
	task.done = true
}

fn (mut task BackgroundTask) poll_branch_diff() ! {
	if task.task_handles.len != 1 { return error('default_branch must return one future') }
	reply := task.host.call(NativeRequest{ op: .poll_task, handles: [task.task_handles[0].clone()] }) or { return error('Could not determine default branch') }
	if !reply.ready { return }
	if !reply.boolean { return error('Could not determine default branch') }
	base_ref := reply.text.clone()
	uri := task.host.make_uri(.git_diff, base_ref.clone(), '', Range{})
	anchor := insertion_anchor(&task.host, &task.editor[0], false) or { return error('branch diff requires singleton buffer') }
	task.host.insert(&task.editor[0], &uri.link)
	task.host.insert_space(&task.editor[0])
	mut crease := task.host.call(NativeRequest{ op: .insert_crease, handles: task.editor.clone(), weak_handles: task.workspace.clone(), anchor: anchor, count: uri.link.len, uri: uri.clone() })!
	if !crease.boolean {
		task.done = true
		return
	}
	mut handles := []NativeHandle{}
	for crease.handles.len > 0 {
		mut handle := crease.handles.pop_left()
		if handle.kind != .sender { handles << handle } else { handle.drop() }
	}
	mut confirmation := task.host.call(NativeRequest{ op: .confirm_mention_git_diff, handles: task.mention_set.clone(), text: base_ref })!
	for confirmation.handles.len > 0 { handles << confirmation.handles.pop_left() }
	drop_owned(confirmation)
	// Indexed access borrows each retained owner. The pinned compiler omits
	// cleanup of an implicitly cloned foreach element in this continuation.
	for i in 0 .. task.mention_set.len { handles << task.mention_set[i].clone() }
	task.host.effect(NativeRequest{ op: .insert_mention, handles: handles, number: crease.number, uri: uri, boolean: false })
	task.task_handles.clear()
	task.done = true
}

fn (mut task BackgroundTask) poll_image_picker() ! {
	if task.stage == 0 {
		mut reply := task.host.call(NativeRequest{ op: .prompt_for_images, text: 'Select Images', boolean: true, flag: true })!
		task.task_handles = reply.handles
		task.stage = 1
		return
	}
	if task.stage == 1 {
		if task.task_handles.len != 1 { return error('image picker must return one future') }
		mut reply := task.host.call(NativeRequest{ op: .poll_task, handles: [task.task_handles[0].clone()] }) or {
			task.done = true
			return
		}
		if !reply.ready { return }
		if !reply.boolean {
			task.done = true
			return
		}
		task.paths = reply.strings
		task.task_handles.clear()
		task.stage = 2
	}
	if task.stage == 2 {
		if task.path_index >= task.paths.len {
			mut images := []Image{}
			for item in task.items { images << item.image.clone() }
			mut handles := task.editor.clone()
			for i in 0 .. task.mention_set.len { handles << task.mention_set[i].clone() }
			mut reply := task.host.call(NativeRequest{ op: .insert_images, handles: handles, weak_handles: task.workspace.clone(), images: images })!
			task.joined_tasks = reply.handles
			task.kind = .join
			return
		}
		mut reply := task.host.call(NativeRequest{ op: .load_external_image, text: task.paths[task.path_index].clone(), secondary: 'Image' })!
		task.task_handles = reply.handles
		task.stage = 3
		return
	}
	if task.stage == 3 {
		if task.task_handles.len != 1 { return error('image loader must return one future') }
		mut reply := task.host.call(NativeRequest{ op: .poll_task, handles: [task.task_handles[0].clone()] })!
		if !reply.ready { return }
		for reply.images.len > 0 {
			task.items << ResolvedContextItem{ is_image: true, image: reply.images.pop_left() }
		}
		task.path_index++
		task.task_handles.clear()
		task.stage = 2
	}
}

fn (mut task BackgroundTask) poll_clipboard_context() ! {
	if task.stage == 0 {
		if task.entry_index >= task.entries.len {
			task.kind = .insert_context
			task.stage = 0
			return
		}
		entry := &task.entries[task.entry_index]
		match entry.kind {
			.text { task.entry_index++ }
			.image {
				if task.supports_images {
					task.items << ResolvedContextItem{ is_image: true, image: Image{ bytes: entry.image.bytes.clone(), format: entry.image.format.clone(), name: 'Image' } }
				}
				task.entry_index++
			}
			.external_paths {
				task.paths = entry.paths.clone()
				task.path_index = 0
				task.stage = 1
			}
		}
		return
	}
	if task.stage == 1 {
		if task.path_index >= task.paths.len {
			task.entry_index++
			task.stage = 0
			return
		}
		mut reply := task.host.call(NativeRequest{ op: .load_external_image, text: task.paths[task.path_index].clone(), secondary: 'Image' })!
		task.task_handles = reply.handles
		task.stage = 2
		return
	}
	if task.stage == 2 {
		if task.task_handles.len != 1 { return error('image loader must return one future') }
		mut reply := task.host.call(NativeRequest{ op: .poll_task, handles: [task.task_handles[0].clone()] })!
		if !reply.ready { return }
		task.task_handles.clear()
		// message_editor.rs adapted L366-L367
		// Clipboard bitmaps and external image files commonly refer to one screenshot. Suppress image-file insertion when any clipboard bitmap exists, and never reinterpret a recognized image file as an ordinary project file.
		// end message_editor.rs adapted
		if reply.images.len > 0 {
			// A bitmap and image file often describe the same screenshot. The
			// bitmap wins, but recognized image paths never become file mentions.
			if task.supports_images && !task.has_clipboard_image {
				task.items << ResolvedContextItem{ is_image: true, image: reply.images.pop_left() }
			}
			task.path_index++
			task.stage = 1
			return
		}
		if !task.project_is_local {
			task.path_index++
			task.stage = 1
			return
		}
		mut resolved := task.host.call(NativeRequest{ op: .resolve_project_path, handles: task.project.clone(), text: task.paths[task.path_index].clone(), boolean: false }) or {
			task.path_index++
			task.stage = 1
			return
		}
		task.task_handles = resolved.handles
		task.stage = 3
		return
	}
	if task.stage == 3 {
		if task.task_handles.len != 1 {
			return error('project_path_for_path must return one future')
		}
		mut reply := task.host.call(NativeRequest{ op: .poll_task, handles: [task.task_handles[0].clone()] }) or {
			task.host.log(err.msg())
			task.task_handles.clear()
			task.path_index++
			task.stage = 1
			return
		}
		if !reply.ready { return }
		if reply.paths.len > 0 {
			for reply.handles.len > 0 { task.added_worktrees << reply.handles.pop_left() }
			task.items << ResolvedContextItem{ path: reply.paths.pop_left() }
		}
		task.task_handles.clear()
		task.path_index++
		task.stage = 1
	}
}

fn (mut task BackgroundTask) poll_insert_context() ! {
	if task.stage == 1 {
		if task.task_handles.len != 1 { return error('image insertion must return one future') }
		if !task_ready(&task.host, &task.task_handles[0])! { return }
		task.task_handles.clear()
		task.stage = 0
		task.item_index++
	}
	if task.item_index >= task.items.len {
		task.kind = .join
		return
	}
	item := &task.items[task.item_index]
	if item.is_image {
		mut handles := task.editor.clone()
		for i in 0 .. task.mention_set.len { handles << task.mention_set[i].clone() }
		mut reply := task.host.call(NativeRequest{ op: .insert_images, handles: handles, weak_handles: task.workspace.clone(), images: [item.image.clone()] })!
		task.task_handles = reply.handles
		task.stage = 1
	} else {
		if future := insert_project_path_as_context(item.path.clone(), &task.editor[0], &task.mention_set[0], &task.workspace[0], task.supports_images, &task.host) {
			task.joined_tasks << future
		}
		task.item_index++
	}
}

fn offset_for_line(text &string, line int) int {
	if line <= 0 { return 0 }
	mut row := 0
	for i in 0 .. text.len {
		if (*text)[i] == `\n` {
			row++
			if row == line { return i + 1 }
		}
	}
	return text.len
}

fn (mut task BackgroundTask) poll_selection_mention() ! {
	if task.stage == 0 {
		mut reply := task.host.call(NativeRequest{ op: .project_path_for_absolute_path, handles: task.project.clone(), text: task.paths[0].clone() })!
		if reply.paths.len == 0 {
			return error('project path not found for pasted selection ${task.paths[0]}')
		}
		path := reply.paths.pop_left()
		mut opened := task.host.call(NativeRequest{ op: .open_buffer, handles: task.project.clone(), path: path })!
		task.task_handles = opened.handles
		task.stage = 1
		return
	}
	if task.task_handles.len != 1 { return error('open_buffer must return one future') }
	mut reply := task.host.call(NativeRequest{ op: .poll_task, handles: [task.task_handles[0].clone()] })!
	if !reply.ready { return }
	buffer := take_handle(mut reply)
	snapshot := task.host.snapshot(&buffer)
	start := offset_for_line(&snapshot.text, task.range.start)
	end := offset_for_line(&snapshot.text, task.range.end + 1)
	mention := Mention{ kind: .text, content: snapshot.text[start..end], tracked_buffers: [buffer] }
	task.host.effect(NativeRequest{ op: .complete_mention_task, handles: task.sender.clone(), mention: mention, boolean: true })
	task.sender.clear()
	task.task_handles.clear()
	task.done = true
}
