// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

/// `old_file` is given when saving the buffer to a new path, holding the file the buffer had
/// before, if any.
fn save_local_buffer(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource], worktree arc.Arc[bufferstore.Resource], path arc.Arc[bufferstore.Path], old_file_given bool, old_files []arc.Arc[bufferstore.File]) Task {
	info_owner := arc.new(owner.get().host.buffer_info(buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	changed := old_file_given || (info.files.len > 0 && info.files[0].get().disk.kind == .new_file)
	future := owner.get().host.begin(NativeRequest{ kind: .write_file, owners: [worktree], saves: [SaveFile{ path: path, text: info.text.clone(), line_ending: info.line_ending, encoding: info.encoding.clone(), has_bom: info.has_bom }] }) or { return ready_task(failed_result(err)) }
	return schedule(owner, JobData{ kind: .save_local, id: info.buffer_id, buffers: [buffer.clone()], native: [future], versions: [info.version.clone()], changed_file: changed, old_file_given: old_file_given, old_files: old_files })
}

fn local_save_buffer(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource]) Task {
	info_owner := arc.new(owner.get().host.buffer_info(buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	if info.files.len == 0 || !info.files[0].get().is_project_file {
		return failed_task("buffer doesn't have a file")
	}
	file := info.files[0].get()
	return save_local_buffer(owner, buffer, file.worktree.clone(), file.path.clone(), false, [])
}

fn local_save_buffer_as(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource], path ProjectPath) Task {
	worktree := worktree_for(owner, path.worktree_id) or { return failed_task('no such worktree') }
	info_owner := arc.new(owner.get().host.buffer_info(buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	return save_local_buffer(owner, buffer, worktree, path.path.clone(), true, clone_files(&info.files))
}

fn (job &Job) finish_local_save() ! {
	poll := job.native(&job.data.get().native[0])!
	defer { drop_owned(poll) }
	if poll.files.len == 0 { return error('write_file returned no file') }
	file := poll.files[0].get()
	mtime := file.disk.mtime
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	if downstream := downstream_for(&owner) {
		defer { drop_owned(downstream) }
		if job.data.get().changed_file {
			update := Message{ kind: .update_file, project_id: downstream.project_id, buffer_id: job.data.get().id, files: [job.host.file_to_proto(file)] }
			job.host.send(&downstream.client, &update) or { job.host.log_message(err.msg()) }
		}
		saved := Message{ kind: .saved, project_id: downstream.project_id, buffer_id: job.data.get().id, version: job.data.get().versions[0].clone(), mtime: mtime }
		job.host.send(&downstream.client, &saved) or { job.host.log_message(err.msg()) }
	}
	if job.data.get().changed_file {
		job.host.file_updated(&job.data.get().buffers[0], poll.files[0].clone())
	}
	// Report the new path before the save, so that observers like language servers know
	// the document by its new path when they learn about the save.
	if job.data.get().old_file_given {
		did_change_buffer_file_path(&owner, &job.data.get().buffers[0], clone_files(&job.data.get().old_files))
	}
	job.host.did_save(&job.data.get().buffers[0], &job.data.get().versions[0], mtime)
}

pub fn subscribe_to_worktree(owner &arc.Arc[bufferstore.StoreCell], worktree &arc.Arc[bufferstore.Resource]) {
	subscription := owner.get().host.subscribe(SubscriptionSpec{ kind: .worktree, target: owner.downgrade(), source_id: worktree.get().id })
	owner.get().host.detach_subscription(subscription)
}

pub fn worktree_added(target &arc.Weak[bufferstore.StoreCell], worktree &arc.Arc[bufferstore.Resource]) {
	if owner := target.upgrade() {
		subscribe_to_worktree(&owner, worktree)
		drop_owned(owner)
	}
}

pub fn local_worktree_entries_changed(owner &arc.Arc[bufferstore.StoreCell], worktree &arc.Arc[bufferstore.Resource], changes &[]PathChange) {
	if !owner.get().host.worktree_is_local(worktree) { return }
	snapshot := owner.get().host.worktree_snapshot(worktree)
	for i := 0; i < changes.len; i++ {
		local_worktree_entry_changed(owner, changes[i].entry_id, &changes[i].path, worktree, &snapshot)
	}
}

fn entry_for_id(snapshot &Snapshot, id u64) int {
	for i := 0; i < snapshot.entries.len; i++ { if snapshot.entries[i].id == id { return i } }
	return -1
}

fn entry_for_path(snapshot &Snapshot, path &string) int {
	for i := 0; i < snapshot.entries.len; i++ {
		if snapshot.entries[i].path.get().value == *path { return i }
	}
	return -1
}

pub fn unloaded_ancestor_hides_path(snapshot &Snapshot, path &Path) bool {
	mut current := path.value.clone()
	for current.len > 0 {
		if position := current.last_index('/') {
			current = current[..position].clone()
		} else {
			current = ''
		}
		index := entry_for_path(snapshot, &current)
		if index >= 0 { return snapshot.entries[index].kind == .unloaded_dir }
	}
	return false
}

pub fn local_worktree_entry_changed(owner &arc.Arc[bufferstore.StoreCell], entry_id u64, path &arc.Arc[bufferstore.Path], worktree &arc.Arc[bufferstore.Resource], snapshot &Snapshot) {
	project_location := ProjectPath{ worktree_id: snapshot.worktree_id, path: path.clone() }
	guard := owner.get().borrow_mut()
	by_entry := if guard.data.kind == .local { entry_index(guard.data, entry_id) } else { -1 }
	by_path := path_index(guard.data, &project_location)
	if by_entry < 0 && by_path < 0 {
		drop_owned(guard)
		return
	}
	id := if by_entry >= 0 {
		guard.data.entries[by_entry].buffer_id
	} else {
		guard.data.paths[by_path].buffer_id
	}
	drop_owned(guard)
	buffer := get(owner, id) or {
		mut locked := owner.get().borrow_mut()
		old := take_opened(mut locked.data, opened_index(locked.data, id))
		remove_nonsearchable(mut locked.data, id)
		old_path := take_path(mut locked.data, path_index(locked.data, &project_location))
		if locked.data.kind == .local {
			index := entry_index(locked.data, entry_id)
			if index >= 0 { locked.data.entries.delete(index) }
		}
		drop_owned(locked)
		drop_owned(old)
		drop_owned(old_path)
		return
	}
	defer { drop_owned(buffer) }
	if entry_for_id(snapshot, entry_id) < 0 && entry_for_path(snapshot, &path.get().value) < 0 && unloaded_ancestor_hides_path(snapshot, path.get()) {
		if !owner.get().host.worktree_is_local(worktree) { return }
		future := owner.get().host.begin(NativeRequest{ kind: .refresh_entries, owners: [worktree.clone()], paths: [path.clone()] }) or {
			owner.get().host.log_message(err.msg())
			return
		}
		task := schedule(owner, JobData{ kind: .refresh_entry, paths: [project_location.clone()], clients: [worktree.clone()], entry_id: entry_id, native: [future] })
		owner.get().host.detach(task)
		return
	}
	info_owner := arc.new(owner.get().host.buffer_info(&buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	if info.files.len == 0 || !info.files[0].get().is_project_file { return }
	old := info.files[0].get()
	if old.worktree.get().id != worktree.get().id { return }
	by_old_id := if old_entry_id := old.entry_id {
		entry_for_id(snapshot, old_entry_id)
	} else {
		-1
	}
	index := if by_old_id >= 0 {
		by_old_id
	} else {
		entry_for_path(snapshot, &old.path.get().value)
	}
	new_file := file_for_entry(old, worktree, snapshot, index)
	if files_equal(&new_file, old) { return }
	path_changed := new_file.path.get().value != old.path.get().value
	if path_changed {
		remove_path(owner, &ProjectPath{ worktree_id: old.worktree_id, path: old.path.clone() }, none)
	}
	mut locked := owner.get().borrow_mut()
	if path_changed {
		set_path(mut locked.data, ProjectPath{ worktree_id: new_file.worktree_id, path: new_file.path.clone() }, id)
	}
	if locked.data.kind != .local {
		drop_owned(locked)
		return
	}
	if new_file.entry_id != old.entry_id {
		if old_id := old.entry_id {
			old_index := entry_index(locked.data, old_id)
			if old_index >= 0 { locked.data.entries.delete(old_index) }
		}
		if new_id := new_file.entry_id { set_entry(mut locked.data, new_id, id) }
	}
	drop_owned(locked)
	if downstream := downstream_for(owner) {
		message := Message{ kind: .update_file, project_id: downstream.project_id, buffer_id: id, files: [owner.get().host.file_to_proto(&new_file)] }
		owner.get().host.send(&downstream.client, &message) or {}
		drop_owned(downstream)
	}
	owner.get().host.file_updated(&buffer, arc.new(new_file))
	if path_changed {
		owner.get().host.emit(owner.get().id, Event{ kind: .buffer_changed_file_path, buffer_id: id, buffers: [buffer.clone()], old_files: clone_files(&info.files) })
	}
}

fn file_for_entry(old &File, worktree &arc.Arc[bufferstore.Resource], snapshot &Snapshot, index int) File {
	if index >= 0 {
		entry := &snapshot.entries[index]
		return File{
			worktree:    worktree.clone()
			worktree_id: snapshot.worktree_id
			path:        entry.path.clone()
			disk:        if mtime := entry.mtime {
				DiskState{ kind: .present, mtime: mtime, size: entry.size }
			} else {
				old.disk
			}
			entry_id:    entry.id
			is_local:    true
			is_private:  entry.is_private
		}
	}
	return File{ worktree: worktree.clone(), worktree_id: snapshot.worktree_id, path: old.path.clone(), disk: DiskState{ kind: .deleted }, entry_id: old.entry_id, is_local: true, is_private: old.is_private }
}

fn (job &Job) finish_refresh_entry() ! {
	poll := job.native(&job.data.get().native[0])!
	drop_owned(poll)
	if owner := job.target.upgrade() {
		defer { drop_owned(owner) }
		snapshot := job.host.worktree_snapshot(&job.data.get().clients[0])
		path := &job.data.get().paths[0].path
		if unloaded_ancestor_hides_path(&snapshot, path.get()) {
			job.host.log_message('buffer path ${path.get().value} is still hidden by an unloaded directory after a refresh')
		} else {
			local_worktree_entry_changed(&owner, job.data.get().entry_id, path, &job.data.get().clients[0], &snapshot)
		}
	}
}

fn local_open_buffer(owner &arc.Arc[bufferstore.StoreCell], path &ProjectPath, worktree arc.Arc[bufferstore.Resource]) Task {
	future := owner.get().host.begin(NativeRequest{ kind: .load_file, owners: [worktree.clone()], paths: [path.path.clone()] }) or { return ready_task(failed_result(err)) }
	return schedule(owner, JobData{ kind: .open_local, paths: [path.clone()], clients: [worktree], native: [future] })
}

fn (job &Job) finish_local_open() !TaskResult {
	buffer := job.load_local_buffer()!
	defer { drop_owned(buffer) }
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	add_buffer(&owner, buffer.clone())!
	info_owner := arc.new(job.host.buffer_info(&buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	if info.files.len > 0 && info.files[0].get().is_project_file {
		file := info.files[0].get()
		project_location := ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }
		// Check if the file should be read-only based on settings
		query := ReadOnlyQuery{
			worktree_id: file.worktree_id
			absolute:    file.path.get().value.len == 0
			path:        if file.path.get().value.len == 0 {
				job.host.file_full_path(file)
			} else {
				file.path.get().value.clone()
			}
		}
		if job.host.path_read_only(&query) { job.host.set_capability(&buffer, .read) }
		mut guard := owner.get().borrow_mut()
		set_path(mut guard.data, project_location, info.buffer_id)
		if entry_id := file.entry_id { set_entry(mut guard.data, entry_id, info.buffer_id) }
		drop_owned(guard)
	}
	return TaskResult{ done: true, buffers: [buffer.clone()] }
}

fn (job &Job) load_local_buffer() !arc.Arc[bufferstore.Resource] {
	poll := job.native(&job.data.get().native[0]) or {
		if is_not_found_error(err) { return job.new_missing_file() }
		return err
	}
	defer { drop_owned(poll) }
	if poll.loaded.len == 0 { return error('load_file returned no file') }
	return job.build_loaded(&poll.loaded[0])!
}

fn (job &Job) build_loaded(loaded &LoadedFile) !arc.Arc[bufferstore.Resource] {
	mut reservation := job.host.reserve_buffer()
	if reservation.resources.len == 0 { return error('buffer reservation has no native owner') }
	text := job.host.text_buffer(&TextBuild{ buffer_id: reservation.id, normalize: true, text: loaded.text.clone(), line_ending: loaded.line_ending })
	buffer := job.host.build_buffer(BufferBuild{
		buffer_id:   reservation.id
		text_buffer: text
		reservation: reservation.resources.pop()
		files:       [loaded.file.clone()]
		capability:  if loaded.is_writable {
			Capability.read_write
		} else {
			Capability.read
		}
	})
	job.host.set_encoding(&buffer, &loaded.encoding, loaded.has_bom)
	return buffer
}

fn (job &Job) new_missing_file() arc.Arc[bufferstore.Resource] {
	mut reservation := job.host.reserve_buffer()
	assert reservation.resources.len > 0
	text := job.host.text_buffer(&TextBuild{ buffer_id: reservation.id, normalize: false, text: '' })
	file := arc.new(File{ worktree: job.data.get().clients[0].clone(), worktree_id: job.data.get().paths[0].worktree_id, path: job.data.get().paths[0].path.clone(), disk: DiskState{ kind: .new_file }, is_local: true })
	buffer := job.host.build_buffer(BufferBuild{ buffer_id: reservation.id, text_buffer: text, reservation: reservation.resources.pop(), files: [file], capability: .read_write })
	apply_initial_line_ending(&buffer, &job.host)
	return buffer
}

fn local_create_buffer(owner &arc.Arc[bufferstore.StoreCell], languages []arc.Arc[bufferstore.Resource], searchable bool) Task {
	return schedule(owner, JobData{ kind: .create_local, languages: languages, searchable: searchable })
}

fn local_reload_buffers(owner &arc.Arc[bufferstore.StoreCell], active []arc.Arc[bufferstore.Resource], push_history bool) Task {
	return schedule(owner, JobData{ kind: .reload_local, buffers: active, push_history: push_history })
}

fn (job &Job) finish_local_reload() !TaskResult {
	mut transaction := ProjectTransaction{}
	job.fill_local_reload(mut transaction)!
	return TaskResult{ done: true, transaction: transaction }
}

fn (job &Job) fill_local_reload(mut transaction ProjectTransaction) ! {
	for i := 0; i < job.data.get().buffers.len; i++ {
		reload_poll := job.begin(NativeRequest{ kind: .reload, owners: [job.data.get().buffers[i].clone()] })!
		if reload_poll.transactions.len > 0 {
			if !job.data.get().push_history {
				job.host.forget_transaction(&job.data.get().buffers[i], reload_poll.transactions[0].id)
			}
			put_transaction(mut transaction, job.data.get().buffers[i].clone(), reload_poll.transactions[0].clone())
		}
		drop_owned(reload_poll)
	}
}

pub fn create_local_buffer(owner &arc.Arc[bufferstore.StoreCell], text string, languages []arc.Arc[bufferstore.Resource], searchable bool) arc.Arc[bufferstore.Resource] {
	defer { drop_owned(languages) }
	buffer := owner.get().host.local_buffer(&text)
	set_buffer_language(&buffer, &languages, &owner.get().host)
	apply_initial_line_ending(&buffer, &owner.get().host)
	add_buffer(owner, buffer.clone()) or { owner.get().host.log_message(err.msg()) }
	info_owner := arc.new(owner.get().host.buffer_info(&buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	if !searchable { mark_nonsearchable(owner, info.buffer_id) }
	if info.files.len > 0 && info.files[0].get().is_project_file {
		file := info.files[0].get()
		mut guard := owner.get().borrow_mut()
		set_path(mut guard.data, ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }, info.buffer_id)
		if guard.data.kind == .local {
			if id := file.entry_id { set_entry(mut guard.data, id, info.buffer_id) }
			drop_owned(guard)
		} else {
			drop_owned(guard)
			panic('Buffer store must be local')
		}
	}
	return buffer
}
