// vtest vflags: -ownership
module schedulerexecutor

import os
import sync.arc

struct GuardProbe {
mut:
	polls int
	drops int
}

struct GuardFuture implements Drop {
	probe arc.Arc[GuardProbe]
}

fn (mut future GuardFuture) poll(_context &PollContext) Poll[int] {
	mut probe := unsafe { future.probe.get() }
	probe.polls++
	return Poll[int]{kind: .ready, values: [42]}
}

fn (mut future GuardFuture) drop() {
	mut probe := unsafe { future.probe.get() }
	probe.drops++
	future.probe.drop()
}

struct GuardForbiddenFuture implements Drop {}

fn (mut future GuardForbiddenFuture) poll(_context &PollContext) Poll[int] {
	println('THREAD_GUARD_INNER_POLL_REACHED')
	panic('thread check did not precede inner poll')
}

fn (mut future GuardForbiddenFuture) drop() {
	println('THREAD_GUARD_INNER_DROP_REACHED')
	panic('thread check did not precede inner drop')
}

struct GuardWaker {}
fn (value &GuardWaker) wake() {}

fn guard_future(inner Future[int]) Future[int] {
	return Future[int](CheckedFuture[int]{affinity: new_thread_affinity_guard('thread_guard_test.v:42'.to_owned()), futures: [inner]})
}

fn guard_poll_on_other_thread(future Future[int]) {
	mut owned := [future]
	context := PollContext{waker: waker(GuardWaker{})}
	_ = owned[0].poll(&context)
}

fn guard_drop_on_other_thread(future Future[int]) {
	drop_owned(future)
}

fn run_guard_failure_child(mode &string) (int, string) {
	mut process := os.new_process(os.executable())
	process.set_args(['--scheduler-thread-affinity-child', mode.clone()])
	process.set_redirect_stdio_merged()
	process.run()
	output := process.stdout_slurp()
	process.wait()
	code := process.code
	process.close()
	return code, output
}

fn test_thread_affinity_checks_real_future_poll_drop_and_correct_thread() {
	if os.args.len > 2 && os.args[1] == '--scheduler-thread-affinity-child' {
		future := guard_future(GuardForbiddenFuture{})
		if os.args[2] == 'poll' {
			worker := spawn guard_poll_on_other_thread(future)
			worker.wait()
		} else {
			worker := spawn guard_drop_on_other_thread(future)
			worker.wait()
		}
		assert false, 'wrong-thread future access was accepted'
		return
	}
	probe := arc.new(GuardProbe{})
	{
		mut future := guard_future(GuardFuture{probe: probe.clone()})
		context := PollContext{waker: waker(GuardWaker{})}
		assert future.poll(&context).values[0] == 42
	}
	assert probe.get().polls == 1 && probe.get().drops == 1
	for mode in ['poll', 'drop'] {
		code, output := run_guard_failure_child(&mode)
		assert code != 0, output
		action := if mode == 'poll' { 'polled' } else { 'dropped' }
		assert output.contains("local task ${action} by a thread that didn't spawn it. Task spawned at thread_guard_test.v:42"), output
		assert !output.contains('THREAD_GUARD_INNER_'), output
	}
}
