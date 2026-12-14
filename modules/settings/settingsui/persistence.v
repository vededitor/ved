// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.settings.settingspage

pub struct SettingUpdate implements IClone {
pub mut:
	field    settingspage.SettingField
	value    ?settingspage.Value
	consumed bool
}

pub fn (mut update SettingUpdate) apply(mut content settingspage.SettingsContent, cx &Host) ! {
	if update.consumed { return error('called once') }
	update.consumed = true
	update.field.write(mut content, update.value, &cx.page_context)!
}

pub struct ProjectSettingsUpdateEntry implements IClone {
pub mut:
	worktree_id     u64
	rel_path        string
	settings_window WeakEntity
	project         WeakEntity
	worktree        WeakEntity
	update          SettingUpdate
}

pub struct PendingUpdate implements IClone {
pub mut:
	entry            ProjectSettingsUpdateEntry
	stage            string
	request_id       u64
	buffer           u64
	buffer_store     u64
	buffer_lease     ?StrongLease
	store_lease      ?StrongLease
	original_text    string
	original_content settingspage.SettingsContent
	updated_content  settingspage.SettingsContent
	user_file        bool
}

pub struct ProjectSettingsUpdateQueue implements IClone {
pub mut:
	entries      []ProjectSettingsUpdateEntry
	active       ?PendingUpdate
	user_updates map[u64]PendingUpdate
	closed       bool
	task_id      u64
}

// Rust: settings_ui.rs:4816
pub fn update_settings_file(file SettingsUiFile, name ?string, update SettingUpdate, window_id u64, mut cx Host) ! {
	update_settings_file_inner(file, name, update, window_id, mut cx)!
}

// Rust: settings_ui.rs:4830
pub fn update_settings_file_inner(file SettingsUiFile, name ?string, update SettingUpdate, window_id u64, mut cx Host) ! {
	cx.telemetry('Settings Change', {
		'setting': name or { '' }
		'type':    file.setting_type()
	})
	match file.kind {
		.project {
			if window_id !in cx.objects || !cx.alive(WeakEntity{ id: window_id, kind: .window }) {
				return error('No settings window found')
			}
			update_project_setting_file(file.tree_id, join_relative(file.path, cx.local_settings_relative_path), update, window_id, mut cx)!
		}
		.user {
			request := cx.request(NativeRequest{ operation: .update_user_settings, window_id: window_id, callback: 'complete_user_update_read' })
			cx.update_queue.user_updates[request] = PendingUpdate{ stage: 'user_read', request_id: request, user_file: true, entry: ProjectSettingsUpdateEntry{ update: update.clone(), settings_window: WeakEntity{ id: window_id, kind: .window } } }
		}
		.server { return error('Server settings updates are unimplemented in the upstream source') }
		else { return error('Only UI settings files can be updated') }
	}
}

// Rust: settings_ui.rs:4874
pub fn new_project_settings_update_queue(mut cx Host) ProjectSettingsUpdateQueue {
	return ProjectSettingsUpdateQueue{ task_id: cx.request(NativeRequest{ operation: .subscribe, callback: 'project_settings_queue' }) }
}

// Rust: settings_ui.rs:4886
pub fn enqueue_project_update(entry ProjectSettingsUpdateEntry, mut cx Host) {
	if cx.update_queue.closed {
		cx.log_error('Failed to enqueue project settings update: receiver closed')
		return
	}
	cx.update_queue.entries << entry.clone()
	process_next_project_update(mut cx)
}

// Rust: settings_ui.rs:4894
pub fn process_entry(entry ProjectSettingsUpdateEntry, mut cx Host) !PendingUpdate {
	tree_lease := cx.upgrade(entry.worktree) or { return error('Worktree has been released') }
	mut tree := ?WorktreeSnapshot(none)
	for _, project in cx.projects {
		for wt in project.worktrees {
			if wt.entity == entry.worktree.id {
				tree = wt.clone()
				break
			}
		}
		if tree != none { break }
	}
	cx.release(tree_lease)
	snapshot := tree or { return error('Worktree snapshot unavailable') }
	mut pending := PendingUpdate{ entry: entry.clone() }
	if !snapshot.entries[entry.rel_path] {
		pending.stage = 'create'
		pending.request_id = cx.request(NativeRequest{ operation: .create_entry, owner: entry.worktree, path: entry.rel_path, flag: false, callback: 'advance_project_update' })
	} else {
		begin_buffer_update(mut pending, mut cx)!
	}
	return pending
}

