// SPDX-License-Identifier: GPL-3.0-or-later
module pickerpreview

import sync.arc

pub struct Point implements IClone, Copy {
pub:
	row    u32
	column u32
}

pub struct ScrollPoint implements IClone, Copy {
pub:
	x f64
	y f64
}

pub struct PointRange implements IClone, Copy {
pub:
	start Point
	end   Point
}

pub struct OffsetRange implements IClone, Copy {
pub:
	start u64
	end   u64
}

pub struct BufferAnchor implements IClone, Copy {
pub:
	id u64
}

pub enum AnchorKind {
	normal
	max
}

pub struct Anchor implements IClone, Copy {
pub:
	kind AnchorKind
	id   u64
}

pub struct AnchorRange implements IClone, Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct BufferAnchorRange implements IClone, Copy {
pub:
	start BufferAnchor
	end   BufferAnchor
}

pub struct MatchLocation implements IClone, Copy {
pub:
	anchor_range BufferAnchorRange
	range        OffsetRange
}

pub struct DisplayRange implements IClone, Copy {
pub:
	start Point
	end   Point
}

pub struct DisplayRanges {
pub:
	values []DisplayRange
}

pub enum Bias {
	left
	right
}

pub enum PreviewLayout {
	hidden
	below
	right
}

pub enum SourceKind {
	path
	buffer
	symbol
	message
}

pub enum ResourceKind {
	project
	worktree
	buffer
	editor
	multibuffer
	request
	task
	subscription
}

pub enum MultiBufferEvent {
	edited
	other
}

pub enum HighlightKey {
	picker_preview
}

pub enum HighlightColor {
	editor_active_line_background
	search_match_background
}

pub enum EditorSetting {
	read_only
	input_enabled
	forbid_vertical_scroll
	disable_scrollbars_and_minimap
	disable_inline_diagnostics
	disable_diagnostics
	disable_expand_excerpt_buttons
	disable_mouse_wheel_zoom
	show_gutter
	show_line_numbers
	show_breakpoints
	show_bookmarks
	show_code_actions
	show_runnables
	show_git_diff_gutter
	show_wrap_guides
	show_indent_guides
	show_cursor_when_unfocused
	soft_wrap_none
}

pub interface ResourceApi {
	release(id u64, kind ResourceKind)
}

pub struct Lease implements Owned, Drop {
pub:
	id   u64
	kind ResourceKind
mut:
	api    arc.Arc[ResourceApi]
	active bool
}

pub fn lease(id u64, kind ResourceKind, api ResourceApi) Lease {
	return Lease{ id: id, kind: kind, api: arc.new(api), active: true }
}

fn ready_lease() Lease { return Lease{ api: arc.new(ResourceApi(MissingServices{})) } }

pub fn (mut value Lease) drop() {
	if value.active {
		value.api.get().release(value.id, value.kind)
		value.active = false
	}
	value.api.drop()
}

struct NativeResource {
	lease Lease
}

pub struct Handle implements Owned, IClone, Drop {
mut:
	owner arc.Arc[NativeResource]
}

pub fn handle(id u64, kind ResourceKind, api ResourceApi) Handle {
	return Handle{arc.new(NativeResource{lease(id, kind, api)})}
}

fn empty_handle() Handle { return Handle{arc.new(NativeResource{ready_lease()})} }

pub fn (value &Handle) id() u64 { return value.owner.get().lease.id }

pub fn (value &Handle) clone() Handle { return Handle{value.owner.clone()} }

pub fn (mut value Handle) drop() { value.owner.drop() }

pub interface HighlightStyle {
	identity() u64
}

pub struct HighlightSpan implements IClone {
pub:
	range OffsetRange
	style arc.Arc[HighlightStyle]
}

pub fn highlight_span(range OffsetRange, style HighlightStyle) HighlightSpan {
	return HighlightSpan{range, arc.new(style)}
}

pub struct HighlightedText implements IClone {
pub:
	text       string
	highlights []HighlightSpan
}

pub fn plain_message(text string) HighlightedText { return HighlightedText{ text: text } }

pub struct Symbol implements IClone {
pub:
	identity Handle = empty_handle()
	range    PointRange
}

pub struct PreviewSource {
pub:
	kind    SourceKind
	path    string
	buffer  Handle = empty_handle()
	symbol  Symbol
	message HighlightedText
}

