// SPDX-License-Identifier: GPL-3.0-or-later
// Production translation of crates/editor/src/diagnostics.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module editordiagnostics

import sync.arc

pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	contexts []NativeRelease
	dropped  bool
}

pub fn native_handle(id u64, context NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, contexts: [context] })
}

@[markused]
fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.contexts.len > 0 {
		mut context := handle.contexts.pop()
		context.release(handle.id)
		drop_owned(context)
	}
	unsafe { handle.contexts.free() }
}

pub enum Severity {
	off
	error
	warning
	information
	hint
}

pub struct SeverityFilter implements Copy {
pub:
	only ?Severity
	min  Severity = .hint
	max  Severity = .error
}

// Exact GoToDiagnosticSeverityFilter ordering from project_settings.rs.
pub fn (filter SeverityFilter) matches(severity Severity) bool {
	if only := filter.only { return only == severity }
	return severity_rank(severity) >= severity_rank(filter.min) && severity_rank(severity) <= severity_rank(filter.max)
}

fn severity_rank(severity Severity) int {
	return match severity {
		.hint { 0 }
		.information { 1 }
		.warning { 2 }
		else { 3 }
	}
}

pub enum Direction {
	next
	prev
}

pub enum ActiveKind {
	none
	all
	group
}

pub enum PredictionTrigger {
	diagnostic_navigation
}

pub enum LspDataKind {
	pull_diagnostics
}

