module agentregistrystore

import sync
import sync.arc

struct NativeMutex implements Drop {
mut:
	value sync.Mutex
	initialized bool
}

fn (mut mutex NativeMutex) drop() {
	if mutex.initialized { mutex.value.destroy(); mutex.initialized = false }
}

// This is the sole interior-mutability boundary. Arc owns the whole cell; every
// access to its data holds this guard. No reference to mutable data escapes it.
struct EntityGuard['a] implements Owned, Drop {
mut:
	data &'a AgentRegistryStore
	cell &'a RegistryEntity
	released bool
}

fn (cell &'a RegistryEntity) borrow_mut['a]() EntityGuard['a] {
	mut inner := unsafe { cell }
	assert inner.mutex.initialized
	inner.mutex.value.lock()
	return EntityGuard{data: &inner.data, cell: cell}
}

fn (mut guard EntityGuard) drop() {
	if guard.released { return }
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
	guard.released = true
}

fn new_entity(store AgentRegistryStore, generation u64) arc.Arc[RegistryEntity] {
	owner := arc.new(RegistryEntity{generation: generation, data: store})
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

pub fn (entity &RegistryEntity) snapshot() RegistrySnapshot {
	guard := entity.borrow_mut()
	mut agents := []RegistryAgent{cap: guard.data.agents_value.len}
	for agent in guard.data.agents_value { agents << agent.clone() }
	result := RegistrySnapshot{agents: agents, is_fetching: guard.data.fetching,
		fetch_error: guard.data.fetch_error(), notifications: guard.data.notifications,
		last_refresh: guard.data.last_refresh}
	drop_owned(guard)
	return result
}

fn target_job(job RegistryJob, entity &arc.Arc[RegistryEntity]) RegistryJob {
	return RegistryJob{entity_generation: job.entity_generation, serial: job.serial, kind: job.kind,
		fs: job.fs.clone(), http: job.http.clone(), test_mode: job.test_mode, target: [entity.downgrade()]}
}

fn clone_job_target(job &RegistryJob) []arc.Weak[RegistryEntity] {
	if job.target.len > 0 { return [job.target[0].clone()] }
	return []arc.Weak[RegistryEntity]{}
}

fn upgrade_completion_target(completion &JobCompletion) ?arc.Arc[RegistryEntity] {
	if completion.target.len > 0 { return completion.target[0].upgrade() }
	return none
}

// A queued callback holds a WeakEntity, as cx.spawn does. A retained old handle
// still receives its update after replacement; a destroyed entity is ignored.
pub fn complete_entity(completion JobCompletion, mut host Host) bool {
	owner := upgrade_completion_target(&completion) or { return false }
	mut guard := owner.get().borrow_mut()
	result := guard.data.complete(completion, mut host)
	drop_owned(guard)
	drop_owned(owner)
	return result
}
