// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommandselector

import sync.arc

// A consumed scheduler job owns the native awaited operation and only a Weak
// picker. The delegate retains the cancellation handle, matching GPUI Task.
pub struct ExecutionTask implements Drop {
	picker  arc.Weak[NativeHandle]
	command string
mut:
	sources   []ExecuteSource
	completed bool
	dropped   bool
}

fn (mut task ExecutionTask) take_source() ExecuteSource { return task.sources.pop() }

@[markused]
fn (mut task ExecutionTask) drop() {
	if task.dropped { return }
	task.dropped = true
	for task.sources.len > 0 {
		source := task.take_source()
		drop_owned(source)
	}
	task.picker.drop()
	unsafe {
		task.sources.free()
		task.command.free()
	}
}

pub struct ExecutionCompletion implements Drop {
	picker     arc.Weak[NativeHandle]
	execution  ExecutionKind
	error_text string
}

@[markused]
fn (mut completion ExecutionCompletion) drop() {
	completion.picker.drop()
	unsafe { completion.error_text.free() }
}

pub fn complete_execution_task(mut task ExecutionTask, mut host Host) ?ExecutionCompletion {
	if task.completed { return none }
	task.completed = true
	mut source := task.take_source()
	defer { drop_owned(source) }
	result := source.await_result() or {
		message := 'Failed to execute LSP command ${task.command}: ${err.msg()}'
		host.log_error(&message)
		return ExecutionCompletion{ picker: task.picker.clone(), execution: .failed, error_text: message }
	}
	if display := result.display {
		message := 'LSP command ${task.command} returned ${display}'
		host.log_info(&message)
	}
	return ExecutionCompletion{ picker: task.picker.clone(), execution: .idle }
}

// The scheduler calls this only under the native picker's exclusive update.
// ptr_eq prevents applying a completion to an unrelated delegate/entity pair.
pub fn finish_execution(mut delegate Delegate, picker &arc.Arc[NativeHandle], completion ExecutionCompletion, mut host Host) {
	owner := completion.picker.upgrade() or { return }
	if !arc.ptr_eq(&owner, picker) { return }
	release_handles(mut delegate.running)
	delegate.execution = completion.execution
	delegate.execution_error = completion.error_text.clone()
	host.set_editor_read_only(delegate.arguments_editor.get().id, false)
	host.notify_picker(picker.get().id)
	if completion.execution == .idle { delegate.dismissed(mut host) }
}

pub struct MatchTask implements Drop {
	picker arc.Weak[NativeHandle]
mut:
	sources   []MatchSource
	completed bool
	dropped   bool
}

fn (mut task MatchTask) take_source() MatchSource { return task.sources.pop() }

@[markused]
fn (mut task MatchTask) drop() {
	if task.dropped { return }
	task.dropped = true
	for task.sources.len > 0 {
		source := task.take_source()
		drop_owned(source)
	}
	task.picker.drop()
	unsafe { task.sources.free() }
}

struct AllCandidates implements MatchSource, Drop {
	candidates arc.Arc[CandidateList]
	background arc.Arc[NativeHandle]
mut:
	dropped bool
}

fn (mut source AllCandidates) await_matches() []StringMatch {
	mut matches := []StringMatch{cap: source.candidates.get().values.len}
	for index in 0 .. source.candidates.get().values.len {
		matches << StringMatch{ candidate_id: index, text: source.candidates.get().values[index].text.clone() }
	}
	return matches
}

@[markused]
fn (mut source AllCandidates) drop() {
	if source.dropped { return }
	source.dropped = true
	source.candidates.drop()
	source.background.drop()
}

pub fn (delegate &Delegate) update_matches(query string, picker &arc.Arc[NativeHandle], mut host Host) MatchTask {
	background := host.background_executor()
	candidates := delegate.candidates.clone()
	source := if query.len == 0 {
		MatchSource(AllCandidates{ candidates: candidates, background: background })
	} else {
		host.begin_fuzzy_match(candidates, query, false, true, 100, arc.new_atomic(false), background)
	}
	return MatchTask{ picker: picker.downgrade(), sources: [source] }
}

pub struct MatchCompletion implements Drop {
	picker  arc.Weak[NativeHandle]
	matches []StringMatch
}

@[markused]
fn (mut completion MatchCompletion) drop() {
	completion.picker.drop()
	unsafe { completion.matches.free() }
}

pub fn complete_match_task(mut task MatchTask) ?MatchCompletion {
	if task.completed { return none }
	task.completed = true
	mut source := task.take_source()
	defer { drop_owned(source) }
	return MatchCompletion{ picker: task.picker.clone(), matches: source.await_matches() }
}

pub fn finish_matches(mut delegate Delegate, picker &arc.Arc[NativeHandle], completion MatchCompletion, mut host Host) {
	owner := completion.picker.upgrade() or { return }
	if !arc.ptr_eq(&owner, picker) { return }
	delegate.matches = completion.matches.clone()
	delegate.selected = 0
	host.reset_picker_selection(picker.get().id, 0, false)
	host.notify_picker(picker.get().id)
}
