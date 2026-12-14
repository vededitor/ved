// SPDX-License-Identifier: GPL-3.0-or-later
module editoritems

pub fn serialized_item_kind() string { return 'Editor' }

pub fn project_item_kind() string { return 'Editor' }

pub fn cleanup(host &Host, workspace_id u64, alive_items []u64) !Task {
	return start_task(host, Request{ kind: .cleanup, workspace_id: workspace_id, ids: alive_items, text: 'editors' }, []Entity{})
}

pub struct RestoreTask implements Owned, Drop {
mut:
	host         Host
	project      Entity
	workspace_id u64
	item_id      u64
	serialized   SerializedEditor
}

pub fn deserialize(host &Host, project Entity, workspace_id u64, item_id u64) !RestoreTask {
	reply := await_request(host, Request{ kind: .query_serialized, item_id: item_id, workspace_id: workspace_id }, []Entity{}) or {
		return error('Failed to query editor state: ${err.msg()}')
	}
	if reply.serialized.len == 0 {
		return error('Unable to deserialize editor: No entry in database for item_id: ${item_id} and workspace_id ${workspace_id}')
	}
	settings := host.settings()!
	mut data := reply.serialized[0].clone()
	if !settings.restore_unsaved_buffers {
		data.contents = Text{}
		data.language = Text{}
		data.mtime = OptionalId{}
	}
	return RestoreTask{ host: host.clone(), project: project, workspace_id: workspace_id, item_id: item_id, serialized: data }
}

pub fn (task RestoreTask) run() !Editor {
	mut owned := task
	defer { owned.drop() }
	mut buffer_ids := []u64{}
	mut buffers := []Entity{}
	defer {
		for mut buffer in buffers { buffer.drop() }
	}
	if !owned.serialized.abs_path.present && owned.serialized.contents.present {
		mut language := Text{}
		if owned.serialized.language.present {
			// A renamed language must not prevent the buffer from being restored.
			if result := await_request(&owned.host, Request{ kind: .lookup_language, target: owned.project.id(), text: owned.serialized.language.value.clone() }, [owned.project.clone()]) {
				language = result.text.clone()
			}
		}
		// First create an empty buffer; inserting text afterwards sets dirty.
		created := await_request(&owned.host, Request{ kind: .create_buffer, target: owned.project.id(), other_text: language, flag: true }, [owned.project.clone()]) or {
			return error('Failed to create buffer while deserializing editor: ${err.msg()}')
		}
		buffer_ids = created.ids.clone()
		for id in buffer_ids { buffers << adopt_entity(&owned.host, .buffer, id) }
		if buffer_ids.len != 1 { return error('create_buffer must return one retained buffer') }
		if !owned.serialized.language.present {
			owned.host.command(Command{ kind: .enable_language_detection, target: buffer_ids[0], flag: true })!
		}
		owned.host.command(Command{ kind: .set_language_registry, target: buffer_ids[0], secondary: owned.project.id() })!
		// Then set text and forget the insertion transaction so restored content
		// does not become an undoable edit at the beginning of the new session.
		owned.host.command(Command{ kind: .set_text, target: buffer_ids[0], text: owned.serialized.contents.value.clone() })!
		owned.host.command(Command{ kind: .forget_last_transaction, target: buffer_ids[0] })!
	} else if owned.serialized.abs_path.present {
		location := await_request(&owned.host, Request{ kind: .find_worktree, target: owned.project.id(), text: owned.serialized.abs_path.value.clone() }, []Entity{})!
		if location.flag {
			opened := await_request(&owned.host, Request{ kind: .open_path, target: owned.project.id(), text: location.text.value.clone() }, [owned.project.clone()]) or {
				return error('Failed to open path in project: ${err.msg()}')
			}
			buffer_ids = opened.ids.clone()
			for id in buffer_ids { buffers << adopt_entity(&owned.host, .buffer, id) }
		} else {
			// A standalone file has no worktree. Open its buffer directly; the
			// deserialize_to caller must add the item to the correct pane.
			opened := await_request(&owned.host, Request{ kind: .open_local_buffer, target: owned.project.id(), text: owned.serialized.abs_path.value.clone() }, [owned.project.clone()]) or {
				return error('Failed to open buffer for ${owned.serialized.abs_path.value}: ${err.msg()}')
			}
			buffer_ids = opened.ids.clone()
			for id in buffer_ids { buffers << adopt_entity(&owned.host, .buffer, id) }
		}
		if buffer_ids.len != 1 { return error('open buffer must return one retained buffer') }
		if owned.serialized.contents.present {
			restore_serialized_buffer_contents(&owned.host, buffer_ids[0], owned.serialized.contents.value.clone(), owned.serialized.mtime)!
		}
	} else {
		created := await_request(&owned.host, Request{ kind: .create_buffer, target: owned.project.id(), flag: true }, [owned.project.clone()]) or {
			return error('Failed to create buffer: ${err.msg()}')
		}
		buffer_ids = created.ids.clone()
		for id in buffer_ids { buffers << adopt_entity(&owned.host, .buffer, id) }
		if buffer_ids.len != 1 { return error('create_buffer must return one retained buffer') }
		if !owned.serialized.language.present {
			owned.host.command(Command{ kind: .enable_language_detection, target: buffer_ids[0], flag: true })!
		}
	}
	mut buffer := buffers[0].clone()
	defer { buffer.drop() }
	mut editor := editor_for_buffer(&owned.host, &owned.project, &buffer)!
	owned.host.command(Command{ kind: .read_metadata, target: editor.entity.id(), number: owned.item_id, secondary: owned.workspace_id })!
	return editor
}