pub struct PreviewUpdate {
pub:
	source         PreviewSource
	match_location ?MatchLocation
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct WorktreeFound {
pub:
	worktree Handle
	path     string
}

pub struct LoadError {
pub:
	message    string
	root_cause string
}

pub fn (value &LoadError) msg() string { return value.message.clone() }

pub fn (value &LoadError) code() int { return 0 }

fn root_cause(error_value &IError) string {
	if error_value is LoadError { return error_value.root_cause.clone() }
	return error_value.msg()
}

pub interface BufferSnapshotApi {
	anchor_to_point(anchor BufferAnchor) Point
	max_point() Point
	clip_point_utf16(point Point, bias Bias) Point
	anchor_before(point Point) BufferAnchor
	anchor_after(point Point) BufferAnchor
	point_utf16_to_offset(point Point) u64
}

pub struct BufferSnapshot implements Drop {
mut:
	api arc.Arc[BufferSnapshotApi]
}

pub fn buffer_snapshot(api BufferSnapshotApi) BufferSnapshot { return BufferSnapshot{arc.new(api)} }

pub fn (mut snapshot BufferSnapshot) drop() { snapshot.api.drop() }

pub interface MultiSnapshotApi {
	anchor_in_excerpt(anchor BufferAnchor) ?Anchor
	can_resolve(anchor Anchor) bool
	anchor_to_point(anchor Anchor) Point
	max_point() Point
	anchor_before(point Point) Anchor
	anchor_before_offset(offset u64) Anchor
	anchor_after_offset(offset u64) Anchor
	len() u64
}

pub struct MultiSnapshot implements Drop {
mut:
	api arc.Arc[MultiSnapshotApi]
}

pub fn multi_snapshot(api MultiSnapshotApi) MultiSnapshot { return MultiSnapshot{arc.new(api)} }

pub fn (mut snapshot MultiSnapshot) drop() { snapshot.api.drop() }

pub struct DisplaySnapshot implements Drop {
pub:
	id u64
mut:
	api arc.Arc[MultiSnapshotApi]
}

pub fn display_snapshot(id u64, api MultiSnapshotApi) DisplaySnapshot {
	return DisplaySnapshot{id, arc.new(api)}
}

pub fn (mut snapshot DisplaySnapshot) drop() { snapshot.api.drop() }

// The native host schedules jobs in the window async context and serializes
// their UI updates. Await methods bridge the missing GPUI futures.
pub interface HostApi {
	new_multibuffer_without_headers_read_write() Handle
	new_editor_for_multibuffer(multibuffer &Handle) Handle
	line_numbers_setting() bool
	configure_editor(editor &Handle, setting EditorSetting, value bool)
	subscribe_multibuffer(multibuffer &Handle, callback EditedCallback) Lease
	find_or_create_worktree(project &Handle, path string, visible bool) Handle
	spawn_path_job(job PathJob) Lease
	await_worktree(request &Handle) !WorktreeFound
	get_open_buffer(project &Handle, path &ProjectPath) ?Handle
	open_buffer(project &Handle, path ProjectPath) Handle
	await_buffer(request &Handle) !Handle
	open_buffer_for_symbol(project &Handle, symbol &Symbol) Handle
	spawn_symbol_job(job SymbolJob) Lease
	notify()
	log_error(message string)
	viewport_height() f32
	buffer_text_snapshot(buffer &Handle) BufferSnapshot
	clear_multibuffer(multibuffer &Handle)
	set_excerpts_for_buffer(multibuffer &Handle, buffer Handle, focus PointRange, context_rows u32)
	clear_row_highlights(editor &Handle)
	clear_background_highlights(editor &Handle, key HighlightKey)
	multibuffer_snapshot(multibuffer &Handle) MultiSnapshot
	highlight_rows(editor &Handle, range AnchorRange, color HighlightColor, default_options bool)
	highlight_background(editor &Handle, key HighlightKey, ranges []AnchorRange, color HighlightColor)
	display_snapshot(editor &Handle) DisplaySnapshot
	background_highlights_in_range(editor &Handle, range AnchorRange, snapshot &DisplaySnapshot) arc.Arc[DisplayRanges]
	visible_line_count(editor &Handle) ?f64
	visible_column_count(editor &Handle) ?f64
	set_scroll_position(editor &Handle, point ScrollPoint)
}

pub struct MissingServices {}

pub fn (host &MissingServices) release(id u64, kind ResourceKind) {
	panic('missing native picker-preview resource release')
}

pub fn (host &MissingServices) new_multibuffer_without_headers_read_write() Handle {
	panic('missing picker-preview new_multibuffer_without_headers_read_write adapter')
}

pub fn (host &MissingServices) new_editor_for_multibuffer(multibuffer &Handle) Handle {
	panic('missing picker-preview new_editor_for_multibuffer adapter')
}

pub fn (host &MissingServices) line_numbers_setting() bool {
	panic('missing picker-preview line_numbers_setting adapter')
}

pub fn (host &MissingServices) configure_editor(editor &Handle, setting EditorSetting, value bool) {
	panic('missing picker-preview configure_editor adapter')
}

pub fn (host &MissingServices) subscribe_multibuffer(multibuffer &Handle, callback EditedCallback) Lease {
	panic('missing picker-preview subscribe_multibuffer adapter')
}

pub fn (host &MissingServices) find_or_create_worktree(project &Handle, path string, visible bool) Handle {
	panic('missing picker-preview find_or_create_worktree adapter')
}

pub fn (host &MissingServices) spawn_path_job(job PathJob) Lease {
	panic('missing picker-preview spawn_path_job adapter')
}

pub fn (host &MissingServices) await_worktree(request &Handle) !WorktreeFound {
	panic('missing picker-preview await_worktree adapter')
}

pub fn (host &MissingServices) get_open_buffer(project &Handle, path &ProjectPath) ?Handle {
	panic('missing picker-preview get_open_buffer adapter')
}

pub fn (host &MissingServices) open_buffer(project &Handle, path ProjectPath) Handle {
	panic('missing picker-preview open_buffer adapter')
}

pub fn (host &MissingServices) await_buffer(request &Handle) !Handle {
	panic('missing picker-preview await_buffer adapter')
}

pub fn (host &MissingServices) open_buffer_for_symbol(project &Handle, symbol &Symbol) Handle {
	panic('missing picker-preview open_buffer_for_symbol adapter')
}

pub fn (host &MissingServices) spawn_symbol_job(job SymbolJob) Lease {
	panic('missing picker-preview spawn_symbol_job adapter')
}

pub fn (host &MissingServices) notify() { panic('missing picker-preview notify adapter') }

pub fn (host &MissingServices) log_error(message string) {
	panic('missing picker-preview log_error adapter')
}

pub fn (host &MissingServices) viewport_height() f32 {
	panic('missing picker-preview viewport_height adapter')
}

pub fn (host &MissingServices) buffer_text_snapshot(buffer &Handle) BufferSnapshot {
	panic('missing picker-preview buffer_text_snapshot adapter')
}

pub fn (host &MissingServices) clear_multibuffer(multibuffer &Handle) {
	panic('missing picker-preview clear_multibuffer adapter')
}

pub fn (host &MissingServices) set_excerpts_for_buffer(multibuffer &Handle, buffer Handle, focus PointRange, context_rows u32) {
	panic('missing picker-preview set_excerpts_for_buffer adapter')
}

pub fn (host &MissingServices) clear_row_highlights(editor &Handle) {
	panic('missing picker-preview clear_row_highlights adapter')
}

pub fn (host &MissingServices) clear_background_highlights(editor &Handle, key HighlightKey) {
	panic('missing picker-preview clear_background_highlights adapter')
}

pub fn (host &MissingServices) multibuffer_snapshot(multibuffer &Handle) MultiSnapshot {
	panic('missing picker-preview multibuffer_snapshot adapter')
}

pub fn (host &MissingServices) highlight_rows(editor &Handle, range AnchorRange, color HighlightColor, default_options bool) {
	panic('missing picker-preview highlight_rows adapter')
}

pub fn (host &MissingServices) highlight_background(editor &Handle, key HighlightKey, ranges []AnchorRange, color HighlightColor) {
	panic('missing picker-preview highlight_background adapter')
}

pub fn (host &MissingServices) display_snapshot(editor &Handle) DisplaySnapshot {
	panic('missing picker-preview display_snapshot adapter')
}

pub fn (host &MissingServices) background_highlights_in_range(editor &Handle, range AnchorRange, snapshot &DisplaySnapshot) arc.Arc[DisplayRanges] {
	panic('missing picker-preview background_highlights_in_range adapter')
}

pub fn (host &MissingServices) visible_line_count(editor &Handle) ?f64 {
	panic('missing picker-preview visible_line_count adapter')
}

pub fn (host &MissingServices) visible_column_count(editor &Handle) ?f64 {
	panic('missing picker-preview visible_column_count adapter')
}

pub fn (host &MissingServices) set_scroll_position(editor &Handle, point ScrollPoint) {
	panic('missing picker-preview set_scroll_position adapter')
}
