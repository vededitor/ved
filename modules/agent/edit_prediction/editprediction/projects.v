// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

fn project_index(store &EditPredictionStore, id u64) ?int {
	for i, project in store.projects { if project.id == id { return i } }
	return none
}

fn registered_index(project &ProjectState, id u64) ?int {
	for i, buffer in project.registered_buffers { if buffer.entity_id == id { return i } }
	return none
}

fn watcher_index(project &ProjectState, worktree u64) ?int {
	for i, watcher in project.license_watchers { if watcher.worktree_id == worktree { return i } }
	return none
}

pub fn get_or_init_project(mut store EditPredictionStore, project &NativeHandle, mut host Host) !int {
	if index := project_index(store, project.id) { return index }
	excerpts := host.api.create(.excerpt_store, project.id)!
	weak_store := weak_store_handles(store)
	host.detached_subscriptions.values << host.api.subscribe(SubscriptionRequest{ kind: .excerpt_events, project: project.id, weak_store: weak_store.clone(), owners: retained(&excerpts) })!
	events := host.api.subscribe(SubscriptionRequest{ kind: .project_events, project: project.id, weak_store: weak_store.clone(), weak_project: [downgrade_native(project)] })!
	release := host.api.subscribe(SubscriptionRequest{ kind: .project_release, project: project.id, weak_store: weak_store.clone() })!
	index := store.projects.len
	store.projects << ProjectState{
		id:            project.id
		project:       [downgrade_native(project)]
		excerpt_store: retained(&excerpts)
		subscriptions: NativeOwners{
			values: [
				events,
				release,
			]
		}
	}
	return index
}

fn weak_store_handles(store &EditPredictionStore) []WeakHandle {
	if store.identity.values.len == 0 { return []WeakHandle{} }
	return [downgrade_native(&store.identity.values[0])]
}

pub fn register_project(mut store EditPredictionStore, project &NativeHandle, mut host Host) ! {
	_ = get_or_init_project(mut store, project, mut host)!
}

pub fn remove_project(mut store EditPredictionStore, id u64) {
	if index := project_index(store, id) { store.projects.delete(index) }
}

pub fn project_released(mut store EditPredictionStore, id u64, mut host Host) {
	remove_project(mut store, id)
	notify(mut host, store)
}

pub fn clear_history(mut store EditPredictionStore) {
	for mut project in store.projects { project_clear_history(mut project) }
}

pub fn edit_history_for_project(store &EditPredictionStore, id u64, api &NativeApi) StoredEvents {
	index := project_index(store, id) or { return StoredEvents{} }
	return project_events(&store.projects[index], api)
}

pub fn active_buffer(project &ProjectState, snapshot &ProjectSnapshot) ActiveBuffer {
	active := snapshot.active_entry or { return ActiveBuffer{} }
	for entry in snapshot.entries {
		if entry.id != active { continue }
		for buffer in snapshot.opened_buffers {
			if buffer.file.len == 0 || buffer.file[0].worktree_id != entry.path.worktree_id || buffer.file[0].relative_path != entry.path.path {
				continue
			}
			index := registered_index(project, buffer.entity_id) or { return ActiveBuffer{} }
			return ActiveBuffer{ buffer: [buffer.clone()], position: project.registered_buffers[index].last_position }
		}
	}
	return ActiveBuffer{}
}

pub fn file_context_for_path(mut project ProjectState, path ProjectPath, next_id u64) FileContextRef {
	mut found := -1
	for i, entry in project.file_contexts {
		if !project_path_equal(&entry.path, &path) { continue }
		found = i
		owners := upgrade_file_context(&entry.context, entry.id)
		if owners.values.len > 0 { return clone_file_context(&owners.values[0]) }
		break
	}
	context := new_file_context(next_id)
	entry := FileContextEntry{ id: next_id, path: path.clone(), context: downgrade_file_context(&context) }
	if found >= 0 { project.file_contexts[found] = entry } else { project.file_contexts << entry }
	return context
}

