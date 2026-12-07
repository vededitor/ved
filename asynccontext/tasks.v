// SPDX-License-Identifier: Apache-2.0
module asynccontext

// Native executors schedule readiness by lease; the embedding event loop calls
// poll. Factories and suspended futures stay owned by the task and are destroyed
// when it is cancelled. A factory is invoked once, on the first foreground poll.
pub interface AppFuture { mut: poll(mut context AsyncApp) ?NativeValue }
pub interface WindowFuture { mut: poll(mut context AsyncWindowContext) ?NativeValue }
pub interface AppFutureCreator { mut: create(mut context AsyncApp) AppFuture }
pub struct AppFutureFactory implements Owned { pub mut: creator AppFutureCreator @[required] }
pub interface WindowFutureCreator { mut: create(mut context AsyncWindowContext) WindowFuture }
pub struct WindowFutureFactory implements Owned { pub mut: creator WindowFutureCreator @[required] }
pub struct TaskPoll { pub: ready bool cancelled bool value ?NativeValue }
pub enum TaskState { pending completed cancelled }
pub struct AppTask {
mut:
    context AsyncApp
    factories []AppFutureFactory
    futures []AppFuture
    lease NativeLease
    foreground bool
    state TaskState
}
pub struct WindowTask {
mut:
    context AsyncWindowContext
    factories []WindowFutureFactory
    futures []WindowFuture
    lease NativeLease
    state TaskState
}
pub fn (context &AsyncApp) spawn(factory AppFutureFactory) AppTask {
    return AppTask{context: context.clone(), factories: [factory], lease: context.foreground.schedule(), foreground: true}
}
pub fn (context &AsyncApp) background_spawn(future AppFuture) AppTask {
    return AppTask{context: context.clone(), futures: [future], lease: context.background.schedule()}
}
pub fn (context &AsyncWindowContext) spawn(factory WindowFutureFactory) WindowTask {
    return WindowTask{context: context.clone(), factories: [factory], lease: context.app.foreground.schedule()}
}
pub fn (context &AsyncWindowContext) background_spawn(future AppFuture) AppTask { return context.app.background_spawn(future) }
pub fn (mut task AppTask) poll() !TaskPoll {
    if task.state != .pending { return error('task already completed') }
    if task.foreground {
        if !task.context.is_alive() {
            task.factories.clear(); task.futures.clear(); task.lease.drop(); task.state = .cancelled
            return TaskPoll{cancelled: true}
        }
    }
    if task.factories.len > 0 {
        mut factory := task.factories.pop()
        task.futures << factory.creator.create(mut task.context)
        drop_owned(factory)
    }
    if task.futures.len == 0 { return error('task has no future') }
    mut future := task.futures.pop()
    if value := future.poll(mut task.context) {
        drop_owned(future)
        task.lease.finish()
        task.state = .completed
        return TaskPoll{ready: true, value: value}
    }
    task.futures << future
    return TaskPoll{}
}
pub fn (mut task WindowTask) poll() !TaskPoll {
    if task.state != .pending { return error('task already completed') }
    if !task.context.app.is_alive() {
        task.factories.clear(); task.futures.clear(); task.lease.drop(); task.state = .cancelled
        return TaskPoll{cancelled: true}
    }
    if task.factories.len > 0 {
        mut factory := task.factories.pop()
        task.futures << factory.creator.create(mut task.context)
        drop_owned(factory)
    }
    if task.futures.len == 0 { return error('task has no future') }
    mut future := task.futures.pop()
    if value := future.poll(mut task.context) {
        drop_owned(future)
        task.lease.finish()
        task.state = .completed
        return TaskPoll{ready: true, value: value}
    }
    task.futures << future
    return TaskPoll{}
}
