// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

pub fn request_prediction(mut store EditPredictionStore, project &NativeHandle, buffer &Buffer, position text.Anchor, trigger Trigger, mut host Host) !RequestContinuation {
	return request_prediction_internal(mut store, project, buffer, position, trigger, mut host)
}

pub fn request_prediction_internal(mut store EditPredictionStore, project &NativeHandle, buffer &Buffer, position text.Anchor, trigger Trigger, mut host Host) !RequestContinuation {
	cloud_zeta := store.model.kind == .zeta && host.settings.provider !in [.ollama, .open_ai]
	if cloud_zeta && (!host.user.has_credentials || host.user.no_active_subscription) {
		return RequestContinuation{ completed: true }
	}
	if cloud_zeta && request_backoff_active(mut store, host.now_ns) {
		emit(mut host, Effect{ kind: .log_debug, text: 'Skipping Zeta edit prediction request while backing off after Cloud timeout' })
		return RequestContinuation{ completed: true }
	}
	i := get_or_init_project(mut store, project, mut host)!
	state := store.projects[i].clone()
	history := project_events(&state, &host.api)
	boundary := capture_prompt_boundary(&state)
	mut events := []SharedEvent{}
	mut all_events_open := true
	for event in history.values {
		events << clone_event(&event.event)
		payload := event_snapshot(&event.event)
		all_events_open = all_events_open && payload.in_open_source_repo
	}
	cursor := text.anchor_point(&buffer.text, position)
	diagnostics := text.PointRange{ start: text.Point{ row: saturating_sub_u32(cursor.row, 20) }, end: text.Point{ row: cursor.row + 20 } }
	related := context_for_project(store, project.id, &host.api)!
	mut all_related_open := true
	for file in related.values { all_related_open = all_related_open && file.in_open_source_repo }
	allow_jump := cloud_zeta && host.feature_jumps
	mode := host.api.file_mode(buffer, host.settings.mode)
	snapshot := host.api.read_project(project.id)!
	mut repo_url := OptionalString{}
	mut revision := OptionalString{}
	if buffer.file.len > 0 {
		for entry in snapshot.repositories {
			if entry.path.worktree_id != buffer.file[0].worktree_id || entry.path.path != buffer.file[0].relative_path {
				continue
			}
			repo_url = if entry.repository.origin_url.present {
				entry.repository.origin_url.clone()
			} else {
				entry.repository.upstream_url.clone()
			}
			revision = entry.repository.head_sha.clone()
			break
		}
	}
	staff_repo := host.user.staff && repo_url.present && is_zed_industries_repo(repo_url.value)
	open_source := staff_repo || (is_file_open_source(store, project.id, &buffer.file, &host.api) && all_events_open && all_related_open)
	can_collect := !host.test_build && open_source && is_data_collection_enabled(store, &host) && store.model.kind == .zeta
	mut editable_context := []SharedTask{}
	if allow_jump {
		editable_context << collect_editable_context(store, project, buffer, position, []string{}, [
			'current_file',
			'edit_history',
		], &host.api)!
	}
	inputs := ModelInput{ project: retained(project), buffer: buffer.clone(), snapshot: buffer.text.clone(), position: position, events: events, stored_events: history.values.clone(), related_files: related.values.clone(), editable_context: editable_context, mode: mode, trigger: trigger, diagnostic_search_range: diagnostics, debug_channel: state.debug_channel.clone(), can_collect_data: can_collect, is_open_source: open_source, allow_jump: allow_jump }
	mut context_task := []SharedTask{}
	if store.model.kind == .zeta && can_collect {
		editable := collect_editable_context(store, project, buffer, position, []string{}, [
			'current_file',
			'edit_history',
		], &host.api)!
		captures := host.api.capture_context(TaskRequest{ kind: .captured_context, project: retained(project), buffer: [buffer.clone()], position: position, stored_events: history.values.clone(), repo_url: repo_url.clone(), revision: revision.clone(), context: [editable] })!
		assert captures.values.len <= 1
		if captures.values.len > 0 { context_task << share_task(captures.values[0].clone()) }
	}
	request := TaskRequest{
		kind:                 .prediction
		model:                store.model.clone()
		model_input:          [inputs]
		context:              context_task
		prompt_boundary:      if store.model.kind == .zeta {
			[boundary]
		} else {
			[]PromptHistoryBoundary{}
		}
		repo_url:             repo_url.clone()
		credentials:          if store.model.kind == .mercury {
			store.credentials.clone()
		} else {
			NativeOwners{}
		}
		raw_config:           if store.model.kind == .zeta {
			store.raw_config.clone()
		} else {
			[]Zeta2RawConfig{}
		}
		preferred_experiment: store.preferred_experiment.clone()
		client:               store.client.clone()
		token:                store.llm_token.clone()
		organization_id:      host.user.organization_id.clone()
		weak_store:           weak_store_handles(store)
	}
	provider_task := host.api.start_task(request)!
	return RequestContinuation{ task: [share_task(provider_task)] }
}

pub fn poll_request_prediction(mut request RequestContinuation, api &NativeApi) bool {
	if request.completed { return true }
	if request.task.len == 0 {
		request.completed = true
		return true
	}
	task := request.task[0].clone()
	reply := task_snapshot(&task, api)
	if reply.status == .pending { return false }
	request.task.clear()
	request.completed = true
	if reply.status == .failed {
		request.error_message = reply.error_message.clone()
	} else {
		request.result = reply.prediction.clone()
	}
	return true
}

fn capture_prompt_boundary(state &ProjectState) PromptHistoryBoundary {
	if state.last_event.len == 0 {
		return PromptHistoryBoundary{ first_event_sequence: state.next_event_sequence }
	}
	return PromptHistoryBoundary{ first_event_sequence: state.last_event[0].sequence, snapshot: [state.last_event[0].new_snapshot.clone()] }
}

pub fn refresh_context(mut store EditPredictionStore, project &NativeHandle, buffer &Buffer, position text.Anchor, mut host Host) ! {
	i := get_or_init_project(mut store, project, mut host)!
	host.api.effect(Effect{ kind: .refresh_context, target: owner_id(&store.projects[i].excerpt_store), position: position, owners: buffer.owners.clone() })!
}

pub fn collect_editable_context(store &EditPredictionStore, project &NativeHandle, buffer &Buffer, position text.Anchor, oracle_targets []string, sources []string, api &NativeApi) !SharedTask {
	snapshot := api.read_project(project.id)!
	history := edit_history_for_project(store, project.id, api)
	mut entries := []EditHistoryContextEntry{}
	for event in history.values {
		mut selected := -1
		for i, opened in snapshot.opened_buffers {
			if opened.text.buffer_id == event.old_snapshot.buffer_id { selected = i }
		}
		if selected >= 0 {
			entries << EditHistoryContextEntry{ buffer: snapshot.opened_buffers[selected].clone(), range: text.copy_anchor_range(event.total_edit_range) }
		}
	}
	ticket := api.start_task(TaskRequest{ kind: .editable_context, project: retained(project), buffer: [buffer.clone()], position: position, history: entries, oracle_targets: oracle_targets.clone(), sources: sources.clone() })!
	return share_task(ticket)
}
