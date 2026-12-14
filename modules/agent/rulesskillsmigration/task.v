// SPDX-License-Identifier: GPL-3.0-or-later
module rulesskillsmigration

import sync.arc

struct TaskData {
mut:
	work     []Work
	state    PollState = .pending
	results  []MigrationResult
	errors   []string
	consumed bool
}

struct TaskState implements Owned, Drop {
mut:
	data shared TaskData
}

fn (mut state TaskState) drop() {
	cancel_state(&state)
	lock state.data {
		state.data.results = []MigrationResult{}
		state.data.errors = []string{}
	}
}

pub struct MigrationWorker implements Owned, Drop {
mut:
	owner arc.Arc[TaskState] @[required]
}

pub fn (mut worker MigrationWorker) drop() { worker.owner.drop() }

pub fn (worker &MigrationWorker) poll() PollState { return poll_state(worker.owner.get()) }

pub struct MigrationTask implements Owned, Drop {
mut:
	owner     arc.Arc[TaskState] @[required]
	schedules []NativeHandle
	runtimes  []NativeHandle
	dropped   bool
}

pub fn (mut task MigrationTask) drop() {
	if task.dropped { return }
	task.dropped = true
	cancel_state(task.owner.get())
	for task.schedules.len > 0 {
		mut schedule := task.schedules.pop()
		schedule.drop()
	}
	task.schedules = []NativeHandle{}
	for task.runtimes.len > 0 {
		mut runtime := task.runtimes.pop()
		runtime.drop()
	}
	task.runtimes = []NativeHandle{}
	task.owner.drop()
}

pub fn (mut task MigrationTask) cancel() { task.drop() }

pub fn (task &MigrationTask) native_weak() NativeWeak { return task.schedules[0].downgrade() }

pub fn (mut task MigrationTask) poll() MigrationPoll {
	if task.dropped { return MigrationPoll{ state: .cancelled } }
	_ = poll_state(task.owner.get())
	state := task.owner.get()
	lock state.data {
		if state.data.state == .pending { return MigrationPoll{ state: .pending } }
		if state.data.state == .cancelled { return MigrationPoll{ state: .cancelled } }
		if state.data.consumed {
			return MigrationPoll{ state: .failed, errors: ['migration result already consumed'] }
		}
		state.data.consumed = true
		if state.data.state == .failed {
			return MigrationPoll{ state: .failed, errors: [state.data.errors.pop()] }
		}
		return MigrationPoll{ state: .ready, values: [state.data.results.pop()] }
	}
}

fn cancel_state(state &TaskState) {
	mut discarded := []Work{}
	lock state.data {
		if state.data.state == .pending { state.data.state = .cancelled }
		for state.data.work.len > 0 { discarded << state.data.work.pop() }
		state.data.work = []Work{}
	}
	for discarded.len > 0 {
		mut work := discarded.pop()
		work.drop()
	}
}

fn poll_state(state &TaskState) PollState {
	mut finished := []Work{}
	mut outcome := PollState.pending
	lock state.data {
		if state.data.state != .pending { return state.data.state }
		if state.data.work.len == 0 { return .cancelled }
		outcome = state.data.work[0].poll()
		if outcome == .ready { state.data.results << state.data.work[0].result.clone() }
		if outcome == .failed { state.data.errors << state.data.work[0].failure.clone() }
		if outcome != .pending {
			state.data.state = outcome
			finished << state.data.work.pop()
		}
	}
	for finished.len > 0 {
		mut work := finished.pop()
		work.drop()
	}
	return outcome
}

pub fn spawn_rules_to_skills_migration(process &MigrationProcess) MigrationTask {
	services := &process.owner.get().services
	// PromptStore::global is called before scheduling the asynchronous continuation.
	job := services.api().begin_io(&services.runtime, IoRequest{
		kind:   .load_store
		owners: [
			services.application.clone(),
			services.runtime.clone(),
		]
	})
	mut owner := arc.new(TaskState{ data: TaskData{ work: [Work{ process: process.owner.clone(), jobs: [job], stage: .store_wait }] } })
	defer { owner.drop() }
	schedule := services.api().spawn_worker(&services.runtime, MigrationWorker{ owner: owner.clone() })
	return MigrationTask{ owner: owner.clone(), schedules: [schedule], runtimes: [services.runtime.clone()] }
}