pub fn process_next_project_update(mut cx Host) {
	if cx.update_queue.active != none || cx.update_queue.closed { return }
	for cx.update_queue.entries.len > 0 {
		entry := cx.update_queue.entries[0].clone()
		cx.update_queue.entries.delete(0)
		pending := process_entry(entry, mut cx) or {
			cx.log_error('Failed to update project settings: ${err.msg()}')
			continue
		}
		cx.update_queue.active = pending
		return
	}
}

fn begin_buffer_update(mut pending PendingUpdate, mut cx Host) ! {
	lease := cx.upgrade(pending.entry.project) or { return error('Project has been released') }
	project := (cx.projects[pending.entry.project.id] or {
		cx.release(lease)
		return error('Project snapshot unavailable')
	}).clone()
	cx.release(lease)
	pending.buffer_store = project.buffer_store
	pending.store_lease = cx.retain(project.buffer_store) or { return error('Buffer store has been released') }
	key := project_buffer_key(pending.entry.worktree_id, pending.entry.rel_path)
	mut cached := ?u64(none)
	if cx.alive(pending.entry.settings_window) {
		if window := cx.windows[pending.entry.settings_window.id] {
			if buffer := window.project_setting_file_buffers[key] { cached = buffer }
		}
	}
	if buffer := cached {
		pending.buffer = buffer
		pending.buffer_lease = cx.retain(u64(buffer)) or {
			release_update_leases(mut pending, mut cx)
			return error('Cached buffer has been released')
		}
		snapshot := cx.buffers[pending.buffer] or {
			release_update_leases(mut pending, mut cx)
			return error('Cached buffer snapshot unavailable')
		}
		if snapshot.conflict {
			pending.stage = 'reload'
			pending.request_id = cx.request(NativeRequest{ operation: .reload_buffer, object_id: pending.buffer, callback: 'advance_project_update' })
		} else {
			begin_settings_parse(mut pending, snapshot.text, mut cx)
		}
	} else {
		pending.stage = 'open'
		pending.request_id = cx.request(NativeRequest{ operation: .open_buffer, object_id: pending.buffer_store, other_id: pending.entry.worktree_id, path: pending.entry.rel_path, callback: 'advance_project_update' })
	}
}

fn begin_settings_parse(mut pending PendingUpdate, text string, mut cx Host) {
	pending.original_text = text
	pending.stage = 'parse'
	pending.request_id = cx.request(NativeRequest{ operation: .parse_settings, object_id: pending.buffer, text: text, callback: 'advance_project_update' })
}

fn release_update_leases(mut pending PendingUpdate, mut cx Host) {
	if lease := pending.buffer_lease {
		cx.release(lease)
		pending.buffer_lease = none
	}
	if lease := pending.store_lease {
		cx.release(lease)
		pending.store_lease = none
	}
}

fn start_save(mut pending PendingUpdate, mut cx Host) {
	pending.stage = 'save'
	pending.request_id = cx.request(NativeRequest{ operation: .save_buffer, object_id: pending.buffer_store, other_id: pending.buffer, callback: 'advance_project_update' })
}

fn fail_active_update(message string, mut pending PendingUpdate, mut cx Host) {
	release_update_leases(mut pending, mut cx)
	cx.update_queue.active = none
	cx.log_error('Failed to update project settings: ' + message)
	process_next_project_update(mut cx)
}

