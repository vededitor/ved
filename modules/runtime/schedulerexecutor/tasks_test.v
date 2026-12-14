// vtest vflags: -ownership
module schedulerexecutor

import sync.arc

struct TaskProbe { mut: wakes int cancelled int detached int dropped int payload_drops int }
struct TestWaker { probe arc.Arc[TaskProbe] }
fn (value &TestWaker) wake() { mut p := unsafe { value.probe.get() }; p.wakes++ }
fn context(probe &arc.Arc[TaskProbe]) PollContext { return PollContext{ waker: waker(TestWaker{ probe: probe.clone() }) } }
struct TestDriver[T] implements Drop {
	probe arc.Arc[TaskProbe]
mut:
	values []T
	cancelled bool
	finished bool
}
fn (driver &TestDriver[T]) is_finished() bool { return driver.finished }
fn (driver &TestDriver[T]) debug_name() string { return 'test-native' }
fn (mut driver TestDriver[T]) poll(ctx &PollContext) Poll[T] {
	if driver.cancelled { return Poll[T]{ kind: .cancelled } }
	if !driver.finished { return Poll[T]{} }
	return Poll[T]{ kind: .ready, values: [driver.values.pop()] }
}
fn (mut driver TestDriver[T]) cancel() { if driver.cancelled { return }; driver.cancelled = true; mut p := unsafe { driver.probe.get() }; p.cancelled++ }
fn (mut driver TestDriver[T]) detach() { mut p := unsafe { driver.probe.get() }; p.detached++ }
fn (mut driver TestDriver[T]) drop() { mut p := unsafe { driver.probe.get() }; p.dropped++; driver.values.clear(); unsafe { driver.values.free() }; driver.probe.drop() }
fn native_task[T](probe &arc.Arc[TaskProbe], value T) Task[T] { return from_async_task[T](TestDriver[T]{ probe: probe.clone(), finished: true, values: [value] }) }
struct Payload implements Drop { probe arc.Arc[TaskProbe] mut: text string }
fn (mut value Payload) drop() { mut p := unsafe { value.probe.get() }; p.payload_drops++; unsafe { value.text.free() }; value.probe.drop() }
fn test_ready_native_fallible_and_owned_output() {
	probe := arc.new(TaskProbe{})
	ctx := context(&probe)
	mut ready_task := ready('abc'.clone())
	assert ready_task.is_ready() && ready_task.fmt() == 'Task::Ready'
	assert ready_task.poll(&ctx).values[0] == 'abc'
	assert ready_task.is_ready()
	mut fallible := fallible_ready('done'.clone())
	assert fallible.poll(&ctx).values[0] == 'done'
	assert fallible.poll(&ctx).values.len == 0
	mut cancelled := from_async_task[int](TestDriver[int]{ probe: probe.clone(), cancelled: true }).fallible()
	assert cancelled.poll(&ctx).kind == .ready && cancelled.poll(&ctx).values.len == 0
	owned := ready(Payload{ probe: probe.clone(), text: 'owned'.clone() })
	drop_owned(owned)
	assert probe.get().payload_drops == 1
	native_task(&probe, 1).detach()
	assert probe.get().detached == 1 && probe.get().cancelled == 0
	drop_owned(native_task(&probe, 2))
	assert probe.get().cancelled == 1
}
fn test_rendezvous_delivery_waker_replacement_and_state_replacement() {
	first := arc.new(TaskProbe{})
	second := arc.new(TaskProbe{})
	cx1 := context(&first)
	cx2 := context(&second)
	mut task, sender := rendezvous[string]()
	assert !task.is_ready() && task.fmt() == 'Task::Rendezvous'
	assert task.poll(&cx1).kind == .pending
	assert task.poll(&cx2).kind == .pending
	sender.deliver(ready('arrived'.clone()))
	assert first.get().wakes == 0 && second.get().wakes == 1 && task.is_ready()
	assert task.poll(&cx2).values[0] == 'arrived'
	assert task.fmt() == 'Task::Ready'
}
fn test_rendezvous_early_cancel_detach_and_delivered_drop() {
	probe := arc.new(TaskProbe{})
	task, sender := rendezvous[int]()
	drop_owned(task)
	sender.deliver(native_task(&probe, 1))
	assert probe.get().cancelled == 1
	detached, sender2 := rendezvous[int]()
	detached.detach()
	sender2.deliver(native_task(&probe, 2))
	assert probe.get().detached == 1 && probe.get().cancelled == 1
	delivered, sender3 := rendezvous[int]()
	sender3.deliver(native_task(&probe, 3))
	drop_owned(delivered)
	assert probe.get().cancelled == 2
	delivered2, sender4 := rendezvous[int]()
	sender4.deliver(native_task(&probe, 4))
	delivered2.fallible().detach()
	assert probe.get().detached == 2
}
fn test_downcast_and_fallible_rendezvous() {
	probe := arc.new(TaskProbe{})
	ctx := context(&probe)
	mut typed := downcast[string](ready(box_output('value'.clone())))
	assert typed.is_ready()
	assert typed.poll(&ctx).values[0] == 'value'
	rv, sender := rendezvous[int]()
	mut optional := rv.fallible()
	assert optional.poll(&ctx).kind == .pending
	sender.deliver(from_async_task[int](TestDriver[int]{ probe: probe.clone(), cancelled: true }))
	assert optional.poll(&ctx).kind == .ready && optional.poll(&ctx).values.len == 0
}

fn test_rendezvous_shared_storage_released_after_both_owners() {
 task, sender := rendezvous[int]()
 weak := sender.owner.downgrade()
 drop_owned(task)
 sender.deliver(ready(123))
 assert weak.upgrade() == none
}
