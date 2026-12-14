module deletepathtool
import sync.arc


pub interface InputOperation {
mut:
	recv() !DeletePathToolInput
}

pub struct InputTask implements Owned, Drop {
mut:
	operations []InputOperation
}

pub fn input_task(operation InputOperation) InputTask {
	return InputTask{operations: [operation]}
}

fn (mut task InputTask) drop() { task.operations = []InputOperation{} }

pub fn receive(task InputTask) !DeletePathToolInput {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.recv() or {
		drop_owned(operation)
		return err
	}
	drop_owned(operation)
	return result
}


pub interface RootsOperation {
mut:
	await_roots() CanonicalRoots
}

pub struct RootsFuture implements Owned, Drop {
mut:
	operations []RootsOperation
}

pub fn roots_future(operation RootsOperation) RootsFuture {
	return RootsFuture{operations: [operation]}
}

fn (mut task RootsFuture) drop() { task.operations = []RootsOperation{} }

pub fn canonical_roots(task RootsFuture) CanonicalRoots {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.await_roots()
	drop_owned(operation)
	return result
}


pub interface BoolOperation {
mut:
	await_value() bool
}

pub struct BoolFuture implements Owned, Drop {
mut:
	operations []BoolOperation
}

pub fn bool_future(operation BoolOperation) BoolFuture {
	return BoolFuture{operations: [operation]}
}

fn (mut task BoolFuture) drop() { task.operations = []BoolOperation{} }

pub fn skills_directory(task BoolFuture) bool {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.await_value()
	drop_owned(operation)
	return result
}


pub interface PathOperation {
mut:
	await_path() ?NativePath
}

pub struct PathFuture implements Owned, Drop {
mut:
	operations []PathOperation
}

pub fn path_future(operation PathOperation) PathFuture {
	return PathFuture{operations: [operation]}
}

fn (mut task PathFuture) drop() { task.operations = []PathOperation{} }

pub fn descendant(task PathFuture) ?NativePath {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.await_path() or {
		drop_owned(operation)
		return none
	}
	drop_owned(operation)
	return result
}


pub interface SettingsOperation {
mut:
	await_kind() ?SensitiveSettingsKind
}

pub struct SettingsFuture implements Owned, Drop {
mut:
	operations []SettingsOperation
}

pub fn settings_future(operation SettingsOperation) SettingsFuture {
	return SettingsFuture{operations: [operation]}
}

fn (mut task SettingsFuture) drop() { task.operations = []SettingsOperation{} }

pub fn sensitive_kind(task SettingsFuture) ?SensitiveSettingsKind {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.await_kind() or {
		drop_owned(operation)
		return none
	}
	drop_owned(operation)
	return result
}


pub interface AuthorizationOperation {
mut:
	await_authorization() !
}

pub struct AuthorizationFuture implements Owned, Drop {
mut:
	operations []AuthorizationOperation
}

pub fn authorization_future(operation AuthorizationOperation) AuthorizationFuture {
	return AuthorizationFuture{operations: [operation]}
}

fn (mut task AuthorizationFuture) drop() { task.operations = []AuthorizationOperation{} }

pub fn authorize(task AuthorizationFuture) ! {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	operation.await_authorization() or {
		drop_owned(operation)
		return err
	}
	drop_owned(operation)
}


pub interface BufferOperation {
mut:
	await_buffer() !arc.Arc[Buffer]
}

pub struct BufferFuture implements Owned, Drop {
mut:
	operations []BufferOperation
}

pub fn buffer_future(operation BufferOperation) BufferFuture {
	return BufferFuture{operations: [operation]}
}

fn (mut task BufferFuture) drop() { task.operations = []BufferOperation{} }

pub fn opened_buffer(task BufferFuture) !arc.Arc[Buffer] {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.await_buffer() or {
		drop_owned(operation)
		return err
	}
	drop_owned(operation)
	return result
}


pub interface DeleteOperation {
mut:
	await_deleted() !
}

pub struct DeleteFuture implements Owned, Drop {
mut:
	operations []DeleteOperation
}

pub fn delete_future(operation DeleteOperation) DeleteFuture {
	return DeleteFuture{operations: [operation]}
}

fn (mut task DeleteFuture) drop() { task.operations = []DeleteOperation{} }

pub fn await_deleted(task DeleteFuture) ! {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	operation.await_deleted() or {
		drop_owned(operation)
		return err
	}
	drop_owned(operation)
}


pub interface CancelOperation {
mut:
	await_cancelled() 
}

pub struct CancelFuture implements Owned, Drop {
mut:
	operations []CancelOperation
}

pub fn cancel_future(operation CancelOperation) CancelFuture {
	return CancelFuture{operations: [operation]}
}

fn (mut task CancelFuture) drop() { task.operations = []CancelOperation{} }

pub fn await_cancelled(task CancelFuture)  {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	operation.await_cancelled()
	drop_owned(operation)
}


pub interface ToolOperation {
mut:
	await_result() ToolOutcome
}

pub struct ToolTask implements Owned, Drop {
mut:
	operations []ToolOperation
}

pub fn tool_task(operation ToolOperation) ToolTask {
	return ToolTask{operations: [operation]}
}

fn (mut task ToolTask) drop() { task.operations = []ToolOperation{} }

pub fn wait(task ToolTask) ToolOutcome {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.await_result()
	drop_owned(operation)
	return result
}