fn editor_for_buffer(host &Host, project &Entity, buffer &Entity) !Editor {
	result := await_request(host, Request{ kind: .create_multibuffer, target: project.id(), ids: [buffer.id()], flag: true }, [buffer.clone()])!
	if result.ids.len != 1 { return error('create_multibuffer must return one identity') }
	multibuffer := adopt_entity(host, .multibuffer, result.ids[0])
	created := await_request(host, Request{ kind: .create_editor, target: project.id(), secondary: multibuffer.id() }, [
		project.clone(),
		multibuffer.clone(),
	])!
	if created.ids.len != 1 { return error('create_editor must return one identity') }
	return new_editor(host.clone(), adopt_entity(host, .editor, created.ids[0]), project.clone(), multibuffer)
}

pub struct SerializeTask implements Owned, Drop {
mut:
	host            Host
	workspace_id    u64
	item_id         u64
	abs_path        Text
	buffer          BufferSnapshot
	serialize_dirty bool
}

pub fn (editor &Editor) serialize(item_id u64, closing bool) ![]SerializeTask {
	if editor.buffer_serialization.len == 0 || !editor.has_project || !editor.workspace_id.present {
		return []SerializeTask{}
	}
	// All includes dirty buffers even in worktree-less windows: hot exit also
	// works for an empty window and for individually opened files.
	serialize_dirty := editor.buffer_serialization[0] == .all
	if closing && !serialize_dirty { return []SerializeTask{} }
	snapshot := editor.host.snapshot(editor.entity.id())!
	if !snapshot.singleton || snapshot.buffers.len != 1 { return []SerializeTask{} }
	buffer := snapshot.buffers[0].clone()
	path := if buffer.file.present && buffer.file.abs_path.len > 0 {
		some_text(buffer.file.abs_path.clone())
	} else {
		Text{}
	}
	return [SerializeTask{
		host:            editor.host.clone()
		workspace_id:    editor.workspace_id.value
		item_id:         item_id
		abs_path:        path
		buffer:          buffer
		serialize_dirty: serialize_dirty
	}]
}

pub fn (task SerializeTask) run() ! {
	mut owned := task
	defer { owned.drop() }
	mut contents := Text{}
	mut language := Text{}
	if owned.serialize_dirty && owned.buffer.dirty {
		contents = some_text(owned.buffer.text.clone())
		if owned.buffer.language.present && !(owned.buffer.content_language_detection && owned.buffer.language.value == 'Plain Text') {
			language = owned.buffer.language.clone()
		}
	}
	data := SerializedEditor{ abs_path: owned.abs_path.clone(), contents: contents, language: language, mtime: owned.buffer.mtime }
	await_request(&owned.host, Request{ kind: .save_serialized, item_id: owned.item_id, workspace_id: owned.workspace_id, serialized: data }, []Entity{}) or {
		return error('failed to save serialized editor: ${err.msg()}')
	}
}

pub fn (editor &Editor) should_serialize(event &EditorEvent) bool {
	return editor.buffer_serialization.len > 0 && event.kind in [.saved, .dirty_changed,
		.buffer_edited, .file_handle_changed]
}

