module agentregistrystore

import sync.arc

/// Initialize the global AgentRegistryStore.
///
/// This loads the cached registry from disk. If the cache is empty but there
/// are registry agents configured in settings, it will trigger a network fetch.
/// Otherwise, call `refresh()` explicitly when you need fresh data
/// (e.g., when opening the Agent Registry page).
pub fn init_global(mut app RegistryApp, fs arc.Arc[Fs], http arc.Arc[HttpClient],
	disable_ai bool, test_mode bool, mut host Host) arc.Arc[RegistryEntity] {
	if existing := try_global(&app) { return existing }
	app.next_generation++
	entity := new_entity(new_store(fs, http, app.next_generation, test_mode), app.next_generation)
	{
		mut guard := entity.get().borrow_mut()
		if job := guard.data.load_cached_registry(disable_ai) { app.jobs << target_job(job, &entity) }
		// Preserve the source's executable condition: the initially empty store
		// refreshes independently of the detached cached-load completion.
		if guard.data.agents_value.len == 0 {
			if job := guard.data.refresh(disable_ai, host.now_ms()) { app.jobs << target_job(job, &entity) }
		}
		drop_owned(guard)
	}
	app.global_entity = [entity.clone()]
	return entity
}

pub fn global(app &RegistryApp) arc.Arc[RegistryEntity] {
	return try_global(app) or { panic('AgentRegistryStore has not been initialized') }
}

pub fn try_global(app &RegistryApp) ?arc.Arc[RegistryEntity] {
	if app.global_entity.len > 0 { return app.global_entity[0].clone() }
	return none
}

pub fn init_test_global(mut app RegistryApp, agents []RegistryAgent) arc.Arc[RegistryEntity] {
	app.next_generation++
	mut store := new_store(arc.new(Fs{}), arc.new(HttpClient{}), app.next_generation, true)
	store.agents_value = agents
	entity := new_entity(store, app.next_generation)
	app.global_entity = [entity.clone()]
	return entity
}

pub fn new_store(fs arc.Arc[Fs], http arc.Arc[HttpClient], generation u64,
	test_mode bool) AgentRegistryStore {
	return AgentRegistryStore{fs: fs, http: http, entity_generation: generation, test_mode: test_mode}
}

// The native cx.spawn boundary receives this owned job, retaining both Arc clones.
// Cached loading is detached, so it does not occupy pending_refresh.
pub fn (store &AgentRegistryStore) load_cached_registry(disable_ai bool) ?RegistryJob {
	if disable_ai { return none }
	return RegistryJob{entity_generation: store.entity_generation, kind: .cached,
		fs: store.fs.clone(), http: store.http.clone(), test_mode: store.test_mode}
}

pub fn (mut store AgentRegistryStore) set_agents(agents []RegistryAgent) {
	store.agents_value = agents
	store.notifications++
}

pub fn (store &'a AgentRegistryStore) agents['a]() &'a []RegistryAgent { return &store.agents_value }

pub fn (store &'a AgentRegistryStore) agent['a](id &string) ?&'a RegistryAgent {
	for index in 0 .. store.agents_value.len {
		if *store.agents_value[index].id() == *id { return &store.agents_value[index] }
	}
	return none
}

pub fn (store &AgentRegistryStore) is_fetching() bool { return store.fetching }
pub fn (store &AgentRegistryStore) fetch_error() ?string { return if message := store.error_value { message.clone() } else { none } }
pub fn (store &AgentRegistryStore) notification_count() u64 { return store.notifications }
pub fn (store &AgentRegistryStore) last_refresh_time() ?i64 { return store.last_refresh }

/// Refresh the registry from the network.
///
/// This will fetch the latest registry data and update the cache.
pub fn (mut store AgentRegistryStore) refresh(disable_ai bool, now_ms i64) ?RegistryJob {
	if store.pending_refresh != none || disable_ai { return none }
	store.fetching = true
	store.error_value = none
	store.last_refresh = now_ms
	store.notifications++
	store.next_serial++
	store.pending_refresh = store.next_serial
	return RegistryJob{entity_generation: store.entity_generation, serial: store.next_serial,
		kind: .refresh, fs: store.fs.clone(), http: store.http.clone(), test_mode: store.test_mode}
}

/// Refresh the registry if it hasn't been refreshed recently.
///
/// This is useful to call when using a registry-based agent to check for
/// updates without making too many network requests. The refresh is
/// throttled to at most once per hour.
pub fn (mut store AgentRegistryStore) refresh_if_stale(disable_ai bool, now_ms i64) ?RegistryJob {
	if previous := store.last_refresh {
		if now_ms - previous < refresh_throttle_ms { return none }
	}
	return store.refresh(disable_ai, now_ms)
}

