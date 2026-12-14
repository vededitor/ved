// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import modules.agent.contextserveroauth as oauth
import sync.arc

pub enum JobKind {
	start_settings
	start
	watch
	auth_challenge
	authenticate
	submit_secret
	clear_session
	logout
	maintain
	persist
}

struct JobData implements Owned {
	kind           JobKind
	id             string
	servers        []arc.Arc[contextserverstore.Server]
	configurations []arc.Arc[contextserverstore.Configuration]
	discoveries    []arc.Arc[oauth.OAuthDiscovery]
	challenges     []oauth.WwwAuthenticate
	secret         string
	global_timeout u64
	resources      []arc.Arc[contextserverstore.Resource]
	native         []Resource
	url            oauth.Url
}

pub struct Job implements Owned, Drop {
	target  arc.Weak[contextserverstore.StoreCell]
	control arc.Arc[contextserverstore.Control]
	data    arc.Arc[contextserverstore.JobData]
	host    Host
mut:
	released bool
}

@[markused]
fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	job.target.drop()
	job.control.drop()
	job.data.drop()
}

fn schedule(owner &arc.Arc[contextserverstore.StoreCell], data JobData) !Task {
	return schedule_weak(owner.downgrade(), data, &owner.get().host)!
}

fn schedule_weak(target arc.Weak[contextserverstore.StoreCell], data JobData, host &Host) !Task {
	control := new_control()
	job := Job{ target: target, control: control.clone(), data: arc.new(data), host: *host }
	native := host.enqueue(job)!
	return Task{ lease: arc.new(TaskLease{ control: control, native: native }) }
}

pub fn run_job(job Job) {
	defer { drop_owned(job) }
	job.execute() or { job.host.log_message(err.msg()) }
	job.control.get().finish()
}

fn (job &Job) checkpoint() ! { job.control.get().checkpoint()! }

fn (job &Job) target_owner() !arc.Arc[contextserverstore.StoreCell] {
	job.checkpoint()!
	return job.target.upgrade() or { return error('Context server store dropped') }
}

fn (job &Job) publish(state ServerState) ! {
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	// Replacing this job's state drops its task. The continuation has finished
	// before that replacement, so its own lease need not cancel completed work.
	job.control.get().finish()
	update_server_state(&owner, state)
}

fn (job &Job) execute() ! {
	job.checkpoint()!
	match job.data.get().kind {
		.start_settings { job.start_from_settings()! }
		.start {
			if _ := job.host.start(&job.data.get().servers[0]) {
				job.checkpoint()!
				assert job.host.has_client(job.data.get().servers[0].get())
				watch := watch_transport_shutdown(job.target.clone(), job.data.get().servers[0].clone(), &job.host)!
				job.publish(ServerState{ id: job.data.get().id.clone(), kind: .running, server: job.data.get().servers[0].clone(), configuration: job.data.get().configurations[0].clone(), tasks: [watch] })!
			} else {
				job.checkpoint()!
				job.publish(job.resolve_start_failure(err.msg())!)!
			}
		}
		.watch { job.watch_shutdown()! }
		.auth_challenge {
			state := job.resolve_auth_required(&job.data.get().challenges[0])!
			job.publish(state)!
		}
		.authenticate, .submit_secret { job.authenticate()! }
		.clear_session, .logout {
			credentials := job.host.credentials()
			defer { drop_owned(credentials) }
			url := &job.data.get().configurations[0].get().url
			clear_session(&credentials, url, &job.host) or { job.host.log_message('${job.data.get().id} failed to clear OAuth session: ${err.msg()}') }
			job.checkpoint()!
			if job.data.get().kind == .logout {
				clear_client_secret(&credentials, url, &job.host) or { job.host.log_message(err.msg()) }
				job.checkpoint()!
				owner := job.target_owner()!
				defer { drop_owned(owner) }
				available_context_servers_changed(&owner)!
			}
		}
		.maintain { job.maintain_and_complete()! }
		.persist {
			for {
				job.checkpoint()!
				poll := job.host.poll_refresh(&job.data.get().native[0])!
				job.checkpoint()!
				if poll.closed { break }
				if poll.ready {
					store_session(&job.data.get().resources[0], &job.data.get().url, &poll.session, &job.host) or { job.host.log_message('${job.data.get().id} failed to persist refreshed OAuth session: ${err.msg()}') }
				} else {
					job.host.wait_io()!
				}
				drop_owned(poll)
			}
			job.host.log_message('${job.data.get().id} OAuth session persistence task ended')
		}
	}
}