pub struct Point implements Copy {
pub:
	row    u64
	column u64
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct Selection implements Copy {
pub:
	start    u64
	end      u64
	reversed bool
}

pub fn (selection Selection) head() u64 {
	return if selection.reversed { selection.start } else { selection.end }
}

// Native anchors retain their source identity and bias; conversion and excerpt
// containment belong to the missing multibuffer/text service.
pub struct Anchor implements Copy {
pub:
	id              u64
	buffer_id       ?u64
	raw_text_anchor ?u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct DiagnosticMessage implements IClone, Drop {
pub:
	text   string
	native arc.Arc[NativeHandle]
}

pub fn (message &DiagnosticMessage) clone() DiagnosticMessage {
	return DiagnosticMessage{ text: message.text.clone(), native: message.native.clone() }
}

@[markused]
fn (mut message DiagnosticMessage) drop() {
	message.native.drop()
	unsafe { message.text.free() }
}

pub struct Diagnostic implements IClone {
pub:
	message        DiagnosticMessage
	group_id       u64
	is_primary     bool
	is_unnecessary bool
	severity       Severity
}

pub struct DiagnosticEntry implements IClone {
pub:
	range      OffsetRange
	diagnostic Diagnostic
}

pub struct PointDiagnosticEntry implements IClone {
pub:
	range      PointRange
	diagnostic Diagnostic
}

pub struct SnapshotData implements Drop {
pub:
	native  arc.Arc[NativeHandle]
	len     u64
	entries []DiagnosticEntry
}

@[markused]
fn (mut data SnapshotData) drop() {
	data.native.drop()
	unsafe { data.entries.free() }
}

pub struct BufferSnapshot implements Drop, IClone {
pub:
	storage arc.Arc[SnapshotData]
}

pub fn buffer_snapshot(native arc.Arc[NativeHandle], length u64, entries []DiagnosticEntry) BufferSnapshot {
	return BufferSnapshot{ storage: arc.new(SnapshotData{ native: native, len: length, entries: entries }) }
}

pub fn (snapshot &BufferSnapshot) clone() BufferSnapshot {
	return BufferSnapshot{ storage: snapshot.storage.clone() }
}

pub fn (snapshot &BufferSnapshot) id() u64 { return snapshot.storage.get().native.get().id }

pub fn (snapshot &BufferSnapshot) len() u64 { return snapshot.storage.get().len }

pub fn (snapshot &'a BufferSnapshot) entry['a](index int) &'a DiagnosticEntry {
	return &snapshot.storage.get().entries[index]
}

@[markused]
fn (mut snapshot BufferSnapshot) drop() { snapshot.storage.drop() }

// A native diagnostic cursor traverses the original immutable snapshot and
// yields indices into its supplied entry table. It must preserve native order.
pub interface DiagnosticSource {
mut:
	next() ?int
	drop()
}

pub struct InlineDiagnostic implements IClone {
pub:
	message    string
	group_id   u64
	is_primary bool
	start      Point
	severity   Severity
}

pub struct InlineEntry implements IClone {
pub:
	anchor     Anchor
	diagnostic InlineDiagnostic
}

pub struct ActiveDiagnosticGroup implements Drop {
pub:
	active_range   AnchorRange
	active_message DiagnosticMessage
	group_id       u64
	blocks         []u64
}

@[markused]
fn (mut group ActiveDiagnosticGroup) drop() {
	group.active_message.drop()
	unsafe { group.blocks.free() }
}

pub struct BlockProperties implements Drop {
pub:
	native arc.Arc[NativeHandle]
}

@[markused]
fn (mut block BlockProperties) drop() { block.native.drop() }

// The vector's point entries share their message identities with the native
// snapshot. Its retained snapshot keeps those borrowed source entries alive.
pub struct DiagnosticGroup implements Drop {
pub:
	snapshot BufferSnapshot
	entries  []PointDiagnosticEntry
}

@[markused]
fn (mut group DiagnosticGroup) drop() {
	group.snapshot.drop()
	unsafe { group.entries.free() }
}

pub struct InlineSettings implements Copy {
pub:
	max_severity       ?Severity
	update_debounce_ms u64
}

pub struct PullSettings implements Copy {
pub:
	enabled     bool
	debounce_ms u64
}

pub struct Unit implements Copy {}

pub interface PullSource {
mut:
	await_result() !
	drop()
}

// All hooks are missing sibling/native services; assigned diagnostics logic
// remains in this module. Await hooks may suspend without a V editor borrow.
pub interface Host {
mut:
	set_global_renderer(renderer arc.Arc[RendererOwner])
	global_renderer() ?arc.Arc[RendererOwner]
	buffer_snapshot(editor_id u64) BufferSnapshot
	diagnostic_source(snapshot &BufferSnapshot, range OffsetRange) DiagnosticSource
	newest_selection(editor_id u64) Selection
	anchor_before(snapshot_id u64, offset u64) Anchor
	anchor_after(snapshot_id u64, offset u64) Anchor
	anchor_to_buffer_id(snapshot_id u64, anchor Anchor) ?u64
	anchor_to_offset(snapshot_id u64, anchor Anchor) u64
	anchor_compare(snapshot_id u64, left Anchor, right Anchor) int
	offset_to_point(snapshot_id u64, offset u64) Point
	anchor_in_excerpt(snapshot_id u64, text_anchor u64) bool
	intersects_fold(editor_id u64, offset u64) bool
	unfold(editor_id u64, range OffsetRange, inclusive bool, auto_scroll bool)
	select_cursor(editor_id u64, offset u64)
	refresh_edit_prediction(editor_id u64, immediate bool, force bool, trigger PredictionTrigger)
	editor_snapshot(editor_id u64) arc.Arc[NativeHandle]
	diagnostic_group(snapshot &BufferSnapshot, buffer_id u64, group_id u64) []PointDiagnosticEntry
	language_registry(editor_id u64) ?arc.Arc[NativeHandle]
	insert_blocks(editor_id u64, blocks []BlockProperties) []u64
	remove_blocks(editor_id u64, blocks []u64)
	message_rendered_eq(left &DiagnosticMessage, right &DiagnosticMessage) bool
	set_display_max_severity(editor_id u64, severity Severity)
	global_max_severity() ?Severity
	inline_settings() InlineSettings
	pull_settings() PullSettings
	notify(editor_id u64)
	await_timer(milliseconds u64)
	spawn_inline(task InlineTask) arc.Arc[NativeHandle]
	run_inline_background(work InlineWork) []InlineEntry
	project(editor_id u64) ?arc.Arc[NativeHandle]
	buffer(editor_id u64, buffer_id u64) ?arc.Arc[NativeHandle]
	spawn_lsp_data_tasks(editor_id u64, kind LspDataKind, buffer_id ?u64, buffers []arc.Arc[NativeHandle], factory PullFactory)
	begin_pull(project &arc.Arc[NativeHandle], buffer arc.Arc[NativeHandle]) PullSource
	pull_document_diagnostics_for_buffer_edit(project &arc.Arc[NativeHandle], buffer_id u64)
	log_error(message &string)
	log_expired_project_update()
}

fn release_handles(mut handles []arc.Arc[NativeHandle]) {
	for handles.len > 0 {
		handle := handles.pop()
		drop_owned(handle)
	}
}