pub fn ensure_git_changed_file_sets_loading(context &FileContextRef, project &ProjectSnapshot, path &ProjectPath, api &NativeApi) ! {
	mut state := file_context_snapshot(context)
	if state.git_changed_file_sets.len > 0 || state.git_changed_file_sets_task.len > 0 { return }
	for repository in project.repositories {
		if !project_path_equal(&repository.path, path) { continue }
		ticket := api.start_task(TaskRequest{ kind: .git_history, repository: [repository.repository.clone()], paths: [repository.repository.path.clone()], commit_limit: git_changed_file_sets_commit_limit })!
		state.git_changed_file_sets_task = [share_task(ticket)]
		set_file_context(context, state)
		return
	}
	state.git_changed_file_sets = [GitChangedFileSets{}]
	set_file_context(context, state)
}

pub fn poll_git_changed_file_sets(context &FileContextRef, mut host Host) bool {
	mut state := file_context_snapshot(context)
	if state.git_changed_file_sets_task.len == 0 { return true }
	task := state.git_changed_file_sets_task[0].clone()
	reply := task_snapshot(&task, &host.api)
	if reply.status == .pending { return false }
	state.git_changed_file_sets_task.clear()
	if reply.status == .failed {
		emit(mut host, Effect{ kind: .log_trace, text: 'failed to receive git changed file sets: ${reply.error_message}' })
		log_error(mut host, 'failed to load git changed file sets')
		state.git_changed_file_sets.clear()
	} else if reply.git_file_sets.len == 0 {
		state.git_changed_file_sets = [GitChangedFileSets{}]
	} else {
		state.git_changed_file_sets = [reply.git_file_sets[reply.git_file_sets.len - 1].clone()]
	}
	set_file_context(context, state)
	return true
}

pub fn register_buffer(mut store EditPredictionStore, buffer &Buffer, project &NativeHandle, mut host Host) ! {
	i := get_or_init_project(mut store, project, mut host)!
	if buffer.file.len > 0 {
		push_recent_file(mut store.projects[i].recently_opened_files, RecentFile{ path: buffer.file[0].relative_path.clone() })
	}
	_ = register_buffer_impl(mut store.projects[i], buffer, project, weak_store_handles(store), mut host)!
}

pub fn register_buffer_impl(mut state ProjectState, buffer &Buffer, project &NativeHandle, weak_store []WeakHandle, mut host Host) !int {
	if buffer.file.len > 0 {
		worktree := buffer.file[0].worktree_id
		project_snapshot := host.api.read_project(project.id)!
		if worktree in project_snapshot.worktree_ids && watcher_index(state, worktree) == none {
			host.detached_subscriptions.values << host.api.subscribe(SubscriptionRequest{ kind: .worktree_release, project: project.id, worktree: worktree, weak_store: weak_store.clone() })!
			watcher := host.api.create(.license_watcher, worktree)!
			state.license_watchers << LicenseWatcher{ worktree_id: worktree, open_source: host.api.license_open_source(worktree)!, owners: retained(&watcher) }
		}
	}
	if i := registered_index(state, buffer.entity_id) { return i }
	edited := host.api.subscribe(SubscriptionRequest{ kind: .buffer_edited, buffer: buffer.entity_id, project: project.id, weak_project: [downgrade_native(project)], weak_store: weak_store.clone() })!
	release := host.api.subscribe(SubscriptionRequest{ kind: .buffer_release, buffer: buffer.entity_id, project: project.id, weak_store: weak_store.clone() })!
	index := state.registered_buffers.len
	state.registered_buffers << RegisteredBuffer{
		entity_id:     buffer.entity_id
		file:          buffer.file.clone()
		snapshot:      buffer.text.clone()
		subscriptions: NativeOwners{
			values: [
				edited,
				release,
			]
		}
	}
	return index
}

