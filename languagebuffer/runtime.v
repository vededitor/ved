// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

struct TaskLease implements Drop {
	id u64
	finished arc.Atomic[bool]
	cancel fn (u64) = no_release
}
@[markused]
fn (mut lease TaskLease) drop() { if !lease.finished.load() { lease.cancel(lease.id) } }
struct TaskOwner implements IClone, Drop {
	lease arc.Arc[TaskLease]
}
@[markused]
fn (mut owner TaskOwner) drop() { owner.lease.drop() }
pub struct TaskTicket implements IClone, Drop {
pub:
	id u64
mut:
	lease arc.Weak[TaskLease]
}
@[markused]
fn (mut ticket TaskTicket) drop() { ticket.lease.drop() }
fn (owner &TaskOwner) ticket() TaskTicket { return TaskTicket{id:owner.lease.get().id,lease:owner.lease.downgrade()} }
fn (owner &TaskOwner) finish() { owner.lease.get().finished.store(true) }
pub fn (ticket &TaskTicket) is_alive() bool {
	if mut owner:=ticket.lease.upgrade() { defer{owner.drop()};return !owner.get().finished.load() }
	return false
}

pub struct ParseWatch implements IClone {
	value arc.Arc[arc.Atomic[int]]
}
pub fn (watch &ParseWatch) status() ParseStatus { return if watch.value.get().load()==0 { .idle } else { .parsing } }
pub fn (watch &ParseWatch) is_ready() bool { return watch.status()==.idle }

pub struct ChangeValues {
pub mut:
	buffer_ids map[u64]bool
}
struct ChangesCell {
mut:
	values shared ChangeValues
}
pub struct ChangedBuffers implements IClone {
	owner arc.Arc[ChangesCell]
}
pub fn changed_buffers() ChangedBuffers { shared values:=ChangeValues{};return ChangedBuffers{owner:arc.new(ChangesCell{values:values})} }
pub fn (set &ChangedBuffers) contains(id u64) bool { cell:=set.owner.get();rlock cell.values{return id in cell.values.buffer_ids} }

pub struct CompletionState {
pub mut:
	done bool
	closed bool
	edit ?Timestamp
	transaction ?Transaction
	error_message string
}
struct CompletionCell {
mut:
	state shared CompletionState
}
pub struct CompletionReceiver implements IClone {
	owner arc.Arc[CompletionCell]
}
struct CompletionSender implements Drop {
	owner arc.Arc[CompletionCell]
}
@[markused]
fn (mut sender CompletionSender) drop() { cell:=sender.owner.get();lock cell.state{if !cell.state.done {cell.state.closed=true}};sender.owner.drop() }
fn completion_channel() (CompletionSender,CompletionReceiver) {
	shared state:=CompletionState{}
	owner:=arc.new(CompletionCell{state:state})
	return CompletionSender{owner:owner.clone()},CompletionReceiver{owner:owner}
}
pub fn (receiver &CompletionReceiver) result() CompletionState {cell:=receiver.owner.get();rlock cell.state {return CompletionState{done:cell.state.done,closed:cell.state.closed,edit:cell.state.edit,transaction:cell.state.transaction_owner(),error_message:cell.state.error_message.clone()}}}
fn (sender &CompletionSender) complete(edit ?Timestamp,transaction ?Transaction,message string) {cell:=sender.owner.get();lock cell.state{cell.state.edit=edit;cell.state.transaction=transaction;cell.state.error_message=message;cell.state.done=true}}

