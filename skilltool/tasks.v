module skilltool


pub interface InputOperation {
mut:
	recv() !SkillToolInput
}

pub struct InputTask implements Owned, Drop {
mut:
	operations []InputOperation
}

pub fn input_task(operation InputOperation) InputTask {
	return InputTask{operations: [operation]}
}

fn (mut task InputTask) drop() { task.operations = []InputOperation{} }

pub fn receive(task InputTask) !SkillToolInput {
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


pub interface BodyOperation {
mut:
	read() !string
}

pub struct BodyTask implements Owned, Drop {
mut:
	operations []BodyOperation
}

pub fn body_task(operation BodyOperation) BodyTask {
	return BodyTask{operations: [operation]}
}

fn (mut task BodyTask) drop() { task.operations = []BodyOperation{} }

pub fn read_body(task BodyTask) !string {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.read() or {
		drop_owned(operation)
		return err
	}
	drop_owned(operation)
	return result
}


pub interface AuthorizationOperation {
mut:
	authorize() !
}

pub struct AuthorizationTask implements Owned, Drop {
mut:
	operations []AuthorizationOperation
}

pub fn authorization_task(operation AuthorizationOperation) AuthorizationTask {
	return AuthorizationTask{operations: [operation]}
}

fn (mut task AuthorizationTask) drop() { task.operations = []AuthorizationOperation{} }

pub fn authorize(task AuthorizationTask) ! {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	operation.authorize() or {
		drop_owned(operation)
		return err
	}
	drop_owned(operation)
}


pub interface SkillOperation {
mut:
	await_result() ToolOutcome
}

pub struct SkillTask implements Owned, Drop {
mut:
	operations []SkillOperation
}

pub fn skill_task(operation SkillOperation) SkillTask {
	return SkillTask{operations: [operation]}
}

fn (mut task SkillTask) drop() { task.operations = []SkillOperation{} }

pub fn wait(task SkillTask) ToolOutcome {
	mut owner := task
	if owner.operations.len != 1 { panic("task was already consumed") }
	mut operation := owner.operations.pop()
	result := operation.await_result()
	drop_owned(operation)
	return result
}