pub fn start_server(owner &arc.Arc[contextserverstore.StoreCell], server arc.Arc[contextserverstore.Server]) ! {
	id := server.get().id.clone()
	task := schedule(owner, JobData{ kind: .start_settings, id: id, servers: [server] })!
	owner.get().host.detach(task)
}

fn (job &Job) start_from_settings() ! {
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	guard := owner.get().borrow_mut()
	index := settings_index(&guard.data.settings, &job.data.get().id)
	if index < 0 {
		drop_owned(guard)
		return error('Failed to get context server settings')
	}
	entry := guard.data.settings[index].clone()
	registry := guard.data.registry.clone()
	worktrees := guard.data.worktrees.clone()
	drop_owned(guard)
	defer {
		drop_owned(registry)
		drop_owned(worktrees)
	}
	if !entry.settings.enabled { return }
	configuration := job.configuration_from_settings(entry.settings.clone(), job.data.get().id.clone(), &registry, &worktrees) or { return error('Failed to create context server configuration') }
	job.checkpoint()!
	run_server(&owner, job.data.get().servers[0].clone(), arc.new(configuration))!
}

fn (job &Job) configuration_from_settings(settings Settings, id string, registry &arc.Arc[contextserverstore.Resource], worktrees &arc.Arc[contextserverstore.Resource]) ?Configuration {
	mut request := begin_configuration(settings, id, registry, worktrees, &job.host)
	for !request.done {
		job.checkpoint() or { return none }
		poll_configuration(mut request, &job.host)
		if !request.done {
			job.host.wait_io() or {
				job.host.log_message(err.msg())
				return none
			}
		}
	}
	if request.configurations.len == 0 { return none }
	return request.configurations.pop()
}

fn run_server(owner &arc.Arc[contextserverstore.StoreCell], server arc.Arc[contextserverstore.Server], configuration arc.Arc[contextserverstore.Configuration]) ! {
	id := server.get().id.clone()
	guard := owner.get().borrow_mut()
	index := server_index(guard.data, &id)
	active := index >= 0 && guard.data.servers[index].kind in [.starting, .running, .authenticating]
	drop_owned(guard)
	if active { stop_server(owner, &id) or { owner.get().host.log_message(err.msg()) } }
	task := schedule(owner, JobData{ kind: .start, id: id.clone(), servers: [server.clone()], configurations: [configuration.clone()] })!
	update_server_state(owner, ServerState{ id: id, kind: .starting, server: server, configuration: configuration, tasks: [task] })
}

fn watch_transport_shutdown(target arc.Weak[contextserverstore.StoreCell], server arc.Arc[contextserverstore.Server], host &Host) !Task {
	defer { drop_owned(server) }
	if future := host.shutdown_future(server.get()) {
		return schedule_weak(target, JobData{ kind: .watch, id: server.get().id.clone(), servers: [server.clone()], native: [future] }, host)!
	}
	return ready_task()
}

fn (job &Job) watch_shutdown() ! {
	for {
		job.checkpoint()!
		poll := job.host.poll_shutdown(&job.data.get().native[0])!
		job.checkpoint()!
		if poll.ready {
			// Non-auth transport deaths leave the server state untouched.
			if poll.challenge.len == 0 { return }
			owner := job.target_owner()!
			defer { drop_owned(owner) }
			job.control.get().finish()
			handle_auth_challenge(&owner, job.data.get().servers[0].clone(), poll.challenge[0].clone())!
			return
		}
		drop_owned(poll)
		job.host.wait_io()!
	}
}

pub fn handle_auth_challenge(owner &arc.Arc[contextserverstore.StoreCell], server arc.Arc[contextserverstore.Server], challenge oauth.WwwAuthenticate) ! {
	id := server.get().id.clone()
	guard := owner.get().borrow_mut()
	index := server_index(guard.data, &id)
	// Act only if this exact server is still the one we consider running.
	if index < 0 || guard.data.servers[index].kind != .running || !arc.ptr_eq(&guard.data.servers[index].server, &server) {
		drop_owned(guard)
		return
	}
	configuration := guard.data.servers[index].configuration.clone()
	drop_owned(guard)
	owner.get().host.log_message('${id} received 401 after initialization; initiating OAuth authorization')
	// Stop the dead client, preserving the recorded challenge rather than
	// starting a new initialize request that could succeed unauthenticated.
	owner.get().host.stop(server.get()) or { owner.get().host.log_message(err.msg()) }
	task := schedule(owner, JobData{ kind: .auth_challenge, id: id.clone(), servers: [server.clone()], configurations: [configuration.clone()], challenges: [challenge] })!
	update_server_state(owner, ServerState{ id: id, kind: .starting, server: server, configuration: configuration, tasks: [task] })
}
