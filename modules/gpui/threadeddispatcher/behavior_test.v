module threadeddispatcher

import modules.gpui.gpuiqueue
import sync.arc
import time

struct CountTask {
	runs arc.Atomic[int]
	cancellations arc.Atomic[int]
}
fn (task &CountTask) run() ! { task.runs.add(1) }
fn (task &CountTask) cancel() { task.cancellations.add(1) }
fn (task &CountTask) profile_start() {}
fn (task &CountTask) profile_finish() {}

fn task(runs &arc.Atomic[int], cancellations &arc.Atomic[int]) Runnable {
	return new_runnable(CountTask{runs.clone(), cancellations.clone()})
}

fn test_workers_timers_main_and_cancellation() {
	dispatcher := new()
	runs := arc.new_atomic(0)
	cancellations := arc.new_atomic(0)
	assert dispatcher.is_main_thread()
	assert dispatcher.is_idle()
	dispatcher.dispatch_on_main_thread(task(&runs, &cancellations), .medium)
	assert !dispatcher.is_idle()
	assert dispatcher.run_ready_main_tasks()
	assert runs.load() == 1
	for _ in 0 .. 20 { dispatcher.dispatch(task(&runs, &cancellations), gpuiqueue.Priority.medium) }
	dispatcher.run_until_idle()
	assert runs.load() == 21
	dispatcher.dispatch_after(time.second, task(&runs, &cancellations))
	assert dispatcher.is_idle()
	assert dispatcher.cancel_pending_timers() == 1
	assert cancellations.load() == 1
	assert dispatcher.cancel_pending_timers() == 0
	dispatcher.dispatch_after(time.millisecond, task(&runs, &cancellations))
	deadline := time.sys_mono_now() + u64(time.second)
	for runs.load() < 22 && time.sys_mono_now() < deadline { time.sleep(time.millisecond) }
	assert runs.load() == 22
	dispatcher.run_until_idle()
	assert dispatcher.is_idle()
	assert dispatcher.debug_state().contains('inflight: 0')
}

fn test_count_bounded_turn_and_completion_before_frames() {
	dispatcher := new()
	runs := arc.new_atomic(0)
	cancellations := arc.new_atomic(0)
	for _ in 0 .. 3 { dispatcher.dispatch_on_main_thread(task(&runs, &cancellations), .medium) }
	runs_ref := &runs
	assert dispatcher.run_ready_main_tasks_with(fn [runs_ref]() bool { return runs_ref.load() < 2 }, fn () {})
	assert runs.load() == 2
	frames := arc.new_atomic(0)
	frames_ref := &frames
	result := dispatcher.run_until_with_frames[int](fn [runs_ref]() ?int { if runs_ref.load() == 3 { return 19 }; return none }, fn [frames_ref]() bool { frames_ref.add(1); return false })
	assert result == 19
	assert frames.load() == 0
	assert dispatcher.is_idle()
}
