// SPDX-License-Identifier: Apache-2.0
module gpuibenchcontext

import sync.arc

pub struct TraceScope implements Owned, Drop {
mut:
	collector         Handle      @[required]
	journal_collector Handle      @[required]
	trace_guard       Handle      @[required]
	api               ProfilerApi @[required]
}

pub fn start_trace_scope(journal_collector Handle, api &ProfilerApi) TraceScope {
	guard := api.trace_scope(api.context.native())
	return TraceScope{ collector: api.frame_collector(api.context.native()), journal_collector: journal_collector, trace_guard: guard, api: api.clone() }
}

@[markused]
pub fn (mut scope TraceScope) drop() {
	scope.collector.drop()
	scope.journal_collector.drop()
	scope.trace_guard.drop()
	scope.api.context.drop()
}

pub struct TracedEvents implements Owned {
pub:
	frame_events    []FrameEvent
	journal_entries []JournalEntry
}

pub fn (scope TraceScope) finish() TracedEvents {
	mut owned := scope
	defer { owned.drop() }
	return TracedEvents{ frame_events: owned.api.collect_frames(owned.api.context.native(), owned.collector.native()), journal_entries: owned.api.collect_journal(owned.api.context.native(), owned.journal_collector.native()) }
}

pub fn (events &TracedEvents) foreground_events() []ForegroundEvent {
	mut result := []ForegroundEvent{}
	for entry in &events.journal_entries { if entry.is_event { result << entry.event } }
	return result
}

pub struct MeasuredTaskInput implements Owned, Drop {
pub mut:
	input       Value
	trace_scope []TraceScope
}

@[markused]
pub fn (mut input MeasuredTaskInput) drop() {
	input.input.drop()
	input.trace_scope = []TraceScope{}
}

pub struct MeasuredTaskOutput implements Owned, Drop {
mut:
	dropped bool
pub mut:
	trace_scope []TraceScope
	report      BenchReport @[required]
	output      Value
}

@[markused]
pub fn (mut output MeasuredTaskOutput) drop() {
	if output.dropped { return }
	output.dropped = true
	defer {
		output.report.drop()
		output.output.drop()
		output.trace_scope = []TraceScope{}
	}
	assert output.trace_scope.len == 1, 'measured task output should retain its trace scope'
	scope := output.trace_scope.pop()
	events := scope.finish()
	output.report.record_frame_timings(&events.frame_events)
	foreground := events.foreground_events()
	output.report.record_foreground_events(&foreground)
}

struct CompletionState {
mut:
	values []Value
}

struct CompletionCell implements Drop {
	state shared CompletionState
}

@[markused]
fn (mut cell CompletionCell) drop() {
	lock cell.state {
		cell.state.values = []Value{}
	}
}

pub struct Completion implements Owned, IClone, Drop {
	cell arc.Arc[CompletionCell]
}

fn completion() Completion {
	return Completion{ cell: arc.new(CompletionCell{ state: CompletionState{} }) }
}

pub fn (value &Completion) clone() Completion { return Completion{ cell: value.cell.clone() } }

@[markused]
pub fn (mut value Completion) drop() { value.cell.drop() }

fn (value &Completion) take() ?Value {
	cell := value.cell.get()
	lock cell.state {
		if cell.state.values.len == 0 { return none }
		return cell.state.values.pop()
	}
}

fn (value &Completion) put(output Value) {
	cell := value.cell.get()
	lock cell.state {
		assert cell.state.values.len == 0
		cell.state.values << output
	}
}

pub struct CompletionWork implements Owned, Drop {
mut:
	task     Handle @[required]
	output   Completion
	runtime  RuntimeOwner @[required]
	finished bool
}

@[markused]
pub fn (mut work CompletionWork) drop() {
	work.task.drop()
	work.output.drop()
	work.runtime.drop()
}

pub fn (mut work CompletionWork) poll() bool {
	if work.finished { return true }
	if value := work.runtime.api.get().poll_task(&work.task) {
		work.output.put(value)
		work.finished = true
	}
	return work.finished
}