pub fn buffer_released(mut store EditPredictionStore, project_id u64, buffer_id u64, remote_id u64, api &NativeApi) {
	i := project_index(store, project_id) or { return }
	state := store.projects[i].clone()
	if j := registered_index(&state, buffer_id) { store.projects[i].registered_buffers.delete(j) }
	if store.projects[i].last_event.len > 0 && store.projects[i].last_event[0].new_snapshot.buffer_id == remote_id {
		finalize_last_event(mut store.projects[i], api)
	}
}

pub fn worktree_released(mut store EditPredictionStore, project_id u64, worktree u64) {
	i := project_index(store, project_id) or { return }
	state := store.projects[i].clone()
	if j := watcher_index(&state, worktree) { store.projects[i].license_watchers.delete(j) }
}

pub fn buffer_edited(mut store EditPredictionStore, project &WeakHandle, buffer &Buffer, source string, local bool, mut host Host) ! {
	owners := upgrade_native(project)
	if owners.values.len == 0 { return }
	i := get_or_init_project(mut store, &owners.values[0], mut host)!
	store.projects[i].last_edit_source = some_string(source)
	report_changes_for_buffer(mut store, buffer, &owners.values[0], false, local, mut host)!
}

pub enum ProjectEventKind {
	buffer_edited
	active_entry_changed
	other
}

pub struct ProjectEvent implements IClone {
pub:
	kind         ProjectEventKind
	source       string
	active_entry ?u64
}

pub fn handle_project_event(mut store EditPredictionStore, project &NativeHandle, event &ProjectEvent, mut host Host) ! {
	if !is_ep_store_provider(host.settings.provider) { return }
	if event.kind == .buffer_edited {
		i := get_or_init_project(mut store, project, mut host)!
		store.projects[i].last_edit_source = some_string(event.source.clone())
		return
	}
	if event.kind != .active_entry_changed { return }
	active := event.active_entry or { return }
	i := project_index(store, project.id) or { return }
	snapshot := host.api.read_project(project.id)!
	for entry in snapshot.entries {
		if entry.id != active { continue }
		mut cursor := ?u64(none)
		for buffer in snapshot.opened_buffers {
			if buffer.file.len == 0 || buffer.file[0].worktree_id != entry.path.worktree_id || buffer.file[0].relative_path != entry.path.path {
				continue
			}
			state := store.projects[i].clone()
			if j := registered_index(&state, buffer.entity_id) {
				if position := state.registered_buffers[j].last_position {
					cursor = text.anchor_offset(&buffer.text, position)
				}
			}
			break
		}
		recent := RecentFile{ path: entry.path.path.clone(), cursor_position: cursor }
		mut can_collect := false
		for watcher in store.projects[i].license_watchers {
			if watcher.worktree_id == entry.path.worktree_id {
				can_collect = host.api.license_open_source(watcher.worktree_id)!
				break
			}
		}
		for mut capture in store.projects[i].pending_captures {
			if capture.sample.len == 0 { continue }
			if can_collect {
				push_recent_file(mut capture.sample[0].navigation_history, recent.clone())
			} else {
				capture.sample.clear()
			}
		}
		push_recent_file(mut store.projects[i].recently_viewed_files, recent.clone())
		return
	}
}

pub enum ExcerptEventKind {
	started
	finished
}

pub struct ExcerptEvent implements Copy {
pub:
	kind         ExcerptEventKind
	cache_hits   u64
	cache_misses u64
	mean_latency Duration
	max_latency  Duration
}

