// SPDX-License-Identifier: GPL-3.0-or-later
module tabularparser

import sync.arc
import time

// These types are integration boundaries for GPUI Entity, Subscription, App and
// Task. A host schedules ParseJob after delay_ns, then applies its completion on
// the UI thread. The handles own actual reference-counted/cancellation state.
fn no_release(_ u64) {}

pub struct EditorLease implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

pub fn (mut lease EditorLease) drop() { lease.release(lease.id) }

pub struct Editor {
	lease arc.Arc[EditorLease]
}

pub fn new_editor(id u64) Editor { return Editor{ lease: arc.new(EditorLease{ id: id }) } }

pub fn new_native_editor(id u64, release fn (u64)) Editor {
	return Editor{ lease: arc.new(EditorLease{ id: id, release: release }) }
}

pub fn (editor &Editor) clone() Editor { return Editor{ lease: editor.lease.clone() } }

pub fn (editor &Editor) id() u64 { return editor.lease.get().id }

pub struct Subscription implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

pub fn (mut subscription Subscription) drop() { subscription.release(subscription.id) }

pub struct EditorState {
pub:
	editor       Editor
	subscription Subscription
}

pub struct EditorRecord {
pub:
	id            u64
	is_singleton  bool
	has_extension bool
	extension     string
	snapshot      ?BufferSnapshot
}

pub fn editor_record(id u64, file_name ?string, snapshot ?BufferSnapshot, is_singleton bool) EditorRecord {
	mut extension := ''
	mut has_extension := false
	if file := file_name {
		// Path::extension treats a leading dot as part of a dotfile's name.
		name := file.all_after_last('/')
		if name != '..' {
			index := name.last_index('.') or { -1 }
			if index > 0 {
				extension = name[index + 1..]
				has_extension = true
			}
		}
	}
	return EditorRecord{
		id:            id
		is_singleton:  is_singleton
		has_extension: has_extension
		extension:     extension
		snapshot:      snapshot
	}
}

pub struct App {
	records arc.Arc[[]EditorRecord]
}

pub fn new_app(records []EditorRecord) App { return App{ records: arc.new(records) } }

fn (app &'a App) record['a](id u64) ?&'a EditorRecord {
	rows := app.records.get()
	for i in 0 .. rows.len { if (*rows)[i].id == id { return &(*rows)[i] } }
	return none
}

// Bind the returned reference to its storage owner as a receiver. The current
// checker does not propagate this loan through a free function with two
// reference parameters, despite its named lifetime annotation.
pub fn (cx &'a App) editor_file_extension['a](editor &Editor) ?&'a string {
	record := cx.record(editor.id()) or { return none }
	if !record.is_singleton || !record.has_extension { return none }
	return &record.extension
}

pub fn format_from_editor(editor &Editor, cx &App) ?TabularFormat {
	extension := cx.editor_file_extension(editor) or { return none }
	return format_from_extension(extension)
}

struct PaneToken {}

pub struct ParsingTask implements Drop {
	cancelled arc.Atomic[bool]
}

pub fn (mut task ParsingTask) drop() { task.cancelled.store(true) }

pub struct ParseJob {
pub:
	delay_ns        u64
	requested_at_ns u64
mut:
	editor     Editor
	view       arc.Weak[PaneToken]
	cancelled  arc.Atomic[bool]
	request_id u64
}

// The executor can supply its monotonic clock. Reads bracket the actual parse;
// callers never need to predict a completion timestamp before parsing starts.
pub struct ParseClock {
pub:
	now_ns fn () u64 = time.sys_mono_now
}

pub struct ParseCompletion {
	request_id        u64
	view              arc.Weak[PaneToken]
	cancelled         arc.Atomic[bool]
	single_file       bool
	contents          ?TableLikeContent
	parse_error       ?string
	parse_duration_ns u64
	parse_end_time_ns u64
}

pub struct TableState {
pub mut:
	loading              bool
	contents             TableLikeContent
	parsing_duration_ns  ?u64
	parsing_completed_ns ?u64
	set_contents_count   int
}

pub struct PreviewPane {
mut:
	owner               arc.Arc[PaneToken]
	active_editor_state EditorState
	parsing_task        ?ParsingTask
	request_id          u64
pub mut:
	is_parsing             bool
	parse_error            ?string
	last_parse_end_time_ns ?u64
	table                  TableState
	notifications          int
}

pub fn new_preview(editor Editor, subscription Subscription) PreviewPane {
	return PreviewPane{ owner: arc.new(PaneToken{}), active_editor_state: EditorState{ editor: editor, subscription: subscription } }
}

pub fn (mut view PreviewPane) parse_from_active_editor(wait_for_debounce bool, now_ns u64) ParseJob {
	editor := view.active_editor_state.editor.clone()
	view.is_parsing = true
	view.table.loading = true
	task, job := view.parse_in_background(wait_for_debounce, editor, now_ns)
	// Replacing the Task cancels its old job through its Drop implementation.
	view.parsing_task = task
	return job
}

