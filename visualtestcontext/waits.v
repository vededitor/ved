// SPDX-License-Identifier: Apache-2.0
module visualtestcontext

// Polling is the adapter for the missing Rust Future/Executor integration. A
// pending native timer suspends the loop; no synchronous sleeping substitutes
// for executor progress. The future retains its context, entity, and predicate.
pub struct WaitFor implements Owned, Drop {
mut:
	context   VisualTestAppContext @[required]
	entity    Entity               @[required]
	predicate Predicate            @[required]
	timeout   i64
	start     i64
	started   bool
	done      bool
	failed    bool
	timers    []Resource
}

pub fn (context &VisualTestAppContext) wait_for(entity &Entity, predicate Predicate, timeout_ns i64) WaitFor {
	assert timeout_ns >= 0
	return WaitFor{ context: context.clone(), entity: entity.clone(), predicate: predicate, timeout: timeout_ns }
}

pub fn (mut future WaitFor) drop() {
	for mut timer in future.timers { timer.drop() }
	future.timers = []Resource{}
	future.predicate.drop()
	future.entity.drop()
	future.context.drop()
}

pub fn (mut future WaitFor) poll() !bool {
	if future.done {
		if future.failed { return error('Timed out waiting for condition') }
		return true
	}
	if !future.started {
		future.started = true
		future.start = future.context.api.now(&future.context.platform)
	}
	if future.timers.len > 0 {
		if !future.context.api.timer_ready(&future.timers[0]) { return false }
		mut timer := future.timers.pop()
		timer.drop()
	}
	for {
		cell := &future.context.app
		cell.enter_read()
		core := cell.core.get()
		mut accepted := false
		rlock core.state {
			mut value := core.state.api.entity_value(&core.state, &future.entity)
			accepted = future.predicate.dispatch.call(&future.predicate.capture, &value)
			value.drop()
		}
		cell.leave_read()
		if accepted {
			future.done = true
			return true
		}
		if future.context.api.now(&future.context.platform) - future.start > future.timeout {
			future.done = true
			future.failed = true
			return error('Timed out waiting for condition')
		}
		future.context.run_until_parked()
		future.timers << future.context.api.timer(&future.context.background, 10_000_000)
		if !future.context.api.timer_ready(&future.timers[0]) { return false }
		mut timer := future.timers.pop()
		timer.drop()
	}
	return false
}

pub struct AnimationWait implements Owned, Drop {
mut:
	context VisualTestAppContext @[required]
	timers  []Resource
	started bool
	done    bool
}

pub fn (context &VisualTestAppContext) wait_for_animations() AnimationWait {
	return AnimationWait{ context: context.clone() }
}

pub fn (mut future AnimationWait) drop() {
	for mut timer in future.timers { timer.drop() }
	future.timers = []Resource{}
	future.context.drop()
}

pub fn (mut future AnimationWait) poll() bool {
	if future.done { return true }
	if !future.started {
		future.started = true
		future.timers << future.context.api.timer(&future.context.background, 32_000_000)
	}
	if !future.context.api.timer_ready(&future.timers[0]) { return false }
	mut timer := future.timers.pop()
	timer.drop()
	future.context.run_until_parked()
	future.done = true
	return true
}
