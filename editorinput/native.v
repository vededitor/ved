// SPDX-License-Identifier: GPL-3.0-or-later
module editorinput

import sync.arc

pub enum NoticeKind {
	input_ignored
	input_handled
	unfold_selections
	notify
	signature_help
	completion
	refresh_linked_ranges
	refresh_edit_prediction
	rewrap
	composition_highlight
	pending_highlight
	clear_composition
	clear_pending
	group_transaction
	log_error
}

pub struct Notice implements IClone {
pub:
	kind        NoticeKind
	text        string
	range       ?Range
	ranges      []Range
	flag        bool
	transaction u64
}

pub struct BufferVersion implements Copy {
pub:
	buffer_id u64
	version   u64
}

pub struct OrderedCapture implements Copy {
pub:
	full_match_len int
	number         ?u32
}

pub struct SnippetCandidate implements IClone {
pub:
	name string
	body string
}

pub struct SnippetQuery implements IClone {
pub:
	language ?string
}

pub struct Snippet implements IClone {
pub:
	text     string
	tabstops [][]Range
}

pub enum EditorCommand {
	select_beginning
	select_end
	backspace
	delete
	cut
	rewrap
}

pub struct CommandResult implements Owned {
pub:
	snapshot            Snapshot
	selections          []Selection
	clipboard           string
	newest_selection_id u64
	autoclose_regions   []AutocloseRegion
	linked_edit_ranges  []LinkedRangeSet
	marked_ranges       ?[]Range
	pending_ranges      ?[]Range
	ime_transaction     ?u64
	temporary_ranges    []Range
}

// All function pointers must be capture-free: callback-owned environment storage
// belongs to the native host lease. Borrowed snapshots and arguments never escape.
// These are only dependencies defined outside input.rs, not source-local logic.
pub struct HitTest implements IClone {
pub:
	snapshot Snapshot
	offset   int
}

pub struct BufferLineTarget implements Copy {
pub:
	buffer_id       u64
	next_row_offset int
	buffer_len      int
}

pub struct NativeApi {
pub:
	release_host                fn (u64) = missing_release
	apply                       fn (u64, &Snapshot, EditRequest) !EditResult = missing_apply
	begin_transaction           fn (u64) !OptionalTicket                     = missing_begin
	end_transaction             fn (u64) = missing_release
	adjusted_selections         fn (u64, &Snapshot, &[]Selection) ![]Selection        = missing_adjusted
	resolve_wrapping_selections fn (u64, &Snapshot, &[]Selection) ![]Selection        = missing_adjusted
	buffer_line_target          fn (u64, &Snapshot, int) ?BufferLineTarget            = missing_line_target
	select                      fn (u64, &[]Selection, bool, bool, bool) ![]Selection = missing_select
	notice                      fn (u64, &Notice) !                                   = missing_notice
	jsx_versions                fn (u64, &[]Edit) ![]BufferVersion                    = missing_versions
	jsx_finish                  fn (u64, []BufferVersion) !                           = missing_jsx
	is_word                     fn (u64, u64, rune, bool) bool                        = missing_word
	emoji                       fn (u64, &string) ?string                             = missing_emoji
	word_is_emojis              fn (u64, &string) bool                                = missing_word_emojis
	ordered_capture             fn (u64, &OrderedList, &string) ?OrderedCapture       = missing_ordered
	movement                    fn (u64, &Snapshot, Movement, int, bool) !int         = missing_movement
	greedy_deletion             fn (u64, &Snapshot, int, int, bool) !int              = missing_greedy
	command                     fn (u64, &Editor, EditorCommand, bool) !CommandResult = missing_command
	write_clipboard             fn (u64, string) ! = missing_clipboard
	has_project                 fn (u64) bool      = missing_project
	snippets_for                fn (u64, &SnippetQuery) ![]SnippetCandidate         = missing_snippets
	parse_snippet               fn (u64, &string) !Snippet                          = missing_parse_snippet
	insert_snippet              fn (u64, &Editor, &[]Range, Snippet) !CommandResult = missing_insert_snippet
	format                      fn (u64, &string) !OptionalTicket                   = missing_format
	detach_task                 fn (u64, u64, DetachedFormat) !                     = missing_detach
	cancel_task                 fn (u64, u64)                  = missing_task
	release_task                fn (u64, u64)                  = missing_task
	layout                      fn (u64) !Layout               = missing_layout
	display_position            fn (u64, int) !DisplayPosition = missing_display
	hit_test                    fn (u64, f64, f64) ?HitTest    = missing_hit
	next_line_boundary          fn (u64, &Snapshot, int) !int  = missing_boundary
	horizontal_position         fn (u64, int) !f64             = missing_horizontal
}