pub fn (mut view PreviewPane) parse_in_background(wait_for_debounce bool, editor Editor, now_ns u64) (ParsingTask, ParseJob) {
	mut delay := u64(0)
	if wait_for_debounce {
		// Smart debouncing: check if cooldown period has already passed
		if last_end := view.last_parse_end_time_ns {
			assert last_end <= ~u64(0) - reparse_debounce_ns
			cooldown_until := last_end + reparse_debounce_ns
			if now_ns < cooldown_until {
				delay = cooldown_until - now_ns
			} else {
				delay = 0
			} // Cooldown already passed, parse immediately
		} else {
			delay = 0
		} // First parse, no debounce
	}
	view.request_id++
	cancelled := arc.new_atomic(false)
	return ParsingTask{ cancelled: cancelled.clone() }, ParseJob{
		editor:          editor
		view:            view.owner.downgrade()
		cancelled:       cancelled.clone()
		request_id:      view.request_id
		delay_ns:        delay
		requested_at_ns: now_ns
	}
}

// run consumes a queued job exactly once; the missing executor invokes it off
// the UI thread after the requested timer expires.
pub fn (job ParseJob) run(cx &App) !ParseCompletion {
	clock := ParseClock{}
	return job.run_with_clock(cx, &clock)
}

pub fn (job ParseJob) run_with_clock(cx &App, clock &ParseClock) !ParseCompletion {
	if job.cancelled.load() { return error('parse task cancelled') }
	_ := job.view.upgrade() or { return error('preview was dropped') }
	timer_now := clock.now_ns()
	if timer_now < job.requested_at_ns || timer_now - job.requested_at_ns < job.delay_ns {
		return error('parse debounce timer has not elapsed')
	}
	mut snapshot := ?BufferSnapshot(none)
	mut format := TabularFormat.csv
	mut recognized := false
	mut extension_description := 'None'
	if record := cx.record(job.editor.id()) {
		if record.is_singleton { snapshot = record.clone_snapshot() }
		if record.is_singleton && record.has_extension {
			extension_description = 'Some("${record.extension}")'
			if detected := format_from_extension(&record.extension) {
				format = detected
				recognized = true
			}
		}
	}
	if !recognized {
		message := 'unrecognized tabular data extension ${extension_description}, defaulting to CSV'
		host_log_warning(&message)
	}
	buffer := snapshot or {
		return ParseCompletion{
			request_id:  job.request_id
			view:        job.view
			cancelled:   job.cancelled
			single_file: false
			parse_error: 'Preview requires a single file'
		}
	}
	mut contents := ?TableLikeContent(none)
	mut parse_error := ?string(none)
	parse_start_ns := clock.now_ns()
	if parsed := format.parse(&buffer) {
		contents = parsed
	} else {
		parse_error = err.msg()
	}
	duration_end_ns := clock.now_ns()
	parse_end_ns := clock.now_ns()
	if duration_end_ns < parse_start_ns || parse_end_ns < duration_end_ns {
		return error('invalid parse clock readings')
	}
	message := 'Parsed data in ${(duration_end_ns - parse_start_ns) / 1000000}ms'
	host_log_debug(&message)
	return ParseCompletion{
		request_id:        job.request_id
		view:              job.view
		cancelled:         job.cancelled
		single_file:       true
		contents:          contents
		parse_error:       parse_error
		parse_duration_ns: duration_end_ns - parse_start_ns
		parse_end_time_ns: parse_end_ns
	}
}

pub fn (mut view PreviewPane) apply(completion ParseCompletion) bool {
	clock := ParseClock{}
	return view.apply_with_clock(completion, &clock)
}

pub fn (mut view PreviewPane) apply_with_clock(completion ParseCompletion, clock &ParseClock) bool {
	if completion.cancelled.load() || completion.request_id != view.request_id { return false }
	owner := completion.view.upgrade() or { return false }
	if !arc.ptr_eq(&owner, &view.owner) { return false }
	view.is_parsing = false
	if !completion.single_file {
		view.parse_error = completion.parse_error
		view.notifications++
		// The Rust single-file error branch leaves the table loading flag alone.
		return true
	}
	view.last_parse_end_time_ns = completion.parse_end_time_ns
	if contents := completion.contents {
		message := 'Parsed ${contents.rows.len} rows'
		host_log_debug(&message)
		view.parse_error = none
		view.table.parsing_duration_ns = completion.parse_duration_ns
		view.table.parsing_completed_ns = clock.now_ns()
		// `set_contents` recomputes filters/widths/mapping and clears the loading state.
		view.table.contents = contents
		view.table.loading = false
		view.table.set_contents_count++
	} else {
		view.parse_error = completion.parse_error
		view.table.loading = false
	}
	view.notifications++
	return true
}

fn (record &EditorRecord) clone_snapshot() ?BufferSnapshot {
	if snapshot := record.snapshot { return snapshot.clone() }
	return none
}
