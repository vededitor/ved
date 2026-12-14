// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import sync.arc

struct DesiredServer implements Owned {
	id            string
	configuration arc.Arc[contextserverstore.Configuration]
	directory     OptionalPath
}

pub fn available_context_servers_changed(owner &arc.Arc[contextserverstore.StoreCell]) ! {
	mut guard := owner.get().borrow_mut()
	if guard.data.update_tasks.len > 0 || guard.data.update_scheduling {
		guard.data.needs_update = true
		drop_owned(guard)
		return
	}
	guard.data.needs_update = false
	guard.data.update_scheduling = true
	drop_owned(guard)
	task := schedule(owner, JobData{ kind: .maintain }) or {
		mut failed := owner.get().borrow_mut()
		failed.data.update_scheduling = false
		drop_owned(failed)
		return err
	}
	mut write := owner.get().borrow_mut()
	write.data.update_tasks << task
	write.data.update_scheduling = false
	drop_owned(write)
}

fn (job &Job) maintain_and_complete() ! {
	job.maintain_servers() or { job.host.log_message('Error maintaining context servers: ${err.msg()}') }
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	populate_server_ids(&owner)
	job.host.notify(owner.get().id)
	job.control.get().finish()
	mut guard := owner.get().borrow_mut()
	mut completed := []Task{}
	for guard.data.update_tasks.len > 0 { completed << guard.data.update_tasks.pop() }
	needs_update := guard.data.needs_update
	drop_owned(guard)
	drop_owned(completed)
	if needs_update { available_context_servers_changed(&owner)! }
}

fn (job &Job) maintain_servers() ! {
	job.checkpoint()!
	// Don't start context servers if AI is disabled.
	if job.host.ai_disabled() {
		owner := job.target_owner()!
		defer { drop_owned(owner) }
		guard := owner.get().borrow_mut()
		mut ids := []string{}
		for i := 0; i < guard.data.servers.len; i++ { ids << guard.data.servers[i].id.clone() }
		drop_owned(guard)
		for id in ids { stop_server(&owner, &id) or {} }
		return
	}
	owner := job.target_owner()!
	guard := owner.get().borrow_mut()
	mut configured := guard.data.settings.clone()
	registry := guard.data.registry.clone()
	worktrees := guard.data.worktrees.clone()
	drop_owned(guard)
	drop_owned(owner)
	defer {
		drop_owned(registry)
		drop_owned(worktrees)
	}
	for id in job.host.registry_ids(registry.get()) {
		if settings_index(&configured, &id) < 0 {
			configured << SettingsEntry{ id: id, settings: Settings{ kind: .extension } }
		}
	}
	mut disabled := []string{}
	mut requests := []ConfigurationRequest{}
	defer { drop_owned(requests) }
	for i := 0; i < configured.len; i++ {
		if configured[i].settings.enabled {
			requests << begin_configuration(configured[i].settings.clone(), configured[i].id.clone(), &registry, &worktrees, &job.host)
		} else {
			disabled << configured[i].id.clone()
		}
	}
	// Begin every command before polling any: this is the source's join_all,
	// so one slow extension cannot postpone starting another resolution.
	for {
		job.checkpoint()!
		mut pending := false
		for i := 0; i < requests.len; i++ {
			poll_configuration(mut requests[i], &job.host)
			if !requests[i].done { pending = true }
		}
		if !pending { break }
		job.host.wait_io()!
	}
	job.checkpoint()!
	desired := job.plan_requests(mut requests, &disabled)!
	defer { drop_owned(desired) }
	// Creation is sequential after concurrent configuration resolution, just
	// as in the source. Each creation can independently fail and emit an error.
	for i := 0; i < desired.len; i++ {
		job.checkpoint()!
		if created := create_context_server(job.target.clone(), desired[i].id.clone(), desired[i].configuration.clone(), &job.host) {
			job.checkpoint()!
			live := job.target_owner()!
			mut write := live.get().borrow_mut()
			mut directories := []WorkingDirectory{}
			for j := 0; j < write.data.directories.len; j++ {
				if write.data.directories[j].id != desired[i].id {
					directories << write.data.directories[j].clone()
				}
			}
			directories << WorkingDirectory{ id: desired[i].id.clone(), path: desired[i].directory.clone() }
			write.data.directories = directories
			drop_owned(write)
			run_server(&live, created.server.clone(), created.configuration.clone())!
			drop_owned(created)
			drop_owned(live)
		} else {
			job.checkpoint()!
			live := job.target_owner()!
			job.host.log_message('${desired[i].id} context server failed to create: ${err.msg()}')
			job.host.emit(live.get().id, Event{ server_id: desired[i].id.clone(), status: Status{ kind: .error, errors: [arc.new(Text{ value: err.msg() })] } })
			job.host.notify(live.get().id)
			drop_owned(live)
		}
	}
}

fn (job &Job) plan_requests(mut requests []ConfigurationRequest, disabled &[]string) ![]DesiredServer {
	live := job.target_owner()!
	defer { drop_owned(live) }
	root := resolve_root_path(&live)
	mut desired := []DesiredServer{}
	mut guard2 := live.get().borrow_mut()
	is_remote := guard2.data.kind == .remote
	mut stops := []string{}
	mut removes := []string{}
	mut resolved_ids := []string{}
	for i := 0; i < requests.len; i++ {
		if requests[i].configurations.len > 0 { resolved_ids << requests[i].id.clone() }
	}
	for i := 0; i < guard2.data.servers.len; i++ {
		id := &guard2.data.servers[i].id
		// Missing desired entries are either explicitly disabled or removed.
		if *id !in resolved_ids {
			if *id in disabled { stops << id.clone() } else { removes << id.clone() }
		}
	}
	for i := 0; i < requests.len; i++ {
		if requests[i].configurations.len == 0 { continue }
		configuration := requests[i].configurations.pop()
		id := &requests[i].id
		index := server_index(guard2.data, id)
		stopped := index >= 0 && guard2.data.servers[index].kind == .stopped
		directory := working_directory_for(&configuration, root.clone(), is_remote)
		mut directory_matches := false
		for j := 0; j < guard2.data.directories.len; j++ {
			if guard2.data.directories[j].id == *id {
				directory_matches = paths_equal(&guard2.data.directories[j].path, &directory)
				break
			}
		}
		changed := index < 0 || !configuration_equal(guard2.data.servers[index].configuration.get(), &configuration)
		working_directory_changed := index >= 0 && !stopped && !directory_matches
		if changed || stopped || working_directory_changed {
			desired << DesiredServer{ id: id.clone(), configuration: arc.new(configuration), directory: directory }
			if index >= 0 && *id !in stops { stops << id.clone() }
		}
	}
	drop_owned(guard2)
	for id in stops { stop_server(&live, &id)! }
	for id in removes { remove_server(&live, &id)! }
	return desired
}