pub fn advance_project_update(request_id u64, mut cx Host) {
	mut pending := (cx.update_queue.active or { return }).clone()
	if pending.request_id != request_id { return }
	reply := (cx.replies[request_id] or { return }).clone()
	if !reply.complete { return }
	cx.finish(request_id, false)
	if err := reply.error {
		if pending.stage in ['parse', 'rewrite'] {
			cx.log_error(err)
			start_save(mut pending, mut cx)
			cx.update_queue.active = pending
			return
		}
		prefix := match pending.stage {
			'reload' { 'Failed to reload settings file: ' }
			'open' { 'Failed to open settings file: ' }
			'save' { 'Failed to save settings file: ' }
			else { '' }
		}
		fail_active_update(prefix + err, mut pending, mut cx)
		return
	}
	match pending.stage {
		'create' {
			begin_buffer_update(mut pending, mut cx) or {
				fail_active_update(err.msg(), mut pending, mut cx)
				return
			}
		}
		'open' {
			pending.buffer = reply.object_id
			pending.buffer_lease = cx.retain(reply.object_id) or {
				fail_active_update('Opened buffer has not been registered by native host', mut pending, mut cx)
				return
			}
			cx.buffers[reply.object_id] = BufferSnapshot{ id: reply.object_id, text: reply.text }
			if cx.alive(pending.entry.settings_window) {
				if previous := cx.windows[pending.entry.settings_window.id] {
					mut window := previous.clone()
					key := project_buffer_key(pending.entry.worktree_id, pending.entry.rel_path)
					window.project_setting_file_buffers[key] = reply.object_id
					cx.attach(window.id, reply.object_id)
					cx.windows[window.id] = window
				}
			}
			begin_settings_parse(mut pending, reply.text, mut cx)
		}
		'reload' {
			cx.buffers[pending.buffer] = BufferSnapshot{ id: pending.buffer, text: reply.text }
			begin_settings_parse(mut pending, reply.text, mut cx)
		}
		'parse' {
			pending.original_content = reply.settings.clone()
			pending.updated_content = reply.settings.clone()
			pending.entry.update.apply(mut pending.updated_content, &cx) or {
				cx.log_error(err.msg())
				start_save(mut pending, mut cx)
				cx.update_queue.active = pending
				return
			}
			pending.stage = 'rewrite'
			pending.request_id = cx.request(NativeRequest{ operation: .rewrite_settings, object_id: pending.buffer, text: pending.original_text, previous_settings: pending.original_content.clone(), settings: pending.updated_content.clone(), callback: 'advance_project_update' })
		}
		'rewrite' {
			cx.request(NativeRequest{ operation: .edit_buffer, object_id: pending.buffer, index: 0, end: pending.original_text.len, text: reply.text })
			cx.buffers[pending.buffer] = BufferSnapshot{ id: pending.buffer, text: reply.text }
			start_save(mut pending, mut cx)
		}
		'save' {
			release_update_leases(mut pending, mut cx)
			cx.update_queue.active = none
			process_next_project_update(mut cx)
			return
		}
		else { return }
	}
	cx.update_queue.active = pending
}

// The SettingsStore owns the user-file disk transaction. It calls this typed
// continuation with its parsed content before applying the requested edit.
pub fn complete_user_update_read(request_id u64, mut cx Host) {
	mut pending := (cx.update_queue.user_updates[request_id] or { return }).clone()
	reply := (cx.replies[request_id] or { return }).clone()
	if !reply.complete { return }
	cx.update_queue.user_updates.delete(request_id)
	cx.finish(request_id, false)
	if err := reply.error {
		cx.log_error(err)
		return
	}
	mut content := reply.settings.clone()
	pending.entry.update.apply(mut content, &cx) or {
		cx.log_error(err.msg())
		return
	}
	request := cx.request(NativeRequest{ operation: .update_user_settings, text: reply.text, settings: content, previous_settings: reply.settings.clone(), flag: true, callback: 'complete_user_update_write' })
	pending.request_id = request
	pending.stage = 'user_write'
	cx.update_queue.user_updates[request] = pending
}

pub fn complete_user_update_write(request_id u64, mut cx Host) {
	reply := (cx.replies[request_id] or { return }).clone()
	if !reply.complete { return }
	if request_id !in cx.update_queue.user_updates { return }
	cx.update_queue.user_updates.delete(request_id)
	cx.finish(request_id, false)
	if err := reply.error { cx.log_error(err) }
}

// Rust: settings_ui.rs:4976
pub fn update_project_setting_file(tree_id u64, path string, update SettingUpdate, window_id u64, mut cx Host) ! {
	original := if window := cx.windows[window_id] { window.original_window } else { none }
	project, tree := project_for_tree(original, tree_id, &cx) or { return error('Could not find project with worktree id: ${tree_id}') }
	entry := ProjectSettingsUpdateEntry{ worktree_id: tree_id, rel_path: path, settings_window: WeakEntity{ id: window_id, kind: .window }, project: WeakEntity{ id: project.id, kind: .project }, worktree: WeakEntity{ id: tree.entity, kind: .worktree }, update: update.clone() }
	enqueue_project_update(entry, mut cx)
}

fn project_buffer_key(id u64, path string) string { return '${id}:${path}' }
