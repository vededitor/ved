// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpathtarget

import sync.arc

pub struct ResolveTask implements Owned, Drop {
mut:
	operations []ResolveOperation
}

pub fn resolve_task(operation ResolveOperation) ResolveTask {
	return ResolveTask{ operations: [operation] }
}

fn (mut task ResolveTask) drop() { task.operations = []ResolveOperation{} }

fn (mut task ResolveTask) await_target() TargetResult {
	if task.operations.len != 1 { panic('resolution already consumed') }
	mut operation := task.operations.pop()
	result := operation.await_target()
	drop_owned(operation)
	return result
}

pub struct OpenFuture implements Owned, Drop {
mut:
	operations []OpenOperation
}

pub fn open_future(operation OpenOperation) OpenFuture {
	return OpenFuture{ operations: [operation] }
}

fn (mut future OpenFuture) drop() { future.operations = []OpenOperation{} }

fn (mut future OpenFuture) await_opened() !bool {
	if future.operations.len != 1 { return error('open future already consumed') }
	mut operation := future.operations.pop()
	result := operation.await_opened() or {
		drop_owned(operation)
		return err
	}
	drop_owned(operation)
	return result
}

pub struct HoverTask implements Owned, Drop {
mut:
	joins []HoverJoin
}

pub fn hover_task(join HoverJoin) HoverTask { return HoverTask{ joins: [join] } }

fn (mut task HoverTask) drop() { task.joins = []HoverJoin{} }

pub fn wait_hover(task HoverTask) {
	mut owner := task
	if owner.joins.len != 1 { panic('hover task already consumed') }
	mut join := owner.joins.pop()
	join.await_done()
	drop_owned(join)
}

pub struct OpenTask implements Owned, Drop {
mut:
	joins []OpenJoin
	ready bool
}

pub fn open_task(join OpenJoin) OpenTask { return OpenTask{ joins: [join] } }

fn ready_open_task() OpenTask { return OpenTask{ ready: true } }

fn (mut task OpenTask) drop() { task.joins = []OpenJoin{} }

pub fn wait_open(task OpenTask) !TargetResult {
	mut owner := task
	if owner.ready { return TargetResult{} }
	if owner.joins.len != 1 { return error('open task already consumed') }
	mut join := owner.joins.pop()
	result := join.await_result() or {
		drop_owned(join)
		return err
	}
	drop_owned(join)
	return result
}

pub struct HoverWork implements Owned, Drop {
mut:
	terminal   arc.Weak[TerminalView] @[required]
	word       HoveredWord
	resolution ResolveTask
}

fn (mut work HoverWork) drop() {
	work.resolution.drop()
	work.terminal.drop()
	work.word = HoveredWord{}
}

// The host schedules this owning continuation and cancels it by dropping it.
// Resolution begins before spawn; the weak view is upgraded only for its update.
pub fn run_hover(work HoverWork) {
	mut owner := work
	target := owner.resolution.await_target()
	if mut view := owner.terminal.upgrade() {
		view.get().set_hover(&target, &owner.word)
		view.drop()
	}
}

pub struct OpenWork implements Owned, Drop {
mut:
	workspace arc.Weak[Workspace]    @[required]
	terminal  arc.Weak[TerminalView] @[required]
	services  arc.Arc[Services]      @[required]
	path      PathLikeTarget
}

fn (mut work OpenWork) drop() {
	work.workspace.drop()
	work.terminal.drop()
	work.services.drop()
	work.path = PathLikeTarget{}
}

pub fn run_open(work OpenWork) !TargetResult {
	mut owner := work
	mut view := owner.terminal.upgrade() or { return error('terminal entity was released') }
	mut resolution := owner.services.get().host().resolve_open_target(ResolveRequest{
		workspace: owner.workspace.clone()
		path:      owner.path.clone()
	})
	// Entity::update retains the view only while creating the resolver task.
	view.drop()
	mut target := resolution.await_target()
	if !target.found() { return TargetResult{} }
	mut opening := owner.services.get().host().open_resolved_target(OpenRequest{
		workspace: owner.workspace.clone()
		target:    target.targets[0].clone()
	})
	opened := opening.await_opened()!
	if opened { return TargetResult{ targets: [target.targets.pop()] } }
	return TargetResult{}
}