pub fn run_job(job RegistryJob, mut host Host) JobCompletion {
	result := execute_job(&job, mut host) or {
		return JobCompletion{entity_generation: job.entity_generation, serial: job.serial,
			kind: job.kind, error_text: err.msg(), target: clone_job_target(&job)}
	}
	return JobCompletion{entity_generation: job.entity_generation, serial: job.serial,
		kind: job.kind, agents: result.agents, cache_found: result.cache_found, target: clone_job_target(&job)}
}

struct LoadedAgents { agents []RegistryAgent cache_found bool = true }

fn execute_job(job &RegistryJob, mut host Host) !LoadedAgents {
	if job.kind == .refresh {
		fetched := fetch_registry_index(job.http.clone(), mut host) or {
			host.log(.error, 'AgentRegistryStore::refresh: fetch failed: ${err.msg()}')
			return err
		}
		agents := build_registry_agents(job.fs.clone(), job.http.clone(), fetched.index,
			fetched.raw_body, true, job.test_mode, mut host)!
		return LoadedAgents{agents: agents}
	}
	cache_path := registry_cache_path(mut host)!
	if !host.is_file(job.fs.get(), &cache_path)! { return LoadedAgents{cache_found: false} }
	bytes := host.load_bytes(job.fs.get(), &cache_path) or { return error('reading cached registry: ${err.msg()}') }
	index := parse_registry(&bytes) or { return error('parsing cached registry: ${err.msg()}') }
	agents := build_registry_agents(job.fs.clone(), job.http.clone(), index, bytes, false,
		job.test_mode, mut host)!
	return LoadedAgents{agents: agents}
}

// Apply the this.update callback to its own entity. Generations and serials stop
// a callback from being applied to a different store or refresh request.
pub fn (mut store AgentRegistryStore) complete(completion JobCompletion, mut host Host) bool {
	if completion.entity_generation != store.entity_generation { return false }
	if completion.kind == .cached {
		if message := completion.error_text { host.log(.error, message); return true }
		if completion.cache_found {
			store.agents_value = completion.agents
			store.notifications++
		}
		return true
	}
	pending := store.pending_refresh or { return false }
	if pending != completion.serial { return false }
	store.pending_refresh = none
	store.fetching = false
	if message := completion.error_text { store.error_value = message }
	else { store.agents_value = completion.agents; store.error_value = none }
	store.notifications++
	return true
}

pub fn (app &RegistryApp) current_store() ?RegistrySnapshot {
	if app.global_entity.len > 0 { return app.global_entity[0].get().snapshot() }
	return none
}

pub fn (app &RegistryApp) pending_job_count() int { return app.jobs.len }

pub fn (mut app RegistryApp) take_job() ?RegistryJob {
	if app.jobs.len == 0 { return none }
	return app.jobs.pop_left()
}

pub fn (mut app RegistryApp) refresh(disable_ai bool, now_ms i64) bool {
	if app.global_entity.len > 0 {
		entity := app.global_entity[0].clone()
		mut guard := entity.get().borrow_mut()
		if job := guard.data.refresh(disable_ai, now_ms) {
			app.jobs << target_job(job, &entity)
			drop_owned(guard)
			drop_owned(entity)
			return true
		}
		drop_owned(guard)
		drop_owned(entity)
	}
	return false
}

pub fn (mut app RegistryApp) refresh_if_stale(disable_ai bool, now_ms i64) bool {
	if app.global_entity.len > 0 {
		entity := app.global_entity[0].clone()
		mut guard := entity.get().borrow_mut()
		if job := guard.data.refresh_if_stale(disable_ai, now_ms) {
			app.jobs << target_job(job, &entity)
			drop_owned(guard)
			drop_owned(entity)
			return true
		}
		drop_owned(guard)
		drop_owned(entity)
	}
	return false
}

pub fn (mut _ RegistryApp) complete(completion JobCompletion, mut host Host) bool {
	return complete_entity(completion, mut host)
}

pub fn (mut app RegistryApp) clear_global() {
	app.jobs.clear()
	app.global_entity.clear()
}

// Test-support update follows the same locked shared entity used by refreshes.
pub fn (mut app RegistryApp) set_agents(agents []RegistryAgent) ! {
 if app.global_entity.len == 0 { return error('AgentRegistryStore has not been initialized') }
 entity := app.global_entity[0].clone()
 mut guard := entity.get().borrow_mut()
 guard.data.set_agents(agents)
 drop_owned(guard)
 drop_owned(entity)
}