pub fn handle_excerpt_store_event(store &EditPredictionStore, project_id u64, event ExcerptEvent, mut host Host) {
	i := project_index(store, project_id) or { return }
	if store.projects[i].debug_channel.values.len == 0 { return }
	mut metadata := []DebugMetadata{}
	if event.kind == .finished {
		metadata = [
			DebugMetadata{ label: 'Cache Hits', value: '${event.cache_hits}/${event.cache_hits + event.cache_misses}' },
			DebugMetadata{ label: 'Max LSP Time', value: '${duration_millis_decimal(event.max_latency)} ms' },
			DebugMetadata{ label: 'Mean LSP Time', value: '${duration_millis_decimal(event.mean_latency)} ms' },
		]
	}
	emit(mut host, Effect{
		kind:   .send_debug
		target: owner_id(&store.projects[i].debug_channel)
		debug:  [DebugEvent{
			kind:       if event.kind == .started {
				.context_started
			} else {
				.context_finished
			}
			project_id: project_id
			timestamp:  host.now_ns
			metadata:   metadata
		}]
	})
}

pub fn debug_info(mut store EditPredictionStore, project &NativeHandle, mut host Host) !NativeHandle {
	i := get_or_init_project(mut store, project, mut host)!
	channel := host.api.create(.channel, project.id)!
	store.projects[i].debug_channel = retained(&channel)
	return channel
}

pub fn context_for_project_with_buffers(store &EditPredictionStore, project_id u64, api &NativeApi) !RelatedFiles {
	i := project_index(store, project_id) or { return RelatedFiles{} }
	return api.related_files(owner_id(&store.projects[i].excerpt_store))
}

pub fn context_for_project(store &EditPredictionStore, project_id u64, api &NativeApi) !RelatedFiles {
	files := context_for_project_with_buffers(store, project_id, api)!
	mut result := []RelatedFile{}
	for file in files.values {
		mut retained_file := file.clone()
		retained_file.in_open_source_repo = file.buffer.len > 0 && is_file_open_source(store, project_id, &file.buffer[0].file, api)
		result << retained_file
	}
	return RelatedFiles{ values: result }
}

pub fn is_file_open_source(store &EditPredictionStore, project_id u64, files &[]File, api &NativeApi) bool {
	if files.len == 0 || !files[0].local || files[0].private { return false }
	i := project_index(store, project_id) or { return false }
	return file_watched_open_source(files, &store.projects[i].license_watchers, api)
}

pub fn copilot_for_project(store &EditPredictionStore, project_id u64) NativeOwners {
	i := project_index(store, project_id) or { return NativeOwners{} }
	return store.projects[i].copilot.clone()
}

pub fn start_copilot_for_project(mut store EditPredictionStore, project &NativeHandle, mut host Host) !NativeOwners {
	if host.settings.disable_ai { return NativeOwners{} }
	i := get_or_init_project(mut store, project, mut host)!
	if store.projects[i].copilot.values.len > 0 { return store.projects[i].copilot.clone() }
	snapshot := host.api.read_project(project.id)!
	if snapshot.node_runtime.values.len == 0 { return NativeOwners{} }
	copilot := host.api.create_copilot(CopilotRequest{ language_server_id: host.api.next_language_server_id(project.id), project: retained(project), node_runtime: snapshot.node_runtime.clone(), filesystem: snapshot.filesystem.clone() })!
	store.projects[i].copilot = retained(&copilot)
	return retained(&copilot)
}

pub fn workspace_copilot_for_project(globals &Globals, project &NativeHandle, mut host Host) !NativeOwners {
	if globals.stores.len == 0 { return NativeOwners{} }
	mut core := globals.stores[0].owner.get()
	lock core.state {
		return start_copilot_for_project(mut core.state.values[0], project, mut host)
	}
}

pub fn reinstall_copilot(globals &Globals, project &NativeHandle, mut host Host) ! {
	owners := workspace_copilot_for_project(globals, project, mut host)!
	if owners.values.len > 0 {
		host.api.effect(Effect{ kind: .reinstall_copilot, target: project.id, owners: owners.clone() })!
	}
}

pub fn set_recent_paths_for_project(mut store EditPredictionStore, project &NativeHandle, paths []string, mut host Host) ! {
	i := get_or_init_project(mut store, project, mut host)!
	mut recent := []RecentFile{}
	for path in paths { recent << RecentFile{ path: path.clone() } }
	store.projects[i].recently_viewed_files = recent
}