pub struct BufferEntity implements IClone {
pub:
	resource SharedResource
	read fn (&BufferEntity) BufferSnapshot = missing_entity_read
	edit fn (&BufferEntity,[]TextEdit) ?Timestamp = missing_entity_edit
}
fn missing_entity_read(_ &BufferEntity) BufferSnapshot {panic('languagebuffer: missing base Entity<Buffer>.read adapter')}
fn missing_entity_edit(_ &BufferEntity,_ []TextEdit) ?Timestamp {panic('languagebuffer: missing base Entity<Buffer>.edit adapter')}
struct BufferBranchState implements IClone {
	base_buffer BufferEntity
mut:
	merged_operations []Timestamp
}
struct ReloadState {
	task TaskOwner
	sender CompletionSender
	previous_version Version
	force_encoding ?string
}
struct ParsingState {
	task TaskOwner
	parsed_version Version
	language Language
	registry ?LanguageRegistry
}
pub struct ParseWork implements IClone {
pub:
	ticket TaskTicket
	input ParseInput
}
pub fn (work ParseWork) run(adapters &SnapshotAdapters) !SyntaxSnapshot {
	if !work.ticket.is_alive(){return error('languagebuffer: cancelled parse')}
	result:=adapters.parse(work.input)!
	if !result.complete{return error('languagebuffer: asynchronous parser did not complete')}
	return result.syntax
}
pub struct ReloadWork implements IClone {
pub:
	ticket TaskTicket
	file FileHandle
	target_encoding string
	force_non_unicode bool
	mtime ?i64
}
pub struct ReloadOutput implements IClone {
pub:
	text string
	encoding string
	has_bom bool
	mtime ?i64
}
pub fn (work &ReloadWork) run(adapters &NativeAdapters) !ReloadOutput {
	if !work.ticket.is_alive(){return error('languagebuffer: cancelled reload')}
	bytes:=work.file.load_bytes()!
	decoded:=adapters.decode(DecodeRequest{bytes:bytes.clone(),target_encoding:work.target_encoding.clone(),force_non_unicode:work.force_non_unicode})!
	if decoded.binary{return error('Binary files are not supported')}
	mut bom:=false
	if !work.force_non_unicode {
		bom=match decoded.encoding { 'UTF-8'{bytes.len>=3&&bytes[0]==0xef&&bytes[1]==0xbb&&bytes[2]==0xbf} 'UTF-16LE'{bytes.len>=2&&bytes[0]==0xff&&bytes[1]==0xfe} 'UTF-16BE'{bytes.len>=2&&bytes[0]==0xfe&&bytes[1]==0xff} else{false} }
	}
	return ReloadOutput{text:decoded.text,encoding:decoded.encoding,has_bom:bom,mtime:work.mtime}
}
pub struct AutoindentWork implements IClone {
pub:
	ticket TaskTicket
	snapshot BufferSnapshot
	requests []arc.Arc[AutoindentRequest]
}

pub struct Context {
pub:
	adapters NativeAdapters
pub mut:
	next_id u64 = 1
	notifications u64
	events []BufferEvent
	parse_jobs []ParseWork
	reload_jobs []ReloadWork
	autoindent_jobs []AutoindentWork
}
pub fn (mut cx Context) emit(event BufferEvent) {cx.events<<event}
pub fn (mut cx Context) notify(){cx.notifications++}
fn (mut cx Context) task() TaskOwner {id:=cx.next_id;cx.next_id++;return TaskOwner{lease:arc.new(TaskLease{finished:arc.new_atomic(false),id:id,cancel:cx.adapters.cancel_task})}}
pub fn (mut cx Context) take_events() []BufferEvent {result:=cx.events;cx.events=[]BufferEvent{};return result}
pub fn (mut cx Context) take_parse_jobs() []ParseWork {result:=cx.parse_jobs;cx.parse_jobs=[]ParseWork{};return result}
pub fn (mut cx Context) take_reload_jobs() []ReloadWork {result:=cx.reload_jobs;cx.reload_jobs=[]ReloadWork{};return result}
pub fn (mut cx Context) take_autoindent_jobs() []AutoindentWork {result:=cx.autoindent_jobs;cx.autoindent_jobs=[]AutoindentWork{};return result}

pub struct Buffer {
pub mut:
	text TextState
mut:
	branch_state ?BufferBranchState
	file_value ?FileHandle
	saved_mtime_value ?i64
	saved_version_value Version
	preview_version Version
	transaction_depth u32
	was_dirty_before_starting_transaction ?bool
	reload_task []ReloadState
	language_value ?Language
	content_language_detection bool
	autoindent_requests []arc.Arc[AutoindentRequest]
	wait_for_autoindent_txs []CompletionSender
	pending_autoindent []TaskOwner
	sync_parse_timeout ?u64 = u64(1000)
	syntax SyntaxSnapshot
	registry ?LanguageRegistry
	parse_finishing bool
	parse_task []ParsingState
	parse_watch ParseWatch
	non_text_updates u64
	diagnostics map[u64]DiagnosticSet
	remote_selections map[u32]SelectionSet
	diagnostics_timestamp Timestamp
	completion_triggers_value []string
	completion_triggers_per_server map[u64][]string
	completion_triggers_timestamp Timestamp
	deferred_ops []Operation
	capability_value Capability
	conflict bool
	changed_buffer_sets []arc.Weak[ChangesCell]
	modeline_value ?arc.Arc[ModelineSettings]
	subscriptions []SharedResource
	settings_value ?arc.Arc[LanguageSettings]
	settings_observer ?SharedResource
	tree_sitter_data arc.Arc[TreeSitterData]
	encoding_value string = 'UTF-8'
	bom bool
	reload_with_encoding_txns map[string]EncodingState
	adapters SnapshotAdapters
}

fn (state &CompletionState) transaction_owner() ?Transaction {if value:=state.transaction{return value.clone()};return none}

// Consume an unused sender before an early return. The explicit transfer also
// makes destruction independent of later branches that move it into a task.
fn close_completion(sender CompletionSender) {
 cell:=sender.owner.get();lock cell.state {cell.state.closed=true}
}