pub fn for_project_item(host &Host, project Entity, buffer Entity, restoration &PaneRestoration) !Editor {
	mut editor := editor_for_buffer(host, &project, &buffer)!
	settings := host.settings()!
	snapshot := host.snapshot(editor.entity.id())!
	if snapshot.singleton && snapshot.buffers.len == 1 && settings.restore_on_file_reopen && restoration.present && restoration.correct_type {
		file := &snapshot.buffers[0].file
		if !file.present || !file.is_project_file { return editor }
		restored_file := restoration.data.entries[file.abs_path] or { return editor }
		if restored_file.folds.len > 0 {
			ranges := clip_ranges(&restored_file.folds, &snapshot.buffers[0])
			host.command(Command{ kind: .fold_ranges, target: editor.entity.id(), point_ranges: ranges, flag: false })!
		}
		if restored_file.selections.len > 0 {
			ranges := clip_ranges(&restored_file.selections, &snapshot.buffers[0])
			host.command(Command{ kind: .select_ranges, target: editor.entity.id(), point_ranges: ranges, flag: false })!
		}
		offset := point_to_offset(&snapshot.text, Point{ row: restored_file.scroll_top_row }, .left)
		editor.scroll = ScrollAnchor{ anchor: anchor_at(host, &snapshot, offset, .left)!, x: restored_file.scroll_x, y: restored_file.scroll_y }
		host.command(Command{ kind: .scroll_local, target: editor.entity.id(), scroll: editor.scroll })!
	}
	return editor
}

pub struct InvalidItemView implements IClone {
pub:
	abs_path   string
	is_local   bool
	error_text string
}

pub fn for_broken_project_item(abs_path &string, is_local bool, error_text &string) InvalidItemView {
	return InvalidItemView{ abs_path: abs_path.clone(), is_local: is_local, error_text: error_text.clone() }
}

// The caller supplies an owned concrete callback object. Its fields contain
// the actual FnOnce captures and are destroyed even if deferred work is dropped.
pub interface RestorationWriter {
mut:
	write(mut data RestorationData)
}

pub struct RestorationWrite implements Owned {
	host   Host
	editor Entity
mut:
	writer   RestorationWriter
	consumed bool
}

pub fn (editor &Editor) update_restoration_data(writer RestorationWriter) ![]RestorationWrite {
	settings := editor.host.settings()!
	if editor.is_minimap || !settings.restore_on_file_reopen { return []RestorationWrite{} }
	return [RestorationWrite{ host: editor.host.clone(), editor: editor.entity.clone(), writer: writer }]
}

// Call after the current GPUI update completes. The host resolves the current
// pane and file then supplies its typed storage; a mismatched Any is reset.
pub fn (mut deferred RestorationWrite) run() ! {
	if deferred.consumed { return error('restoration writer already consumed') }
	deferred.consumed = true
	core := deferred.host.core.get()
	context := core.api.restoration_context(core.id, deferred.editor.id())!
	if !context.workspace_present || !context.pane_present { return }
	snapshot := deferred.host.snapshot(deferred.editor.id())!
	if !snapshot.singleton || snapshot.buffers.len != 1 { return }
	file := &snapshot.buffers[0].file
	if !file.present || !file.is_project_file { return }
	file_path := file.abs_path.clone()
	mut storage := if context.stored.present && context.stored.correct_type {
		context.stored.data.clone()
	} else {
		EditorRestorationData{}
	}
	mut data := if file_path in storage.entries {
		storage.entries[file_path].clone()
	} else {
		RestorationData{}
	}
	deferred.writer.write(mut data)
	storage.entries[file_path.clone()] = data.clone()
	deferred.host.command(Command{
		kind:        .set_restoration_data
		target:      context.pane_id
		secondary:   deferred.editor.id()
		text:        file_path
		restoration: data
		flag:        !context.stored.correct_type
	})!
}

// Restoring by overwriting disk-loaded text is deliberately simple. It keeps
// git diff bases and other load metadata without persisting them separately.
pub fn restore_serialized_buffer_contents(host &Host, buffer_id u64, contents string, mtime OptionalId) ! {
	// The restored mtime lets the next edit detect dirty/conflicted disk state.
	if mtime.present {
		host.command(Command{ kind: .did_reload, target: buffer_id, number: mtime.value })!
	}
	host.command(Command{ kind: .set_text, target: buffer_id, text: contents })!
	host.command(Command{ kind: .forget_last_transaction, target: buffer_id })!
}

@[markused]
pub fn (mut owner RestoreTask) drop() {
	owner.serialized = SerializedEditor{}
	owner.project.drop()
	owner.host.drop()
}

@[markused]
pub fn (mut owner SerializeTask) drop() {
	owner.abs_path = Text{}
	owner.buffer = BufferSnapshot{}
	owner.host.drop()
}