struct HostCore implements Drop {
	id  u64
	api NativeApi
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

pub fn new_host(id u64, api NativeApi) Host {
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (h &Host) clone() Host { return Host{ core: h.core.clone() } }

@[markused]
pub fn (mut h Host) drop() { h.core.drop() }

@[markused]
fn (mut h HostCore) drop() { h.api.release_host(h.id) }

// A successful detach transfers a real host owner to the executor alongside the
// native task. Failed detachment leaves the original cancellable task alive.
pub struct DetachedFormat implements Owned {
	host Host
}

pub struct FormatTask implements Owned, Drop {
	host   Host
	ticket u64
mut:
	detached bool
	released bool
}

pub fn (mut task FormatTask) detach() ! {
	if task.detached || task.released { return error('formatting task was already consumed') }
	core := task.host.core.get()
	core.api.detach_task(core.id, task.ticket, DetachedFormat{ host: task.host.clone() })!
	task.detached = true
}

@[markused]
pub fn (mut task FormatTask) drop() {
	if task.released { return }
	if !task.detached {
		core := task.host.core.get()
		core.api.cancel_task(core.id, task.ticket)
		core.api.release_task(core.id, task.ticket)
	}
	task.released = true
	task.host.drop()
}

pub fn adopt_format_task(host &Host, ticket u64) FormatTask {
	return FormatTask{ host: host.clone(), ticket: ticket }
}

fn (e &Editor) format(value &string) ! {
	core := e.host.core.get()
	ticket_option := core.api.format(core.id, value) or {
		e.notice(Notice{ kind: .log_error, text: err.msg() })!
		return
	}
	if ticket := ticket_option.value {
		mut task := adopt_format_task(&e.host, ticket)
		defer { task.drop() }
		task.detach() or { e.notice(Notice{ kind: .log_error, text: err.msg() })! }
	}
}

fn (e &Editor) notice(value Notice) ! {
	core := e.host.core.get()
	core.api.notice(core.id, &value)!
}

fn (mut e Editor) command(kind EditorCommand, flag bool) ! {
	core := e.host.core.get()
	result := core.api.command(core.id, &e, kind, flag)!
	e.apply_command_result(&result)
	if kind == .cut { core.api.write_clipboard(core.id, result.clipboard.clone())! }
}

fn missing_release(_ u64) { panic('missing input editor host release/end-transaction adapter') }

fn missing_apply(_ u64, _ &Snapshot, _ EditRequest) !EditResult {
	return error('missing MultiBuffer edit/anchor adapter')
}

fn missing_begin(_ u64) !OptionalTicket { return error('missing editor transaction adapter') }

fn missing_select(_ u64, _ &[]Selection, _ bool, _ bool, _ bool) ![]Selection {
	return error('missing editor selection adapter')
}

fn missing_notice(_ u64, _ &Notice) ! {
	return error('missing editor event/highlight/completion adapter')
}

fn missing_versions(_ u64, _ &[]Edit) ![]BufferVersion {
	return error('missing JSX initial buffer versions adapter')
}

fn missing_jsx(_ u64, _ []BufferVersion) ! { return error('missing JSX autoclose adapter') }

fn missing_word(_ u64, _ u64, _ rune, _ bool) bool {
	panic('missing language character classifier')
}

fn missing_emoji(_ u64, _ &string) ?string { panic('missing emoji shortcode registry') }

fn missing_word_emojis(_ u64, _ &string) bool { panic('missing Unicode emoji word classifier') }

fn missing_ordered(_ u64, _ &OrderedList, _ &string) ?OrderedCapture {
	panic('missing Rust-compatible regex captures adapter')
}

fn missing_movement(_ u64, _ &Snapshot, _ Movement, _ int, _ bool) !int {
	return error('missing editor movement adapter')
}

fn missing_greedy(_ u64, _ &Snapshot, _ int, _ int, _ bool) !int {
	return error('missing editor greedy-deletion adapter')
}

fn missing_command(_ u64, _ &Editor, _ EditorCommand, _ bool) !CommandResult {
	return error('missing sibling editor command adapter')
}

fn missing_clipboard(_ u64, _ string) ! { return error('missing clipboard adapter') }

fn missing_project(_ u64) bool { panic('missing editor project availability adapter') }

fn missing_snippets(_ u64, _ &SnippetQuery) ![]SnippetCandidate {
	return error('missing project snippet-store adapter')
}

fn missing_parse_snippet(_ u64, _ &string) !Snippet {
	return error('missing snippet parser adapter')
}

fn missing_insert_snippet(_ u64, _ &Editor, _ &[]Range, _ Snippet) !CommandResult {
	return error('missing snippet insertion adapter')
}

fn missing_format(_ u64, _ &string) !OptionalTicket {
	return error('missing on-type formatting adapter')
}

fn missing_detach(_ u64, _ u64, _ DetachedFormat) ! {
	return error('missing detached formatting executor')
}

fn missing_task(_ u64, _ u64) { panic('missing formatting task lifetime adapter') }

fn missing_layout(_ u64) !Layout { return error('missing text layout adapter') }

fn missing_display(_ u64, _ int) !DisplayPosition {
	return error('missing display-map position adapter')
}

fn missing_hit(_ u64, _ f64, _ f64) ?HitTest { panic('missing last-position-map hit-test adapter') }

fn missing_boundary(_ u64, _ &Snapshot, _ int) !int {
	return error('missing display-map line boundary adapter')
}

fn missing_horizontal(_ u64, _ int) !f64 {
	return error('missing layout horizontal position adapter')
}

fn missing_adjusted(_ u64, _ &Snapshot, _ &[]Selection) ![]Selection {
	return error('missing adjusted/wrapping-block selections adapter')
}

fn missing_line_target(_ u64, _ &Snapshot, _ int) ?BufferLineTarget {
	panic('missing underlying-buffer row mapping adapter')
}

fn (mut e Editor) apply_command_result(result &CommandResult) {
	e.snapshot = result.snapshot.clone()
	e.selections = result.selections.clone()
	e.newest_selection_id = result.newest_selection_id
	e.autoclose_regions = result.autoclose_regions.clone()
	e.linked_edit_ranges = result.linked_edit_ranges.clone()
	e.marked_ranges = if ranges := result.marked_ranges { ?[]Range(ranges.clone()) } else { none }
	e.pending_ranges = if ranges := result.pending_ranges { ?[]Range(ranges.clone()) } else { none }
	e.ime_transaction = result.ime_transaction
	e.temporary_ranges = result.temporary_ranges.clone()
}

// Deliver owning results from native asynchronous edits on the UI executor.
// The queue owns the update until this exclusive Editor borrow applies it.
pub fn (mut e Editor) apply_native_update(update CommandResult) {
	e.apply_command_result(&update)
}

pub fn (e &Editor) captured_ranges() []Range { return e.temporary_ranges.clone() }
